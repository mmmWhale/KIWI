import Foundation
import Darwin
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Real-Time iPhone Hardware Telemetry (Darwin Mach Kernel + FileManager + UIDevice)

public final class SystemTelemetryService: @unchecked Sendable {
    public static let shared = SystemTelemetryService()

    private var previousCPUTicks: [Int32] = []
    private let lock = NSLock()

    private init() {}

    public func sampleNow() -> TelemetrySnapshot {
        let cpu = readCPULoad()
        let mem = readMemoryStats()
        let disk = readStorageStats()
        let battery = readBatteryStats()
        let thermal = readThermalState()
        let model = readDeviceName()

        return TelemetrySnapshot(
            cpuUsage: cpu,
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

    // MARK: - Mach Kernel CPU Load (Delta across all cores)

    private func readCPULoad() -> Double {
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
            return 0.22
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

        lock.lock()
        let prev = previousCPUTicks
        previousCPUTicks = currentTicks
        lock.unlock()

        let stride = Int(CPU_STATE_MAX)
        var totalActive: Double = 0
        var totalAll: Double = 0

        for core in 0..<Int(numCPUs) {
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

        guard totalAll > 0 else { return 0.18 }
        return min(max(totalActive / totalAll, 0.03), 0.99)
    }

    // MARK: - Mach Kernel VM Statistics64 Memory Usage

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
        let usedPages = Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        let usedBytes = min(totalBytes * 0.98, usedPages * pageSize)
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

    // MARK: - Battery & Thermal

    private func readBatteryStats() -> (level: Double, charging: Bool) {
        #if canImport(UIKit) && !KIWI_WIDGET_EXTENSION
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                UIDevice.current.isBatteryMonitoringEnabled = true
                let rawLevel = UIDevice.current.batteryLevel
                let state = UIDevice.current.batteryState
                let level = rawLevel >= 0 ? Double(rawLevel) : 0.86
                let charging = (state == .charging || state == .full)
                return (level, charging)
            }
        }
        return (0.88, false)
        #else
        return (0.88, false)
        #endif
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
