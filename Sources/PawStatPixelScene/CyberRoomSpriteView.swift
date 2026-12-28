import SwiftUI
import PawStatCore
#if os(macOS)
import AppKit
import IOSurface
import QuartzCore
#else
import SpriteKit
#endif

#if !os(macOS)
/// SpriteKit Scene enforcing Nearest-Neighbor pixel crispness (`texture.filteringMode = .nearest`),
/// smooth 4-stage `PetDirector` physics, warm cozy 2.5D interactive props, cursor eye-tracking,
/// drag-to-pick-up pet handling, eco throttling, and burn-in micro-shift (iPadOS / iOS).
public final class CyberRoomSKScene: SKScene {
    private let renderer = PixelCanvasRenderer()
    private let spriteNode = SKSpriteNode()
    private lazy var mutableTexture: SKMutableTexture = {
        let tex = SKMutableTexture(size: CGSize(width: PixelCanvasRenderer.width, height: PixelCanvasRenderer.height))
        tex.filteringMode = .nearest
        return tex
    }()
    private var lastAppliedPreferredFps: Int = 0

    private var director = PetDirector(initialState: .idle, species: .cat)
    private var genome: PetGenome = .orangeCat
    private var roomState: RoomInteractiveState = RoomInteractiveState()
    private var pinnedBadgeIds: [String] = []
    private var snapshot: PawStatSnapshot?
    private var cpuHistory: [Double] = Array(repeating: 0, count: 60)
    private var gpuHistory: [Double] = Array(repeating: 0, count: 60)
    private var nightMode: Bool = false
    private var ecoFps: Bool = true
    private var burnInShift: Bool = true
    private var forceHeadphones: Bool = false
    private var forceSleep: Bool = false
    private var hoveredProp: RoomPropKind? = nil
    private var hoveringRandomEvent: Bool = false

    private var tick: Int = 0
    private var pokeTimer: Int = 0
    private var macPingTimer: Int = 0
    private var lastFrameTimestamp: TimeInterval = 0

    public var preferredScaleMode: SKSceneScaleMode = .aspectFit
    public var onNarrativeChanged: ((String) -> Void)?

    public var petPosition: CGPoint {
        CGPoint(x: director.x, y: director.y)
    }

    public var ballPosition: CGPoint {
        CGPoint(x: director.ballX, y: director.ballY)
    }

    public var currentHoveredProp: RoomPropKind? {
        hoveredProp
    }

    public var activeRandomEvent: ActiveRoomEvent? {
        director.activeEvent
    }

    public var effectiveBehaviorId: String {
        director.effectiveBehaviorId
    }

    public var isUserInteractionProtected: Bool {
        director.isUserInteractionProtected
    }

    public var isUserRelaxing: Bool {
        director.isUserRelaxing
    }

    public var activeDrinkTimer: Int {
        director.activeDrinkTimer
    }

    public var headphonesDrop: Double {
        director.blend.headphonesDrop
    }

    public var currentZone: RoomZone {
        director.currentZone
    }

    private func applyBurnInOverscan() {
        spriteNode.setScale(burnInShift ? 1.045 : 1.0)
    }

    public override func didMove(to view: SKView) {
        backgroundColor = .black
        scaleMode = preferredScaleMode
        size = CGSize(width: PixelCanvasRenderer.width, height: PixelCanvasRenderer.height)
        spriteNode.position = CGPoint(x: size.width / 2, y: size.height / 2)
        spriteNode.size = size
        spriteNode.texture = mutableTexture
        applyBurnInOverscan()
        if spriteNode.parent == nil {
            addChild(spriteNode)
        }
        view.preferredFramesPerSecond = 12
        lastAppliedPreferredFps = 12
    }

    public override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        spriteNode.size = size
        applyBurnInOverscan()
    }

    public func updateTelemetry(
        snapshot: PawStatSnapshot,
        genome: PetGenome,
        roomState: RoomInteractiveState = RoomInteractiveState(),
        nightMode: Bool,
        ecoFps: Bool,
        burnInShift: Bool
    ) {
        self.snapshot = snapshot
        self.genome = genome
        self.roomState = roomState
        self.nightMode = nightMode
        self.ecoFps = ecoFps
        self.burnInShift = burnInShift

        cpuHistory.append(snapshot.cpu.totalPercent)
        if cpuHistory.count > 60 { cpuHistory.removeFirst() }
        gpuHistory.append(snapshot.gpu.utilizationPercent)
        if gpuHistory.count > 60 { gpuHistory.removeFirst() }

        director.setTarget(state: snapshot.petActivityState, species: genome.species)
    }

    public func updateRoomState(_ roomState: RoomInteractiveState) {
        self.roomState = roomState
    }

    public func updatePinnedBadgeIds(_ ids: [String]) {
        self.pinnedBadgeIds = Array(ids.prefix(3))
    }

    public func updateForceHeadphones(_ forced: Bool) {
        self.forceHeadphones = forced
    }

    public func updateForceSleep(_ forced: Bool) {
        self.forceSleep = forced
        director.setForceSleep(forced)
        onNarrativeChanged?(director.narrative)
    }

    // MARK: - Direct Interactive Commands

    public func triggerPoke() {
        pokeTimer = 46
        director.triggerPokePause()
        renderer.spawnPokeParticles(at: director.x, y: director.y)
    }

    public func triggerMacPing() {
        macPingTimer = 24
    }

    public func triggerRandomBehavior() {
        director.triggerRandomBehavior()
        onNarrativeChanged?(director.narrative)
    }

    @discardableResult
    public func triggerRandomEvent() -> RoomRandomEventKind {
        let kind = director.triggerRandomEvent()
        if let ev = director.activeEvent {
            renderer.spawnDropCelebrationParticles(at: ev.x, y: ev.y)
        }
        onNarrativeChanged?(director.narrative)
        return kind
    }

    @discardableResult
    public func interactWithActiveEvent() -> RoomRandomEventKind? {
        let evPos = director.activeEvent.map { ($0.x, $0.y) }
        guard let kind = director.interactWithActiveEvent() else { return nil }
        if let (ex, ey) = evPos {
            renderer.spawnDropCelebrationParticles(at: ex, y: ey)
            renderer.spawnPokeParticles(at: ex, y: ey)
        }
        hoveringRandomEvent = false
        onNarrativeChanged?(director.narrative)
        return kind
    }

    public func triggerCoffeeOrTeaBreak(isTea: Bool) {
        director.triggerCoffeeOrTeaBreak(isTea: isTea)
        renderer.spawnCoffeeSteamParticles()
        onNarrativeChanged?(director.narrative)
    }

    public func triggerKickBall() {
        director.kickToyBall()
        renderer.spawnBallBatParticles(at: director.ballX, y: director.ballY - 4)
        onNarrativeChanged?(director.narrative)
    }

    public func triggerJumpToZone(_ zone: RoomZone) {
        director.jumpToZone(zone)
        onNarrativeChanged?(director.narrative)
    }

    public func spawnPlantWaterParticles() {
        renderer.spawnWaterParticles(at: 59, y: 80)
    }

    public func spawnVinylNotes() {
        renderer.spawnMusicNoteParticles(at: 33, y: 80)
    }

    /// Updates cursor eye tracking & hovered prop highlight. Returns true when hovering an interactive target.
    @discardableResult
    public func updateHover(at canonicalPoint: CGPoint?) -> Bool {
        guard let pt = canonicalPoint else {
            director.updateCursor(x: nil, y: nil)
            hoveredProp = nil
            hoveringRandomEvent = false
            return false
        }
        let cx = Double(pt.x)
        let cy = Double(pt.y)
        director.updateCursor(x: cx, y: cy)

        if let ev = director.activeEvent, ev.hitTest(x: cx, y: cy) {
            hoveringRandomEvent = true
            hoveredProp = nil
            return true
        }
        hoveringRandomEvent = false

        let overPet = isPointNearPet(x: cx, y: cy)
        if overPet {
            hoveredProp = nil
            return true
        }
        let hit = RoomPropKind.hitTestProp(x: cx, y: cy, ballX: director.ballX, ballY: director.ballY)
        hoveredProp = hit
        return hit != nil
    }

    public func isPointNearPet(x: Double, y: Double) -> Bool {
        hypot(x - director.x, y - (director.y - 14.0)) <= 26.0
    }

    public func beginPetDrag(at canonicalPoint: CGPoint) {
        hoveredProp = nil
        director.beginDrag(at: Double(canonicalPoint.x), y: Double(canonicalPoint.y))
        onNarrativeChanged?(director.narrative)
    }

    public func updatePetDrag(to canonicalPoint: CGPoint) {
        director.updateDrag(to: Double(canonicalPoint.x), y: Double(canonicalPoint.y))
    }

    public func endPetDrag(at canonicalPoint: CGPoint) -> RoomZone {
        let cx = Double(canonicalPoint.x)
        let cy = Double(canonicalPoint.y)
        director.endDrag(at: cx, y: cy)
        let targetZone = RoomZone.nearestZone(x: cx, y: cy)
        renderer.spawnDropCelebrationParticles(at: targetZone.anchor.x, y: targetZone.anchor.y)
        onNarrativeChanged?(director.narrative)
        return targetZone
    }

    // MARK: - Frame Loop

    public override func update(_ currentTime: TimeInterval) {
        guard let snapshot else { return }

        let blendingNight = director.blend.night > 0.02 && director.blend.night < 0.98
        let highMotionActive = director.isPickedUp
            || director.ballActive
            || director.ballPlayTimer > 0
            || director.ballPounceTimer > 0
            || director.isRunningOnSurface
            || director.isAirborne
            || director.phase != .active
            || director.activeDrinkTimer > 0
            || director.isShowcasingSpeciesBehavior
            || roomState.coffeeBrewingTicks > 0
            || pokeTimer > 0
            || blendingNight

        // Smart adaptive FPS: 12fps during calm/sleep/vinyl duty, 24fps during interactive motion (never 60fps!)
        let desiredFpsInt: Int = highMotionActive ? 24 : 12
        if let skView = view, lastAppliedPreferredFps != desiredFpsInt {
            skView.preferredFramesPerSecond = desiredFpsInt
            lastAppliedPreferredFps = desiredFpsInt
        }
        let interval = 1.0 / Double(desiredFpsInt)
        guard currentTime - lastFrameTimestamp >= (interval - 0.004) else { return }
        lastFrameTimestamp = currentTime

        tick += 1
        if pokeTimer > 0 { pokeTimer -= 1 }
        if macPingTimer > 0 { macPingTimer -= 1 }

        let prevNarrative = director.narrative
        if director.isForceSleeping != forceSleep {
            director.setForceSleep(forceSleep)
        }
        let musicActive = !forceSleep && (roomState.vinylSpinning || forceHeadphones || director.currentState == .musicPlaying)
        let totalNetBytes = snapshot.network.rxBytesPerSec &+ snapshot.network.txBytesPerSec
        let lowSystemLoad = snapshot.cpu.totalPercent < 15.0
            && snapshot.gpu.utilizationPercent < 12.0
            && totalNetBytes < 2_000_000
            && !snapshot.media.isPlaying
        director.step(nightMode: nightMode, musicActive: musicActive, lowSystemLoad: lowSystemLoad)
        if director.narrative != prevNarrative {
            onNarrativeChanged?(director.narrative)
        }

        applyBurnInOverscan()
        if burnInShift && tick % 180 == 0 {
            let offsets: [(CGFloat, CGFloat)] = [(0, 0), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0)]
            let (dx, dy) = offsets[(tick / 180) % offsets.count]
            spriteNode.position = CGPoint(x: size.width / 2 + dx, y: size.height / 2 + dy)
        } else if !burnInShift {
            spriteNode.position = CGPoint(x: size.width / 2, y: size.height / 2)
        }

        // Zero-allocation SKMutableTexture pixel update (eliminates per-frame Data + CGImage + GPU texture churn!)
        let frameBuf = renderer.renderBuffer(
            director: director,
            genome: genome,
            snapshot: snapshot,
            cpuHistory: cpuHistory,
            gpuHistory: gpuHistory,
            tick: tick,
            pokeTimer: pokeTimer,
            macPingTimer: macPingTimer,
            roomState: roomState,
            hoveredProp: hoveredProp,
            hoveringRandomEvent: hoveringRandomEvent,
            pinnedBadgeIds: pinnedBadgeIds
        )
        mutableTexture.modifyPixelData { ptr, byteLength in
            guard let ptr, byteLength >= frameBuf.byteCount else { return }
            frameBuf.copyRGBAFlippedY(into: ptr)
        }
    }
}
#endif

#if os(macOS)
/// Pure zero-Metal, zero-SpriteKit pixel room engine for macOS (blits directly into double-buffered
/// `320×180` BGRA `IOSurface`s on `CALayer.contents`), eliminating Metal/IOSurface swapchain churn,
/// `SpriteKit`/`Jet`/`libusd` dynamic libraries, and permanent `CVDisplayLink` threads while keeping
/// 100% behavioral parity and preserving pet state across tab switches.
@MainActor
public final class CyberRoomMacEngine: ObservableObject {
    private let renderer = PixelCanvasRenderer()
    private var director = PetDirector(initialState: .idle, species: .cat)
    private var genome: PetGenome = .orangeCat
    private var roomState: RoomInteractiveState = RoomInteractiveState()
    private var pinnedBadgeIds: [String] = []
    private var snapshot: PawStatSnapshot?
    private var cpuHistory: [Double] = Array(repeating: 0, count: 60)
    private var gpuHistory: [Double] = Array(repeating: 0, count: 60)
    private var nightMode: Bool = false
    private var ecoFps: Bool = true
    public private(set) var burnInShift: Bool = true
    private var forceHeadphones: Bool = false
    private var forceSleep: Bool = false
    private var hoveredProp: RoomPropKind? = nil
    private var hoveringRandomEvent: Bool = false

    private var tick: Int = 0
    private var pokeTimer: Int = 0
    private var macPingTimer: Int = 0
    public private(set) var burnInOffset: (CGFloat, CGFloat) = (0, 0)

    public var onNarrativeChanged: ((String) -> Void)?
    internal var onNeedImmediateRedraw: (() -> Void)?

    public init() {}

    public var petPosition: CGPoint { CGPoint(x: director.x, y: director.y) }
    public var ballPosition: CGPoint { CGPoint(x: director.ballX, y: director.ballY) }
    public var currentHoveredProp: RoomPropKind? { hoveredProp }
    public var activeRandomEvent: ActiveRoomEvent? { director.activeEvent }
    public var effectiveBehaviorId: String { director.effectiveBehaviorId }
    public var isUserInteractionProtected: Bool { director.isUserInteractionProtected }
    public var isUserRelaxing: Bool { director.isUserRelaxing }
    public var activeDrinkTimer: Int { director.activeDrinkTimer }
    public var headphonesDrop: Double { director.blend.headphonesDrop }
    public var currentZone: RoomZone { director.currentZone }

    public func updateTelemetry(
        snapshot: PawStatSnapshot,
        genome: PetGenome,
        roomState: RoomInteractiveState = RoomInteractiveState(),
        nightMode: Bool,
        ecoFps: Bool,
        burnInShift: Bool
    ) {
        let visualChanged = self.genome != genome
            || self.roomState != roomState
            || self.nightMode != nightMode
            || self.burnInShift != burnInShift
            || self.snapshot == nil
        self.snapshot = snapshot
        self.genome = genome
        self.roomState = roomState
        self.nightMode = nightMode
        self.ecoFps = ecoFps
        self.burnInShift = burnInShift

        cpuHistory.append(snapshot.cpu.totalPercent)
        if cpuHistory.count > 60 { cpuHistory.removeFirst() }
        gpuHistory.append(snapshot.gpu.utilizationPercent)
        if gpuHistory.count > 60 { gpuHistory.removeFirst() }

        director.setTarget(state: snapshot.petActivityState, species: genome.species)
        if visualChanged {
            onNeedImmediateRedraw?()
        }
    }

    public func updateRoomState(_ roomState: RoomInteractiveState) {
        guard self.roomState != roomState else { return }
        self.roomState = roomState
        onNeedImmediateRedraw?()
    }

    public func updatePinnedBadgeIds(_ ids: [String]) {
        let next = Array(ids.prefix(3))
        guard self.pinnedBadgeIds != next else { return }
        self.pinnedBadgeIds = next
        onNeedImmediateRedraw?()
    }

    public func updateForceHeadphones(_ forced: Bool) {
        guard self.forceHeadphones != forced else { return }
        self.forceHeadphones = forced
        onNeedImmediateRedraw?()
    }

    public func updateForceSleep(_ forced: Bool) {
        self.forceSleep = forced
        director.setForceSleep(forced)
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
    }

    public func triggerPoke() {
        pokeTimer = 46
        director.triggerPokePause()
        renderer.spawnPokeParticles(at: director.x, y: director.y)
        onNeedImmediateRedraw?()
    }

    public func triggerMacPing() {
        macPingTimer = 24
        onNeedImmediateRedraw?()
    }

    public func triggerRandomBehavior() {
        director.triggerRandomBehavior()
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
    }

    @discardableResult
    public func triggerRandomEvent() -> RoomRandomEventKind {
        let kind = director.triggerRandomEvent()
        if let ev = director.activeEvent {
            renderer.spawnDropCelebrationParticles(at: ev.x, y: ev.y)
        }
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
        return kind
    }

    @discardableResult
    public func interactWithActiveEvent() -> RoomRandomEventKind? {
        let evPos = director.activeEvent.map { ($0.x, $0.y) }
        guard let kind = director.interactWithActiveEvent() else { return nil }
        if let (ex, ey) = evPos {
            renderer.spawnDropCelebrationParticles(at: ex, y: ey)
            renderer.spawnPokeParticles(at: ex, y: ey)
        }
        hoveringRandomEvent = false
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
        return kind
    }

    public func triggerCoffeeOrTeaBreak(isTea: Bool) {
        director.triggerCoffeeOrTeaBreak(isTea: isTea)
        renderer.spawnCoffeeSteamParticles()
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
    }

    public func triggerKickBall() {
        director.kickToyBall()
        renderer.spawnBallBatParticles(at: director.ballX, y: director.ballY - 4)
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
    }

    public func triggerJumpToZone(_ zone: RoomZone) {
        director.jumpToZone(zone)
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
    }

    public func spawnPlantWaterParticles() {
        renderer.spawnWaterParticles(at: 59, y: 80)
        onNeedImmediateRedraw?()
    }

    public func spawnVinylNotes() {
        renderer.spawnMusicNoteParticles(at: 33, y: 80)
        onNeedImmediateRedraw?()
    }

    @discardableResult
    public func updateHover(at canonicalPoint: CGPoint?) -> Bool {
        let prevProp = hoveredProp
        let prevEventHover = hoveringRandomEvent
        guard let pt = canonicalPoint else {
            director.updateCursor(x: nil, y: nil)
            hoveredProp = nil
            hoveringRandomEvent = false
            if prevProp != nil || prevEventHover {
                onNeedImmediateRedraw?()
            }
            return false
        }
        let cx = Double(pt.x)
        let cy = Double(pt.y)
        director.updateCursor(x: cx, y: cy)

        if let ev = director.activeEvent, ev.hitTest(x: cx, y: cy) {
            hoveringRandomEvent = true
            hoveredProp = nil
            if !prevEventHover || prevProp != nil {
                onNeedImmediateRedraw?()
            }
            return true
        }
        hoveringRandomEvent = false

        if isPointNearPet(x: cx, y: cy) {
            hoveredProp = nil
            if prevProp != nil || prevEventHover {
                onNeedImmediateRedraw?()
            }
            return true
        }
        let hit = RoomPropKind.hitTestProp(x: cx, y: cy, ballX: director.ballX, ballY: director.ballY)
        hoveredProp = hit
        if hit != prevProp || prevEventHover {
            onNeedImmediateRedraw?()
        }
        return hit != nil
    }

    public func isPointNearPet(x: Double, y: Double) -> Bool {
        hypot(x - director.x, y - (director.y - 14.0)) <= 26.0
    }

    public func beginPetDrag(at canonicalPoint: CGPoint) {
        hoveredProp = nil
        director.beginDrag(at: Double(canonicalPoint.x), y: Double(canonicalPoint.y))
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
    }

    public func updatePetDrag(to canonicalPoint: CGPoint) {
        director.updateDrag(to: Double(canonicalPoint.x), y: Double(canonicalPoint.y))
        onNeedImmediateRedraw?()
    }

    public func endPetDrag(at canonicalPoint: CGPoint) -> RoomZone {
        let cx = Double(canonicalPoint.x)
        let cy = Double(canonicalPoint.y)
        director.endDrag(at: cx, y: cy)
        let targetZone = RoomZone.nearestZone(x: cx, y: cy)
        renderer.spawnDropCelebrationParticles(at: targetZone.anchor.x, y: targetZone.anchor.y)
        onNarrativeChanged?(director.narrative)
        onNeedImmediateRedraw?()
        return targetZone
    }

    /// Crisp lively timer cadence tuned for both buttery fluidity and ultra-low CPU/IPC:
    /// - `!ecoFps`: smooth **24fps** (classic animation fluidity)
    /// - `ecoFps`: **20fps** during active motion (moving/jumping/ball/drag/hover/event/coffee/poke/blending);
    ///   **12fps** when calmly sitting, typing, reading, resting, sleeping, or offline.
    public var desiredFps: Int {
        guard ecoFps else { return 24 }
        let blendingNight = director.blend.night > 0.02 && director.blend.night < 0.98
        let livelyMotion = director.isPickedUp
            || director.ballActive
            || director.ballPlayTimer > 0
            || director.ballPounceTimer > 0
            || director.isRunningOnSurface
            || director.isAirborne
            || director.phase != .active
            || director.activeDrinkTimer > 0
            || director.isShowcasingSpeciesBehavior
            || director.activeEvent != nil
            || director.lookTargetX != nil
            || hoveredProp != nil
            || roomState.coffeeBrewingTicks > 0
            || pokeTimer > 0
            || macPingTimer > 0
            || blendingNight
        return livelyMotion ? 20 : 12
    }

    /// Steps simulation by 1 tick and renders directly into the reused `PixelBuffer` (zero `CGImage` allocation!).
    public func stepFrameTick() -> PixelBuffer? {
        guard let snapshot else { return nil }
        tick += 1
        if pokeTimer > 0 { pokeTimer -= 1 }
        if macPingTimer > 0 { macPingTimer -= 1 }

        let prevNarrative = director.narrative
        if director.isForceSleeping != forceSleep {
            director.setForceSleep(forceSleep)
        }
        let musicActive = !forceSleep && (roomState.vinylSpinning || forceHeadphones || director.currentState == .musicPlaying)
        let totalNetBytes = snapshot.network.rxBytesPerSec &+ snapshot.network.txBytesPerSec
        let lowSystemLoad = snapshot.cpu.totalPercent < 15.0
            && snapshot.gpu.utilizationPercent < 12.0
            && totalNetBytes < 2_000_000
            && !snapshot.media.isPlaying
        director.step(nightMode: nightMode, musicActive: musicActive, lowSystemLoad: lowSystemLoad)
        if director.narrative != prevNarrative {
            onNarrativeChanged?(director.narrative)
        }

        if burnInShift && tick % 180 == 0 {
            let offsets: [(CGFloat, CGFloat)] = [(0, 0), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0)]
            burnInOffset = offsets[(tick / 180) % offsets.count]
        } else if !burnInShift {
            burnInOffset = (0, 0)
        }

        return renderCurrentBuffer(snapshot: snapshot)
    }

    /// Renders current state immediately into the reused `PixelBuffer` without advancing tick
    /// (for zero-lag hover/drag/un-occlusion paint).
    public func renderBufferNow() -> PixelBuffer? {
        guard let snapshot else { return nil }
        if !burnInShift {
            burnInOffset = (0, 0)
        }
        return renderCurrentBuffer(snapshot: snapshot)
    }

    private func renderCurrentBuffer(snapshot: PawStatSnapshot) -> PixelBuffer {
        renderer.renderBuffer(
            director: director,
            genome: genome,
            snapshot: snapshot,
            cpuHistory: cpuHistory,
            gpuHistory: gpuHistory,
            tick: tick,
            pokeTimer: pokeTimer,
            macPingTimer: macPingTimer,
            roomState: roomState,
            hoveredProp: hoveredProp,
            hoveringRandomEvent: hoveringRandomEvent,
            pinnedBadgeIds: pinnedBadgeIds
        )
    }
}
#endif

/// Shared SwiftUI Cozy 2.5D Interactive Pixel Room View (works on macOS 14+ and iPadOS 16+).
/// On macOS, uses a pure zero-Metal AppKit `CALayer` pixel canvas (`MacRoomPointerNSView`) for ultra-low RAM/CPU;
/// on iPadOS/iOS, uses SpriteKit `SpriteView` backed by `CyberRoomSKScene`.
public struct CyberRoomSpriteView: View {
    public let snapshot: PawStatSnapshot
    public let genome: PetGenome
    public var roomState: RoomInteractiveState
    public var pinnedBadgeIds: [String]
    public var nightMode: Bool
    public var ecoFps: Bool
    public var burnInShift: Bool
    public var randomActionNonce: Int
    public var coffeeActionNonce: Int
    public var ballActionNonce: Int
    public var randomEventActionNonce: Int
    public var fillContainer: Bool
    public var forceHeadphones: Bool
    public var forceSleep: Bool
    public var isVisible: Bool
    public var onNarrativeChanged: ((String) -> Void)?
    public var onPropInteracted: ((RoomPropKind) -> Void)?
    public var onPetPetted: (() -> Void)?
    public var onPetDropped: ((RoomZone) -> Void)?
    public var onRandomEventInteracted: ((RoomRandomEventKind) -> Void)?

    #if os(macOS)
    @StateObject private var scene = CyberRoomMacEngine()
    #else
    @State private var scene: CyberRoomSKScene = {
        let s = CyberRoomSKScene(size: CGSize(width: 320, height: 180))
        s.scaleMode = .aspectFit
        return s
    }()
    #endif
    @State private var isDraggingPet: Bool = false
    @State private var dragStartedOnPet: Bool = false
    @State private var dragHasBegun: Bool = false
    @State private var isInteractiveHover: Bool = false
    @State private var hoveredPropKind: RoomPropKind? = nil
    @State private var hoveredHintText: String? = nil
    @State private var hoveredTooltipPoint: CGPoint? = nil
    @State private var isWindowVisible: Bool = true

    public init(
        snapshot: PawStatSnapshot,
        genome: PetGenome,
        roomState: RoomInteractiveState = RoomInteractiveState(),
        pinnedBadgeIds: [String] = [],
        nightMode: Bool = false,
        ecoFps: Bool = true,
        burnInShift: Bool = true,
        randomActionNonce: Int = 0,
        coffeeActionNonce: Int = 0,
        ballActionNonce: Int = 0,
        randomEventActionNonce: Int = 0,
        fillContainer: Bool = false,
        forceHeadphones: Bool = false,
        forceSleep: Bool = false,
        isVisible: Bool = true,
        onNarrativeChanged: ((String) -> Void)? = nil,
        onPropInteracted: ((RoomPropKind) -> Void)? = nil,
        onPetPetted: (() -> Void)? = nil,
        onPetDropped: ((RoomZone) -> Void)? = nil,
        onRandomEventInteracted: ((RoomRandomEventKind) -> Void)? = nil
    ) {
        self.snapshot = snapshot
        self.genome = genome
        self.roomState = roomState
        self.pinnedBadgeIds = pinnedBadgeIds
        self.nightMode = nightMode
        self.ecoFps = ecoFps
        self.burnInShift = burnInShift
        self.randomActionNonce = randomActionNonce
        self.coffeeActionNonce = coffeeActionNonce
        self.ballActionNonce = ballActionNonce
        self.randomEventActionNonce = randomEventActionNonce
        self.fillContainer = fillContainer
        self.forceHeadphones = forceHeadphones
        self.forceSleep = forceSleep
        self.isVisible = isVisible
        self.onNarrativeChanged = onNarrativeChanged
        self.onPropInteracted = onPropInteracted
        self.onPetPetted = onPetPetted
        self.onPetDropped = onPetDropped
        self.onRandomEventInteracted = onRandomEventInteracted
    }

    public var body: some View {
        Group {
            if fillContainer {
                interactiveCanvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                interactiveCanvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
            }
        }
        .onAppear {
            #if !os(macOS)
            scene.preferredScaleMode = fillContainer ? .aspectFill : .aspectFit
            scene.scaleMode = scene.preferredScaleMode
            scene.isPaused = !(isVisible && isWindowVisible)
            #endif
            scene.onNarrativeChanged = onNarrativeChanged
            scene.updatePinnedBadgeIds(pinnedBadgeIds)
            scene.updateForceHeadphones(forceHeadphones)
            scene.updateForceSleep(forceSleep)
            scene.updateTelemetry(
                snapshot: snapshot,
                genome: genome,
                roomState: roomState,
                nightMode: nightMode,
                ecoFps: ecoFps,
                burnInShift: burnInShift
            )
        }
        .onDisappear {
            #if !os(macOS)
            scene.isPaused = true
            #endif
            scene.updateHover(at: nil)
            setInteractiveCursor(false)
        }
        .modifier(applyRoomSyncModifiers)
    }

    private var applyRoomSyncModifiers: some ViewModifier {
        CyberRoomSyncModifier(
            snapshot: snapshot,
            genome: genome,
            roomState: roomState,
            pinnedBadgeIds: pinnedBadgeIds,
            forceHeadphones: forceHeadphones,
            forceSleep: forceSleep,
            isVisible: isVisible,
            isWindowVisible: isWindowVisible,
            nightMode: nightMode,
            ecoFps: ecoFps,
            burnInShift: burnInShift,
            randomActionNonce: randomActionNonce,
            coffeeActionNonce: coffeeActionNonce,
            ballActionNonce: ballActionNonce,
            randomEventActionNonce: randomEventActionNonce,
            onTelemetry: { newSnap, newGenome, newNight, newEco, newShift in
                scene.updateTelemetry(snapshot: newSnap, genome: newGenome, roomState: roomState, nightMode: newNight, ecoFps: newEco, burnInShift: newShift)
            },
            onRoomState: { newRoom in
                scene.updateRoomState(newRoom)
            },
            onPinnedBadges: { newIds in
                scene.updatePinnedBadgeIds(newIds)
            },
            onForceHeadphones: { forced in
                scene.updateForceHeadphones(forced)
            },
            onForceSleep: { forced in
                scene.updateForceSleep(forced)
            },
            onVisibility: { visible, winVisible in
                #if !os(macOS)
                scene.isPaused = !(visible && winVisible)
                #endif
                if !(visible && winVisible) {
                    scene.updateHover(at: nil)
                    hoveredPropKind = nil
                    hoveredHintText = nil
                    hoveredTooltipPoint = nil
                    setInteractiveCursor(false)
                }
            },
            onRandomAction: {
                scene.triggerRandomBehavior()
            },
            onCoffeeAction: {
                scene.triggerCoffeeOrTeaBreak(isTea: roomState.theme == .matchaTea)
            },
            onBallAction: {
                scene.triggerKickBall()
            },
            onRandomEventAction: {
                _ = scene.triggerRandomEvent()
            }
        )
    }

    private var interactiveCanvas: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                #if os(macOS)
                // Pure zero-Metal, zero-SKView unflipped AppKit CALayer pixel canvas (isFlipped = false):
                // eliminates 75MB+ Metal IOSurface drawables & permanent CVDisplayLink threads while guaranteeing
                // upright .nearest hardware scaling, 10/20fps Timer cadence, and 0.00% occluded CPU!
                MacRoomPixelCanvasOverlay(
                    engine: scene,
                    isVisible: isVisible && isWindowVisible,
                    fillContainer: fillContainer
                )
                .frame(width: geo.size.width, height: geo.size.height)
                .allowsHitTesting(false)

                // Flipped native AppKit pointer/drag/occlusion overlay directly above the pixel canvas:
                MacRoomPointerOverlay(
                    onHoverMove: { loc, viewSize in
                        handleHoverMove(at: loc, in: viewSize)
                    },
                    onHoverExit: {
                        handleHoverExit()
                    },
                    onMouseDown: { loc, viewSize in
                        handlePointerDown(at: loc, in: viewSize)
                    },
                    onMouseDrag: { startLoc, curLoc, viewSize in
                        handlePointerDrag(start: startLoc, current: curLoc, in: viewSize)
                    },
                    onMouseUp: { startLoc, endLoc, viewSize in
                        handlePointerUp(start: startLoc, end: endLoc, in: viewSize)
                    },
                    onVisibilityChanged: { visible in
                        if isWindowVisible != visible {
                            isWindowVisible = visible
                        }
                    },
                    debugInspector: {
                        (
                            zone: scene.currentZone,
                            x: Double(scene.petPosition.x),
                            y: Double(scene.petPosition.y),
                            hoveredProp: scene.currentHoveredProp,
                            hoveredHint: hoveredHintText,
                            isUserRelaxing: scene.isUserRelaxing,
                            activeDrinkTimer: scene.activeDrinkTimer,
                            headphonesDrop: scene.headphonesDrop
                        )
                    }
                )
                .frame(width: geo.size.width, height: geo.size.height)
                #else
                SpriteView(scene: scene, preferredFramesPerSecond: ecoFps ? 12 : 24)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .allowsHitTesting(false)

                Color.white.opacity(0.001)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                if !dragHasBegun {
                                    handlePointerDown(at: value.startLocation, in: geo.size)
                                }
                                handlePointerDrag(start: value.startLocation, current: value.location, in: geo.size)
                            }
                            .onEnded { value in
                                handlePointerUp(start: value.startLocation, end: value.location, in: geo.size)
                            }
                    )
                #endif

                if hoveredPropKind == .badgeWall, let anchorPt = hoveredTooltipPoint {
                    let isLarge = geo.size.height > 300
                    let pinnedDefs = pinnedBadgeIds.prefix(3).compactMap { PawBadgeDefinition.badge(id: $0) }
                    let cardW: CGFloat = pinnedDefs.isEmpty
                        ? (isLarge ? 218 : 186)
                        : min(geo.size.width - 20, CGFloat(pinnedDefs.count) * (isLarge ? 82 : 70) + 32)
                    let cardH: CGFloat = pinnedDefs.isEmpty ? (isLarge ? 64 : 54) : (isLarge ? 102 : 88)
                    let minX = cardW * 0.5 + 10
                    let maxX = max(minX, geo.size.width - cardW * 0.5 - 10)
                    let minY = cardH * 0.5 + (isLarge ? 56 : 16)
                    let maxY = max(minY, geo.size.height - cardH * 0.5 - (isLarge ? 108 : 20))
                    let clampedX = min(max(minX, anchorPt.x), maxX)
                    let clampedY = min(max(minY, anchorPt.y + cardH * 0.42), maxY)

                    badgeWallHoverCard(badges: pinnedDefs, isLarge: isLarge)
                        .frame(width: cardW)
                        .position(x: clampedX, y: clampedY)
                        .allowsHitTesting(false)
                } else if let hint = hoveredHintText, let anchorPt = hoveredTooltipPoint {
                    let isLarge = geo.size.height > 300
                    let minY: CGFloat = isLarge ? 64 : 20
                    let maxY: CGFloat = max(minY, geo.size.height - (isLarge ? 116 : 36))
                    let estHalfW = min(geo.size.width * 0.46, CGFloat(hint.count) * (isLarge ? 6.4 : 5.5) + 18)
                    let minX = estHalfW + 10
                    let maxX = max(minX, geo.size.width - estHalfW - 10)
                    let clampedX = min(max(minX, anchorPt.x), maxX)
                    let clampedY = min(max(minY, anchorPt.y), maxY)

                    Text(hint)
                        .font(.system(size: isLarge ? 11.5 : 10, weight: .semibold))
                        .foregroundStyle(Color(red: 0.996, green: 0.96, blue: 0.85))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(Color(red: 0.08, green: 0.07, blue: 0.06).opacity(0.90))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(red: 0.996, green: 0.94, blue: 0.54).opacity(0.65), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                        .position(x: clampedX, y: clampedY)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    @ViewBuilder
    private func badgeWallHoverCard(badges: [PawBadgeDefinition], isLarge: Bool) -> some View {
        let iconSize: CGFloat = isLarge ? 34 : 28
        VStack(alignment: .leading, spacing: isLarge ? 7 : 5) {
            HStack(spacing: 6) {
                Text(L("像素勋章墙", "Pixel Badge Wall"))
                    .font(.system(size: isLarge ? 11 : 10, weight: .bold))
                    .foregroundStyle(Color(red: 0.996, green: 0.94, blue: 0.54))
                Spacer(minLength: 4)
                Text(L("点击更换", "Click to Edit"))
                    .font(.system(size: isLarge ? 9.5 : 8.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.96, green: 0.87, blue: 0.72))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Color(red: 0.44, green: 0.28, blue: 0.17))
                    .overlay(
                        Rectangle()
                            .stroke(Color(red: 0.85, green: 0.64, blue: 0.26).opacity(0.75), lineWidth: 1)
                    )
            }

            if badges.isEmpty {
                Text(L("尚未挂墙 · 点击打开勋章墙挑选", "No badges pinned · Click to pick"))
                    .font(.system(size: isLarge ? 10.5 : 9.5, weight: .medium))
                    .foregroundStyle(Color(red: 0.88, green: 0.78, blue: 0.80))
                    .lineLimit(1)
            } else {
                HStack(spacing: isLarge ? 8 : 6) {
                    ForEach(badges) { badge in
                        VStack(spacing: 3) {
                            ZStack {
                                Rectangle()
                                    .fill(Color(red: 0.16, green: 0.07, blue: 0.10))
                                    .frame(width: iconSize + 6, height: iconSize + 6)
                                    .overlay(
                                        Rectangle()
                                            .stroke(Color(red: 0.72, green: 0.50, blue: 0.28).opacity(0.70), lineWidth: 1)
                                    )
                                if let cg = HoverBadgeCGImageCache.image(for: badge) {
                                    Image(decorative: cg, scale: 1.0)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: iconSize, height: iconSize)
                                }
                            }
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(tierDotColor(for: badge.tier))
                                    .frame(width: 4.5, height: 4.5)
                                Text(badge.name)
                                    .font(.system(size: isLarge ? 9.5 : 8.5, weight: .semibold))
                                    .foregroundStyle(Color(red: 1.0, green: 0.97, blue: 0.91))
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.24, green: 0.11, blue: 0.15).opacity(0.96),
                    Color(red: 0.16, green: 0.07, blue: 0.10).opacity(0.97)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(
            Rectangle()
                .stroke(Color(red: 0.55, green: 0.36, blue: 0.22), lineWidth: 2.5)
        )
        .overlay(
            Rectangle()
                .inset(by: 2.5)
                .stroke(Color(red: 0.90, green: 0.71, blue: 0.33).opacity(0.65), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 8, y: 3)
    }

    private func tierDotColor(for tier: PawBadgeTier) -> Color {
        switch tier {
        case .bronze: return Color(red: 0.85, green: 0.57, blue: 0.35)
        case .silver: return Color(red: 0.80, green: 0.87, blue: 0.95)
        case .gold: return Color(red: 0.98, green: 0.80, blue: 0.15)
        case .legend: return Color(red: 0.75, green: 0.52, blue: 0.99)
        }
    }

    private func handleHoverMove(at loc: CGPoint, in size: CGSize) {
        if let canonical = mapToCanonical(loc, in: size) {
            let interactive = scene.updateHover(at: canonical)
            setInteractiveCursor(interactive || isDraggingPet)
            if let ev = scene.activeRandomEvent, ev.hitTest(x: Double(canonical.x), y: Double(canonical.y)) {
                hoveredPropKind = nil
                hoveredHintText = ev.kind.hoverHint
                let r = ev.visualRect
                let tipY = r.y > 22 ? (r.y - 8) : (r.y + r.h + 10)
                hoveredTooltipPoint = mapFromCanonical(CGPoint(x: r.x + r.w * 0.5, y: tipY), in: size)
            } else if scene.isPointNearPet(x: Double(canonical.x), y: Double(canonical.y)) {
                hoveredPropKind = nil
                hoveredHintText = L("点击轻抚宠物 · 按住拖拽可抱上窗台或猫窝", "Click to pet · Hold & drag to windowsill or bed")
                let petPos = scene.petPosition
                let tipCanonical = CGPoint(x: petPos.x, y: max(12, petPos.y - 34))
                hoveredTooltipPoint = mapFromCanonical(tipCanonical, in: size)
            } else {
                let ball = scene.ballPosition
                if let prop = RoomPropKind.hitTestProp(
                    x: Double(canonical.x),
                    y: Double(canonical.y),
                    ballX: Double(ball.x),
                    ballY: Double(ball.y)
                ) {
                    hoveredPropKind = prop
                    let shelfMidId = roomState.decorItem(for: .shelfMid).id
                    if prop == .vinylPlayer && shelfMidId != "decor_warm_neon_sign" {
                        let musicPlaying = snapshot.media.isPlaying && snapshot.media.kind == .music
                        let appName = snapshot.media.appName.isEmpty ? L("音乐 App", "Music App") : snapshot.media.appName
                        let label = shelfMidId == "decor_studio_monitors" ? L("监听音箱", "Studio Monitors") : L("黑胶唱机", "Vinyl Player")
                        if musicPlaying {
                            hoveredHintText = roomState.vinylSpinning
                                ? L("\(label) · 联动「\(appName)」播放中，宠物已戴耳机（点击反向暂停音乐）", "\(label) · Synced with \(appName), headphones on (click to pause)")
                                : L("\(label) · 检测到「\(appName)」（点击开启并给宠物戴耳机）", "\(label) · Detected \(appName) (click to spin & wear headphones)")
                        } else {
                            hoveredHintText = roomState.vinylSpinning
                                ? L("\(label) · 播放中，宠物已戴耳机（点击暂停）", "\(label) · Playing, headphones on (click to pause)")
                                : L("\(label) · 点击播放 Lo-Fi 并给宠物戴耳机", "\(label) · Click for Lo-Fi & headphones")
                        }
                    } else {
                        hoveredHintText = prop.dynamicHoverHint(roomState: roomState, pinnedBadgeIds: pinnedBadgeIds)
                    }
                    let r = prop.dynamicVisualRect(roomState: roomState, ballX: Double(ball.x), ballY: Double(ball.y))
                    let tipY = prop == .badgeWall
                        ? (r.y + r.h + 8)
                        : (r.y > 22 ? (r.y - 8) : (r.y + r.h + 10))
                    let tipCanonical = CGPoint(x: r.x + r.w * 0.5, y: tipY)
                    hoveredTooltipPoint = mapFromCanonical(tipCanonical, in: size)
                } else {
                    hoveredPropKind = nil
                    hoveredHintText = nil
                    hoveredTooltipPoint = nil
                }
            }
        } else {
            handleHoverExit()
        }
    }

    private func handleHoverExit() {
        scene.updateHover(at: nil)
        hoveredPropKind = nil
        hoveredHintText = nil
        hoveredTooltipPoint = nil
        if !isDraggingPet {
            setInteractiveCursor(false)
        }
    }

    private func handlePointerDown(at startLoc: CGPoint, in size: CGSize) {
        dragHasBegun = true
        isDraggingPet = false
        if let startPt = mapToCanonical(startLoc, in: size) {
            dragStartedOnPet = scene.isPointNearPet(x: Double(startPt.x), y: Double(startPt.y))
        } else {
            dragStartedOnPet = false
        }
    }

    private func handlePointerDrag(start startLoc: CGPoint, current curLoc: CGPoint, in size: CGSize) {
        guard let curPt = mapToCanonical(curLoc, in: size) else { return }
        if !dragHasBegun {
            handlePointerDown(at: startLoc, in: size)
        }
        let dragDist = hypot(curLoc.x - startLoc.x, curLoc.y - startLoc.y)
        if dragStartedOnPet && dragDist > 4.0 {
            if !isDraggingPet {
                isDraggingPet = true
                hoveredPropKind = nil
                hoveredHintText = L("松手即可放到窗台 / 猫窝 / 书桌 / 地毯", "Drop onto windowsill / bed / desk / rug")
                hoveredTooltipPoint = CGPoint(x: curLoc.x, y: max(24, curLoc.y - 36))
                setInteractiveCursor(true)
                scene.beginPetDrag(at: curPt)
            } else {
                hoveredTooltipPoint = CGPoint(x: curLoc.x, y: max(24, curLoc.y - 36))
                scene.updatePetDrag(to: curPt)
            }
        }
    }

    private func handlePointerUp(start startLoc: CGPoint, end endLoc: CGPoint, in size: CGSize) {
        defer {
            dragHasBegun = false
            dragStartedOnPet = false
            isDraggingPet = false
        }
        guard let endPt = mapToCanonical(endLoc, in: size) else { return }
        let dragDist = hypot(endLoc.x - startLoc.x, endLoc.y - startLoc.y)

        if isDraggingPet {
            let zone = scene.endPetDrag(at: endPt)
            hoveredHintText = nil
            hoveredTooltipPoint = nil
            onPetDropped?(zone)
            return
        }

        if dragDist <= 8.0 {
            handleTap(at: endPt)
        }
    }

    /// Maps a SwiftUI local point (top-left origin) into canonical `320×180` scene space,
    /// accurately accounting for both `.aspectFit` letterboxing and `.aspectFill` cropping.
    private func mapToCanonical(_ point: CGPoint, in size: CGSize) -> CGPoint? {
        guard size.width > 1, size.height > 1 else { return nil }
        let sceneW = CGFloat(PixelCanvasRenderer.width)
        let sceneH = CGFloat(PixelCanvasRenderer.height)
        let scale = fillContainer
            ? max(size.width / sceneW, size.height / sceneH)
            : min(size.width / sceneW, size.height / sceneH)
        guard scale > 0 else { return nil }

        let renderedW = sceneW * scale
        let renderedH = sceneH * scale
        let offsetX = (size.width - renderedW) * 0.5
        let offsetY = (size.height - renderedH) * 0.5

        let cx = (point.x - offsetX) / scale
        let cy = (point.y - offsetY) / scale
        guard cx >= 0, cx <= sceneW, cy >= 0, cy <= sceneH else { return nil }
        return CGPoint(x: cx, y: cy)
    }

    /// Inverse mapping from canonical `320×180` scene coordinates to SwiftUI local view space.
    private func mapFromCanonical(_ canonical: CGPoint, in size: CGSize) -> CGPoint {
        let sceneW = CGFloat(PixelCanvasRenderer.width)
        let sceneH = CGFloat(PixelCanvasRenderer.height)
        let scale = fillContainer
            ? max(size.width / sceneW, size.height / sceneH)
            : min(size.width / sceneW, size.height / sceneH)
        let renderedW = sceneW * scale
        let renderedH = sceneH * scale
        let offsetX = (size.width - renderedW) * 0.5
        let offsetY = (size.height - renderedH) * 0.5
        return CGPoint(
            x: offsetX + canonical.x * scale,
            y: offsetY + canonical.y * scale
        )
    }

    private func handleTap(at pt: CGPoint) {
        let cx = Double(pt.x)
        let cy = Double(pt.y)

        if let ev = scene.activeRandomEvent, ev.hitTest(x: cx, y: cy) {
            if let kind = scene.interactWithActiveEvent() {
                hoveredHintText = nil
                hoveredTooltipPoint = nil
                onRandomEventInteracted?(kind)
            }
            return
        }

        if scene.isPointNearPet(x: cx, y: cy) {
            scene.triggerPoke()
            onPetPetted?()
            return
        }

        let ball = scene.ballPosition
        guard let prop = RoomPropKind.hitTestProp(x: cx, y: cy, ballX: Double(ball.x), ballY: Double(ball.y)) else {
            // Clicking open floor / rug calls the pet over to walk & explore!
            if cy >= 126.0 && cx >= 74.0 && cx <= 250.0 {
                scene.triggerJumpToZone(.rug)
            }
            return
        }

        switch prop {
        case .coffeeStation:
            scene.triggerCoffeeOrTeaBreak(isTea: roomState.theme == .matchaTea)
            onPropInteracted?(.coffeeStation)
        case .toyBall:
            scene.triggerKickBall()
            onPropInteracted?(.toyBall)
        case .catPerch:
            scene.triggerJumpToZone(.perch)
            onPropInteracted?(.catPerch)
        case .deskMac:
            scene.triggerMacPing()
            scene.triggerJumpToZone(.desk)
            onPropInteracted?(.deskMac)
        case .plant:
            scene.spawnPlantWaterParticles()
            onPropInteracted?(.plant)
        case .vinylPlayer:
            if !roomState.vinylSpinning {
                scene.spawnVinylNotes()
            }
            onPropInteracted?(.vinylPlayer)
        case .deskLamp, .window:
            onPropInteracted?(prop)
        case .badgeWall:
            scene.triggerPoke()
            onPropInteracted?(.badgeWall)
        }
    }

    private func setInteractiveCursor(_ interactive: Bool) {
        guard interactive != isInteractiveHover else { return }
        isInteractiveHover = interactive
        #if os(macOS)
        if interactive {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.arrow.set()
        }
        #endif
    }
}

#if os(macOS)
import AppKit

/// Pure zero-Metal unflipped AppKit CALayer pixel canvas on macOS (`isFlipped == false`).
/// Blits the 320×180 cozy pixel room directly into 2 reused BGRA `IOSurface` buffers (460KB total)
/// via a lightweight `Timer` (`MainActor.assumeIsolated`, zero `Task` allocation, zero `CGImage` / Metal
/// texture churn!), dropping CoreAnimation's reclaimable graphics footprint from ~164MB to < 1MB.
@MainActor
private final class MacRoomPixelCanvasNSView: NSView {
    private weak var engine: CyberRoomMacEngine?
    private let contentLayer = CALayer()
    private var surfaces: [IOSurfaceRef] = []
    private var surfaceIndex: Int = 0
    private var isActiveVisible: Bool = false
    private var isFillContainer: Bool = false
    nonisolated(unsafe) private var renderTimer: Timer?
    nonisolated(unsafe) private var idleClearWorkItem: DispatchWorkItem?
    private var currentTimerFps: Int = 0
    private var lastBurnInShift: Bool = true
    private var lastBurnInOffset: (CGFloat, CGFloat) = (0, 0)

    override var isFlipped: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupPixelLayer()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupPixelLayer()
    }

    deinit {
        renderTimer?.invalidate()
        renderTimer = nil
        idleClearWorkItem?.cancel()
        idleClearWorkItem = nil
    }

    override func makeBackingLayer() -> CALayer {
        let root = CALayer()
        root.backgroundColor = NSColor.black.cgColor
        root.masksToBounds = true
        return root
    }

    private func setupPixelLayer() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        contentLayer.isOpaque = true
        contentLayer.magnificationFilter = .nearest
        contentLayer.minificationFilter = .nearest
        contentLayer.contentsGravity = .resizeAspect
        contentLayer.backgroundColor = NSColor.black.cgColor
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
        layoutContentLayer()
    }

    private func ensureSurfaces() {
        guard surfaces.count < 2 else { return }
        let props: [IOSurfacePropertyKey: Any] = [
            .width: PixelCanvasRenderer.width,
            .height: PixelCanvasRenderer.height,
            .bytesPerElement: 4,
            .pixelFormat: UInt32(0x4247_5241) // kCVPixelFormatType_32BGRA ('BGRA')
        ]
        surfaces.removeAll(keepingCapacity: true)
        for _ in 0..<2 {
            if let s = IOSurfaceCreate(props as CFDictionary) {
                surfaces.append(s)
            }
        }
    }

    func configure(engine: CyberRoomMacEngine, isVisible: Bool, fillContainer: Bool) {
        let engineChanged = (self.engine !== engine)
        self.engine = engine
        engine.onNeedImmediateRedraw = { [weak self] in
            self?.renderImmediateFrame()
        }
        if isFillContainer != fillContainer {
            isFillContainer = fillContainer
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            contentLayer.contentsGravity = fillContainer ? .resizeAspectFill : .resizeAspect
            CATransaction.commit()
        }
        let visChanged = (self.isActiveVisible != isVisible)
        self.isActiveVisible = isVisible
        if engineChanged || visChanged {
            syncRenderingLifecycle(forceImmediatePaint: isVisible)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncRenderingLifecycle(forceImmediatePaint: window != nil && isActiveVisible)
    }

    override func layout() {
        super.layout()
        layoutContentLayer()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutContentLayer()
    }

    private func layoutContentLayer() {
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }
        let scale: CGFloat = lastBurnInShift ? 1.045 : 1.0
        let scaledW = w * scale
        let scaledH = h * scale
        let shiftX = lastBurnInShift ? (lastBurnInOffset.0 * (w / CGFloat(PixelCanvasRenderer.width))) : 0
        let shiftY = lastBurnInShift ? (lastBurnInOffset.1 * (h / CGFloat(PixelCanvasRenderer.height))) : 0
        contentLayer.frame = CGRect(
            x: (w - scaledW) * 0.5 + shiftX,
            y: (h - scaledH) * 0.5 + shiftY,
            width: scaledW,
            height: scaledH
        )
    }

    private var shouldRunRenderLoop: Bool {
        engine != nil && window != nil && isActiveVisible && !NSApp.isHidden
    }

    private func syncRenderingLifecycle(forceImmediatePaint: Bool) {
        guard shouldRunRenderLoop else {
            stopTimer()
            scheduleIdleLayerRelease()
            return
        }
        idleClearWorkItem?.cancel()
        idleClearWorkItem = nil
        if forceImmediatePaint {
            renderImmediateFrame()
        }
        ensureTimerMatchesEngineFps()
    }

    private func stopTimer() {
        renderTimer?.invalidate()
        renderTimer = nil
        currentTimerFps = 0
    }

    private func scheduleIdleLayerRelease() {
        idleClearWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.shouldRunRenderLoop else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.contentLayer.contents = nil
                CATransaction.commit()
                self.surfaces.removeAll(keepingCapacity: false)
            }
        }
        idleClearWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: item)
    }

    private func ensureTimerMatchesEngineFps() {
        guard let engine, shouldRunRenderLoop else {
            stopTimer()
            return
        }
        let targetFps = engine.desiredFps
        guard renderTimer == nil || currentTimerFps != targetFps else { return }
        stopTimer()
        currentTimerFps = targetFps
        let interval = 1.0 / Double(targetFps)
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stepFrameTick()
            }
        }
        t.tolerance = interval * 0.15
        RunLoop.main.add(t, forMode: .common)
        renderTimer = t
    }

    private func stepFrameTick() {
        guard let engine, shouldRunRenderLoop else {
            stopTimer()
            return
        }
        if let frameBuf = engine.stepFrameTick() {
            presentPixelBuffer(frameBuf, burnInShift: engine.burnInShift, burnInOffset: engine.burnInOffset)
        }
        ensureTimerMatchesEngineFps()
    }

    private func renderImmediateFrame() {
        guard let engine, shouldRunRenderLoop else { return }
        if let frameBuf = engine.renderBufferNow() {
            presentPixelBuffer(frameBuf, burnInShift: engine.burnInShift, burnInOffset: engine.burnInOffset)
        }
        ensureTimerMatchesEngineFps()
    }

    private func presentPixelBuffer(_ frameBuf: PixelBuffer, burnInShift: Bool, burnInOffset: (CGFloat, CGFloat)) {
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

        let layoutChanged = (lastBurnInShift != burnInShift)
            || (lastBurnInOffset.0 != burnInOffset.0)
            || (lastBurnInOffset.1 != burnInOffset.1)
        lastBurnInShift = burnInShift
        lastBurnInOffset = burnInOffset
        // Direct assignment (implicit animations disabled via `contentLayer.actions`) so AppKit coalesces
        // commits cleanly with the display cycle instead of forcing synchronous per-frame WindowServer IPC!
        contentLayer.contents = nextContents
        if layoutChanged {
            layoutContentLayer()
        }
    }
}

private struct MacRoomPixelCanvasOverlay: NSViewRepresentable {
    let engine: CyberRoomMacEngine
    let isVisible: Bool
    let fillContainer: Bool

    func makeNSView(context: Context) -> MacRoomPixelCanvasNSView {
        let v = MacRoomPixelCanvasNSView()
        v.configure(engine: engine, isVisible: isVisible, fillContainer: fillContainer)
        return v
    }

    func updateNSView(_ nsView: MacRoomPixelCanvasNSView, context: Context) {
        nsView.configure(engine: engine, isVisible: isVisible, fillContainer: fillContainer)
    }
}

/// Native AppKit mouse/hover/drag/occlusion catcher placed above `MacRoomPixelCanvasOverlay` so clicks,
/// dragging the pet, hover eye-tracking, and window occlusion detection ALWAYS work reliably on macOS.
public final class MacRoomPointerNSView: NSView {
    public typealias DebugSnapshot = (
        zone: RoomZone,
        x: Double,
        y: Double,
        hoveredProp: RoomPropKind?,
        hoveredHint: String?,
        isUserRelaxing: Bool,
        activeDrinkTimer: Int,
        headphonesDrop: Double
    )

    var onHoverMove: ((CGPoint, CGSize) -> Void)?
    var onHoverExit: (() -> Void)?
    var onMouseDown: ((CGPoint, CGSize) -> Void)?
    var onMouseDrag: ((CGPoint, CGPoint, CGSize) -> Void)?
    var onMouseUp: ((CGPoint, CGPoint, CGSize) -> Void)?
    var onVisibilityChanged: ((Bool) -> Void)?
    public var debugInspector: (() -> DebugSnapshot)?

    private var downPoint: CGPoint = .zero
    private var trackingAreaRef: NSTrackingArea?
    nonisolated(unsafe) private var visibilityObservers: [NSObjectProtocol] = []
    private var lastReportedVisible: Bool? = nil

    deinit {
        let center = NotificationCenter.default
        for token in visibilityObservers {
            center.removeObserver(token)
        }
        visibilityObservers.removeAll()
    }

    public override var isFlipped: Bool { true }
    public override var acceptsFirstResponder: Bool { true }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        updateTrackingAreas()
        installVisibilityObservers()
        evaluateWindowVisibility()
    }

    private func removeVisibilityObservers() {
        let center = NotificationCenter.default
        for token in visibilityObservers {
            center.removeObserver(token)
        }
        visibilityObservers.removeAll()
    }

    private func installVisibilityObservers() {
        removeVisibilityObservers()
        guard let win = window else { return }
        let center = NotificationCenter.default
        let handler: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateWindowVisibility()
            }
        }
        visibilityObservers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: win, queue: .main, using: handler))
        visibilityObservers.append(center.addObserver(forName: NSWindow.didMiniaturizeNotification, object: win, queue: .main, using: handler))
        visibilityObservers.append(center.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: win, queue: .main, using: handler))
        visibilityObservers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: win, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reportVisibility(false)
            }
        })
        visibilityObservers.append(center.addObserver(forName: NSApplication.didHideNotification, object: NSApp, queue: .main, using: handler))
        visibilityObservers.append(center.addObserver(forName: NSApplication.didUnhideNotification, object: NSApp, queue: .main, using: handler))
    }

    private func evaluateWindowVisibility() {
        guard let win = window else {
            reportVisibility(false)
            return
        }
        let visible = !NSApp.isHidden
            && win.isVisible
            && !win.isMiniaturized
            && win.occlusionState.contains(.visible)
        reportVisibility(visible)
    }

    private func reportVisibility(_ visible: Bool) {
        guard lastReportedVisible != visible else { return }
        lastReportedVisible = visible
        onVisibilityChanged?(visible)
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateTrackingAreas()
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    public override func mouseEntered(with event: NSEvent) {
        window?.acceptsMouseMovedEvents = true
        let pt = convert(event.locationInWindow, from: nil)
        onHoverMove?(pt, bounds.size)
    }

    public override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        onHoverMove?(pt, bounds.size)
    }

    public override func mouseExited(with event: NSEvent) {
        onHoverExit?()
    }

    public override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        downPoint = pt
        onMouseDown?(pt, bounds.size)
    }

    public override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        onMouseDrag?(downPoint, pt, bounds.size)
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        onMouseUp?(downPoint, pt, bounds.size)
    }
}

private struct MacRoomPointerOverlay: NSViewRepresentable {
    let onHoverMove: (CGPoint, CGSize) -> Void
    let onHoverExit: () -> Void
    let onMouseDown: (CGPoint, CGSize) -> Void
    let onMouseDrag: (CGPoint, CGPoint, CGSize) -> Void
    let onMouseUp: (CGPoint, CGPoint, CGSize) -> Void
    let onVisibilityChanged: (Bool) -> Void
    let debugInspector: () -> MacRoomPointerNSView.DebugSnapshot

    func makeNSView(context: Context) -> MacRoomPointerNSView {
        let v = MacRoomPointerNSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.clear.cgColor
        applyCallbacks(to: v)
        return v
    }

    func updateNSView(_ nsView: MacRoomPointerNSView, context: Context) {
        applyCallbacks(to: nsView)
    }

    private func applyCallbacks(to v: MacRoomPointerNSView) {
        v.onHoverMove = onHoverMove
        v.onHoverExit = onHoverExit
        v.onMouseDown = onMouseDown
        v.onMouseDrag = onMouseDrag
        v.onMouseUp = onMouseUp
        v.onVisibilityChanged = onVisibilityChanged
        v.debugInspector = debugInspector
    }
}
#endif

@MainActor
private enum HoverBadgeCGImageCache {
    private static var cache: [String: CGImage] = [:]

    static func image(for badge: PawBadgeDefinition) -> CGImage? {
        if let hit = cache[badge.id] {
            return hit
        }
        guard let cg = BadgePixelRenderer.renderBadgeCGImage(badge: badge, unlocked: true) else {
            return nil
        }
        cache[badge.id] = cg
        return cg
    }
}

private extension View {
    @ViewBuilder
    func onCompatChange<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(iOS 17.0, macOS 14.0, *) {
            self.onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}

private struct CyberRoomSyncModifier: ViewModifier {
    let snapshot: PawStatSnapshot
    let genome: PetGenome
    let roomState: RoomInteractiveState
    let pinnedBadgeIds: [String]
    let forceHeadphones: Bool
    let forceSleep: Bool
    let isVisible: Bool
    let isWindowVisible: Bool
    let nightMode: Bool
    let ecoFps: Bool
    let burnInShift: Bool
    let randomActionNonce: Int
    let coffeeActionNonce: Int
    let ballActionNonce: Int
    let randomEventActionNonce: Int

    let onTelemetry: (PawStatSnapshot, PetGenome, Bool, Bool, Bool) -> Void
    let onRoomState: (RoomInteractiveState) -> Void
    let onPinnedBadges: ([String]) -> Void
    let onForceHeadphones: (Bool) -> Void
    let onForceSleep: (Bool) -> Void
    let onVisibility: (Bool, Bool) -> Void
    let onRandomAction: () -> Void
    let onCoffeeAction: () -> Void
    let onBallAction: () -> Void
    let onRandomEventAction: () -> Void

    func body(content: Content) -> some View {
        let base = content
            .onCompatChange(of: snapshot) { newSnap in
                onTelemetry(newSnap, genome, nightMode, ecoFps, burnInShift)
            }
            .onCompatChange(of: genome) { newGenome in
                onTelemetry(snapshot, newGenome, nightMode, ecoFps, burnInShift)
            }
            .onCompatChange(of: roomState) { newRoom in
                onRoomState(newRoom)
            }
            .onCompatChange(of: pinnedBadgeIds) { newIds in
                onPinnedBadges(newIds)
            }
            .onCompatChange(of: forceHeadphones) { forced in
                onForceHeadphones(forced)
            }
            .onCompatChange(of: forceSleep) { forced in
                onForceSleep(forced)
            }
            .onCompatChange(of: isVisible) { visible in
                onVisibility(visible, isWindowVisible)
            }
            .onCompatChange(of: isWindowVisible) { winVisible in
                onVisibility(isVisible, winVisible)
            }

        return base
            .onCompatChange(of: nightMode) { newNight in
                onTelemetry(snapshot, genome, newNight, ecoFps, burnInShift)
            }
            .onCompatChange(of: ecoFps) { newEco in
                onTelemetry(snapshot, genome, nightMode, newEco, burnInShift)
            }
            .onCompatChange(of: burnInShift) { newShift in
                onTelemetry(snapshot, genome, nightMode, ecoFps, newShift)
            }
            .onCompatChange(of: randomActionNonce) { _ in
                onRandomAction()
            }
            .onCompatChange(of: coffeeActionNonce) { _ in
                onCoffeeAction()
            }
            .onCompatChange(of: ballActionNonce) { _ in
                onBallAction()
            }
            .onCompatChange(of: randomEventActionNonce) { _ in
                onRandomEventAction()
            }
    }
}
