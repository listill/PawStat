#if os(macOS)
import Foundation
import PawStatCore

/// Unified 1Hz Host Telemetry Engine assembling canonical `PawStatSnapshot` frames without root privileges.
public actor HostTelemetryEngine {
    public nonisolated let hostId: String
    public nonisolated let hostName: String
    public nonisolated let chipName: String

    private let cpuCollector = CPUCollector()
    private let memoryCollector = MemoryCollector()
    private let networkCollector = NetworkCollector()
    private let storageCollector = StorageCollector()
    private let processCollector = ProcessCollector()
    private let mediaCollector = MediaCollector()
    private let powerThermalCollector = PowerThermalCollector()
    private let batteryCollector = BatteryCollector()

    private var consecutiveNetBurstTicks: Int = 0
    private var stateHysteresis = PetStateHysteresis(initialState: .idle, requiredConsecutiveTicks: 3)
    private var tickCounter: Int = 0
    private var isForegroundActive: Bool = true
    private var isDetailedMonitorVisible: Bool = false
    private var forceNextDetailedRefresh: Bool = false
    private var cachedVolumes: [VolumeMetrics] = []
    private var cachedBattery: (battery: BatteryMetrics?, bluetooth: [BluetoothBatteryDevice]) = (nil, [])
    private var cachedProcesses: (
        activeAIApps: [ActiveAIApp],
        topProcesses: [ProcessMetrics],
        groupedProcesses: [GroupedProcessMetric]
    ) = ([], [], [])
    private var cachedMedia: (media: MediaActivity, activeMusicAppName: String?) = (.none, nil)

    public init(hostId: String? = nil, hostName: String? = nil) {
        self.hostId = hostId ?? Self.persistentHostUUID()
        self.hostName = hostName ?? (Host.current().localizedName ?? "Mac")
        self.chipName = CPUCollector.chipBrandName()
    }

    /// Hints whether any UI window (main control window or menu bar popover) is currently visible.
    /// When running purely in the background, process/media polling relaxes further while keeping
    /// AI coding, long-task, and alert detection responsive.
    public func setForegroundActive(_ active: Bool) {
        isForegroundActive = active
    }

    /// Hints whether a detailed hardware monitoring surface (Menu Bar Popover or Hardware Details tab)
    /// is currently visible. When `false`, secondary SMC keys, process scans, media checks, and
    /// storage/battery polling automatically relax to ultra-low-CPU cadences.
    public func setDetailedMonitorVisible(_ visible: Bool) {
        if visible && !isDetailedMonitorVisible {
            forceNextDetailedRefresh = true
        }
        isDetailedMonitorVisible = visible
    }

    /// Applies user-defined `CustomProcessRule` entries to `ProcessCollector` and schedules an immediate scan.
    public func setCustomProcessRules(_ rules: [CustomProcessRule]) {
        processCollector.updateCustomRules(rules)
        forceNextDetailedRefresh = true
    }

    public func captureSnapshot() -> PawStatSnapshot {
        captureSnapshotWithMusic().snapshot
    }

    /// Captures a canonical `PawStatSnapshot` together with the independently detected active Music App
    /// name from a single background-thread `MediaCollector.sampleCombined` pass (zero main-thread CoreAudio IPC).
    public func captureSnapshotWithMusic() -> (snapshot: PawStatSnapshot, activeMusicAppName: String?) {
        tickCounter += 1
        let forceRefresh = forceNextDetailedRefresh
        forceNextDetailedRefresh = false

        let detailedSensors = isDetailedMonitorVisible || forceRefresh || tickCounter == 1 || tickCounter % 15 == 0
        let storageBatteryStride = isDetailedMonitorVisible ? 5 : 10
        let processStride = isDetailedMonitorVisible ? 2 : (isForegroundActive ? 4 : 6)
        let mediaStride = isDetailedMonitorVisible ? 2 : (isForegroundActive ? 3 : 5)

        let cpu = cpuCollector.sample()
        let memory = memoryCollector.sample()
        let network = networkCollector.sample()

        // Poll storage volumes & battery/Bluetooth every 5 ticks (detailed) or 10 ticks (ambient)
        if forceRefresh || tickCounter == 1 || tickCounter % storageBatteryStride == 0 {
            cachedVolumes = storageCollector.sample()
            cachedBattery = batteryCollector.sample()
        }
        let volumes = cachedVolumes
        let (battery, bluetooth) = cachedBattery
        let (gpu, power, thermal, fans, sensors) = powerThermalCollector.sampleDetailed(
            cpu: cpu,
            battery: battery,
            detailedSensors: detailedSensors
        )

        // Poll process list every 2 ticks (detailed), 4 ticks (foreground room/tabs), or 6 ticks (background)
        if forceRefresh || tickCounter == 1 || tickCounter % processStride == 0 {
            cachedProcesses = processCollector.sample()
        }

        // Poll combined video/music state every 2 ticks (detailed), 3 ticks (foreground), or 5 ticks (background)
        if forceRefresh || tickCounter == 1 || tickCounter % mediaStride == 0 {
            cachedMedia = mediaCollector.sampleCombined(
                gpuUtilization: gpu.utilizationPercent,
                processes: cachedProcesses.topProcesses
            )
        }
        let (media, activeMusicAppName) = cachedMedia

        let totalNetBytes = network.rxBytesPerSec &+ network.txBytesPerSec
        let netBurstThreshold: UInt64 = (media.isPlaying && media.kind == .video)
            ? ActivityStateResolver.networkBurstInterruptVideoThresholdBytesPerSec
            : ActivityStateResolver.networkBurstThresholdBytesPerSec

        if totalNetBytes >= netBurstThreshold {
            consecutiveNetBurstTicks += 1
        } else {
            consecutiveNetBurstTicks = 0
        }

        let rawState = ActivityStateResolver.resolve(
            cpu: cpu,
            gpu: gpu,
            memory: memory,
            thermal: thermal,
            network: network,
            media: media,
            activeAIApps: cachedProcesses.activeAIApps,
            isOffline: false,
            sustainedNetworkBurst: consecutiveNetBurstTicks >= 3
        )
        let state = stateHysteresis.update(rawState: rawState)

        let snapshot = PawStatSnapshot(
            schemaVersion: 1,
            hostId: hostId,
            hostName: hostName,
            chipName: chipName,
            timestamp: Int64(Date().timeIntervalSince1970),
            uptimeSeconds: CPUCollector.hostUptimeSeconds(),
            petActivityState: state,
            cpu: cpu,
            gpu: gpu,
            memory: memory,
            power: power,
            thermal: thermal,
            network: network,
            volumes: volumes,
            battery: battery,
            bluetoothDevices: bluetooth,
            sensors: sensors,
            fans: fans,
            media: media,
            activeAIApps: cachedProcesses.activeAIApps,
            topProcesses: cachedProcesses.topProcesses,
            groupedProcesses: cachedProcesses.groupedProcesses
        )
        return (snapshot, activeMusicAppName)
    }

    private static func persistentHostUUID() -> String {
        let key = "app.pawstat.hostUUID"
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }
}
#endif
