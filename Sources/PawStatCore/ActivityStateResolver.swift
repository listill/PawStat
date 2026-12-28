import Foundation

// MARK: - Priority State Machine (matches docs/TELEMETRY_SPEC.md)

public struct ActivityStateResolver: Sendable {
    public static let networkBurstThresholdBytesPerSec: UInt64 = 10_485_760 // 10 MB/s
    /// Higher sustained threshold required before `.networkBurst` interrupts active `.watchingVideo`
    /// so normal 4K video buffering bursts never flicker the pet away from watching video.
    public static let networkBurstInterruptVideoThresholdBytesPerSec: UInt64 = 18_874_368 // 18 MB/s
    public static let overheatThresholdCelsius: Double = 80.0
    public static let localLLMGPUThreshold: Double = 55.0
    public static let heavyBuildCPUThreshold: Double = 75.0

    private static let llmAppIds: Set<String> = ["ollama", "mlx", "llama", "llama-server", "lmstudio"]
    private static let codingAppIds: Set<String> = ["openclaw", "claude", "codex", "cursor", "antigravity"]
    private static let buildAppIds: Set<String> = ["xcodebuild", "cargo", "docker", "orbstack", "ffmpeg", "swift-frontend"]

    /// Resolves the canonical `PetActivityState` according to the strict priority hierarchy.
    public static func resolve(
        cpu: CPUMetrics,
        gpu: GPUMetrics,
        memory: MemoryMetrics,
        thermal: ThermalMetrics,
        network: NetworkMetrics,
        media: MediaActivity,
        activeAIApps: [ActiveAIApp],
        isOffline: Bool = false,
        sustainedNetworkBurst: Bool = false
    ) -> PetActivityState {
        // 1. Offline
        if isOffline { return .offline }

        // 2. Overheat or Critical Memory Pressure
        if thermal.socCelsius >= overheatThresholdCelsius || memory.pressure == .critical {
            return .overheatOrMemAlert
        }

        // 3. Local LLM inference
        let hasWorkingLLM = activeAIApps.contains { $0.isWorking && llmAppIds.contains($0.id.lowercased()) }
        if gpu.utilizationPercent >= localLLMGPUThreshold || hasWorkingLLM {
            return .localLLM
        }

        // 4. AI Coding agents
        let hasWorkingCoding = activeAIApps.contains { $0.isWorking && codingAppIds.contains($0.id.lowercased()) }
        if hasWorkingCoding {
            return .aiCoding
        }

        // 5. Heavy build / container / media transcode
        let hasWorkingBuild = activeAIApps.contains { $0.isWorking && buildAppIds.contains($0.id.lowercased()) }
        if cpu.totalPercent >= heavyBuildCPUThreshold || hasWorkingBuild {
            return .heavyBuild
        }

        // 6. Network burst vs Video playback:
        //    When watching video, only interrupt for a sustained >= 18 MB/s burst (3+ consecutive ticks).
        let totalNetBytes = network.rxBytesPerSec &+ network.txBytesPerSec
        if media.isPlaying && media.kind == .video {
            if sustainedNetworkBurst && totalNetBytes >= networkBurstInterruptVideoThresholdBytesPerSec {
                return .networkBurst
            }
            return .watchingVideo
        }

        if sustainedNetworkBurst || totalNetBytes >= networkBurstThresholdBytesPerSec {
            return .networkBurst
        }

        // 7. Music playback
        if media.isPlaying && media.kind == .music {
            return .musicPlaying
        }

        // 8. Idle default
        return .idle
    }
}

// MARK: - Anti-Thrashing State Dwell Hysteresis

/// Requires `requiredConsecutiveTicks` (default 3) consecutive ticks before transitioning
/// between non-alert pet states, while allowing `.offline` and `.overheatOrMemAlert` to
/// transition immediately with zero delay.
public struct PetStateHysteresis: Sendable, Equatable {
    public let requiredConsecutiveTicks: Int
    public private(set) var stableState: PetActivityState
    private var pendingState: PetActivityState?
    private var pendingTicks: Int = 0
    private var hasInitialized: Bool = false

    public init(initialState: PetActivityState = .idle, requiredConsecutiveTicks: Int = 3) {
        self.stableState = initialState
        self.requiredConsecutiveTicks = max(1, requiredConsecutiveTicks)
    }

    public mutating func update(rawState: PetActivityState) -> PetActivityState {
        if !hasInitialized {
            hasInitialized = true
            stableState = rawState
            pendingState = nil
            pendingTicks = 0
            return stableState
        }

        // Alert states bypass dwell hysteresis and transition immediately
        if rawState == .offline || rawState == .overheatOrMemAlert {
            stableState = rawState
            pendingState = nil
            pendingTicks = 0
            return stableState
        }

        if rawState == stableState {
            pendingState = nil
            pendingTicks = 0
            return stableState
        }

        if pendingState == rawState {
            pendingTicks += 1
        } else {
            pendingState = rawState
            pendingTicks = 1
        }

        if pendingTicks >= requiredConsecutiveTicks {
            stableState = rawState
            pendingState = nil
            pendingTicks = 0
        }

        return stableState
    }
}
