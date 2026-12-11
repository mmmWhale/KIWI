import Foundation
import Darwin
#if canImport(UIKit)
import UIKit
#endif
#if !KIWI_WIDGET_EXTENSION
import Combine
#if canImport(Network)
import Network
#endif
#if canImport(CoreTelephony)
import CoreTelephony
#endif
#if canImport(NetworkExtension)
import NetworkExtension
#endif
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

#if !KIWI_WIDGET_EXTENSION
public enum KIWILiveNetworkKind: String, Equatable, Sendable {
    case wifi
    case cellular5G
    case cellular4G
    case cellular3G
    case cellular2G
    case cellularNoData
    case ethernet
    case offline

    public var badgeGapText: String {
        switch self {
        case .wifi: return ""
        case .cellular5G: return "5G"
        case .cellular4G: return "4G"
        case .cellular3G: return "3G"
        case .cellular2G: return "2G"
        case .cellularNoData: return ""
        case .ethernet: return "LAN"
        case .offline: return ""
        }
    }

    public var badgeSymbolName: String {
        switch self {
        case .wifi: return "wifi"
        case .cellular5G, .cellular4G, .cellular3G, .cellular2G, .cellularNoData: return "cellularbars"
        case .ethernet: return "network"
        case .offline: return "wifi.slash"
        }
    }

    public var isOffline: Bool {
        self == .offline
    }
}

/// Real-time main-app monitor for live iPhone battery level, charging state, and active network type
/// (`Wi-Fi` / `5G` / `4G` / `3G` / `Cellular Voice` / `Offline`) so the iPhone Duo preview model always matches actual device state.
@MainActor
public final class KIWILiveDeviceStatusMonitor: ObservableObject {
    public static let shared = KIWILiveDeviceStatusMonitor()

    @Published public private(set) var batteryLevel: Double = 0.85
    @Published public private(set) var isCharging: Bool = false
    @Published public private(set) var hasLiveBatteryReading: Bool = false
    @Published public private(set) var networkKind: KIWILiveNetworkKind = .wifi
    @Published public private(set) var signalStrength: Double = 1.0 // 0.0...1.0 synced for cellularbars / wifi variableValue
    @Published public private(set) var cellularSignalStrength: Double = 0.68 // 0.0...1.0 synced for Wi-Fi bottom 4 cellular dots

    #if canImport(Network)
    private var pathMonitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "com.kiwi.liveDeviceStatus.network", qos: .utility)
    #endif
    #if canImport(CoreTelephony)
    private let telephonyInfo = CTTelephonyNetworkInfo()
    #endif
    private var observers: [NSObjectProtocol] = []
    private var isStarted: Bool = false

    private init() {
        startIfNeeded()
    }

    public func startIfNeeded() {
        guard !isStarted else { return }
        isStarted = true

        #if canImport(UIKit)
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshBatteryNow()

        let nc = NotificationCenter.default
        let levelObs = nc.addObserver(
            forName: UIDevice.batteryLevelDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshBatteryNow()
            }
        }
        let stateObs = nc.addObserver(
            forName: UIDevice.batteryStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshBatteryNow()
            }
        }
        let fgObs = nc.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
        observers.append(contentsOf: [levelObs, stateObs, fgObs])
        #if canImport(CoreTelephony)
        let radioObs = nc.addObserver(
            forName: NSNotification.Name.CTServiceRadioAccessTechnologyDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNetworkAndSignalNow()
            }
        }
        observers.append(radioObs)
        #endif
        #endif

        #if canImport(Network)
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let resolved = Self.resolveNetworkStatus(from: path)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.networkKind != resolved.kind {
                    self.networkKind = resolved.kind
                }
                if abs(self.signalStrength - resolved.estimatedStrength) > 0.02 {
                    self.signalStrength = resolved.estimatedStrength
                }
                if abs(self.cellularSignalStrength - resolved.cellularStrength) > 0.02 {
                    self.cellularSignalStrength = resolved.cellularStrength
                }
                if resolved.kind == .wifi {
                    self.refreshLiveWiFiSignalStrength()
                }
            }
        }
        monitor.start(queue: monitorQueue)
        self.pathMonitor = monitor
        #endif
    }

    public func refreshNow() {
        refreshBatteryNow()
        refreshNetworkAndSignalNow()
    }

    private func refreshNetworkAndSignalNow() {
        #if canImport(Network)
        if let path = pathMonitor?.currentPath {
            let resolved = Self.resolveNetworkStatus(from: path)
            if networkKind != resolved.kind {
                networkKind = resolved.kind
            }
            if abs(signalStrength - resolved.estimatedStrength) > 0.02 {
                signalStrength = resolved.estimatedStrength
            }
            if abs(cellularSignalStrength - resolved.cellularStrength) > 0.02 {
                cellularSignalStrength = resolved.cellularStrength
            }
            if resolved.kind == .wifi {
                refreshLiveWiFiSignalStrength()
            }
        }
        #endif
    }

    private func refreshLiveWiFiSignalStrength() {
        #if canImport(NetworkExtension)
        NEHotspotNetwork.fetchCurrent { [weak self] hotspot in
            guard let hotspot else { return }
            let raw = hotspot.signalStrength
            guard raw > 0.0 else { return }
            let clamped = min(max(raw, 0.25), 1.0)
            Task { @MainActor [weak self] in
                guard let self, self.networkKind == .wifi else { return }
                if abs(self.signalStrength - clamped) > 0.02 {
                    self.signalStrength = clamped
                }
            }
        }
        #endif
    }

    private func refreshBatteryNow() {
        #if canImport(UIKit)
        if !UIDevice.current.isBatteryMonitoringEnabled {
            UIDevice.current.isBatteryMonitoringEnabled = true
        }
        let rawLevel = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState
        if rawLevel >= 0 {
            let clamped = min(max(Double(rawLevel), 0.0), 1.0)
            let charging = (state == .charging || state == .full)
            hasLiveBatteryReading = true
            if abs(batteryLevel - clamped) > 0.001 {
                batteryLevel = clamped
            }
            if isCharging != charging {
                isCharging = charging
            }
        }
        #endif
    }

    #if canImport(Network)
    nonisolated private static func resolveNetworkStatus(from path: Network.NWPath) -> (kind: KIWILiveNetworkKind, estimatedStrength: Double, cellularStrength: Double) {
        let activeRadio = resolveActiveCellularRadioGeneration()
        let cellStrength = estimatedCellularStrength(for: activeRadio, constrained: path.isConstrained)

        guard path.status == .satisfied else {
            if let _ = activeRadio {
                // Cellular voice/carrier radio is attached while Wi-Fi & mobile data are disabled
                // (matches real iPhone Duo: cellular bars inside open arc, empty bottom gap).
                return (.cellularNoData, cellStrength, cellStrength)
            }
            return (.offline, 0.0, 0.0)
        }
        if path.usesInterfaceType(.wifi) {
            let wifiStrength = path.isConstrained ? 0.62 : 1.0
            return (.wifi, wifiStrength, cellStrength)
        }
        if path.usesInterfaceType(.wiredEthernet) {
            return (.ethernet, 1.0, cellStrength)
        }
        if path.usesInterfaceType(.cellular) {
            let gen = activeRadio ?? .cellular5G
            let adjusted = estimatedCellularStrength(for: gen, constrained: path.isConstrained)
            return (gen, adjusted, adjusted)
        }
        return (.wifi, 0.85, cellStrength)
    }
    #endif

    /// Maps cellular radio generation to SF Symbols `cellularbars` variableValue (4-bar thresholds: 0.25 / 0.50 / 0.75 / 1.0).
    nonisolated private static func estimatedCellularStrength(for gen: KIWILiveNetworkKind?, constrained: Bool) -> Double {
        guard let gen else { return 0.0 }
        let base: Double = {
            switch gen {
            case .cellular5G: return 0.95 // 4 bars
            case .cellular4G: return 0.68 // 3 bars (matches SF Symbol 3/4 threshold <= 0.75)
            case .cellular3G: return 0.45 // 2 bars
            case .cellular2G: return 0.22 // 1 bar
            default: return 0.68
            }
        }()
        return constrained ? max(0.22, base - 0.25) : base
    }

    nonisolated private static func resolveActiveCellularRadioGeneration() -> KIWILiveNetworkKind? {
        #if canImport(CoreTelephony)
        let info = CTTelephonyNetworkInfo()
        if let activeID = info.dataServiceIdentifier,
           let preferred = info.serviceCurrentRadioAccessTechnology?[activeID],
           !preferred.isEmpty {
            return mapRadioAccessTechnology(preferred)
        }
        if let first = info.serviceCurrentRadioAccessTechnology?.values.first(where: { !$0.isEmpty }) {
            return mapRadioAccessTechnology(first)
        }
        #endif
        return nil
    }

    #if canImport(CoreTelephony)
    nonisolated private static func mapRadioAccessTechnology(_ tech: String) -> KIWILiveNetworkKind {
        if #available(iOS 14.1, *) {
            if tech == CTRadioAccessTechnologyNRNSA || tech == CTRadioAccessTechnologyNR {
                return .cellular5G
            }
        }
        switch tech {
        case CTRadioAccessTechnologyLTE:
            return .cellular4G
        case CTRadioAccessTechnologyWCDMA,
             CTRadioAccessTechnologyHSDPA,
             CTRadioAccessTechnologyHSUPA,
             CTRadioAccessTechnologyCDMAEVDORev0,
             CTRadioAccessTechnologyCDMAEVDORevA,
             CTRadioAccessTechnologyCDMAEVDORevB,
             CTRadioAccessTechnologyeHRPD:
            return .cellular3G
        case CTRadioAccessTechnologyEdge,
             CTRadioAccessTechnologyGPRS,
             CTRadioAccessTechnologyCDMA1x:
            return .cellular2G
        default:
            return .cellular4G
        }
    }
    #endif
}
#endif
