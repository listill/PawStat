#if os(macOS)
import SwiftUI
import AppKit
import IOSurface
import UserNotifications
import PawStatCore
import PawStatPixelScene

// MARK: - Native AppKit Screen-Coordinate Draggable Transparent Panel (Zero Rubber-Band Jitter & Zero Hover Dimming)

private final class FloatingPetPanel: NSPanel {
    var shouldAllowWindowDragAt: ((NSPoint) -> Bool)?
    var onDragEnded: (() -> Void)?

    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero
    private var trackingMouseDown: Bool = false
    private var isDraggingWindow: Bool = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            if shouldAllowWindowDragAt?(event.locationInWindow) ?? true {
                trackingMouseDown = true
                isDraggingWindow = false
                dragStartMouse = NSEvent.mouseLocation
                dragStartOrigin = frame.origin
            } else {
                trackingMouseDown = false
                isDraggingWindow = false
            }
            super.sendEvent(event)

        case .leftMouseDragged:
            if trackingMouseDown {
                let current = NSEvent.mouseLocation
                let dx = current.x - dragStartMouse.x
                let dy = current.y - dragStartMouse.y
                if isDraggingWindow || hypot(dx, dy) >= 4.0 {
                    isDraggingWindow = true
                    setFrameOrigin(NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
                    return
                }
            }
            super.sendEvent(event)

        case .leftMouseUp:
            if trackingMouseDown && isDraggingWindow {
                trackingMouseDown = false
                isDraggingWindow = false
                onDragEnded?()
                return
            }
            trackingMouseDown = false
            isDraggingWindow = false
            super.sendEvent(event)

        default:
            super.sendEvent(event)
        }
    }
}

private final class HoverTrackingHostContainer: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(false)
    }
}

// MARK: - 1. Desktop Floating Pixel Pet (10 Playful Actions + Autonomous Play + Quick Dock + Context Menu) & Mini Cozy Room

/// Lightweight equatable snapshot of ONLY the visual fields needed by the desktop floating pet panel.
/// Decouples `FloatingPetPanelView` from `AppController`'s 2-second full-telemetry `objectWillChange`
/// storm so unchanged CPU/RAM/Net ticks cause ZERO SwiftUI re-layouts on the floating pet window.
struct FloatingPetVisualState: Equatable {
    var floatingPetEnabled: Bool = false
    var floatingPetMode: FloatingPetMode = .miniPet
    var floatingPetHovered: Bool = false
    var genome: PetGenome = .orangeCat
    var petActivityState: PetActivityState = .idle
    var shouldPetWearHeadphones: Bool = false
    var isPetBreakSleeping: Bool = false
    var isPetCelebrating: Bool = false
    var isFocusActive: Bool = false
    var pomodoroLabel: String = ""
    var activeMusicAppName: String? = nil
    var ambientSound: AmbientSoundKind = .off
    var roundedTempC: Int = 42
    var roundedWatts: Int = 8
    var roundedCPUPercent: Int = 0
}

@MainActor
final class FloatingPetVisualModel: ObservableObject {
    @Published private(set) var state = FloatingPetVisualState()
    @Published private(set) var languageRevision: Int = 0
    nonisolated(unsafe) private var langObserver: NSObjectProtocol?

    init() {
        langObserver = NotificationCenter.default.addObserver(
            forName: .pawStatLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.languageRevision &+= 1
            }
        }
    }

    deinit {
        if let obs = langObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func applyIfChanged(_ next: FloatingPetVisualState) {
        if state != next {
            state = next
        }
    }
}

@MainActor
final class FloatingPetWindowController {
    private var panel: FloatingPetPanel?
    private weak var controller: AppController?
    private var currentMode: FloatingPetMode = .miniPet

    func sync(with controller: AppController) {
        self.controller = controller
        let enabled = controller.guardianConfig.floatingPetEnabled
        let mode = controller.guardianConfig.floatingPetMode

        guard enabled else {
            hide()
            return
        }

        if panel == nil {
            createPanel(controller: controller, mode: mode)
        } else if currentMode != mode {
            resizePanel(for: mode, animated: false)
        }

        currentMode = mode
        panel?.orderFrontRegardless()
    }

    func hide() {
        controller?.floatingPetHovered = false
        panel?.orderOut(nil)
    }

    func close() {
        controller?.floatingPetHovered = false
        panel?.close()
        panel = nil
    }

    /// Keeps the floating pet wherever the user drops it on the desktop;
    /// only magnetically snaps to a screen edge when `snapToEdge == true` AND dropped within 52pt of that edge.
    fileprivate func finishDrag(snapToEdge: Bool) {
        guard let panel else { return }
        let screen = panel.screen ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let frame = panel.frame
        let edgeMargin: CGFloat = 10
        let snapThreshold: CGFloat = 52

        var targetX = min(max(frame.minX, visible.minX + edgeMargin), visible.maxX - frame.width - edgeMargin)
        var targetY = min(max(frame.minY, visible.minY + edgeMargin), visible.maxY - frame.height - edgeMargin)
        var didSnap = false

        if snapToEdge {
            let distLeft = abs(frame.minX - visible.minX)
            let distRight = abs(visible.maxX - frame.maxX)
            let distBottom = abs(frame.minY - visible.minY)
            let distTop = abs(visible.maxY - frame.maxY)

            if distLeft <= snapThreshold {
                targetX = visible.minX + edgeMargin
                didSnap = true
            } else if distRight <= snapThreshold {
                targetX = visible.maxX - frame.width - edgeMargin
                didSnap = true
            }

            if distBottom <= snapThreshold {
                targetY = visible.minY + edgeMargin
                didSnap = true
            } else if distTop <= snapThreshold {
                targetY = visible.maxY - frame.height - edgeMargin
                didSnap = true
            }
        }

        let targetFrame = NSRect(x: targetX, y: targetY, width: frame.width, height: frame.height)
        if didSnap || targetFrame.origin != frame.origin {
            panel.setFrame(targetFrame, display: true, animate: didSnap)
        }
    }

    private func panelSize(for mode: FloatingPetMode) -> NSSize {
        switch mode {
        case .miniPet: return NSSize(width: 214, height: 196)
        case .miniRoom: return NSSize(width: 296, height: 196)
        }
    }

    private func createPanel(controller: AppController, mode: FloatingPetMode) {
        let size = panelSize(for: mode)
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(x: visible.maxX - size.width - 20, y: visible.minY + 34)

        let p = FloatingPetPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isMovable = false

        p.shouldAllowWindowDragAt = { [weak self, weak p] localPoint in
            guard let self, let p else { return true }
            if self.currentMode == .miniRoom {
                return localPoint.y >= p.frame.height - 34
            }
            return true
        }
        p.onDragEnded = { [weak self, weak controller] in
            guard let self, let controller else { return }
            self.finishDrag(snapToEdge: controller.guardianConfig.floatingPetSnapToEdge)
        }

        let container = HoverTrackingHostContainer(frame: NSRect(origin: .zero, size: size))
        container.autoresizingMask = [.width, .height]
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.onHoverChanged = { [weak controller] hovering in
            Task { @MainActor in
                controller?.floatingPetHovered = hovering
            }
        }

        let root = FloatingPetPanelView(model: controller.floatingPetModel, controller: controller)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(hosting)

        p.contentView = container
        self.panel = p
        self.currentMode = mode
    }

    private func resizePanel(for mode: FloatingPetMode, animated: Bool) {
        guard let panel else { return }
        let newSize = panelSize(for: mode)
        let old = panel.frame
        let visible = (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        var newX = old.midX - newSize.width / 2
        var newY = old.midY - newSize.height / 2
        newX = min(max(newX, visible.minX + 12), visible.maxX - newSize.width - 12)
        newY = min(max(newY, visible.minY + 12), visible.maxY - newSize.height - 12)
        panel.setFrame(NSRect(x: newX, y: newY, width: newSize.width, height: newSize.height), display: true, animate: animated)
    }
}

/// Pure AppKit double-buffered `IOSurface` Nearest-Neighbor pixel canvas driven by a zero-Task
/// `RunLoop.main` `Timer` (10fps active / 8fps calm, 28KB total graphics footprint, zero per-frame
/// `CGImage`/`Data`/`PixelBuffer` allocations and zero WindowServer texture accumulation).
@MainActor
private final class FloatingPetLayerNSView: NSView {
    struct RenderConfig: Equatable {
        var genome: PetGenome
        var state: PetActivityState
        var wearingHeadphones: Bool
        var isCelebrating: Bool
        var isPetted: Bool
        var isSleeping: Bool
        var action: FloatingPetAction
        var actionStartedAt: TimeInterval
        var isActive: Bool
        var isHighFPS: Bool
    }

    private static let canvasWidth = 72
    private static let canvasHeight = 48

    private var config: RenderConfig?
    nonisolated(unsafe) private var timer: Timer?
    private var currentInterval: TimeInterval = 0
    private var lastRenderedTick: Int = -1
    private let pixelBuffer = PixelBuffer(width: FloatingPetLayerNSView.canvasWidth, height: FloatingPetLayerNSView.canvasHeight)
    private var surfaces: [IOSurface] = []
    private var surfaceIndex: Int = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        configureLayer()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        configureLayer()
    }

    deinit {
        timer?.invalidate()
    }

    override func makeBackingLayer() -> CALayer {
        let l = CALayer()
        l.magnificationFilter = .nearest
        l.minificationFilter = .nearest
        l.contentsGravity = .resizeAspect
        l.backgroundColor = NSColor.clear.cgColor
        l.actions = [
            "contents": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "frame": NSNull()
        ]
        return l
    }

    private func configureLayer() {
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
        layer?.contentsGravity = .resizeAspect
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.actions = [
            "contents": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "frame": NSNull()
        ]
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopTimerAndReleaseSurfaces()
        } else {
            syncTimerAndRender(forceRedraw: true)
        }
    }

    func update(config newConfig: RenderConfig) {
        let changed = (config != newConfig)
        config = newConfig
        if !newConfig.isActive || window == nil {
            stopTimerAndReleaseSurfaces()
            return
        }
        syncTimerAndRender(forceRedraw: changed)
    }

    private func ensureSurfaces() -> Bool {
        if surfaces.count == 2 { return true }
        let w = Self.canvasWidth
        let h = Self.canvasHeight
        let bpe = 4
        let bpr = ((w * bpe + 15) / 16) * 16
        let allocSize = bpr * h
        let props: [IOSurfacePropertyKey: Int] = [
            .width: w,
            .height: h,
            .bytesPerElement: bpe,
            .bytesPerRow: bpr,
            .allocSize: allocSize,
            .pixelFormat: Int(0x42475241) // kCVPixelFormatType_32BGRA ('BGRA')
        ]
        guard let s0 = IOSurface(properties: props),
              let s1 = IOSurface(properties: props) else {
            return false
        }
        surfaces = [s0, s1]
        surfaceIndex = 0
        return true
    }

    private func releaseSurfaces() {
        surfaces.removeAll(keepingCapacity: false)
        surfaceIndex = 0
        lastRenderedTick = -1
        layer?.contents = nil
    }

    private func syncTimerAndRender(forceRedraw: Bool) {
        guard let cfg = config, cfg.isActive, window != nil else {
            stopTimerAndReleaseSurfaces()
            return
        }
        let targetInterval: TimeInterval = cfg.isHighFPS ? 0.10 : 0.125
        if timer == nil || abs(currentInterval - targetInterval) > 0.001 {
            stopTimer()
            currentInterval = targetInterval
            let t = Timer(timeInterval: targetInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.renderCurrentFrame(force: false)
                }
            }
            t.tolerance = targetInterval * 0.05
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        if forceRedraw {
            renderCurrentFrame(force: true)
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        currentInterval = 0
    }

    private func stopTimerAndReleaseSurfaces() {
        stopTimer()
        releaseSurfaces()
    }

    private func renderCurrentFrame(force: Bool) {
        guard let cfg = config, cfg.isActive, let win = window, win.isVisible else {
            stopTimerAndReleaseSurfaces()
            return
        }
        let elapsed = max(0, Date().timeIntervalSinceReferenceDate - cfg.actionStartedAt)
        let tick = Int(elapsed * 10.0)
        if !force && tick == lastRenderedTick {
            return
        }
        lastRenderedTick = tick

        ShopPixelRenderer.renderFloatingPetIntoBuffer(
            pixelBuffer,
            genome: cfg.genome,
            state: cfg.state,
            wearingHeadphones: cfg.wearingHeadphones,
            tick: tick,
            isCelebrating: cfg.isCelebrating,
            isPetted: cfg.isPetted,
            isSleeping: cfg.isSleeping,
            action: cfg.action
        )

        if ensureSurfaces() {
            surfaceIndex = (surfaceIndex + 1) & 1
            let surface = surfaces[surfaceIndex]
            surface.lock(options: [], seed: nil)
            let dst = surface.baseAddress.assumingMemoryBound(to: UInt8.self)
            pixelBuffer.copyBGRA(into: dst, bytesPerRow: surface.bytesPerRow)
            surface.unlock(options: [], seed: nil)
            layer?.contents = surface
        } else if let cg = pixelBuffer.makeCGImage() {
            layer?.contents = cg
        }
    }
}

private struct FloatingPetCanvasView: NSViewRepresentable {
    let config: FloatingPetLayerNSView.RenderConfig

    func makeNSView(context: Context) -> FloatingPetLayerNSView {
        let v = FloatingPetLayerNSView(frame: NSRect(x: 0, y: 0, width: 144, height: 96))
        v.update(config: config)
        return v
    }

    func updateNSView(_ nsView: FloatingPetLayerNSView, context: Context) {
        nsView.update(config: config)
    }
}

private struct FloatingPetPanelView: View {
    @ObservedObject var model: FloatingPetVisualModel
    let controller: AppController

    // Weighted autonomous pool favoring natural cat/dog strolling + lying down and playful yarn-ball sessions
    private static let autonomousPool: [FloatingPetAction] = [
        .strollAndRest, .strollAndRest, .strollAndRest,
        .playingBall, .playingBall, .playingBall,
        .chasingButterfly, .sippingCoffee, .snackTime,
        .stretchYawn, .happySpin, .listeningMusic, .curledNap
    ]

    @State private var isPettedBurst: Bool = false
    @State private var manualAction: FloatingPetAction? = nil
    @State private var autonomousAction: FloatingPetAction = .idle
    @State private var actionStartedAt: TimeInterval = Date().timeIntervalSinceReferenceDate
    @State private var bubbleMessage: String? = nil
    @State private var lastTapTimestamp: TimeInterval = 0

    @State private var petBurstTask: Task<Void, Never>? = nil
    @State private var manualActionTask: Task<Void, Never>? = nil
    @State private var bubbleHideTask: Task<Void, Never>? = nil
    @State private var autonomousLoopTask: Task<Void, Never>? = nil

    private var vis: FloatingPetVisualState { model.state }

    private var liveActivityMappedAction: FloatingPetAction? {
        switch vis.petActivityState {
        case .overheatOrMemAlert: return .overheatAlert
        case .aiCoding: return .aiCoding
        case .localLLM: return .localLLM
        case .heavyBuild: return .heavyBuild
        case .watchingVideo: return .watchingVideo
        default: return nil
        }
    }

    private var resolvedAction: FloatingPetAction {
        if vis.isPetCelebrating { return .celebrateFlag }
        if vis.isPetBreakSleeping { return .curledNap }
        if let manual = manualAction { return manual }
        if let liveWork = liveActivityMappedAction { return liveWork }
        if vis.shouldPetWearHeadphones { return .listeningMusic }
        return autonomousAction
    }

    private var resolvedSleeping: Bool {
        vis.isPetBreakSleeping || resolvedAction == .curledNap
    }

    private var resolvedHeadphones: Bool {
        !resolvedSleeping && (vis.shouldPetWearHeadphones || resolvedAction == .listeningMusic)
    }

    private var bottomStatusMicroPill: (dot: Color, text: String) {
        if vis.isPetBreakSleeping {
            return (Color(hex: 0x38BDF8), L("小憩 💤 \(vis.pomodoroLabel)", "Nap 💤 \(vis.pomodoroLabel)"))
        }
        if vis.isFocusActive {
            return (Color(hex: 0xFBBF24), L("专注 \(vis.pomodoroLabel) · \(vis.roundedTempC)°C", "Focus \(vis.pomodoroLabel) · \(vis.roundedTempC)°C"))
        }
        if resolvedAction == .overheatAlert {
            return (Color(hex: 0xF87171), L("高温 \(vis.roundedTempC)°C · \(vis.roundedWatts)W", "Hot \(vis.roundedTempC)°C · \(vis.roundedWatts)W"))
        }
        if resolvedAction == .aiCoding {
            return (Color(hex: 0x38BDF8), L("写码 · \(vis.roundedCPUPercent)% · \(vis.roundedTempC)°C", "Code · \(vis.roundedCPUPercent)% · \(vis.roundedTempC)°C"))
        }
        if resolvedAction == .localLLM {
            return (Color(hex: 0x2DD4BF), L("炼丹 · \(vis.roundedWatts)W · \(vis.roundedTempC)°C", "LLM · \(vis.roundedWatts)W · \(vis.roundedTempC)°C"))
        }
        if resolvedAction == .heavyBuild {
            return (Color(hex: 0xFBBF24), L("构建 · \(vis.roundedCPUPercent)% · \(vis.roundedTempC)°C", "Build · \(vis.roundedCPUPercent)% · \(vis.roundedTempC)°C"))
        }
        if resolvedAction == .watchingVideo {
            return (Color(hex: 0xFB7185), L("追剧 · \(vis.roundedTempC)°C · \(vis.roundedWatts)W", "Watch · \(vis.roundedTempC)°C · \(vis.roundedWatts)W"))
        }
        if let musicApp = vis.activeMusicAppName, !musicApp.isEmpty {
            return (Color(hex: 0x34D399), "♫ \(musicApp) · \(vis.roundedTempC)°C")
        }
        if vis.ambientSound != .off {
            return (Color(hex: 0x34D399), "♪ \(vis.ambientSound.displayName) · \(vis.roundedTempC)°C")
        }
        return (Color(hex: 0x34D399), "\(resolvedAction.displayName) · \(vis.roundedTempC)°C · \(vis.roundedWatts)W")
    }

    private var needsHighFrameRate: Bool {
        switch resolvedAction {
        case .playingBall, .strollAndRest, .chasingButterfly, .aiCoding, .happySpin, .celebrateFlag:
            return true
        case .idle, .curledNap, .listeningMusic, .sippingCoffee, .snackTime, .stretchYawn, .localLLM, .heavyBuild, .watchingVideo, .overheatAlert:
            return false
        }
    }

    private var timelinePaused: Bool {
        !vis.floatingPetEnabled || vis.floatingPetMode != .miniPet
    }

    var body: some View {
        let _ = model.languageRevision
        Group {
            if vis.floatingPetMode == .miniPet {
                miniPetContent
            } else {
                FloatingMiniRoomView(controller: controller)
            }
        }
        .onChange(of: resolvedAction) { _, _ in
            actionStartedAt = Date().timeIntervalSinceReferenceDate
        }
        .onChange(of: vis.floatingPetEnabled) { _, enabled in
            if enabled {
                actionStartedAt = Date().timeIntervalSinceReferenceDate
                startAutonomousPlayLoop()
            } else {
                autonomousLoopTask?.cancel()
            }
        }
        .onAppear {
            actionStartedAt = Date().timeIntervalSinceReferenceDate
            if vis.floatingPetEnabled {
                startAutonomousPlayLoop()
            }
        }
        .onDisappear {
            autonomousLoopTask?.cancel()
            manualActionTask?.cancel()
            petBurstTask?.cancel()
            bubbleHideTask?.cancel()
        }
    }

    private func startAutonomousPlayLoop() {
        autonomousLoopTask?.cancel()
        autonomousLoopTask = Task {
            while !Task.isCancelled {
                let waitSeconds = Int.random(in: 8...13)
                try? await Task.sleep(for: .seconds(waitSeconds))
                guard !Task.isCancelled else { return }

                let shouldSkip = await MainActor.run {
                    controller.guardianConfig.floatingPetMode != .miniPet
                        || !controller.guardianConfig.floatingPetEnabled
                        || controller.isPetCelebrating
                        || controller.isPetBreakSleeping
                        || liveActivityMappedAction != nil
                        || controller.shouldPetWearHeadphones
                        || manualAction != nil
                }
                if shouldSkip { continue }

                let picked = Self.autonomousPool.randomElement() ?? .strollAndRest
                let playDuration: Int = switch picked {
                case .strollAndRest: 15
                case .playingBall: 10
                default: Int.random(in: 6...8)
                }
                await MainActor.run {
                    actionStartedAt = Date().timeIntervalSinceReferenceDate
                    autonomousAction = picked
                    showBubble(picked.bubbleText(petName: controller.genome.name), durationMs: 2800)
                }

                try? await Task.sleep(for: .seconds(playDuration))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    if autonomousAction == picked {
                        autonomousAction = .idle
                    }
                }
            }
        }
    }

    private func triggerUserAction(_ action: FloatingPetAction, durationSeconds: Int? = nil, grantReward: Bool = false) {
        let resolvedDuration: Int = durationSeconds ?? {
            switch action {
            case .strollAndRest: return 16
            case .playingBall: return 10
            default: return 7
            }
        }()
        actionStartedAt = Date().timeIntervalSinceReferenceDate
        manualAction = action
        showBubble(action.bubbleText(petName: controller.genome.name), durationMs: 2800)

        if grantReward {
            switch action {
            case .playingBall:
                controller.triggerKickBall()
            case .sippingCoffee:
                controller.triggerBrewCoffee()
            default:
                break
            }
        }

        manualActionTask?.cancel()
        manualActionTask = Task {
            try? await Task.sleep(for: .seconds(resolvedDuration))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if manualAction == action {
                    manualAction = nil
                }
            }
        }
    }

    private func triggerRandomUserAction() {
        let candidates = Self.autonomousPool.filter { $0 != resolvedAction }
        let next = candidates.randomElement() ?? .strollAndRest
        triggerUserAction(next)
    }

    private func showBubble(_ text: String, durationMs: Int = 2500) {
        bubbleMessage = text
        bubbleHideTask?.cancel()
        bubbleHideTask = Task {
            try? await Task.sleep(for: .milliseconds(durationMs))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if bubbleMessage == text {
                    bubbleMessage = nil
                }
            }
        }
    }

    private func handlePetTap() {
        let now = Date().timeIntervalSinceReferenceDate
        let isDoubleTap = (now - lastTapTimestamp) <= 0.34
        lastTapTimestamp = now

        if isDoubleTap {
            // Double-click: toss a pixel yarn ball right on the desktop!
            triggerUserAction(.playingBall, durationSeconds: 7, grantReward: true)
            return
        }

        // Single-click: immediate petting with pixel heart burst + XP/bond
        controller.handlePetPetted()
        isPettedBurst = true
        showBubble(L("\(controller.genome.name) 舒服地呼噜起来 ♥", "\(controller.genome.name) purrs happily ♥"), durationMs: 2000)
        petBurstTask?.cancel()
        petBurstTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            await MainActor.run { isPettedBurst = false }
        }
    }

    private var miniPetContent: some View {
        let showDock = vis.floatingPetHovered

        return VStack(spacing: 4) {
            // Fixed-height Slot 1: Hover Quick Interactive Dock OR Active Status Capsule (zero shift, zero dimming!)
            ZStack {
                if showDock {
                    HStack(spacing: 3.5) {
                        dockEmojiBtn("🧶", help: L("抛毛线球", "Toss Yarn Ball")) {
                            triggerUserAction(.playingBall, durationSeconds: 10, grantReward: true)
                        }
                        dockEmojiBtn("🐾", help: L("桌面漫步趴下", "Stroll & Rest")) {
                            triggerUserAction(.strollAndRest, durationSeconds: 16)
                        }
                        dockEmojiBtn("☕", help: L("喝杯热饮", "Sip Warm Drink")) {
                            triggerUserAction(.sippingCoffee, durationSeconds: 7, grantReward: true)
                        }
                        dockEmojiBtn("🎧", help: L("戴耳机听歌", "Listen to Music")) {
                            triggerUserAction(.listeningMusic, durationSeconds: 8)
                        }
                        dockEmojiBtn("🎲", help: L("随机换玩法", "Random Action")) {
                            triggerRandomUserAction()
                        }
                        dockSymbolBtn("house.fill", tint: Color(hex: 0xFCD34D), help: L("切换迷你暖屋", "Switch to Mini Room")) {
                            controller.setFloatingPetMode(.miniRoom)
                        }
                        dockSymbolBtn("xmark", tint: Color(hex: 0xDFC6AA), help: L("收起悬浮小宠", "Hide Floating Pet")) {
                            controller.setFloatingPetEnabled(false)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0x2B1C13).opacity(0.96))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(hex: 0x9C6A43), lineWidth: 1.2))
                } else if vis.isPetBreakSleeping || vis.isFocusActive || vis.isPetCelebrating {
                    Text(
                        vis.isPetBreakSleeping
                            ? L("小憩 💤 \(vis.pomodoroLabel)", "Nap 💤 \(vis.pomodoroLabel)")
                            : (vis.isFocusActive
                                ? L("专注 \(vis.pomodoroLabel)", "Focus \(vis.pomodoroLabel)")
                                : L("任务完成！", "Task Done!"))
                    )
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(vis.isPetBreakSleeping ? Color(hex: 0x86EFAC) : Color(hex: 0xFDE68A))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0x2B1C13).opacity(0.94))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x9C6A43), lineWidth: 1.1))
                }
            }
            .frame(height: 28)

            // Fixed-height Slot 2: Mini Warm-Wood Pixel Speech Bubble (or Hover Temp Readout)
            ZStack {
                if let msg = bubbleMessage {
                    Text(msg)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0x3B2314))
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(hex: 0xFFF9EC))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x7A4F30), lineWidth: 1.1))
                } else if showDock {
                    Text("\(resolvedAction.displayName) · \(vis.roundedTempC)°C · \(vis.roundedWatts)W")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                        .monospacedDigit()
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color(hex: 0x2B1C13).opacity(0.90))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x8A5A36), lineWidth: 1))
                }
            }
            .frame(height: 24)

            // 144×96 (2x integer scale of 72×48) Pure AppKit double-buffered IOSurface Canvas (10fps active / 8fps calm)
            FloatingPetCanvasView(
                config: FloatingPetLayerNSView.RenderConfig(
                    genome: vis.genome,
                    state: vis.petActivityState,
                    wearingHeadphones: resolvedHeadphones,
                    isCelebrating: vis.isPetCelebrating,
                    isPetted: isPettedBurst,
                    isSleeping: resolvedSleeping,
                    action: resolvedAction,
                    actionStartedAt: actionStartedAt,
                    isActive: !timelinePaused,
                    isHighFPS: needsHighFrameRate
                )
            )
            .frame(width: 144, height: 96)
            .contentShape(Rectangle())
            .onTapGesture {
                handlePetTap()
            }

            // Always-legible compact bottom live hardware/work status micro-pill (1 line, zero flicker)
            let pill = bottomStatusMicroPill
            HStack(spacing: 5) {
                Circle()
                    .fill(pill.dot)
                    .frame(width: 5.5, height: 5.5)
                Text(pill.text)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xFEF3C7))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color(hex: 0x261811).opacity(0.92))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x8A5A36).opacity(0.85), lineWidth: 1))
        }
        .frame(width: 214, height: 196)
        .background(Color.clear)
        .contextMenu {
            Button(L("轻抚摸头", "Pet Head")) { handlePetTap() }
            Button(L("抛毛线球", "Toss Yarn Ball")) { triggerUserAction(.playingBall, durationSeconds: 10, grantReward: true) }
            Button(L("桌面漫步趴下", "Stroll & Rest")) { triggerUserAction(.strollAndRest, durationSeconds: 16) }
            Button(L("递杯热咖啡 / 抹茶", "Serve Coffee / Matcha")) { triggerUserAction(.sippingCoffee, durationSeconds: 7, grantReward: true) }
            Button(L("戴耳机听歌", "Put on Headphones")) { triggerUserAction(.listeningMusic, durationSeconds: 8) }
            Button(L("追扑小蝴蝶", "Chase Butterfly")) { triggerUserAction(.chasingButterfly, durationSeconds: 7) }
            Button(L("喂小零食", "Give Treat")) { triggerUserAction(.snackTime, durationSeconds: 6) }
            Button(L("伸大懒腰", "Big Stretch")) { triggerUserAction(.stretchYawn, durationSeconds: 6) }
            Button(L("开心转圈", "Happy Spin")) { triggerUserAction(.happySpin, durationSeconds: 6) }
            Button(L("蜷缩打盹", "Curl Up & Nap")) { triggerUserAction(.curledNap, durationSeconds: 9) }
            Button(L("随机换个动作", "Random Action")) { triggerRandomUserAction() }
            Menu(L("体验工作与摸鱼状态", "Preview Work & Break States")) {
                Button(L("专注写码（键盘 + 赛博墨镜）", "AI Coding (Keyboard + Shades)")) { triggerUserAction(.aiCoding, durationSeconds: 10) }
                Button(L("本地炼丹（发光眼 + 算力星环）", "Local LLM (Glow Eyes + Halo)")) { triggerUserAction(.localLLM, durationSeconds: 10) }
                Button(L("搬砖构建（安全帽 + 构建块）", "Heavy Build (Hard Hat + Blocks)")) { triggerUserAction(.heavyBuild, durationSeconds: 10) }
                Button(L("摸鱼追剧（爆米花桶）", "Watching Video (Popcorn)")) { triggerUserAction(.watchingVideo, durationSeconds: 10) }
                Button(L("高温降温（冰袋 + 汗滴）", "Overheat Alert (Ice Pack)")) { triggerUserAction(.overheatAlert, durationSeconds: 10) }
            }
            Divider()
            Button(L("切换为迷你暖屋", "Switch to Mini Room")) { controller.setFloatingPetMode(.miniRoom) }
            Button(L("打开温馨小屋主窗口", "Open Cozy Room Window")) { controller.openMainControlWindow() }
            Divider()
            Button(L("收起悬浮小宠", "Hide Floating Pet")) { controller.setFloatingPetEnabled(false) }
        }
    }

    private func dockEmojiBtn(_ emoji: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(emoji)
                .font(.system(size: 11))
                .frame(width: 21, height: 20)
                .background(Color(hex: 0x4A3121))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: 0x8A5A36).opacity(0.6), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func dockSymbolBtn(_ symbol: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 21, height: 20)
                .background(Color(hex: 0x4A3121))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: 0x8A5A36).opacity(0.6), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Isolated subview that subscribes to `AppController` ONLY when the floating panel is switched to `.miniRoom` mode.
private struct FloatingMiniRoomView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        let _ = controller.appLanguage
        let snap = controller.snapshot
        return VStack(spacing: 0) {
            HStack(spacing: 7) {
                if let pawImg = ShopPixelAssetCache.navIconImage(for: "room") {
                    Image(nsImage: pawImg)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 13, height: 13)
                }
                Text(controller.genome.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFEF3C7))
                    .lineLimit(1)
                Spacer()
                Text(
                    controller.isPetBreakSleeping
                        ? L("小憩 \(controller.pomodoro.formattedRemaining)", "Nap \(controller.pomodoro.formattedRemaining)")
                        : (controller.pomodoro.isFocusingActive
                            ? L("专注 \(controller.pomodoro.formattedRemaining)", "Focus \(controller.pomodoro.formattedRemaining)")
                            : String(format: "%.0f°C · %.0fW", snap.thermal.socCelsius, snap.power.totalWatts))
                )
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(controller.isPetBreakSleeping ? Color(hex: 0x86EFAC) : Color(hex: 0xFDE68A))
                .monospacedDigit()

                Button {
                    controller.setFloatingPetMode(.miniPet)
                } label: {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFCD34D))
                        .frame(width: 18, height: 18)
                        .background(Color(hex: 0x4A3121))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(L("切换透明小宠", "Switch to Floating Pet"))

                Button {
                    controller.setFloatingPetEnabled(false)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(hex: 0xDFC6AA))
                        .frame(width: 18, height: 18)
                        .background(Color(hex: 0x4A3121))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(L("收起迷你暖屋", "Hide Mini Room"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x3D261A), Color(hex: 0x2B1A11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1)
            }

            CyberRoomSpriteView(
                snapshot: snap,
                genome: controller.genome,
                roomState: controller.petLife.room,
                pinnedBadgeIds: controller.petLife.pinnedBadgeIds,
                nightMode: controller.nightMode,
                ecoFps: true,
                burnInShift: false,
                randomActionNonce: controller.randomActionNonce,
                coffeeActionNonce: controller.coffeeActionNonce,
                ballActionNonce: controller.ballActionNonce,
                randomEventActionNonce: controller.randomEventActionNonce,
                fillContainer: true,
                forceHeadphones: controller.shouldPetWearHeadphones,
                forceSleep: controller.isPetBreakSleeping,
                isVisible: controller.guardianConfig.floatingPetEnabled && controller.guardianConfig.floatingPetMode == .miniRoom,
                onPropInteracted: { prop in
                    Task { @MainActor in
                        controller.handleRoomPropInteraction(prop)
                    }
                },
                onPetPetted: {
                    Task { @MainActor in
                        controller.handlePetPetted()
                    }
                },
                onPetDropped: { zone in
                    Task { @MainActor in
                        controller.handlePetDropped(zone)
                    }
                },
                onRandomEventInteracted: { kind in
                    Task { @MainActor in
                        controller.handleRandomEventInteraction(kind)
                    }
                }
            )
            .frame(width: 288, height: 162)
        }
        .frame(width: 288, height: 192)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(hex: 0x6F482D), lineWidth: 2.5)
        )
        .padding(4)
    }
}

// MARK: - 2. Safe Pixel Guardian Notification Banner (+ App-Bundle-Safe UNUserNotificationCenter Bridge)

@MainActor
final class GuardianBannerController {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var hasRequestedSystemAuth: Bool = false

    func present(event: GuardianAlertEvent, petName: String) {
        postSystemNotificationIfAppBundle(event: event)
        showPixelBanner(event: event, petName: petName)
    }

    func dismiss() {
        dismissTask?.cancel()
        panel?.orderOut(nil)
    }

    func close() {
        dismissTask?.cancel()
        panel?.close()
        panel = nil
    }

    /// Strict guard: NEVER touches `UNUserNotificationCenter.current()` when running as a bare SwiftPM executable,
    /// avoiding macOS runtime assertion crash while seamlessly delivering native notifications in `.app` bundles.
    /// Runs completely `nonisolated` via Swift async `UNUserNotificationCenter` APIs so `usernoted`'s background
    /// XPC callback NEVER hits a Swift 6 `@MainActor` executor assertion (`SIGTRAP`).
    private func postSystemNotificationIfAppBundle(event: GuardianAlertEvent) {
        guard Bundle.main.bundleURL.pathExtension == "app",
              let bundleId = Bundle.main.bundleIdentifier,
              !bundleId.isEmpty else {
            return
        }
        let shouldRequestAuth = !hasRequestedSystemAuth
        hasRequestedSystemAuth = true
        let eventId = event.id
        let title = event.title
        let body = event.message
        Self.deliverSystemNotificationDetached(
            id: eventId,
            title: title,
            body: body,
            allowPromptIfNotDetermined: shouldRequestAuth
        )
    }

    private nonisolated static func deliverSystemNotificationDetached(
        id: String,
        title: String,
        body: String,
        allowPromptIfNotDetermined: Bool
    ) {
        Task.detached(priority: .utility) {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            var authorized = (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
            if settings.authorizationStatus == .notDetermined && allowPromptIfNotDetermined {
                authorized = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            }
            guard authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let req = UNNotificationRequest(identifier: id, content: content, trigger: nil)
            try? await center.add(req)
        }
    }

    private func showPixelBanner(event: GuardianAlertEvent, petName: String) {
        dismissTask?.cancel()

        let bannerSize = NSSize(width: 356, height: 86)
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let frame = NSRect(
            x: visible.maxX - bannerSize.width - 16,
            y: visible.maxY - bannerSize.height - 14,
            width: bannerSize.width,
            height: bannerSize.height
        )

        if panel == nil {
            let p = NSPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isFloatingPanel = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.hidesOnDeactivate = false
            self.panel = p
        } else {
            panel?.setFrame(frame, display: true)
        }

        let view = GuardianBannerView(event: event, petName: petName) { [weak self] in
            self?.dismiss()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel?.contentView = hosting
        panel?.orderFrontRegardless()

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(5200))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.dismiss()
            }
        }
    }
}

private struct GuardianBannerView: View {
    let event: GuardianAlertEvent
    let petName: String
    let onClose: () -> Void

    private var iconId: String {
        switch event.kind {
        case .longTaskCompleted: return "flag"
        case .pomodoroCompleted: return "pomodoro"
        default: return "shield"
        }
    }

    private var accentColor: Color {
        switch event.severity {
        case .info: return Color(hex: 0x34D399)
        case .warning: return Color(hex: 0xFBBF24)
        case .critical: return Color(hex: 0xF87171)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color(hex: 0x1E120C))
                    .frame(width: 42, height: 42)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(accentColor.opacity(0.8), lineWidth: 1.5)
                    )
                if let img = ShopPixelAssetCache.guardianIconImage(for: iconId) {
                    Image(nsImage: img)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 26, height: 26)
                } else {
                    Image(systemName: "shield.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(accentColor)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(event.title)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                        .lineLimit(1)
                    Text(petName)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0x3B2314))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                }
                Text(event.message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(hex: 0xDFC6AA))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xDFC6AA))
                    .frame(width: 22, height: 22)
                    .background(Color(hex: 0x4A3121))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x8A5A36), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(width: 348, height: 78)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x3A2418), Color(hex: 0x261710)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accentColor.opacity(0.85), lineWidth: 1.8)
        )
        .padding(4)
    }
}
#endif
