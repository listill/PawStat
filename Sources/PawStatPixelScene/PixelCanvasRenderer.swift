import Foundation
import CoreGraphics
import PawStatCore

/// Full 1:1 native Swift 320x180 Warm Cozy 2.5D Pixel Study Room renderer.
/// Supports 4 rich warm interior themes (`暖木书房`, `抹茶茶室`, `日落阁楼`, `深夜暖灯`),
/// live sky/weather/blinds window, interactive wooden bookshelf + cat perch + vinyl turntable +
/// 4-stage growable plant, walnut desk + brass lamp + silver Mac + hand-pour coffee/matcha bar,
/// bouncing yarn toy ball, hover micro-highlights, and warm-vs-cool cinema lighting.
public final class PixelCanvasRenderer: @unchecked Sendable {
    public static let width = 320
    public static let height = 180

    private struct ThemePalette {
        let ceiling: String
        let ceilingTrim: String
        let wallMain: String
        let wallAccent: String
        let wallWainscot: String
        let sideWall: String
        let baseboard: String
        let floorBase: String
        let floorMid: String
        let floorFront: String
        let floorSeam: String
        let rugBorder: String
        let rugFill: String
        let rugPattern: String
        let woodTop: String
        let woodFront: String
        let woodDark: String
        let woodEdge: String
        let cushionMain: String
        let cushionTrim: String
        let lampShade: String
        let lampBrass: String
        let potColor: String
        let isDarkTheme: Bool
        let isMatcha: Bool
        let isBrick: Bool
        let isOrbital: Bool
    }

    private struct Particle {
        enum Kind { case zzz, steam, codebit, heart, spark, waterDrop, musicNote, dust }
        let kind: Kind
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        var life: Int
        let maxLife: Int
        let hex: String
    }

    private let buf = PixelBuffer(width: width, height: height)
    private var cachedArchBuf: PixelBuffer?
    private var cachedArchKey: String = ""
    private var badgeBuffer: PixelBuffer?
    private var cachedBadgeKey: String = ""
    private var cachedCustomLampHex: String = ""
    private var cachedCustomLampTriple: ((Double, Double, Double), (Double, Double, Double), (Double, Double, Double))?

    private static let tabletopBellLUT: [Double] = (0..<88).map { sin((Double($0) / 88.0) * .pi) }
    private static let lampDustMotes: [(Double, Double, Double, Double)] = [
        (114, 92, 0.05, 0.07), (128, 97, 0.06, 0.05),
        (142, 94, 0.04, 0.08), (154, 100, 0.07, 0.06),
        (122, 102, 0.05, 0.06), (136, 90, 0.06, 0.07)
    ]
    private var particles: [Particle] = []
    private var blindsProgress: Double = 0.0
    private var lastBallBatCount: Int = 0
    private var lastPhase: PetTransitionPhase = .active

    public init() {}

    // MARK: - Interactive Particle Emitters

    public func spawnPokeParticles(at x: Double, y: Double) {
        for i in 0..<6 {
            particles.append(Particle(
                kind: i % 2 == 0 ? .heart : .spark,
                x: x + Double.random(in: -14...14),
                y: y - 20 + Double.random(in: -5...5),
                vx: Double.random(in: -0.24...0.24),
                vy: -0.45 - Double.random(in: 0...0.35),
                life: 36,
                maxLife: 36,
                hex: i % 2 == 0 ? "#fb7185" : "#fbbf24"
            ))
        }
    }

    public func spawnWaterParticles(at x: Double = 64, y: Double = 78) {
        for i in 0..<8 {
            particles.append(Particle(
                kind: .waterDrop,
                x: x + Double.random(in: -8...8),
                y: y - 8 + Double.random(in: -3...3),
                vx: Double.random(in: -0.18...0.18),
                vy: 0.45 + Double(i % 3) * 0.16,
                life: 24,
                maxLife: 24,
                hex: i % 2 == 0 ? "#38bdf8" : "#bae6fd"
            ))
        }
    }

    public func spawnCoffeeSteamParticles(at x: Double = 272, y: Double = 72) {
        for _ in 0..<6 {
            particles.append(Particle(
                kind: .steam,
                x: x + Double.random(in: -10...10),
                y: y + Double.random(in: -3...3),
                vx: Double.random(in: -0.10...0.10),
                vy: -0.35 - Double.random(in: 0...0.22),
                life: 32,
                maxLife: 32,
                hex: "#fffbeb"
            ))
        }
    }

    public func spawnMusicNoteParticles(at x: Double = 35, y: Double = 74) {
        let colors = ["#f59e0b", "#fb7185", "#34d399", "#38bdf8"]
        for i in 0..<4 {
            particles.append(Particle(
                kind: .musicNote,
                x: x + Double.random(in: -8...8),
                y: y - Double(i * 3),
                vx: Double.random(in: -0.18...0.22),
                vy: -0.35 - Double.random(in: 0...0.20),
                life: 40,
                maxLife: 40,
                hex: colors[i % colors.count]
            ))
        }
    }

    public func spawnDropCelebrationParticles(at x: Double, y: Double) {
        for i in 0..<5 {
            particles.append(Particle(
                kind: .spark,
                x: x + Double.random(in: -12...12),
                y: y - 8 + Double.random(in: -4...4),
                vx: Double.random(in: -0.35...0.35),
                vy: -0.40 - Double.random(in: 0...0.30),
                life: 24,
                maxLife: 24,
                hex: i % 2 == 0 ? "#fde047" : "#fb7185"
            ))
        }
    }

    public func spawnBallBatParticles(at x: Double, y: Double) {
        for i in 0..<7 {
            let isSpark = i < 4
            let angle = Double(i) * (.pi * 2.0 / 7.0) + Double.random(in: -0.2...0.2)
            let spd = isSpark ? Double.random(in: 0.45...0.85) : Double.random(in: 0.25...0.50)
            particles.append(Particle(
                kind: isSpark ? .spark : .dust,
                x: x + Double.random(in: -3...3),
                y: y + Double.random(in: -2...2),
                vx: cos(angle) * spd,
                vy: sin(angle) * spd - 0.35,
                life: isSpark ? 22 : 16,
                maxLife: isSpark ? 22 : 16,
                hex: isSpark ? (i % 2 == 0 ? "#fde047" : "#fbbf24") : "#f5e6d0"
            ))
        }
    }

    private func spawnFootDust(at x: Double, y: Double, count: Int, trailingDir: Double = 0) {
        for i in 0..<count {
            let vx = trailingDir != 0
                ? trailingDir * Double.random(in: 0.15...0.35)
                : (i % 2 == 0 ? -1.0 : 1.0) * Double.random(in: 0.18...0.45)
            particles.append(Particle(
                kind: .dust,
                x: x + Double.random(in: -5...5),
                y: y - Double.random(in: 0...2),
                vx: vx,
                vy: -Double.random(in: 0.08...0.24),
                life: 14,
                maxLife: 14,
                hex: "#efe3cf"
            ))
        }
    }

    // MARK: - Main Frame Render Entry Points (Zero-CGImage Buffer + Backward-Compatible CGImage)

    public func renderFrame(
        director: PetDirector,
        genome: PetGenome,
        snapshot: PawStatSnapshot,
        cpuHistory: [Double],
        gpuHistory: [Double],
        tick: Int,
        pokeTimer: Int,
        macPingTimer: Int = 0,
        roomState: RoomInteractiveState = RoomInteractiveState(),
        hoveredProp: RoomPropKind? = nil,
        hoveringRandomEvent: Bool = false,
        pinnedBadgeIds: [String] = []
    ) -> CGImage? {
        renderBuffer(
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
        ).makeCGImage()
    }

    /// Renders a complete 320×180 cozy room frame directly into the reused internal `PixelBuffer`
    /// so `CyberRoomSKScene` can blit straight into `SKMutableTexture` with zero `Data`/`CGImage` allocation.
    public func renderBuffer(
        director: PetDirector,
        genome: PetGenome,
        snapshot: PawStatSnapshot,
        cpuHistory: [Double],
        gpuHistory: [Double],
        tick: Int,
        pokeTimer: Int,
        macPingTimer: Int = 0,
        roomState: RoomInteractiveState = RoomInteractiveState(),
        hoveredProp: RoomPropKind? = nil,
        hoveringRandomEvent: Bool = false,
        pinnedBadgeIds: [String] = []
    ) -> PixelBuffer {
        let b = director.blend
        let theme = resolvedPalette(for: roomState)
        let resolvedSky = resolveSky(roomState: roomState, nightBlend: b.night)
        let isNightSky = (resolvedSky == .night)

        // Smooth Venetian blinds open/close animation
        let targetBlinds = roomState.blindsClosed ? 1.0 : 0.0
        blindsProgress += (targetBlinds - blindsProgress) * 0.16

        updateBadgeCache(genome: genome, state: snapshot.petActivityState)
        updateParticles(director: director, genome: genome, roomState: roomState, tick: tick)

        // 1. Warm One-Point Perspective Cozy Room Architecture + Floor + Woven Rug + AO (cached memcpy ~0.008ms!)
        let archKey = "\(roomState.theme.rawValue)|\(roomState.customWallTintHex ?? "")|\(roomState.customFloorTintHex ?? "")"
        drawCozyRoomArchitecture(theme: theme, archKey: archKey, tick: tick, b: b, accentRGB: director.accentRGB)

        // 2. Deep Recessed Scenic Window (Sky, Weather, Blinds, Cushioned Windowsill / Orbital Starfield)
        drawScenicWindow(theme: theme, sky: resolvedSky, weather: roomState.weather, tick: tick)

        // 3. Wall Frame Slot (Warm Duty Officer Portrait + up to 3 Pinned Badges OR Nordic Botanical Frame)
        drawDutyBadgeFrame(theme: theme, roomState: roomState, pinnedBadgeIds: pinnedBadgeIds, b: b, tick: tick)

        // 4. Left Wooden Bookshelf + Replaceable shelfTop & shelfMid Decor + 4-Stage Growable Plant
        drawBookshelfAndProps(
            theme: theme,
            roomState: roomState,
            musicActive: roomState.vinylSpinning || b.music > 0.4,
            offline: b.offline > 0.7,
            tick: tick
        )

        // 5. Right Sideboard Counter (Coffee / Matcha Bar + Replaceable rightDesk Decor)
        drawCoffeeStation(theme: theme, roomState: roomState, tick: tick)

        // 6. Central Desk + Monitor + Replaceable deskComputer & leftDesk Decor
        let petOwnsKeyboard = director.currentState == .aiCoding
            && director.phase == .active
            && pokeTimer <= 0
            && !director.isPickedUp
            && !director.isRunningOnSurface
            && !director.isAirborne
            && !director.isUserRelaxing
            && !director.isShowcasingSpeciesBehavior
            && director.ballPlayTimer <= 0
            && director.ballPounceTimer <= 0
            && director.activeDrinkTimer <= 0
        drawDeskAndHardware(
            theme: theme,
            roomState: roomState,
            snapshot: snapshot,
            cpuHistory: cpuHistory,
            gpuHistory: gpuHistory,
            tick: tick,
            b: b,
            drawRestingKeyboard: !petOwnsKeyboard,
            visorColor: genome.accessories.cyberVisorColor,
            macPingTimer: macPingTimer
        )

        // 7. Interactive Hover Micro-Highlight Outline on Hovered Prop (adapts dynamically to equipped shop decor!)
        if let hoveredProp {
            drawHoverHighlight(prop: hoveredProp, roomState: roomState, director: director, tick: tick)
        }

        // 8. Bouncing Yarn Toy Ball on Rug
        drawYarnToyBall(director: director)

        // 9. State World Props & Unscripted Room Random Events (Butterfly / Window Bird / Parcel / Sunbeam / Laser)
        drawStateProps(tick: tick, director: director, genome: genome)
        if let activeEvent = director.activeEvent {
            drawActiveRandomEvent(activeEvent, hovered: hoveringRandomEvent, tick: tick)
        }

        let inPlushPerch = roomState.decorItem(for: .shelfTop).id == "decor_plush_perch"
            && director.currentZone == .perch
            && !director.isPickedUp
            && !director.isAirborne

        // 10. Dynamic Grounded Pet Contact Shadow (skipped when nestled inside the plush cat basket!)
        if !inPlushPerch {
            drawPetContactShadow(director: director, tick: tick)
        }

        // 11. High-Precision Layered Pixel Pet + Foreground Cat Nest Rim Overlay + Equipped Hand Prop
        PetSpriteRenderer.drawPet(
            buf,
            director: director,
            genome: genome,
            tick: tick,
            pokeTimer: pokeTimer,
            yOffset: 0
        )
        if inPlushPerch {
            drawPlushPerchFrontWall(theme: theme)
        } else {
            PetSpriteRenderer.drawEquippedHandProp(buf, director: director, genome: genome, tick: tick)
        }

        // 12. Floating Particles (Hearts, Coffee Steam, Water Drops, Music Notes, Sparks, Zzz)
        drawParticles()

        // 13. Warm-vs-Cool Atmospheric Lighting Pass (Window Shaft + Lamp Cone + Custom Lamp Tint + Dust Motes)
        drawAtmosphereLighting(
            theme: theme,
            sky: resolvedSky,
            lampMode: roomState.lampMode,
            hasBrassLamp: roomState.decorItem(for: .leftDesk).id == "decor_brass_lamp",
            customLampHex: roomState.customLampAccentHex,
            blindsClosed: roomState.blindsClosed,
            b: b,
            isNightSky: isNightSky,
            tick: tick
        )

        // 14. Overheat Soft Coral Pulse / Video Cinema Dim / Offline Gentle Dim
        if b.alert > 0.02 {
            let pulse = (sin(Double(tick) * 0.42) + 1.0) * 0.5
            buf.blendRect(0, 0, Self.width, Self.height, r: 239, g: 68, b: 68, alpha: (0.03 + pulse * 0.09) * b.alert)
        }
        if b.video > 0.03 && b.offline < 0.7 {
            buf.blendRect(0, 0, Self.width, Self.height, r: 12, g: 10, b: 18, alpha: 0.16 * b.video)
            buf.drawRadialGlow(cx: 152, cy: 90, radius: 70, r: 147, g: 197, b: 253, maxAlpha: 0.14 * b.video)
        }
        if b.offline > 0.03 {
            buf.blendRect(0, 0, Self.width, Self.height, r: 16, g: 14, b: 18, alpha: 0.28 * b.offline)
        }

        return buf
    }

    // MARK: - 6 Cozy Room Theme Palettes + Custom Tint Blending

    private static func blendHex(_ baseHex: String, with tintHex: String, weight: Double) -> String {
        let (br, bg, bb) = PixelBuffer.parseHex(baseHex)
        let (tr, tg, tb) = PixelBuffer.parseHex(tintHex)
        let w = min(1.0, max(0.0, weight))
        let r = Int(round(Double(br) * (1.0 - w) + Double(tr) * w))
        let g = Int(round(Double(bg) * (1.0 - w) + Double(tg) * w))
        let b = Int(round(Double(bb) * (1.0 - w) + Double(tb) * w))
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }

    private func resolvedPalette(for roomState: RoomInteractiveState) -> ThemePalette {
        let base = palette(for: roomState.theme)
        let wallTint = roomState.customWallTintHex?.trimmingCharacters(in: .whitespacesAndNewlines)
        let floorTint = roomState.customFloorTintHex?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasWall = (wallTint?.isEmpty == false)
        let hasFloor = (floorTint?.isEmpty == false)
        guard hasWall || hasFloor else { return base }

        let wHex = wallTint ?? base.wallMain
        let fHex = floorTint ?? base.floorMid
        return ThemePalette(
            ceiling: hasWall ? Self.blendHex(base.ceiling, with: wHex, weight: 0.45) : base.ceiling,
            ceilingTrim: hasWall ? Self.blendHex(base.ceilingTrim, with: wHex, weight: 0.35) : base.ceilingTrim,
            wallMain: hasWall ? Self.blendHex(base.wallMain, with: wHex, weight: 0.62) : base.wallMain,
            wallAccent: hasWall ? Self.blendHex(base.wallAccent, with: wHex, weight: 0.55) : base.wallAccent,
            wallWainscot: hasWall ? Self.blendHex(base.wallWainscot, with: wHex, weight: 0.38) : base.wallWainscot,
            sideWall: hasWall ? Self.blendHex(base.sideWall, with: wHex, weight: 0.55) : base.sideWall,
            baseboard: hasFloor ? Self.blendHex(base.baseboard, with: fHex, weight: 0.30) : base.baseboard,
            floorBase: hasFloor ? Self.blendHex(base.floorBase, with: fHex, weight: 0.58) : base.floorBase,
            floorMid: hasFloor ? Self.blendHex(base.floorMid, with: fHex, weight: 0.62) : base.floorMid,
            floorFront: hasFloor ? Self.blendHex(base.floorFront, with: fHex, weight: 0.58) : base.floorFront,
            floorSeam: hasFloor ? Self.blendHex(base.floorSeam, with: fHex, weight: 0.40) : base.floorSeam,
            rugBorder: base.rugBorder,
            rugFill: base.rugFill,
            rugPattern: base.rugPattern,
            woodTop: base.woodTop,
            woodFront: base.woodFront,
            woodDark: base.woodDark,
            woodEdge: base.woodEdge,
            cushionMain: base.cushionMain,
            cushionTrim: base.cushionTrim,
            lampShade: base.lampShade,
            lampBrass: base.lampBrass,
            potColor: base.potColor,
            isDarkTheme: base.isDarkTheme,
            isMatcha: base.isMatcha,
            isBrick: base.isBrick,
            isOrbital: base.isOrbital
        )
    }

    private func palette(for theme: RoomTheme) -> ThemePalette {
        switch theme {
        case .nordicWarm:
            return ThemePalette(
                ceiling: "#c9b89e",
                ceilingTrim: "#e8dcc8",
                wallMain: "#eadec9",
                wallAccent: "#dfd0b6",
                wallWainscot: "#cbb494",
                sideWall: "#d8c6aa",
                baseboard: "#8f6743",
                floorBase: "#b5834e",
                floorMid: "#bf8d57",
                floorFront: "#c89762",
                floorSeam: "#94673a",
                rugBorder: "#b85d43",
                rugFill: "#d99b76",
                rugPattern: "#f3e3cc",
                woodTop: "#855736",
                woodFront: "#664026",
                woodDark: "#452917",
                woodEdge: "#a8754e",
                cushionMain: "#f5e6d0",
                cushionTrim: "#c86f50",
                lampShade: "#2f6b55",
                lampBrass: "#d9a441",
                potColor: "#c2623a",
                isDarkTheme: false,
                isMatcha: false,
                isBrick: false,
                isOrbital: false
            )
        case .matchaTea:
            return ThemePalette(
                ceiling: "#c9c4af",
                ceilingTrim: "#e4e0ce",
                wallMain: "#ece8d8",
                wallAccent: "#ded9c3",
                wallWainscot: "#a8875e",
                sideWall: "#dfd9c3",
                baseboard: "#6b5035",
                floorBase: "#aeb682",
                floorMid: "#b9c08d",
                floorFront: "#c3ca98",
                floorSeam: "#4b5947",
                rugBorder: "#4e6e48",
                rugFill: "#7d9e6f",
                rugPattern: "#e3ecd4",
                woodTop: "#9e774e",
                woodFront: "#7c5b3a",
                woodDark: "#543c24",
                woodEdge: "#ba9368",
                cushionMain: "#8eb07c",
                cushionTrim: "#4a6642",
                lampShade: "#f6e6bf",
                lampBrass: "#a37b4b",
                potColor: "#5c6e58",
                isDarkTheme: false,
                isMatcha: true,
                isBrick: false,
                isOrbital: false
            )
        case .sunsetLoft:
            return ThemePalette(
                ceiling: "#5e332c",
                ceilingTrim: "#874b3e",
                wallMain: "#914d3f",
                wallAccent: "#7d3f33",
                wallWainscot: "#633229",
                sideWall: "#783d32",
                baseboard: "#47251c",
                floorBase: "#5c3b2a",
                floorMid: "#694431",
                floorFront: "#754d38",
                floorSeam: "#42281c",
                rugBorder: "#d4844c",
                rugFill: "#9e5143",
                rugPattern: "#f2c694",
                woodTop: "#6e442c",
                woodFront: "#52301d",
                woodDark: "#361e11",
                woodEdge: "#946142",
                cushionMain: "#e8b482",
                cushionTrim: "#8f3f36",
                lampShade: "#d97736",
                lampBrass: "#e6b450",
                potColor: "#b85a3a",
                isDarkTheme: false,
                isMatcha: false,
                isBrick: true,
                isOrbital: false
            )
        case .midnightDesk:
            return ThemePalette(
                ceiling: "#1c1512",
                ceilingTrim: "#362822",
                wallMain: "#2e221d",
                wallAccent: "#261c18",
                wallWainscot: "#3d2d25",
                sideWall: "#241a16",
                baseboard: "#1b1310",
                floorBase: "#2b1f19",
                floorMid: "#33251e",
                floorFront: "#3b2b23",
                floorSeam: "#1d1410",
                rugBorder: "#8c4a32",
                rugFill: "#5c3128",
                rugPattern: "#c98b5b",
                woodTop: "#5c3b26",
                woodFront: "#42291a",
                woodDark: "#29180f",
                woodEdge: "#7d5338",
                cushionMain: "#b57d56",
                cushionTrim: "#6e3828",
                lampShade: "#c78634",
                lampBrass: "#e5b454",
                potColor: "#9c4e32",
                isDarkTheme: true,
                isMatcha: false,
                isBrick: false,
                isOrbital: false
            )
        case .retroStudio:
            return ThemePalette(
                ceiling: "#59483b",
                ceilingTrim: "#8c7258",
                wallMain: "#b87a56",
                wallAccent: "#a36746",
                wallWainscot: "#6e4934",
                sideWall: "#9c6244",
                baseboard: "#4f3425",
                floorBase: "#7a5838",
                floorMid: "#876340",
                floorFront: "#946f4a",
                floorSeam: "#573d26",
                rugBorder: "#567054",
                rugFill: "#c98b49",
                rugPattern: "#f5e3c1",
                woodTop: "#8c5c34",
                woodFront: "#6b4324",
                woodDark: "#452915",
                woodEdge: "#b37b4b",
                cushionMain: "#f0dec0",
                cushionTrim: "#567054",
                lampShade: "#d4882a",
                lampBrass: "#e3b652",
                potColor: "#b55c3c",
                isDarkTheme: false,
                isMatcha: false,
                isBrick: true,
                isOrbital: false
            )
        case .orbitalDeck:
            return ThemePalette(
                ceiling: "#202530",
                ceilingTrim: "#4a5568",
                wallMain: "#2b3240",
                wallAccent: "#242a36",
                wallWainscot: "#384152",
                sideWall: "#222834",
                baseboard: "#191e27",
                floorBase: "#323845",
                floorMid: "#3a4150",
                floorFront: "#424a5c",
                floorSeam: "#242934",
                rugBorder: "#d99a4e",
                rugFill: "#475266",
                rugPattern: "#f3e5cc",
                woodTop: "#5a6375",
                woodFront: "#444c5c",
                woodDark: "#2a303b",
                woodEdge: "#8a95a8",
                cushionMain: "#e8dfd1",
                cushionTrim: "#d99a4e",
                lampShade: "#e8dfd1",
                lampBrass: "#e0b366",
                potColor: "#64748b",
                isDarkTheme: true,
                isMatcha: false,
                isBrick: false,
                isOrbital: true
            )
        }
    }

    private func resolveSky(roomState: RoomInteractiveState, nightBlend: Double) -> RoomSkyMode {
        if roomState.skyMode == .auto {
            if nightBlend > 0.55 || roomState.theme == .midnightDesk {
                return .night
            }
            if roomState.theme == .sunsetLoft {
                return .sunset
            }
            return roomState.skyMode.resolvedSky()
        }
        return roomState.skyMode
    }

    // MARK: - Geometry Helpers (Zero ClosedRange / Pre-Parsed RGB)

    private func drawPixelLine(
        into target: PixelBuffer? = nil,
        x0: Int, y0: Int, x1: Int, y1: Int,
        hex: String,
        alpha: Double = 1.0
    ) {
        let surface = target ?? buf
        let (r, g, b) = PixelBuffer.parseHex(hex)
        let dxRaw = x1 &- x0
        let dyRaw = y1 &- y0
        let dx = dxRaw < 0 ? -dxRaw : dxRaw
        let dy = dyRaw < 0 ? -dyRaw : dyRaw
        let steps = dx > dy ? dx : dy
        guard steps > 0 else {
            surface.blendRect(x0, y0, 1, 1, r: r, g: g, b: b, alpha: alpha)
            return
        }
        let invSteps = 1.0 / Double(steps)
        let sx = Double(dxRaw) * invSteps
        let sy = Double(dyRaw) * invSteps
        var fx = Double(x0)
        var fy = Double(y0)
        var i = 0
        while i <= steps {
            surface.blendRect(Int(round(fx)), Int(round(fy)), 1, 1, r: r, g: g, b: b, alpha: alpha)
            fx += sx
            fy += sy
            i &+= 1
        }
    }

    private func fillTrapezoid(
        into target: PixelBuffer? = nil,
        topY: Int, botY: Int,
        topLeftX: Double, topRightX: Double,
        botLeftX: Double, botRightX: Double,
        hex: String,
        alpha: Double = 1.0
    ) {
        guard botY >= topY else { return }
        let surface = target ?? buf
        let spanRaw = botY &- topY
        let invSpan = 1.0 / Double(spanRaw > 0 ? spanRaw : 1)
        let (r, g, b) = PixelBuffer.parseHex(hex)
        let dLeft = botLeftX - topLeftX
        let dRight = botRightX - topRightX
        var py = topY
        while py <= botY {
            let t = Double(py &- topY) * invSpan
            let lx = Int(round(topLeftX + dLeft * t))
            let rx = Int(round(topRightX + dRight * t))
            if rx > lx {
                surface.blendRect(lx, py, rx &- lx, 1, r: r, g: g, b: b, alpha: alpha)
            }
            py &+= 1
        }
    }

    private func updateBadgeCache(genome: PetGenome, state: PetActivityState) {
        let key = "\(genome.petId)_\(genome.palette.primaryFur)_\(genome.earStyle.rawValue)_\(state.rawValue)"
        if key != cachedBadgeKey || badgeBuffer == nil {
            cachedBadgeKey = key
            badgeBuffer = DutyBadgeRenderer.renderBuffer(genome: genome, state: state)
        }
    }

    private func updateParticles(director: PetDirector, genome: PetGenome, roomState: RoomInteractiveState, tick: Int) {
        let st = director.currentState
        let bh = director.behavior.id
        let b = director.blend

        // Burst warm golden sparkles whenever pet bats the toy ball!
        if director.ballBatEventCounter > lastBallBatCount {
            lastBallBatCount = director.ballBatEventCounter
            spawnBallBatParticles(at: director.ballX, y: director.ballY - 4)
        } else if director.ballBatEventCounter < lastBallBatCount {
            lastBallBatCount = director.ballBatEventCounter
        }

        // Soft footstep dust on landing impact & surface sprinting
        if director.phase == .settle && lastPhase != .settle {
            spawnFootDust(at: director.x, y: director.y, count: 4)
        } else if director.isRunningOnSurface && !director.isAirborne && tick % 5 == 0 {
            let trailDir = director.facing >= 0 ? -1.0 : 1.0
            spawnFootDust(at: director.x + trailDir * 7.0, y: director.y, count: 1, trailingDir: trailDir)
        }
        lastPhase = director.phase

        let effBh = director.effectiveBehaviorId
        if (effBh == "sleep_side_nap" || effBh == "sleep_perch_curl" || (st == .idle && (bh == "nap_loaf" || bh == "perch_lounge" || bh == "dream_bubble"))) && tick % 24 == 0 {
            particles.append(Particle(kind: .zzz, x: director.x - 6, y: director.y - 18, vx: 0.14, vy: -0.22, life: 44, maxLife: 44, hex: "#94a3b8"))
        }
        if (roomState.coffeeBrewingTicks > 0 || tick % 22 == 0) && tick % (roomState.coffeeBrewingTicks > 0 ? 5 : 22) == 0 {
            particles.append(Particle(
                kind: .steam,
                x: 270 + Double.random(in: -7...7),
                y: 72,
                vx: Double.random(in: -0.08...0.08),
                vy: -0.28 - Double.random(in: 0...0.16),
                life: 30,
                maxLife: 30,
                hex: "#fffbeb"
            ))
        }
        if (roomState.vinylSpinning || b.music > 0.45) && b.offline < 0.7 && tick % 18 == 0 {
            let noteCols = ["#f59e0b", "#fb7185", "#10b981", "#38bdf8"]
            particles.append(Particle(
                kind: .musicNote,
                x: 33 + Double.random(in: -5...5),
                y: 80,
                vx: Double.random(in: -0.10...0.18),
                vy: -0.32,
                life: 38,
                maxLife: 38,
                hex: noteCols[(tick / 18) % noteCols.count]
            ))
        }
        // Subtle rhythmic music note drifting from the pet's headphones when listening along!
        if director.blend.headphonesDrop > 0.75 && b.offline < 0.7 && tick % 44 == 22 {
            let noteCols = ["#10b981", "#f59e0b", "#38bdf8", "#fb7185"]
            particles.append(Particle(
                kind: .musicNote,
                x: director.x + Double(director.facing) * 8 + Double.random(in: -4...4),
                y: director.y - 26,
                vx: Double(director.facing) * 0.12 + Double.random(in: -0.08...0.08),
                vy: -0.28,
                life: 34,
                maxLife: 34,
                hex: noteCols[(tick / 44) % noteCols.count]
            ))
        }
        if b.alert > 0.35 && tick % 6 == 0 {
            particles.append(Particle(
                kind: .steam,
                x: 204 + Double.random(in: -8...8),
                y: 91,
                vx: Double.random(in: -0.14...0.14),
                vy: -0.52,
                life: 24,
                maxLife: 24,
                hex: "#f1f5f9"
            ))
        }
        if b.coding > 0.5 && (bh == "turbo_bongo" || bh == "bug_rage_mash") && tick % 10 == 0 {
            particles.append(Particle(
                kind: .codebit,
                x: PetDirector.keyboardX + 8 + Double.random(in: 0...30),
                y: PetDirector.deskY - 12,
                vx: Double.random(in: -0.14...0.14),
                vy: -0.48,
                life: 24,
                maxLife: 24,
                hex: Bool.random() ? "#60a5fa" : "#f59e0b"
            ))
        }

        for i in stride(from: particles.count - 1, through: 0, by: -1) {
            particles[i].x += particles[i].vx
            particles[i].y += particles[i].vy
            if particles[i].kind == .waterDrop {
                particles[i].vy += 0.05
            }
            particles[i].life -= 1
            if particles[i].life <= 0 {
                particles.remove(at: i)
            }
        }
    }

    // MARK: - 1. Warm One-Point Perspective Cozy Room Architecture (Cached Static Layer + Live Alert Strip)

    private func drawCozyRoomArchitecture(
        theme: ThemePalette,
        archKey: String,
        tick: Int,
        b: SceneBlendState,
        accentRGB: (Double, Double, Double)
    ) {
        if cachedArchKey != archKey || cachedArchBuf == nil {
            let staticBuf = cachedArchBuf ?? PixelBuffer(width: Self.width, height: Self.height)
            renderStaticRoomArchitecture(into: staticBuf, theme: theme)
            cachedArchBuf = staticBuf
            cachedArchKey = archKey
        }
        if let staticBuf = cachedArchBuf {
            buf.copyFrom(staticBuf)
        }

        // Subtle warm ambient wall accent strip only when alert is active (never cold neon in idle!)
        if b.alert > 0.2 {
            let pulse = 0.5 + 0.5 * sin(Double(tick) * 0.4)
            buf.blendRect(28, 121, 264, 1, r: UInt8(clamping: Int(accentRGB.0)), g: UInt8(clamping: Int(accentRGB.1)), b: UInt8(clamping: Int(accentRGB.2)), alpha: 0.45 * b.alert * pulse)
        }
    }

    private func renderStaticRoomArchitecture(into target: PixelBuffer, theme: ThemePalette) {
        let leftX = 28
        let rightX = 292
        let ceilY = 12
        let floorY = 122

        // Ceiling plane
        target.fillRect(0, 0, Self.width, ceilY, hex: theme.ceiling)
        target.fillRect(leftX, ceilY - 2, rightX - leftX, 2, hex: theme.ceilingTrim)

        // Back wall (x: 28..292, y: 12..122)
        target.fillRect(leftX, ceilY, rightX - leftX, floorY - ceilY, hex: theme.wallMain)

        // Theme-specific architectural wall texture
        if theme.isMatcha {
            // Shoji cedar lattice grid
            for sx in stride(from: leftX + 20, to: rightX, by: 24) {
                target.fillRect(sx, ceilY, 2, floorY - ceilY, hex: theme.wallWainscot)
            }
            for sy in stride(from: ceilY + 20, to: floorY, by: 20) {
                target.fillRect(leftX, sy, rightX - leftX, 1, hex: theme.wallWainscot)
            }
        } else if theme.isBrick {
            // Warm terracotta loft brick courses
            for (rowIdx, by) in stride(from: ceilY + 4, to: floorY - 20, by: 8).enumerated() {
                target.blendRect(leftX, by, rightX - leftX, 1, hex: theme.wallWainscot, alpha: 0.45)
                let offset = (rowIdx % 2) * 8
                for bx in stride(from: leftX + offset, to: rightX, by: 16) {
                    target.blendRect(bx, by, 1, 8, hex: theme.wallWainscot, alpha: 0.42)
                    if (bx + rowIdx * 7) % 5 == 0 {
                        target.blendRect(bx + 1, by + 1, 14, 6, hex: theme.wallAccent, alpha: 0.45)
                    }
                }
            }
        } else {
            // Subtle warm vertical wood/linen paneling + wainscot rail
            for wx in stride(from: leftX + 16, to: rightX, by: 24) {
                target.blendRect(wx, ceilY, 1, floorY - ceilY, hex: theme.wallAccent, alpha: 0.65)
            }
            target.fillRect(leftX, 88, rightX - leftX, 34, hex: theme.wallWainscot)
            target.fillRect(leftX, 87, rightX - leftX, 2, hex: theme.ceilingTrim)
            for wx in stride(from: leftX + 12, to: rightX, by: 18) {
                target.blendRect(wx, 89, 1, 33, hex: theme.woodDark, alpha: 0.16)
            }
        }

        // Gentle ceiling cove shadow
        target.blendRect(leftX, ceilY, rightX - leftX, 5, hex: "#1c120d", alpha: 0.14)

        // Angled Left & Right Side Walls (One-Point Perspective!)
        var x = 0
        while x < leftX {
            let t = Double(x) / Double(leftX)
            let topY = Int(round(t * Double(ceilY)))
            let botY = Int(round(135.0 - t * Double(135 - floorY)))
            let spanH = botY - topY > 1 ? botY - topY : 1
            target.fillRect(x, topY, 1, spanH, hex: theme.sideWall)
            if x == 14 { target.blendRect(x, topY, 1, spanH, hex: theme.woodDark, alpha: 0.14) }
            x &+= 1
        }
        x = rightX
        while x < Self.width {
            let t = Double(x - rightX) / Double(Self.width - 1 - rightX)
            let topY = Int(round(Double(ceilY) * (1.0 - t)))
            let botY = Int(round(Double(floorY) + t * Double(135 - floorY)))
            let spanH = botY - topY > 1 ? botY - topY : 1
            target.fillRect(x, topY, 1, spanH, hex: theme.sideWall)
            if x == 306 { target.blendRect(x, topY, 1, spanH, hex: theme.woodDark, alpha: 0.14) }
            x &+= 1
        }

        // Crisp room corner shadows & diagonal ceiling bevels
        target.blendRect(leftX - 1, ceilY, 2, floorY - ceilY, hex: "#21150f", alpha: 0.35)
        target.blendRect(rightX, ceilY, 2, floorY - ceilY, hex: "#21150f", alpha: 0.35)
        drawPixelLine(into: target, x0: 0, y0: 0, x1: leftX, y1: ceilY, hex: theme.ceilingTrim)
        drawPixelLine(into: target, x0: Self.width - 1, y0: 0, x1: rightX, y1: ceilY, hex: theme.ceilingTrim)

        // Warm Honey-Oak / Tatami / Walnut Perspective Floor (y: 122..180)
        target.fillRect(0, floorY, Self.width, 18, hex: theme.floorBase)
        target.fillRect(0, 140, Self.width, 18, hex: theme.floorMid)
        target.fillRect(0, 158, Self.width, 22, hex: theme.floorFront)

        // Re-mask lower left/right angled wall corners over floor
        x = 0
        while x < leftX {
            let t = Double(x) / Double(leftX)
            let botY = Int(round(135.0 - t * Double(135 - floorY)))
            if botY > floorY {
                target.fillRect(x, floorY, 1, botY - floorY, hex: theme.sideWall)
            }
            x &+= 1
        }
        x = rightX
        while x < Self.width {
            let t = Double(x - rightX) / Double(Self.width - 1 - rightX)
            let botY = Int(round(Double(floorY) + t * Double(135 - floorY)))
            if botY > floorY {
                target.fillRect(x, floorY, 1, botY - floorY, hex: theme.sideWall)
            }
            x &+= 1
        }

        // Foreshortened horizontal wood/tatami seams
        let seamYs = [127, 134, 143, 154, 167]
        for sy in seamYs {
            let lb = sy < 135 ? Int(round(Double(135 - sy) * Double(leftX) / 13.0)) : 0
            let rb = sy < 135 ? (Self.width - 1 - lb) : (Self.width - 1)
            target.blendRect(lb, sy, max(1, rb - lb), 1, hex: theme.floorSeam, alpha: theme.isMatcha ? 0.65 : 0.42)
        }
        // Perspective converging floor plank lines
        let vpX = 160.0, vpY = 58.0
        for bx in stride(from: 40, through: 280, by: 40) {
            let scale = Double(Self.height - Int(vpY)) / Double(floorY - Int(vpY))
            let botX = Int(round(vpX + (Double(bx) - vpX) * scale))
            drawPixelLine(into: target, x0: bx, y0: floorY, x1: botX, y1: Self.height - 1, hex: theme.floorSeam, alpha: theme.isMatcha ? 0.55 : 0.36)
        }

        // Warm wooden baseboard along back wall + left/right diagonals
        target.fillRect(leftX, floorY - 4, rightX - leftX, 4, hex: theme.baseboard)
        target.fillRect(leftX, floorY - 4, rightX - leftX, 1, hex: theme.woodEdge)
        var dyOff = -3
        while dyOff <= 0 {
            drawPixelLine(into: target, x0: 0, y0: 135 + dyOff, x1: leftX, y1: floorY + dyOff, hex: theme.baseboard)
            drawPixelLine(into: target, x0: rightX, y0: floorY + dyOff, x1: Self.width - 1, y1: 135 + dyOff, hex: theme.baseboard)
            dyOff &+= 1
        }

        // Cozy 2.5D Trapezoid Woven Rug beneath Desk (x: 78..244, y: 136..168)
        fillTrapezoid(into: target, topY: 136, botY: 168, topLeftX: 86, topRightX: 238, botLeftX: 70, botRightX: 254, hex: "#261812", alpha: 0.28)
        fillTrapezoid(into: target, topY: 137, botY: 167, topLeftX: 88, topRightX: 236, botLeftX: 72, botRightX: 252, hex: theme.rugBorder)
        fillTrapezoid(into: target, topY: 139, botY: 165, topLeftX: 93, topRightX: 231, botLeftX: 78, botRightX: 246, hex: theme.rugFill)
        // Geometric woven stripe motif + side fringe tassels
        for ry in stride(from: 141, through: 163, by: 5) {
            let t = Double(ry - 139) / 26.0
            let lx = Int(round(94.0 + (79.0 - 94.0) * t))
            let rx = Int(round(230.0 + (245.0 - 230.0) * t))
            target.blendRect(lx + 2, ry, max(1, rx - lx - 4), 1, hex: theme.rugPattern, alpha: 0.55)
            target.blendRect(lx + 6, ry + 1, max(1, rx - lx - 12), 1, hex: theme.rugBorder, alpha: 0.35)
        }
        for ry in stride(from: 139, through: 165, by: 3) {
            let t = Double(ry - 136) / 32.0
            let lx = Int(round(86.0 + (70.0 - 86.0) * t))
            let rx = Int(round(238.0 + (254.0 - 238.0) * t))
            target.fillRect(lx - 2, ry, 2, 1, hex: theme.rugPattern)
            target.fillRect(rx, ry, 2, 1, hex: theme.rugPattern)
        }

        // Soft floor ambient occlusion under desk, bookshelf & coffee bar
        fillTrapezoid(into: target, topY: 137, botY: 151, topLeftX: 88, topRightX: 236, botLeftX: 82, botRightX: 242, hex: "#1c1009", alpha: 0.24)
        target.blendRect(16, 138, 60, 5, hex: "#1c1009", alpha: 0.30)
        target.blendRect(246, 144, 60, 5, hex: "#1c1009", alpha: 0.30)
    }

    // MARK: - 2. Deep Recessed Scenic Window (Sky, Weather, Blinds, Cushioned Windowsill)

    private func drawScenicWindow(theme: ThemePalette, sky: RoomSkyMode, weather: RoomWeather, tick: Int) {
        let wx = 114, wy = 18, ww = 102, wh = 56 // Aligned cleanly with hitTestProp .window (112...218, 18...76)

        // Frame wall drop shadow
        buf.blendRect(wx - 2, wy + 2, ww + 6, wh + 6, hex: "#1c120b", alpha: 0.26)
        // Outer warm wood frame
        buf.fillRect(wx - 3, wy - 3, ww + 6, wh + 6, hex: theme.woodDark)
        buf.fillRect(wx - 2, wy - 2, ww + 4, wh + 4, hex: theme.woodTop)
        // 3px inner shadowed depth reveal
        buf.fillRect(wx, wy, ww, 3, hex: theme.woodDark)
        buf.fillRect(wx, wy, 3, wh, hex: theme.woodFront)

        let sx = wx + 3, sy = wy + 3, sw = ww - 5, sh = wh - 5

        // Sky gradient based on resolved local time / manual sky mode (or deep-space starfield for .orbitalDeck!)
        if theme.isOrbital {
            // Deep-space panoramic viewport with curved corner trim, soft nebula, ringed planet & drifting stars
            buf.fillRect(sx, sy, sw, sh, hex: "#080c18")
            buf.fillRect(sx, sy + sh / 2, sw, sh / 2, hex: "#0d1326")
            buf.drawRadialGlow(cx: Double(sx + 26), cy: Double(sy + 20), radius: 22, r: 99, g: 102, b: 241, maxAlpha: 0.22)
            buf.drawRadialGlow(cx: Double(sx + sw - 24), cy: Double(sy + 26), radius: 20, r: 245, g: 158, b: 11, maxAlpha: 0.16)
            // Ringed golden-amber planet
            let px = sx + sw - 28, py = sy + 16
            buf.fillRect(px - 6, py - 6, 12, 12, hex: "#d97742")
            buf.fillRect(px - 5, py - 5, 8, 5, hex: "#f59e0b")
            buf.fillRect(px - 4, py - 4, 4, 2, hex: "#fde68a")
            buf.blendRect(px - 11, py - 1, 22, 2, hex: "#fef3c7", alpha: 0.72)
            // Twinkling multi-depth stars
            let tw = (tick / 12) % 2 == 0
            let orbitalStars: [(Int, Int)] = [
                (8, 6), (20, 14), (34, 8), (48, 20), (14, 30), (30, 38),
                (56, 10), (74, 34), (86, 8), (44, 42), (62, 28), (18, 44)
            ]
            for (i, (stx, sty)) in orbitalStars.enumerated() {
                if stx < sw && sty < sh {
                    let bright = ((i % 2 == 0) == tw)
                    buf.fillRect(sx + stx, sy + sty, i % 4 == 0 ? 2 : 1, 1, hex: bright ? "#fffbeb" : "#94a3b8")
                }
            }
            // Curved orbital viewport corner bevels + warm-white cabin light rim
            buf.fillRect(sx, sy, 4, 4, hex: theme.woodFront)
            buf.fillRect(sx + sw - 4, sy, 4, 4, hex: theme.woodFront)
            buf.fillRect(sx, sy + sh - 3, sw, 1, hex: "#fef3c7")
        } else {
            let (skyTop, skyMid, skyBot): (String, String, String) = switch sky {
            case .morning: ("#6ba8d6", "#a8d2e8", "#f7d5b0")
            case .afternoon, .auto: ("#4d8ec9", "#7db5e0", "#cbe4f5")
            case .sunset: ("#3d2c5e", "#b5525c", "#f5a352")
            case .night: ("#0c1229", "#172042", "#27335c")
            }
            let b1 = sh / 3
            buf.fillRect(sx, sy, sw, b1, hex: skyTop)
            buf.fillRect(sx, sy + b1, sw, b1, hex: skyMid)
            buf.fillRect(sx, sy + b1 * 2, sw, sh - b1 * 2, hex: skyBot)

            // Celestial objects & clouds
            if sky == .night {
                buf.drawRadialGlow(cx: Double(sx + sw - 18), cy: Double(sy + 11), radius: 14, r: 254, g: 243, b: 199, maxAlpha: 0.25)
                buf.fillRect(sx + sw - 21, sy + 7, 7, 7, hex: "#fef3c7")
                buf.fillRect(sx + sw - 19, sy + 7, 5, 5, hex: skyTop)
                let tw = (tick / 14) % 2 == 0
                let stars: [(Int, Int)] = [(10, 7), (26, 12), (42, 6), (56, 14), (70, 8), (18, 19)]
                for (i, (stx, sty)) in stars.enumerated() {
                    let col = ((i % 2 == 0) == tw) ? "#fffbeb" : "#94a3b8"
                    buf.fillRect(sx + stx, sy + sty, 1, 1, hex: col)
                }
            } else {
                if sky == .sunset {
                    buf.drawRadialGlow(cx: Double(sx + sw / 2), cy: Double(sy + sh - 16), radius: 22, r: 253, g: 186, b: 116, maxAlpha: 0.35)
                    buf.fillRect(sx + sw / 2 - 5, sy + sh - 21, 10, 9, hex: "#fde68a")
                }
                let cloudCol = sky == .sunset ? "#fed7aa" : "#fffbf5"
                let c1 = sx + ((tick / 12) % max(1, sw - 20))
                buf.blendRect(c1, sy + 9, 16, 4, hex: cloudCol, alpha: 0.72)
                buf.blendRect(c1 + 3, sy + 6, 9, 3, hex: "#ffffff", alpha: 0.80)
                let c2 = sx + (((tick / 18) + 46) % max(1, sw - 16))
                buf.blendRect(c2, sy + 16, 13, 3, hex: cloudCol, alpha: 0.55)
            }

            // Cozy Distant Town Rooftops & Warm Tree Silhouettes
            let hillCol = sky == .night ? "#161d36" : (sky == .sunset ? "#5c3648" : "#5e856d")
            let houseCol = sky == .night ? "#10162b" : (sky == .sunset ? "#3d2333" : "#4a5d54")
            let rooftops: [(Int, Int, Int)] = [(0, 14, 18), (16, 18, 20), (38, 12, 16), (56, 20, 22), (76, 15, 22)]
            for (i, (rx, rh, rw)) in rooftops.enumerated() {
                let ry = sy + sh - rh
                buf.fillRect(sx + rx, ry, min(rw, sw - rx), rh, hex: i % 2 == 0 ? houseCol : hillCol)
                if sky == .night || sky == .sunset {
                    for wyy in stride(from: ry + 4, to: sy + sh - 4, by: 5) {
                        for wxx in stride(from: sx + rx + 3, to: sx + min(sw - 3, rx + rw - 3), by: 5) {
                            if (wxx + wyy + i) % 3 != 0 {
                                buf.fillRect(wxx, wyy, 2, 2, hex: "#fde68a")
                            }
                        }
                    }
                }
            }
        }

        // Dynamic Weather Particles inside Window (Clear / Rain / Snow)
        switch weather {
        case .clear:
            break
        case .rain:
            // Translucent cool overlay + animated diagonal pixel rain streaks
            buf.blendRect(sx, sy, sw, sh, hex: "#1e293b", alpha: 0.22)
            for i in 0..<24 {
                let rx = sx + ((i * 19 + tick * 2) % sw)
                let ry = sy + ((i * 13 + tick * 4) % sh)
                drawPixelLine(x0: rx, y0: ry, x1: max(sx, rx - 2), y1: min(sy + sh - 1, ry + 4), hex: "#bae6fd", alpha: 0.62)
            }
        case .snow:
            buf.blendRect(sx, sy, sw, sh, hex: "#e2e8f0", alpha: 0.12)
            for i in 0..<26 {
                let drift = Int(round(sin(Double(tick) * 0.08 + Double(i)) * 3.0))
                let fx = sx + ((i * 17 + drift + sw) % sw)
                let fy = sy + ((i * 11 + tick) % sh)
                let sz = (i % 4 == 0) ? 2 : 1
                buf.blendRect(fx, fy, sz, sz, hex: "#ffffff", alpha: 0.85)
            }
            // Cozy snow dusting on outer ledge
            buf.fillRect(sx, sy + sh - 2, sw, 2, hex: "#f1f5f9")
        }

        // Window wood mullions + subtle sunlit diagonal glass reflection
        buf.fillRect(wx + ww / 2 - 1, wy + 2, 2, wh - 4, hex: theme.woodFront)
        buf.fillRect(wx + 2, wy + 28, ww - 4, 2, hex: theme.woodFront)
        drawPixelLine(x0: sx + 5, y0: sy + 18, x1: sx + 20, y1: sy + 3, hex: "#ffffff", alpha: 0.14)

        // Smoothly Animated Warm Wood Venetian Blinds (blindsClosed)
        if blindsProgress > 0.02 {
            let blindH = Int(round(Double(sh) * blindsProgress))
            for by in stride(from: sy, to: sy + blindH, by: 4) {
                buf.fillRect(sx, by, sw, 2, hex: theme.woodEdge)
                buf.fillRect(sx, by + 2, sw, 1, hex: theme.woodFront)
                // Warm golden light filtering between wooden slats!
                buf.blendRect(sx, by + 3, sw, 1, hex: sky == .night ? "#fde68a" : "#fffbeb", alpha: 0.18)
            }
            // Pull cord on right side
            buf.fillRect(sx + sw - 5, sy + blindH, 1, min(12, sh - blindH), hex: theme.cushionMain)
        }

        // Protruding 2.5D Wooden Windowsill + Plush Striped Cushion Seat (windowsill anchor 165, 76)
        buf.fillRect(wx - 4, wy + wh, ww + 8, 3, hex: theme.woodEdge)
        buf.fillRect(wx - 4, wy + wh + 3, ww + 8, 2, hex: theme.woodDark)
        buf.blendRect(wx - 3, wy + wh + 5, ww + 6, 2, hex: "#1c120b", alpha: 0.30)

        // Cozy windowsill seat cushion (x: 128..202, y: 72..76)
        buf.fillRect(128, 72, 74, 5, hex: "#231a1f")
        buf.fillRect(129, 73, 72, 3, hex: theme.cushionMain)
        for stripeX in stride(from: 136, to: 196, by: 12) {
            buf.fillRect(stripeX, 73, 3, 3, hex: theme.cushionTrim)
        }
    }

    // MARK: - 3. Wall Frame Slot (Warm Duty Officer Portrait + Pinned Badges OR Botanical Monstera Painting)

    private func drawDutyBadgeFrame(
        theme: ThemePalette,
        roomState: RoomInteractiveState,
        pinnedBadgeIds: [String],
        b: SceneBlendState,
        tick: Int
    ) {
        let wallDecor = roomState.decorItem(for: .wallFrame).id
        let fx = 222, fy = 18

        if wallDecor == "decor_botanical_frame" {
            // Single-source-of-truth Nordic Monstera gallery frame from ShopPixelRenderer!
            ShopPixelRenderer.drawDecorSprite(
                itemId: "decor_botanical_frame",
                into: buf,
                originX: 217,
                originY: 18,
                tick: tick,
                isActive: true
            )
        } else {
            // Default: Clean Duty Officer Portrait frame (no pinned-badge bar occluding the pet's chin!)
            buf.blendRect(fx, fy + 1, 37, 40, hex: "#1c120b", alpha: 0.25)
            buf.fillRect(fx + 16, fy - 4, 2, 2, hex: theme.lampBrass)
            buf.fillRect(fx + 13, fy - 2, 8, 1, hex: theme.woodFront)
            buf.fillRect(fx - 2, fy - 2, 38, 40, hex: theme.woodDark)
            buf.fillRect(fx - 1, fy - 1, 36, 38, hex: theme.woodEdge)
            buf.fillRect(fx, fy, 34, 36, hex: "#faf4ea")
            if let badge = badgeBuffer {
                buf.blit(from: badge, destX: fx + 1, destY: fy + 1)
            }
            buf.fillRect(fx + 6, fy + 33, 22, 2, hex: theme.lampBrass)
            if b.offline < 0.5 { buf.fillRect(fx + 30, fy + 33, 2, 2, hex: "#34c759") }
        }

        // Standalone Walnut & Velvet Pixel Badge Showcase Wall right beside the portrait frame!
        // Matches RoomPropKind.badgeWall (262, 16, 52, 40) with 3 crisp 14×24 medal slots + 20 unique emblems.
        drawBadgeWallShowcase(theme: theme, pinnedBadgeIds: pinnedBadgeIds, tick: tick)
    }

    private func drawBadgeWallShowcase(
        theme: ThemePalette,
        pinnedBadgeIds: [String],
        tick: Int
    ) {
        let wx = 262
        let wy = 16
        let ww = 52
        let wh = 40

        // Soft wall drop shadow
        buf.blendRect(wx + 1, wy + 2, ww, wh, hex: "#1c120b", alpha: 0.28)

        // Brass hanging nail + cord above center
        buf.fillRect(wx + ww / 2 - 1, wy - 4, 2, 2, hex: theme.lampBrass)
        buf.fillRect(wx + ww / 2 - 6, wy - 2, 12, 1, hex: theme.woodFront)
        buf.fillRect(wx + ww / 2 - 3, wy - 3, 6, 1, hex: theme.woodFront)

        // Walnut mitered showcase outer frame (52×40)
        buf.fillRect(wx, wy, ww, wh, hex: "#2b2026")
        buf.fillRect(wx + 1, wy + 1, ww - 2, wh - 2, hex: theme.woodFront)
        buf.fillRect(wx + 1, wy + 1, ww - 2, 2, hex: theme.woodEdge)
        buf.fillRect(wx + 1, wy + wh - 3, ww - 2, 2, hex: theme.woodDark)

        // Miniature engraved golden-brass header plaque
        buf.fillRect(wx + 15, wy + 2, 22, 4, hex: "#452917")
        buf.fillRect(wx + 16, wy + 3, 20, 2, hex: "#eab308")
        buf.fillRect(wx + 17, wy + 3, 18, 1, hex: "#fef08a")
        buf.fillRect(wx + 19, wy + 4, 3, 1, hex: "#92400e")
        buf.fillRect(wx + 24, wy + 4, 4, 1, hex: "#92400e")
        buf.fillRect(wx + 30, wy + 4, 3, 1, hex: "#92400e")

        // Plush deep-burgundy / dark-emerald velvet pinboard interior (46×30)
        let velvetMain = theme.isMatcha ? "#1d382c" : "#3d1c26"
        let velvetShade = theme.isMatcha ? "#142920" : "#2b1119"
        let velvetDeep = theme.isMatcha ? "#0e1d16" : "#1f0b12"
        buf.fillRect(wx + 3, wy + 7, ww - 6, wh - 10, hex: velvetMain)
        buf.fillRect(wx + 3, wy + 7, ww - 6, 2, hex: velvetDeep)
        buf.strokeRect(wx + 3, wy + 7, ww - 6, wh - 10, hex: "#6e482c", alpha: 0.55)

        // 3 spacious horizontal velvet medal niches (14×24 each, 1px gap!)
        let shown = Array(pinnedBadgeIds.prefix(3))
        let slotXs = [wx + 4, wx + 19, wx + 34]
        let slotY = wy + 10

        for idx in 0..<3 {
            let sx = slotXs[idx]
            let sy = slotY
            // Recessed dark velvet socket (14×24)
            buf.fillRect(sx, sy, 14, 24, hex: velvetDeep)
            buf.fillRect(sx + 1, sy + 1, 12, 22, hex: velvetShade)
            // Warm brass lower gallery shelf edge
            buf.fillRect(sx + 1, sy + 22, 12, 1, hex: "#7c5434")

            if idx < shown.count, let badge = PawBadgeDefinition.badge(id: shown[idx]) {
                let (ribCol, ribHi, rimCol, rimHi, rimDark): (String, String, String, String, String) = switch badge.tier {
                case .bronze: ("#b45309", "#f59e0b", "#c87d44", "#f5c28e", "#874a1e")
                case .silver: ("#0284c7", "#38bdf8", "#cbd5e1", "#ffffff", "#64748b")
                case .gold: ("#dc2626", "#f87171", "#f59e0b", "#fef08a", "#b45309")
                case .legend: ("#7c3aed", "#c084fc", "#facc15", "#ffffff", "#b45309")
                }

                // Subtle flat V-shaped top ribbon (NOT a tall perfume-bottle cap!)
                buf.fillRect(sx + 3, sy + 1, 8, 2, hex: ribCol)
                buf.fillRect(sx + 5, sy + 1, 4, 2, hex: ribHi)
                buf.fillRect(sx + 5, sy + 3, 4, 1, hex: ribCol)
                if badge.tier == .legend {
                    // Miniature crown tips perched on legend ribbon
                    buf.fillRect(sx + 4, sy + 1, 1, 1, hex: "#fef08a")
                    buf.fillRect(sx + 7, sy + 1, 1, 1, hex: "#fef08a")
                    buf.fillRect(sx + 9, sy + 1, 1, 1, hex: "#fef08a")
                }

                // Chamfered Octagonal 12×12 Pixel Medallion Frame (no boxy corners!)
                // Outer 1px chamfered outline
                buf.fillRect(sx + 3, sy + 4, 8, 12, hex: "#140b0e")
                buf.fillRect(sx + 1, sy + 6, 12, 8, hex: "#140b0e")
                buf.fillRect(sx + 2, sy + 5, 10, 10, hex: "#140b0e")
                // Tier metallic bezel ring
                buf.fillRect(sx + 3, sy + 5, 8, 10, hex: rimCol)
                buf.fillRect(sx + 2, sy + 6, 10, 8, hex: rimCol)
                buf.fillRect(sx + 3, sy + 5, 8, 1, hex: rimHi)
                buf.fillRect(sx + 3, sy + 14, 8, 1, hex: rimDark)
                // High-contrast deep jewel inner well (8×8 at ex = sx + 3, ey = sy + 6)
                buf.fillRect(sx + 3, sy + 6, 8, 8, hex: "#1c1318")

                // Hand-crafted recognizable 8×8 pixel emblem for ALL 20 badges!
                drawMiniWallBadgeEmblem(id: badge.id, ex: sx + 3, ey: sy + 6)

                // Subtle alternating starlight glint on bezel corner
                let twinkle = ((tick / 14 + idx) % 3 == 0)
                if twinkle {
                    buf.fillRect(sx + 2, sy + 5, 1, 1, hex: "#ffffff")
                }

                // Miniature engraved brass nameplate beneath medal
                buf.fillRect(sx + 3, sy + 18, 8, 2, hex: "#d9a441")
                buf.fillRect(sx + 4, sy + 18, 6, 1, hex: "#fef08a")
            } else {
                // Empty waiting slot: recessed velvet + antique brass pin + subtle dotted socket
                buf.fillRect(sx + 6, sy + 6, 2, 2, hex: "#b48238")
                buf.fillRect(sx + 6, sy + 6, 1, 1, hex: "#fef08a")
                buf.strokeRect(sx + 3, sy + 10, 8, 8, hex: velvetMain, alpha: 0.9)
                buf.fillRect(sx + 6, sy + 13, 2, 2, hex: velvetMain)
            }
        }
    }

    /// Draws high-contrast `8×8` pixel emblems inside each wall-mounted medallion (`ex..ex+7, ey..ey+7`)
    /// so every single one of the 20 badges is unmistakably recognizable right on the cozy room wall!
    private func drawMiniWallBadgeEmblem(id: String, ex: Int, ey: Int) {
        switch id {
        case "first_pet":
            // Bright warm-gold pixel paw print (3 separated toe dots + plump pad)
            buf.fillRect(ex + 1, ey + 2, 1, 2, hex: "#fbbf24")
            buf.fillRect(ex + 3, ey + 1, 2, 2, hex: "#fef08a")
            buf.fillRect(ex + 6, ey + 2, 1, 2, hex: "#fbbf24")
            buf.fillRect(ex + 2, ey + 4, 4, 3, hex: "#f59e0b")
            buf.fillRect(ex + 3, ey + 4, 2, 2, hex: "#fef08a")

        case "pet_lover_20":
            // Bright ruby-pink pixel heart + white catchlight
            buf.fillRect(ex + 1, ey + 1, 2, 2, hex: "#fb7185")
            buf.fillRect(ex + 5, ey + 1, 2, 2, hex: "#fb7185")
            buf.fillRect(ex + 1, ey + 2, 6, 3, hex: "#f43f5e")
            buf.fillRect(ex + 2, ey + 5, 4, 1, hex: "#f43f5e")
            buf.fillRect(ex + 3, ey + 6, 2, 1, hex: "#e11d48")
            buf.fillRect(ex + 2, ey + 2, 1, 1, hex: "#ffffff")

        case "first_coffee":
            // Crisp white ceramic hot coffee cup + handle + steam wisp
            buf.fillRect(ex + 2, ey + 0, 1, 2, hex: "#e2e8f0")
            buf.fillRect(ex + 4, ey + 1, 1, 1, hex: "#ffffff")
            buf.fillRect(ex + 1, ey + 3, 5, 4, hex: "#faf5eb")
            buf.fillRect(ex + 2, ey + 3, 3, 1, hex: "#92400e")
            buf.fillRect(ex + 1, ey + 5, 5, 1, hex: "#d97706")
            buf.fillRect(ex + 6, ey + 4, 1, 2, hex: "#faf5eb")

        case "caffeine_10":
            // Tall layered caramel iced latte + orange straw
            buf.fillRect(ex + 5, ey + 0, 1, 3, hex: "#f97316")
            buf.fillRect(ex + 2, ey + 2, 4, 1, hex: "#fffbeb") // Foam
            buf.fillRect(ex + 2, ey + 3, 4, 2, hex: "#d97706") // Espresso
            buf.fillRect(ex + 2, ey + 5, 4, 1, hex: "#fde68a") // Milk
            buf.fillRect(ex + 2, ey + 6, 4, 1, hex: "#92400e")

        case "ball_hunter_5":
            // Striped coral-orange round yarn ball + loose thread
            buf.fillRect(ex + 2, ey + 1, 4, 6, hex: "#f97316")
            buf.fillRect(ex + 1, ey + 2, 6, 4, hex: "#f97316")
            buf.fillRect(ex + 2, ey + 2, 4, 1, hex: "#fed7aa")
            buf.fillRect(ex + 2, ey + 4, 4, 1, hex: "#c2410c")
            buf.fillRect(ex + 5, ey + 6, 3, 1, hex: "#fed7aa")

        case "ball_master_25":
            // Blazing fiery orange-gold comet flame
            buf.fillRect(ex + 3, ey + 0, 2, 2, hex: "#ef4444")
            buf.fillRect(ex + 2, ey + 2, 4, 2, hex: "#ef4444")
            buf.fillRect(ex + 1, ey + 4, 6, 3, hex: "#f59e0b")
            buf.fillRect(ex + 2, ey + 3, 4, 3, hex: "#facc15")
            buf.fillRect(ex + 3, ey + 4, 2, 2, hex: "#ffffff")

        case "green_thumb_3":
            // Glossy sky-blue water drop + white sparkle
            buf.fillRect(ex + 3, ey + 1, 2, 2, hex: "#38bdf8")
            buf.fillRect(ex + 2, ey + 3, 4, 2, hex: "#38bdf8")
            buf.fillRect(ex + 1, ey + 4, 6, 3, hex: "#0ea5e9")
            buf.fillRect(ex + 2, ey + 4, 2, 2, hex: "#bae6fd")
            buf.fillRect(ex + 2, ey + 4, 1, 1, hex: "#ffffff")

        case "botanist_12":
            // Blooming pink pixel flower + green stem & leaves
            buf.fillRect(ex + 3, ey + 4, 2, 3, hex: "#22c55e")
            buf.fillRect(ex + 1, ey + 5, 2, 2, hex: "#4ade80")
            buf.fillRect(ex + 5, ey + 5, 2, 2, hex: "#4ade80")
            buf.fillRect(ex + 2, ey + 1, 4, 3, hex: "#f472b6")
            buf.fillRect(ex + 3, ey + 2, 2, 1, hex: "#fef08a")

        case "random_encounter_3":
            // Bright gold-white 4-point sparkle star + mini glint
            buf.fillRect(ex + 3, ey + 1, 2, 6, hex: "#fde047")
            buf.fillRect(ex + 1, ey + 3, 6, 2, hex: "#fde047")
            buf.fillRect(ex + 3, ey + 3, 2, 2, hex: "#ffffff")
            buf.fillRect(ex + 6, ey + 1, 1, 1, hex: "#c084fc")

        case "random_encounter_15":
            // Purple-gold diagonal shooting comet star
            buf.fillRect(ex + 1, ey + 5, 2, 2, hex: "#a855f7")
            buf.fillRect(ex + 2, ey + 4, 2, 2, hex: "#c084fc")
            buf.fillRect(ex + 4, ey + 1, 2, 5, hex: "#fde047")
            buf.fillRect(ex + 2, ey + 2, 5, 2, hex: "#fde047")
            buf.fillRect(ex + 4, ey + 2, 2, 2, hex: "#ffffff")

        case "companion_1h":
            // Crisp white round clock dial + hands
            buf.fillRect(ex + 2, ey + 1, 4, 6, hex: "#60a5fa")
            buf.fillRect(ex + 1, ey + 2, 6, 4, hex: "#60a5fa")
            buf.fillRect(ex + 2, ey + 2, 4, 4, hex: "#ffffff")
            buf.fillRect(ex + 3, ey + 2, 1, 3, hex: "#1e293b")
            buf.fillRect(ex + 4, ey + 4, 2, 1, hex: "#ef4444")

        case "companion_10h":
            // Golden pixel hourglass with glowing cyan sand
            buf.fillRect(ex + 1, ey + 1, 6, 1, hex: "#facc15")
            buf.fillRect(ex + 1, ey + 6, 6, 1, hex: "#facc15")
            buf.fillRect(ex + 2, ey + 2, 4, 2, hex: "#38bdf8")
            buf.fillRect(ex + 3, ey + 3, 2, 2, hex: "#fef08a")
            buf.fillRect(ex + 2, ey + 5, 4, 1, hex: "#38bdf8")

        case "ai_coder_1h":
            // Ultra-legible bright cyan `</>` code brackets
            buf.fillRect(ex + 1, ey + 3, 1, 2, hex: "#38bdf8")
            buf.fillRect(ex + 2, ey + 2, 1, 1, hex: "#38bdf8")
            buf.fillRect(ex + 2, ey + 5, 1, 1, hex: "#38bdf8")
            buf.fillRect(ex + 4, ey + 1, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 3, ey + 3, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 3, ey + 5, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 6, ey + 3, 1, 2, hex: "#38bdf8")
            buf.fillRect(ex + 5, ey + 2, 1, 1, hex: "#38bdf8")
            buf.fillRect(ex + 5, ey + 5, 1, 1, hex: "#38bdf8")

        case "ai_coder_10h":
            // Glowing emerald-green `>_` terminal prompt
            buf.fillRect(ex + 0, ey + 1, 8, 6, hex: "#0284c7")
            buf.fillRect(ex + 1, ey + 2, 6, 4, hex: "#0f172a")
            buf.fillRect(ex + 1, ey + 2, 1, 1, hex: "#4ade80")
            buf.fillRect(ex + 2, ey + 3, 1, 1, hex: "#4ade80")
            buf.fillRect(ex + 1, ey + 4, 1, 1, hex: "#4ade80")
            buf.fillRect(ex + 4, ey + 5, 3, 1, hex: "#fef08a")

        case "llm_whisperer":
            // Golden-pin AI neural silicon chip
            buf.fillRect(ex + 2, ey + 0, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 5, ey + 0, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 2, ey + 6, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 5, ey + 6, 1, 2, hex: "#fef08a")
            buf.fillRect(ex + 0, ey + 2, 2, 1, hex: "#fef08a")
            buf.fillRect(ex + 0, ey + 5, 2, 1, hex: "#fef08a")
            buf.fillRect(ex + 6, ey + 2, 2, 1, hex: "#fef08a")
            buf.fillRect(ex + 6, ey + 5, 2, 1, hex: "#fef08a")
            buf.fillRect(ex + 2, ey + 2, 4, 4, hex: "#f59e0b")
            buf.fillRect(ex + 3, ey + 3, 2, 2, hex: "#38bdf8")

        case "lofi_dj":
            // Vivid emerald-mint beamed eighth music note
            buf.fillRect(ex + 2, ey + 1, 5, 2, hex: "#34d399")
            buf.fillRect(ex + 2, ey + 1, 1, 5, hex: "#34d399")
            buf.fillRect(ex + 6, ey + 1, 1, 5, hex: "#34d399")
            buf.fillRect(ex + 1, ey + 5, 2, 2, hex: "#a7f3d0")
            buf.fillRect(ex + 5, ey + 5, 2, 2, hex: "#a7f3d0")

        case "cool_guardian":
            // Crisp ice-cyan 6-point snowflake
            buf.fillRect(ex + 3, ey + 0, 2, 8, hex: "#67e8f9")
            buf.fillRect(ex + 0, ey + 3, 8, 2, hex: "#67e8f9")
            buf.fillRect(ex + 2, ey + 2, 4, 4, hex: "#06b6d4")
            buf.fillRect(ex + 3, ey + 3, 2, 2, hex: "#ffffff")

        case "thermal_survivor":
            // White glass thermometer with glowing crimson mercury bulb
            buf.fillRect(ex + 3, ey + 0, 2, 5, hex: "#e2e8f0")
            buf.fillRect(ex + 3, ey + 2, 2, 3, hex: "#ef4444")
            buf.fillRect(ex + 2, ey + 4, 4, 3, hex: "#dc2626")
            buf.fillRect(ex + 3, ey + 5, 1, 1, hex: "#fecaca")
            buf.fillRect(ex + 6, ey + 1, 1, 1, hex: "#fde047")
            buf.fillRect(ex + 6, ey + 3, 1, 1, hex: "#f97316")

        case "decor_collector":
            // Warm gold gift crate with bright crimson ribbon bow
            buf.fillRect(ex + 1, ey + 2, 6, 5, hex: "#f59e0b")
            buf.fillRect(ex + 3, ey + 2, 2, 5, hex: "#f43f5e")
            buf.fillRect(ex + 1, ey + 4, 6, 1, hex: "#f43f5e")
            buf.fillRect(ex + 2, ey + 1, 2, 1, hex: "#fda4af")
            buf.fillRect(ex + 4, ey + 1, 2, 1, hex: "#fda4af")

        case "level_15_architect":
            // 3-peaked royal golden pixel crown with ruby gem
            buf.fillRect(ex + 1, ey + 2, 1, 4, hex: "#facc15")
            buf.fillRect(ex + 3, ey + 1, 2, 5, hex: "#fef08a")
            buf.fillRect(ex + 6, ey + 2, 1, 4, hex: "#facc15")
            buf.fillRect(ex + 1, ey + 4, 6, 3, hex: "#f59e0b")
            buf.fillRect(ex + 3, ey + 5, 2, 1, hex: "#ef4444")

        default:
            buf.fillRect(ex + 3, ey + 1, 2, 6, hex: "#fef08a")
            buf.fillRect(ex + 1, ey + 3, 6, 2, hex: "#fef08a")
        }
    }

    // MARK: - 4. Left Warm Wooden Bookshelf + Cat Perch + Vinyl Player + 4-Stage Growable Plant

    private func drawBookshelfAndProps(
        theme: ThemePalette,
        roomState: RoomInteractiveState,
        musicActive: Bool,
        offline: Bool,
        tick: Int
    ) {
        // Warm wooden bookshelf body (x: 16..74, y: 44..140) — ZERO server rack!
        let bx = 16, by = 44, bw = 58, bh = 96

        // 2.5D top shelf cap + right bevel side
        buf.fillRect(bx, by, bw, bh, hex: theme.woodDark)
        buf.fillRect(bx + 1, by + 1, bw - 2, bh - 2, hex: theme.woodFront)
        buf.fillRect(bx + 1, by, bw - 2, 3, hex: theme.woodEdge)
        buf.fillRect(bx + bw - 3, by + 1, 2, bh - 2, hex: theme.woodDark)

        // Recessed shelf cubbies (inner x: 20..67, width 48)
        let cubbyBg = theme.isDarkTheme ? "#1f1612" : "#4a3020"
        // Cubby 1: Colorful Books & Warm Trinkets (y: 49..68, wood shelf at y: 69..71)
        buf.fillRect(bx + 4, by + 5, bw - 10, 20, hex: cubbyBg)
        buf.fillRect(bx + 4, by + 25, bw - 10, 1, hex: theme.woodEdge)
        let books: [(Int, Int, Int, String)] = [
            (6, 5, 14, "#c85a43"), (12, 4, 16, "#e8c488"), (17, 5, 15, "#5b8266"),
            (23, 4, 13, "#4e6d8c"), (28, 5, 16, "#d98945"), (34, 4, 12, "#d4c3aa")
        ]
        for (ox, w, h, col) in books {
            buf.fillRect(bx + ox, by + 25 - h, w, h, hex: col)
            buf.fillRect(bx + ox + 1, by + 25 - h + 2, max(1, w - 2), 1, hex: "#fffbeb")
        }
        // Cute tiny framed postcard on right of cubby 1
        buf.fillRect(bx + 42, by + 13, 9, 12, hex: theme.woodEdge)
        buf.fillRect(bx + 43, by + 14, 7, 10, hex: "#f5e6d0")
        buf.fillRect(bx + 45, by + 17, 3, 3, hex: "#e07a5f")

        // Cubby 2: Replaceable shelfMid Decor (Vinyl / Studio Monitors / Warm Neon Sign) — WYSIWYG from ShopPixelRenderer!
        buf.fillRect(bx + 4, by + 28, bw - 10, 25, hex: cubbyBg)
        buf.fillRect(bx + 4, by + 53, bw - 10, 1, hex: theme.woodEdge)
        let shelfMidId = roomState.decorItem(for: .shelfMid).id
        let midActive = (shelfMidId == "decor_warm_neon_sign") ? !offline : (musicActive && !offline)
        let midOriginY = (shelfMidId == "decor_warm_neon_sign") ? 66 : 62
        if shelfMidId != "decor_warm_neon_sign" {
            buf.blendRect(21, 97, 30, 1, hex: "#1c1009", alpha: 0.34)
        }
        ShopPixelRenderer.drawDecorSprite(
            itemId: shelfMidId,
            into: buf,
            originX: 14,
            originY: midOriginY,
            tick: tick,
            isActive: midActive
        )

        // Cubby 3: Vinyl Record Sleeves & Cozy Woven Basket (y: 100..133, bottom shelf y = 134)
        buf.fillRect(bx + 4, by + 56, bw - 10, 34, hex: cubbyBg)
        buf.fillRect(bx + 4, by + 90, bw - 10, 1, hex: theme.woodEdge)
        // Standing vinyl sleeves
        let sleeveCols = ["#d97736", "#5b8266", "#d4b483", "#8c4a3c", "#475569"]
        for (i, col) in sleeveCols.enumerated() {
            buf.fillRect(bx + 6 + i * 4, by + 68, 3, 22, hex: col)
        }
        // Woven rattan storage basket on right
        buf.fillRect(bx + 30, by + 72, 20, 18, hex: "#9c7044")
        buf.fillRect(bx + 31, by + 73, 18, 16, hex: "#b88a58")
        for wy in stride(from: by + 75, to: by + 88, by: 4) {
            buf.fillRect(bx + 31, wy, 18, 1, hex: "#7d5632")
        }
        buf.fillRect(bx + 37, by + 76, 6, 3, hex: "#54361d")

        // Replaceable shelfTop Decor (`decor_plush_perch` OR `decor_succulent_row`) — WYSIWYG from ShopPixelRenderer!
        let shelfTopId = roomState.decorItem(for: .shelfTop).id
        buf.blendRect(27, 44, 36, 2, hex: "#1c1009", alpha: 0.26)
        ShopPixelRenderer.drawDecorSprite(
            itemId: shelfTopId,
            into: buf,
            originX: 23,
            originY: 10,
            tick: tick,
            isActive: true
        )

        // Growable Potted Plant sitting flush inside Cubby 2 right side at (cx: 60, baseY: 97 — zero overlap with shelfMid!)
        drawGrowablePlant(cx: 60, baseY: 97, stage: roomState.plantStage, potHex: theme.potColor, tick: tick)
    }

    private func drawGrowablePlant(cx: Int, baseY: Int, stage: Int, potHex: String, tick: Int) {
        let sway = (tick / 28) % 2
        // Grounded contact shadow directly on Cubby 2 wooden shelf (baseY = 97)
        buf.blendRect(cx - 6, baseY, 12, 1, hex: "#1c1009", alpha: 0.36)
        // Terracotta / ceramic pot resting flush on shelf (y: 87..96, x: 53..64 inside cubby 20..67!)
        let potDark = PixelBuffer.shadeHex(potHex, factor: -0.22)
        buf.fillRect(cx - 6, baseY - 9, 12, 9, hex: "#231a1f")
        buf.fillRect(cx - 7, baseY - 10, 14, 4, hex: "#231a1f")
        buf.fillRect(cx - 6, baseY - 9, 12, 2, hex: potHex)
        buf.fillRect(cx - 5, baseY - 7, 10, 6, hex: potHex)
        buf.fillRect(cx + 2, baseY - 7, 3, 6, hex: potDark)
        buf.fillRect(cx - 4, baseY - 8, 8, 1, hex: "#4a3222") // Soil

        // Stage 0: Cute fresh sprout
        buf.fillRect(cx - 1, baseY - 14, 2, 5, hex: "#15803d")
        buf.fillRect(cx - 4 + sway, baseY - 15, 4, 3, hex: "#4ade80")
        buf.fillRect(cx + 1 + sway, baseY - 14, 3, 3, hex: "#22c55e")

        // Stage 1+: Lush leafy fronds (fits cleanly inside Cubby 2 y: 72..96!)
        if stage >= 1 {
            buf.fillRect(cx - 7, baseY - 18 + sway, 5, 4, hex: "#16a34a")
            buf.fillRect(cx - 6, baseY - 19 + sway, 3, 2, hex: "#4ade80")
            buf.fillRect(cx + 2, baseY - 19 - sway, 6, 4, hex: "#15803d")
            buf.fillRect(cx + 3, baseY - 20 - sway, 4, 2, hex: "#22c55e")
            buf.fillRect(cx - 3, baseY - 21, 6, 4, hex: "#22c55e")
            buf.fillRect(cx - 2, baseY - 22, 4, 2, hex: "#86efac")
        }

        // Stage 2+: Fuller canopy + coral/pink flower buds
        if stage >= 2 {
            buf.fillRect(cx - 8, baseY - 22 + sway, 4, 3, hex: "#15803d")
            buf.fillRect(cx + 4, baseY - 22 - sway, 4, 3, hex: "#16a34a")
            buf.fillRect(cx - 5, baseY - 23 + sway, 2, 2, hex: "#fb7185")
            buf.fillRect(cx + 3, baseY - 23 - sway, 2, 2, hex: "#fbbf24")
        }

        // Stage 3: Full blooming blossoms + tiny warm sparkle (top y = 72, cleanly below Cubby 1 shelf!)
        if stage >= 3 {
            // Blossom 1 (left coral)
            buf.fillRect(cx - 6, baseY - 23 + sway, 3, 3, hex: "#fda4af")
            buf.fillRect(cx - 5, baseY - 22 + sway, 1, 1, hex: "#fde047")
            // Blossom 2 (center cream-gold)
            buf.fillRect(cx - 2, baseY - 25, 4, 4, hex: "#fffbeb")
            buf.fillRect(cx - 1, baseY - 24, 2, 2, hex: "#f59e0b")
            // Blossom 3 (right peach)
            buf.fillRect(cx + 3, baseY - 23 - sway, 3, 3, hex: "#fdba74")
            buf.fillRect(cx + 4, baseY - 22 - sway, 1, 1, hex: "#fef08a")
            if (tick / 10) % 2 == 0 {
                buf.fillRect(cx + 5, baseY - 25, 1, 1, hex: "#fef08a")
                buf.fillRect(cx - 6, baseY - 25, 1, 1, hex: "#fffbeb")
            }
        }
    }

    // MARK: - 5. Right Hand-Pour Coffee / Matcha Tea Station

    private func drawCoffeeStation(theme: ThemePalette, roomState: RoomInteractiveState, tick: Int) {
        // Sideboard counter (`coffeeStation`: 246...304, 62...112, full cabinet down to floor 146)
        let cx = 248, cy = 88, cw = 54, ch = 58
        buf.fillRect(cx, cy, cw, ch, hex: theme.woodDark)
        buf.fillRect(cx + 1, cy + 1, cw - 2, ch - 2, hex: theme.woodFront)
        // Warm countertop top plane
        buf.fillRect(cx - 2, cy - 3, cw + 4, 5, hex: theme.woodEdge)
        buf.fillRect(cx - 2, cy + 2, cw + 4, 2, hex: theme.woodDark)
        // Cabinet doors + brass handles
        buf.fillRect(cx + 4, cy + 8, 21, 42, hex: theme.woodTop)
        buf.fillRect(cx + 28, cy + 8, 21, 42, hex: theme.woodTop)
        buf.fillRect(cx + 22, cy + 24, 2, 5, hex: theme.lampBrass)
        buf.fillRect(cx + 30, cy + 24, 2, 5, hex: theme.lampBrass)

        let brewing = roomState.coffeeBrewingTicks > 0
        let rightDecorId = roomState.decorItem(for: .rightDesk).id

        // Grounded countertop contact shadow (countertop surface sits flush at y = 85!)
        buf.blendRect(cx + 3, cy - 3, cw - 6, 2, hex: "#1c1009", alpha: 0.28)

        if rightDecorId == "decor_pixel_figure" || rightDecorId == "decor_gold_trophy" {
            // Compact warm ceramic pour-over mug on left edge of counter so clicking to brew stays cohesive!
            let mx = cx + 3
            let my = cy - 11
            buf.fillRect(mx, my, 9, 9, hex: "#2b2026")
            buf.fillRect(mx + 1, my + 1, 7, 7, hex: "#faf3e6")
            buf.fillRect(mx + 1, my + 4, 7, 2, hex: "#d97757")
            buf.fillRect(mx + 2, my + 1, 5, 2, hex: theme.isMatcha ? "#65a30d" : "#6b3e22")
            buf.fillRect(mx + 9, my + 2, 2, 4, hex: "#2b2026")
            buf.fillRect(mx + 9, my + 3, 1, 2, hex: "#faf3e6")
            let steamLift = (tick / 10) % 2
            buf.blendRect(mx + 3, my - 3 - steamLift, 1, 2, hex: "#ffffff", alpha: brewing ? 0.80 : 0.45)
            buf.blendRect(mx + 5, my - 4 - steamLift, 1, 2, hex: "#ffffff", alpha: brewing ? 0.65 : 0.35)

            // Center-right showcase of ShopPixelRenderer's Pixel Astronaut or Gold Trophy!
            let ox = (rightDecorId == "decor_pixel_figure") ? (cx + 15) : (cx + 13)
            ShopPixelRenderer.drawDecorSprite(
                itemId: rightDecorId,
                into: buf,
                originX: ox,
                originY: cy - 37,
                tick: tick,
                isActive: true
            )
        } else {
            // Default `decor_hand_pour`: Exact museum-grade matte gooseneck kettle + V60 dripper + ceramic mug from ShopPixelRenderer!
            ShopPixelRenderer.drawDecorSprite(
                itemId: "decor_hand_pour",
                into: buf,
                originX: cx + 6,
                originY: cy - 37,
                tick: tick,
                isActive: brewing
            )
        }

        if brewing {
            buf.drawRadialGlow(cx: Double(cx + 26), cy: Double(cy - 14), radius: 22, r: 253, g: 224, b: 71, maxAlpha: 0.22)
        }
    }

    // MARK: - 6. Central Walnut Desk + Compact Studio Monitor + Mac mini + Brass Desk Lamp

    private func drawDeskAndHardware(
        theme: ThemePalette,
        roomState: RoomInteractiveState,
        snapshot: PawStatSnapshot,
        cpuHistory: [Double],
        gpuHistory: [Double],
        tick: Int,
        b: SceneBlendState,
        drawRestingKeyboard: Bool,
        visorColor: String,
        macPingTimer: Int
    ) {
        let dx = 84, dw = 156 // x: 84..240 (clear of bookshelf 16..74 & coffee bar 248..302!)
        let deskY = Int(PetDirector.deskY) // 106
        let topBackY = 100
        let frontEdgeY = 109
        let fasciaBotY = 114

        // Recessed darker back legs + warm wood crossbar
        buf.fillRect(dx + 14, fasciaBotY, 5, 32, hex: theme.woodDark)
        buf.fillRect(dx + dw - 19, fasciaBotY, 5, 32, hex: theme.woodDark)
        buf.fillRect(dx + 19, fasciaBotY + 9, dw - 38, 3, hex: theme.woodDark)

        // Foreground sturdy wooden legs with floor contact shadows
        buf.blendRect(dx + 5, 150, 9, 3, hex: "#1c1009", alpha: 0.35)
        buf.blendRect(dx + dw - 14, 150, 9, 3, hex: "#1c1009", alpha: 0.35)
        buf.fillRect(dx + 6, fasciaBotY, 6, 38, hex: theme.woodDark)
        buf.fillRect(dx + 7, fasciaBotY, 3, 38, hex: theme.woodFront)
        buf.fillRect(dx + dw - 12, fasciaBotY, 6, 38, hex: theme.woodDark)
        buf.fillRect(dx + dw - 11, fasciaBotY, 3, 38, hex: theme.woodFront)

        // 2.5D Visible Tabletop Plane (y: 100..109) + crisp 1px specular front edge + chamfered fascia
        buf.fillRect(dx + 2, topBackY, dw - 4, 1, hex: theme.woodDark)
        buf.fillRect(dx + 1, topBackY + 1, dw - 2, 3, hex: theme.woodFront)
        buf.fillRect(dx, topBackY + 4, dw, 5, hex: theme.woodTop)
        // Warm felt desk mat under keyboard & Mac
        buf.fillRect(102, topBackY + 2, 126, 6, hex: theme.isDarkTheme ? "#26201e" : "#4a4340")
        buf.fillRect(103, topBackY + 2, 124, 1, hex: theme.isDarkTheme ? "#382f2c" : "#615854")
        // Specular front wood edge & darker front fascia
        buf.fillRect(dx, frontEdgeY, dw, 1, hex: theme.woodEdge)
        buf.fillRect(dx, frontEdgeY + 1, dw, 4, hex: theme.woodFront)
        buf.fillRect(dx, fasciaBotY, dw, 1, hex: theme.woodDark)

        // Compact Warm Studio Telemetry Monitor (x: 126..176, y: 78..100 — sits cleanly below window sill!)
        drawCompactDeskMonitor(
            x: 126, y: 78, w: 50, h: 22,
            b: b, snapshot: snapshot, cpuHistory: cpuHistory, gpuHistory: gpuHistory, tick: tick
        )

        // Resting mechanical keyboard (when pet isn't actively typing on top of it)
        if drawRestingKeyboard {
            buf.blendRect(Int(PetDirector.keyboardX) - 2, deskY + 1, 50, 2, hex: "#1c1009", alpha: 0.28)
            PetSpriteRenderer.drawKeyboard(buf, kx: Int(PetDirector.keyboardX) - 3, deskY: deskY, glowAlpha: b.coding * 0.4, accentHex: visorColor, tick: tick)
        }

        // Replaceable deskComputer Decor (`decor_mac_mini` / `decor_mac_studio` / `decor_retro_crt`) — WYSIWYG from ShopPixelRenderer!
        let mx = Int(PetDirector.macMiniX) - 6
        let my = Int(PetDirector.macMiniY)
        let computerId = roomState.decorItem(for: .deskComputer).id
        let compOriginX = (computerId == "decor_mac_mini") ? 190 : 192
        let compOriginY = (computerId == "decor_retro_crt") ? 69 : 70
        buf.blendRect(195, 105, 34, 2, hex: "#1c1009", alpha: 0.34)
        ShopPixelRenderer.drawDecorSprite(
            itemId: computerId,
            into: buf,
            originX: compOriginX,
            originY: compOriginY,
            tick: tick,
            isActive: b.offline < 0.7
        )
        if macPingTimer > 0 {
            let rad = 24 - macPingTimer
            buf.strokeRect(mx - rad / 2, my - rad / 3, 36 + rad, 12 + (rad * 2) / 3, hex: "#fbbf24", alpha: Double(macPingTimer) / 24.0)
        }

        // Replaceable leftDesk Decor (`decor_brass_lamp` / `decor_pixel_clock` / `decor_mini_fan`) — WYSIWYG from ShopPixelRenderer!
        let leftDecorId = roomState.decorItem(for: .leftDesk).id
        let leftOriginX: Int = switch leftDecorId {
        case "decor_pixel_clock": 79
        case "decor_mini_fan": 83
        default: 82
        }
        let leftActive: Bool = switch leftDecorId {
        case "decor_brass_lamp": roomState.lampMode != .off && b.offline < 0.75
        case "decor_mini_fan": b.offline < 0.75
        default: true
        }
        buf.blendRect(90, 105, 24, 2, hex: "#1c1009", alpha: 0.32)
        ShopPixelRenderer.drawDecorSprite(
            itemId: leftDecorId,
            into: buf,
            originX: leftOriginX,
            originY: 70,
            tick: tick,
            isActive: leftActive
        )
    }

    private func drawCompactDeskMonitor(
        x: Int, y: Int, w: Int, h: Int,
        b: SceneBlendState,
        snapshot: PawStatSnapshot,
        cpuHistory: [Double],
        gpuHistory: [Double],
        tick: Int
    ) {
        // Slim silver/walnut stand
        buf.fillRect(x + w / 2 - 3, y + h, 6, 4, hex: "#94a3b8")
        buf.fillRect(x + w / 2 - 8, y + h + 3, 16, 2, hex: "#cbd5e1")
        // Warm matte bezel
        buf.fillRect(x, y, w, h, hex: "#231a1f")
        buf.fillRect(x + 1, y + 1, w - 2, h - 2, hex: "#cbd5e1")
        buf.fillRect(x + 2, y + 2, w - 4, h - 5, hex: "#141821")

        guard b.offline < 0.9 else {
            buf.fillRect(x + 14, y + 9, 22, 2, hex: "#64748b")
            return
        }

        let sx = x + 3, sy = y + 3, sw = w - 6, sh = h - 7
        if b.music > 0.5 {
            for i in 0..<8 {
                let wave = abs(sin(Double(tick) * 0.25 + Double(i) * 0.7))
                let bh = max(2, Int(round(wave * Double(sh - 2))))
                buf.fillRect(sx + 2 + i * 5, sy + sh - bh, 3, bh, hex: "#10b981")
            }
        } else if b.video > 0.5 {
            buf.fillRect(sx, sy, sw, sh, hex: "#1e3a5f")
            buf.fillRect(sx + 6, sy + 2, 5, 5, hex: "#fde047")
            buf.fillRect(sx, sy + sh - 2, sw, 2, hex: "#ef4444")
        } else if b.coding > 0.5 {
            // Crisp live scrolling syntax-highlighted code lines right on the desk monitor!
            let scroll = (tick / 10) % 4
            let rows: [(Int, Int, String)] = [
                (2, 16, "#60a5fa"),
                (5, 24, "#f59e0b"),
                (5, 19, "#34d399"),
                (2, 12, "#93c5fd"),
                (5, 22, "#fbbf24")
            ]
            for i in 0..<4 {
                let row = rows[(i + scroll) % rows.count]
                let ry = sy + 2 + i * 3
                if ry + 1 < sy + sh {
                    buf.fillRect(sx + row.0, ry, min(row.1, sw - row.0 - 4), 1, hex: row.2)
                }
            }
            if tick % 12 < 6 {
                buf.fillRect(sx + 18, sy + 11, 3, 1, hex: "#f8fafc")
            }
        } else {
            let count = min(sw / 2, cpuHistory.count)
            for i in 0..<count {
                let idx = cpuHistory.count - count + i
                let cv = max(1, Int(round((cpuHistory[idx] / 100.0) * Double(sh - 1))))
                buf.blendRect(sx + i * 2, sy + sh - cv, 2, cv, hex: "#60a5fa", alpha: 0.28)
                buf.fillRect(sx + i * 2, sy + sh - cv, 2, 1, hex: "#60a5fa")
                if idx < gpuHistory.count {
                    let gv = max(1, Int(round((gpuHistory[idx] / 100.0) * Double(sh - 1))))
                    buf.fillRect(sx + i * 2, sy + sh - gv, 2, 1, hex: "#f59e0b")
                }
            }
        }
        _ = snapshot
    }

    /// Foreground braided rattan basket front wall drawn OVER the pet's lower belly/paws when sleeping
    /// inside `decor_plush_perch` (`y: 39..44`, 6px tall), so the pet's entire sleeping face (closed eyes,
    /// blush, nose, smile & chin) stays 100% visible above the rim while its belly tucks cozily inside!
    private func drawPlushPerchFrontWall(theme: ThemePalette) {
        let bx = 29 // Matches ShopPixelRenderer.drawPlushPerch at origin (23, 10) -> x = 23 + 6 = 29, w = 32
        let by = 39 // Gentle 6px front lip (y: 39..44): tucks lower belly & paws without ever covering the face!
        // Soft ground contact shadow right under basket rim
        buf.blendRect(27, 44, 36, 2, hex: "#1c1009", alpha: 0.24)
        // Woven rattan basket front outer outline (32×6, inner 30×4)
        buf.fillRect(bx, by, 32, 6, hex: "#2b2026")
        // Top warm rim lip highlight + cozy rattan weave
        buf.fillRect(bx + 1, by + 1, 30, 4, hex: "#b8824a")
        buf.fillRect(bx + 1, by + 1, 30, 1, hex: "#d9a96f")
        buf.fillRect(bx + 1, by + 2, 30, 1, hex: "#8c5c2e")
        for wx in stride(from: bx + 2, to: bx + 30, by: 6) {
            buf.fillRect(wx, by + 3, 3, 1, hex: "#a6713c")
        }
        // Grounded dark rattan base rim
        buf.fillRect(bx + 1, by + 4, 30, 1, hex: "#754b24")
        _ = theme
    }

    // MARK: - 7. Hover Micro-Highlight Outline & Yarn Toy Ball

    private func drawHoverHighlight(
        prop: RoomPropKind,
        roomState: RoomInteractiveState,
        director: PetDirector,
        tick: Int
    ) {
        let pulse = 0.65 + 0.25 * sin(Double(tick) * 0.24)
        let r = prop.dynamicVisualRect(roomState: roomState, ballX: director.ballX, ballY: director.ballY)
        let rx = Int(round(r.x))
        let ry = Int(round(r.y))
        let rw = max(4, Int(round(r.w)))
        let rh = max(4, Int(round(r.h)))

        // Subtle warm golden tint inside hovered silhouette
        buf.blendRect(rx + 1, ry + 1, max(1, rw - 2), max(1, rh - 2), hex: "#fef08a", alpha: 0.08 * pulse)

        // Crisp 2px-dashed warm golden outline for hovered interactive room object
        let dashShift = (tick / 6) % 4
        for dx in 0..<rw {
            if ((dx + dashShift) % 4) < 2 {
                buf.blendRect(rx + dx, ry, 1, 1, hex: "#fef08a", alpha: pulse)
                buf.blendRect(rx + dx, ry + rh - 1, 1, 1, hex: "#fef08a", alpha: pulse)
            }
        }
        for dy in 0..<rh {
            if ((dy + dashShift) % 4) < 2 {
                buf.blendRect(rx, ry + dy, 1, 1, hex: "#fef08a", alpha: pulse)
                buf.blendRect(rx + rw - 1, ry + dy, 1, 1, hex: "#fef08a", alpha: pulse)
            }
        }
    }

    private func drawYarnToyBall(director: PetDirector) {
        let bx = Int(round(director.ballX))
        let by = Int(round(director.ballY))
        let lift = max(0.0, PetDirector.ballFloorY - director.ballY)
        let shadowScale = max(0.45, 1.0 - lift / 36.0)
        let sw = max(4, Int(round(10.0 * shadowScale)))
        buf.blendRect(bx - sw / 2, Int(PetDirector.ballFloorY) + 2, sw, 2, hex: "#1c1009", alpha: 0.34 * shadowScale)

        // Crisp 8x8 woven coral yarn ball with rolling stripes
        buf.fillRect(bx - 4, by - 4, 8, 8, hex: "#231a1f")
        buf.fillRect(bx - 3, by - 3, 6, 6, hex: "#e06d53")
        buf.fillRect(bx - 2, by - 3, 4, 2, hex: "#f49780")
        let roll = Int(abs(director.ballX).truncatingRemainder(dividingBy: 4.0))
        buf.fillRect(bx - 3 + roll, by - 2, 1, 4, hex: "#b84733")
        buf.fillRect(bx - 2, by - 1 + (roll % 2), 4, 1, hex: "#fcd5ce")
        // Cute trailing loose yarn thread
        buf.fillRect(bx + 4, by + 2, 3, 1, hex: "#e06d53")
    }

    // MARK: - 8. State Props, Dynamic Grounded Shadow & Particles

    private func drawPetContactShadow(director: PetDirector, tick: Int) {
        let px = Int(round(director.x))
        var shadowY = Int(round(director.y))
        var liftHeight = 0.0

        // Physically grounded shadow: ALWAYS stays on the actual supporting plane below `px`
        if director.isPickedUp || director.isAirborne {
            let supportY: Int
            if px <= 76 && director.y <= 58 {
                supportY = 44 // Cat perch on top of left bookshelf
            } else if (116...212).contains(px) && director.y <= 82 {
                supportY = 76 // Cushioned windowsill
            } else if (84...238).contains(px) && director.y <= 112 {
                supportY = 106 // Walnut desk tabletop
            } else {
                supportY = 148 // Woven rug / oak floor
            }
            shadowY = supportY
            liftHeight = max(0.0, Double(supportY) - director.y)
        } else if director.currentState == .localLLM && director.behavior.id == "levitate_float" {
            liftHeight = 5.0 + sin(Double(tick) * 0.16) * 2.0
        }

        let factor = max(0.32, 1.0 - liftHeight / 46.0)
        let outerW = max(9, Int(round(22.0 * factor)))
        let innerW = max(5, Int(round(14.0 * factor)))
        buf.blendRect(px - outerW / 2, shadowY - 1, outerW, 3, hex: "#1a100a", alpha: 0.22 * factor)
        buf.blendRect(px - innerW / 2, shadowY, innerW, 2, hex: "#120a06", alpha: 0.34 * factor)
    }

    private func drawStateProps(tick: Int, director: PetDirector, genome: PetGenome) {
        let b = director.blend
        let isDog = genome.species == .dog

        if b.llm > 0.05 {
            let wobX = Int(round(sin(Double(tick) * 1.1) * b.hologramWobble * 5.0))
            let ox = 176 + wobX
            let oy = 74 + Int(round(sin(Double(tick) * 0.22) * 3.0 + (1.0 - b.llm) * 8.0))
            buf.blendRect(ox - 7, oy - 7, 14, 14, hex: "#f59e0b", alpha: 0.18 * b.llm)
            buf.blendRect(ox - 5, oy - 5, 10, 10, hex: "#451a03", alpha: b.llm)
            buf.blendRect(ox - 4, oy - 4, 8, 8, hex: "#d97706", alpha: b.llm)
            buf.blendRect(ox - 1, oy - 1, 2, 2, hex: "#ffffff", alpha: b.llm)
            let ang = Double(tick) * 0.2
            buf.blendRect(ox + Int(cos(ang) * 10), oy + Int(sin(ang) * 5), 2, 2, hex: "#38bdf8", alpha: b.llm)
            buf.blendRect(ox - Int(cos(ang) * 10), oy - Int(sin(ang) * 5), 2, 2, hex: "#fde047", alpha: b.llm)
        }

        let holdingTrophy = director.currentState == .networkBurst && director.behavior.id == "caught_trophy"
        if b.network > 0.05 && !holdingTrophy {
            let fx = 80 + ((tick * 4) % 180)
            let fy = isDog
                ? (120 + Int(round(sin(Double(tick) * 0.25) * 4.0)))
                : (86 + Int(round(sin(Double(tick) * 0.3) * 5.0)))
            buf.blendRect(fx - 5, fy - 2, 9, 4, hex: "#f59e0b", alpha: b.network)
            buf.blendRect(fx - 3, fy - 1, 5, 2, hex: "#fef08a", alpha: b.network)
            buf.blendRect(fx - 12, fy, 4, 1, hex: "#fbbf24", alpha: 0.65 * b.network)
        }
    }

    private func drawActiveRandomEvent(_ ev: ActiveRoomEvent, hovered: Bool, tick: Int) {
        let ex = Int(round(ev.x))
        let ey = Int(round(ev.y))

        switch ev.kind {
        case .butterfly:
            let flap = (tick / 7) % 2 == 0
            let wingH = flap ? 4 : 2
            buf.fillRect(ex - 4, ey - wingH / 2, 3, wingH, hex: "#f59e0b")
            buf.fillRect(ex + 2, ey - wingH / 2, 3, wingH, hex: "#f59e0b")
            buf.fillRect(ex - 3, ey - wingH / 2, 2, max(1, wingH - 1), hex: "#fef08a")
            buf.fillRect(ex + 2, ey - wingH / 2, 2, max(1, wingH - 1), hex: "#fef08a")
            buf.fillRect(ex, ey - 2, 1, 5, hex: "#231a1f")
            if tick % 8 < 4 {
                buf.blendRect(ex - 5, ey + 2, 1, 1, hex: "#fde047", alpha: 0.7)
            }

        case .windowBird:
            let facingRight = ev.vx >= 0
            let chirp = (tick % 36 < 8)
            // Plump sky-blue & cream sparrow perched on bay windowsill
            buf.fillRect(ex - 4, ey - 5, 9, 7, hex: "#231a1f")
            buf.fillRect(ex - 3, ey - 4, 7, 5, hex: "#38bdf8")
            buf.fillRect(ex - 2, ey - 2, 5, 3, hex: "#fef9ef")
            // Cute orange beak & black eye
            let beakX = facingRight ? (ex + 5) : (ex - 6)
            buf.fillRect(beakX, ey - 3, 2, 1, hex: "#f59e0b")
            buf.fillRect(facingRight ? (ex + 2) : (ex - 2), ey - 3, 1, 1, hex: "#231a1f")
            // Tiny feet
            buf.fillRect(ex - 1, ey + 2, 1, 2, hex: "#f59e0b")
            buf.fillRect(ex + 1, ey + 2, 1, 2, hex: "#f59e0b")
            if chirp {
                buf.fillRect(ex + (facingRight ? 7 : -9), ey - 8, 2, 1, hex: "#fde047")
                buf.fillRect(ex + (facingRight ? 8 : -8), ey - 10, 1, 3, hex: "#fde047")
            }

        case .mysteryParcel:
            let wiggle = (tick % 50 < 6) ? ((tick % 2 == 0) ? -1 : 1) : 0
            buf.blendRect(ex - 9, ey + 2, 18, 3, hex: "#1c1009", alpha: 0.34)
            buf.fillRect(ex - 8 + wiggle, ey - 10, 16, 13, hex: "#231a1f")
            buf.fillRect(ex - 7 + wiggle, ey - 9, 14, 11, hex: "#c89563")
            buf.fillRect(ex - 7 + wiggle, ey - 9, 14, 2, hex: "#e5ba8a")
            // Red gift ribbon cross + top bow!
            buf.fillRect(ex - 1 + wiggle, ey - 9, 2, 11, hex: "#e05d44")
            buf.fillRect(ex - 7 + wiggle, ey - 4, 14, 2, hex: "#e05d44")
            buf.fillRect(ex - 3 + wiggle, ey - 12, 3, 2, hex: "#fb7185")
            buf.fillRect(ex + 1 + wiggle, ey - 12, 3, 2, hex: "#fb7185")
            if tick % 18 < 9 {
                buf.fillRect(ex + 9, ey - 12, 2, 2, hex: "#fde047")
            }

        case .sunbeamSpot:
            let pulse = 0.22 + 0.08 * sin(Double(tick) * 0.1)
            buf.drawLampCone(
                topY: 44, botY: ey + 3,
                topLeftX: 138, topRightX: 194,
                botLeftX: ev.x - 18, botRightX: ev.x + 18,
                topRGB: (254, 240, 138), botRGB: (253, 224, 71),
                topAlpha: pulse, botAlpha: pulse * 0.75
            )
            buf.blendRect(ex - 16, ey - 3, 32, 7, r: 254, g: 243, b: 199, alpha: pulse + 0.14)
            buf.blendRect(ex - 11, ey - 2, 22, 4, r: 255, g: 251, b: 235, alpha: pulse + 0.18)
            for i in 0..<4 {
                let mx = ex - 10 + i * 7 + Int(round(sin(Double(tick) * 0.08 + Double(i)) * 2.0))
                let my = ey - 10 - ((tick / 4 + i * 5) % 14)
                buf.blendRect(mx, my, 1, 1, hex: "#fffbeb", alpha: 0.75)
            }

        case .laserDot:
            buf.drawRadialGlow(cx: ev.x, cy: ev.y, radius: 6, r: 239, g: 68, b: 68, maxAlpha: 0.45)
            buf.fillRect(ex - 1, ey - 1, 3, 3, hex: "#ef4444")
            buf.fillRect(ex, ey, 1, 1, hex: "#ffffff")
        }

        if hovered {
            let r = ev.visualRect
            let rx = Int(round(r.x)), ry = Int(round(r.y))
            let rw = max(4, Int(round(r.w))), rh = max(4, Int(round(r.h)))
            let dashShift = (tick / 6) % 4
            for dx in 0..<rw where ((dx + dashShift) % 4) < 2 {
                buf.blendRect(rx + dx, ry, 1, 1, hex: "#fef08a", alpha: 0.9)
                buf.blendRect(rx + dx, ry + rh - 1, 1, 1, hex: "#fef08a", alpha: 0.9)
            }
            for dy in 0..<rh where ((dy + dashShift) % 4) < 2 {
                buf.blendRect(rx, ry + dy, 1, 1, hex: "#fef08a", alpha: 0.9)
                buf.blendRect(rx + rw - 1, ry + dy, 1, 1, hex: "#fef08a", alpha: 0.9)
            }
        }
    }

    private func drawParticles() {
        for pt in particles {
            let x = Int(round(pt.x))
            let y = Int(round(pt.y))
            let fade = Double(pt.life) / Double(max(1, pt.maxLife))
            switch pt.kind {
            case .heart:
                buf.blendRect(x, y, 2, 2, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 3, y, 2, 2, hex: pt.hex, alpha: fade)
                buf.blendRect(x, y + 1, 5, 2, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 1, y + 3, 3, 1, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 2, y + 4, 1, 1, hex: pt.hex, alpha: fade)
            case .zzz:
                buf.blendRect(x, y, 4, 1, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 2, y + 1, 1, 1, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 1, y + 2, 1, 1, hex: pt.hex, alpha: fade)
                buf.blendRect(x, y + 3, 4, 1, hex: pt.hex, alpha: fade)
            case .steam:
                let s = pt.life > 14 ? 3 : 2
                buf.blendRect(x, y, s, s, hex: pt.hex, alpha: fade * 0.65)
            case .waterDrop:
                buf.blendRect(x, y, 2, 3, hex: pt.hex, alpha: fade)
                buf.blendRect(x, y, 1, 1, hex: "#ffffff", alpha: fade)
            case .musicNote:
                buf.blendRect(x, y + 2, 3, 2, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 2, y - 2, 1, 5, hex: pt.hex, alpha: fade)
                buf.blendRect(x + 2, y - 2, 3, 1, hex: pt.hex, alpha: fade)
            case .dust:
                let sz = pt.life > 7 ? 2 : 1
                buf.blendRect(x, y, sz, sz, hex: pt.hex, alpha: fade * 0.55)
            case .codebit, .spark:
                buf.blendRect(x, y, 2, 2, hex: pt.hex, alpha: fade)
            }
        }
    }

    // MARK: - 9. Warm-vs-Cool Cinema Lighting (Window Shaft + 4-Mode Brass Desk Lamp Cone + Dust Motes)

    private func drawAtmosphereLighting(
        theme: ThemePalette,
        sky: RoomSkyMode,
        lampMode: LampMode,
        hasBrassLamp: Bool,
        customLampHex: String?,
        blindsClosed: Bool,
        b: SceneBlendState,
        isNightSky: Bool,
        tick: Int
    ) {
        let nightStrength = isNightSky ? (theme.isDarkTheme ? 0.85 : 0.62) : (sky == .sunset ? 0.24 : 0.0)

        // 1. Cozy Twilight / Night ambient tint (warm espresso-indigo, never harsh cold neon)
        if nightStrength > 0.02 {
            let tintR: UInt8 = sky == .sunset ? 34 : 16
            let tintG: UInt8 = sky == .sunset ? 16 : 14
            let tintB: UInt8 = sky == .sunset ? 20 : 28
            buf.blendRect(0, 0, Self.width, Self.height, r: tintR, g: tintG, b: tintB, alpha: 0.44 * nightStrength)
        }

        // 2. Diagonal Window Light Shaft (filtered subtly when blindsClosed)
        let shaftScale = blindsClosed ? 0.22 : 1.0
        let (sTopRGB, sBotRGB, sAlpha): ((Double, Double, Double), (Double, Double, Double), Double) = switch sky {
        case .morning: ((254, 240, 200), (253, 224, 171), 0.14 * shaftScale)
        case .afternoon, .auto: ((255, 251, 235), (254, 243, 199), 0.11 * shaftScale)
        case .sunset: ((253, 186, 116), (244, 114, 182), 0.17 * shaftScale)
        case .night: ((147, 168, 248), (129, 140, 248), 0.10 * shaftScale)
        }
        buf.drawLampCone(
            topY: 44, botY: 148,
            topLeftX: 122, topRightX: 208,
            botLeftX: 88, botRightX: 238,
            topRGB: sTopRGB, botRGB: sBotRGB,
            topAlpha: sAlpha, botAlpha: sAlpha * 0.22
        )

        // 3. Brass Desk Lamp Real Translucent Light Cone (only when brass lamp is equipped; aligns to lampshade underside!)
        if hasBrassLamp && lampMode != .off && b.offline < 0.75 {
            let lampBoost = (isNightSky || theme.isDarkTheme) ? 1.0 : (sky == .sunset ? 0.78 : 0.45)
            let (topRGB, botRGB, bulbRGB): ((Double, Double, Double), (Double, Double, Double), (Double, Double, Double)) = {
                if let rawHex = customLampHex, !rawHex.isEmpty {
                    if rawHex == cachedCustomLampHex, let hit = cachedCustomLampTriple {
                        return hit
                    }
                    let customHex = rawHex.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !customHex.isEmpty {
                        let (cr, cg, cb) = PixelBuffer.parseHex(customHex)
                        let tr = Double(cr), tg = Double(cg), tb = Double(cb)
                        let triple = (
                            (tr, tg, tb),
                            (tr * 0.85, tg * 0.72, tb * 0.65),
                            (tr + 35 > 255 ? 255 : tr + 35, tg + 35 > 255 ? 255 : tg + 35, tb + 35 > 255 ? 255 : tb + 35)
                        )
                        cachedCustomLampHex = rawHex
                        cachedCustomLampTriple = triple
                        return triple
                    }
                }
                switch lampMode {
                case .warm:
                    return ((254, 240, 138), (245, 158, 11), (254, 249, 195))
                case .daylight:
                    return ((248, 250, 252), (186, 230, 253), (255, 255, 255))
                case .sunset:
                    return ((253, 186, 116), (251, 113, 133), (254, 215, 170))
                case .off:
                    return ((0, 0, 0), (0, 0, 0), (0, 0, 0))
                }
            }()

            let tabletopStopY = 109
            buf.drawLampCone(
                topY: 89, botY: tabletopStopY,
                topLeftX: 98, topRightX: 114,
                botLeftX: 84, botRightX: 178,
                topRGB: topRGB, botRGB: botRGB,
                topAlpha: 0.26 * lampBoost, botAlpha: 0.06 * lampBoost
            )
            buf.drawLampCone(
                topY: 89, botY: tabletopStopY,
                topLeftX: 101, topRightX: 111,
                botLeftX: 92, botRightX: 152,
                topRGB: bulbRGB, botRGB: topRGB,
                topAlpha: 0.34 * lampBoost, botAlpha: 0.08 * lampBoost
            )
            // Warm tabletop bounce rim (precomputed sin LUT, zero per-pixel trig!)
            let bellLUT = Self.tabletopBellLUT
            let rimA1 = 0.22 * lampBoost
            let rimA2 = 0.16 * lampBoost
            var bi = 0
            while bi < 88 {
                let bell = bellLUT[bi]
                let px = 88 &+ bi
                buf.screenPixel(px, tabletopStopY &- 1, r: topRGB.0, g: topRGB.1, b: topRGB.2, alpha: rimA1 * bell)
                buf.screenPixel(px, tabletopStopY, r: topRGB.0, g: topRGB.1, b: topRGB.2, alpha: rimA2 * bell)
                bi &+= 1
            }
            // Local soft bulb glow right beneath emerald dome
            buf.drawRadialGlow(cx: 106, cy: 90, radius: 16, r: bulbRGB.0, g: bulbRGB.1, b: bulbRGB.2, maxAlpha: 0.38 * lampBoost)

            // Gentle floating 1px dust motes catching the warm desk lamp beam!
            let fTick = Double(tick)
            let moteAlphaBase = 0.50 * lampBoost
            var mi = 0
            let motes = Self.lampDustMotes
            while mi < motes.count {
                let (mx, my, fx, fy) = motes[mi]
                let fi = Double(mi)
                let dx = Int(round(mx + sin(fTick * fx + fi * 1.7) * 5.0))
                let dy = Int(round(my + cos(fTick * fy + fi * 2.1) * 3.0))
                let tw = 0.45 + 0.55 * sin(fTick * 0.14 + fi * 2.3)
                buf.screenPixel(dx, dy, r: bulbRGB.0, g: bulbRGB.1, b: bulbRGB.2, alpha: moteAlphaBase * tw)
                mi &+= 1
            }
        }
    }
}
