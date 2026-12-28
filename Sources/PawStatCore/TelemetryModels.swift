import Foundation

// MARK: - Activity State (matches docs/TELEMETRY_SPEC.md v0.1)

public enum PetActivityState: String, Codable, Sendable, CaseIterable {
    case offline
    case overheatOrMemAlert = "overheat_or_mem_alert"
    case localLLM = "local_llm"
    case aiCoding = "ai_coding"
    case heavyBuild = "heavy_build"
    case networkBurst = "network_burst"
    case watchingVideo = "watching_video"
    case musicPlaying = "music_playing"
    case idle

    public var displayName: String {
        switch self {
        case .offline: return L("信号中断", "Offline")
        case .overheatOrMemAlert: return L("内存告急 / 高温预警", "Memory / Thermal Alert")
        case .localLLM: return L("本地大模型推理", "Local LLM Inference")
        case .aiCoding: return L("AI Coding 狂飙", "AI Coding Sprint")
        case .heavyBuild: return L("编译 / 容器搬砖", "Build & Containers")
        case .networkBurst: return L("网络狂飙", "Network Burst")
        case .watchingVideo: return L("浏览器看视频", "Watching Video")
        case .musicPlaying: return L("电脑放歌中", "Music Playing")
        case .idle: return L("摸鱼待机", "Cozy Idle")
        }
    }

    public var shortCode: String {
        switch self {
        case .offline: return "OFFLINE"
        case .overheatOrMemAlert: return "ALERT"
        case .localLLM: return "LOCAL LLM"
        case .aiCoding: return "AI CODING"
        case .heavyBuild: return "BUILD"
        case .networkBurst: return "NET BURST"
        case .watchingVideo: return "VIDEO"
        case .musicPlaying: return "MUSIC"
        case .idle: return "IDLE"
        }
    }
}

// MARK: - PawStatSnapshot (1Hz Telemetry Contract)

public struct PawStatSnapshot: Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let hostId: String
    public let hostName: String
    public let chipName: String
    public let timestamp: Int64
    public let uptimeSeconds: Int64
    public var petActivityState: PetActivityState
    public let cpu: CPUMetrics
    public let gpu: GPUMetrics
    public let memory: MemoryMetrics
    public let power: PowerMetrics
    public let thermal: ThermalMetrics
    public let network: NetworkMetrics
    public let volumes: [VolumeMetrics]
    public let battery: BatteryMetrics?
    public let bluetoothDevices: [BluetoothBatteryDevice]
    public let sensors: [SensorReading]
    public var fans: [FanMetrics]
    public let media: MediaActivity
    public let activeAIApps: [ActiveAIApp]
    public let topProcesses: [ProcessMetrics]
    public let groupedProcesses: [GroupedProcessMetric]

    public init(
        schemaVersion: Int = 1,
        hostId: String,
        hostName: String,
        chipName: String,
        timestamp: Int64,
        uptimeSeconds: Int64,
        petActivityState: PetActivityState,
        cpu: CPUMetrics,
        gpu: GPUMetrics,
        memory: MemoryMetrics,
        power: PowerMetrics,
        thermal: ThermalMetrics,
        network: NetworkMetrics,
        volumes: [VolumeMetrics],
        battery: BatteryMetrics? = nil,
        bluetoothDevices: [BluetoothBatteryDevice] = [],
        sensors: [SensorReading] = [],
        fans: [FanMetrics] = [],
        media: MediaActivity,
        activeAIApps: [ActiveAIApp],
        topProcesses: [ProcessMetrics],
        groupedProcesses: [GroupedProcessMetric] = []
    ) {
        self.schemaVersion = schemaVersion
        self.hostId = hostId
        self.hostName = hostName
        self.chipName = chipName
        self.timestamp = timestamp
        self.uptimeSeconds = uptimeSeconds
        self.petActivityState = petActivityState
        self.cpu = cpu
        self.gpu = gpu
        self.memory = memory
        self.power = power
        self.thermal = thermal
        self.network = network
        self.volumes = volumes
        self.battery = battery
        self.bluetoothDevices = bluetoothDevices
        self.sensors = sensors
        self.fans = fans
        self.media = media
        self.activeAIApps = activeAIApps
        self.topProcesses = topProcesses
        self.groupedProcesses = groupedProcesses
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, hostId, hostName, chipName, timestamp, uptimeSeconds
        case petActivityState, cpu, gpu, memory, power, thermal, network
        case volumes, battery, bluetoothDevices, sensors, fans, media
        case activeAIApps, topProcesses, groupedProcesses
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.hostId = try c.decode(String.self, forKey: .hostId)
        self.hostName = try c.decode(String.self, forKey: .hostName)
        self.chipName = try c.decode(String.self, forKey: .chipName)
        self.timestamp = try c.decode(Int64.self, forKey: .timestamp)
        self.uptimeSeconds = try c.decode(Int64.self, forKey: .uptimeSeconds)
        self.petActivityState = try c.decode(PetActivityState.self, forKey: .petActivityState)
        self.cpu = try c.decode(CPUMetrics.self, forKey: .cpu)
        self.gpu = try c.decode(GPUMetrics.self, forKey: .gpu)
        self.memory = try c.decode(MemoryMetrics.self, forKey: .memory)
        self.power = try c.decode(PowerMetrics.self, forKey: .power)
        self.thermal = try c.decode(ThermalMetrics.self, forKey: .thermal)
        self.network = try c.decode(NetworkMetrics.self, forKey: .network)
        self.volumes = try c.decodeIfPresent([VolumeMetrics].self, forKey: .volumes) ?? []
        self.battery = try c.decodeIfPresent(BatteryMetrics.self, forKey: .battery)
        self.bluetoothDevices = try c.decodeIfPresent([BluetoothBatteryDevice].self, forKey: .bluetoothDevices) ?? []
        self.sensors = try c.decodeIfPresent([SensorReading].self, forKey: .sensors) ?? []
        self.fans = try c.decodeIfPresent([FanMetrics].self, forKey: .fans) ?? []
        self.media = try c.decode(MediaActivity.self, forKey: .media)
        self.activeAIApps = try c.decodeIfPresent([ActiveAIApp].self, forKey: .activeAIApps) ?? []
        self.topProcesses = try c.decodeIfPresent([ProcessMetrics].self, forKey: .topProcesses) ?? []
        self.groupedProcesses = try c.decodeIfPresent([GroupedProcessMetric].self, forKey: .groupedProcesses) ?? []
    }
}

public enum CPUCoreTier: String, Codable, Sendable, Equatable, CaseIterable {
    case superCore = "super"
    case performance = "performance"
    case efficiency = "efficiency"

    public var shortPrefix: String {
        switch self {
        case .superCore: return "S"
        case .performance: return "P"
        case .efficiency: return "E"
        }
    }

    public var shortLabel: String {
        switch self {
        case .superCore: return "S-Core"
        case .performance: return "P-Core"
        case .efficiency: return "E-Core"
        }
    }

    public var displayName: String {
        switch self {
        case .superCore: return L("超级核 S-Core", "S-Core")
        case .performance: return L("性能核 P-Core", "P-Core")
        case .efficiency: return L("能效核 E-Core", "E-Core")
        }
    }
}

public struct CPUMetrics: Codable, Sendable, Equatable {
    public let totalPercent: Double
    public let sCorePercent: Double?
    public let pCorePercent: Double
    public let eCorePercent: Double
    public let userPercent: Double
    public let systemPercent: Double
    public let idlePercent: Double
    public let perCorePercent: [Double]
    public let perCoreTiers: [CPUCoreTier]
    public let loadAverage1m: Double
    public let loadAverage5m: Double
    public let loadAverage15m: Double

    public init(
        totalPercent: Double,
        sCorePercent: Double? = nil,
        pCorePercent: Double,
        eCorePercent: Double,
        userPercent: Double,
        systemPercent: Double,
        idlePercent: Double? = nil,
        perCorePercent: [Double] = [],
        perCoreTiers: [CPUCoreTier] = [],
        loadAverage1m: Double = 0,
        loadAverage5m: Double = 0,
        loadAverage15m: Double = 0
    ) {
        self.totalPercent = totalPercent
        self.sCorePercent = sCorePercent
        self.pCorePercent = pCorePercent
        self.eCorePercent = eCorePercent
        self.userPercent = userPercent
        self.systemPercent = systemPercent
        self.idlePercent = idlePercent ?? max(0, 100.0 - totalPercent)
        self.perCorePercent = perCorePercent
        self.perCoreTiers = perCoreTiers
        self.loadAverage1m = loadAverage1m
        self.loadAverage5m = loadAverage5m
        self.loadAverage15m = loadAverage15m
    }

    private enum CodingKeys: String, CodingKey {
        case totalPercent, sCorePercent, pCorePercent, eCorePercent
        case userPercent, systemPercent, idlePercent
        case perCorePercent, perCoreTiers
        case loadAverage1m, loadAverage5m, loadAverage15m
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.totalPercent = try c.decode(Double.self, forKey: .totalPercent)
        self.sCorePercent = try c.decodeIfPresent(Double.self, forKey: .sCorePercent)
        self.pCorePercent = try c.decode(Double.self, forKey: .pCorePercent)
        self.eCorePercent = try c.decode(Double.self, forKey: .eCorePercent)
        self.userPercent = try c.decode(Double.self, forKey: .userPercent)
        self.systemPercent = try c.decode(Double.self, forKey: .systemPercent)
        self.idlePercent = try c.decodeIfPresent(Double.self, forKey: .idlePercent) ?? max(0, 100.0 - totalPercent)
        self.perCorePercent = try c.decodeIfPresent([Double].self, forKey: .perCorePercent) ?? []
        self.perCoreTiers = try c.decodeIfPresent([CPUCoreTier].self, forKey: .perCoreTiers) ?? []
        self.loadAverage1m = try c.decodeIfPresent(Double.self, forKey: .loadAverage1m) ?? 0
        self.loadAverage5m = try c.decodeIfPresent(Double.self, forKey: .loadAverage5m) ?? 0
        self.loadAverage15m = try c.decodeIfPresent(Double.self, forKey: .loadAverage15m) ?? 0
    }

    /// Resolved tier for each logical core, falling back to a conservative E/P split only when
    /// `perCoreTiers` is unavailable (e.g. legacy decoded snapshots).
    public func resolvedCoreTiers(forCoreCount count: Int) -> [CPUCoreTier] {
        guard count > 0 else { return [] }
        if perCoreTiers.count == count {
            return perCoreTiers
        }
        let eCount = count >= 12 ? 4 : max(2, count / 3)
        return (0..<count).map { $0 < eCount ? .efficiency : .performance }
    }

    /// Per-tier numbered core labels (e.g. `S0..S5`, `P0..P11`, `E0..E3`).
    public func resolvedCoreLabels(forCoreCount count: Int) -> [String] {
        let tiers = resolvedCoreTiers(forCoreCount: count)
        var counters: [CPUCoreTier: Int] = [:]
        return tiers.map { tier in
            let idx = counters[tier, default: 0]
            counters[tier] = idx + 1
            return "\(tier.shortPrefix)\(idx)"
        }
    }

    /// Active summary entries in canonical display order (`S` / `P` / `E`) matching only the tiers present on this Mac.
    public var tierSummaries: [(tier: CPUCoreTier, percent: Double)] {
        if perCoreTiers.isEmpty {
            if let sPct = sCorePercent {
                return [(.superCore, sPct), (.performance, pCorePercent), (.efficiency, eCorePercent)]
            }
            return [(.efficiency, eCorePercent), (.performance, pCorePercent)]
        }
        var result: [(CPUCoreTier, Double)] = []
        if perCoreTiers.contains(.superCore) {
            result.append((.superCore, sCorePercent ?? pCorePercent))
        }
        if perCoreTiers.contains(.performance) {
            result.append((.performance, pCorePercent))
        }
        if perCoreTiers.contains(.efficiency) {
            result.append((.efficiency, eCorePercent))
        }
        return result.isEmpty ? [(.performance, totalPercent)] : result
    }
}

public struct GPUMetrics: Codable, Sendable, Equatable {
    public let utilizationPercent: Double
    public let inUseMemoryBytes: UInt64

    public init(utilizationPercent: Double, inUseMemoryBytes: UInt64 = 0) {
        self.utilizationPercent = utilizationPercent
        self.inUseMemoryBytes = inUseMemoryBytes
    }
}

public enum MemoryPressureLevel: String, Codable, Sendable, Equatable {
    case normal
    case warn
    case critical
}

public struct MemoryMetrics: Codable, Sendable, Equatable {
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let activeBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    public let swapUsedBytes: UInt64
    public let pageIns: UInt64
    public let pageOuts: UInt64
    public let pressure: MemoryPressureLevel

    public init(
        totalBytes: UInt64,
        usedBytes: UInt64,
        activeBytes: UInt64,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        swapUsedBytes: UInt64,
        pageIns: UInt64 = 0,
        pageOuts: UInt64 = 0,
        pressure: MemoryPressureLevel
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.activeBytes = activeBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.swapUsedBytes = swapUsedBytes
        self.pageIns = pageIns
        self.pageOuts = pageOuts
        self.pressure = pressure
    }
}

public struct PowerMetrics: Codable, Sendable, Equatable {
    public let totalWatts: Double
    public let cpuWatts: Double
    public let gpuWatts: Double
    public let aneWatts: Double
    public let todayKwh: Double

    public init(totalWatts: Double, cpuWatts: Double, gpuWatts: Double, aneWatts: Double, todayKwh: Double) {
        self.totalWatts = totalWatts
        self.cpuWatts = cpuWatts
        self.gpuWatts = gpuWatts
        self.aneWatts = aneWatts
        self.todayKwh = todayKwh
    }
}

public enum ThermalLevel: String, Codable, Sendable, Equatable {
    case nominal
    case fair
    case serious
    case critical
    case offline
}

public struct ThermalMetrics: Codable, Sendable, Equatable {
    public let socCelsius: Double
    public let fanRpm: Int
    public let thermalState: ThermalLevel

    public init(socCelsius: Double, fanRpm: Int, thermalState: ThermalLevel) {
        self.socCelsius = socCelsius
        self.fanRpm = fanRpm
        self.thermalState = thermalState
    }
}

public struct NetworkMetrics: Codable, Sendable, Equatable {
    public let rxBytesPerSec: UInt64
    public let txBytesPerSec: UInt64
    public let totalRxBytes: UInt64
    public let totalTxBytes: UInt64
    public let activeInterface: String
    public let lanIp: String
    public let tailscaleIp: String?

    public init(
        rxBytesPerSec: UInt64,
        txBytesPerSec: UInt64,
        totalRxBytes: UInt64 = 0,
        totalTxBytes: UInt64 = 0,
        activeInterface: String = "en0",
        lanIp: String,
        tailscaleIp: String?
    ) {
        self.rxBytesPerSec = rxBytesPerSec
        self.txBytesPerSec = txBytesPerSec
        self.totalRxBytes = totalRxBytes
        self.totalTxBytes = totalTxBytes
        self.activeInterface = activeInterface
        self.lanIp = lanIp
        self.tailscaleIp = tailscaleIp
    }
}

public struct BatteryMetrics: Codable, Sendable, Equatable {
    public let chargePercent: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let timeRemainingMinutes: Int?
    public let cycleCount: Int
    public let healthPercent: Int
    public let temperatureCelsius: Double?
    public let wattage: Double
    public let adapterWatts: Int?

    public init(
        chargePercent: Int,
        isCharging: Bool,
        isPluggedIn: Bool,
        timeRemainingMinutes: Int?,
        cycleCount: Int,
        healthPercent: Int,
        temperatureCelsius: Double?,
        wattage: Double,
        adapterWatts: Int?
    ) {
        self.chargePercent = chargePercent
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.timeRemainingMinutes = timeRemainingMinutes
        self.cycleCount = cycleCount
        self.healthPercent = healthPercent
        self.temperatureCelsius = temperatureCelsius
        self.wattage = wattage
        self.adapterWatts = adapterWatts
    }
}

public enum BluetoothDeviceKind: String, Codable, Sendable, Equatable {
    case airPodsPro
    case airPodsGen3Or4
    case airPods
    case airPodsMax
    case beatsEarbuds
    case beatsHeadphones
    case headphones
    case keyboard
    case mouse
    case trackpad
    case gamepad
    case speaker
    case other

    /// Display ordering priority: audio earbuds/headphones first, then keyboard, mouse, trackpad, others.
    public var displaySortOrder: Int {
        switch self {
        case .airPodsPro: return 0
        case .airPodsGen3Or4: return 1
        case .airPods: return 2
        case .airPodsMax: return 3
        case .beatsEarbuds: return 4
        case .beatsHeadphones: return 5
        case .headphones: return 6
        case .keyboard: return 10
        case .mouse: return 11
        case .trackpad: return 12
        case .gamepad: return 20
        case .speaker: return 21
        case .other: return 30
        }
    }
}

public struct BluetoothBatteryDevice: Codable, Sendable, Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let percent: Int
    public let kind: BluetoothDeviceKind
    public let modelSubtitle: String?
    public let vendorId: Int?
    public let productId: Int?
    public let leftPercent: Int?
    public let rightPercent: Int?
    public let casePercent: Int?
    public let isCharging: Bool

    public init(
        name: String,
        percent: Int,
        kind: BluetoothDeviceKind = .other,
        modelSubtitle: String? = nil,
        vendorId: Int? = nil,
        productId: Int? = nil,
        leftPercent: Int? = nil,
        rightPercent: Int? = nil,
        casePercent: Int? = nil,
        isCharging: Bool = false
    ) {
        self.name = name
        self.percent = percent
        self.kind = kind
        self.modelSubtitle = modelSubtitle
        self.vendorId = vendorId
        self.productId = productId
        self.leftPercent = leftPercent
        self.rightPercent = rightPercent
        self.casePercent = casePercent
        self.isCharging = isCharging
    }

    private enum CodingKeys: String, CodingKey {
        case name, percent, kind, modelSubtitle, vendorId, productId
        case leftPercent, rightPercent, casePercent, isCharging
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decode(String.self, forKey: .name)
        self.percent = try c.decode(Int.self, forKey: .percent)
        self.kind = try c.decodeIfPresent(BluetoothDeviceKind.self, forKey: .kind) ?? .other
        self.modelSubtitle = try c.decodeIfPresent(String.self, forKey: .modelSubtitle)
        self.vendorId = try c.decodeIfPresent(Int.self, forKey: .vendorId)
        self.productId = try c.decodeIfPresent(Int.self, forKey: .productId)
        self.leftPercent = try c.decodeIfPresent(Int.self, forKey: .leftPercent)
        self.rightPercent = try c.decodeIfPresent(Int.self, forKey: .rightPercent)
        self.casePercent = try c.decodeIfPresent(Int.self, forKey: .casePercent)
        self.isCharging = try c.decodeIfPresent(Bool.self, forKey: .isCharging) ?? false
    }

    public var typeDisplayName: String {
        if let sub = modelSubtitle, !sub.isEmpty {
            return sub
        }
        switch kind {
        case .airPodsPro: return "AirPods Pro"
        case .airPodsGen3Or4: return "AirPods"
        case .airPods: return "AirPods"
        case .airPodsMax: return "AirPods Max"
        case .beatsEarbuds: return L("Beats 耳机", "Beats Earbuds")
        case .beatsHeadphones: return L("Beats 头戴式", "Beats Headphones")
        case .headphones: return L("蓝牙耳机", "Bluetooth Headphones")
        case .keyboard: return L("蓝牙键盘", "Bluetooth Keyboard")
        case .mouse: return L("蓝牙鼠标", "Bluetooth Mouse")
        case .trackpad: return L("触控板", "Trackpad")
        case .gamepad: return L("游戏手柄", "Game Controller")
        case .speaker: return L("蓝牙音箱", "Bluetooth Speaker")
        case .other: return L("蓝牙外设", "Bluetooth Device")
        }
    }

    /// Official macOS `CoreTypes` Uniform Type Identifier for native system icon resolution (`UTType` / `NSWorkspace`).
    public var systemUTTypeIdentifier: String {
        switch kind {
        case .airPodsPro:
            return "com.apple.airpods-pro"
        case .airPodsGen3Or4:
            return "com.apple.airpods-gen3"
        case .airPods:
            return "com.apple.airpods"
        case .airPodsMax:
            return "com.apple.airpods-max"
        case .beatsEarbuds:
            switch productId {
            case 0x2010:
                return "com.apple.beats-flex"
            case 0x2011, 0x2016:
                return "com.apple.beats-studio-buds"
            default:
                return "com.apple.beats-fit-pro"
            }
        case .beatsHeadphones:
            return "com.apple.beats-headphones"
        case .keyboard:
            return "com.apple.graphic-icon.keyboard"
        case .mouse:
            return "com.apple.magic-mouse"
        case .trackpad:
            return "com.apple.graphic-icon.trackpad-and-mouse"
        case .headphones, .gamepad, .speaker, .other:
            return "com.apple.graphic-icon.bluetooth"
        }
    }

    /// Official SF Symbol matching this Bluetooth peripheral class.
    public var sfSymbolName: String {
        switch kind {
        case .airPodsPro:
            return "airpodspro"
        case .airPodsGen3Or4:
            if productId == 0x2019 || productId == 0x201B || (modelSubtitle?.contains("4") == true) {
                return "airpods.gen4"
            }
            return "airpods.gen3"
        case .airPods:
            return "airpods"
        case .airPodsMax:
            return "airpodsmax"
        case .beatsEarbuds:
            return "beats.fit.pro"
        case .beatsHeadphones:
            return "beats.headphones"
        case .headphones:
            return "headphones"
        case .keyboard:
            return "keyboard.fill"
        case .mouse:
            return "computermouse.fill"
        case .trackpad:
            return "rectangle.and.hand.point.up.left.fill"
        case .gamepad:
            return "gamecontroller.fill"
        case .speaker:
            return "hifispeaker.fill"
        case .other:
            return "dot.radiowaves.left.and.right"
        }
    }

    /// Official SF Symbol for wireless/wired earbud charging case display.
    public var caseSFSymbolName: String {
        switch kind {
        case .airPodsPro:
            return "airpodspro.chargingcase.wireless.fill"
        default:
            return "airpods.chargingcase.fill"
        }
    }

    public var hasSplitEarbudBattery: Bool {
        leftPercent != nil || rightPercent != nil || casePercent != nil
    }

    /// Classifies a Bluetooth peripheral using Apple Vendor/Product IDs (`0x004C`), Bluetooth `minorType`,
    /// and device name heuristics.
    public static func classify(
        name: String,
        minorType: String? = nil,
        vendorId: Int? = nil,
        productId: Int? = nil
    ) -> (kind: BluetoothDeviceKind, modelSubtitle: String?) {
        // 1. Authoritative Apple Bluetooth Audio ProductID table (Vendor ID 0x004C)
        if vendorId == 0x004C, let pid = productId {
            switch pid {
            case 0x2027: return (.airPodsPro, "AirPods Pro 3")
            case 0x2014, 0x2024: return (.airPodsPro, "AirPods Pro 2")
            case 0x200E: return (.airPodsPro, "AirPods Pro")
            case 0x2019, 0x201B: return (.airPodsGen3Or4, "AirPods 4")
            case 0x2013: return (.airPodsGen3Or4, "AirPods 3")
            case 0x200F: return (.airPods, "AirPods 2")
            case 0x2002: return (.airPods, "AirPods")
            case 0x200A, 0x201F: return (.airPodsMax, "AirPods Max")
            case 0x2010: return (.beatsEarbuds, "Beats Flex")
            case 0x2011, 0x2016: return (.beatsEarbuds, "Beats Studio Buds")
            case 0x2012: return (.beatsEarbuds, "Beats Fit Pro")
            case 0x200B, 0x201D: return (.beatsEarbuds, "Powerbeats Pro")
            case 0x2017: return (.beatsHeadphones, "Beats Studio Pro")
            case 0x2009: return (.beatsHeadphones, "Beats Studio3")
            case 0x2006: return (.beatsHeadphones, "Beats Solo3")
            case 0x2026: return (.beatsHeadphones, "Beats Solo 4")
            default: break
            }
        }

        let lowerName = name.lowercased()

        // 2. Explicit Apple / Beats model names (works even when only pmset/HID is available)
        if lowerName.contains("airpods max") {
            return (.airPodsMax, "AirPods Max")
        }
        if lowerName.contains("airpods pro 3") {
            return (.airPodsPro, "AirPods Pro 3")
        }
        if lowerName.contains("airpods pro 2") {
            return (.airPodsPro, "AirPods Pro 2")
        }
        if lowerName.contains("airpods pro") {
            return (.airPodsPro, "AirPods Pro")
        }
        if lowerName.contains("airpods 4") {
            return (.airPodsGen3Or4, "AirPods 4")
        }
        if lowerName.contains("airpods 3") {
            return (.airPodsGen3Or4, "AirPods 3")
        }
        if lowerName.contains("airpods") {
            return (.airPods, "AirPods")
        }
        if lowerName.contains("beats fit pro") {
            return (.beatsEarbuds, "Beats Fit Pro")
        }
        if lowerName.contains("beats studio buds") {
            return (.beatsEarbuds, "Beats Studio Buds")
        }
        if lowerName.contains("beats flex") {
            return (.beatsEarbuds, "Beats Flex")
        }
        if lowerName.contains("powerbeats") {
            return (.beatsEarbuds, "Powerbeats Pro")
        }
        if lowerName.contains("beats studio") || lowerName.contains("beats solo") {
            return (.beatsHeadphones, L("Beats 头戴式", "Beats Headphones"))
        }
        if lowerName.contains("beats") {
            return (.beatsEarbuds, L("Beats 耳机", "Beats Earbuds"))
        }

        // 3. Bluetooth minorType from `SPBluetoothDataType`
        if let minor = minorType?.lowercased(), !minor.isEmpty {
            if minor.contains("keyboard") {
                return (.keyboard, L("蓝牙键盘", "Bluetooth Keyboard"))
            }
            if minor.contains("trackpad") {
                return (.trackpad, L("触控板", "Trackpad"))
            }
            if minor.contains("mouse") {
                return (.mouse, L("蓝牙鼠标", "Bluetooth Mouse"))
            }
            if minor.contains("headphone") || minor.contains("headset") || minor.contains("earbud") {
                return (.headphones, L("蓝牙耳机", "Bluetooth Headphones"))
            }
            if minor.contains("gamepad") || minor.contains("joystick") || minor.contains("controller") {
                return (.gamepad, L("游戏手柄", "Game Controller"))
            }
            if minor.contains("speaker") || minor.contains("loudspeaker") || minor.contains("audio") {
                return (.speaker, L("蓝牙音箱", "Bluetooth Speaker"))
            }
        }

        // 4. Name-based fallback heuristics for third-party BLE peripherals
        let trackpadHints = ["trackpad", "触控板"]
        if trackpadHints.contains(where: { lowerName.contains($0) }) {
            return (.trackpad, L("触控板", "Trackpad"))
        }
        let keyboardHints = [
            "keyboard", "keychron", "hhkb", "mchose", "nuphy", "lofree",
            "mx keys", "k380", "k87", "anne pro", "filco", "leopold", "键盘"
        ]
        if keyboardHints.contains(where: { lowerName.contains($0) }) {
            return (.keyboard, L("蓝牙键盘", "Bluetooth Keyboard"))
        }
        let mouseHints = [
            "mouse", "mx master", "mx anywhere", "mx vertical", "mx ergo",
            "deathadder", "viper", "basilisk", "superlight", "g pro", "g304", "g502", "鼠标"
        ]
        if mouseHints.contains(where: { lowerName.contains($0) }) {
            return (.mouse, L("蓝牙鼠标", "Bluetooth Mouse"))
        }
        let gamepadHints = ["dualsense", "dualshock", "xbox", "pro controller", "joy-con", "8bitdo", "gamepad", "手柄"]
        if gamepadHints.contains(where: { lowerName.contains($0) }) {
            return (.gamepad, L("游戏手柄", "Game Controller"))
        }
        let headphoneHints = ["headphone", "wh-1000", "wf-1000", "quietcomfort", "earbuds", "freebuds", "buds", "耳机"]
        if headphoneHints.contains(where: { lowerName.contains($0) }) {
            return (.headphones, L("蓝牙耳机", "Bluetooth Headphones"))
        }
        let speakerHints = ["homepod", "speaker", "soundlink", "marshall", "jbl", "sonos", "音箱"]
        if speakerHints.contains(where: { lowerName.contains($0) }) {
            return (.speaker, L("蓝牙音箱", "Bluetooth Speaker"))
        }

        return (.other, nil)
    }
}

public struct SensorReading: Codable, Sendable, Equatable, Identifiable {
    public var id: String { label }
    public let label: String
    /// Canonical sensor categories: `"temp"`, `"fan"`, `"power"`, `"voltage"`, `"current"`.
    public let category: String
    public let value: Double
    public let unit: String

    public init(label: String, category: String, value: Double, unit: String) {
        self.label = label
        self.category = category
        self.value = value
        self.unit = unit
    }
}

// MARK: - Fan Control & Multi-Fan Telemetry

public enum FanControlMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case manual = "manual"
    case curve = "curve"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return L("系统自动", "System Auto")
        case .manual: return L("手动定速", "Manual RPM")
        case .curve: return L("温控曲线", "Temp Curve")
        }
    }

    public var shortLabel: String {
        switch self {
        case .auto: return L("自动", "Auto")
        case .manual: return L("手动", "Manual")
        case .curve: return L("曲线", "Curve")
        }
    }
}

public struct FanCurvePoint: Codable, Sendable, Equatable, Identifiable {
    public let id: Int
    public var tempCelsius: Double
    public var speedPercent: Double

    public init(id: Int, tempCelsius: Double, speedPercent: Double) {
        self.id = id
        self.tempCelsius = tempCelsius
        self.speedPercent = speedPercent
    }
}

public struct FanCurvePreset: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let points: [FanCurvePoint]

    public init(id: String, name: String, points: [FanCurvePoint]) {
        self.id = id
        self.name = name
        self.points = points
    }

    private struct PresetCatalog: Sendable {
        let quiet: FanCurvePreset
        let balanced: FanCurvePreset
        let turbo: FanCurvePreset
        let all: [FanCurvePreset]
    }

    private static let presetCache = LanguageVersionedCache<PresetCatalog>()

    private static var presets: PresetCatalog {
        presetCache.value {
            let quiet = FanCurvePreset(
                id: "quiet",
                name: L("安静办公", "Quiet"),
                points: [
                    FanCurvePoint(id: 0, tempCelsius: 45, speedPercent: 15),
                    FanCurvePoint(id: 1, tempCelsius: 62, speedPercent: 32),
                    FanCurvePoint(id: 2, tempCelsius: 76, speedPercent: 60),
                    FanCurvePoint(id: 3, tempCelsius: 90, speedPercent: 95)
                ]
            )
            let balanced = FanCurvePreset(
                id: "balanced",
                name: L("均衡散热", "Balanced"),
                points: [
                    FanCurvePoint(id: 0, tempCelsius: 42, speedPercent: 22),
                    FanCurvePoint(id: 1, tempCelsius: 58, speedPercent: 45),
                    FanCurvePoint(id: 2, tempCelsius: 72, speedPercent: 72),
                    FanCurvePoint(id: 3, tempCelsius: 85, speedPercent: 100)
                ]
            )
            let turbo = FanCurvePreset(
                id: "turbo",
                name: L("满血强冷", "Turbo"),
                points: [
                    FanCurvePoint(id: 0, tempCelsius: 38, speedPercent: 38),
                    FanCurvePoint(id: 1, tempCelsius: 52, speedPercent: 65),
                    FanCurvePoint(id: 2, tempCelsius: 66, speedPercent: 88),
                    FanCurvePoint(id: 3, tempCelsius: 78, speedPercent: 100)
                ]
            )
            return PresetCatalog(quiet: quiet, balanced: balanced, turbo: turbo, all: [quiet, balanced, turbo])
        }
    }

    public static var quiet: FanCurvePreset { presets.quiet }
    public static var balanced: FanCurvePreset { presets.balanced }
    public static var turbo: FanCurvePreset { presets.turbo }
    public static var allPresets: [FanCurvePreset] { presets.all }
}

public struct FanMetrics: Codable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let name: String
    public let currentRpm: Int
    public let minRpm: Int
    public let maxRpm: Int
    public var targetRpm: Int?
    public var mode: FanControlMode

    public init(
        id: Int,
        name: String,
        currentRpm: Int,
        minRpm: Int,
        maxRpm: Int,
        targetRpm: Int? = nil,
        mode: FanControlMode = .auto
    ) {
        self.id = id
        self.name = name
        self.currentRpm = currentRpm
        self.minRpm = minRpm
        self.maxRpm = maxRpm
        self.targetRpm = targetRpm
        self.mode = mode
    }

    /// Normalized current fan speed percentage in `0...100`.
    public var speedPercent: Double {
        let span = max(1, maxRpm - minRpm)
        if maxRpm <= minRpm {
            return currentRpm > 0 ? 100.0 : 0.0
        }
        let ratio = Double(currentRpm - minRpm) / Double(span)
        return min(100.0, max(0.0, ratio * 100.0))
    }
}

public struct VolumeMetrics: Codable, Sendable, Equatable, Identifiable {
    public var id: String { mountPoint }
    public let name: String
    public let mountPoint: String
    public let isExternal: Bool
    public let totalBytes: UInt64
    public let freeBytes: UInt64
    public let readBytesPerSec: UInt64
    public let writeBytesPerSec: UInt64

    public init(
        name: String,
        mountPoint: String,
        isExternal: Bool,
        totalBytes: UInt64,
        freeBytes: UInt64,
        readBytesPerSec: UInt64,
        writeBytesPerSec: UInt64
    ) {
        self.name = name
        self.mountPoint = mountPoint
        self.isExternal = isExternal
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.readBytesPerSec = readBytesPerSec
        self.writeBytesPerSec = writeBytesPerSec
    }
}

public enum MediaKind: String, Codable, Sendable, Equatable {
    case none
    case music
    case video
}

public struct MediaActivity: Codable, Sendable, Equatable {
    public let kind: MediaKind
    public let appName: String
    public let title: String
    public let isPlaying: Bool

    public static let none = MediaActivity(kind: .none, appName: "", title: "", isPlaying: false)

    public init(kind: MediaKind, appName: String, title: String, isPlaying: Bool) {
        self.kind = kind
        self.appName = appName
        self.title = title
        self.isPlaying = isPlaying
    }
}

public struct ActiveAIApp: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let category: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let isWorking: Bool

    public init(id: String, displayName: String, category: String, cpuPercent: Double, memoryBytes: UInt64, isWorking: Bool) {
        self.id = id
        self.displayName = displayName
        self.category = category
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.isWorking = isWorking
    }
}

public enum ProcessSortMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case memory = "memory"
    case cpu = "cpu"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .memory: return L("按内存", "By Memory")
        case .cpu: return L("按 CPU", "By CPU")
        }
    }

    public var shortLabel: String {
        switch self {
        case .memory: return L("内存", "RAM")
        case .cpu: return "CPU"
        }
    }
}

public struct GroupedProcessMetric: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let executableName: String
    public let primaryPid: Int32
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let processCount: Int

    public init(
        id: String,
        label: String,
        executableName: String,
        primaryPid: Int32,
        cpuPercent: Double,
        memoryBytes: UInt64,
        processCount: Int
    ) {
        self.id = id
        self.label = label
        self.executableName = executableName
        self.primaryPid = primaryPid
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.processCount = max(1, processCount)
    }

    public static func sorted(_ groups: [GroupedProcessMetric], by mode: ProcessSortMode) -> [GroupedProcessMetric] {
        groups.sorted { lhs, rhs in
            switch mode {
            case .memory:
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                return lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            case .cpu:
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                return lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            }
        }
    }
}

public typealias ProcessMetric = ProcessMetrics

public struct ProcessMetrics: Codable, Sendable, Equatable, Identifiable {
    public var id: Int32 { pid }
    public let pid: Int32
    public let name: String
    public let label: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64

    public init(pid: Int32, name: String, label: String, cpuPercent: Double, memoryBytes: UInt64) {
        self.pid = pid
        self.name = name
        self.label = label
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
    }

    /// Normalizes helper/sub-process labels (e.g. `"Google Chrome Helper (Renderer)"` -> `"Google Chrome"`)
    /// so related helper PIDs aggregate cleanly under their parent application.
    public static func normalizedGroupLabel(for rawLabel: String) -> String {
        var cleaned = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return rawLabel }

        // Strip trailing parenthetical helper qualifiers such as " (Renderer)", " (GPU)", " (Plugin)", " (Alerts)"
        if let parenRange = cleaned.range(of: #"\s+\((?:Renderer|GPU|Plugin|Alerts|Utility|Network|Storage|Audio|Video)\)$"#, options: [.regularExpression, .caseInsensitive]) {
            cleaned.removeSubrange(parenRange)
        }
        // Strip trailing " Helper" suffix
        if let helperRange = cleaned.range(of: #"\s+Helper$"#, options: [.regularExpression, .caseInsensitive]) {
            cleaned.removeSubrange(helperRange)
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? rawLabel : cleaned
    }

    /// Returns a copy of `processes` sorted by the requested `ProcessSortMode`.
    public static func sorted(_ processes: [ProcessMetrics], by mode: ProcessSortMode) -> [ProcessMetrics] {
        processes.sorted { lhs, rhs in
            switch mode {
            case .memory:
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                return lhs.pid < rhs.pid
            case .cpu:
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                return lhs.pid < rhs.pid
            }
        }
    }

    /// Aggregates processes sharing the same normalized application label, summing CPU % and RAM,
    /// and sorts the grouped result by `sortBy`.
    public static func aggregatedByApp(
        _ processes: [ProcessMetrics],
        sortBy mode: ProcessSortMode
    ) -> [GroupedProcessMetric] {
        struct Accumulator {
            var displayLabel: String
            var cpuPercent: Double
            var memoryBytes: UInt64
            var processCount: Int
            var primary: ProcessMetrics
        }

        var groups: [String: Accumulator] = [:]
        groups.reserveCapacity(processes.count)

        for proc in processes {
            let normalized = normalizedGroupLabel(for: proc.label)
            let key = normalized.lowercased()

            if var acc = groups[key] {
                acc.cpuPercent += proc.cpuPercent
                let (sumMem, overflow) = acc.memoryBytes.addingReportingOverflow(proc.memoryBytes)
                acc.memoryBytes = overflow ? UInt64.max : sumMem
                acc.processCount += 1

                let isBetterPrimary: Bool = switch mode {
                case .memory:
                    proc.memoryBytes > acc.primary.memoryBytes
                        || (proc.memoryBytes == acc.primary.memoryBytes && proc.cpuPercent > acc.primary.cpuPercent)
                case .cpu:
                    proc.cpuPercent > acc.primary.cpuPercent
                        || (proc.cpuPercent == acc.primary.cpuPercent && proc.memoryBytes > acc.primary.memoryBytes)
                }
                if isBetterPrimary {
                    acc.primary = proc
                }
                groups[key] = acc
            } else {
                groups[key] = Accumulator(
                    displayLabel: normalized,
                    cpuPercent: proc.cpuPercent,
                    memoryBytes: proc.memoryBytes,
                    processCount: 1,
                    primary: proc
                )
            }
        }

        return groups.map { key, acc in
            GroupedProcessMetric(
                id: key,
                label: acc.displayLabel,
                executableName: acc.primary.name,
                primaryPid: acc.primary.pid,
                cpuPercent: (acc.cpuPercent * 10.0).rounded() / 10.0,
                memoryBytes: acc.memoryBytes,
                processCount: acc.processCount
            )
        }
        .sorted { lhs, rhs in
            switch mode {
            case .memory:
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                return lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            case .cpu:
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                return lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            }
        }
    }
}

// MARK: - Formatting Utilities

public enum ByteFormatter {
    public static func formatBytes(_ bytes: UInt64) -> String {
        let tb = 1_000_000_000_000.0
        let gb = 1_073_741_824.0
        let mb = 1_048_576.0
        let d = Double(bytes)
        if d >= tb { return String(format: "%.2f TB", d / tb) }
        if d >= gb { return String(format: "%.1f GB", d / gb) }
        if d >= mb { return String(format: "%.1f MB", d / mb) }
        return "\(bytes / 1024) KB"
    }

    public static func formatSpeed(_ bytesPerSec: UInt64) -> String {
        let mb = 1_048_576.0
        let d = Double(bytesPerSec)
        if d >= mb { return String(format: "%.1f MB/s", d / mb) }
        if d >= 1024 { return "\(bytesPerSec / 1024) KB/s" }
        return "\(bytesPerSec) B/s"
    }

    public static func formatUptime(_ seconds: Int64) -> String {
        if seconds <= 0 { return L("信号中断", "Offline") }
        let d = seconds / 86400
        let h = (seconds % 86400) / 3600
        let m = (seconds % 3600) / 60
        return L(
            String(format: "%d天 %02d时 %02d分", d, h, m),
            String(format: "%dd %02dh %02dm", d, h, m)
        )
    }
}
