import Foundation

// MARK: - Ambient White-Noise & Desktop Reach Enums

public enum AmbientSoundKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case rain
    case keyboard
    case cafe
    case roomHum

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return L("关闭", "Off")
        case .rain: return L("窗外细雨", "Window Rain")
        case .keyboard: return L("轻柔键盘", "Soft Keyboard")
        case .cafe: return L("暖屋咖啡馆", "Cozy Cafe")
        case .roomHum: return L("柔和白噪", "Gentle Hum")
        }
    }
}

public enum FloatingPetMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case miniPet
    case miniRoom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .miniPet: return L("透明小宠", "Floating Pet")
        case .miniRoom: return L("迷你暖屋", "Mini Room")
        }
    }
}

// MARK: - Pomodoro Focus State Machine

public enum PomodoroPhase: String, Codable, Sendable {
    case idle
    case focusing
    case shortBreak
    case completed

    public var displayName: String {
        switch self {
        case .idle: return L("待机", "Idle")
        case .focusing: return L("专注中", "Focusing")
        case .shortBreak: return L("小憩中", "On Break")
        case .completed: return L("已完成", "Done")
        }
    }
}

public enum PomodoroTickEvent: Equatable, Sendable {
    case none
    case focusCompleted(minutes: Int)
    case breakCompleted
}

public struct PomodoroState: Codable, Equatable, Sendable {
    public var phase: PomodoroPhase
    public var focusMinutes: Int
    public var breakMinutes: Int
    public var remainingSeconds: Int
    public var isRunning: Bool
    public var completedSessionsToday: Int

    public init(
        phase: PomodoroPhase = .idle,
        focusMinutes: Int = 25,
        breakMinutes: Int = 5,
        remainingSeconds: Int? = nil,
        isRunning: Bool = false,
        completedSessionsToday: Int = 0
    ) {
        let clampedFocus = min(120, max(1, focusMinutes))
        let clampedBreak = min(30, max(1, breakMinutes))
        self.phase = phase
        self.focusMinutes = clampedFocus
        self.breakMinutes = clampedBreak
        self.remainingSeconds = max(0, remainingSeconds ?? (clampedFocus * 60))
        self.isRunning = isRunning
        self.completedSessionsToday = max(0, completedSessionsToday)
    }

    public var formattedRemaining: String {
        let secs = max(0, remainingSeconds)
        let m = secs / 60
        let s = secs % 60
        return String(format: "%02d:%02d", m, s)
    }

    public var progress: Double {
        switch phase {
        case .idle:
            return 0.0
        case .focusing:
            let total = Double(max(1, focusMinutes * 60))
            return min(1.0, max(0.0, 1.0 - Double(remainingSeconds) / total))
        case .shortBreak:
            let total = Double(max(1, breakMinutes * 60))
            return min(1.0, max(0.0, 1.0 - Double(remainingSeconds) / total))
        case .completed:
            return 1.0
        }
    }

    public var isFocusingActive: Bool {
        phase == .focusing && isRunning
    }

    public var isBreakSleepingActive: Bool {
        phase == .shortBreak && isRunning
    }

    public mutating func startFocus(minutes: Int? = nil) {
        if let m = minutes {
            focusMinutes = min(120, max(1, m))
        }
        phase = .focusing
        remainingSeconds = focusMinutes * 60
        isRunning = true
    }

    public mutating func startBreak() {
        phase = .shortBreak
        remainingSeconds = breakMinutes * 60
        isRunning = true
    }

    public mutating func togglePause() {
        if phase == .idle || phase == .completed {
            startFocus()
        } else {
            isRunning.toggle()
        }
    }

    public mutating func reset() {
        phase = .idle
        isRunning = false
        remainingSeconds = focusMinutes * 60
    }

    @discardableResult
    public mutating func tick() -> PomodoroTickEvent {
        guard isRunning else { return .none }
        guard phase == .focusing || phase == .shortBreak else { return .none }

        if remainingSeconds > 1 {
            remainingSeconds -= 1
            return .none
        }

        remainingSeconds = 0
        isRunning = false

        switch phase {
        case .focusing:
            completedSessionsToday += 1
            phase = .completed
            return .focusCompleted(minutes: focusMinutes)
        case .shortBreak:
            phase = .idle
            remainingSeconds = focusMinutes * 60
            return .breakCompleted
        case .idle, .completed:
            return .none
        }
    }
}

// MARK: - Guardian Configuration & Store

public struct GuardianConfig: Codable, Equatable, Sendable {
    // Hardware & Long-Task Guardian Alert Switches / Thresholds
    public var highTempEnabled: Bool
    public var highTempThresholdC: Double
    public var highTempSustainedSeconds: Int
    public var memoryAlertEnabled: Bool
    public var swapThresholdGB: Double
    public var lowDiskEnabled: Bool
    public var lowDiskMinGB: Double
    public var runawayProcessEnabled: Bool
    public var runawayCpuThreshold: Double
    public var runawaySustainedSeconds: Int
    public var slowChargingEnabled: Bool
    public var longTaskEnabled: Bool
    public var longTaskBusyCpuThreshold: Double
    public var longTaskMinBusySeconds: Int
    public var longTaskIdleSettleSeconds: Int
    public var cooldownSeconds: Int

    // Desktop Reach & Focus Audio Preferences
    public var floatingPetEnabled: Bool
    public var floatingPetMode: FloatingPetMode
    public var floatingPetSnapToEdge: Bool
    public var notchCompanionEnabled: Bool
    public var notchDrawerEnabled: Bool
    public var ambientSound: AmbientSoundKind
    public var ambientVolume: Double
    public var pomodoroFocusMinutes: Int
    public var pomodoroBreakMinutes: Int

    public static let defaultConfig = GuardianConfig()

    public init(
        highTempEnabled: Bool = true,
        highTempThresholdC: Double = 88.0,
        highTempSustainedSeconds: Int = 30,
        memoryAlertEnabled: Bool = true,
        swapThresholdGB: Double = 8.0,
        lowDiskEnabled: Bool = true,
        lowDiskMinGB: Double = 10.0,
        runawayProcessEnabled: Bool = true,
        runawayCpuThreshold: Double = 180.0,
        runawaySustainedSeconds: Int = 30,
        slowChargingEnabled: Bool = true,
        longTaskEnabled: Bool = true,
        longTaskBusyCpuThreshold: Double = 45.0,
        longTaskMinBusySeconds: Int = 45,
        longTaskIdleSettleSeconds: Int = 15,
        cooldownSeconds: Int = 300,
        floatingPetEnabled: Bool = false,
        floatingPetMode: FloatingPetMode = .miniPet,
        floatingPetSnapToEdge: Bool = true,
        notchCompanionEnabled: Bool = false,
        notchDrawerEnabled: Bool = false,
        ambientSound: AmbientSoundKind = .off,
        ambientVolume: Double = 0.45,
        pomodoroFocusMinutes: Int = 25,
        pomodoroBreakMinutes: Int = 5
    ) {
        self.highTempEnabled = highTempEnabled
        self.highTempThresholdC = min(105.0, max(55.0, highTempThresholdC))
        self.highTempSustainedSeconds = max(1, highTempSustainedSeconds)
        self.memoryAlertEnabled = memoryAlertEnabled
        self.swapThresholdGB = max(1.0, swapThresholdGB)
        self.lowDiskEnabled = lowDiskEnabled
        self.lowDiskMinGB = max(1.0, lowDiskMinGB)
        self.runawayProcessEnabled = runawayProcessEnabled
        self.runawayCpuThreshold = max(50.0, runawayCpuThreshold)
        self.runawaySustainedSeconds = max(1, runawaySustainedSeconds)
        self.slowChargingEnabled = slowChargingEnabled
        self.longTaskEnabled = longTaskEnabled
        self.longTaskBusyCpuThreshold = max(15.0, longTaskBusyCpuThreshold)
        self.longTaskMinBusySeconds = max(5, longTaskMinBusySeconds)
        self.longTaskIdleSettleSeconds = max(3, longTaskIdleSettleSeconds)
        self.cooldownSeconds = max(0, cooldownSeconds)
        self.floatingPetEnabled = floatingPetEnabled
        self.floatingPetMode = floatingPetMode
        self.floatingPetSnapToEdge = floatingPetSnapToEdge
        self.notchCompanionEnabled = notchCompanionEnabled
        self.notchDrawerEnabled = notchDrawerEnabled
        self.ambientSound = ambientSound
        self.ambientVolume = min(1.0, max(0.0, ambientVolume))
        self.pomodoroFocusMinutes = min(120, max(1, pomodoroFocusMinutes))
        self.pomodoroBreakMinutes = min(30, max(1, pomodoroBreakMinutes))
    }

    private enum CodingKeys: String, CodingKey {
        case highTempEnabled, highTempThresholdC, highTempSustainedSeconds
        case memoryAlertEnabled, swapThresholdGB
        case lowDiskEnabled, lowDiskMinGB
        case runawayProcessEnabled, runawayCpuThreshold, runawaySustainedSeconds
        case slowChargingEnabled
        case longTaskEnabled, longTaskBusyCpuThreshold, longTaskMinBusySeconds, longTaskIdleSettleSeconds
        case cooldownSeconds
        case floatingPetEnabled, floatingPetMode, floatingPetSnapToEdge
        case notchCompanionEnabled, notchDrawerEnabled
        case ambientSound, ambientVolume
        case pomodoroFocusMinutes, pomodoroBreakMinutes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            highTempEnabled: try c.decodeIfPresent(Bool.self, forKey: .highTempEnabled) ?? true,
            highTempThresholdC: try c.decodeIfPresent(Double.self, forKey: .highTempThresholdC) ?? 88.0,
            highTempSustainedSeconds: try c.decodeIfPresent(Int.self, forKey: .highTempSustainedSeconds) ?? 30,
            memoryAlertEnabled: try c.decodeIfPresent(Bool.self, forKey: .memoryAlertEnabled) ?? true,
            swapThresholdGB: try c.decodeIfPresent(Double.self, forKey: .swapThresholdGB) ?? 8.0,
            lowDiskEnabled: try c.decodeIfPresent(Bool.self, forKey: .lowDiskEnabled) ?? true,
            lowDiskMinGB: try c.decodeIfPresent(Double.self, forKey: .lowDiskMinGB) ?? 10.0,
            runawayProcessEnabled: try c.decodeIfPresent(Bool.self, forKey: .runawayProcessEnabled) ?? true,
            runawayCpuThreshold: try c.decodeIfPresent(Double.self, forKey: .runawayCpuThreshold) ?? 180.0,
            runawaySustainedSeconds: try c.decodeIfPresent(Int.self, forKey: .runawaySustainedSeconds) ?? 30,
            slowChargingEnabled: try c.decodeIfPresent(Bool.self, forKey: .slowChargingEnabled) ?? true,
            longTaskEnabled: try c.decodeIfPresent(Bool.self, forKey: .longTaskEnabled) ?? true,
            longTaskBusyCpuThreshold: try c.decodeIfPresent(Double.self, forKey: .longTaskBusyCpuThreshold) ?? 45.0,
            longTaskMinBusySeconds: try c.decodeIfPresent(Int.self, forKey: .longTaskMinBusySeconds) ?? 45,
            longTaskIdleSettleSeconds: try c.decodeIfPresent(Int.self, forKey: .longTaskIdleSettleSeconds) ?? 15,
            cooldownSeconds: try c.decodeIfPresent(Int.self, forKey: .cooldownSeconds) ?? 300,
            floatingPetEnabled: try c.decodeIfPresent(Bool.self, forKey: .floatingPetEnabled) ?? false,
            floatingPetMode: try c.decodeIfPresent(FloatingPetMode.self, forKey: .floatingPetMode) ?? .miniPet,
            floatingPetSnapToEdge: try c.decodeIfPresent(Bool.self, forKey: .floatingPetSnapToEdge) ?? true,
            notchCompanionEnabled: try c.decodeIfPresent(Bool.self, forKey: .notchCompanionEnabled) ?? false,
            notchDrawerEnabled: try c.decodeIfPresent(Bool.self, forKey: .notchDrawerEnabled) ?? false,
            ambientSound: try c.decodeIfPresent(AmbientSoundKind.self, forKey: .ambientSound) ?? .off,
            ambientVolume: try c.decodeIfPresent(Double.self, forKey: .ambientVolume) ?? 0.45,
            pomodoroFocusMinutes: try c.decodeIfPresent(Int.self, forKey: .pomodoroFocusMinutes) ?? 25,
            pomodoroBreakMinutes: try c.decodeIfPresent(Int.self, forKey: .pomodoroBreakMinutes) ?? 5
        )
    }
}

/// Thread-safe persistent store for `GuardianConfig`.
/// Defaults to `~/Library/Application Support/PawStat/guardian_config_v1.json` and degrades
/// gracefully on sandbox or disk errors without crashing.
public final class GuardianConfigStore: @unchecked Sendable {
    public static var defaultStorageURL: URL {
        FileManager.pawStatApplicationSupportDirectory
            .appendingPathComponent("guardian_config_v1.json", isDirectory: false)
    }

    public let storageURL: URL
    private let lock = NSLock()

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL
    }

    public func load() -> GuardianConfig {
        lock.lock()
        defer { lock.unlock() }

        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path) else {
            return .defaultConfig
        }
        do {
            let data = try Data(contentsOf: storageURL)
            return try JSONDecoder().decode(GuardianConfig.self, from: data)
        } catch {
            return .defaultConfig
        }
    }

    public func save(_ config: GuardianConfig) {
        lock.lock()
        defer { lock.unlock() }

        do {
            let fm = FileManager.default
            let parentDir = storageURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: parentDir.path) {
                try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(config)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Gracefully ignore sandbox/filesystem errors without crashing.
        }
    }
}

// MARK: - Guardian Alerts & Long-Task Completion Engine

public enum GuardianAlertKind: String, Codable, CaseIterable, Sendable {
    case highTemp
    case memoryPressure
    case lowDisk
    case runawayProcess
    case slowCharging
    case longTaskCompleted
    case pomodoroCompleted
}

public enum GuardianAlertSeverity: String, Codable, Sendable {
    case info
    case warning
    case critical
}

public struct GuardianAlertEvent: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: GuardianAlertKind
    public let title: String
    public let message: String
    public let severity: GuardianAlertSeverity
    public let timestamp: Int64
    public let relatedAppName: String?
    public let durationSeconds: Int?

    public init(
        id: String = UUID().uuidString,
        kind: GuardianAlertKind,
        title: String,
        message: String,
        severity: GuardianAlertSeverity,
        timestamp: Int64,
        relatedAppName: String? = nil,
        durationSeconds: Int? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.severity = severity
        self.timestamp = timestamp
        self.relatedAppName = relatedAppName
        self.durationSeconds = durationSeconds
    }
}

/// Pure, thread-safe hardware guardian & long-task completion monitor with sustained-duration
/// filtering and per-category cooldowns to eliminate false positives and notification spam.
public final class GuardianAlertEngine: @unchecked Sendable {
    private struct TrackedLongTask {
        let key: String
        var appName: String
        var busySeconds: Int
        var idleSince: Int64?
        var lastBusyAt: Int64
    }

    public static let longTaskKeywords: [(keyword: String, displayName: String)] = [
        ("xcodebuild", "xcodebuild"),
        ("swift-frontend", "swift-frontend"),
        ("swiftc", "swiftc"),
        ("clang", "clang"),
        ("ffmpeg", "FFmpeg"),
        ("ollama", "Ollama"),
        ("llama", "llama-server"),
        ("mlx", "MLX LM"),
        ("python", "Python"),
        ("cargo", "Cargo"),
        ("rustc", "rustc"),
        ("gradle", "Gradle"),
        ("docker", "Docker"),
        ("handbrake", "HandBrake"),
        ("blender", "Blender"),
        ("node", "Node.js")
    ]

    private let lock = NSLock()
    private var lastEvaluatedAt: Int64?
    private var highTempStartAt: Int64?
    private var runawayStartByPid: [Int32: Int64] = [:]
    private var trackedLongTasks: [String: TrackedLongTask] = [:]
    private var lastFiredAtByKind: [GuardianAlertKind: Int64] = [:]

    public init() {}

    /// Returns the primary currently monitored long-running build/render/AI task (if any).
    public var activeLongTaskSummary: (appName: String, busySeconds: Int)? {
        lock.lock()
        defer { lock.unlock() }

        let active = trackedLongTasks.values
            .filter { $0.busySeconds >= 5 }
            .max { lhs, rhs in lhs.busySeconds < rhs.busySeconds }
        guard let top = active else { return nil }
        return (appName: top.appName, busySeconds: top.busySeconds)
    }

    /// Resets all sustained timers, tracked tasks, and alert cooldowns.
    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        lastEvaluatedAt = nil
        highTempStartAt = nil
        runawayStartByPid.removeAll()
        trackedLongTasks.removeAll()
        lastFiredAtByKind.removeAll()
    }

    /// Evaluates a telemetry snapshot against `GuardianConfig` at epoch timestamp `now`.
    public func evaluate(
        snapshot: PawStatSnapshot,
        config: GuardianConfig,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [GuardianAlertEvent] {
        lock.lock()
        defer { lock.unlock() }

        // Compute elapsed dt; reset transient state if resuming after sleep (> 120s gap)
        let dt: Int
        if let prev = lastEvaluatedAt {
            let rawDelta = now - prev
            if rawDelta > 120 || rawDelta < 0 {
                highTempStartAt = nil
                runawayStartByPid.removeAll()
                trackedLongTasks.removeAll()
                dt = 1
            } else {
                dt = max(1, Int(rawDelta))
            }
        } else {
            dt = 1
        }
        lastEvaluatedAt = now

        var events: [GuardianAlertEvent] = []

        // 1. Sustained High SoC Temperature
        if config.highTempEnabled {
            let temp = snapshot.thermal.socCelsius
            if temp >= config.highTempThresholdC {
                if highTempStartAt == nil {
                    highTempStartAt = now
                }
                let sustained = Int(now - (highTempStartAt ?? now))
                if sustained >= config.highTempSustainedSeconds,
                   canFireLocked(.highTemp, now: now, cooldown: config.cooldownSeconds) {
                    recordFireLocked(.highTemp, now: now)
                    events.append(GuardianAlertEvent(
                        kind: .highTemp,
                        title: L("芯片持续高温 · \(Int(round(temp)))°C", "Sustained High SoC Temp · \(Int(round(temp)))°C"),
                        message: L(
                            "SoC 温度已连续 \(sustained) 秒 ≥ \(Int(round(config.highTempThresholdC)))°C，建议检查散热或拉高风扇曲线。",
                            "SoC temperature has stayed ≥ \(Int(round(config.highTempThresholdC)))°C for \(sustained)s. Check airflow or raise the fan curve."
                        ),
                        severity: temp >= 95.0 ? .critical : .warning,
                        timestamp: now
                    ))
                }
            } else {
                highTempStartAt = nil
            }
        } else {
            highTempStartAt = nil
        }

        // 2. Memory Pressure / High Swap
        if config.memoryAlertEnabled {
            let swapGB = Double(snapshot.memory.swapUsedBytes) / 1_073_741_824.0
            let isCriticalPressure = snapshot.memory.pressure == .critical
            if isCriticalPressure || swapGB >= config.swapThresholdGB {
                if canFireLocked(.memoryPressure, now: now, cooldown: config.cooldownSeconds) {
                    recordFireLocked(.memoryPressure, now: now)
                    let swapStr = String(format: "%.1f GB", swapGB)
                    let thresholdStr = String(format: "%.0f", config.swapThresholdGB)
                    let msg = isCriticalPressure
                        ? L(
                            "系统内存压力已进入告急状态（Swap \(swapStr)），建议清理空闲大内存标签页或应用。",
                            "System memory pressure is critical (Swap \(swapStr)). Consider closing idle memory-heavy tabs or apps."
                        )
                        : L(
                            "系统 Swap 交换空间已达 \(swapStr)（阈值 \(thresholdStr) GB），建议释放部分内存。",
                            "System swap usage reached \(swapStr) (threshold \(thresholdStr) GB). Consider freeing up some memory."
                        )
                    events.append(GuardianAlertEvent(
                        kind: .memoryPressure,
                        title: isCriticalPressure
                            ? L("内存压力告急", "Critical Memory Pressure")
                            : L("Swap 占用偏高 · \(swapStr)", "High Swap Usage · \(swapStr)"),
                        message: msg,
                        severity: isCriticalPressure ? .critical : .warning,
                        timestamp: now
                    ))
                }
            }
        }

        // 3. Low Disk Space
        if config.lowDiskEnabled {
            let lowVol = snapshot.volumes
                .filter { $0.totalBytes > 0 }
                .min { $0.freeBytes < $1.freeBytes }
            if let vol = lowVol {
                let freeGB = Double(vol.freeBytes) / 1_073_741_824.0
                if freeGB < config.lowDiskMinGB,
                   canFireLocked(.lowDisk, now: now, cooldown: config.cooldownSeconds) {
                    recordFireLocked(.lowDisk, now: now)
                    let freeStr = String(format: "%.1f GB", freeGB)
                    let minStr = String(format: "%.0f", config.lowDiskMinGB)
                    events.append(GuardianAlertEvent(
                        kind: .lowDisk,
                        title: L("磁盘空间不足 · \(vol.name)", "Low Disk Space · \(vol.name)"),
                        message: L(
                            "磁盘「\(vol.name)」剩余空间仅 \(freeStr)（低于 \(minStr) GB），请及时清理缓存或大文件。",
                            "Volume \"\(vol.name)\" has only \(freeStr) free (below \(minStr) GB). Clear caches or large files soon."
                        ),
                        severity: freeGB < 3.0 ? .critical : .warning,
                        timestamp: now,
                        relatedAppName: vol.name
                    ))
                }
            }
        }

        // 4. Sustained Runaway Single Process
        if config.runawayProcessEnabled {
            var hotPids: Set<Int32> = []
            var candidateToAlert: ProcessMetrics?

            for proc in snapshot.topProcesses where proc.cpuPercent >= config.runawayCpuThreshold {
                hotPids.insert(proc.pid)
                if runawayStartByPid[proc.pid] == nil {
                    runawayStartByPid[proc.pid] = now
                }
                let sustained = Int(now - (runawayStartByPid[proc.pid] ?? now))
                if sustained >= config.runawaySustainedSeconds {
                    if candidateToAlert == nil || proc.cpuPercent > candidateToAlert!.cpuPercent {
                        candidateToAlert = proc
                    }
                }
            }
            // Prune PIDs that cooled down
            runawayStartByPid = runawayStartByPid.filter { hotPids.contains($0.key) }

            if let offender = candidateToAlert,
               canFireLocked(.runawayProcess, now: now, cooldown: config.cooldownSeconds) {
                recordFireLocked(.runawayProcess, now: now)
                let sustained = Int(now - (runawayStartByPid[offender.pid] ?? now))
                events.append(GuardianAlertEvent(
                    kind: .runawayProcess,
                    title: L("进程持续高占 · \(offender.label)", "Runaway Process · \(offender.label)"),
                    message: L(
                        "「\(offender.label)」(PID \(offender.pid)) 已连续 \(sustained) 秒 CPU 占用 \(Int(round(offender.cpuPercent)))%，可前往硬件详情确认或温和退出。",
                        "\"\(offender.label)\" (PID \(offender.pid)) has held \(Int(round(offender.cpuPercent)))% CPU for \(sustained)s. Review or quit it in Hardware Details."
                    ),
                    severity: .warning,
                    timestamp: now,
                    relatedAppName: offender.label
                ))
            }
        } else {
            runawayStartByPid.removeAll()
        }

        // 5. Slow / Underpowered Charging
        if config.slowChargingEnabled, let bat = snapshot.battery {
            let underpoweredAdapter = bat.isPluggedIn && (bat.adapterWatts ?? 0) > 0 && (bat.adapterWatts ?? 999) < 20
            let drainingWhilePlugged = bat.isPluggedIn && !bat.isCharging && bat.chargePercent < 95 && snapshot.power.totalWatts > 18.0
            if underpoweredAdapter || drainingWhilePlugged {
                if canFireLocked(.slowCharging, now: now, cooldown: config.cooldownSeconds) {
                    recordFireLocked(.slowCharging, now: now)
                    let msg: String
                    if underpoweredAdapter, let w = bat.adapterWatts {
                        msg = L(
                            "当前电源适配器功率仅 \(w)W，高负载下可能供电不足或掉电。",
                            "Current power adapter is only \(w)W and may drain under heavy load."
                        )
                    } else {
                        let wattsStr = String(format: "%.1f", snapshot.power.totalWatts)
                        msg = L(
                            "已插电但电池电量 \(bat.chargePercent)% 且整机功耗 \(wattsStr)W，电源功率可能偏低。",
                            "Plugged in at \(bat.chargePercent)% battery while drawing \(wattsStr)W — your charger wattage may be too low."
                        )
                    }
                    events.append(GuardianAlertEvent(
                        kind: .slowCharging,
                        title: L("低瓦供电提醒", "Low-Wattage Charging"),
                        message: msg,
                        severity: .warning,
                        timestamp: now
                    ))
                }
            }
        }

        // 6. Long-Task Completion Monitor (xcodebuild / ffmpeg / ollama / swiftc / cargo / etc.)
        if config.longTaskEnabled {
            let taskCpuByKey = aggregateLongTaskCPU(snapshot: snapshot)

            // Update busy timers for all observed matching tasks
            for (key, info) in taskCpuByKey {
                if info.cpu >= config.longTaskBusyCpuThreshold {
                    if var existing = trackedLongTasks[key] {
                        existing.busySeconds += dt
                        existing.idleSince = nil
                        existing.lastBusyAt = now
                        trackedLongTasks[key] = existing
                    } else {
                        trackedLongTasks[key] = TrackedLongTask(
                            key: key,
                            appName: info.displayName,
                            busySeconds: dt,
                            idleSince: nil,
                            lastBusyAt: now
                        )
                    }
                }
            }

            // Check idle settle & completion for all tracked tasks
            var completedKeys: [String] = []
            for (key, var task) in trackedLongTasks {
                let currentCpu = taskCpuByKey[key]?.cpu ?? 0.0
                if currentCpu < 10.0 {
                    if task.busySeconds >= config.longTaskMinBusySeconds {
                        if task.idleSince == nil {
                            task.idleSince = now
                        }
                        let idleElapsed = Int(now - (task.idleSince ?? now))
                        if idleElapsed >= config.longTaskIdleSettleSeconds {
                            completedKeys.append(key)
                            if canFireLocked(.longTaskCompleted, now: now, cooldown: config.cooldownSeconds) {
                                recordFireLocked(.longTaskCompleted, now: now)
                                let durStr = Self.formatDuration(task.busySeconds)
                                events.append(GuardianAlertEvent(
                                    kind: .longTaskCompleted,
                                    title: L("长任务完成 · \(task.appName)", "Long Task Finished · \(task.appName)"),
                                    message: L(
                                        "\(task.appName) 连续高负载运行 \(durStr) 后已顺利完成，宠物举起小旗报喜啦！",
                                        "\(task.appName) wrapped up after \(durStr) of heavy load — your buddy is waving a tiny victory flag!"
                                    ),
                                    severity: .info,
                                    timestamp: now,
                                    relatedAppName: task.appName,
                                    durationSeconds: task.busySeconds
                                ))
                            }
                        } else {
                            trackedLongTasks[key] = task
                        }
                    } else {
                        // Brief spike below longTaskMinBusySeconds: expire quietly after 10s idle
                        if task.idleSince == nil {
                            task.idleSince = now
                        }
                        if Int(now - (task.idleSince ?? now)) >= 10 {
                            completedKeys.append(key)
                        } else {
                            trackedLongTasks[key] = task
                        }
                    }
                } else {
                    // Still moderately active (>= 10%): keep alive without incrementing idle settle
                    task.idleSince = nil
                    trackedLongTasks[key] = task
                }
            }
            for key in completedKeys {
                trackedLongTasks.removeValue(forKey: key)
            }
        } else {
            trackedLongTasks.removeAll()
        }

        return events
    }

    // MARK: - Internal Helpers (Caller Holds Lock)

    private func canFireLocked(_ kind: GuardianAlertKind, now: Int64, cooldown: Int) -> Bool {
        guard let last = lastFiredAtByKind[kind] else { return true }
        return (now - last) >= Int64(max(0, cooldown))
    }

    private func recordFireLocked(_ kind: GuardianAlertKind, now: Int64) {
        lastFiredAtByKind[kind] = now
    }

    private func aggregateLongTaskCPU(snapshot: PawStatSnapshot) -> [String: (displayName: String, cpu: Double)] {
        var totals: [String: (displayName: String, cpu: Double)] = [:]

        for proc in snapshot.topProcesses {
            let haystack = "\(proc.name) \(proc.label)".lowercased()
            if let rule = Self.longTaskKeywords.first(where: { haystack.contains($0.keyword) }) {
                let prev = totals[rule.keyword]?.cpu ?? 0
                totals[rule.keyword] = (displayName: rule.displayName, cpu: prev + proc.cpuPercent)
            }
        }

        // Supplement from activeAIApps if a matching local LLM / build tool wasn't in topProcesses
        for ai in snapshot.activeAIApps {
            let haystack = "\(ai.id) \(ai.displayName)".lowercased()
            if let rule = Self.longTaskKeywords.first(where: { haystack.contains($0.keyword) }) {
                if totals[rule.keyword] == nil {
                    totals[rule.keyword] = (displayName: rule.displayName, cpu: ai.cpuPercent)
                }
            }
        }

        return totals
    }

    public static func formatDuration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let m = s / 60
        let rem = s % 60
        if m > 0 {
            return L("\(m) 分 \(rem) 秒", "\(m)m \(rem)s")
        }
        return L("\(rem) 秒", "\(rem)s")
    }
}
