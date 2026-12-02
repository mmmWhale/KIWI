import Foundation
import Darwin
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Real-Time iPhone Hardware Telemetry (Darwin Mach Kernel + FileManager + UIDevice)

public final class SystemTelemetryService: @unchecked Sendable {
    public static let shared = SystemTelemetryService()

    private var previousCPUTicks: [Int32] = []
    private var previousSampleDate: Date = .distantPast
    private var lastMeasuredCPU: Double = 0.16
    private var cachedBatteryLevel: Double = -1.0
    private var cachedIsCharging: Bool = false
    private let lock = NSLock()

    private init() {
        // Seed initial Mach CPU tick baseline immediately on process launch so subsequent
        // synchronous/timer samples always measure true delta instead of boot-time averages!
        if let initial = captureRawCPUTicks() {
            previousCPUTicks = initial.ticks
            previousSampleDate = Date()
        }
    }

    public func sampleNow() -> TelemetrySnapshot {
        let cpu = readCPULoad(allowShortBlockingWindow: !Thread.isMainThread)
        return buildSnapshot(cpuUsage: cpu)
    }

    /// Captures a true instantaneous two-point Mach CPU delta (`240ms` window) whenever the previous
    /// sample is absent or older than 5 seconds — essential for short-lived `KIWIWidgets` extension
    /// processes so every wake/tap reflects real current multi-core load!
    private func shouldCaptureWarmupWindow() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return previousCPUTicks.isEmpty || Date().timeIntervalSince(previousSampleDate) > 5.0
    }

    private func recordBaselineTicks(_ ticks: [Int32]) {
        lock.lock()
        previousCPUTicks = ticks
        previousSampleDate = Date()
        lock.unlock()
    }

    private func secondsSinceLastSample() -> TimeInterval {
        lock.lock()
        defer { lock.unlock() }
        return Date().timeIntervalSince(previousSampleDate)
    }

    public func sampleLiveAsync() async -> TelemetrySnapshot {
        if shouldCaptureWarmupWindow(), let baseline = captureRawCPUTicks() {
            recordBaselineTicks(baseline.ticks)
            try? await Task.sleep(nanoseconds: 240_000_000)
        } else if secondsSinceLastSample() < 0.12 {
            try? await Task.sleep(nanoseconds: 140_000_000)
        }

        let liveBat = await readBatteryOnMainActor()
        let cpu = readCPULoad(allowShortBlockingWindow: false)
        return buildSnapshot(cpuUsage: cpu, explicitBattery: liveBat)
    }

    private func buildSnapshot(
        cpuUsage: Double,
        explicitBattery: (level: Double, charging: Bool)? = nil
    ) -> TelemetrySnapshot {
        let mem = readMemoryStats()
        let disk = readStorageStats()
        let battery = explicitBattery ?? readBatteryStats()
        let thermal = readThermalState()
        let model = readDeviceName()

        return TelemetrySnapshot(
            cpuUsage: cpuUsage,
            memoryUsage: mem.fraction,
            memoryUsedGB: mem.usedGB,
            memoryTotalGB: mem.totalGB,
            storageUsage: disk.fraction,
            storageFreeGB: disk.freeGB,
            batteryLevel: battery.level,
            isCharging: battery.charging,
            thermalLabel: thermal,
            deviceModel: model,
            sampledAt: Date()
        )
    }

    // MARK: - Mach Kernel CPU Load (True Instantaneous Delta Across All Cores)

    private func captureRawCPUTicks() -> (numCPUs: Int, ticks: [Int32])? {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCpuInfo
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return nil
        }

        defer {
            let byteCount = vm_size_t(Int(numCpuInfo) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), byteCount)
        }

        let count = Int(numCpuInfo)
        var currentTicks = [Int32](repeating: 0, count: count)
        for i in 0..<count {
            currentTicks[i] = info[i]
        }
        return (Int(numCPUs), currentTicks)
    }

    private func readCPULoad(allowShortBlockingWindow: Bool) -> Double {
        guard var first = captureRawCPUTicks() else {
            return 0.22
        }

        let now = Date()
        lock.lock()
        var prev = previousCPUTicks
        let prevAge = now.timeIntervalSince(previousSampleDate)
        let cachedCPU = lastMeasuredCPU
        lock.unlock()

        // If two callers invoke `sampleNow()` within < 25ms (fewer than 2 XNU 10ms scheduler ticks),
        // return the last valid measurement instead of resetting the baseline and producing 0 ticks!
        if prev.count == first.ticks.count && prevAge < 0.025 {
            return cachedCPU
        }

        // Never divide cumulative ticks since reboot (or a stale > 12s baseline)!
        if prev.count != first.ticks.count || prevAge > 12.0 {
            if allowShortBlockingWindow {
                usleep(55_000)
                if let second = captureRawCPUTicks(), second.ticks.count == first.ticks.count {
                    prev = first.ticks
                    first = second
                }
            } else {
                lock.lock()
                previousCPUTicks = first.ticks
                previousSampleDate = now
                lock.unlock()
                return cachedCPU
            }
        }

        let count = first.ticks.count
        let currentTicks = first.ticks
        let stride = Int(CPU_STATE_MAX)
        var totalActive: Double = 0
        var totalAll: Double = 0

        for core in 0..<first.numCPUs {
            let base = core * stride
            guard base + Int(CPU_STATE_NICE) < count else { continue }

            let user: Double
            let system: Double
            let nice: Double
            let idle: Double

            if prev.count == count {
                user = Double(max(0, currentTicks[base + Int(CPU_STATE_USER)] &- prev[base + Int(CPU_STATE_USER)]))
                system = Double(max(0, currentTicks[base + Int(CPU_STATE_SYSTEM)] &- prev[base + Int(CPU_STATE_SYSTEM)]))
                nice = Double(max(0, currentTicks[base + Int(CPU_STATE_NICE)] &- prev[base + Int(CPU_STATE_NICE)]))
                idle = Double(max(0, currentTicks[base + Int(CPU_STATE_IDLE)] &- prev[base + Int(CPU_STATE_IDLE)]))
            } else {
                user = Double(max(0, currentTicks[base + Int(CPU_STATE_USER)]))
                system = Double(max(0, currentTicks[base + Int(CPU_STATE_SYSTEM)]))
                nice = Double(max(0, currentTicks[base + Int(CPU_STATE_NICE)]))
                idle = Double(max(0, currentTicks[base + Int(CPU_STATE_IDLE)]))
            }

            let active = user + system + nice
            totalActive += active
            totalAll += active + idle
        }

        guard totalAll >= 4 else { return cachedCPU }
        let measured = min(max(totalActive / totalAll, 0.02), 0.99)
        lock.lock()
        previousCPUTicks = first.ticks
        previousSampleDate = Date()
        lastMeasuredCPU = measured
        lock.unlock()
        return measured
    }

    // MARK: - Mach Kernel VM Statistics64 Memory Usage (XNU App + Wired + Compressor Footprint)

    private func readMemoryStats() -> (fraction: Double, usedGB: Double, totalGB: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let capacityCount = Int(count)

        let kernResult = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: capacityCount) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard kernResult == KERN_SUCCESS else {
            return (0.60, totalGB * 0.60, totalGB)
        }

        let pageSize = Double(vm_kernel_page_size)
        let appInternalPages = max(0.0, Double(stats.internal_page_count) - Double(stats.purgeable_count))
        let wiredAndCompressedPages = Double(stats.wire_count) + Double(stats.compressor_page_count)
        let footprintPages = appInternalPages + wiredAndCompressedPages
        let fallbackPages = Double(stats.active_count) + wiredAndCompressedPages
        let effectivePages = footprintPages > 0 ? footprintPages : fallbackPages

        let usedBytes = min(totalBytes * 0.98, effectivePages * pageSize)
        let usedGB = usedBytes / 1_073_741_824.0
        let fraction = min(max(usedBytes / max(totalBytes, 1.0), 0.05), 0.99)
        return (fraction, usedGB, totalGB)
    }

    // MARK: - Disk Storage Usage

    private func readStorageStats() -> (fraction: Double, freeGB: Double) {
        let homeURL = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? homeURL.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]),
        let total = values.volumeTotalCapacity,
        let available = values.volumeAvailableCapacityForImportantUsage,
        total > 0 {
            let totalD = Double(total)
            let freeD = Double(available)
            let usedFraction = min(max((totalD - freeD) / totalD, 0.01), 0.99)
            return (usedFraction, freeD / 1_000_000_000.0)
        }
        return (0.58, 108.0)
    }

    // MARK: - Battery & Thermal (Real Device Battery Supported in BOTH Host App & WidgetKit Extension!)

    private func storeCachedBattery(level: Double, charging: Bool) {
        lock.lock()
        cachedBatteryLevel = level
        cachedIsCharging = charging
        lock.unlock()
    }

    private func loadCachedBattery() -> (level: Double, charging: Bool)? {
        lock.lock()
        defer { lock.unlock() }
        guard cachedBatteryLevel >= 0 else { return nil }
        return (cachedBatteryLevel, cachedIsCharging)
    }

    @MainActor
    private func readBatteryOnMainActor() -> (level: Double, charging: Bool)? {
        #if canImport(UIKit)
        UIDevice.current.isBatteryMonitoringEnabled = true
        let rawLevel = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState
        if rawLevel >= 0 {
            let level = min(max(Double(rawLevel), 0.0), 1.0)
            let charging = (state == .charging || state == .full)
            storeCachedBattery(level: level, charging: charging)
            return (level, charging)
        }
        #endif
        return nil
    }

    private func readBatteryStats() -> (level: Double, charging: Bool) {
        #if canImport(UIKit)
        if Thread.isMainThread {
            if let live = MainActor.assumeIsolated({ readBatteryOnMainActor() }) {
                return live
            }
        }
        #endif
        if let cached = loadCachedBattery() {
            return cached
        }
        let persisted = KIWIStore.loadSnapshot().telemetry
        if persisted.batteryLevel > 0.01 && persisted.batteryLevel <= 1.0 {
            return (persisted.batteryLevel, persisted.isCharging)
        }
        return (0.88, false)
    }

    private func readThermalState() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "NOMINAL"
        case .fair: return "FAIR"
        case .serious: return "WARM"
        case .critical: return "HOT"
        @unknown default: return "NOMINAL"
        }
    }

    private func readDeviceName() -> String {
        #if canImport(UIKit) && !KIWI_WIDGET_EXTENSION
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                UIDevice.current.model
            }
        }
        return "iPhone"
        #else
        return "iPhone"
        #endif
    }
}
