import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import PawStatCore
@testable import PawStatPixelScene
#if os(macOS)
import AppKit
import SwiftUI
@testable import PawStatCollector
#endif

final class PawStatCoreTests: XCTestCase {
    private var previousAppLanguage: AppLanguage = .system

    override func setUp() {
        super.setUp()
        previousAppLanguage = PawL10n.language
        PawL10n.clearExternalCatalogs()
        // Keep baseline legacy Chinese-string assertions deterministic on English CI runners
        PawL10n.setLanguage(.zhHans, persist: false)
    }

    override func tearDown() {
        PawL10n.clearExternalCatalogs()
        PawL10n.setLanguage(previousAppLanguage, persist: false)
        super.tearDown()
    }

    private let idleCPU = CPUMetrics(totalPercent: 5, pCorePercent: 6, eCorePercent: 4, userPercent: 3, systemPercent: 2)
    private let idleGPU = GPUMetrics(utilizationPercent: 2)
    private let normalMem = MemoryMetrics(totalBytes: 32_000_000_000, usedBytes: 12_000_000_000, activeBytes: 7_000_000_000, wiredBytes: 2_000_000_000, compressedBytes: 3_000_000_000, swapUsedBytes: 0, pressure: .normal)
    private let coolThermal = ThermalMetrics(socCelsius: 44, fanRpm: 1000, thermalState: .nominal)
    private let quietNet = NetworkMetrics(rxBytesPerSec: 120_000, txBytesPerSec: 20_000, lanIp: "192.168.1.28", tailscaleIp: nil)

    func testActivityStatePriorityHierarchy() {
        let codingApps = [ActiveAIApp(id: "claude", displayName: "Claude Code", category: "coding", cpuPercent: 12, memoryBytes: 1_000_000_000, isWorking: true)]
        let music = MediaActivity(kind: .music, appName: "Apple Music", title: "Lofi", isPlaying: true)
        let video = MediaActivity(kind: .video, appName: "Chrome", title: "4K", isPlaying: true)

        // Idle default
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: idleGPU, memory: normalMem, thermal: coolThermal, network: quietNet, media: .none, activeAIApps: []),
            .idle
        )

        // Music & Video detection when system is otherwise calm
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: idleGPU, memory: normalMem, thermal: coolThermal, network: quietNet, media: music, activeAIApps: []),
            .musicPlaying
        )
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: idleGPU, memory: normalMem, thermal: coolThermal, network: quietNet, media: video, activeAIApps: []),
            .watchingVideo
        )

        // AI Coding overrides music/video
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: idleGPU, memory: normalMem, thermal: coolThermal, network: quietNet, media: music, activeAIApps: codingApps),
            .aiCoding
        )

        // Local LLM overrides AI Coding
        let hotGPU = GPUMetrics(utilizationPercent: 68)
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: hotGPU, memory: normalMem, thermal: coolThermal, network: quietNet, media: video, activeAIApps: codingApps),
            .localLLM
        )

        // Overheat overrides Local LLM
        let hotThermal = ThermalMetrics(socCelsius: 84, fanRpm: 4000, thermalState: .critical)
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: hotGPU, memory: normalMem, thermal: hotThermal, network: quietNet, media: video, activeAIApps: codingApps),
            .overheatOrMemAlert
        )

        // Offline overrides everything
        XCTAssertEqual(
            ActivityStateResolver.resolve(cpu: idleCPU, gpu: hotGPU, memory: normalMem, thermal: hotThermal, network: quietNet, media: video, activeAIApps: codingApps, isOffline: true),
            .offline
        )
    }

    func testPetGenomeCodableRoundtripAndCompactSize() throws {
        XCTAssertEqual(PetGenome.allPresets.count, 14, "All 14 Phase 2 pet presets should be registered")
        for preset in PetGenome.allPresets {
            let data = try JSONEncoder().encode(preset)
            XCTAssertLessThan(data.count, 1024, "PetGenome JSON should stay under 1KB")
            let decoded = try JSONDecoder().decode(PetGenome.self, from: data)
            XCTAssertEqual(decoded, preset)
        }
    }

    func testPetDirectorSmoothTransitionPhases() {
        var director = PetDirector(initialState: .idle, species: .cat)
        XCTAssertEqual(director.phase, .active)

        director.setTarget(state: .aiCoding, species: .cat)
        XCTAssertEqual(director.phase, .notice)

        var sawMoving = false
        var sawSettle = false
        for _ in 0..<120 {
            director.step(nightMode: false)
            if director.phase == .moving { sawMoving = true }
            if director.phase == .settle { sawSettle = true }
        }

        XCTAssertTrue(sawMoving)
        XCTAssertTrue(sawSettle)
        XCTAssertEqual(director.phase, .active)
        XCTAssertEqual(director.currentState, .aiCoding)
        XCTAssertGreaterThan(director.blend.coding, 0.9)
    }

    func testPixelRendererAllStatesAndDutyBadge() throws {
        if let exportDir = ProcessInfo.processInfo.environment["PAWSTAT_EXPORT_ICONSET"], !exportDir.isEmpty {
            try DutyBadgeRenderer.exportMacOSAppIconSet(to: URL(fileURLWithPath: exportDir), genome: .orangeCat, state: .idle)
        }
        let renderer = PixelCanvasRenderer()
        let cpuHist = Array(repeating: 42.0, count: 60)
        let gpuHist = Array(repeating: 28.0, count: 60)

        for genome in PetGenome.allPresets {
            for state in PetActivityState.allCases {
                let badge = DutyBadgeRenderer.renderCGImage(genome: genome, state: state)
                XCTAssertEqual(badge?.width, 32)
                XCTAssertEqual(badge?.height, 32)
                let roundedBadge = DutyBadgeRenderer.renderRoundedCGImage(genome: genome, state: state, pixelSize: 72)
                XCTAssertEqual(roundedBadge?.width, 72)
                XCTAssertEqual(roundedBadge?.height, 72)

                var director = PetDirector(initialState: state, species: genome.species)
                for _ in 0..<25 {
                    director.step(nightMode: state == .idle)
                }

                let snap = PawStatSnapshot(
                    hostId: "test",
                    hostName: "M4 Mac mini",
                    chipName: "Apple M4",
                    timestamp: 1_764_691_200,
                    uptimeSeconds: 86400,
                    petActivityState: state,
                    cpu: idleCPU,
                    gpu: idleGPU,
                    memory: normalMem,
                    power: PowerMetrics(totalWatts: 12.4, cpuWatts: 6.2, gpuWatts: 2.1, aneWatts: 0.4, todayKwh: 0.12),
                    thermal: coolThermal,
                    network: quietNet,
                    volumes: [],
                    media: state == .musicPlaying ? MediaActivity(kind: .music, appName: "Apple Music", title: "Lofi", isPlaying: true) : .none,
                    activeAIApps: [],
                    topProcesses: []
                )

                // Render both normal behavior and poke reaction frames
                let frame = renderer.renderFrame(
                    director: director,
                    genome: genome,
                    snapshot: snap,
                    cpuHistory: cpuHist,
                    gpuHistory: gpuHist,
                    tick: 32,
                    pokeTimer: 0
                )
                XCTAssertEqual(frame?.width, 320)
                XCTAssertEqual(frame?.height, 180)
            }
        }

        // Verify macOS HIG App Icon (1024 grid -> 824 continuous squircle with 9.77% transparent outer safe margin)
        guard let macIcon = DutyBadgeRenderer.renderMacOSAppIconCGImage(genome: .orangeCat, state: .aiCoding, pixelSize: 256) else {
            XCTFail("renderMacOSAppIconCGImage must return a valid CGImage")
            return
        }
        XCTAssertEqual(macIcon.width, 256)
        XCTAssertEqual(macIcon.height, 256)
        if let providerData = macIcon.dataProvider?.data as Data?, providerData.count >= 256 * 256 * 4 {
            let cornerAlpha = providerData[(4 * 256 + 4) * 4 + 3]
            let centerAlpha = providerData[(128 * 256 + 128) * 4 + 3]
            XCTAssertEqual(cornerAlpha, 0, "macOS HIG App Icon must preserve transparent outer safe margin")
            XCTAssertEqual(centerAlpha, 255, "macOS HIG App Icon squircle body must be fully opaque")
        }
    }

    #if os(macOS)
    func testLiveZeroRootTelemetryCapture() async throws {
        let engine = HostTelemetryEngine()
        _ = await engine.captureSnapshot()
        try await Task.sleep(for: .milliseconds(250))
        let snap = await engine.captureSnapshot()

        XCTAssertEqual(snap.schemaVersion, 1)
        XCTAssertFalse(snap.chipName.isEmpty)
        XCTAssertFalse(snap.cpu.perCorePercent.isEmpty, "Per-core CPU array should be populated")
        XCTAssertGreaterThanOrEqual(snap.cpu.loadAverage1m, 0)
        XCTAssertGreaterThan(snap.memory.totalBytes, 0)
        XCTAssertGreaterThan(snap.memory.usedBytes, 0)
        XCTAssertGreaterThan(snap.uptimeSeconds, 0)
        XCTAssertFalse(snap.network.activeInterface.isEmpty)
        XCTAssertFalse(snap.sensors.isEmpty, "Sensors array should be populated")
        if let bat = snap.battery {
            XCTAssertGreaterThanOrEqual(bat.chargePercent, 0)
            XCTAssertLessThanOrEqual(bat.chargePercent, 100)
            XCTAssertGreaterThan(bat.healthPercent, 0)
        }

        let encoded = try JSONEncoder().encode(snap)
        XCTAssertGreaterThan(encoded.count, 100)
    }
    #endif

    func testThirtyDayHistoryStoreRetentionAndPersistence() throws {
        // Verify range metadata & 30-day multi-resolution contract
        XCTAssertEqual(HistoryRange.allCases.map(\.rawValue), ["1M", "1H", "24H", "7D", "30D"])
        XCTAssertEqual(HistoryRange.allCases.map(\.displayLabel), ["1分", "1时", "24时", "7天", "30天"])
        XCTAssertEqual(HistoryRange.oneMinute.bucketSeconds, 1)
        XCTAssertEqual(HistoryRange.oneMinute.maxPoints, 60)
        XCTAssertEqual(HistoryRange.oneHour.bucketSeconds, 60)
        XCTAssertEqual(HistoryRange.oneHour.maxPoints, 60)
        XCTAssertEqual(HistoryRange.twentyFourHours.bucketSeconds, 1_800)
        XCTAssertEqual(HistoryRange.twentyFourHours.maxPoints, 48)
        XCTAssertEqual(HistoryRange.sevenDays.bucketSeconds, 10_800)
        XCTAssertEqual(HistoryRange.sevenDays.maxPoints, 56)
        XCTAssertEqual(HistoryRange.thirtyDays.bucketSeconds, 43_200)
        XCTAssertEqual(HistoryRange.thirtyDays.maxPoints, 60)
        XCTAssertEqual(HistoryRange.thirtyDays.totalSpanSeconds, 30 * 86_400)

        let tempURL = URL(fileURLWithPath: "/tmp")
            .appendingPathComponent("pawstat_history_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = TelemetryHistoryStore(storageURL: tempURL)
        // Empty summary check
        let emptySummary = store.summary(for: .thirtyDays, metric: \.cpuPercent)
        XCTAssertEqual(emptySummary.count, 0)
        XCTAssertEqual(emptySummary.avg, 0)
        XCTAssertEqual(emptySummary.max, 0)
        XCTAssertEqual(emptySummary.min, 0)

        func makeSnapshot(
            timestamp: Int64,
            cpu: Double,
            cpuSys: Double,
            gpu: Double,
            memUsedGB: UInt64,
            socTemp: Double,
            watts: Double,
            rxKBps: UInt64,
            txKBps: UInt64,
            batteryPercent: Int,
            load1m: Double
        ) -> PawStatSnapshot {
            PawStatSnapshot(
                hostId: "test-host",
                hostName: "M4 Mac mini",
                chipName: "Apple M4",
                timestamp: timestamp,
                uptimeSeconds: 100_000,
                petActivityState: .aiCoding,
                cpu: CPUMetrics(
                    totalPercent: cpu,
                    pCorePercent: cpu,
                    eCorePercent: cpu * 0.5,
                    userPercent: max(0, cpu - cpuSys),
                    systemPercent: cpuSys,
                    loadAverage1m: load1m
                ),
                gpu: GPUMetrics(utilizationPercent: gpu),
                memory: MemoryMetrics(
                    totalBytes: 32 * 1_073_741_824,
                    usedBytes: memUsedGB * 1_073_741_824,
                    activeBytes: memUsedGB * 536_870_912,
                    wiredBytes: 2 * 1_073_741_824,
                    compressedBytes: 1 * 1_073_741_824,
                    swapUsedBytes: 0,
                    pressure: .normal
                ),
                power: PowerMetrics(totalWatts: watts, cpuWatts: watts * 0.6, gpuWatts: watts * 0.3, aneWatts: watts * 0.1, todayKwh: 0.25),
                thermal: ThermalMetrics(socCelsius: socTemp, fanRpm: 1500, thermalState: .nominal),
                network: NetworkMetrics(
                    rxBytesPerSec: rxKBps * 1024,
                    txBytesPerSec: txKBps * 1024,
                    lanIp: "192.168.1.50",
                    tailscaleIp: nil
                ),
                volumes: [],
                battery: BatteryMetrics(
                    chargePercent: batteryPercent,
                    isCharging: false,
                    isPluggedIn: true,
                    timeRemainingMinutes: nil,
                    cycleCount: 12,
                    healthPercent: 99,
                    temperatureCelsius: 31.0,
                    wattage: watts,
                    adapterWatts: 70
                ),
                media: .none,
                activeAIApps: [],
                topProcesses: []
            )
        }

        // Align base timestamp to a clean 12-hour boundary
        let twelveHours: Int64 = 43_200
        let baseEpoch: Int64 = (1_764_691_200 / twelveHours) * twelveHours

        // 1. Feed 65 twelve-hour buckets (32.5 days total), with 2 samples in each bucket
        //    to verify both incremental running averages AND pruning past 30 days (60 buckets).
        for bucketIdx in 0..<65 {
            let bucketStart = baseEpoch + Int64(bucketIdx) * twelveHours
            let baseCPU = Double(bucketIdx) // 0 ... 64

            // Sample A at +10s into the bucket
            store.record(snapshot: makeSnapshot(
                timestamp: bucketStart + 10,
                cpu: baseCPU,
                cpuSys: 4.0,
                gpu: baseCPU * 0.5,
                memUsedGB: 16, // 50%
                socTemp: 45.0,
                watts: 10.0,
                rxKBps: 100,
                txKBps: 20,
                batteryPercent: 80,
                load1m: 1.0
            ))

            // Sample B at +20s into the same 12h (and same 1m / 30m / 3h) bucket
            store.record(snapshot: makeSnapshot(
                timestamp: bucketStart + 20,
                cpu: baseCPU + 10.0,
                cpuSys: 8.0,
                gpu: baseCPU * 0.5 + 4.0,
                memUsedGB: 24, // 75%
                socTemp: 55.0,
                watts: 20.0,
                rxKBps: 300,
                txKBps: 60,
                batteryPercent: 90,
                load1m: 3.0
            ))
        }

        // 2. Verify 30-day retention & pruning (buckets 0..4 pruned; buckets 5..64 retained)
        let thirtyDaySamples = store.samples(for: .thirtyDays)
        XCTAssertEqual(thirtyDaySamples.count, 60, "30D tier must cap at 60 buckets (30 days)")
        XCTAssertEqual(thirtyDaySamples.first?.timestamp, baseEpoch + 5 * twelveHours)
        XCTAssertEqual(thirtyDaySamples.last?.timestamp, baseEpoch + 64 * twelveHours)

        // Verify incremental running average inside the newest 30D bucket (bucketIdx == 64: avg of 64 and 74 -> 69)
        let last30D = try XCTUnwrap(thirtyDaySamples.last)
        XCTAssertEqual(last30D.sampleCount, 2)
        XCTAssertEqual(last30D.cpuPercent, 69.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.cpuSystemPercent, 6.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.gpuPercent, 34.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.memoryPercent, 62.5, accuracy: 1e-9)
        XCTAssertEqual(last30D.socCelsius, 50.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.totalWatts, 15.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.netRxKBps, 200.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.netTxKBps, 40.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.batteryPercent, 85.0, accuracy: 1e-9)
        XCTAssertEqual(last30D.loadAvg1m, 2.0, accuracy: 1e-9)

        // Verify summary stats across retained 30D buckets (bucket values are 10.0 ... 69.0)
        let cpuSummary = store.summary(for: .thirtyDays, metric: \.cpuPercent)
        XCTAssertEqual(cpuSummary.count, 60)
        XCTAssertEqual(cpuSummary.min, 10.0, accuracy: 1e-9)
        XCTAssertEqual(cpuSummary.max, 69.0, accuracy: 1e-9)
        XCTAssertEqual(cpuSummary.avg, 39.5, accuracy: 1e-9)

        // Verify shorter tiers properly pruned stale buckets beyond their time horizon
        let sevenDaySamples = store.samples(for: .sevenDays)
        XCTAssertLessThanOrEqual(sevenDaySamples.count, HistoryRange.sevenDays.maxPoints)
        XCTAssertEqual(sevenDaySamples.count, 14, "7 days / 12h spacing = 14 buckets retained within 7D window")

        let twentyFourHourSamples = store.samples(for: .twentyFourHours)
        XCTAssertEqual(twentyFourHourSamples.count, 2, "24h / 12h spacing = 2 buckets retained within 24H window")

        let oneHourSamples = store.samples(for: .oneHour)
        XCTAssertEqual(oneHourSamples.count, 1, "Only latest 1m bucket falls within 1H window")
        XCTAssertEqual(oneHourSamples.first?.sampleCount, 2)

        let oneMinuteSamples = store.samples(for: .oneMinute)
        XCTAssertEqual(oneMinuteSamples.count, 2, "Two 1s samples (+10s and +20s) fall within latest 1M window")

        // 3. Persist to JSON in /tmp and reload into a fresh TelemetryHistoryStore instance
        store.saveNow()
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempURL.path))

        let reloaded = TelemetryHistoryStore(storageURL: tempURL)
        for range in HistoryRange.allCases {
            XCTAssertEqual(
                reloaded.samples(for: range),
                store.samples(for: range),
                "Reloaded samples must match persisted samples for range \(range.rawValue)"
            )
        }
        let reloadedSummary = reloaded.summary(for: .thirtyDays, metric: \.cpuPercent)
        XCTAssertEqual(reloadedSummary.count, cpuSummary.count)
        XCTAssertEqual(reloadedSummary.avg, cpuSummary.avg, accuracy: 1e-9)
        XCTAssertEqual(reloadedSummary.max, cpuSummary.max, accuracy: 1e-9)
        XCTAssertEqual(reloadedSummary.min, cpuSummary.min, accuracy: 1e-9)

        // 4. Verify unwritable disk paths fail gracefully without crashing
        let invalidStore = TelemetryHistoryStore(storageURL: URL(fileURLWithPath: "/dev/null/impossible/history.json"))
        invalidStore.record(snapshot: makeSnapshot(
            timestamp: baseEpoch,
            cpu: 25,
            cpuSys: 5,
            gpu: 10,
            memUsedGB: 16,
            socTemp: 42,
            watts: 8,
            rxKBps: 50,
            txKBps: 10,
            batteryPercent: 100,
            load1m: 1.2
        ))
        invalidStore.saveNow()
        XCTAssertEqual(invalidStore.samples(for: .oneMinute).count, 1)
    }

    #if os(macOS)
    func testFanControlCurveEvaluationAndPersistence() throws {
        // 1. Verify presets & mode labels
        XCTAssertEqual(FanControlMode.allCases.map(\.displayName), ["系统自动", "手动定速", "温控曲线"])
        XCTAssertEqual(FanCurvePreset.allPresets.count, 3)
        XCTAssertEqual(FanCurvePreset.quiet.name, "安静办公")
        XCTAssertEqual(FanCurvePreset.balanced.name, "均衡散热")
        XCTAssertEqual(FanCurvePreset.turbo.name, "满血强冷")

        // 2. Piecewise-linear curve evaluation: boundary clamping, midpoint interpolation, unsorted points
        let balanced = FanCurvePreset.balanced.points // 42->22, 58->45, 72->72, 85->100
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 25, points: balanced), 22.0, accuracy: 1e-6)
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 42, points: balanced), 22.0, accuracy: 1e-6)
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 50, points: balanced), 33.5, accuracy: 1e-6) // exact midpoint of 42..58 -> (22+45)/2
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 65, points: balanced), 58.5, accuracy: 1e-6) // exact midpoint of 58..72 -> (45+72)/2
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 85, points: balanced), 100.0, accuracy: 1e-6)
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 105, points: balanced), 100.0, accuracy: 1e-6)

        // Shuffled input points must produce identical curve evaluation
        let shuffled = balanced.reversed().map { $0 }
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 50, points: shuffled), 33.5, accuracy: 1e-6)
        XCTAssertEqual(FanControlEngine.evaluateCurvePercent(tempCelsius: 60, points: []), 0.0, accuracy: 1e-6)

        // Verify turbo is always >= balanced >= quiet at 60°C
        let quietAt60 = FanControlEngine.evaluateCurvePercent(tempCelsius: 60, points: FanCurvePreset.quiet.points)
        let balancedAt60 = FanControlEngine.evaluateCurvePercent(tempCelsius: 60, points: FanCurvePreset.balanced.points)
        let turboAt60 = FanControlEngine.evaluateCurvePercent(tempCelsius: 60, points: FanCurvePreset.turbo.points)
        XCTAssertLessThan(quietAt60, balancedAt60)
        XCTAssertLessThan(balancedAt60, turboAt60)

        // 3. Apply engine across auto / manual / curve + fanless device handling
        let tempURL = URL(fileURLWithPath: "/tmp")
            .appendingPathComponent("pawstat_fan_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let engine = FanControlEngine(storageURL: tempURL)
        let dualFans = [
            FanMetrics(id: 0, name: "左风扇", currentRpm: 1400, minRpm: 1000, maxRpm: 5000, targetRpm: nil, mode: .auto),
            FanMetrics(id: 1, name: "右风扇", currentRpm: 1500, minRpm: 1200, maxRpm: 5200, targetRpm: nil, mode: .auto)
        ]

        let autoResult = engine.apply(state: FanControlState(mode: .auto), currentTempCelsius: 55, fans: dualFans)
        XCTAssertEqual(autoResult.statusMessage, "系统自动温控")
        XCTAssertTrue(autoResult.updatedFans.allSatisfy { $0.mode == .auto && $0.targetRpm == nil })

        let manualResult = engine.apply(
            state: FanControlState(mode: .manual, manualPercent: 50),
            currentTempCelsius: 55,
            fans: dualFans
        )
        XCTAssertEqual(manualResult.updatedFans[0].targetRpm, 3000) // 1000 + 0.5 * 4000
        XCTAssertEqual(manualResult.updatedFans[1].targetRpm, 3200) // 1200 + 0.5 * 4000
        XCTAssertEqual(manualResult.updatedFans[0].mode, .manual)
        XCTAssertFalse(manualResult.statusMessage.isEmpty)

        let curveResult = engine.apply(
            state: FanControlState(mode: .curve, curvePoints: FanCurvePreset.balanced.points),
            currentTempCelsius: 50, // 33.5%
            fans: dualFans
        )
        XCTAssertEqual(curveResult.updatedFans[0].targetRpm, 2340) // 1000 + 0.335 * 4000
        XCTAssertEqual(curveResult.updatedFans[0].mode, .curve)

        let fanlessResult = engine.apply(state: FanControlState(mode: .curve), currentTempCelsius: 60, fans: [])
        XCTAssertTrue(fanlessResult.updatedFans.isEmpty)
        XCTAssertFalse(fanlessResult.statusMessage.isEmpty)

        // 4. Persistence roundtrip in /tmp
        let savedState = FanControlState(
            mode: .curve,
            manualPercent: 68,
            curvePoints: FanCurvePreset.turbo.points,
            writeStatusMessage: "安装风扇控制 Helper 后立即生效"
        )
        engine.save(savedState)
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempURL.path))

        let reloaded = FanControlEngine(storageURL: tempURL).load()
        XCTAssertEqual(reloaded, savedState)

        // Verify optional Helper IPC contract, plist generation, and non-read-only onboarding guidance
        let req = FanHelperRequest.setFan(index: 0, targetRpm: 3400)
        let reqData = try JSONEncoder().encode(req)
        let decodedReq = try JSONDecoder().decode(FanHelperRequest.self, from: reqData)
        XCTAssertEqual(decodedReq, req)

        let resp = FanHelperResponse(ok: true, version: FanHelperConstants.version, fanCount: 2, appliedRpm: 3400)
        let respData = try JSONEncoder().encode(resp)
        let decodedResp = try JSONDecoder().decode(FanHelperResponse.self, from: respData)
        XCTAssertEqual(decodedResp, resp)

        let plist = FanHelperClient.launchDaemonPlistXML()
        XCTAssertTrue(plist.contains(FanHelperConstants.label))
        XCTAssertTrue(plist.contains(FanHelperConstants.installedBinaryPath))

        let isolatedHelper = FanHelperClient(socketPath: "/tmp/pawstat-nonexistent-\(UUID().uuidString).sock")
        XCTAssertEqual(isolatedHelper.probeStatus(), .notInstalled)
        let isolatedEngine = FanControlEngine(storageURL: tempURL, helperClient: isolatedHelper)
        let isolatedFan = FanMetrics(id: 0, name: "左风扇", currentRpm: 1200, minRpm: 1000, maxRpm: 5000)
        let unprivResult = isolatedEngine.apply(state: FanControlState(mode: .manual, manualPercent: 50), currentTempCelsius: 55, fans: [isolatedFan])
        XCTAssertFalse(unprivResult.statusMessage.contains("只读权限"), "Should guide Helper install rather than showing 只读权限")

        // Unwritable path degrades gracefully
        let badEngine = FanControlEngine(storageURL: URL(fileURLWithPath: "/dev/null/impossible/fan.json"))
        badEngine.save(savedState)
        XCTAssertEqual(badEngine.load(), .defaultState)
    }

    func testExpandedSensorCategoriesAndSMCDecoders() async throws {
        // Verify SMC data type decoders (sp78, flt, fpe2, ui8, ui16)
        let sp78Val = try XCTUnwrap(SMCReader.decodeValue(bytes: [0x32, 0x80], dataType: SMCReader.fourCC("sp78")))
        XCTAssertEqual(sp78Val, 50.5, accuracy: 1e-6)

        let fpe2Val = try XCTUnwrap(SMCReader.decodeValue(bytes: [0x1F, 0x40], dataType: SMCReader.fourCC("fpe2")))
        XCTAssertEqual(fpe2Val, 2000.0, accuracy: 1e-6)

        let fltBytes = try XCTUnwrap(SMCReader.encodeValue(2450.5, dataType: SMCReader.fourCC("flt "), expectedSize: 4))
        let fltVal = try XCTUnwrap(SMCReader.decodeValue(bytes: fltBytes, dataType: SMCReader.fourCC("flt ")))
        XCTAssertEqual(fltVal, 2450.5, accuracy: 1e-3)

        let ui8Val = try XCTUnwrap(SMCReader.decodeValue(bytes: [0x02], dataType: SMCReader.fourCC("ui8 ")))
        XCTAssertEqual(ui8Val, 2.0, accuracy: 1e-6)

        let ui16Val = try XCTUnwrap(SMCReader.decodeValue(bytes: [0x04, 0xB0], dataType: SMCReader.fourCC("ui16")))
        XCTAssertEqual(ui16Val, 1200.0, accuracy: 1e-6)

        // Verify live zero-root capture produces multi-domain sensors across temp/power/voltage/current
        let engine = HostTelemetryEngine()
        let snap = await engine.captureSnapshot()
        let categories = Set(snap.sensors.map(\.category))

        XCTAssertTrue(categories.contains("temp"), "Sensors should contain temp category")
        XCTAssertTrue(categories.contains("power"), "Sensors should contain power category")
        XCTAssertTrue(categories.contains("voltage"), "Sensors should contain voltage category")
        XCTAssertTrue(categories.contains("current"), "Sensors should contain current category")

        let tempCount = snap.sensors.filter { $0.category == "temp" }.count
        XCTAssertGreaterThanOrEqual(tempCount, 7, "Should expose rich multi-domain temperature sensors (SoC/P/E/GPU/ANE/SSD/Palm)")

        for fan in snap.fans {
            XCTAssertGreaterThanOrEqual(fan.currentRpm, 0)
            XCTAssertGreaterThan(fan.maxRpm, 0)
        }
    }

    func testProcessAggregationSortingAndTop25Collection() async throws {
        // 1. Verify ProcessMetric.aggregatedByApp summing CPU & RAM across multiple helper PIDs
        let synthetic: [ProcessMetric] = [
            ProcessMetric(pid: 101, name: "Google Chrome", label: "Google Chrome", cpuPercent: 6.2, memoryBytes: 500_000_000),
            ProcessMetric(pid: 102, name: "Google Chrome Helper (Renderer)", label: "Google Chrome Helper (Renderer)", cpuPercent: 18.4, memoryBytes: 1_200_000_000),
            ProcessMetric(pid: 103, name: "Google Chrome Helper (GPU)", label: "Google Chrome Helper (GPU)", cpuPercent: 5.4, memoryBytes: 300_000_000),
            ProcessMetric(pid: 201, name: "claude", label: "Claude Code", cpuPercent: 42.5, memoryBytes: 420_000_000),
            ProcessMetric(pid: 202, name: "claude-helper", label: "Claude Code", cpuPercent: 12.5, memoryBytes: 180_000_000),
            ProcessMetric(pid: 301, name: "Antigravity Helper (Renderer)", label: "Antigravity Helper (Renderer)", cpuPercent: 8.0, memoryBytes: 900_000_000),
            ProcessMetric(pid: 302, name: "Antigravity", label: "Antigravity", cpuPercent: 4.0, memoryBytes: 600_000_000)
        ]

        let groupedByMem = ProcessMetric.aggregatedByApp(synthetic, sortBy: .memory)
        XCTAssertEqual(groupedByMem.count, 3)
        XCTAssertEqual(groupedByMem.map(\.label), ["Google Chrome", "Antigravity", "Claude Code"])

        let chrome = try XCTUnwrap(groupedByMem.first)
        XCTAssertEqual(chrome.processCount, 3)
        XCTAssertEqual(chrome.memoryBytes, 2_000_000_000)
        XCTAssertEqual(chrome.cpuPercent, 30.0, accuracy: 1e-6)
        XCTAssertEqual(chrome.primaryPid, 102) // highest memory PID in Chrome group
        XCTAssertEqual(chrome.executableName, "Google Chrome Helper (Renderer)")

        let groupedByCPU = ProcessMetric.aggregatedByApp(synthetic, sortBy: .cpu)
        XCTAssertEqual(groupedByCPU.map(\.label), ["Claude Code", "Google Chrome", "Antigravity"])
        let claude = try XCTUnwrap(groupedByCPU.first)
        XCTAssertEqual(claude.processCount, 2)
        XCTAssertEqual(claude.cpuPercent, 55.0, accuracy: 1e-6)
        XCTAssertEqual(claude.memoryBytes, 600_000_000)
        XCTAssertEqual(claude.primaryPid, 201)

        // Verify ProcessMetric.sorted(_:by:)
        let sortedCPU = ProcessMetric.sorted(synthetic, by: .cpu)
        XCTAssertEqual(sortedCPU.first?.pid, 201)
        let sortedMem = ProcessMetric.sorted(synthetic, by: .memory)
        XCTAssertEqual(sortedMem.first?.pid, 102)

        // 2. Verify Top 25 union keeps low-RAM high-CPU spikes even among 30 higher-RAM processes
        var heavyList: [ProcessMetric] = (1...30).map { idx in
            ProcessMetric(
                pid: Int32(1000 + idx),
                name: "mem_app_\(idx)",
                label: "MemApp \(idx)",
                cpuPercent: 0.2,
                memoryBytes: UInt64(idx) * 100_000_000
            )
        }
        let cpuSpike = ProcessMetric(
            pid: 9999,
            name: "swift-frontend",
            label: "xcodebuild",
            cpuPercent: 185.0,
            memoryBytes: 12_000_000
        )
        heavyList.append(cpuSpike)

        let top25 = ProcessCollector.selectTopProcesses(from: heavyList, maxCount: 25)
        XCTAssertEqual(top25.count, 25)
        XCTAssertTrue(top25.contains(where: { $0.pid == 9999 }), "High-CPU low-RAM spike must not be dropped by Top 25 cap")
        XCTAssertEqual(Set(top25.map(\.pid)).count, 25, "Returned processes must be deduplicated by PID")

        // 3. Verify live macOS capture returns > 5 processes (and <= 60 for accurate multi-helper grouping)
        let engine = HostTelemetryEngine()
        let snap = await engine.captureSnapshot()
        XCTAssertGreaterThan(snap.topProcesses.count, 5, "Live capture should return more than 5 processes")
        XCTAssertLessThanOrEqual(snap.topProcesses.count, 60, "Live capture should cap at 60 raw processes")
    }

    func testBatteryDataHealthParsingOnAppleSilicon() throws {
        // M4 Pro real-world IORegistry shape: top-level MaxCapacity=100, real mAh inside BatteryData
        let m4ProDict: [String: Any] = [
            "BatteryInstalled": true,
            "CurrentCapacity": 84,
            "MaxCapacity": 100,
            "IsCharging": false,
            "ExternalConnected": true,
            "CycleCount": 63,
            "Voltage": 12450,
            "InstantAmperage": 0,
            "Temperature": 3045,
            "BatteryData": [
                "NominalChargeCapacity": 5654,
                "FullChargeCapacity": 5502,
                "DesignCapacity": 6249
            ]
        ]
        let parsed = try XCTUnwrap(BatteryCollector.parseSmartBatteryDictionary(m4ProDict))
        XCTAssertEqual(parsed.chargePercent, 84)
        XCTAssertEqual(parsed.cycleCount, 63)
        // round(5654 / 6249 * 100) = 90% (NOT bogus 100%!)
        XCTAssertEqual(parsed.healthPercent, 90)

        // When top-level AppleRawMaxCapacity is also present (e.g. 5750 / 6249 -> 92%)
        var withRawMax = m4ProDict
        withRawMax["AppleRawMaxCapacity"] = 5750
        let parsedRaw = try XCTUnwrap(BatteryCollector.parseSmartBatteryDictionary(withRawMax))
        XCTAssertEqual(parsedRaw.healthPercent, 92)

        // Fallback to FullChargeCapacity when NominalChargeCapacity is absent (5502 / 6249 -> 88%)
        var fullOnly = m4ProDict
        fullOnly["BatteryData"] = [
            "FullChargeCapacity": 5502,
            "DesignCapacity": 6249
        ]
        let parsedFull = try XCTUnwrap(BatteryCollector.parseSmartBatteryDictionary(fullOnly))
        XCTAssertEqual(parsedFull.healthPercent, 88)
    }

    func testMachTimebaseCPUScaling() {
        // Apple Silicon 24 MHz Mach clock: numer = 125, denom = 3 (41.6667 ns/tick)
        // 24_000_000 ticks over 1.0 second == exactly 1.0 CPU-second == 100.0%
        let oneCoreFull = ProcessCollector.cpuPercentFromMachTicks(
            deltaTicks: 24_000_000,
            elapsedSeconds: 1.0,
            numer: 125,
            denom: 3,
            coreCount: 14
        )
        XCTAssertEqual(oneCoreFull, 100.0, accuracy: 1e-4)

        let halfCore = ProcessCollector.cpuPercentFromMachTicks(
            deltaTicks: 12_000_000,
            elapsedSeconds: 1.0,
            numer: 125,
            denom: 3,
            coreCount: 14
        )
        XCTAssertEqual(halfCore, 50.0, accuracy: 1e-4)

        // Intel 1:1 nanosecond clock: 1_000_000_000 ticks over 1.0 second == 100.0%
        let intelFull = ProcessCollector.cpuPercentFromMachTicks(
            deltaTicks: 1_000_000_000,
            elapsedSeconds: 1.0,
            numer: 1,
            denom: 1,
            coreCount: 8
        )
        XCTAssertEqual(intelFull, 100.0, accuracy: 1e-4)

        // Clamps to activeProcessorCount * 100%
        let clamped = ProcessCollector.cpuPercentFromMachTicks(
            deltaTicks: 24_000_000 * 30,
            elapsedSeconds: 1.0,
            numer: 125,
            denom: 3,
            coreCount: 14
        )
        XCTAssertEqual(clamped, 1400.0, accuracy: 1e-4)
    }
    #endif

    func testPetStateHysteresisAndVideoNetworkBurstProtection() {
        // 1. State dwell hysteresis: requires 3 consecutive ticks for non-alert transitions
        var hysteresis = PetStateHysteresis(initialState: .idle, requiredConsecutiveTicks: 3)
        XCTAssertEqual(hysteresis.update(rawState: .watchingVideo), .watchingVideo) // initial lock-in

        // 2-tick transient idle flicker must NOT disturb watchingVideo
        XCTAssertEqual(hysteresis.update(rawState: .idle), .watchingVideo)
        XCTAssertEqual(hysteresis.update(rawState: .idle), .watchingVideo)
        XCTAssertEqual(hysteresis.update(rawState: .watchingVideo), .watchingVideo) // resets pending counter

        // Sustained 3-tick transition commits cleanly
        XCTAssertEqual(hysteresis.update(rawState: .aiCoding), .watchingVideo)
        XCTAssertEqual(hysteresis.update(rawState: .aiCoding), .watchingVideo)
        XCTAssertEqual(hysteresis.update(rawState: .aiCoding), .aiCoding)

        // Alert states (.overheatOrMemAlert / .offline) bypass dwell and transition immediately
        XCTAssertEqual(hysteresis.update(rawState: .overheatOrMemAlert), .overheatOrMemAlert)
        XCTAssertEqual(hysteresis.update(rawState: .offline), .offline)

        // 2. Network burst must be sustained >= 18 MB/s before interrupting active video playback
        let video = MediaActivity(kind: .video, appName: "Chrome", title: "视频播放中", isPlaying: true)
        let midBurstNet = NetworkMetrics(rxBytesPerSec: 14_000_000, txBytesPerSec: 500_000, lanIp: "192.168.1.28", tailscaleIp: nil)
        let heavyBurstNet = NetworkMetrics(rxBytesPerSec: 20_000_000, txBytesPerSec: 500_000, lanIp: "192.168.1.28", tailscaleIp: nil)

        // 14.5 MB/s (4K buffering) must NOT interrupt watchingVideo even when sustained
        XCTAssertEqual(
            ActivityStateResolver.resolve(
                cpu: idleCPU,
                gpu: idleGPU,
                memory: normalMem,
                thermal: coolThermal,
                network: midBurstNet,
                media: video,
                activeAIApps: [],
                sustainedNetworkBurst: true
            ),
            .watchingVideo
        )
        // Transient 20.5 MB/s (not sustained) must NOT interrupt watchingVideo
        XCTAssertEqual(
            ActivityStateResolver.resolve(
                cpu: idleCPU,
                gpu: idleGPU,
                memory: normalMem,
                thermal: coolThermal,
                network: heavyBurstNet,
                media: video,
                activeAIApps: [],
                sustainedNetworkBurst: false
            ),
            .watchingVideo
        )
        // Sustained >= 18 MB/s interrupts watchingVideo -> networkBurst
        XCTAssertEqual(
            ActivityStateResolver.resolve(
                cpu: idleCPU,
                gpu: idleGPU,
                memory: normalMem,
                thermal: coolThermal,
                network: heavyBurstNet,
                media: video,
                activeAIApps: [],
                sustainedNetworkBurst: true
            ),
            .networkBurst
        )
    }

    #if os(macOS)
    func testFullSystemAppGroupingPreservesManySmallHelpersLikeCursor() {
        // Simulate 65 non-Cursor processes each using 220 MB (fills the individual Top 60 list)
        // plus 50 Cursor helper processes each using 120 MB (= 6.0 GB total!).
        var all: [ProcessMetrics] = []
        for idx in 1...65 {
            all.append(ProcessMetrics(
                pid: Int32(1000 + idx),
                name: "OtherApp\(idx)",
                label: "OtherApp\(idx)",
                cpuPercent: 0.2,
                memoryBytes: 220 * 1_048_576
            ))
        }
        for idx in 1...50 {
            all.append(ProcessMetrics(
                pid: Int32(5000 + idx),
                name: "Cursor Helper",
                label: "Cursor",
                cpuPercent: 0.3,
                memoryBytes: 120 * 1_048_576
            ))
        }

        // Individual Top 60 naturally drops all 120 MB Cursor helpers
        let topRaw = ProcessCollector.selectTopProcesses(from: all, maxCount: 60)
        XCTAssertFalse(topRaw.contains(where: { $0.label == "Cursor" }))

        // Full-system grouped aggregation MUST preserve Cursor at #1 with 6.0 GB (×50)!
        let grouped = ProcessCollector.selectTopGroupedProcesses(from: all, maxCount: 30)
        XCTAssertEqual(grouped.first?.label, "Cursor")
        XCTAssertEqual(grouped.first?.processCount, 50)
        XCTAssertEqual(grouped.first?.memoryBytes, 50 * 120 * 1_048_576)
        XCTAssertEqual(grouped.first?.cpuPercent ?? 0, 15.0, accuracy: 0.1)
    }
    #endif

    func testRoomModelsPetLifePersistenceAndInteractiveDirector() throws {
        // 1. Room themes, sky resolution, weather, lamp cycling
        XCTAssertEqual(RoomTheme.allCases.map(\.rawValue), ["暖木书房", "抹茶茶室", "日落阁楼", "深夜暖灯", "复古工作室", "深空轨道站"])
        XCTAssertEqual(RoomInteractiveState().theme, .nordicWarm)
        XCTAssertEqual(LampMode.warm.next(), .daylight)
        XCTAssertEqual(LampMode.daylight.next(), .sunset)
        XCTAssertEqual(LampMode.sunset.next(), .off)
        XCTAssertEqual(LampMode.off.next(), .warm)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func dateAtHour(_ h: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: h, minute: 15))!
        }
        XCTAssertEqual(RoomSkyMode.auto.resolvedSky(at: dateAtHour(8), calendar: cal), .morning)
        XCTAssertEqual(RoomSkyMode.auto.resolvedSky(at: dateAtHour(14), calendar: cal), .afternoon)
        XCTAssertEqual(RoomSkyMode.auto.resolvedSky(at: dateAtHour(18), calendar: cal), .sunset)
        XCTAssertEqual(RoomSkyMode.auto.resolvedSky(at: dateAtHour(23), calendar: cal), .night)
        XCTAssertEqual(RoomSkyMode.auto.resolvedSky(at: dateAtHour(3), calendar: cal), .night)
        XCTAssertEqual(RoomSkyMode.sunset.resolvedSky(at: dateAtHour(9), calendar: cal), .sunset)

        // 2. RoomZone nearestZone & canonical RoomPropKind hitTestProp
        XCTAssertEqual(RoomZone.nearestZone(x: 42, y: 40), .perch)
        XCTAssertEqual(RoomZone.nearestZone(x: 164, y: 74), .windowsill)
        XCTAssertEqual(RoomZone.nearestZone(x: 245, y: 145), .coffeeBar)
        XCTAssertEqual(RoomZone.nearestZone(x: 156, y: 150), .rug)
        XCTAssertEqual(RoomZone.nearestZone(x: 150, y: 102), .desk)

        XCTAssertEqual(RoomPropKind.hitTestProp(x: 100, y: 80, ballX: 100, ballY: 80), .toyBall, "toyBall radius 14 has highest priority")
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 105, y: 82, ballX: 212, ballY: 154), .deskLamp)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 270, y: 85, ballX: 212, ballY: 154), .coffeeStation)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 34, y: 84, ballX: 212, ballY: 154), .vinylPlayer)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 64, y: 86, ballX: 212, ballY: 154), .plant)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 45, y: 42, ballX: 212, ballY: 154), .catPerch)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 160, y: 48, ballX: 212, ballY: 154), .window)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 200, y: 98, ballX: 212, ballY: 154), .deskMac)
        XCTAssertNil(RoomPropKind.hitTestProp(x: 5, y: 5, ballX: 212, ballY: 154))

        // 3. PetLifeState leveling, clamping, career titles & PetLifeStore JSON roundtrip
        var life = PetLifeState()
        XCTAssertEqual(life.level, 1)
        XCTAssertEqual(life.xpForNextLevel, 100)
        XCTAssertEqual(life.careerTitle, "见习值班小宠")

        // 260 XP crosses Lv.1 (100) + Lv.2 (160) -> lands at Lv.3 with 0 XP
        life.gainXP(260, coins: 45, moodDelta: 50, energyDelta: -200, bondDelta: 30, focusDelta: 10)
        XCTAssertEqual(life.level, 3)
        XCTAssertEqual(life.xp, 0)
        XCTAssertEqual(life.xpForNextLevel, 220)
        XCTAssertEqual(life.pawCoins, 45)
        XCTAssertEqual(life.mood, 100.0)
        XCTAssertEqual(life.energy, 0.0)
        XCTAssertEqual(life.focus, 88.0)
        XCTAssertEqual(life.bond, 65.0)
        XCTAssertEqual(life.careerTitle, "见习值班小宠")

        life.room.theme = .matchaTea
        life.room.weather = .rain
        life.room.lampMode = .sunset
        life.room.plantStage = 3
        life.coffeesDrunk = 4

        let tempURL = URL(fileURLWithPath: "/tmp")
            .appendingPathComponent("pawstat_pet_life_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = PetLifeStore(storageURL: tempURL)
        store.save(life)
        let reloaded = PetLifeStore(storageURL: tempURL).load()
        XCTAssertEqual(reloaded, life)

        // Unwritable disk path degrades gracefully
        let badStore = PetLifeStore(storageURL: URL(fileURLWithPath: "/dev/null/impossible/pet_life.json"))
        badStore.save(life)
        XCTAssertEqual(badStore.load(), .defaultState)

        // 4. Verify zero server-rack copy remains in PetDirector behavior pools
        for (_, pool) in PetDirector.behaviorPools {
            for b in pool {
                XCTAssertFalse(b.catNarrative.contains("机架"), "Unexpected server-rack copy: \(b.catNarrative)")
                XCTAssertFalse(b.dogNarrative.contains("机架"), "Unexpected server-rack copy: \(b.dogNarrative)")
            }
        }
        let idleIds = Set((PetDirector.behaviorPools[.idle] ?? []).map(\.id))
        XCTAssertTrue(idleIds.isSuperset(of: ["sip_tea_break", "perch_lounge", "window_gaze", "stretch_yawn", "groom_paw", "nap_loaf"]))

        // 5. Interactive PetDirector: 4-stage jump, coffee/tea break, toy ball bounce, cursor & drag
        var director = PetDirector(initialState: .idle, species: .cat)
        director.updateCursor(x: 240, y: 90)
        XCTAssertEqual(director.lookTargetX, 240)
        XCTAssertEqual(director.lookTargetY, 90)

        director.jumpToZone(.perch)
        var sawCrouch = false
        var sawAirborneStretch = false
        var sawLandingSquash = false
        for _ in 0..<80 {
            director.step(nightMode: false)
            if director.phase == .notice && director.squashX > 1.10 && director.squashY < 0.90 { sawCrouch = true }
            if director.isAirborne && director.squashY > 1.05 { sawAirborneStretch = true }
            if director.phase == .settle && director.squashX > 1.08 && director.squashY < 0.92 { sawLandingSquash = true }
        }
        XCTAssertTrue(sawCrouch)
        XCTAssertTrue(sawAirborneStretch)
        XCTAssertTrue(sawLandingSquash)
        XCTAssertEqual(director.currentZone, .perch)
        XCTAssertEqual(director.phase, .active)
        XCTAssertEqual(director.squashX, 1.0, accuracy: 1e-3)
        XCTAssertEqual(director.squashY, 1.0, accuracy: 1e-3)

        // Coffee/Tea break from perch -> desk edge -> hop -> coffeeBar (real multi-segment path)
        director.triggerCoffeeOrTeaBreak(isTea: true)
        for _ in 0..<150 { director.step(nightMode: false) }
        XCTAssertEqual(director.currentZone, .coffeeBar)
        XCTAssertTrue(director.activeDrinkIsTea)
        XCTAssertGreaterThan(director.activeDrinkTimer, 0)
        XCTAssertTrue(director.narrative.contains("抹茶"))

        // Toy ball physics & chase
        let walkBeforeBall = director.walkCycle
        director.kickToyBall()
        XCTAssertTrue(director.ballActive)
        var ballBouncedWithinBounds = true
        for _ in 0..<280 {
            director.step(nightMode: false)
            if director.ballX < PetDirector.ballMinX - 0.1 || director.ballX > PetDirector.ballMaxX + 0.1 || director.ballY > PetDirector.ballFloorY + 0.1 {
                ballBouncedWithinBounds = false
            }
        }
        XCTAssertTrue(ballBouncedWithinBounds)
        XCTAssertFalse(director.ballActive, "Ball should damp to rest after bouncing")
        XCTAssertGreaterThan(director.walkCycle, walkBeforeBall)

        // Drag & drop onto windowsill
        director.beginDrag(at: 160, y: 72)
        XCTAssertTrue(director.isPickedUp)
        XCTAssertTrue(director.isAirborne)
        director.updateDrag(to: 166, y: 75)
        director.endDrag(at: 166, y: 75)
        XCTAssertFalse(director.isPickedUp)
        for _ in 0..<60 { director.step(nightMode: false) }
        XCTAssertEqual(director.currentZone, .windowsill)
        XCTAssertEqual(director.phase, .active)
    }

    func testMultiWaypointLocomotionAndRealBallPlay() {
        // 1. Desk -> CoffeeBar MUST walk along desk to right edge (~220, 104) BEFORE hopping down (no diagonal flying!)
        var director = PetDirector(initialState: .aiCoding, species: .cat)
        XCTAssertEqual(director.y, PetDirector.deskY, accuracy: 0.5)
        XCTAssertLessThan(director.x, 160.0)

        director.triggerCoffeeOrTeaBreak(isTea: false)
        var reachedDeskEdgeWhileWalking = false
        var sawAirborneHop = false
        var xAtFirstAirborne: Double? = nil
        var sawFloorWalkAfterHop = false

        for _ in 0..<140 {
            director.step(nightMode: false)
            if !sawAirborneHop && director.isRunningOnSurface && abs(director.y - PetDirector.deskY) <= 1.0 && director.x >= 216.0 {
                reachedDeskEdgeWhileWalking = true
            }
            if director.isAirborne && xAtFirstAirborne == nil {
                sawAirborneHop = true
                xAtFirstAirborne = director.x
            }
            if sawAirborneHop && !director.isAirborne && director.isRunningOnSurface && abs(director.y - PetDirector.floorY) <= 4.0 {
                sawFloorWalkAfterHop = true
            }
        }

        XCTAssertTrue(reachedDeskEdgeWhileWalking, "Pet must run along desk surface to right edge (x≈220) before hopping down")
        XCTAssertTrue(sawAirborneHop, "Pet must perform a real gravity hop down from the desk edge")
        XCTAssertGreaterThanOrEqual(xAtFirstAirborne ?? 0, 215.0, "Hop must begin at desk edge, not mid-desk diagonal fly")
        XCTAssertTrue(sawFloorWalkAfterHop, "Pet must walk on floor after landing to reach coffee bar")
        XCTAssertEqual(director.currentZone, .coffeeBar)
        XCTAssertGreaterThan(director.activeDrinkTimer, 0)

        // 2. Same-elevation walk (desk idle -> desk aiCoding) MUST stay grounded with zero floating
        var flatDirector = PetDirector(initialState: .idle, species: .cat)
        flatDirector.setTarget(state: .aiCoding, species: .cat)
        var everAirborneOnFlat = false
        var sawFlatRun = false
        for _ in 0..<80 {
            flatDirector.step(nightMode: false)
            if flatDirector.isAirborne { everAirborneOnFlat = true }
            if flatDirector.isRunningOnSurface { sawFlatRun = true }
            XCTAssertEqual(flatDirector.y, PetDirector.deskY, accuracy: 1.0, "Same-elevation walk must stay strictly on desk surface")
        }
        XCTAssertFalse(everAirborneOnFlat, "Same-elevation move must NEVER hop or float")
        XCTAssertTrue(sawFlatRun, "Same-elevation move must set isRunningOnSurface for 4-frame gait")

        // 3. Kicking toy ball during active .aiCoding MUST pull pet off desk onto rug and bat the ball >= 2 times!
        var playDirector = PetDirector(initialState: .aiCoding, species: .cat)
        playDirector.kickToyBall()
        XCTAssertEqual(playDirector.ballPlayTimer, 270)

        var sawPounce = false
        var sawFloorChase = false
        var maxBats = 0

        for _ in 0..<320 {
            playDirector.step(nightMode: false)
            if playDirector.ballPounceTimer > 0 { sawPounce = true }
            if playDirector.ballPlayTimer > 0 && playDirector.isRunningOnSurface && abs(playDirector.y - PetDirector.floorY) <= 2.0 {
                sawFloorChase = true
            }
            maxBats = max(maxBats, playDirector.ballBatEventCounter)
        }

        XCTAssertTrue(sawFloorChase, "Pet must sprint along the rug chasing the toy ball even during .aiCoding")
        XCTAssertTrue(sawPounce, "Pet must trigger ballPounceTimer paw-bat pose when reaching the ball")
        XCTAssertGreaterThanOrEqual(maxBats, 2, "Pet must repeatedly bat the ball across the rug (got \(maxBats))")

        // After finishing ball play + happy rest, pet routes physically back to its .aiCoding desk workstation
        for _ in 0..<140 {
            playDirector.step(nightMode: false)
        }
        XCTAssertEqual(playDirector.ballPlayTimer, 0)
        XCTAssertEqual(playDirector.y, PetDirector.deskY, accuracy: 2.0, "Pet should hop back onto the desk after ball play concludes")
    }

    @MainActor
    func testUserInteractionNotInterruptedByLiveTelemetryAndHoverTooltips() {
        // 1. Clicking perch / desk / rug / coffee during active .aiCoding + mid-walk telemetry flickers
        // MUST NOT snap the pet back to typing on the keyboard!
        var director = PetDirector(initialState: .aiCoding, species: .cat)
        director.jumpToZone(.perch)

        // Simulate noisy 1Hz telemetry state changes while the pet is mid-walk!
        for frame in 0..<120 {
            if frame == 10 { director.setTarget(state: .networkBurst, species: .cat) }
            if frame == 25 { director.setTarget(state: .idle, species: .cat) }
            if frame == 45 { director.setTarget(state: .aiCoding, species: .cat) }
            director.step(nightMode: false)
        }
        XCTAssertEqual(director.currentZone, .perch, "Pet must finish walking to perch and STAY there despite .aiCoding & telemetry flickers")
        XCTAssertTrue(director.isUserRelaxing, "Pet must be in cozy relaxing companion mode rather than typing on keyboard")
        XCTAssertGreaterThan(director.userInteractionLockTicks, 150)

        // 2. Clicking desk ("上桌陪伴") during .aiCoding must keep pet in desk companion mode instead of snapping to keyboard
        director.jumpToZone(.desk)
        for frame in 0..<120 {
            if frame == 15 { director.setTarget(state: .aiCoding, species: .cat) }
            director.step(nightMode: false)
        }
        XCTAssertEqual(director.currentZone, .desk)
        XCTAssertTrue(director.isUserRelaxing)
        XCTAssertEqual(director.x, RoomZone.desk.anchor.x, accuracy: 2.0, "Pet should stay at companion desk spot, not snap back to keyboardX+23")

        // 3. Coffee break mid-walk telemetry flicker must NOT abort walking to coffee bar
        director.triggerCoffeeOrTeaBreak(isTea: false)
        for frame in 0..<150 {
            if frame == 12 { director.setTarget(state: .idle, species: .cat) }
            if frame == 28 { director.setTarget(state: .aiCoding, species: .cat) }
            director.step(nightMode: false)
        }
        XCTAssertEqual(director.currentZone, .coffeeBar)
        XCTAssertGreaterThan(director.activeDrinkTimer, 0, "Pet must arrive at coffee bar and sip continuously")

        // 4. Drag & drop onto windowsill during .aiCoding must stay on windowsill (not instantly jump back)
        director.beginDrag(at: 165, y: 74)
        director.endDrag(at: 165, y: 74)
        for frame in 0..<100 {
            if frame == 20 { director.setTarget(state: .aiCoding, species: .cat) }
            director.step(nightMode: false)
        }
        XCTAssertEqual(director.currentZone, .windowsill)
        XCTAssertTrue(director.isUserRelaxing)

        // 5. Emergency overheat alert MUST still break through immediately for hardware safety
        director.setTarget(state: .overheatOrMemAlert, species: .cat)
        XCTAssertEqual(director.userInteractionLockTicks, 0)
        XCTAssertFalse(director.isUserRelaxing)

        // 6. Verify all 8 interactive props expose non-empty Chinese hover hints & visualRects and hit-test cleanly
        #if os(macOS)
        let scene = CyberRoomMacEngine()
        #else
        let scene = CyberRoomSKScene(size: CGSize(width: 320, height: 180))
        #endif
        let probePoints: [(RoomPropKind, CGPoint)] = [
            (.deskLamp, CGPoint(x: 102, y: 84)),
            (.coffeeStation, CGPoint(x: 274, y: 96)),
            (.window, CGPoint(x: 165, y: 42)),
            (.plant, CGPoint(x: 64, y: 82)),
            (.vinylPlayer, CGPoint(x: 34, y: 82)),
            (.catPerch, CGPoint(x: 42, y: 44)),
            (.deskMac, CGPoint(x: 198, y: 98)),
            (.toyBall, scene.ballPosition)
        ]
        for (expectedProp, pt) in probePoints {
            XCTAssertFalse(expectedProp.hoverHint.isEmpty)
            let rect = expectedProp.visualRect(ballX: Double(scene.ballPosition.x), ballY: Double(scene.ballPosition.y))
            XCTAssertGreaterThan(rect.w, 8)
            XCTAssertGreaterThan(rect.h, 8)
            let isInteractive = scene.updateHover(at: pt)
            XCTAssertTrue(isInteractive, "Hovering \(expectedProp) at \(pt) should report interactive")
            if !scene.isPointNearPet(x: Double(pt.x), y: Double(pt.y)) {
                XCTAssertEqual(scene.currentHoveredProp, expectedProp, "Expected hovered prop \(expectedProp) at \(pt)")
            }
        }
        scene.updateHover(at: nil)
        XCTAssertNil(scene.currentHoveredProp)

        // 7. Direct AppKit MacRoomPointerNSView tracking-area, hover, click & drag callback verification (headless-safe)
        #if os(macOS)
        let pointerView = MacRoomPointerNSView(frame: NSRect(x: 0, y: 0, width: 960, height: 540))
        pointerView.updateTrackingAreas()
        XCTAssertTrue(pointerView.isFlipped, "MacRoomPointerNSView must use flipped top-left coordinates")
        XCTAssertTrue(pointerView.acceptsFirstResponder)
        XCTAssertTrue(pointerView.acceptsFirstMouse(for: nil))
        XCTAssertFalse(pointerView.trackingAreas.isEmpty, "MacRoomPointerNSView must register NSTrackingArea")
        let opts = pointerView.trackingAreas.first?.options ?? []
        XCTAssertTrue(opts.contains(.mouseMoved), "TrackingArea must include .mouseMoved for live hover tooltips")
        XCTAssertTrue(opts.contains(.activeAlways), "TrackingArea must include .activeAlways so hover works even in unfocused windows")
        #endif

        // 8. Composable Music / Vinyl + Pet Headphones combo works alongside .aiCoding and relaxing zones!
        var comboDirector = PetDirector(initialState: .aiCoding, species: .cat)
        for _ in 0..<40 { comboDirector.step(nightMode: false, musicActive: true) }
        XCTAssertGreaterThan(comboDirector.blend.coding, 0.85, "Pet keeps coding animation blend during .aiCoding")
        XCTAssertLessThan(comboDirector.blend.visorDrop, 0.05, "Pet keeps cute eyes uncovered during .aiCoding unless eyewear is explicitly equipped")
        XCTAssertGreaterThan(comboDirector.blend.headphonesDrop, 0.85, "Pet ALSO puts on headphones when vinyl/music is active!")

        comboDirector.jumpToZone(.windowsill)
        for _ in 0..<80 { comboDirector.step(nightMode: false, musicActive: true) }
        XCTAssertEqual(comboDirector.currentZone, .windowsill)
        XCTAssertGreaterThan(comboDirector.blend.headphonesDrop, 0.85, "Pet keeps wearing headphones while lounging on windowsill!")

        // Turning off vinyl/music smoothly takes off headphones
        for _ in 0..<40 { comboDirector.step(nightMode: false, musicActive: false) }
        XCTAssertLessThan(comboDirector.blend.headphonesDrop, 0.1)
    }

    func testSpeciesDistinctAnimationsAndRoomRandomEvents() {
        // 1. Verify Cat & Dog have 5 distinct species-exclusive animations each (disjoint!)
        let catIds = Set(PetDirector.catExclusiveBehaviors.map(\.id))
        let dogIds = Set(PetDirector.dogExclusiveBehaviors.map(\.id))
        XCTAssertEqual(catIds.count, 5)
        XCTAssertEqual(dogIds.count, 5)
        XCTAssertTrue(catIds.isDisjoint(with: dogIds))

        // 2. Anti-repeat "换动作" for Cat must only pick cat-exclusive behaviors and not repeat consecutively!
        var catDir = PetDirector(initialState: .aiCoding, species: .cat)
        var seenCat: [String] = []
        for _ in 0..<5 {
            catDir.triggerRandomBehavior()
            let bid = catDir.effectiveBehaviorId
            XCTAssertTrue(catIds.contains(bid), "Cat random showcase must pick a cat-exclusive habit (got \(bid))")
            if let prev = seenCat.last {
                XCTAssertNotEqual(bid, prev, "Anti-repeat must not pick the exact same animation twice in a row")
            }
            seenCat.append(bid)
            for _ in 0..<25 { catDir.step(nightMode: false) }
        }
        XCTAssertGreaterThanOrEqual(Set(seenCat).count, 4, "5 random clicks should show at least 4 distinct cat animations")

        // 3. Anti-repeat "换动作" for Dog must only pick dog-exclusive behaviors!
        var dogDir = PetDirector(initialState: .aiCoding, species: .dog)
        var seenDog: [String] = []
        for _ in 0..<5 {
            dogDir.triggerRandomBehavior()
            let bid = dogDir.effectiveBehaviorId
            XCTAssertTrue(dogIds.contains(bid), "Dog random showcase must pick a dog-exclusive habit (got \(bid))")
            seenDog.append(bid)
            for _ in 0..<25 { dogDir.step(nightMode: false) }
        }
        XCTAssertGreaterThanOrEqual(Set(seenDog).count, 4, "5 random clicks should show at least 4 distinct dog animations")

        // 4. All 5 unscripted room random events spawn, animate, hit-test, interact & render cleanly!
        let renderer = PixelCanvasRenderer()
        let snap = PawStatSnapshot(
            hostId: "event-test",
            hostName: "M4 Mac mini",
            chipName: "Apple M4 Pro",
            timestamp: 1_764_691_200,
            uptimeSeconds: 86400,
            petActivityState: .idle,
            cpu: idleCPU,
            gpu: idleGPU,
            memory: normalMem,
            power: PowerMetrics(totalWatts: 14.0, cpuWatts: 6.0, gpuWatts: 2.0, aneWatts: 0.5, todayKwh: 0.1),
            thermal: coolThermal,
            network: quietNet,
            volumes: [],
            media: .none,
            activeAIApps: [],
            topProcesses: []
        )

        for kind in RoomRandomEventKind.allCases {
            XCTAssertFalse(kind.hoverHint.isEmpty)
            let spawned = catDir.triggerRandomEvent(kind: kind)
            XCTAssertEqual(spawned, kind)
            for _ in 0..<15 { catDir.step(nightMode: false) }
            guard let ev = catDir.activeEvent else {
                XCTFail("Expected active event \(kind)")
                continue
            }
            XCTAssertTrue(ev.hitTest(x: ev.x, y: ev.y), "Active event \(kind) must hit-test at its center")
            let img = renderer.renderFrame(
                director: catDir,
                genome: .orangeCat,
                snapshot: snap,
                cpuHistory: [12, 18, 22],
                gpuHistory: [8, 10, 12],
                tick: 42,
                pokeTimer: 0,
                hoveringRandomEvent: true
            )
            XCTAssertNotNil(img, "Renderer must render active random event \(kind)")

            let interacted = catDir.interactWithActiveEvent()
            XCTAssertEqual(interacted, kind)
            XCTAssertNil(catDir.activeEvent)
            XCTAssertTrue(catDir.isUserInteractionProtected, "Interacting with \(kind) should trigger a protected celebration")
        }

        // 5. Render all 10 species-exclusive habits cleanly
        for id in catIds {
            catDir.triggerSpeciesBehavior(id: id)
            for _ in 0..<25 { catDir.step(nightMode: false, musicActive: true) }
            let frame = renderer.renderFrame(director: catDir, genome: .orangeCat, snapshot: snap, cpuHistory: [10], gpuHistory: [5], tick: 30, pokeTimer: 0)
            XCTAssertNotNil(frame, "Failed to render cat habit \(id)")
        }
        let dogGenome = PetGenome.allPresets.first(where: { $0.species == .dog }) ?? .orangeCat
        for id in dogIds {
            dogDir.triggerSpeciesBehavior(id: id)
            for _ in 0..<25 { dogDir.step(nightMode: false, musicActive: true) }
            let frame = renderer.renderFrame(director: dogDir, genome: dogGenome, snapshot: snap, cpuHistory: [10], gpuHistory: [5], tick: 30, pokeTimer: 0)
            XCTAssertNotNil(frame, "Failed to render dog habit \(id)")
        }

        // 6. Low-load autonomy: quiet Mac triggers lying-down sleep / random event / species habit & wakes on load spike!
        var calmDir = PetDirector(initialState: .idle, species: .cat)
        var sawLowLoadActivity = false
        for _ in 0..<360 {
            calmDir.step(nightMode: false, musicActive: false, lowSystemLoad: true)
            if calmDir.isShowcasingSpeciesBehavior || calmDir.activeEvent != nil {
                sawLowLoadActivity = true
                break
            }
        }
        XCTAssertTrue(sawLowLoadActivity, "Low-load calm period must autonomously trigger lying-down sleep, random event, or species habit")

        // Render both deep lying-down sleep poses cleanly
        for sleepId in ["sleep_side_nap", "sleep_perch_curl"] {
            calmDir.triggerSpeciesBehavior(id: sleepId)
            for _ in 0..<30 { calmDir.step(nightMode: false, musicActive: false, lowSystemLoad: true) }
            let frame = renderer.renderFrame(director: calmDir, genome: .orangeCat, snapshot: snap, cpuHistory: [4], gpuHistory: [2], tick: 48, pokeTimer: 0)
            XCTAssertNotNil(frame, "Failed to render sleep pose \(sleepId)")
        }
    }

    func testPhase2GenomeCareerBadgesShopAndWeeklyReport() throws {
        // 1. PetGenome v1 -> v2 backward-compatible JSON decoding
        let legacyGenomeJSON = """
        {
          "schemaVersion": 1,
          "petId": "pet_01_daju",
          "name": "旧版大橘",
          "species": "cat",
          "bodyTemplate": "cat_chubby",
          "earStyle": "pointed",
          "pattern": "tabby_bicolor",
          "palette": {
            "primaryFur": "#E89B4B",
            "secondaryFur": "#B86628",
            "bellyFur": "#F7EFE2",
            "earInner": "#F0A4A8",
            "eyes": "#4CD97B",
            "nose": "#E07A86",
            "collar": "#E04848"
          },
          "markings": {
            "whitePaws": true,
            "whiteTailTip": true,
            "foreheadM": true,
            "eyePatch": "none"
          },
          "accessories": {
            "collarBell": true,
            "cyberVisorColor": "#38BDF8"
          }
        }
        """.data(using: .utf8)!
        let decodedV1Genome = try JSONDecoder().decode(PetGenome.self, from: legacyGenomeJSON)
        XCTAssertEqual(decodedV1Genome.name, "旧版大橘")
        XCTAssertEqual(decodedV1Genome.bodyType, .chubby)
        XCTAssertEqual(decodedV1Genome.eyeStyle, .round)
        XCTAssertEqual(decodedV1Genome.palette.secondaryEye, "#F59E0B")
        XCTAssertTrue(decodedV1Genome.markings.blush)
        XCTAssertTrue(decodedV1Genome.markings.whiskers)
        XCTAssertFalse(decodedV1Genome.markings.whiteScarf)
        XCTAssertEqual(decodedV1Genome.accessories.neckwear, .bellCollar)
        XCTAssertEqual(decodedV1Genome.accessories.headwear, .none)

        // 2. Verify all 14 presets & PetGenomeStore persistence in /tmp
        let expectedIds = [
            "pet_01_daju", "pet_02_achai", "pet_03_heihei", "pet_04_sanhua", "pet_05_keji", "pet_06_jinmao",
            "pet_07_meiduan", "pet_08_xianluo", "pet_09_nainiu", "pet_10_lanmao", "pet_11_bianmu",
            "pet_12_samoye", "pet_13_redpanda", "pet_14_capybara"
        ]
        XCTAssertEqual(PetGenome.allPresets.map(\.petId), expectedIds)
        XCTAssertEqual(PetSpecies.allCases.map(\.displayName), ["猫猫", "狗狗", "小熊猫", "水豚"])
        XCTAssertEqual(PetEarStyle.airplane.displayName, "飞机耳")

        let genomeURL = URL(fileURLWithPath: "/tmp").appendingPathComponent("pawstat_genome_v2_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: genomeURL) }
        var customGenome = PetGenome.redPanda
        customGenome.accessories.headwear = .crown
        customGenome.accessories.handProp = .matchaBowl
        PetGenomeStore(storageURL: genomeURL).save(customGenome)
        XCTAssertEqual(PetGenomeStore(storageURL: genomeURL).load(), customGenome)

        // 3. PetLifeState v1 -> v2 backward-compatible JSON decoding
        let legacyLifeJSON = """
        {
          "level": 6,
          "xp": 40,
          "pawCoins": 180,
          "mood": 88,
          "energy": 76,
          "bond": 52,
          "coffeesDrunk": 3,
          "petsCount": 5,
          "ballsChased": 2,
          "plantsWatered": 1,
          "room": {
            "theme": "暖木书房",
            "skyMode": "自动昼夜",
            "weather": "晴朗",
            "lampMode": "暖光",
            "blindsClosed": false,
            "vinylSpinning": false,
            "plantStage": 2,
            "coffeeBrewingTicks": 0
          }
        }
        """.data(using: .utf8)!
        var life = try JSONDecoder().decode(PetLifeState.self, from: legacyLifeJSON)
        XCTAssertEqual(life.level, 6)
        XCTAssertEqual(life.careerTitle, "机房运维专员")
        XCTAssertEqual(life.focus, 78.0)
        XCTAssertEqual(life.room.decorItem(for: .deskComputer).id, "decor_mac_mini")
        XCTAssertEqual(life.unlockedThemeRawValues.count, 4)

        // 4. Career title progression ladder
        var tierTest = PetLifeState(level: 1)
        XCTAssertEqual(tierTest.careerTitle, "见习值班小宠")
        tierTest.level = 5
        XCTAssertEqual(tierTest.careerTitle, "机房运维专员")
        tierTest.level = 15
        XCTAssertEqual(tierTest.careerTitle, "全栈 AI 架构宠")
        tierTest.level = 30
        XCTAssertEqual(tierTest.careerTitle, "首席算力值班官")
        tierTest.level = 50
        XCTAssertEqual(tierTest.careerTitle, "传说暖屋守护神")

        // 5. Non-punitive welcome back check (>= 4h greets & restores; < 4h nil)
        let t0: Int64 = 1_764_700_000
        life.lastActiveTimestamp = t0
        XCTAssertNil(life.checkWelcomeBack(petName: "大橘", now: t0 + 3600))
        let moodBefore = life.mood
        let energyBefore = life.energy
        let bondBefore = life.bond
        let greeting = life.checkWelcomeBack(petName: "大橘", now: t0 + 6 * 3600)
        XCTAssertNotNil(greeting)
        XCTAssertGreaterThanOrEqual(life.mood, moodBefore)
        XCTAssertGreaterThanOrEqual(life.energy, energyBefore)
        XCTAssertGreaterThanOrEqual(life.bond, bondBefore)

        // 6. All 20 badges auto-unlock, PawCoins reward, progress(for:), badgeWall hitTest, and 3-badge pin limit
        XCTAssertEqual(PawBadgeDefinition.allBadges.count, 20)
        // Verify badgeWall prop hitTest & visualRect without overlapping coffeeStation
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 286, y: 36, ballX: 212, ballY: 154), .badgeWall)
        XCTAssertEqual(RoomPropKind.hitTestProp(x: 270, y: 85, ballX: 212, ballY: 154), .coffeeStation)
        let wallRect = RoomPropKind.badgeWall.visualRect()
        XCTAssertEqual(wallRect.x, 262)
        XCTAssertEqual(wallRect.y, 16)
        XCTAssertEqual(wallRect.w, 52)
        XCTAssertEqual(wallRect.h, 40)

        // Mid-progress check across all 20 badges
        var partialLife = PetLifeState(level: 4, coffeesDrunk: 3, petsCount: 7, ballsChased: 2, plantsWatered: 1)
        partialLife.totalCompanionMinutes = 24
        partialLife.aiCodingMinutes = 15
        partialLife.localLLMMinutes = 5
        partialLife.musicMinutes = 10
        partialLife.randomEventsCompleted = 1
        partialLife.peakSocTempSeen = 58.0
        partialLife.coolDutyStreakMinutes = 20
        for badge in PawBadgeDefinition.allBadges {
            let prog = badge.progress(for: partialLife)
            XCTAssertGreaterThan(prog.target, 0, "Badge \(badge.id) target must be > 0")
            XCTAssertFalse(prog.unit.isEmpty, "Badge \(badge.id) unit must not be empty")
            XCTAssertGreaterThanOrEqual(prog.ratio, 0.0)
            XCTAssertLessThanOrEqual(prog.ratio, 1.0)
        }
        let petProg = try XCTUnwrap(PawBadgeDefinition.badge(id: "pet_lover_20")).progress(for: partialLife)
        XCTAssertEqual(petProg, PawBadgeProgress(current: 7, target: 20, unit: "次"))
        XCTAssertEqual(petProg.ratio, 0.35, accuracy: 1e-6)
        let tempProg = try XCTUnwrap(PawBadgeDefinition.badge(id: "thermal_survivor")).progress(for: partialLife)
        XCTAssertEqual(tempProg, PawBadgeProgress(current: 58, target: 78, unit: "°C"))

        life.petsCount = 25
        life.coffeesDrunk = 12
        life.ballsChased = 30
        life.plantsWatered = 15
        life.randomEventsCompleted = 18
        life.totalCompanionMinutes = 700
        life.aiCodingMinutes = 650
        life.localLLMMinutes = 45
        life.musicMinutes = 40
        life.coolDutyStreakMinutes = 90
        life.peakSocTempSeen = 82.5
        life.level = 16
        life.pawCoins = 500

        // Buy 2 decor items so ownedDecorIds reaches 8 (6 free defaults + 2 purchased)
        XCTAssertTrue(life.purchaseDecor("decor_mac_studio"))
        XCTAssertTrue(life.purchaseDecor("decor_pixel_clock"))
        XCTAssertEqual(life.room.decorItem(for: .deskComputer).id, "decor_mac_studio")
        XCTAssertEqual(life.room.decorItem(for: .leftDesk).id, "decor_pixel_clock")

        let unlocked = life.evaluateBadges(petName: "大橘", now: t0 + 7 * 3600)
        XCTAssertEqual(unlocked.count, 20, "All 20 badges should unlock when criteria are met")
        XCTAssertEqual(life.unlockedBadgeIds.count, 20)
        XCTAssertEqual(life.pinnedBadgeIds.count, 3, "Auto-pin must cap at 3 badges")

        // Attempting to pin a 4th badge must keep count at 3; unpinning then pinning works
        life.togglePinBadge("level_15_architect")
        XCTAssertEqual(life.pinnedBadgeIds.count, 3)
        let firstPinned = life.pinnedBadgeIds[0]
        life.togglePinBadge(firstPinned)
        XCTAssertEqual(life.pinnedBadgeIds.count, 2)
        life.togglePinBadge("level_15_architect")
        XCTAssertEqual(life.pinnedBadgeIds.count, 3)
        XCTAssertTrue(life.pinnedBadgeIds.contains("level_15_architect"))

        // 7. 6 Room themes unlock & purchase gating
        XCTAssertEqual(RoomTheme.retroStudio.unlockCost, 120)
        XCTAssertEqual(RoomTheme.orbitalDeck.unlockCost, 220)
        var poorLife = PetLifeState(pawCoins: 50)
        XCTAssertFalse(poorLife.purchaseTheme(.orbitalDeck))
        XCTAssertFalse(poorLife.purchaseDecor("decor_gold_trophy"))
        XCTAssertTrue(life.purchaseTheme(.retroStudio))
        XCTAssertEqual(life.room.theme, .retroStudio)
        XCTAssertTrue(life.purchaseTheme(.orbitalDeck))
        XCTAssertEqual(life.room.theme, .orbitalDeck)

        // 8. WeeklyDutyReport generation from TelemetryHistoryStore + PetLifeState + PetGenome
        let histURL = URL(fileURLWithPath: "/tmp").appendingPathComponent("pawstat_weekly_hist_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: histURL) }
        let histStore = TelemetryHistoryStore(storageURL: histURL)
        let snap = PawStatSnapshot(
            hostId: "m4-pro",
            hostName: "Still's M4 Pro",
            chipName: "Apple M4 Pro",
            timestamp: t0,
            uptimeSeconds: 14_400,
            petActivityState: .aiCoding,
            cpu: CPUMetrics(totalPercent: 42, pCorePercent: 48, eCorePercent: 22, userPercent: 34, systemPercent: 8),
            gpu: GPUMetrics(utilizationPercent: 25),
            memory: normalMem,
            power: PowerMetrics(totalWatts: 18.5, cpuWatts: 10.2, gpuWatts: 4.1, aneWatts: 0.4, todayKwh: 0.24),
            thermal: ThermalMetrics(socCelsius: 64.5, fanRpm: 1600, thermalState: .nominal),
            network: quietNet,
            volumes: [],
            media: .none,
            activeAIApps: [],
            topProcesses: [ProcessMetrics(pid: 1, name: "Cursor", label: "Cursor", cpuPercent: 18, memoryBytes: 4_000_000_000)]
        )
        histStore.record(snapshot: snap)
        let report = WeeklyDutyReport.build(from: histStore, life: life, genome: customGenome, snapshot: snap, electricityPrice: 0.62)
        XCTAssertEqual(report.petName, customGenome.name)
        XCTAssertEqual(report.speciesName, "小熊猫")
        XCTAssertEqual(report.topAppName, "Cursor")
        XCTAssertEqual(report.unlockedBadgeCount, 20)
        XCTAssertEqual(report.totalBadgeCount, 20)
        XCTAssertGreaterThanOrEqual(report.peakSocCelsius, 82.5)
        XCTAssertGreaterThan(report.estimatedKwh, 0)
        XCTAssertEqual(report.signature, "pawstat.app")

        // 9. PetDirector handles new species (.redPanda & .capybara) cleanly
        for sp in [PetSpecies.redPanda, PetSpecies.capybara] {
            var dir = PetDirector(initialState: .idle, species: sp)
            dir.triggerRandomBehavior()
            for _ in 0..<25 { dir.step(nightMode: false) }
            XCTAssertFalse(dir.narrative.isEmpty, "Species \(sp.rawValue) must produce a non-empty narrative")
        }
    }

    func testPhase3GuardianAlertsLongTaskAndPomodoro() throws {
        // 1. Enum display labels & PomodoroState countdown / pause / reset / completion
        XCTAssertEqual(AmbientSoundKind.allCases.map(\.displayName), ["关闭", "窗外细雨", "轻柔键盘", "暖屋咖啡馆", "柔和白噪"])
        XCTAssertEqual(FloatingPetMode.allCases.map(\.displayName), ["透明小宠", "迷你暖屋"])

        var pomo = PomodoroState(focusMinutes: 1, breakMinutes: 1)
        XCTAssertEqual(pomo.formattedRemaining, "01:00")
        XCTAssertFalse(pomo.isFocusingActive)
        pomo.startFocus(minutes: 1)
        XCTAssertTrue(pomo.isFocusingActive)
        XCTAssertEqual(pomo.tick(), .none)
        XCTAssertEqual(pomo.formattedRemaining, "00:59")
        XCTAssertGreaterThan(pomo.progress, 0)

        pomo.togglePause()
        XCTAssertFalse(pomo.isFocusingActive)
        XCTAssertEqual(pomo.tick(), .none)
        XCTAssertEqual(pomo.formattedRemaining, "00:59", "Paused timer must not decrement")

        pomo.togglePause()
        var focusEvent: PomodoroTickEvent = .none
        for _ in 0..<59 {
            focusEvent = pomo.tick()
        }
        XCTAssertEqual(focusEvent, .focusCompleted(minutes: 1))
        XCTAssertEqual(pomo.phase, .completed)
        XCTAssertEqual(pomo.completedSessionsToday, 1)
        XCTAssertEqual(pomo.progress, 1.0)

        pomo.startBreak()
        XCTAssertEqual(pomo.phase, .shortBreak)
        XCTAssertTrue(pomo.isBreakSleepingActive)
        XCTAssertFalse(pomo.isFocusingActive)
        pomo.togglePause()
        XCTAssertFalse(pomo.isBreakSleepingActive)
        pomo.togglePause()
        XCTAssertTrue(pomo.isBreakSleepingActive)
        var breakEvent: PomodoroTickEvent = .none
        for _ in 0..<60 {
            breakEvent = pomo.tick()
        }
        XCTAssertEqual(breakEvent, .breakCompleted)
        XCTAssertEqual(pomo.phase, .idle)
        XCTAssertFalse(pomo.isBreakSleepingActive)

        // Verify PetDirector force-sleep stays asleep across 200 ticks + telemetry .aiCoding transitions and wakes cleanly
        var sleepDir = PetDirector(initialState: .idle, species: .cat)
        sleepDir.setForceSleep(true)
        XCTAssertTrue(sleepDir.isForceSleeping)
        XCTAssertTrue(sleepDir.narrative.contains("小憩"))
        sleepDir.setTarget(state: .aiCoding, species: .cat)
        for _ in 0..<220 {
            sleepDir.step(nightMode: false, musicActive: true)
        }
        XCTAssertTrue(sleepDir.isForceSleeping)
        XCTAssertTrue(sleepDir.effectiveBehaviorId == "sleep_perch_curl" || sleepDir.effectiveBehaviorId == "sleep_side_nap")
        XCTAssertLessThan(sleepDir.blend.headphonesDrop, 0.05, "Pet must take off headphones while sleeping during short break")

        sleepDir.setForceSleep(false)
        XCTAssertFalse(sleepDir.isForceSleeping)
        XCTAssertTrue(sleepDir.narrative.contains("小憩结束"))
        XCTAssertNotEqual(sleepDir.effectiveBehaviorId, "sleep_perch_curl")
        XCTAssertNotEqual(sleepDir.effectiveBehaviorId, "sleep_side_nap")

        pomo.startFocus(minutes: 25)
        pomo.reset()
        XCTAssertEqual(pomo.phase, .idle)
        XCTAssertEqual(pomo.formattedRemaining, "25:00")
        XCTAssertFalse(pomo.isRunning)

        // 2. GuardianConfigStore JSON save/load roundtrip in /tmp
        let cfgURL = URL(fileURLWithPath: "/tmp").appendingPathComponent("pawstat_guardian_cfg_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: cfgURL) }
        var cfg = GuardianConfig()
        cfg.highTempThresholdC = 86.0
        cfg.floatingPetEnabled = true
        cfg.floatingPetMode = .miniRoom
        cfg.notchCompanionEnabled = true
        cfg.ambientSound = .rain
        cfg.ambientVolume = 0.65
        GuardianConfigStore(storageURL: cfgURL).save(cfg)
        let reloadedCfg = GuardianConfigStore(storageURL: cfgURL).load()
        XCTAssertEqual(reloadedCfg, cfg)

        // Unwritable path degrades gracefully
        let badCfgStore = GuardianConfigStore(storageURL: URL(fileURLWithPath: "/dev/null/impossible/guardian.json"))
        badCfgStore.save(cfg)
        XCTAssertEqual(badCfgStore.load(), .defaultConfig)

        // 3. GuardianAlertEngine: High Temp sustained + cooldown, Memory, Low Disk, Runaway Process, Slow Charge, Long Task
        func makeSnap(
            ts: Int64,
            socC: Double = 52,
            swapGB: Double = 0,
            memPressure: MemoryPressureLevel = .normal,
            freeDiskGB: Double = 120,
            totalWatts: Double = 12,
            battery: BatteryMetrics? = nil,
            procs: [ProcessMetrics] = []
        ) -> PawStatSnapshot {
            PawStatSnapshot(
                hostId: "test",
                hostName: "M4 Pro",
                chipName: "Apple M4 Pro",
                timestamp: ts,
                uptimeSeconds: 3600,
                petActivityState: .idle,
                cpu: idleCPU,
                gpu: idleGPU,
                memory: MemoryMetrics(
                    totalBytes: 32_000_000_000,
                    usedBytes: 16_000_000_000,
                    activeBytes: 8_000_000_000,
                    wiredBytes: 4_000_000_000,
                    compressedBytes: 4_000_000_000,
                    swapUsedBytes: UInt64(swapGB * 1_073_741_824.0),
                    pressure: memPressure
                ),
                power: PowerMetrics(totalWatts: totalWatts, cpuWatts: totalWatts * 0.6, gpuWatts: totalWatts * 0.2, aneWatts: 0.2, todayKwh: 0.1),
                thermal: ThermalMetrics(socCelsius: socC, fanRpm: 1600, thermalState: socC >= 85 ? .serious : .nominal),
                network: quietNet,
                volumes: [VolumeMetrics(
                    name: "Macintosh HD",
                    mountPoint: "/",
                    isExternal: false,
                    totalBytes: 500 * 1_073_741_824,
                    freeBytes: UInt64(freeDiskGB * 1_073_741_824.0),
                    readBytesPerSec: 0,
                    writeBytesPerSec: 0
                )],
                battery: battery,
                media: .none,
                activeAIApps: [],
                topProcesses: procs
            )
        }

        let engine = GuardianAlertEngine()
        let baseCfg = GuardianConfig() // 88C / 30s, runaway 180% / 30s, longTask 45% / 45s busy -> 15s idle, cooldown 300s
        let t0: Int64 = 1_764_800_000

        // High temp must NOT fire at t0 or t0+20s; MUST fire at t0+30s; MUST respect 300s cooldown at t0+60s
        XCTAssertTrue(engine.evaluate(snapshot: makeSnap(ts: t0, socC: 91), config: baseCfg, now: t0).isEmpty)
        XCTAssertTrue(engine.evaluate(snapshot: makeSnap(ts: t0 + 20, socC: 92), config: baseCfg, now: t0 + 20).isEmpty)
        let hotAlerts = engine.evaluate(snapshot: makeSnap(ts: t0 + 30, socC: 92), config: baseCfg, now: t0 + 30)
        XCTAssertEqual(hotAlerts.map(\.kind), [.highTemp])
        // Still hot 30s later -> suppressed by 300s cooldown
        XCTAssertTrue(engine.evaluate(snapshot: makeSnap(ts: t0 + 60, socC: 93), config: baseCfg, now: t0 + 60).isEmpty)

        // Runaway process sustained 30s + Low disk + High Swap + Slow charging
        let runawayProc = ProcessMetrics(pid: 4242, name: "runaway_worker", label: "RunawayApp", cpuPercent: 215, memoryBytes: 500_000_000)
        let slowBat = BatteryMetrics(chargePercent: 72, isCharging: false, isPluggedIn: true, timeRemainingMinutes: nil, cycleCount: 40, healthPercent: 95, temperatureCelsius: 34, wattage: 14, adapterWatts: 15)
        let firstSpike = engine.evaluate(
            snapshot: makeSnap(ts: t0 + 70, socC: 55, swapGB: 9.2, freeDiskGB: 6.5, totalWatts: 24, battery: slowBat, procs: [runawayProc]),
            config: baseCfg,
            now: t0 + 70
        )
        let spikeKinds = Set(firstSpike.map(\.kind))
        XCTAssertTrue(spikeKinds.contains(.memoryPressure))
        XCTAssertTrue(spikeKinds.contains(.lowDisk))
        XCTAssertTrue(spikeKinds.contains(.slowCharging))
        XCTAssertFalse(spikeKinds.contains(.runawayProcess), "Runaway process must require 30s sustained duration")

        let runawayTriggered = engine.evaluate(
            snapshot: makeSnap(ts: t0 + 100, socC: 55, swapGB: 1.0, freeDiskGB: 120, procs: [runawayProc]),
            config: baseCfg,
            now: t0 + 100
        )
        XCTAssertEqual(runawayTriggered.map(\.kind), [.runawayProcess])
        XCTAssertEqual(runawayTriggered.first?.relatedAppName, "RunawayApp")

        // Long task monitor: xcodebuild busy for 50s -> activeLongTaskSummary populated -> drops idle for 15s -> fires .longTaskCompleted
        let buildEngine = GuardianAlertEngine()
        let busyBuild = ProcessMetrics(pid: 8888, name: "xcodebuild", label: "xcodebuild", cpuPercent: 92, memoryBytes: 800_000_000)
        let idleBuild = ProcessMetrics(pid: 8888, name: "xcodebuild", label: "xcodebuild", cpuPercent: 2, memoryBytes: 400_000_000)

        for step in 0...5 {
            let ts = t0 + Int64(step * 10)
            let ev = buildEngine.evaluate(snapshot: makeSnap(ts: ts, procs: [busyBuild]), config: baseCfg, now: ts)
            XCTAssertTrue(ev.isEmpty)
        }
        let summary = try XCTUnwrap(buildEngine.activeLongTaskSummary)
        XCTAssertEqual(summary.appName, "xcodebuild")
        XCTAssertGreaterThanOrEqual(summary.busySeconds, 45)

        // Drops to idle at t0+60, settles for 15s -> completes at t0+75
        XCTAssertTrue(buildEngine.evaluate(snapshot: makeSnap(ts: t0 + 60, procs: [idleBuild]), config: baseCfg, now: t0 + 60).isEmpty)
        XCTAssertTrue(buildEngine.evaluate(snapshot: makeSnap(ts: t0 + 70, procs: []), config: baseCfg, now: t0 + 70).isEmpty)
        let completed = buildEngine.evaluate(snapshot: makeSnap(ts: t0 + 75, procs: []), config: baseCfg, now: t0 + 75)
        XCTAssertEqual(completed.map(\.kind), [.longTaskCompleted])
        XCTAssertEqual(completed.first?.relatedAppName, "xcodebuild")
        XCTAssertNil(buildEngine.activeLongTaskSummary)

        #if os(macOS)
        // 4. Zero-root executablePath(forPid:) returns real path for current test process
        let selfPath = ProcessCollector.executablePath(forPid: getpid())
        XCTAssertNotNil(selfPath)
        XCTAssertFalse(selfPath?.isEmpty ?? true)

        // 5. CoreAudio music rule matcher covers mainstream macOS music apps without false positives
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.tencent.QQMusicMac"), "QQ 音乐")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.apple.Music"), "Apple Music")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.spotify.client"), "Spotify")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.netease.163music"), "网易云音乐")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: nil, path: "/Applications/YesPlayMusic.app/Contents/MacOS/YesPlayMusic"), "YesPlayMusic")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: nil, path: "/Applications/lx-music-desktop.app/Contents/MacOS/lx-music-desktop"), "洛雪音乐")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.tidal.desktop"), "TIDAL")
        XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.audirvana.Audirvana-Studio"), "Audirvana")
        XCTAssertNil(MediaCollector.matchMusicAppName(bundleId: "com.google.Chrome", path: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"))
        #endif

        // 6. PawStatLiveActivityPayload Codable & Equatable roundtrip + platform manager check
        let livePayload = PawStatLiveActivityPayload(
            petName: "卡皮巴拉",
            speciesRaw: PetSpecies.capybara.rawValue,
            activityTitle: "番茄专注 24:18",
            statusSubtitle: "听歌中 · 窗外细雨",
            cpuPercent: 28.4,
            socCelsius: 54.0,
            totalWatts: 18.2,
            pomodoroRemainingSeconds: 1458,
            isBreakSleeping: false,
            isMusicPlaying: true,
            activeLongTask: "xcodebuild"
        )
        let encodedPayload = try JSONEncoder().encode(livePayload)
        let decodedPayload = try JSONDecoder().decode(PawStatLiveActivityPayload.self, from: encodedPayload)
        XCTAssertEqual(decodedPayload, livePayload)
        #if os(macOS)
        XCTAssertFalse(PawStatLiveActivityManager.isSystemActivityKitAvailable)
        #endif

        // 7. Dynamic hover hints & visualRects accurately reflect equipped shop decor (no stale "黄铜台灯"!)
        var customRoom = RoomInteractiveState()
        customRoom.equippedDecor[RoomDecorSlot.leftDesk.rawValue] = "decor_pixel_clock"
        let clockHint = RoomPropKind.deskLamp.dynamicHoverHint(roomState: customRoom)
        XCTAssertTrue(clockHint.contains("翻页像素钟"), "Expected flip clock hover hint, got: \(clockHint)")
        XCTAssertFalse(clockHint.contains("黄铜台灯"))
        let clockRect = RoomPropKind.deskLamp.dynamicVisualRect(roomState: customRoom)
        XCTAssertEqual(clockRect.x, 88)
        XCTAssertEqual(clockRect.y, 84)
        XCTAssertEqual(clockRect.w, 28)
        XCTAssertEqual(clockRect.h, 21)

        customRoom.equippedDecor[RoomDecorSlot.leftDesk.rawValue] = "decor_mini_fan"
        XCTAssertTrue(RoomPropKind.deskLamp.dynamicHoverHint(roomState: customRoom).contains("复古小风扇"))
        customRoom.equippedDecor[RoomDecorSlot.shelfMid.rawValue] = "decor_studio_monitors"
        XCTAssertTrue(RoomPropKind.vinylPlayer.dynamicHoverHint(roomState: customRoom).contains("监听音箱"))
        customRoom.equippedDecor[RoomDecorSlot.deskComputer.rawValue] = "decor_retro_crt"
        XCTAssertTrue(RoomPropKind.deskMac.dynamicHoverHint(roomState: customRoom).contains("CRT"))
        customRoom.equippedDecor[RoomDecorSlot.rightDesk.rawValue] = "decor_gold_trophy"
        XCTAssertTrue(RoomPropKind.coffeeStation.dynamicHoverHint(roomState: customRoom).contains("奖杯"))

        // 8. Jumping or dragging pet to .perch automatically settles into curled nest sleep (sleep_perch_curl)
        var perchDir = PetDirector(initialState: .idle, species: .cat)
        perchDir.jumpToZone(.perch)
        for _ in 0..<120 {
            perchDir.step(nightMode: false)
        }
        XCTAssertEqual(perchDir.currentZone, .perch)
        XCTAssertEqual(perchDir.effectiveBehaviorId, "sleep_perch_curl", "Arriving at cat perch must curl up to sleep inside the nest")
        XCTAssertTrue(perchDir.isUserRelaxing)

        var dogPerchDir = PetDirector(initialState: .idle, species: .dog)
        dogPerchDir.beginDrag(at: 45, y: 44)
        dogPerchDir.endDrag(at: 45, y: 44)
        for _ in 0..<40 {
            dogPerchDir.step(nightMode: false)
        }
        XCTAssertEqual(dogPerchDir.currentZone, .perch)
        XCTAssertEqual(dogPerchDir.effectiveBehaviorId, "sleep_perch_curl", "Dropping pet into nest must also curl up to sleep inside")
    }

    func testBluetoothPeripheralMultiSourceParsingClassificationAndIcons() throws {
        // 1. Legacy JSON backward compatibility (only `name` & `percent`)
        let legacyJSON = Data(#"{"name":"Magic Mouse","percent":74}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(BluetoothBatteryDevice.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.name, "Magic Mouse")
        XCTAssertEqual(decodedLegacy.percent, 74)
        XCTAssertEqual(decodedLegacy.kind, .other)
        XCTAssertNil(decodedLegacy.modelSubtitle)
        XCTAssertFalse(decodedLegacy.isCharging)
        XCTAssertFalse(decodedLegacy.hasSplitEarbudBattery)

        // 2. Apple 0x004C ProductID classification & UTI / SF Symbol mapping
        let ap3 = BluetoothBatteryDevice.classify(name: "Still's Buds", minorType: "Headphones", vendorId: 0x004C, productId: 0x2027)
        XCTAssertEqual(ap3.kind, .airPodsPro)
        XCTAssertEqual(ap3.modelSubtitle, "AirPods Pro 3")

        let ap4 = BluetoothBatteryDevice.classify(name: "My AirPods", minorType: "Headphones", vendorId: 0x004C, productId: 0x2019)
        XCTAssertEqual(ap4.kind, .airPodsGen3Or4)
        XCTAssertEqual(ap4.modelSubtitle, "AirPods 4")
        let ap4Dev = BluetoothBatteryDevice(name: "My AirPods", percent: 80, kind: ap4.kind, modelSubtitle: ap4.modelSubtitle, vendorId: 0x004C, productId: 0x2019)
        XCTAssertEqual(ap4Dev.systemUTTypeIdentifier, "com.apple.airpods-gen3")
        XCTAssertEqual(ap4Dev.sfSymbolName, "airpods.gen4")
        XCTAssertEqual(ap4Dev.caseSFSymbolName, "airpods.chargingcase.fill")

        let beatsFlex = BluetoothBatteryDevice.classify(name: "Beats", vendorId: 0x004C, productId: 0x2010)
        XCTAssertEqual(beatsFlex.kind, .beatsEarbuds)
        XCTAssertEqual(beatsFlex.modelSubtitle, "Beats Flex")
        let beatsFlexDev = BluetoothBatteryDevice(name: "Beats", percent: 70, kind: beatsFlex.kind, modelSubtitle: beatsFlex.modelSubtitle, vendorId: 0x004C, productId: 0x2010)
        XCTAssertEqual(beatsFlexDev.systemUTTypeIdentifier, "com.apple.beats-flex")
        XCTAssertEqual(beatsFlexDev.sfSymbolName, "beats.fit.pro")

        let beatsStudioBuds = BluetoothBatteryDevice(name: "Studio Buds", percent: 65, kind: .beatsEarbuds, vendorId: 0x004C, productId: 0x2011)
        XCTAssertEqual(beatsStudioBuds.systemUTTypeIdentifier, "com.apple.beats-studio-buds")

        let airPodsMax = BluetoothBatteryDevice.classify(name: "Studio Max", vendorId: 0x004C, productId: 0x201F)
        XCTAssertEqual(airPodsMax.kind, .airPodsMax)
        XCTAssertEqual(airPodsMax.modelSubtitle, "AirPods Max")

        #if os(macOS)
        // 3. Parse `pmset -g accps` (skips InternalBattery & preserves parentheses inside `AirPods Pro 3 (Still)`)
        let pmsetOutput = """
        Now drawing from 'AC Power'
         -InternalBattery-0 (id=9999999)\t100%; charged; 0:00 remaining present: true
         -MX Master 3S (id=1000001)\t60%; discharging; (no estimate) present: true
         -MCHOSE K87S-1 (id=1000002)\t52%; discharging; (no estimate) present: true
         -AirPods Pro 3 (Still) - Case (id=1000003)\t92%; charging; (no estimate) present: true
         -Disconnected Mouse (id=1000004)\t40%; discharging; (no estimate) present: false
        """
        let pmsetParsed = BatteryCollector.parsePmsetAccps(pmsetOutput)
        XCTAssertEqual(pmsetParsed.count, 3)
        XCTAssertFalse(pmsetParsed.contains(where: { $0.name.lowercased().contains("internalbattery") }))
        XCTAssertFalse(pmsetParsed.contains(where: { $0.name.contains("Disconnected") }))

        let pmsetKbd = try XCTUnwrap(pmsetParsed.first(where: { $0.name == "MCHOSE K87S-1" }))
        XCTAssertEqual(pmsetKbd.percent, 52)
        XCTAssertFalse(pmsetKbd.isCharging)

        let pmsetMouse = try XCTUnwrap(pmsetParsed.first(where: { $0.name == "MX Master 3S" }))
        XCTAssertEqual(pmsetMouse.percent, 60)

        let pmsetAirPodsCase = try XCTUnwrap(pmsetParsed.first(where: { $0.name == "AirPods Pro 3 (Still)" }))
        XCTAssertEqual(pmsetAirPodsCase.casePercent, 92)
        XCTAssertTrue(pmsetAirPodsCase.isCharging)

        // 4. Parse `system_profiler SPBluetoothDataType -json` (ignores device_not_connected)
        let spJSON = Data("""
        {
          "SPBluetoothDataType": [
            {
              "device_connected": [
                {
                  "AirPods Pro 3 (Still)": {
                    "device_address": "AA:BB:CC:DD:EE:FF",
                    "device_batteryLevelLeft": "96%",
                    "device_batteryLevelRight": "97%",
                    "device_batteryLevelCase": "92%",
                    "device_minorType": "Headphones",
                    "device_vendorID": "0x004C",
                    "device_productID": "0x2027"
                  }
                },
                {
                  "MCHOSE K87S-1": {
                    "device_minorType": "Keyboard",
                    "device_vendorID": "0x05AC",
                    "device_productID": "0x024F"
                  }
                },
                {
                  "MX Master 3S": {
                    "device_minorType": "Mouse",
                    "device_vendorID": "0x046D",
                    "device_productID": "0xB034"
                  }
                },
                {
                  "iPhone 16 Pro": {
                    "device_minorType": "Smartphone"
                  }
                }
              ],
              "device_not_connected": [
                {
                  "Old Keyboard": {
                    "device_batteryLevelMain": "15%",
                    "device_minorType": "Keyboard"
                  }
                }
              ]
            }
          ]
        }
        """.utf8)

        let profilerParsed = BatteryCollector.parseSPBluetoothJSON(spJSON)
        XCTAssertEqual(profilerParsed.count, 4, "Should parse all 4 connected devices and ignore device_not_connected")
        XCTAssertFalse(profilerParsed.contains(where: { $0.name == "Old Keyboard" }))

        // 5. Merge all 3 sources and verify ordering (Audio -> Keyboard -> Mouse), split battery, UTI & SF Symbols
        let merged = BatteryCollector.mergeBluetoothRecords(
            iokit: [],
            pmset: pmsetParsed,
            profiler: profilerParsed
        )
        XCTAssertEqual(merged.count, 3, "Device with no battery reading (iPhone 16 Pro) must be skipped")
        XCTAssertEqual(merged.map(\.name), ["AirPods Pro 3 (Still)", "MCHOSE K87S-1", "MX Master 3S"])

        let airpods = merged[0]
        XCTAssertEqual(airpods.kind, .airPodsPro)
        XCTAssertEqual(airpods.typeDisplayName, "AirPods Pro 3")
        XCTAssertEqual(airpods.percent, 96)
        XCTAssertEqual(airpods.leftPercent, 96)
        XCTAssertEqual(airpods.rightPercent, 97)
        XCTAssertEqual(airpods.casePercent, 92)
        XCTAssertTrue(airpods.hasSplitEarbudBattery)
        XCTAssertTrue(airpods.isCharging)
        XCTAssertEqual(airpods.vendorId, 0x004C)
        XCTAssertEqual(airpods.productId, 0x2027)
        XCTAssertEqual(airpods.systemUTTypeIdentifier, "com.apple.airpods-pro")
        XCTAssertEqual(airpods.sfSymbolName, "airpodspro")
        XCTAssertEqual(airpods.caseSFSymbolName, "airpodspro.chargingcase.wireless.fill")

        let keyboard = merged[1]
        XCTAssertEqual(keyboard.kind, .keyboard)
        XCTAssertEqual(keyboard.typeDisplayName, "蓝牙键盘")
        XCTAssertEqual(keyboard.percent, 52)
        XCTAssertFalse(keyboard.hasSplitEarbudBattery)
        XCTAssertEqual(keyboard.systemUTTypeIdentifier, "com.apple.graphic-icon.keyboard")
        XCTAssertEqual(keyboard.sfSymbolName, "keyboard.fill")

        let mouse = merged[2]
        XCTAssertEqual(mouse.kind, .mouse)
        XCTAssertEqual(mouse.typeDisplayName, "蓝牙鼠标")
        XCTAssertEqual(mouse.percent, 60)
        XCTAssertFalse(mouse.hasSplitEarbudBattery)
        XCTAssertEqual(mouse.systemUTTypeIdentifier, "com.apple.magic-mouse")
        XCTAssertEqual(mouse.sfSymbolName, "computermouse.fill")

        // Round-trip Codable verification of rich BluetoothBatteryDevice
        let encoded = try JSONEncoder().encode(merged)
        let decoded = try JSONDecoder().decode([BluetoothBatteryDevice].self, from: encoded)
        XCTAssertEqual(decoded, merged)
        #endif
    }

    func testSharedSnapshotBridgeAndLocalPetPhotoExtraction() throws {
        let now = Date()

        // 1. SharedWidgetSnapshotBridge roundtrip in /tmp (used by PawStatScreenSaver)
        let heavyCPU = CPUMetrics(
            totalPercent: 34.5,
            pCorePercent: 42.0,
            eCorePercent: 18.0,
            userPercent: 26.0,
            systemPercent: 8.5,
            perCorePercent: Array(repeating: 30.0, count: 14),
            loadAverage1m: 2.1
        )
        let fullSnap = PawStatSnapshot(
            hostId: "mac-mini-m4",
            hostName: "M4 Mac mini",
            chipName: "Apple M4",
            timestamp: Int64(now.timeIntervalSince1970),
            uptimeSeconds: 86_400,
            petActivityState: .aiCoding,
            cpu: heavyCPU,
            gpu: GPUMetrics(utilizationPercent: 22.0),
            memory: normalMem,
            power: PowerMetrics(totalWatts: 16.4, cpuWatts: 9.2, gpuWatts: 4.1, aneWatts: 0.4, todayKwh: 0.35),
            thermal: coolThermal,
            network: quietNet,
            volumes: [],
            battery: nil,
            sensors: (1...8).map { SensorReading(label: "S\($0)", category: "temp", value: 45, unit: "°C") },
            media: .none,
            activeAIApps: [ActiveAIApp(id: "claude", displayName: "Claude Code", category: "coding", cpuPercent: 18, memoryBytes: 512_000_000, isWorking: true)],
            topProcesses: []
        )

        let snapshotURL = URL(fileURLWithPath: "/tmp/pawstat_snapshot_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: snapshotURL) }
        let sharedSnap = SharedWidgetSnapshot(
            snapshot: fullSnap,
            genome: .orangeCat,
            isOnline: true,
            pomodoroRemainingSeconds: 1200,
            activeLongTask: "xcodebuild"
        )
        XCTAssertTrue(SharedWidgetSnapshotBridge.save(sharedSnap, customURL: snapshotURL))
        let loadedSnap = try XCTUnwrap(SharedWidgetSnapshotBridge.load(customURL: snapshotURL))
        XCTAssertEqual(loadedSnap, sharedSnap)

        #if os(macOS)
        // 2. PetPhotoAnalyzer.extractLocally with a synthetic warm orange-cat PNG in memory
        let syntheticSize = 64
        var rawRGBA = [UInt8](repeating: 0, count: syntheticSize * syntheticSize * 4)
        for y in 0..<syntheticSize {
            for x in 0..<syntheticSize {
                let idx = (y * syntheticSize + x) * 4
                let inCenter = x >= 10 && x < 54 && y >= 10 && y < 54
                if inCenter {
                    let isStripe = (y % 8 < 2)
                    rawRGBA[idx] = isStripe ? 0xB8 : 0xE8
                    rawRGBA[idx + 1] = isStripe ? 0x66 : 0x9B
                    rawRGBA[idx + 2] = isStripe ? 0x28 : 0x4B
                    rawRGBA[idx + 3] = 0xFF
                } else {
                    rawRGBA[idx] = 0xFA
                    rawRGBA[idx + 1] = 0xFA
                    rawRGBA[idx + 2] = 0xFA
                    rawRGBA[idx + 3] = 0xFF
                }
            }
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let provider = try XCTUnwrap(CGDataProvider(data: Data(rawRGBA) as CFData))
        let cgImg = try XCTUnwrap(CGImage(
            width: syntheticSize,
            height: syntheticSize,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: syntheticSize * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        let pngMutable = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(pngMutable, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImg, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        let orangeCatPNG = pngMutable as Data

        let aiResult = try XCTUnwrap(
            PetPhotoAnalyzer.extractLocally(fromImageData: orangeCatPNG, petName: "橘座", preferredSpecies: .cat)
        )
        XCTAssertTrue(["local_vision", "local_palette"].contains(aiResult.source))
        XCTAssertEqual(aiResult.genome.name, "橘座")
        XCTAssertEqual(aiResult.genome.species, .cat)
        XCTAssertTrue(["tabby_bicolor", "tabby"].contains(aiResult.genome.pattern))
        XCTAssertTrue(aiResult.genome.palette.primaryFur.hasPrefix("#"))
        XCTAssertEqual(aiResult.genome.palette.primaryFur.count, 7)

        let hexStr = String(aiResult.genome.palette.primaryFur.dropFirst())
        let hexVal = try XCTUnwrap(Int(hexStr, radix: 16))
        let r = (hexVal >> 16) & 0xFF
        let g = (hexVal >> 8) & 0xFF
        let b = hexVal & 0xFF
        XCTAssertGreaterThan(r, 180, "Extracted orange cat primary fur R should be warm high: \(aiResult.genome.palette.primaryFur)")
        XCTAssertGreaterThan(r, g)
        XCTAssertGreaterThan(g, b)

        let badgeData = try XCTUnwrap(aiResult.badgePNGData)
        XCTAssertGreaterThan(badgeData.count, 64)
        XCTAssertEqual(Array(badgeData.prefix(4)), [0x89, 0x50, 0x4E, 0x47], "Badge must be a valid PNG")
        let badgeSrc = try XCTUnwrap(CGImageSourceCreateWithData(badgeData as CFData, nil))
        let badgeCG = try XCTUnwrap(CGImageSourceCreateImageAtIndex(badgeSrc, 0, nil))
        XCTAssertEqual(badgeCG.width, 32)
        XCTAssertEqual(badgeCG.height, 32)
        #endif
    }

    func testOnDeviceVisionLabKMeansCoatPatterns() throws {
        #if os(macOS)
        func makeSyntheticPNG(size: Int = 96, pixel: (Int, Int) -> (UInt8, UInt8, UInt8)) throws -> Data {
            var rawRGBA = [UInt8](repeating: 0, count: size * size * 4)
            for y in 0..<size {
                for x in 0..<size {
                    let (r, g, b) = pixel(x, y)
                    let idx = (y * size + x) * 4
                    rawRGBA[idx] = r
                    rawRGBA[idx + 1] = g
                    rawRGBA[idx + 2] = b
                    rawRGBA[idx + 3] = 0xFF
                }
            }
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let provider = try XCTUnwrap(CGDataProvider(data: Data(rawRGBA) as CFData))
            let cgImg = try XCTUnwrap(CGImage(
                width: size,
                height: size,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: size * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            ))
            let out = NSMutableData()
            let dest = try XCTUnwrap(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(dest, cgImg, nil)
            XCTAssertTrue(CGImageDestinationFinalize(dest))
            return out as Data
        }

        func parseHexRGB(_ hex: String) throws -> (r: Int, g: Int, b: Int) {
            let trimmed = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
            let val = try XCTUnwrap(Int(trimmed, radix: 16))
            return ((val >> 16) & 0xFF, (val >> 8) & 0xFF, val & 0xFF)
        }

        // 1. High-contrast black + white tuxedo synthetic PNG -> crisp dark primary + bright white belly/secondary (NOT muddy grey!)
        let tuxedoPNG = try makeSyntheticPNG { x, y in
            let inSubject = x >= 12 && x < 84 && y >= 12 && y < 84
            guard inSubject else { return (0x7A, 0x9C, 0x82) }
            return y < 56 ? (0x16, 0x18, 0x20) : (0xF6, 0xF5, 0xF2)
        }
        let tuxedoRes = try XCTUnwrap(
            PetPhotoAnalyzer.analyzeLocally(fromImageData: tuxedoPNG, petName: "奶牛", preferredSpecies: .cat)
        )
        XCTAssertTrue(["tuxedo", "bicolor"].contains(tuxedoRes.genome.pattern), "Expected tuxedo/bicolor, got \(tuxedoRes.genome.pattern)")
        let tuxPrimary = try parseHexRGB(tuxedoRes.genome.palette.primaryFur)
        let tuxBelly = try parseHexRGB(tuxedoRes.genome.palette.bellyFur)
        XCTAssertLessThan(tuxPrimary.r, 85, "Tuxedo primary fur must stay dark, not muddy grey: \(tuxedoRes.genome.palette.primaryFur)")
        XCTAssertGreaterThan(tuxBelly.r, 215, "Tuxedo belly must stay bright white: \(tuxedoRes.genome.palette.bellyFur)")

        // 2. 3-color calico synthetic PNG (warm orange + dark brown/black + white) -> .calico
        let calicoPNG = try makeSyntheticPNG { x, y in
            let inSubject = x >= 12 && x < 84 && y >= 12 && y < 84
            guard inSubject else { return (0x7E, 0x9A, 0x84) }
            if y < 38 {
                return (0xEC, 0x92, 0x3C)
            } else if y < 60 {
                return (0x24, 0x1E, 0x1C)
            } else {
                return (0xFA, 0xF6, 0xEE)
            }
        }
        let calicoRes = try XCTUnwrap(
            PetPhotoAnalyzer.analyzeLocally(fromImageData: calicoPNG, petName: "团子", preferredSpecies: .cat)
        )
        XCTAssertEqual(calicoRes.genome.pattern, "calico", "3-color orange/dark/white coat must classify as calico")

        // 3. Striped warm orange tabby PNG -> warm orange primary + tabby/tabby_bicolor + valid 32×32 PNG badge
        let tabbyPNG = try makeSyntheticPNG { x, y in
            let inSubject = x >= 12 && x < 84 && y >= 12 && y < 84
            guard inSubject else { return (0xFA, 0xFA, 0xFA) }
            let isStripe = (y % 6 < 2)
            return isStripe ? (0xB4, 0x62, 0x24) : (0xEA, 0x9C, 0x4A)
        }
        let tabbyRes = try XCTUnwrap(
            PetPhotoAnalyzer.analyzeLocally(fromImageData: tabbyPNG, petName: "橘虎", preferredSpecies: .cat)
        )
        XCTAssertTrue(["tabby", "tabby_bicolor"].contains(tabbyRes.genome.pattern), "Expected tabby/tabby_bicolor, got \(tabbyRes.genome.pattern)")
        XCTAssertTrue(tabbyRes.genome.markings.foreheadM, "Tabby cat should enable foreheadM marking")
        let tabbyPrimary = try parseHexRGB(tabbyRes.genome.palette.primaryFur)
        XCTAssertGreaterThan(tabbyPrimary.r, 180)
        XCTAssertGreaterThan(tabbyPrimary.r, tabbyPrimary.g)
        XCTAssertGreaterThan(tabbyPrimary.g, tabbyPrimary.b)
        let tabbyBadge = try XCTUnwrap(tabbyRes.badgePNGData)
        XCTAssertEqual(Array(tabbyBadge.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        let tabbyBadgeSrc = try XCTUnwrap(CGImageSourceCreateWithData(tabbyBadge as CFData, nil))
        let tabbyBadgeCG = try XCTUnwrap(CGImageSourceCreateImageAtIndex(tabbyBadgeSrc, 0, nil))
        XCTAssertEqual(tabbyBadgeCG.width, 32)
        XCTAssertEqual(tabbyBadgeCG.height, 32)

        // 4. Solid cool blue-grey PNG -> cool grey-blue primary + solid
        let blueGreyPNG = try makeSyntheticPNG { x, y in
            let inSubject = x >= 12 && x < 84 && y >= 12 && y < 84
            guard inSubject else { return (0xF2, 0xEB, 0xDF) }
            return (0x76, 0x84, 0x96)
        }
        let blueGreyRes = try XCTUnwrap(
            PetPhotoAnalyzer.analyzeLocally(fromImageData: blueGreyPNG, petName: "蓝胖", preferredSpecies: .cat)
        )
        XCTAssertEqual(blueGreyRes.genome.pattern, "solid", "Uniform blue-grey coat must classify as solid")
        let bgRGB = try parseHexRGB(blueGreyRes.genome.palette.primaryFur)
        XCTAssertGreaterThan(bgRGB.b, bgRGB.r, "Cool blue-grey primary fur must retain cool blue tint: \(blueGreyRes.genome.palette.primaryFur)")
        XCTAssertTrue(blueGreyRes.breedHint.contains("蓝"), "Expected blue-grey breedHint, got \(blueGreyRes.breedHint)")
        #endif
    }

    func testCustomAutomationMonthlyReportAndIOReport() async throws {
        let now = Date()

        // 1. CustomAutomationConfig + CustomAutomationStore + matchingBubble priority + ProcessCollector custom rules
        let autoURL = URL(fileURLWithPath: "/tmp/pawstat_custom_auto_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: autoURL) }

        let blenderRule = CustomProcessRule(
            id: "r_blender",
            keyword: "blender",
            displayName: "Blender 3D",
            category: .creative,
            targetState: .heavyBuild,
            customBubbleText: "Blender 正在全力渲染中！",
            minCPUPercent: 10.0,
            isEnabled: true
        )
        let disabledRule = CustomProcessRule(
            id: "r_disabled",
            keyword: "notes",
            displayName: "Notes",
            category: .custom,
            targetState: .idle,
            customBubbleText: "不应触发",
            minCPUPercent: 1.0,
            isEnabled: false
        )
        let codingQuote = CustomPetQuote(id: "q_code", triggerState: .aiCoding, text: "代码写得丝滑，咖啡续杯中～", isEnabled: true)
        let anyQuote = CustomPetQuote(id: "q_any", triggerState: nil, text: "今天也在暖屋里安静值班！", isEnabled: true)

        let autoConfig = CustomAutomationConfig(
            processRules: [blenderRule, disabledRule],
            petQuotes: [codingQuote, anyQuote]
        )
        let autoStore = CustomAutomationStore(storageURL: autoURL)
        autoStore.save(autoConfig)
        XCTAssertEqual(autoStore.load(), autoConfig)

        #if os(macOS)
        let syntheticProcs = [
            ProcessMetrics(pid: 501, name: "Blender", label: "Blender", cpuPercent: 84.5, memoryBytes: 2_400_000_000),
            ProcessMetrics(pid: 502, name: "Notes", label: "Notes", cpuPercent: 5.0, memoryBytes: 80_000_000)
        ]
        let matchedCustomApps = ProcessCollector.matchCustomRules(autoConfig.processRules, against: syntheticProcs)
        XCTAssertEqual(matchedCustomApps.count, 1, "Only enabled matching custom rule should emit ActiveAIApp")
        let blenderApp = try XCTUnwrap(matchedCustomApps.first)
        XCTAssertEqual(blenderApp.id, "custom_r_blender")
        XCTAssertEqual(blenderApp.displayName, "Blender 3D")
        XCTAssertTrue(blenderApp.isWorking)
        XCTAssertEqual(autoConfig.preferredActivityState(for: matchedCustomApps), .heavyBuild)
        XCTAssertEqual(
            autoConfig.matchingBubble(for: matchedCustomApps, state: .heavyBuild, seed: 0),
            "Blender 正在全力渲染中！",
            "Active working custom process rule bubble must take highest priority"
        )
        #endif

        XCTAssertEqual(
            autoConfig.matchingBubble(for: [], state: .aiCoding, seed: 0),
            "代码写得丝滑，咖啡续杯中～",
            "Exact state quote must match when no custom process rule is active"
        )
        XCTAssertEqual(
            autoConfig.matchingBubble(for: [], state: .musicPlaying, seed: 3),
            "今天也在暖屋里安静值班！",
            "Wildcard quote (triggerState == nil) must match fallback states"
        )

        // 2. 30-Day MonthlyBattleReport.build aggregation
        let histURL = URL(fileURLWithPath: "/tmp/pawstat_monthly_hist_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: histURL) }
        let histStore = TelemetryHistoryStore(storageURL: histURL)

        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)
        for dayOffset in stride(from: 29, through: 0, by: -1) {
            guard let dayDate = cal.date(byAdding: .day, value: -dayOffset, to: todayStart) else { continue }
            for half in 0..<2 {
                let ts = Int64(dayDate.timeIntervalSince1970) + Int64(half) * 43_200 + 600
                let watts = dayOffset == 0 && half == 1 ? 32.0 : 20.0
                let snap = PawStatSnapshot(
                    hostId: "mac-m4",
                    hostName: "M4 Mac mini",
                    chipName: "Apple M4 Pro",
                    timestamp: ts,
                    uptimeSeconds: 100_000,
                    petActivityState: .aiCoding,
                    cpu: idleCPU,
                    gpu: idleGPU,
                    memory: normalMem,
                    power: PowerMetrics(totalWatts: watts, cpuWatts: watts * 0.6, gpuWatts: watts * 0.3, aneWatts: watts * 0.1, todayKwh: 0.4),
                    thermal: ThermalMetrics(socCelsius: dayOffset == 3 ? 78.5 : 52.0, fanRpm: 1600, thermalState: .nominal),
                    network: quietNet,
                    volumes: [],
                    media: .none,
                    activeAIApps: [],
                    topProcesses: [],
                    groupedProcesses: [GroupedProcessMetric(id: "cursor", label: "Cursor", executableName: "Cursor", primaryPid: 100, cpuPercent: 18.0, memoryBytes: 1_500_000_000, processCount: 5)]
                )
                histStore.record(snapshot: snap)
            }
        }

        var life = PetLifeState()
        life.totalCompanionMinutes = 1200
        life.aiCodingMinutes = 360
        let latestSnap = PawStatSnapshot(
            hostId: "mac-m4",
            hostName: "M4 Mac mini",
            chipName: "Apple M4 Pro",
            timestamp: Int64(now.timeIntervalSince1970),
            uptimeSeconds: 100_000,
            petActivityState: .aiCoding,
            cpu: idleCPU,
            gpu: idleGPU,
            memory: normalMem,
            power: PowerMetrics(totalWatts: 22.0, cpuWatts: 12.0, gpuWatts: 6.0, aneWatts: 1.0, todayKwh: 0.4),
            thermal: ThermalMetrics(socCelsius: 55.0, fanRpm: 1600, thermalState: .nominal),
            network: quietNet,
            volumes: [],
            media: .none,
            activeAIApps: [],
            topProcesses: [],
            groupedProcesses: [GroupedProcessMetric(id: "cursor", label: "Cursor", executableName: "Cursor", primaryPid: 100, cpuPercent: 18.0, memoryBytes: 1_500_000_000, processCount: 5)]
        )

        let monthly = MonthlyBattleReport.build(
            from: histStore,
            life: life,
            genome: .orangeCat,
            snapshot: latestSnap,
            electricityPrice: 0.62,
            now: now
        )
        XCTAssertEqual(monthly.dailyBuckets.count, 30, "Monthly report must retain 30 daily buckets")
        XCTAssertEqual(monthly.activeDays, 30)
        XCTAssertEqual(monthly.petName, PetGenome.orangeCat.name)
        XCTAssertEqual(monthly.topAppName, "Cursor")
        XCTAssertEqual(monthly.peakWatts, 32.0, accuracy: 0.1)
        XCTAssertEqual(monthly.peakSocCelsius, 78.5, accuracy: 0.1)
        XCTAssertEqual(monthly.aiCodingHours, 6.0, accuracy: 0.1)
        XCTAssertGreaterThan(monthly.totalKwh, 10.0)
        XCTAssertGreaterThan(monthly.estimatedCostCNY, 6.0)
        XCTAssertFalse(monthly.highlights.isEmpty)

        // 3. IOReportPowerReader unit conversions & zero-crash live sample
        #if os(macOS)
        XCTAssertEqual(try XCTUnwrap(IOReportPowerReader.wattsFromEnergy(rawValue: 12_500, unitLabel: "mJ", elapsedSeconds: 2.0)), 6.25, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(IOReportPowerReader.wattsFromEnergy(rawValue: 4_000_000, unitLabel: "uJ", elapsedSeconds: 1.0)), 4.0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(IOReportPowerReader.wattsFromEnergy(rawValue: 2_500_000, unitLabel: "µJ", elapsedSeconds: 0.5)), 5.0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(IOReportPowerReader.wattsFromEnergy(rawValue: 1_500_000_000, unitLabel: "nJ", elapsedSeconds: 1.0)), 1.5, accuracy: 0.01)
        XCTAssertNil(IOReportPowerReader.wattsFromEnergy(rawValue: -10, unitLabel: "mJ", elapsedSeconds: 1.0))
        XCTAssertNil(IOReportPowerReader.wattsFromEnergy(rawValue: 999_999_999, unitLabel: "mJ", elapsedSeconds: 1.0), "Insane >150W values must be rejected")

        // Live zero-crash smoke test (works cleanly whether Apple Silicon IOReport is available or sandbox-restricted)
        let ioReader = IOReportPowerReader()
        _ = ioReader.sampleWatts()
        try await Task.sleep(for: .milliseconds(200))
        if let livePower = ioReader.sampleWatts() {
            XCTAssertGreaterThanOrEqual(livePower.cpuWatts, 0)
            XCTAssertLessThanOrEqual(livePower.cpuWatts, 150)
            XCTAssertGreaterThanOrEqual(livePower.gpuWatts, 0)
            XCTAssertGreaterThanOrEqual(livePower.aneWatts, 0)
        }

        // Verify HostTelemetryEngine.setCustomProcessRules compiles & runs cleanly
        let engine = HostTelemetryEngine()
        await engine.setCustomProcessRules([blenderRule])
        _ = await engine.captureSnapshot()
        #endif
    }

    func testMultiLanguageSwitchEnglishAndExternalCatalog() throws {
        // 1. System locale detection
        XCTAssertEqual(AppLanguage.detectSystemLanguage(preferredLanguages: ["zh-Hans-CN"]), .zhHans)
        XCTAssertEqual(AppLanguage.detectSystemLanguage(preferredLanguages: ["zh-Hant-TW"]), .zhHans)
        XCTAssertEqual(AppLanguage.detectSystemLanguage(preferredLanguages: ["en-US"]), .en)
        XCTAssertEqual(AppLanguage.detectSystemLanguage(preferredLanguages: ["ja-JP"]), .en)
        XCTAssertEqual(AppLanguage.detectSystemLanguage(preferredLanguages: []), .en)

        func containsCJK(_ text: String) -> Bool {
            text.unicodeScalars.contains { scalar in
                (0x4E00...0x9FFF).contains(scalar.value)
            }
        }

        // 2. Live switch to English: verify ZERO CJK leaks across core models, presets, director, and reports
        PawL10n.withLanguage(.en) {
            XCTAssertTrue(PawL10n.isEnglish)
            XCTAssertEqual(HistoryRange.allCases.map(\.displayLabel), ["1M", "1H", "24H", "7D", "30D"])
            XCTAssertFalse(FanControlMode.allCases.map(\.displayName).contains(where: containsCJK))
            XCTAssertFalse(FanCurvePreset.allPresets.map(\.name).contains(where: containsCJK))
            XCTAssertFalse(PetSpecies.allCases.map(\.displayName).contains(where: containsCJK))
            XCTAssertFalse(PetActivityState.allCases.map(\.displayName).contains(where: containsCJK))
            XCTAssertFalse(RoomTheme.allCases.map(\.displayName).contains(where: containsCJK))
            XCTAssertFalse(AmbientSoundKind.allCases.map(\.displayName).contains(where: containsCJK))
            XCTAssertFalse(FloatingPetMode.allCases.map(\.displayName).contains(where: containsCJK))

            // Dynamic static var catalogs must reflect English immediately
            XCTAssertEqual(PetGenome.allPresets.count, 14)
            XCTAssertFalse(PetGenome.allPresets.map(\.name).contains(where: containsCJK))
            XCTAssertFalse(RoomDecorItem.allItems.map(\.name).contains(where: containsCJK))
            XCTAssertFalse(PawBadgeDefinition.allBadges.map(\.name).contains(where: containsCJK))
            XCTAssertFalse(PawBadgeDefinition.allBadges.map(\.description).contains(where: containsCJK))

            let life = PetLifeState()
            XCTAssertFalse(containsCJK(life.careerTitle), "English careerTitle leaked CJK: \(life.careerTitle)")

            var director = PetDirector(initialState: .aiCoding, species: .cat)
            director.step(nightMode: false)
            XCTAssertFalse(containsCJK(director.narrative), "English PetDirector narrative leaked CJK: \(director.narrative)")

            let btClass = BluetoothBatteryDevice.classify(name: "Keychron K8", minorType: "Keyboard")
            let btKeyboard = BluetoothBatteryDevice(name: "Keychron K8", percent: 80, kind: btClass.kind, modelSubtitle: btClass.modelSubtitle)
            XCTAssertFalse(containsCJK(btKeyboard.typeDisplayName), "English Bluetooth type leaked CJK: \(btKeyboard.typeDisplayName)")

            let now = Date()
            let snap = PawStatSnapshot(
                hostId: "mac-en",
                hostName: "MacBook Pro",
                chipName: "Apple M4 Pro",
                timestamp: Int64(now.timeIntervalSince1970),
                uptimeSeconds: 7200,
                petActivityState: .aiCoding,
                cpu: idleCPU,
                gpu: idleGPU,
                memory: normalMem,
                power: PowerMetrics(totalWatts: 18.0, cpuWatts: 10.0, gpuWatts: 4.0, aneWatts: 1.0, todayKwh: 0.3),
                thermal: coolThermal,
                network: quietNet,
                volumes: [],
                media: .none,
                activeAIApps: [],
                topProcesses: []
            )
            let histURL = URL(fileURLWithPath: "/tmp/pawstat_i18n_hist_\(UUID().uuidString).json")
            defer { try? FileManager.default.removeItem(at: histURL) }
            let histStore = TelemetryHistoryStore(storageURL: histURL)
            histStore.record(snapshot: snap)

            let weekly = WeeklyDutyReport.build(from: histStore, life: life, genome: .orangeCat, snapshot: snap, electricityPrice: 0.62)
            XCTAssertFalse(containsCJK(weekly.weeklyTitle), "English weeklyTitle leaked CJK: \(weekly.weeklyTitle)")
            XCTAssertFalse(containsCJK(weekly.speciesName))

            let monthly = MonthlyBattleReport.build(from: histStore, life: life, genome: .orangeCat, snapshot: snap, electricityPrice: 0.62, now: now)
            XCTAssertFalse(containsCJK(monthly.periodLabel), "English monthly periodLabel leaked CJK: \(monthly.periodLabel)")
            XCTAssertFalse(monthly.highlights.contains(where: containsCJK), "English monthly highlights leaked CJK: \(monthly.highlights)")

            // Verify English PNG reports render cleanly
            #if os(macOS)
            let weeklyImg = WeeklyReportImageRenderer.renderCGImage(report: weekly, genome: .orangeCat)
            XCTAssertNotNil(weeklyImg)
            let monthlyImg = MonthlyReportImageRenderer.renderCGImage(report: monthly, genome: .orangeCat)
            XCTAssertNotNil(monthlyImg)
            XCTAssertEqual(MediaCollector.matchMusicAppName(bundleId: "com.netease.163music"), "NetEase Music")
            #endif
        }

        // 3. Switching back restores Simplified Chinese immediately
        XCTAssertFalse(PawL10n.isEnglish)
        XCTAssertEqual(HistoryRange.allCases.map(\.displayLabel), ["1分", "1时", "24时", "7天", "30天"])

        // 4. External JSON catalog override (extensibility for additional languages)
        let catalogURL = URL(fileURLWithPath: "/tmp/pawstat_locale_override_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: catalogURL) }
        let jsonData = try JSONEncoder().encode(["Settings": "Preferences (Custom)"])
        try jsonData.write(to: catalogURL)
        XCTAssertTrue(PawL10n.loadExternalCatalog(languageCode: ResolvedAppLanguage.en.rawValue, from: catalogURL))
        PawL10n.withLanguage(.en) {
            XCTAssertEqual(L("设置", "Settings"), "Preferences (Custom)")
        }
        PawL10n.clearExternalCatalogs()
        PawL10n.withLanguage(.en) {
            XCTAssertEqual(L("设置", "Settings"), "Settings")
        }
    }

    #if os(macOS)
    func testOnDemandNetworkAndProcessDetailInspectors() {
        // 1. NetworkDetailInspector pure parsing helpers
        XCTAssertEqual(NetworkDetailInspector.formatMACAddress([0xAA, 0xBB, 0xCC, 0x01, 0x02, 0x03]), "aa:bb:cc:01:02:03")
        XCTAssertNil(NetworkDetailInspector.formatMACAddress([0, 0, 0, 0, 0, 0]))
        XCTAssertNil(NetworkDetailInspector.formatMACAddress([1, 2, 3]))

        let dns = NetworkDetailInspector.parseDNSDictionary([
            "ServerAddresses": ["1.1.1.1", "8.8.8.8"],
            "SearchDomains": ["local", "lan"]
        ])
        XCTAssertEqual(dns.servers, ["1.1.1.1", "8.8.8.8"])
        XCTAssertEqual(dns.domains, ["local", "lan"])

        let proxy = NetworkDetailInspector.parseProxyDictionary([
            "HTTPEnable": 1,
            "HTTPProxy": "127.0.0.1",
            "HTTPPort": 7890,
            "SOCKSEnable": 1,
            "SOCKSProxy": "127.0.0.1",
            "SOCKSPort": 7891
        ])
        XCTAssertTrue(proxy.hasAnyProxy)
        XCTAssertEqual(proxy.httpEndpoint, "127.0.0.1:7890")
        XCTAssertEqual(proxy.socksEndpoint, "127.0.0.1:7891")
        XCTAssertFalse(proxy.httpsEnabled)

        // Live capture runs safely without root privileges
        let liveNet = NetworkDetailInspector.capture()
        XCTAssertGreaterThanOrEqual(liveNet.interfaces.count, 0)

        // 2. ProcessDetailInspector bundle parsing & live self-inspection
        let samplePath = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"
        XCTAssertEqual(ProcessDetailInspector.extractAppBundlePath(fromPath: samplePath), "/Applications/Google Chrome.app")
        XCTAssertEqual(ProcessDetailInspector.extractAppBundleName(fromPath: samplePath), "Google Chrome")

        let selfPid = getpid()
        let selfInspect = ProcessDetailInspector.inspect(
            label: "xctest",
            primaryPid: selfPid,
            isGrouped: false,
            liveProcesses: [
                ProcessMetrics(pid: selfPid, name: "xctest", label: "xctest", cpuPercent: 1.5, memoryBytes: 32_000_000)
            ]
        )
        XCTAssertEqual(selfInspect.primaryPid, selfPid)
        XCTAssertFalse(selfInspect.members.isEmpty)
        XCTAssertGreaterThanOrEqual(selfInspect.totalThreads, 1)
        XCTAssertFalse(selfInspect.architecture.isEmpty)
        // Self-protection: must never allow terminating our own process
        XCTAssertFalse(selfInspect.canTerminate)
    }

    func testOnDemandDiskBatteryAndMemoryVMInspectors() {
        // 1. DiskDetailInspector base disk extraction & live root volume probe
        XCTAssertEqual(DiskDetailInspector.extractBaseBSDDisk(fromDeviceNode: "/dev/disk3s1s1"), "disk3")
        XCTAssertEqual(DiskDetailInspector.extractBaseBSDDisk(fromDeviceNode: "disk12s2"), "disk12")
        XCTAssertNil(DiskDetailInspector.extractBaseBSDDisk(fromDeviceNode: "map auto_home"))

        let rootDisk = DiskDetailInspector.inspect(mountPoint: "/", fallbackName: "Macintosh HD")
        XCTAssertEqual(rootDisk.mountPoint, "/")
        XCTAssertGreaterThan(rootDisk.totalBytes, 0)
        XCTAssertFalse(rootDisk.canEject)

        // 2. BatteryDetailInspector pure parsing (Apple Silicon BatteryData + AdapterDetails)
        let parsedBat = BatteryDetailInspector.parseSmartBatteryDetail([
            "BatteryInstalled": true,
            "CurrentCapacity": 84,
            "MaxCapacity": 100,
            "IsCharging": true,
            "ExternalConnected": true,
            "CycleCount": 42,
            "Voltage": 12450,
            "InstantAmperage": 2400,
            "Temperature": 30450,
            "BatteryData": [
                "DesignCapacity": 6249,
                "NominalChargeCapacity": 6120
            ],
            "AdapterDetails": [
                "Watts": 140,
                "AdapterVoltage": 28000,
                "Current": 5000,
                "Name": "140W USB-C Power Adapter"
            ]
        ], isLowPowerMode: false)
        XCTAssertTrue(parsedBat.isBatteryPresent)
        XCTAssertEqual(parsedBat.chargePercent, 84)
        XCTAssertEqual(parsedBat.healthPercent, 98)
        XCTAssertEqual(parsedBat.cycleCount, 42)
        XCTAssertEqual(parsedBat.adapterWatts, 140)
        XCTAssertEqual(parsedBat.adapterName, "140W USB-C Power Adapter")
        XCTAssertTrue(parsedBat.conditionHealthy)
        XCTAssertEqual(parsedBat.temperatureCelsius ?? 0, 31.4, accuracy: 0.2)

        // Live battery capture must never crash (works on both laptop and desktop Mac)
        _ = BatteryDetailInspector.capture()

        // 3. MemoryDetailInspector live VM breakdown
        let mem = MemoryDetailInspector.capture()
        XCTAssertGreaterThan(mem.totalBytes, 0)
        XCTAssertGreaterThan(mem.usedBytes, 0)
        XCTAssertLessThanOrEqual(mem.usedBytes, mem.totalBytes)
        XCTAssertGreaterThanOrEqual(mem.pressurePercent, 1)
        XCTAssertLessThanOrEqual(mem.pressurePercent, 100)
    }

    func testAppleSiliconMultiTierCoreTopologyAndLabels() throws {
        // 1. M1-M4 dual-tier: 4 E-cores + 10 P-cores
        var m4Dt: [Int: String] = [:]
        for i in 0..<4 { m4Dt[i] = "E" }
        for i in 4..<14 { m4Dt[i] = "P" }
        let m4Tiers = CPUCollector.resolveCoreTiers(
            deviceTreeClusters: m4Dt,
            perfLevels: [
                .init(name: "Performance", logicalCount: 10),
                .init(name: "Efficiency", logicalCount: 4)
            ],
            totalCores: 14
        )
        XCTAssertEqual(m4Tiers.count, 14)
        XCTAssertEqual(Array(m4Tiers.prefix(4)), Array(repeating: .efficiency, count: 4))
        XCTAssertEqual(Array(m4Tiers.dropFirst(4)), Array(repeating: .performance, count: 10))

        // 2. M5 Pro/Max / M6 dual-tier (Super + Performance, NO E-cores), even if DeviceTree uses P/M or S/P
        var m6DualDt: [Int: String] = [:]
        for i in 0..<6 { m6DualDt[i] = "P" }  // top cluster labeled "P" in DT
        for i in 6..<18 { m6DualDt[i] = "M" } // mid cluster labeled "M" in DT
        let m6DualTiers = CPUCollector.resolveCoreTiers(
            deviceTreeClusters: m6DualDt,
            perfLevels: [
                .init(name: "Super", logicalCount: 6),
                .init(name: "Performance", logicalCount: 12)
            ],
            totalCores: 18
        )
        XCTAssertEqual(m6DualTiers.count, 18)
        XCTAssertEqual(Array(m6DualTiers.prefix(6)), Array(repeating: .superCore, count: 6))
        XCTAssertEqual(Array(m6DualTiers.dropFirst(6)), Array(repeating: .performance, count: 12))
        XCTAssertFalse(m6DualTiers.contains(.efficiency))

        let m6DualCpu = CPUMetrics(
            totalPercent: 28.0,
            sCorePercent: 42.0,
            pCorePercent: 21.0,
            eCorePercent: 21.0,
            userPercent: 20.0,
            systemPercent: 8.0,
            perCorePercent: Array(repeating: 25.0, count: 18),
            perCoreTiers: m6DualTiers
        )
        let dualLabels = m6DualCpu.resolvedCoreLabels(forCoreCount: 18)
        XCTAssertEqual(dualLabels.first, "S0")
        XCTAssertEqual(dualLabels[5], "S5")
        XCTAssertEqual(dualLabels[6], "P0")
        XCTAssertEqual(dualLabels[17], "P11")
        XCTAssertEqual(m6DualCpu.tierSummaries.map(\.tier), [.superCore, .performance])

        // 3. M6 three-tier (4 Efficiency + 6 Performance + 6 Super)
        var m6TriDt: [Int: String] = [:]
        for i in 0..<4 { m6TriDt[i] = "E" }
        for i in 4..<10 { m6TriDt[i] = "P" }
        for i in 10..<16 { m6TriDt[i] = "S" }
        let m6TriTiers = CPUCollector.resolveCoreTiers(
            deviceTreeClusters: m6TriDt,
            perfLevels: [
                .init(name: "Super", logicalCount: 6),
                .init(name: "Performance", logicalCount: 6),
                .init(name: "Efficiency", logicalCount: 4)
            ],
            totalCores: 16
        )
        XCTAssertEqual(m6TriTiers.count, 16)
        XCTAssertEqual(Array(m6TriTiers[0..<4]), Array(repeating: .efficiency, count: 4))
        XCTAssertEqual(Array(m6TriTiers[4..<10]), Array(repeating: .performance, count: 6))
        XCTAssertEqual(Array(m6TriTiers[10..<16]), Array(repeating: .superCore, count: 6))

        // 4. Fallback when DeviceTree is unavailable (sandbox/VM) preserves Super / Performance / Efficiency counts
        let fallbackTiers = CPUCollector.resolveCoreTiers(
            deviceTreeClusters: [:],
            perfLevels: [
                .init(name: "Super", logicalCount: 6),
                .init(name: "Performance", logicalCount: 10)
            ],
            totalCores: 16
        )
        XCTAssertEqual(fallbackTiers.filter { $0 == .superCore }.count, 6)
        XCTAssertEqual(fallbackTiers.filter { $0 == .performance }.count, 10)
        XCTAssertEqual(fallbackTiers.filter { $0 == .efficiency }.count, 0)

        // 5. Legacy JSON backward-compatibility decode (without sCorePercent / perCoreTiers)
        let legacyJSON = """
        {"totalPercent":15,"pCorePercent":18,"eCorePercent":10,"userPercent":11,"systemPercent":4,"idlePercent":85,"perCorePercent":[10,10,18,18],"loadAverage1m":1.2,"loadAverage5m":1.1,"loadAverage15m":1.0}
        """
        let decoded = try JSONDecoder().decode(CPUMetrics.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(decoded.sCorePercent)
        XCTAssertTrue(decoded.perCoreTiers.isEmpty)
        XCTAssertEqual(decoded.resolvedCoreLabels(forCoreCount: 4), ["E0", "E1", "P0", "P1"])
    }
    #endif
}
