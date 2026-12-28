#if os(macOS)
import Foundation
import PawStatCore

// MARK: - FanControlState (Persisted User Preference)

public struct FanControlState: Codable, Sendable, Equatable {
    public var mode: FanControlMode
    public var manualPercent: Double
    public var curvePoints: [FanCurvePoint]
    public var writeStatusMessage: String

    public static var defaultState: FanControlState { FanControlState() }

    public init(
        mode: FanControlMode = .auto,
        manualPercent: Double = 45.0,
        curvePoints: [FanCurvePoint] = FanCurvePreset.balanced.points,
        writeStatusMessage: String = L("系统自动温控", "System Auto")
    ) {
        self.mode = mode
        self.manualPercent = min(100.0, max(0.0, manualPercent))
        self.curvePoints = curvePoints.isEmpty ? FanCurvePreset.balanced.points : curvePoints
        self.writeStatusMessage = writeStatusMessage
    }
}

// MARK: - FanControlEngine

/// Zero-root fan curve evaluator, SMC fan target dispatcher, and JSON preference store.
public final class FanControlEngine: @unchecked Sendable {
    public static var defaultStorageURL: URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PawStat", isDirectory: true)
            .appendingPathComponent("fan_control_v1.json", isDirectory: false)
    }

    public let storageURL: URL
    public let helperClient: FanHelperClient
    private let smcReader: SMCReader
    private let lock = NSLock()
    private var lastAppliedMode: FanControlMode = .auto
    private var lastWriteTargets: [Int: Int] = [:]
    private var lastWriteResult: SMCWriteStatus?
    private var lastWriteTimestamp: TimeInterval = 0

    public init(
        storageURL: URL? = nil,
        smcReader: SMCReader = SMCReader(),
        helperClient: FanHelperClient = FanHelperClient()
    ) {
        self.storageURL = storageURL ?? Self.defaultStorageURL
        self.smcReader = smcReader
        self.helperClient = helperClient
    }

    /// Forces the next `apply(...)` call to re-dispatch SMC commands (e.g. right after installing Helper).
    public func invalidateDispatchCache() {
        lock.lock()
        lastWriteTargets.removeAll()
        lastWriteResult = nil
        lastWriteTimestamp = 0
        lock.unlock()
    }

    /// Safely returns all fans to macOS automatic control via Helper (or direct SMC) on app exit.
    public func restoreSystemAuto() {
        lock.lock()
        let wasOverriding = lastAppliedMode != .auto
        lastAppliedMode = .auto
        lastWriteTargets.removeAll()
        lastWriteResult = nil
        lastWriteTimestamp = 0
        lock.unlock()

        if wasOverriding {
            if helperClient.isReady() {
                _ = helperClient.resetAuto()
            } else {
                _ = smcReader.resetAllFansAuto()
            }
        }
    }

    // MARK: - Piecewise-Linear Curve Evaluation

    /// Evaluates a piecewise-linear temperature-to-fan-speed curve.
    /// Points are sorted by `tempCelsius` ascending; temperatures outside the curve endpoints
    /// clamp cleanly to the first/last control point, and outputs are clamped to `0...100`.
    public static func evaluateCurvePercent(tempCelsius: Double, points: [FanCurvePoint]) -> Double {
        guard !points.isEmpty else { return 0.0 }

        let sorted = points.sorted { lhs, rhs in
            if lhs.tempCelsius == rhs.tempCelsius {
                return lhs.id < rhs.id
            }
            return lhs.tempCelsius < rhs.tempCelsius
        }

        if let first = sorted.first, tempCelsius <= first.tempCelsius {
            return clampPercent(first.speedPercent)
        }
        if let last = sorted.last, tempCelsius >= last.tempCelsius {
            return clampPercent(last.speedPercent)
        }

        for idx in 0..<(sorted.count - 1) {
            let p0 = sorted[idx]
            let p1 = sorted[idx + 1]
            if tempCelsius >= p0.tempCelsius && tempCelsius <= p1.tempCelsius {
                let dt = p1.tempCelsius - p0.tempCelsius
                guard dt > 1e-9 else {
                    return clampPercent(p1.speedPercent)
                }
                let ratio = (tempCelsius - p0.tempCelsius) / dt
                let interpolated = p0.speedPercent + ratio * (p1.speedPercent - p0.speedPercent)
                return clampPercent(interpolated)
            }
        }

        return clampPercent(sorted.last?.speedPercent ?? 0.0)
    }

    /// Instance convenience wrapper for `FanControlEngine.evaluateCurvePercent(tempCelsius:points:)`.
    public func evaluateCurvePercent(tempCelsius: Double, points: [FanCurvePoint]) -> Double {
        Self.evaluateCurvePercent(tempCelsius: tempCelsius, points: points)
    }

    // MARK: - Apply Fan Control Policy

    /// Computes exact per-fan target RPMs for the active mode, dispatches writes via the optional
    /// PawStatFanHelper daemon when installed, and returns updated `FanMetrics`, live status message,
    /// and live `helperReady` state atomically so UI status & banner never drift out of sync.
    public func apply(
        state: FanControlState,
        currentTempCelsius: Double,
        fans: [FanMetrics]
    ) -> (updatedFans: [FanMetrics], statusMessage: String, helperReady: Bool) {
        let helperReady = helperClient.isReady()

        guard !fans.isEmpty else {
            lock.lock()
            lastAppliedMode = state.mode
            lastWriteTargets.removeAll()
            lock.unlock()
            return ([], L("当前设备无内置风扇（被动散热）", "No internal fan (passive cooling)"), helperReady)
        }

        switch state.mode {
        case .auto:
            lock.lock()
            let needsReset = lastAppliedMode != .auto
            lastAppliedMode = .auto
            lastWriteTargets.removeAll()
            lastWriteResult = nil
            lastWriteTimestamp = 0
            lock.unlock()

            if needsReset {
                if helperReady {
                    _ = helperClient.resetAuto()
                } else {
                    _ = smcReader.resetAllFansAuto()
                }
            }

            let updated = fans.map { fan in
                FanMetrics(
                    id: fan.id,
                    name: fan.name,
                    currentRpm: fan.currentRpm,
                    minRpm: fan.minRpm,
                    maxRpm: fan.maxRpm,
                    targetRpm: nil,
                    mode: .auto
                )
            }
            return (updated, helperReady ? L("Helper 已就绪 · 系统自动温控", "Helper Ready · System Auto") : L("系统自动温控", "System Auto"), helperReady)

        case .manual, .curve:
            let pct: Double = switch state.mode {
            case .manual:
                Self.clampPercent(state.manualPercent)
            case .curve:
                Self.evaluateCurvePercent(tempCelsius: currentTempCelsius, points: state.curvePoints)
            case .auto:
                0
            }

            var updatedFans: [FanMetrics] = []
            updatedFans.reserveCapacity(fans.count)

            var desiredTargets: [Int: Int] = [:]
            for fan in fans {
                let span = max(0, fan.maxRpm - fan.minRpm)
                let target = Int(round(Double(fan.minRpm) + (pct / 100.0) * Double(span)))
                let clampedTarget = min(fan.maxRpm, max(fan.minRpm, target))
                desiredTargets[fan.id] = clampedTarget

                updatedFans.append(FanMetrics(
                    id: fan.id,
                    name: fan.name,
                    currentRpm: fan.currentRpm,
                    minRpm: fan.minRpm,
                    maxRpm: fan.maxRpm,
                    targetRpm: clampedTarget,
                    mode: state.mode
                ))
            }

            // Re-dispatch immediately if:
            // - mode changed,
            // - target changed by >= 25 RPM,
            // - 10s watchdog heartbeat is due,
            // - OR Helper just became available after a previous non-applied result!
            let now = Date().timeIntervalSince1970
            lock.lock()
            let modeChanged = lastAppliedMode != state.mode
            let targetChanged = desiredTargets.contains { fanId, newRpm in
                guard let prev = lastWriteTargets[fanId] else { return true }
                return abs(prev - newRpm) >= 25
            }
            let heartbeatDue = (now - lastWriteTimestamp) >= 10.0
            let cachedStatus = lastWriteResult
            let helperBecameReady = helperReady && cachedStatus != .applied
            let helperLost = !helperReady && cachedStatus == .applied
            lock.unlock()

            let resolvedStatus: SMCWriteStatus
            if modeChanged || targetChanged || heartbeatDue || cachedStatus == nil || helperBecameReady || helperLost {
                var allApplied = true
                var sawPrivilegeDenied = false

                for fan in updatedFans {
                    guard let target = fan.targetRpm else { continue }
                    if helperReady {
                        if let resp = helperClient.setFan(index: fan.id, targetRpm: target), resp.ok {
                            continue
                        } else {
                            allApplied = false
                            sawPrivilegeDenied = true
                        }
                    } else {
                        switch smcReader.writeFanTarget(fanIndex: fan.id, targetRpm: target) {
                        case .success:
                            break
                        case .failure(.requiresPrivilege):
                            allApplied = false
                            sawPrivilegeDenied = true
                        case .failure(.unsupported):
                            allApplied = false
                        case .failure(.applied):
                            break
                        }
                    }
                }

                if allApplied {
                    resolvedStatus = .applied
                } else if sawPrivilegeDenied {
                    resolvedStatus = .requiresPrivilege
                } else {
                    resolvedStatus = .unsupported
                }

                lock.lock()
                lastAppliedMode = state.mode
                lastWriteTargets = desiredTargets
                lastWriteResult = resolvedStatus
                lastWriteTimestamp = now
                lock.unlock()
            } else {
                resolvedStatus = cachedStatus ?? .unsupported
            }

            let message: String = switch resolvedStatus {
            case .applied:
                L("Helper 运行中 · 已写入 SMC 实时控速", "Helper Active · SMC Fan Control Live")
            case .requiresPrivilege, .unsupported:
                helperReady ? L("Helper 已连接 · 正在同步 SMC 转速", "Helper Connected · Syncing SMC Speed") : L("安装风扇控制 Helper 后立即生效", "Install Fan Helper to apply immediately")
            }

            return (updatedFans, message, helperReady)
        }
    }

    // MARK: - Persistence (Graceful on Sandbox / Disk Errors)

    public func load() -> FanControlState {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path) else {
            return .defaultState
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoded = try JSONDecoder().decode(FanControlState.self, from: data)
            return FanControlState(
                mode: decoded.mode,
                manualPercent: decoded.manualPercent,
                curvePoints: decoded.curvePoints,
                writeStatusMessage: decoded.writeStatusMessage
            )
        } catch {
            return .defaultState
        }
    }

    public func save(_ state: FanControlState) {
        do {
            let fm = FileManager.default
            let dir = storageURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(state)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Gracefully ignore sandbox/filesystem errors without crashing.
        }
    }

    private static func clampPercent(_ value: Double) -> Double {
        min(100.0, max(0.0, value))
    }
}
#endif
