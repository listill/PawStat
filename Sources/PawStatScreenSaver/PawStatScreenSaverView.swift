import Foundation
import PawStatCore
import PawStatPixelScene

#if os(macOS)
import AppKit
import QuartzCore
import IOSurface
import ScreenSaver

/// Native macOS Pixel Room System ScreenSaver (`PawStat.saver`).
/// Loads the user's persisted `PetGenomeStore`, `PetLifeStore`, and latest `SharedWidgetSnapshotBridge`
/// snapshot, rendering the warm 320×180 cozy pixel room at a gentle 15fps directly into a crisp
/// `.nearest` `CALayer` (double-buffered BGRA `IOSurface` with `CGImage` fallback — zero SpriteKit,
/// zero Metal shader overhead!) with automatic 5-minute burn-in micro-shift and auto day/night sky.
@objc(PawStatScreenSaverView)
@MainActor
public final class PawStatScreenSaverView: ScreenSaverView {
    private let engine = CyberRoomMacEngine()
    private let contentLayer = CALayer()
    private let genomeStore = PetGenomeStore()
    private let lifeStore = PetLifeStore()

    private var surfaces: [IOSurfaceRef] = []
    private var surfaceIndex: Int = 0

    private var currentGenome: PetGenome = .orangeCat
    private var currentLife: PetLifeState = .defaultState
    private var currentSnapshot: PawStatSnapshot = PawStatScreenSaverView.makeFallbackSnapshot(hostName: Host.current().localizedName ?? "Mac")

    private var frameCounter: Int = 0
    private var lastStateReloadDate: Date = .distantPast
    private var burnInStepIndex: Int = 0
    private var lastBurnInShiftDate: Date = Date()
    private var burnInOffset: CGSize = .zero

    /// 5-minute OLED/LCD anti-burn-in micro-shift offsets in logical canvas pixels (coupled with 1.045× overscan).
    private static let burnInSteps: [CGSize] = [
        CGSize(width: 0, height: 0),
        CGSize(width: 2, height: 0),
        CGSize(width: 2, height: 2),
        CGSize(width: 0, height: 2),
        CGSize(width: -2, height: 2),
        CGSize(width: -2, height: 0),
        CGSize(width: -2, height: -2),
        CGSize(width: 0, height: -2)
    ]

    public override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        commonSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonSetup()
    }

    public override var hasConfigureSheet: Bool { false }
    public override var configureSheet: NSWindow? { nil }

    private func commonSetup() {
        // Gentle 15fps screen-saver cadence for buttery pixel motion & ultra-low idle power.
        animationTimeInterval = 1.0 / 15.0
        wantsLayer = true
        layer?.backgroundColor = NSColor(red: 0.05, green: 0.05, blue: 0.07, alpha: 1.0).cgColor

        contentLayer.magnificationFilter = .nearest
        contentLayer.minificationFilter = .nearest
        contentLayer.contentsGravity = .resizeAspectFill
        contentLayer.isOpaque = true
        contentLayer.masksToBounds = true
        contentLayer.actions = [
            "contents": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "frame": NSNull(),
            "transform": NSNull()
        ]
        if contentLayer.superlayer == nil {
            layer?.addSublayer(contentLayer)
        }

        reloadPersistedState(force: true)
        layoutContentLayer()
        renderInitialFrame()
    }

    public override func startAnimation() {
        super.startAnimation()
        reloadPersistedState(force: true)
        layoutContentLayer()
        renderInitialFrame()
    }

    public override func stopAnimation() {
        super.stopAnimation()
        surfaces.removeAll(keepingCapacity: false)
    }

    public override func layout() {
        super.layout()
        layoutContentLayer()
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutContentLayer()
    }

    public override func animateOneFrame() {
        frameCounter &+= 1
        let now = Date()

        // Periodically refresh persisted pet genome, room theme, and live widget telemetry (~30s).
        if now.timeIntervalSince(lastStateReloadDate) >= 30.0 {
            reloadPersistedState(force: false)
        }

        // Smooth 5-minute burn-in micro-shift cycle.
        if now.timeIntervalSince(lastBurnInShiftDate) >= 300.0 {
            lastBurnInShiftDate = now
            burnInStepIndex = (burnInStepIndex + 1) % Self.burnInSteps.count
            burnInOffset = Self.burnInSteps[burnInStepIndex]
            layoutContentLayer()
        }

        if let frameBuf = engine.stepFrameTick() {
            presentPixelBuffer(frameBuf)
        }
    }

    // MARK: - Persisted State & Telemetry Loader

    private func reloadPersistedState(force: Bool) {
        let now = Date()
        if !force && now.timeIntervalSince(lastStateReloadDate) < 10.0 {
            return
        }
        lastStateReloadDate = now

        currentGenome = genomeStore.load()
        currentLife = lifeStore.load()

        if let widgetSnap = SharedWidgetSnapshotBridge.load() {
            currentSnapshot = Self.snapshot(from: widgetSnap)
        } else {
            currentSnapshot = Self.makeFallbackSnapshot(hostName: Host.current().localizedName ?? "Mac")
        }

        var roomState = currentLife.room
        roomState.skyMode = .auto

        let isNight = Self.isAutoNightHour(now)
        engine.updatePinnedBadgeIds(currentLife.pinnedBadgeIds)
        engine.updateTelemetry(
            snapshot: currentSnapshot,
            genome: currentGenome,
            roomState: roomState,
            nightMode: isNight,
            ecoFps: true,
            burnInShift: true
        )
    }

    private func renderInitialFrame() {
        if let frameBuf = engine.renderBufferNow() {
            presentPixelBuffer(frameBuf)
        }
    }

    // MARK: - Crisp .nearest Layer Blit & 1.045× Burn-In Overscan Layout

    private func ensureSurfaces() {
        guard surfaces.count < 2 else { return }
        let props: [IOSurfacePropertyKey: Any] = [
            .width: PixelCanvasRenderer.width,
            .height: PixelCanvasRenderer.height,
            .bytesPerElement: 4,
            .pixelFormat: UInt32(0x4247_5241) // 'BGRA'
        ]
        surfaces.removeAll(keepingCapacity: true)
        for _ in 0..<2 {
            if let s = IOSurfaceCreate(props as CFDictionary) {
                surfaces.append(s)
            }
        }
    }

    private func presentPixelBuffer(_ frameBuf: PixelBuffer) {
        ensureSurfaces()
        let nextContents: Any?
        if surfaces.count == 2 {
            surfaceIndex = 1 - surfaceIndex
            let surface = surfaces[surfaceIndex]
            IOSurfaceLock(surface, [], nil)
            let basePtr = IOSurfaceGetBaseAddress(surface).assumingMemoryBound(to: UInt8.self)
            let bytesPerRow = IOSurfaceGetBytesPerRow(surface)
            frameBuf.copyBGRA(into: basePtr, bytesPerRow: bytesPerRow)
            IOSurfaceUnlock(surface, [], nil)
            nextContents = surface
        } else {
            nextContents = frameBuf.makeCGImage()
        }
        guard let nextContents else { return }
        contentLayer.contents = nextContents
    }

    private func layoutContentLayer() {
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }

        // 1.045× overscan hides the 5-minute burn-in micro-shift seamlessly on any display aspect ratio.
        let scale: CGFloat = 1.045
        let scaledW = w * scale
        let scaledH = h * scale
        let pxScaleX = w / CGFloat(PixelCanvasRenderer.width)
        let pxScaleY = h / CGFloat(PixelCanvasRenderer.height)
        let shiftX = burnInOffset.width * pxScaleX
        let shiftY = burnInOffset.height * pxScaleY

        contentLayer.frame = CGRect(
            x: (w - scaledW) * 0.5 + shiftX,
            y: (h - scaledH) * 0.5 + shiftY,
            width: scaledW,
            height: scaledH
        )
    }

    // MARK: - Snapshot & Time Helpers

    private static func isAutoNightHour(_ date: Date = Date()) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour >= 20 || hour < 6
    }

    private static func snapshot(from widget: SharedWidgetSnapshot) -> PawStatSnapshot {
        let totalMem: UInt64 = 16 * 1_073_741_824
        let usedMem = UInt64(max(0.0, min(100.0, widget.memoryPercent)) / 100.0 * Double(totalMem))
        let pressure: MemoryPressureLevel = widget.memoryPercent >= 88 ? .critical : (widget.memoryPercent >= 74 ? .warn : .normal)
        let thermalState: ThermalLevel = widget.socCelsius >= 88 ? .critical : (widget.socCelsius >= 75 ? .serious : .nominal)
        let battery: BatteryMetrics? = widget.batteryPercent.map { pct in
            BatteryMetrics(
                chargePercent: pct,
                isCharging: widget.isCharging,
                isPluggedIn: widget.isCharging,
                timeRemainingMinutes: nil,
                cycleCount: 0,
                healthPercent: 100,
                temperatureCelsius: nil,
                wattage: widget.totalWatts,
                adapterWatts: nil
            )
        }
        let activeApps: [ActiveAIApp] = widget.activeLongTask.map { task in
            [ActiveAIApp(id: "widget_task", displayName: task, category: "ai_coding", cpuPercent: widget.cpuPercent, memoryBytes: 0, isWorking: true)]
        } ?? []

        return PawStatSnapshot(
            hostId: widget.hostId,
            hostName: widget.hostName,
            chipName: widget.chipName,
            timestamp: widget.timestamp,
            uptimeSeconds: 3600,
            petActivityState: widget.isOnline ? widget.petActivityState : .idle,
            cpu: CPUMetrics(
                totalPercent: widget.cpuPercent,
                pCorePercent: widget.cpuPercent,
                eCorePercent: max(4.0, widget.cpuPercent * 0.6),
                userPercent: widget.cpuPercent * 0.75,
                systemPercent: widget.cpuPercent * 0.25
            ),
            gpu: GPUMetrics(utilizationPercent: widget.gpuPercent),
            memory: MemoryMetrics(
                totalBytes: totalMem,
                usedBytes: usedMem,
                activeBytes: usedMem / 2,
                wiredBytes: usedMem / 4,
                compressedBytes: usedMem / 4,
                swapUsedBytes: 0,
                pressure: pressure
            ),
            power: PowerMetrics(
                totalWatts: widget.totalWatts,
                cpuWatts: widget.totalWatts * 0.55,
                gpuWatts: widget.totalWatts * 0.25,
                aneWatts: widget.totalWatts * 0.10,
                todayKwh: 0.12
            ),
            thermal: ThermalMetrics(socCelsius: widget.socCelsius, fanRpm: 0, thermalState: thermalState),
            network: NetworkMetrics(rxBytesPerSec: 0, txBytesPerSec: 0, lanIp: "127.0.0.1", tailscaleIp: nil),
            volumes: [],
            battery: battery,
            media: .none,
            activeAIApps: activeApps,
            topProcesses: []
        )
    }

    private static func makeFallbackSnapshot(hostName: String) -> PawStatSnapshot {
        PawStatSnapshot(
            hostId: "screensaver_local",
            hostName: hostName,
            chipName: "Apple Silicon",
            timestamp: Int64(Date().timeIntervalSince1970),
            uptimeSeconds: 7200,
            petActivityState: .idle,
            cpu: CPUMetrics(totalPercent: 12.0, pCorePercent: 10.0, eCorePercent: 14.0, userPercent: 8.5, systemPercent: 3.5),
            gpu: GPUMetrics(utilizationPercent: 6.0),
            memory: MemoryMetrics(
                totalBytes: 16 * 1_073_741_824,
                usedBytes: 8 * 1_073_741_824,
                activeBytes: 4 * 1_073_741_824,
                wiredBytes: 2 * 1_073_741_824,
                compressedBytes: 2 * 1_073_741_824,
                swapUsedBytes: 0,
                pressure: .normal
            ),
            power: PowerMetrics(totalWatts: 6.8, cpuWatts: 3.2, gpuWatts: 1.4, aneWatts: 0.4, todayKwh: 0.08),
            thermal: ThermalMetrics(socCelsius: 38.0, fanRpm: 0, thermalState: .nominal),
            network: NetworkMetrics(rxBytesPerSec: 0, txBytesPerSec: 0, lanIp: "127.0.0.1", tailscaleIp: nil),
            volumes: [],
            media: .none,
            activeAIApps: [],
            topProcesses: []
        )
    }
}
#endif
