import Foundation
import CoreGraphics
import PawStatCore

/// Rich playful & live-status desktop floating pet action states (16 animated actions + witty bubbles).
public enum FloatingPetAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case idle
    case playingBall
    case strollAndRest
    case listeningMusic
    case sippingCoffee
    case chasingButterfly
    case stretchYawn
    case happySpin
    case curledNap
    case snackTime
    case celebrateFlag
    case aiCoding
    case localLLM
    case heavyBuild
    case watchingVideo
    case overheatAlert

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .idle: return L("发呆卖萌", "Daydreaming")
        case .playingBall: return L("玩毛线球", "Yarn Ball")
        case .strollAndRest: return L("漫步趴下", "Stroll & Rest")
        case .listeningMusic: return L("戴耳机听歌", "Vibing to Music")
        case .sippingCoffee: return L("喝热咖啡", "Coffee Break")
        case .chasingButterfly: return L("追小蝴蝶", "Chasing Butterfly")
        case .stretchYawn: return L("伸大懒腰", "Big Stretch")
        case .happySpin: return L("开心转圈", "Happy Spin")
        case .curledNap: return L("蜷缩打盹", "Curled Nap")
        case .snackTime: return L("啃小零食", "Snack Time")
        case .celebrateFlag: return L("举旗庆祝", "Victory Flag")
        case .aiCoding: return L("专注写码", "AI Coding")
        case .localLLM: return L("本地炼丹", "Local LLM")
        case .heavyBuild: return L("搬砖构建", "Heavy Build")
        case .watchingVideo: return L("摸鱼追剧", "Video Break")
        case .overheatAlert: return L("高温降温", "Cooling Down")
        }
    }

    /// Charming short pixel-game speech bubble line for the floating desktop companion.
    public func bubbleText(petName: String) -> String {
        switch self {
        case .idle:
            return L("\(petName)乖乖守在桌面陪你～", "\(petName) is keeping watch on your desktop~")
        case .playingBall:
            return L("接招！毛线球别跑 🧶", "Gotcha! Don't run away, yarn ball 🧶")
        case .strollAndRest:
            return L("\(petName) 在桌面溜达了一圈，找个舒服姿势趴下啦～", "\(petName) took a stroll and curled up cozy~")
        case .listeningMusic:
            return L("戴上耳机一起摇摆 ♪", "Headphones on — time to vibe ♪")
        case .sippingCoffee:
            return L("吹吹热气，喝口暖手冲 ☕", "Sipping a warm pour-over coffee ☕")
        case .chasingButterfly:
            return L("哇，头顶飞来一只蓝蝴蝶！", "Whoa, a blue butterfly just flew by!")
        case .stretchYawn:
            return L("呼啊～伸个大懒腰放松一下", "Yaaawn~ Big stretch to unwind")
        case .happySpin:
            return L("\(petName)今天心情超级好！✨", "\(petName) is in a super happy mood today! ✨")
        case .curledNap:
            return L("蜷成团眯一小会儿 Zzz", "Curled up for a quick catnap Zzz")
        case .snackTime:
            return L("咔嚓咔嚓，补充值班能量！", "Crunch crunch — refueling for duty!")
        case .celebrateFlag:
            return L("大功告成！\(petName)为你举旗！", "Mission complete! \(petName) raises the flag!")
        case .aiCoding:
            return L("小爪飞舞！\(petName)正戴着墨镜陪你写代码 💻", "Paws flying! \(petName) is coding with you 💻")
        case .localLLM:
            return L("本地炼丹中！\(petName)算力全开眼睛发光 ✨", "Local LLM crunching! \(petName) is at full power ✨")
        case .heavyBuild:
            return L("戴好安全帽，\(petName)正在全力编译构建！", "Hard hat on — \(petName) is building at full speed!")
        case .watchingVideo:
            return L("抱紧爆米花桶，\(petName)陪你摸鱼追剧中 🍿", "Popcorn ready! \(petName) is watching with you 🍿")
        case .overheatAlert:
            return L("呼呼～快贴上冰袋给 Mac 降降温 🧊", "Phew~ Ice pack on to cool the Mac down 🧊")
        }
    }
}

/// Pure Nearest-Neighbor pixel art renderer for the "暖屋像素杂货铺 · PawStat Shop".
/// Matches `PixelCanvasRenderer` and `DutyBadgeRenderer`'s warm chocolate `#2b2026` outline
/// and sunlit cozy study palette 100%.
public enum ShopPixelRenderer {
    private static let outline = "#2b2026"

    // MARK: - 1. Shared WYSIWYG Decor Sprite Drawing & 44x44 Shop Showcase Preview

    /// Zero-allocation coordinate-translating wrapper so every decor item uses the exact same
    /// `44×44` pixel drawing code in both the Shop Preview and the live Cozy Room scene.
    private struct OffsetCanvas {
        let target: PixelBuffer
        let ox: Int
        let oy: Int

        @inline(__always)
        func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, hex: String) {
            target.fillRect(ox + x, oy + y, w, h, hex: hex)
        }

        @inline(__always)
        func blendRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, hex: String, alpha: Double) {
            target.blendRect(ox + x, oy + y, w, h, hex: hex, alpha: alpha)
        }

        @inline(__always)
        func strokeRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, hex: String, alpha: Double = 1.0) {
            target.strokeRect(ox + x, oy + y, w, h, hex: hex, alpha: alpha)
        }

        @inline(__always)
        func drawRadialGlow(cx: Double, cy: Double, radius: Double, r: Double, g: Double, b: Double, maxAlpha: Double) {
            target.drawRadialGlow(cx: Double(ox) + cx, cy: Double(oy) + cy, radius: radius, r: r, g: g, b: b, maxAlpha: maxAlpha)
        }

        @inline(__always)
        func drawLampCone(
            topY: Int,
            botY: Int,
            topLeftX: Double,
            topRightX: Double,
            botLeftX: Double,
            botRightX: Double,
            topRGB: (Double, Double, Double),
            botRGB: (Double, Double, Double),
            topAlpha: Double,
            botAlpha: Double
        ) {
            target.drawLampCone(
                topY: oy + topY,
                botY: oy + botY,
                topLeftX: Double(ox) + topLeftX,
                topRightX: Double(ox) + topRightX,
                botLeftX: Double(ox) + botLeftX,
                botRightX: Double(ox) + botRightX,
                topRGB: topRGB,
                botRGB: botRGB,
                topAlpha: topAlpha,
                botAlpha: botAlpha
            )
        }
    }

    /// Single-source-of-truth pixel decor renderer used identically by both `renderDecorPreviewCGImage`
    /// and the live `PixelCanvasRenderer` room scene! Local coordinates match the `44×44` showcase grid
    /// where tabletop/shelf items rest cleanly on `originY + 35`.
    public static func drawDecorSprite(
        itemId: String,
        into buf: PixelBuffer,
        originX ox: Int,
        originY oy: Int,
        tick: Int = 0,
        isActive: Bool = false
    ) {
        drawDecorSpriteInternal(
            itemId: itemId,
            canvas: OffsetCanvas(target: buf, ox: ox, oy: oy),
            tick: tick,
            isActive: isActive,
            includeShowcaseCone: false
        )
    }

    private static func drawDecorSpriteInternal(
        itemId: String,
        canvas: OffsetCanvas,
        tick: Int,
        isActive: Bool,
        includeShowcaseCone: Bool
    ) {
        switch itemId {
        case "decor_brass_lamp":
            drawBrassLamp(canvas, isActive: isActive, includeShowcaseCone: includeShowcaseCone)
        case "decor_pixel_clock":
            drawPixelClock(canvas, tick: tick)
        case "decor_mini_fan":
            drawMiniFan(canvas, tick: tick, isActive: isActive)
        case "decor_mac_mini":
            drawMacMini(canvas, tick: tick, isActive: isActive)
        case "decor_mac_studio":
            drawMacStudio(canvas, tick: tick, isActive: isActive)
        case "decor_retro_crt":
            drawRetroCRT(canvas, tick: tick, isActive: isActive)
        case "decor_hand_pour":
            drawHandPourCoffee(canvas, tick: tick, isActive: isActive)
        case "decor_pixel_figure":
            drawPixelFigure(canvas, tick: tick)
        case "decor_gold_trophy":
            drawGoldTrophy(canvas, tick: tick)
        case "decor_plush_perch":
            drawPlushPerch(canvas)
        case "decor_succulent_row":
            drawSucculentRow(canvas, tick: tick)
        case "decor_vinyl_classic":
            drawVinylClassic(canvas, tick: tick, isActive: isActive)
        case "decor_studio_monitors":
            drawStudioMonitors(canvas, tick: tick, isActive: isActive)
        case "decor_warm_neon_sign":
            drawWarmNeonSign(canvas, tick: tick, isActive: isActive)
        case "decor_badge_board":
            drawBadgeBoard(canvas)
        case "decor_botanical_frame":
            drawBotanicalFrame(canvas)
        default:
            drawFallbackParcel(canvas)
        }
    }

    /// Renders a crisp `44×44` Nearest-Neighbor pixel preview of any `RoomDecorItem`
    /// inside a warm wooden showcase niche with overhead spotlight and oak display shelf.
    public static func renderDecorPreviewCGImage(itemId: String) -> CGImage? {
        let w = 44
        let h = 44
        let buf = PixelBuffer(width: w, height: h)

        let isWallMounted = (itemId == "decor_warm_neon_sign"
            || itemId == "decor_badge_board"
            || itemId == "decor_botanical_frame")
        drawShowcaseBackdrop(buf, darkBackdrop: itemId == "decor_warm_neon_sign", wallMounted: isWallMounted)

        drawDecorSpriteInternal(
            itemId: itemId,
            canvas: OffsetCanvas(target: buf, ox: 0, oy: 0),
            tick: 0,
            isActive: true,
            includeShowcaseCone: true
        )

        // Crisp wooden showcase outer frame
        buf.strokeRect(0, 0, w, h, hex: "#5c3b24")
        buf.strokeRect(1, 1, w - 2, h - 2, hex: "#c9986b", alpha: 0.45)

        return buf.makeCGImage()
    }

    // MARK: - 2. Room Theme Miniature Diorama Preview (76x44)

    /// Renders a crisp `76×44` miniature pixel study room diorama for each of the 6 `RoomTheme`s.
    public static func renderThemePreviewCGImage(theme: RoomTheme) -> CGImage? {
        let w = 76
        let h = 44
        let buf = PixelBuffer(width: w, height: h)

        let p = miniPalette(for: theme)

        // Ceiling strip
        buf.fillRect(0, 0, w, 4, hex: p.ceiling)
        buf.fillRect(0, 4, w, 1, hex: p.ceilingTrim)

        // Back wall & left perspective side wall
        buf.fillRect(0, 5, w, 25, hex: p.wallMain)
        buf.fillRect(0, 5, 13, 25, hex: p.sideWall)
        buf.fillRect(13, 5, 1, 25, hex: PixelBuffer.shadeHex(p.sideWall, factor: -0.18))

        // Theme-specific wall texture
        if p.isBrick {
            for row in 0..<5 {
                let by = 6 + row * 4
                buf.fillRect(14, by + 3, w - 14, 1, hex: p.wallAccent)
                let offset = (row % 2 == 0) ? 0 : 4
                for bx in stride(from: 14 + offset, to: w, by: 8) {
                    buf.fillRect(bx, by, 1, 3, hex: p.wallAccent)
                }
            }
        } else if p.isOrbital {
            // Spacecraft ribbed metallic bulkhead panels + amber trim strip
            for bx in stride(from: 16, to: w, by: 12) {
                buf.fillRect(bx, 5, 1, 22, hex: "#1b202b")
                buf.fillRect(bx + 1, 5, 1, 22, hex: "#3d4659")
            }
            buf.fillRect(14, 23, w - 14, 1, hex: "#d99a4e")
        } else if p.isMatcha {
            // Subtle vertical shoji/wood pilasters
            for bx in stride(from: 16, to: w, by: 10) {
                buf.fillRect(bx, 5, 1, 20, hex: p.wallAccent)
            }
        } else {
            // Cozy striped wallpaper
            for bx in stride(from: 16, to: w, by: 6) {
                buf.fillRect(bx, 5, 2, 20, hex: p.wallAccent)
            }
        }

        // Wainscot & baseboard
        buf.fillRect(14, 24, w - 14, 5, hex: p.wallWainscot)
        buf.fillRect(0, 29, w, 2, hex: p.baseboard)

        // Floor planks / tatami / deck plates
        buf.fillRect(0, 31, w, 4, hex: p.floorBase)
        buf.fillRect(0, 35, w, 4, hex: p.floorMid)
        buf.fillRect(0, 39, w, 5, hex: p.floorFront)
        buf.fillRect(0, 34, w, 1, hex: p.floorSeam)
        buf.fillRect(0, 38, w, 1, hex: p.floorSeam)
        for fx in stride(from: 10, to: w, by: 14) {
            buf.fillRect(fx, 31, 1, 13, hex: p.floorSeam)
        }

        // Woven rug on floor
        buf.fillRect(24, 34, 34, 8, hex: p.rugBorder)
        buf.fillRect(26, 35, 30, 6, hex: p.rugFill)
        buf.fillRect(29, 37, 24, 2, hex: p.rugPattern)
        buf.fillRect(36, 36, 10, 4, hex: p.rugPattern)

        // Scenic Window / Orbital Viewport (centered on back wall)
        drawMiniWindow(buf, theme: theme, p: p)

        // Left Bookshelf + mini plant
        buf.fillRect(3, 12, 13, 21, hex: outline)
        buf.fillRect(4, 13, 11, 19, hex: p.woodFront)
        buf.fillRect(4, 13, 11, 2, hex: p.woodTop)
        buf.fillRect(5, 16, 9, 4, hex: p.woodDark)
        buf.fillRect(5, 22, 9, 5, hex: p.woodDark)
        // Tiny colorful pixel books
        buf.fillRect(6, 17, 2, 3, hex: "#e06c55")
        buf.fillRect(8, 16, 2, 4, hex: "#5a9c73")
        buf.fillRect(10, 17, 2, 3, hex: "#eab308")
        // Tiny vinyl / decor on mid shelf
        buf.fillRect(6, 24, 5, 3, hex: "#1e222b")
        buf.fillRect(8, 25, 1, 1, hex: "#f59e0b")
        // Cozy perch cushion on top
        buf.fillRect(4, 10, 11, 3, hex: outline)
        buf.fillRect(5, 11, 9, 2, hex: p.cushionMain)
        buf.fillRect(5, 12, 9, 1, hex: p.cushionTrim)

        // Central Desk + Mini Monitor + Mini Lamp
        buf.fillRect(22, 25, 38, 10, hex: outline)
        buf.fillRect(23, 26, 36, 3, hex: p.woodTop)
        buf.fillRect(23, 26, 36, 1, hex: p.woodEdge)
        buf.fillRect(23, 29, 36, 3, hex: p.woodFront)
        // Desk legs
        buf.fillRect(23, 32, 3, 4, hex: p.woodDark)
        buf.fillRect(56, 32, 3, 4, hex: p.woodDark)
        // Mini Mac Monitor on desk
        buf.fillRect(38, 17, 13, 9, hex: outline)
        buf.fillRect(39, 18, 11, 7, hex: "#1e2433")
        buf.fillRect(40, 19, 9, 5, hex: p.isOrbital ? "#0ea5e9" : "#38bdf8")
        buf.fillRect(41, 20, 4, 1, hex: "#fef08a")
        buf.fillRect(41, 22, 6, 1, hex: "#bae6fd")
        buf.fillRect(43, 25, 3, 2, hex: "#cbd5e1")
        // Mini Desk Lamp on left edge of desk
        buf.fillRect(25, 24, 5, 2, hex: p.lampBrass)
        buf.fillRect(27, 20, 1, 4, hex: p.lampBrass)
        buf.fillRect(25, 18, 6, 3, hex: outline)
        buf.fillRect(26, 19, 4, 1, hex: p.lampShade)
        buf.fillRect(27, 21, 2, 1, hex: "#fef08a")

        // Right mini coffee sideboard
        buf.fillRect(62, 22, 12, 14, hex: outline)
        buf.fillRect(63, 23, 10, 3, hex: p.woodTop)
        buf.fillRect(63, 26, 10, 9, hex: p.woodFront)
        buf.fillRect(65, 19, 4, 4, hex: "#faf5ed")
        buf.fillRect(66, 20, 2, 2, hex: "#9c6239")

        // Atmospheric warm lamp glow & window light shaft
        let lampAlpha = p.isDarkTheme ? 0.44 : 0.24
        buf.drawLampCone(
            topY: 21,
            botY: 32,
            topLeftX: 25.0,
            topRightX: 31.0,
            botLeftX: 19.0,
            botRightX: 37.0,
            topRGB: (255, 226, 148),
            botRGB: (255, 196, 104),
            topAlpha: lampAlpha,
            botAlpha: 0.04
        )
        if p.isDarkTheme {
            buf.drawRadialGlow(cx: 28, cy: 23, radius: 14, r: 255, g: 205, b: 120, maxAlpha: 0.26)
        } else if theme == .sunsetLoft {
            buf.drawRadialGlow(cx: 41, cy: 14, radius: 22, r: 255, g: 140, b: 82, maxAlpha: 0.25)
        }

        // Crisp dark chocolate outer border
        buf.strokeRect(0, 0, w, h, hex: outline)
        return buf.makeCGImage()
    }

    // MARK: - 3. Striped Pixel Shop Awning Banner (320x20 default)

    /// Renders a classic red-terracotta & warm-cream striped scalloped pixel shop awning
    /// with wooden top fascia and translucent bottom shadows (transparent below scallops).
    public static func renderAwningStripCGImage(width: Int = 320, height: Int = 20) -> CGImage? {
        let w = max(32, width)
        let h = max(12, height)
        let buf = PixelBuffer(width: w, height: h)

        // Top wooden storefront fascia beam
        buf.fillRect(0, 0, w, 1, hex: "#4d2f1c")
        buf.fillRect(0, 1, w, 2, hex: "#8c5c36")
        buf.fillRect(0, 1, w, 1, hex: "#b58052")
        buf.fillRect(0, 3, w, 1, hex: outline)

        let stripeW = 16
        let awningTop = 4
        let flapStart = max(awningTop + 4, h - 7)
        let flapBottom = h - 2

        let count = (w + stripeW - 1) / stripeW
        for i in 0..<count {
            let x0 = i * stripeW
            let sw = min(stripeW, w - x0)
            let isTerracotta = (i % 2 == 0)

            let mainHex = isTerracotta ? "#c94e3a" : "#faf0dc"
            let lightHex = isTerracotta ? "#e06852" : "#fffaf0"
            let shadeHex = isTerracotta ? "#9e3626" : "#dfd0b4"
            let trimHex = isTerracotta ? "#f59e0b" : "#d97706"

            // Sloped canvas upper body
            let bodyH = max(1, flapStart - awningTop)
            buf.fillRect(x0, awningTop, sw, bodyH, hex: mainHex)
            buf.fillRect(x0 + 1, awningTop, max(1, sw - 4), 2, hex: lightHex)
            buf.fillRect(x0, awningTop + bodyH - 2, sw, 2, hex: shadeHex)
            // Subtle fabric seam on left edge of stripe
            buf.fillRect(x0, awningTop, 1, bodyH, hex: shadeHex)
            // Horizontal fold crease
            buf.fillRect(x0, flapStart - 1, sw, 1, hex: outline)

            // Scalloped rounded valence flap (tapered bottom corners for charming shopfront silhouette!)
            let flapH = max(2, flapBottom - flapStart + 1)
            for dy in 0..<flapH {
                let y = flapStart + dy
                let inset: Int
                if dy == flapH - 1 {
                    inset = 3
                } else if dy == flapH - 2 {
                    inset = 1
                } else {
                    inset = 0
                }
                let fx = x0 + inset
                let fw = max(0, sw - inset * 2)
                guard fw > 0 else { continue }

                if dy == flapH - 1 {
                    // Bottom chocolate outline + soft drop shadow 1px below
                    buf.fillRect(fx, y, fw, 1, hex: outline)
                    if y + 1 < h {
                        buf.blendRect(fx + 1, y + 1, max(0, fw - 2), 1, hex: outline, alpha: 0.28)
                    }
                } else {
                    buf.fillRect(fx, y, fw, 1, hex: mainHex)
                    if dy == 0 {
                        buf.fillRect(fx, y, fw, 1, hex: lightHex)
                    }
                    if dy == flapH - 2 {
                        buf.fillRect(fx + 1, y, max(0, fw - 2), 1, hex: trimHex)
                    }
                    // Left & right scallop border pixels
                    buf.fillRect(fx, y, 1, 1, hex: outline)
                    if fw > 1 {
                        buf.fillRect(fx + fw - 1, y, 1, 1, hex: outline)
                    }
                }
            }
        }

        return buf.makeCGImage()
    }

    // MARK: - 4. Golden Pixel Fish Coin Icon (16x16)

    /// Renders a crisp `16×16` transparent-background golden pixel dried-fish coin icon (`小鱼干币`)
    /// for price tags, balance badges, and purchase confirmation modals.
    public static func renderFishCoinCGImage() -> CGImage? {
        let buf = PixelBuffer(width: 16, height: 16)

        // Warm chocolate silhouette outline (cute plump fish facing left, flared forked tail on right!)
        // Dorsal fin bump
        buf.fillRect(5, 3, 4, 1, hex: outline)
        // Upper body outline
        buf.fillRect(3, 4, 7, 1, hex: outline)
        buf.fillRect(2, 5, 9, 1, hex: outline)
        buf.fillRect(1, 6, 11, 4, hex: outline)
        buf.fillRect(2, 10, 9, 1, hex: outline)
        buf.fillRect(3, 11, 7, 1, hex: outline)
        buf.fillRect(5, 12, 3, 1, hex: outline)
        // Forked tail outline on right
        buf.fillRect(11, 5, 3, 2, hex: outline)
        buf.fillRect(12, 4, 3, 2, hex: outline)
        buf.fillRect(11, 7, 3, 2, hex: outline)
        buf.fillRect(11, 9, 3, 2, hex: outline)
        buf.fillRect(12, 10, 3, 2, hex: outline)

        // Golden-amber fish body fill
        buf.fillRect(5, 4, 3, 1, hex: "#f59e0b")
        buf.fillRect(3, 5, 7, 1, hex: "#fbbf24")
        buf.fillRect(2, 6, 9, 4, hex: "#f59e0b")
        buf.fillRect(3, 10, 7, 1, hex: "#d97706")
        buf.fillRect(5, 11, 3, 1, hex: "#b45309")

        // Tail fin golden fill
        buf.fillRect(11, 7, 2, 2, hex: "#f59e0b")
        buf.fillRect(12, 5, 2, 2, hex: "#fbbf24")
        buf.fillRect(12, 9, 2, 2, hex: "#d97706")
        buf.fillRect(13, 5, 1, 1, hex: "#fef08a")

        // Luminous top highlight strip & glossy coin sheen
        buf.fillRect(4, 5, 5, 1, hex: "#fef08a")
        buf.fillRect(3, 6, 6, 1, hex: "#fde047")
        buf.fillRect(5, 7, 4, 1, hex: "#fbbf24")

        // Subtle gill & scale detail
        buf.fillRect(6, 7, 1, 2, hex: "#b45309")
        buf.fillRect(8, 7, 1, 1, hex: "#d97706")
        buf.fillRect(9, 8, 1, 1, hex: "#d97706")

        // Cute crisp pixel eye with white sparkle
        buf.fillRect(3, 7, 2, 2, hex: outline)
        buf.fillRect(3, 7, 1, 1, hex: "#ffffff")

        return buf.makeCGImage()
    }

    // MARK: - 5. Top Navigation Pixel Icons (14x14 Transparent Background)

    /// Renders crisp `14×14` transparent-background hand-crafted pixel icons for the
    /// warm-wood pixel game top navigation bar (`"room"`, `"hardware"`, `"petStudio"`,
    /// `"career"`, `"settings"`), using warm chocolate `#2b2026` outlines so every icon
    /// reads sharply on both light parchment and dark walnut backgrounds.
    public static func renderNavIconCGImage(id: String) -> CGImage? {
        let buf = PixelBuffer(width: 14, height: 14)

        switch id {
        case "room":
            // Warm terracotta pitched-roof cozy wooden cottage + glowing golden window
            // Chimney on upper right
            buf.fillRect(9, 1, 3, 4, hex: outline)
            buf.fillRect(10, 2, 1, 2, hex: "#b58052")
            // Pitched roof silhouette
            buf.fillRect(6, 1, 2, 1, hex: outline)
            buf.fillRect(4, 2, 6, 2, hex: outline)
            buf.fillRect(2, 4, 10, 2, hex: outline)
            buf.fillRect(1, 5, 12, 2, hex: outline)
            // Terracotta roof fill + warm highlight
            buf.fillRect(6, 2, 2, 1, hex: "#e06852")
            buf.fillRect(4, 3, 6, 1, hex: "#d65842")
            buf.fillRect(3, 4, 8, 2, hex: "#c94e3a")
            buf.fillRect(2, 5, 10, 1, hex: "#a83a28")
            // Cottage timber wall body
            buf.fillRect(2, 7, 10, 6, hex: outline)
            buf.fillRect(3, 7, 8, 5, hex: "#f5e6cf")
            buf.fillRect(3, 7, 8, 1, hex: "#dfd0b6") // Eave shadow
            // Warm oak door on left + glowing golden window on right
            buf.fillRect(4, 8, 3, 4, hex: "#855736")
            buf.fillRect(5, 9, 1, 3, hex: "#a8754e")
            buf.fillRect(8, 8, 2, 2, hex: "#fde047")
            buf.fillRect(8, 8, 1, 1, hex: "#fffbeb")

        case "hardware":
            // Retro dark-bezel oscilloscope / Apple Silicon monitor with glowing green/cyan waveform
            // Top & bottom golden chip pins
            for px in [4, 7, 10] {
                buf.fillRect(px, 1, 1, 2, hex: "#f59e0b")
                buf.fillRect(px, 11, 1, 2, hex: "#f59e0b")
            }
            // Outer dark metallic housing
            buf.fillRect(1, 2, 12, 10, hex: outline)
            buf.fillRect(2, 3, 10, 8, hex: "#475569")
            buf.fillRect(2, 3, 10, 1, hex: "#94a3b8")
            // Deep navy-emerald telemetry screen
            buf.fillRect(3, 4, 8, 6, hex: "#0f172a")
            // Crisp glowing live ECG / CPU pulse waveform
            buf.fillRect(3, 7, 2, 1, hex: "#38bdf8")
            buf.fillRect(5, 6, 1, 2, hex: "#4ade80")
            buf.fillRect(6, 5, 1, 3, hex: "#86efac")
            buf.fillRect(7, 7, 1, 2, hex: "#4ade80")
            buf.fillRect(8, 6, 1, 2, hex: "#38bdf8")
            buf.fillRect(9, 7, 2, 1, hex: "#38bdf8")
            // Tiny amber status dot
            buf.fillRect(10, 4, 1, 1, hex: "#facc15")

        case "petStudio":
            // Cute plump warm-orange / peach pixel paw print (4 separated 2x2 toe beans + wide heart pad!)
            // 4 separated toe bean outlines
            buf.fillRect(0, 4, 4, 4, hex: outline)
            buf.fillRect(3, 1, 4, 4, hex: outline)
            buf.fillRect(7, 1, 4, 4, hex: outline)
            buf.fillRect(10, 4, 4, 4, hex: outline)
            // Wide lower palm pad outline
            buf.fillRect(3, 6, 8, 6, hex: outline)
            buf.fillRect(2, 7, 10, 4, hex: outline)
            // Plump 2x2 peach-orange toe beans
            buf.fillRect(1, 5, 2, 2, hex: "#fb923c")
            buf.fillRect(4, 2, 2, 2, hex: "#fdba74")
            buf.fillRect(8, 2, 2, 2, hex: "#fdba74")
            buf.fillRect(11, 5, 2, 2, hex: "#fb923c")
            buf.fillRect(4, 2, 1, 1, hex: "#ffedd5")
            buf.fillRect(8, 2, 1, 1, hex: "#ffedd5")
            // Plump wide main paw pad fill + glossy top shine
            buf.fillRect(4, 7, 6, 4, hex: "#f97316")
            buf.fillRect(3, 8, 8, 2, hex: "#f97316")
            buf.fillRect(4, 7, 6, 1, hex: "#fb923c")
            buf.fillRect(5, 7, 3, 1, hex: "#ffedd5")
            buf.fillRect(4, 10, 6, 1, hex: "#c2410c")

        case "career":
            // Gleaming solid-gold honor medal with crimson top ribbon & sparkling star!
            // Crimson top ribbon
            buf.fillRect(4, 1, 6, 4, hex: outline)
            buf.fillRect(5, 1, 4, 3, hex: "#dc2626")
            buf.fillRect(6, 1, 2, 3, hex: "#f87171")
            // Golden octagonal medal disc outline
            buf.fillRect(4, 4, 6, 9, hex: outline)
            buf.fillRect(2, 6, 10, 5, hex: outline)
            buf.fillRect(3, 5, 8, 7, hex: outline)
            // Solid gold body
            buf.fillRect(4, 5, 6, 7, hex: "#f59e0b")
            buf.fillRect(3, 6, 8, 5, hex: "#f59e0b")
            buf.fillRect(4, 5, 6, 2, hex: "#fde047")
            buf.fillRect(4, 11, 6, 1, hex: "#b45309")
            // Sparkling white-gold star center
            buf.fillRect(6, 6, 2, 5, hex: "#fef08a")
            buf.fillRect(4, 8, 6, 1, hex: "#fef08a")
            buf.fillRect(6, 8, 2, 1, hex: "#ffffff")

        case "settings":
            // Retro brass-and-steel 8-tooth pixel gear!
            // Cardinal teeth (top, bottom, left, right)
            buf.fillRect(5, 1, 4, 12, hex: outline)
            buf.fillRect(1, 5, 12, 4, hex: outline)
            // Diagonal gear shoulders
            buf.fillRect(3, 3, 8, 8, hex: outline)
            buf.fillRect(2, 4, 10, 6, hex: outline)
            buf.fillRect(4, 2, 6, 10, hex: outline)
            // Brushed steel teeth & rim
            buf.fillRect(6, 2, 2, 10, hex: "#cbd5e1")
            buf.fillRect(2, 6, 10, 2, hex: "#cbd5e1")
            buf.fillRect(4, 4, 6, 6, hex: "#94a3b8")
            buf.fillRect(4, 3, 6, 1, hex: "#f8fafc")
            buf.fillRect(3, 5, 2, 2, hex: "#e2e8f0")
            // Warm golden brass inner hub + dark axle bore
            buf.fillRect(5, 5, 4, 4, hex: "#f59e0b")
            buf.fillRect(5, 5, 2, 2, hex: "#fef08a")
            buf.fillRect(6, 6, 2, 2, hex: outline)

        case "guardian":
            // Golden-rimmed emerald guardian pixel shield with warm golden paw gem in center!
            buf.fillRect(2, 1, 10, 7, hex: outline)
            buf.fillRect(3, 8, 8, 2, hex: outline)
            buf.fillRect(4, 10, 6, 2, hex: outline)
            buf.fillRect(6, 12, 2, 1, hex: outline)
            // Golden shield rim
            buf.fillRect(3, 2, 8, 6, hex: "#f59e0b")
            buf.fillRect(4, 8, 6, 2, hex: "#d97706")
            buf.fillRect(5, 10, 4, 1, hex: "#b45309")
            buf.fillRect(3, 2, 8, 1, hex: "#fef08a")
            // Lush emerald shield field
            buf.fillRect(4, 3, 6, 5, hex: "#10b981")
            buf.fillRect(5, 8, 4, 2, hex: "#059669")
            buf.fillRect(4, 3, 3, 2, hex: "#34d399")
            // Warm golden center paw dot + tiny toes
            buf.fillRect(5, 4, 1, 1, hex: "#fef08a")
            buf.fillRect(8, 4, 1, 1, hex: "#fef08a")
            buf.fillRect(6, 6, 2, 2, hex: "#fde047")

        default:
            buf.fillRect(4, 4, 6, 6, hex: outline)
            buf.fillRect(5, 5, 4, 4, hex: "#f59e0b")
        }

        return buf.makeCGImage()
    }

    // MARK: - 5B. Guardian & Focus Pixel Icons (16x16 Transparent Background)

    /// Renders crisp `16×16` transparent-background hand-crafted pixel icons for the
    /// Guardian & Focus console (`"shield"`, `"pomodoro"`, `"sound"`, `"floating"`, `"notch"`, `"flag"`).
    public static func renderGuardianIconCGImage(id: String) -> CGImage? {
        let buf = PixelBuffer(width: 16, height: 16)

        switch id {
        case "shield":
            // Gleaming gold-trimmed emerald guardian shield with cute golden paw print
            buf.fillRect(2, 1, 12, 8, hex: outline)
            buf.fillRect(3, 9, 10, 2, hex: outline)
            buf.fillRect(4, 11, 8, 2, hex: outline)
            buf.fillRect(6, 13, 4, 2, hex: outline)
            // Gold outer bevel
            buf.fillRect(3, 2, 10, 7, hex: "#f59e0b")
            buf.fillRect(4, 9, 8, 2, hex: "#d97706")
            buf.fillRect(5, 11, 6, 2, hex: "#b45309")
            buf.fillRect(7, 13, 2, 1, hex: "#b45309")
            buf.fillRect(3, 2, 10, 1, hex: "#fef08a")
            // Emerald interior
            buf.fillRect(4, 3, 8, 6, hex: "#10b981")
            buf.fillRect(5, 9, 6, 2, hex: "#059669")
            buf.fillRect(6, 11, 4, 1, hex: "#047857")
            buf.fillRect(4, 3, 4, 2, hex: "#34d399")
            // Golden pixel paw emblem
            buf.fillRect(5, 5, 1, 1, hex: "#fef08a")
            buf.fillRect(7, 4, 2, 1, hex: "#fef08a")
            buf.fillRect(10, 5, 1, 1, hex: "#fef08a")
            buf.fillRect(6, 6, 4, 3, hex: "#fde047")
            buf.fillRect(7, 6, 2, 1, hex: "#ffffff")

        case "pomodoro":
            // Plump glossy ruby-red pixel tomato timer with lush leafy green stem!
            // Green leaf crown
            buf.fillRect(6, 1, 4, 3, hex: outline)
            buf.fillRect(4, 2, 8, 3, hex: outline)
            buf.fillRect(7, 1, 2, 2, hex: "#16a34a")
            buf.fillRect(5, 3, 6, 2, hex: "#22c55e")
            buf.fillRect(6, 3, 4, 1, hex: "#86efac")
            // Plump round red tomato body
            buf.fillRect(4, 4, 8, 11, hex: outline)
            buf.fillRect(2, 5, 12, 9, hex: outline)
            buf.fillRect(1, 7, 14, 5, hex: outline)
            buf.fillRect(4, 5, 8, 9, hex: "#ef4444")
            buf.fillRect(3, 6, 10, 7, hex: "#ef4444")
            buf.fillRect(2, 7, 12, 5, hex: "#dc2626")
            // Top-left glossy shine & lower shading
            buf.fillRect(4, 6, 4, 2, hex: "#f87171")
            buf.fillRect(4, 6, 2, 1, hex: "#fecaca")
            buf.fillRect(4, 13, 8, 1, hex: "#991b1b")
            // Tiny cream timer dial notch on front
            buf.fillRect(7, 8, 2, 3, hex: "#fffbeb")
            buf.fillRect(8, 10, 2, 1, hex: "#fde047")

        case "sound":
            // Cozy walnut retro speaker on left + glowing emerald/amber pixel soundwaves on right!
            buf.fillRect(1, 2, 9, 12, hex: outline)
            buf.fillRect(2, 3, 7, 10, hex: "#855736")
            buf.fillRect(2, 3, 7, 1, hex: "#b58052")
            buf.fillRect(3, 4, 5, 8, hex: "#232630")
            // Mini tweeter + golden kevlar woofer
            buf.fillRect(5, 5, 1, 1, hex: "#cbd5e1")
            buf.fillRect(4, 7, 3, 4, hex: "#eab308")
            buf.fillRect(5, 8, 1, 2, hex: "#1e2028")
            // Twin curved pixel soundwaves
            buf.fillRect(11, 5, 1, 6, hex: "#34d399")
            buf.fillRect(10, 4, 1, 1, hex: "#6ee7b7")
            buf.fillRect(10, 11, 1, 1, hex: "#6ee7b7")
            buf.fillRect(14, 4, 1, 8, hex: "#fbbf24")
            buf.fillRect(13, 3, 1, 1, hex: "#fef08a")
            buf.fillRect(13, 12, 1, 1, hex: "#fef08a")

        case "floating":
            // Charming miniature floating pixel window frame with peeking warm orange pet!
            buf.fillRect(1, 2, 14, 12, hex: outline)
            buf.fillRect(2, 3, 12, 10, hex: "#faf3e3")
            // Golden wood title bar + traffic dots
            buf.fillRect(2, 3, 12, 3, hex: "#855736")
            buf.fillRect(3, 4, 1, 1, hex: "#f87171")
            buf.fillRect(5, 4, 1, 1, hex: "#facc15")
            buf.fillRect(7, 4, 1, 1, hex: "#4ade80")
            // Cute mini orange cat peeking inside floating window!
            buf.fillRect(5, 7, 2, 2, hex: "#f97316")
            buf.fillRect(9, 7, 2, 2, hex: "#f97316")
            buf.fillRect(4, 8, 8, 5, hex: "#f59e0b")
            buf.fillRect(5, 10, 1, 1, hex: outline)
            buf.fillRect(10, 10, 1, 1, hex: outline)
            buf.fillRect(7, 11, 2, 1, hex: "#fffbeb")

        case "notch":
            // Sleek MacBook top display bezel with centered pill notch & peeking pixel companion!
            buf.fillRect(1, 2, 14, 11, hex: outline)
            buf.fillRect(2, 3, 12, 9, hex: "#38bdf8")
            buf.fillRect(2, 3, 12, 4, hex: "#0284c7")
            // Centered dark camera notch pill extending down from top bezel
            buf.fillRect(4, 2, 8, 5, hex: "#14161e")
            buf.fillRect(5, 7, 6, 1, hex: "#14161e")
            // Tiny golden pixel companion eyes & glow inside notch!
            buf.fillRect(6, 4, 1, 2, hex: "#fde047")
            buf.fillRect(9, 4, 1, 2, hex: "#fde047")
            // Subtle status bar glow on bottom of mini display
            buf.fillRect(3, 10, 4, 1, hex: "#e0f2fe")
            buf.fillRect(10, 10, 3, 1, hex: "#4ade80")

        case "flag":
            // Celebratory crimson & gold victory pennant flag waving on wooden pole!
            buf.fillRect(2, 1, 3, 14, hex: outline)
            buf.fillRect(3, 2, 1, 12, hex: "#b58052")
            buf.fillRect(2, 1, 3, 2, hex: "#fde047")
            // Waving crimson pennant
            buf.fillRect(5, 2, 10, 8, hex: outline)
            buf.fillRect(5, 3, 8, 6, hex: "#ef4444")
            buf.fillRect(5, 3, 8, 2, hex: "#f87171")
            buf.fillRect(12, 4, 2, 4, hex: "#dc2626")
            // Bright golden victory star in center
            buf.fillRect(8, 4, 2, 4, hex: "#fef08a")
            buf.fillRect(7, 5, 4, 2, hex: "#fef08a")
            buf.fillRect(8, 5, 2, 2, hex: "#ffffff")

        default:
            buf.fillRect(4, 4, 8, 8, hex: outline)
            buf.fillRect(5, 5, 6, 6, hex: "#f59e0b")
        }

        return buf.makeCGImage()
    }

    // MARK: - 5C. Transparent Desktop Floating Pet Sprite (72x48 · 11 Rich Playful Actions!)

    /// Renders a crisp `7×7` rounded coral-red pixel yarn ball with rotating diagonal wool windings,
    /// bright specular dot, and a trailing wavy yarn tail (`fillRect` only — 100% transparent outside).
    private static func drawPixelYarnBall(
        _ buf: PixelBuffer,
        bx: Int,
        by: Int,
        rot: Int,
        trailDir: Int,
        tick: Int
    ) {
        let dir = trailDir >= 0 ? 1 : -1
        let wave = ((tick / 3) % 2 == 0) ? 0 : 1

        // Waving trailing yarn string behind the ball's movement direction
        let tStart = dir > 0 ? (bx + 6) : (bx - 1)
        buf.fillRect(tStart, by + 5, 1, 1, hex: "#e11d48")
        buf.fillRect(tStart + dir * 1, by + 5 + wave, 1, 1, hex: "#fb7185")
        buf.fillRect(tStart + dir * 2, by + 4 + wave, 1, 1, hex: "#fb7185")
        buf.fillRect(tStart + dir * 3, by + 4 + (1 - wave), 1, 1, hex: "#fda4af")
        buf.fillRect(tStart + dir * 4, by + 5 - wave, 1, 1, hex: "#fda4af")

        // Rounded 7×7 warm-chocolate outline circle
        buf.fillRect(bx + 2, by, 3, 7, hex: outline)
        buf.fillRect(bx + 1, by + 1, 5, 5, hex: outline)
        buf.fillRect(bx, by + 2, 7, 3, hex: outline)

        // Core coral-red yarn fill + lower shading crescent
        buf.fillRect(bx + 2, by + 1, 3, 5, hex: "#ef4444")
        buf.fillRect(bx + 1, by + 2, 5, 3, hex: "#ef4444")
        buf.fillRect(bx + 2, by + 5, 3, 1, hex: "#b91c1c")
        buf.fillRect(bx + 4, by + 4, 2, 1, hex: "#dc2626")

        // 4-frame rotating diagonal wool wrap stripes so rolling spin is unmistakably visible!
        switch ((rot % 4) + 4) % 4 {
        case 0:
            buf.fillRect(bx + 2, by + 1, 1, 1, hex: "#fca5a5")
            buf.fillRect(bx + 3, by + 2, 1, 1, hex: "#fed7aa")
            buf.fillRect(bx + 4, by + 3, 1, 1, hex: "#fca5a5")
            buf.fillRect(bx + 1, by + 3, 2, 1, hex: "#b91c1c")
            buf.fillRect(bx + 3, by + 4, 1, 1, hex: "#b91c1c")
        case 1:
            buf.fillRect(bx + 3, by + 1, 1, 1, hex: "#fed7aa")
            buf.fillRect(bx + 3, by + 2, 1, 2, hex: "#fca5a5")
            buf.fillRect(bx + 2, by + 4, 1, 1, hex: "#fed7aa")
            buf.fillRect(bx + 1, by + 2, 1, 1, hex: "#b91c1c")
            buf.fillRect(bx + 5, by + 3, 1, 1, hex: "#b91c1c")
        case 2:
            buf.fillRect(bx + 4, by + 1, 1, 1, hex: "#fca5a5")
            buf.fillRect(bx + 3, by + 2, 1, 1, hex: "#fed7aa")
            buf.fillRect(bx + 2, by + 3, 1, 1, hex: "#fca5a5")
            buf.fillRect(bx + 1, by + 4, 1, 1, hex: "#fed7aa")
            buf.fillRect(bx + 4, by + 3, 2, 1, hex: "#b91c1c")
        default:
            buf.fillRect(bx + 1, by + 3, 5, 1, hex: "#fed7aa")
            buf.fillRect(bx + 2, by + 2, 2, 1, hex: "#fca5a5")
            buf.fillRect(bx + 3, by + 4, 2, 1, hex: "#b91c1c")
        }

        // Crisp 1×1 glossy yarn specular highlight
        buf.fillRect(bx + 2, by + 1, 1, 1, hex: "#fff1f2")
    }

    /// Renders a crisp `72×48` transparent-background animated full-body pixel pet for the
    /// Desktop Floating Pet panel (NEVER writes opaque backdrop pixels!).
    /// Supports all 16 `FloatingPetAction` modes including the choreographed 4-phase `.playingBall`
    /// yarn ball animation, `.strollAndRest`, and live hardware/work/slacking modes.
    public static func renderFloatingPetCGImage(
        genome: PetGenome,
        state: PetActivityState,
        wearingHeadphones: Bool = false,
        tick: Int = 0,
        isCelebrating: Bool = false,
        isPetted: Bool = false,
        isSleeping: Bool = false,
        action: FloatingPetAction = .idle
    ) -> CGImage? {
        let buf = PixelBuffer(width: 72, height: 48)
        renderFloatingPetIntoBuffer(
            buf,
            genome: genome,
            state: state,
            wearingHeadphones: wearingHeadphones,
            tick: tick,
            isCelebrating: isCelebrating,
            isPetted: isPetted,
            isSleeping: isSleeping,
            action: action
        )
        return buf.makeCGImage()
    }

    /// Zero-allocation entry point that clears and renders the `72×48` transparent desktop floating pet
    /// directly into a caller-reused `PixelBuffer` (for double-buffered `IOSurface` blitting with zero `CGImage` churn).
    public static func renderFloatingPetIntoBuffer(
        _ buf: PixelBuffer,
        genome: PetGenome,
        state: PetActivityState,
        wearingHeadphones: Bool = false,
        tick: Int = 0,
        isCelebrating: Bool = false,
        isPetted: Bool = false,
        isSleeping: Bool = false,
        action: FloatingPetAction = .idle
    ) {
        buf.clear()

        // Resolve effective action priority: sleep > celebrate > explicit action > live hardware/work state > music > idle
        let effectiveAction: FloatingPetAction
        if isSleeping || action == .curledNap {
            effectiveAction = .curledNap
        } else if isCelebrating || action == .celebrateFlag {
            effectiveAction = .celebrateFlag
        } else if action != .idle {
            effectiveAction = action
        } else {
            switch state {
            case .overheatOrMemAlert:
                effectiveAction = .overheatAlert
            case .aiCoding:
                effectiveAction = .aiCoding
            case .localLLM:
                effectiveAction = .localLLM
            case .heavyBuild:
                effectiveAction = .heavyBuild
            case .watchingVideo:
                effectiveAction = .watchingVideo
            case .musicPlaying:
                effectiveAction = .listeningMusic
            default:
                effectiveAction = wearingHeadphones ? .listeningMusic : .idle
            }
        }

        // Compose focus/music headphones gracefully (suppressed during nap, hard-hat build, or ice-pack overheat!)
        var renderGenome = genome
        let suppressHeadphones = effectiveAction == .curledNap
            || effectiveAction == .heavyBuild
            || effectiveAction == .overheatAlert
        let showFocusHeadphones = !suppressHeadphones
            && (effectiveAction == .listeningMusic || wearingHeadphones || state == .musicPlaying)
        let drawSideEarCupsOnly = showFocusHeadphones
            && (genome.accessories.headwear != .none && genome.accessories.headwear != .headphones)
        if suppressHeadphones && renderGenome.accessories.headwear == .headphones {
            renderGenome.accessories.headwear = .none
        } else if showFocusHeadphones && genome.accessories.headwear == .none {
            renderGenome.accessories.headwear = .headphones
        }

        let groundY = 44
        var earCupAnchorX = 36
        var earCupAnchorY = groundY - 24

        // MARK: Dedicated Choreographed Quadruped Actions (.playingBall & .strollAndRest)

        if effectiveAction == .playingBall {
            // 48-tick 4-phase yarn ball loop at 10fps (~4.8s per playful volley!)
            let phaseTick = ((tick % 48) + 48) % 48
            var petX = 20
            var stance: PetSpriteRenderer.FloatingPlayStance = .crouchStalk
            var lookDx = 1
            var lookDy = 1

            // Compute ball arc, bounce, rotation & trailing direction
            var bx = 38
            var by = 37
            var rot = 0
            var trailDir = 1
            var landingDustAtX: Int? = nil

            if phaseTick < 10 {
                // Phase 1: Crouch & Stalk — eyes locked onto yarn ball, tail flicking eagerly
                petX = 20
                stance = .crouchStalk
                lookDx = 1
                lookDy = 1
                bx = 38 + ((phaseTick / 5) % 2 == 1 ? 1 : 0)
                by = 37
                rot = 0
                trailDir = 1
            } else if phaseTick < 18 {
                // Phase 2: Forward Lunge & Paw Bat — lunges forward, swats yarn ball into flight + dust puffs!
                let lt = phaseTick - 10 // 0..<8
                petX = lt < 2 ? 22 : (lt < 7 ? 24 : 23)
                stance = .pawBat
                lookDx = 1
                lookDy = 0
                if lt < 2 {
                    bx = 38
                    by = 37
                    rot = 0
                    trailDir = 1
                } else {
                    // Launch parabolic arc right after paw strike at lt == 2!
                    let u = Double(lt - 2) / 10.0 // 0.0 -> 0.5
                    bx = 38 + Int(round(u * 20.0))
                    by = 37 - Int(round(4.0 * u * (1.0 - u) * 14.0))
                    rot = (phaseTick / 2) % 4
                    trailDir = -1
                }
            } else if phaseTick < 36 {
                // Phase 3: Parabolic Arc -> Two Crisp Bounces -> Gentle Roll Back!
                petX = 22
                stance = .watchHop
                lookDx = 1
                if phaseTick < 22 {
                    let u = Double(phaseTick - 12) / 10.0 // 0.6 -> 0.9
                    bx = 38 + Int(round(u * 20.0))
                    by = 37 - Int(round(4.0 * u * (1.0 - u) * 14.0))
                    rot = (phaseTick / 2) % 4
                    trailDir = -1
                } else if phaseTick < 28 {
                    // First crisp bounce on right side!
                    let u = Double(phaseTick - 22) / 6.0
                    bx = 58 + Int(round(u * 4.0))
                    by = 37 - Int(round(4.0 * u * (1.0 - u) * 7.0))
                    rot = (phaseTick / 2) % 4
                    trailDir = -1
                    if phaseTick == 22 || phaseTick == 23 { landingDustAtX = 58 }
                } else if phaseTick < 32 {
                    // Second tiny hop + gentle deceleration
                    let u = Double(phaseTick - 28) / 4.0
                    bx = 62 - Int(round(u * 1.0))
                    by = 37 - Int(round(4.0 * u * (1.0 - u) * 3.0))
                    rot = (phaseTick / 2) % 4
                    trailDir = -1
                    if phaseTick == 28 || phaseTick == 29 { landingDustAtX = 62 }
                } else {
                    // Gentle roll back toward pet
                    let u = Double(phaseTick - 32) / 8.0 // 0.0 -> 0.5
                    bx = 61 - Int(round(u * 23.0))
                    by = 37
                    rot = (4 - ((phaseTick - 32) / 2) % 4) % 4
                    trailDir = 1
                }
                lookDy = by < 31 ? -1 : 0
            } else {
                // Phase 4: Happy Catch & Gentle Tap!
                let ct = phaseTick - 36 // 0..<12
                petX = ct < 9 ? 23 : 21
                stance = .happyCatch
                lookDx = 1
                lookDy = 1
                if phaseTick < 40 {
                    let u = Double(phaseTick - 32) / 8.0 // 0.5 -> 0.875
                    bx = 61 - Int(round(u * 23.0))
                    by = 37
                    rot = (4 - ((phaseTick - 32) / 2) % 4) % 4
                    trailDir = 1
                } else {
                    bx = 38 + (phaseTick == 41 || phaseTick == 42 ? 1 : 0)
                    by = 37 - (phaseTick == 41 ? 1 : 0)
                    rot = phaseTick == 41 ? 1 : 0
                    trailDir = 1
                }
            }

            PetSpriteRenderer.drawFloatingPlayStance(
                buf,
                x: petX,
                y: groundY,
                genome: renderGenome,
                tick: tick,
                facing: 1,
                stance: stance,
                lookDx: lookDx,
                lookDy: lookDy
            )
            earCupAnchorX = petX + 7
            earCupAnchorY = groundY - 22

            // Draw detailed 7×7 spinning pixel yarn ball + waving tail
            drawPixelYarnBall(buf, bx: bx, by: by, rot: rot, trailDir: trailDir, tick: tick)

            // Phase 2 paw-strike dust puffs near hind paw & strike zone
            if phaseTick >= 12 && phaseTick <= 16 {
                let drift = phaseTick - 12
                buf.fillRect(10 - drift / 2, 42 - drift / 2, 2, 2, hex: "#f5e6d0")
                buf.fillRect(35 + drift / 2, 42 - drift / 3, 2, 2, hex: "#fffbeb")
            }

            // Phase 3 bounce impact tiny dust puffs
            if let dustX = landingDustAtX {
                buf.fillRect(dustX - 2, 42, 2, 2, hex: "#f5e6d0")
                buf.fillRect(dustX + 7, 42, 2, 2, hex: "#f5e6d0")
            }

            // Phase 4 joyful catch star sparkles above head!
            if phaseTick >= 38 && phaseTick <= 46 {
                let tw = (phaseTick / 2) % 2
                let stars: [(Int, Int, String)] = [
                    (petX + 14, 12 + tw, "#fde047"),
                    (petX - 4, 14 - tw, "#fef08a"),
                    (petX + 20, 21 - tw, "#fb7185")
                ]
                for (sx, sy, col) in stars {
                    buf.fillRect(sx, sy - 2, 1, 5, hex: col)
                    buf.fillRect(sx - 2, sy, 5, 1, hex: col)
                    buf.fillRect(sx, sy, 1, 1, hex: "#ffffff")
                }
            }
        } else if effectiveAction == .strollAndRest {
            // Walk right (0..<26) -> Stop & curious sniff (26..<36) -> Walk left (36..<64) -> Crouch (64..<74) -> Cozy Lie Down (74+)
            let t = max(0, tick)
            if t < 26 {
                let walkX = 22 + (t * 28) / 25
                PetSpriteRenderer.drawFloatingWalkPose(
                    buf,
                    x: walkX,
                    y: groundY,
                    genome: renderGenome,
                    tick: t,
                    facing: 1
                )
                earCupAnchorX = walkX + 7
                earCupAnchorY = groundY - 22
                // Tiny delicate trailing paw dust dot every few steps
                if (t % 6) < 2 {
                    buf.fillRect(max(2, walkX - 11), 43, 2, 1, hex: "#f5e6d0")
                }
            } else if t < 36 {
                // Stop & curiously look around / sniff before turning back!
                let sniffFacing = t < 31 ? 1 : -1
                PetSpriteRenderer.drawFloatingPlayStance(
                    buf,
                    x: 50,
                    y: groundY,
                    genome: renderGenome,
                    tick: t,
                    facing: sniffFacing,
                    stance: .alertSniff,
                    lookDx: sniffFacing,
                    lookDy: t < 31 ? -1 : 0
                )
                earCupAnchorX = 50 + sniffFacing * 7
                earCupAnchorY = groundY - 22
                // Subtle curious pixel sparkle floating cleanly above nose when sniffing
                if t >= 28 && t <= 33 {
                    let sx = sniffFacing > 0 ? 67 : 31
                    let sy = 15 - ((t / 2) % 2)
                    buf.fillRect(sx, sy, 1, 3, hex: "#fde047")
                    buf.fillRect(sx - 1, sy + 1, 3, 1, hex: "#fef08a")
                }
            } else if t < 64 {
                let walkX = 50 - ((t - 36) * 24) / 27
                PetSpriteRenderer.drawFloatingWalkPose(
                    buf,
                    x: walkX,
                    y: groundY,
                    genome: renderGenome,
                    tick: t,
                    facing: -1
                )
                earCupAnchorX = walkX - 7
                earCupAnchorY = groundY - 22
                if (t % 6) < 2 {
                    buf.fillRect(min(69, walkX + 10), 43, 2, 1, hex: "#f5e6d0")
                }
            } else if t < 74 {
                // Smooth halfway crouch & turn gently forward before lying down
                let settleFacing = t < 69 ? -1 : 1
                let settleX = t < 69 ? 28 : 31
                PetSpriteRenderer.drawFloatingPlayStance(
                    buf,
                    x: settleX,
                    y: groundY,
                    genome: renderGenome,
                    tick: t,
                    facing: settleFacing,
                    stance: .settleCrouch,
                    lookDx: settleFacing,
                    lookDy: 1
                )
                earCupAnchorX = settleX + settleFacing * 7
                earCupAnchorY = groundY - 19
            } else {
                // Cozy grounded lying-down rest (natural slow blinks, chest breathing & lazy tail tip sway!)
                let lieX = 32
                PetSpriteRenderer.drawFloatingLieDownPose(
                    buf,
                    x: lieX,
                    y: groundY,
                    genome: renderGenome,
                    tick: t,
                    facing: 1
                )
                earCupAnchorX = lieX + 7
                earCupAnchorY = groundY - 16
            }
        } else {
            // MARK: Centered Sitting / Classic Actions (cx = 36 inside 72×48 canvas!)
            var cx = 36
            var bobY = 0
            var flipHead = false

            switch effectiveAction {
            case .curledNap:
                bobY = (tick / 22) % 2 == 0 ? 0 : 1
            case .celebrateFlag:
                bobY = (tick / 6) % 2 == 0 ? -3 : -1
            case .listeningMusic:
                cx = 36 + ((tick / 10) % 2 == 0 ? -1 : 1)
                bobY = (tick / 5) % 2 == 0 ? -1 : 0
            case .sippingCoffee:
                bobY = (tick / 16) % 2 == 0 ? 0 : -1
            case .chasingButterfly:
                cx = 36 + Int(round(sin(Double(tick) * 0.18) * 3.0))
                bobY = (tick / 7) % 2 == 0 ? -2 : 0
            case .stretchYawn:
                bobY = (tick / 14) % 2 == 0 ? -1 : 0
            case .happySpin:
                bobY = (tick / 5) % 2 == 0 ? -3 : -1
                flipHead = (tick / 8) % 2 == 1
            case .snackTime:
                bobY = (tick / 7) % 2 == 0 ? 0 : -1
            case .aiCoding:
                bobY = (tick / 3) % 2 == 0 ? -2 : -1
            case .localLLM:
                bobY = -3 - ((tick / 6) % 2)
            case .heavyBuild:
                cx = 31
                bobY = (tick / 4) % 2 == 0 ? -1 : 0
            case .watchingVideo:
                bobY = (tick / 7) % 2 == 0 ? 0 : -1
            case .overheatAlert:
                cx = 36 + ((tick % 4 < 2) ? 0 : 1)
                bobY = (tick / 4) % 2 == 0 ? 0 : -1
            case .idle, .playingBall, .strollAndRest:
                bobY = isPetted ? ((tick / 5) % 2 == 0 ? -2 : 0) : ((tick / 14) % 2 == 0 ? 0 : -1)
            }

            let baseY = groundY + bobY
            let isHappy = isPetted
                || effectiveAction == .sippingCoffee
                || effectiveAction == .happySpin
                || effectiveAction == .snackTime
                || effectiveAction == .celebrateFlag
                || effectiveAction == .watchingVideo
            let isYawn = (effectiveAction == .stretchYawn)
            let isLookUp = (effectiveAction == .chasingButterfly)
            let isBlink = (effectiveAction == .idle && !isPetted && (tick % 68) > 64)

            PetSpriteRenderer.drawShowcasePose(
                buf,
                x: cx,
                y: baseY,
                genome: renderGenome,
                tick: tick,
                sleeping: effectiveAction == .curledNap,
                happy: isHappy,
                yawn: isYawn,
                lookUp: isLookUp,
                blink: isBlink,
                flip: flipHead,
                visor: effectiveAction == .aiCoding,
                glowEyes: effectiveAction == .localLLM,
                hardHat: effectiveAction == .heavyBuild,
                icePack: effectiveAction == .overheatAlert
            )
            earCupAnchorX = cx
            earCupAnchorY = baseY - 24

            // Equipped handProp tucked on open left paw side during calm idle / listening
            if (effectiveAction == .idle || effectiveAction == .listeningMusic) && !isCelebrating {
                let px = cx - 22
                let py = baseY - 8
                switch genome.accessories.handProp {
                case .none:
                    break
                case .coffeeCup:
                    buf.fillRect(px, py, 7, 7, hex: outline)
                    buf.fillRect(px + 1, py + 1, 5, 5, hex: "#faf3e6")
                    buf.fillRect(px + 2, py + 1, 3, 1, hex: "#6b3e22")
                    buf.fillRect(px + 1, py + 3, 5, 1, hex: "#d97757")
                case .matchaBowl:
                    buf.fillRect(px, py + 1, 8, 6, hex: outline)
                    buf.fillRect(px + 1, py + 2, 6, 4, hex: "#5c6e58")
                    buf.fillRect(px + 2, py + 2, 4, 2, hex: "#86efac")
                case .driedFish:
                    buf.fillRect(px, py + 3, 9, 4, hex: outline)
                    buf.fillRect(px + 1, py + 4, 5, 2, hex: "#f59e0b")
                    buf.fillRect(px + 2, py + 4, 2, 1, hex: "#fef08a")
                    buf.fillRect(px + 6, py + 3, 2, 4, hex: "#d97706")
                case .miniDriver:
                    buf.fillRect(px + 2, py, 4, 5, hex: outline)
                    buf.fillRect(px + 3, py + 1, 2, 3, hex: "#ef4444")
                    buf.fillRect(px + 3, py + 5, 2, 3, hex: "#cbd5e1")
                }
            }

            // Action-specific props & particle FX (pure transparent alpha!)
            switch effectiveAction {
            case .listeningMusic:
                let n1 = (tick / 8) % 3
                let n2 = ((tick + 4) / 8) % 3
                let rx = cx + 16
                let ry = 10 - n1
                buf.fillRect(rx, ry, 7, 2, hex: "#f59e0b")
                buf.fillRect(rx, ry, 2, 6, hex: "#f59e0b")
                buf.fillRect(rx + 5, ry, 2, 6, hex: "#f59e0b")
                buf.fillRect(rx - 1, ry + 5, 3, 3, hex: "#fde047")
                buf.fillRect(rx + 4, ry + 5, 3, 3, hex: "#fde047")
                let lx = cx - 22
                let ly = 14 - n2
                buf.fillRect(lx + 1, ly, 4, 2, hex: "#fb7185")
                buf.fillRect(lx + 1, ly, 2, 6, hex: "#fb7185")
                buf.fillRect(lx, ly + 5, 3, 2, hex: "#fda4af")
                buf.fillRect(cx + 19, 22 - n2, 2, 4, hex: "#34d399")
                buf.fillRect(cx + 18, 25 - n2, 3, 2, hex: "#6ee7b7")

            case .sippingCoffee:
                let mx = cx - 4
                let my = baseY - 11
                let isMatcha = (genome.accessories.handProp == .matchaBowl)
                if isMatcha {
                    buf.fillRect(mx - 1, my + 2, 10, 7, hex: outline)
                    buf.fillRect(mx, my + 3, 8, 5, hex: "#5c6e58")
                    buf.fillRect(mx + 1, my + 3, 6, 2, hex: "#86efac")
                    buf.fillRect(mx + 1, my + 7, 6, 1, hex: "#3f4d3c")
                } else {
                    buf.fillRect(mx, my + 1, 9, 8, hex: outline)
                    buf.fillRect(mx + 9, my + 3, 2, 4, hex: outline)
                    buf.fillRect(mx + 9, my + 4, 1, 2, hex: "#faf3e6")
                    buf.fillRect(mx + 1, my + 2, 7, 6, hex: "#faf3e6")
                    buf.fillRect(mx + 2, my + 2, 5, 1, hex: "#6b3e22")
                    buf.fillRect(mx + 1, my + 5, 7, 2, hex: "#d97757")
                }
                let sLift = (tick / 8) % 3
                buf.fillRect(cx + 13, 16 - sLift, 2, 2, hex: "#fffbeb")
                buf.fillRect(cx + 15, 11 - sLift, 2, 2, hex: "#ffffff")
                buf.fillRect(cx - 15, 15 - (sLift % 2), 2, 2, hex: "#fef08a")
                buf.fillRect(cx - 20, 10, 1, 3, hex: "#fde047")
                buf.fillRect(cx - 21, 11, 3, 1, hex: "#fde047")

            case .chasingButterfly:
                let angle = Double(tick) * 0.20
                let bx = 34 + Int(round(sin(angle) * 16.0))
                let by = 7 + Int(round(cos(angle * 2.0) * 3.0))
                let wingsUp = (tick / 4) % 2 == 0
                buf.fillRect(bx + 2, by + 1, 2, 5, hex: outline)
                if wingsUp {
                    buf.fillRect(bx - 1, by - 1, 4, 4, hex: outline)
                    buf.fillRect(bx + 3, by - 1, 4, 4, hex: outline)
                    buf.fillRect(bx, by, 2, 2, hex: "#38bdf8")
                    buf.fillRect(bx + 4, by, 2, 2, hex: "#38bdf8")
                    buf.fillRect(bx, by, 1, 1, hex: "#fef08a")
                    buf.fillRect(bx + 5, by, 1, 1, hex: "#fef08a")
                } else {
                    buf.fillRect(bx - 2, by + 1, 4, 4, hex: outline)
                    buf.fillRect(bx + 4, by + 1, 4, 4, hex: outline)
                    buf.fillRect(bx - 1, by + 2, 2, 2, hex: "#7dd3fc")
                    buf.fillRect(bx + 5, by + 2, 2, 2, hex: "#7dd3fc")
                    buf.fillRect(bx - 1, by + 2, 1, 1, hex: "#fde047")
                    buf.fillRect(bx + 6, by + 2, 1, 1, hex: "#fde047")
                }
                buf.fillRect(14, 15, 2, 2, hex: "#fde047")
                buf.fillRect(56, 14, 2, 2, hex: "#7dd3fc")

            case .stretchYawn:
                let pawCol = genome.markings.whitePaws ? "#faf7f2" : genome.palette.primaryFur
                buf.fillRect(cx - 14, baseY - 4, 5, 4, hex: outline)
                buf.fillRect(cx - 13, baseY - 3, 3, 2, hex: pawCol)
                buf.fillRect(cx + 9, baseY - 4, 5, 4, hex: outline)
                buf.fillRect(cx + 10, baseY - 3, 3, 2, hex: pawCol)
                let cy = 12 - ((tick / 10) % 2)
                buf.fillRect(cx + 15, cy, 8, 6, hex: outline)
                buf.fillRect(cx + 14, cy + 1, 10, 4, hex: outline)
                buf.fillRect(cx + 16, cy + 1, 6, 4, hex: "#fffbeb")
                buf.fillRect(cx + 15, cy + 2, 8, 2, hex: "#fef3c7")
                buf.fillRect(cx + 13, cy + 6, 2, 2, hex: "#fffbeb")

            case .happySpin:
                let tw = (tick / 6) % 2
                let starPts: [(Int, Int, String)] = [
                    (cx - 20, 10 + tw, "#fde047"),
                    (cx + 20, 11 - tw, "#facc15"),
                    (cx - 18, 29 - tw, "#fb7185"),
                    (cx + 19, 28 + tw, "#38bdf8"),
                    (cx, 4 + tw, "#fef08a")
                ]
                for (sx, sy, col) in starPts {
                    buf.fillRect(sx, sy - 2, 1, 5, hex: col)
                    buf.fillRect(sx - 2, sy, 5, 1, hex: col)
                    buf.fillRect(sx, sy, 1, 1, hex: "#ffffff")
                }

            case .curledNap:
                let drift = (tick / 12) % 3
                let z1x = cx + 11
                let z1y = 14 - drift
                buf.fillRect(z1x - 1, z1y - 1, 5, 5, hex: outline)
                buf.fillRect(z1x, z1y, 3, 1, hex: "#bae6fd")
                buf.fillRect(z1x + 1, z1y + 1, 1, 1, hex: "#bae6fd")
                buf.fillRect(z1x, z1y + 2, 3, 1, hex: "#bae6fd")

                let z2x = cx + 17
                let z2y = 6 - drift
                buf.fillRect(z2x - 1, z2y - 1, 6, 7, hex: outline)
                buf.fillRect(z2x, z2y, 4, 1, hex: "#fef08a")
                buf.fillRect(z2x + 2, z2y + 1, 1, 1, hex: "#fef08a")
                buf.fillRect(z2x + 1, z2y + 2, 1, 1, hex: "#fef08a")
                buf.fillRect(z2x, z2y + 3, 1, 1, hex: "#fef08a")
                buf.fillRect(z2x, z2y + 4, 4, 1, hex: "#fef08a")

            case .snackTime:
                let nibble = (tick / 6) % 2
                let tx = cx - 6
                let ty = baseY - 9 - nibble
                switch genome.species {
                case .dog:
                    buf.fillRect(tx, ty, 4, 6, hex: outline)
                    buf.fillRect(tx + 9, ty, 4, 6, hex: outline)
                    buf.fillRect(tx + 2, ty + 1, 9, 4, hex: outline)
                    buf.fillRect(tx + 1, ty + 1, 2, 4, hex: "#faf5eb")
                    buf.fillRect(tx + 10, ty + 1, 2, 4, hex: "#faf5eb")
                    buf.fillRect(tx + 2, ty + 2, 9, 2, hex: "#ffffff")
                case .capybara:
                    buf.fillRect(tx + 2, ty, 9, 6, hex: outline)
                    buf.fillRect(tx + 3, ty + 1, 7, 4, hex: "#f97316")
                    buf.fillRect(tx + 4, ty + 1, 5, 2, hex: "#fb923c")
                    buf.fillRect(tx + 4, ty + 1, 2, 1, hex: "#ffedd5")
                    buf.fillRect(tx + 6, ty - 1, 2, 1, hex: "#4ade80")
                case .cat, .redPanda:
                    buf.fillRect(tx + 1, ty + 1, 9, 5, hex: outline)
                    buf.fillRect(tx + 9, ty, 4, 7, hex: outline)
                    buf.fillRect(tx + 2, ty + 2, 7, 3, hex: "#f59e0b")
                    buf.fillRect(tx + 3, ty + 2, 4, 1, hex: "#fef08a")
                    buf.fillRect(tx + 10, ty + 1, 2, 5, hex: "#d97706")
                }
                buf.fillRect(cx + 12, baseY - 13 + nibble, 2, 2, hex: "#fde047")
                buf.fillRect(cx - 13, baseY - 12 - nibble, 2, 2, hex: "#fbbf24")
                buf.fillRect(cx + 15, baseY - 9, 1, 1, hex: "#fffbeb")

            case .celebrateFlag:
                let fx = cx + 12
                let fy = 10 + bobY
                buf.fillRect(fx, fy, 3, 24, hex: outline)
                buf.fillRect(fx + 1, fy + 1, 1, 22, hex: "#c9965d")
                buf.fillRect(fx, fy, 3, 2, hex: "#fde047")
                let wave = (tick / 6) % 2
                buf.fillRect(fx + 2, fy + 1 + wave, 11, 8, hex: outline)
                buf.fillRect(fx + 3, fy + 2 + wave, 9, 6, hex: "#ef4444")
                buf.fillRect(fx + 3, fy + 2 + wave, 9, 2, hex: "#f87171")
                buf.fillRect(fx + 6, fy + 3 + wave, 3, 4, hex: "#fef08a")
                buf.fillRect(fx + 5, fy + 4 + wave, 5, 2, hex: "#fef08a")
                buf.fillRect(fx + 7, fy + 4 + wave, 1, 2, hex: "#ffffff")
                let fall = (tick / 5) % 4
                buf.fillRect(cx - 20, 7 + fall, 2, 2, hex: "#facc15")
                buf.fillRect(cx - 13, 4 + ((fall + 1) % 4), 2, 2, hex: "#fb7185")
                buf.fillRect(cx + 17, 4 + ((fall + 2) % 4), 2, 2, hex: "#38bdf8")
                buf.fillRect(cx + 24, 10 + fall, 2, 2, hex: "#4ade80")
                buf.fillRect(cx - 23, 17 + ((fall + 2) % 4), 2, 2, hex: "#c084fc")

            case .aiCoding:
                // Miniature studio mechanical keyboard + alternating Bongo-Cat typing paws + floating cyan </> glyphs!
                let kx = cx - 18
                let ky = groundY - 5
                let leftHit = ((tick / 2) % 2 == 0)
                let pawCol = genome.markings.whitePaws ? "#faf7f2" : genome.palette.primaryFur
                // Dark walnut/matte keyboard chassis (36×7)
                buf.fillRect(kx, ky, 36, 7, hex: outline)
                buf.fillRect(kx + 1, ky + 1, 34, 5, hex: "#352e2d")
                buf.fillRect(kx + 2, ky + 1, 32, 1, hex: "#4d4340")
                // Crisp keycap row + warm amber ESC + cyan pressed highlight
                for i in 0..<8 {
                    let keyX = kx + 3 + i * 4
                    let pressed = (leftHit && (i == 1 || i == 2)) || (!leftHit && (i == 5 || i == 6))
                    let col: String = pressed ? "#38bdf8" : (i == 7 ? "#f59e0b" : "#7a6e68")
                    buf.fillRect(keyX, ky + (pressed ? 3 : 2), 3, 2, hex: col)
                }
                buf.fillRect(kx + 11, ky + 5, 14, 1, hex: "#94a3b8") // Spacebar
                // Alternating Bongo-Cat front paws slapping keys!
                let lpY = leftHit ? (ky - 1) : (ky - 4)
                let rpY = leftHit ? (ky - 4) : (ky - 1)
                buf.fillRect(kx + 6, lpY, 5, 4, hex: outline)
                buf.fillRect(kx + 7, lpY + 1, 3, 2, hex: pawCol)
                buf.fillRect(kx + 25, rpY, 5, 4, hex: outline)
                buf.fillRect(kx + 26, rpY + 1, 3, 2, hex: pawCol)
                // Floating cyan `</>` pixel code particles rising on left & right!
                let drift = (tick / 4) % 4
                let lx = 6
                let ly = 13 - drift
                // `<` on left
                buf.fillRect(lx + 2, ly, 1, 1, hex: "#38bdf8")
                buf.fillRect(lx + 1, ly + 1, 1, 1, hex: "#7dd3fc")
                buf.fillRect(lx, ly + 2, 1, 1, hex: "#ffffff")
                buf.fillRect(lx + 1, ly + 3, 1, 1, hex: "#7dd3fc")
                buf.fillRect(lx + 2, ly + 4, 1, 1, hex: "#38bdf8")
                // `/>` on right
                let rx = 58
                let ry = 10 - ((drift + 2) % 4)
                buf.fillRect(rx + 2, ry, 1, 2, hex: "#fde047")
                buf.fillRect(rx + 1, ry + 2, 1, 2, hex: "#f59e0b")
                buf.fillRect(rx, ry + 4, 1, 1, hex: "#fde047")
                buf.fillRect(rx + 5, ry, 1, 1, hex: "#38bdf8")
                buf.fillRect(rx + 6, ry + 1, 1, 1, hex: "#7dd3fc")
                buf.fillRect(rx + 7, ry + 2, 1, 1, hex: "#ffffff")
                buf.fillRect(rx + 6, ry + 3, 1, 1, hex: "#7dd3fc")
                buf.fillRect(rx + 5, ry + 4, 1, 1, hex: "#38bdf8")

            case .localLLM:
                // Orbiting golden/cyan compute energy particles + floating hologram diamond core + levitation dashes!
                let ang = Double(tick) * 0.28
                let ox = cx + 22
                let oy = 24 + Int(round(sin(ang) * 2.0))
                // Floating rotating amber-gold hologram reactor core
                buf.fillRect(ox - 4, oy - 4, 9, 9, hex: outline)
                buf.fillRect(ox - 3, oy - 3, 7, 7, hex: "#d97706")
                buf.fillRect(ox - 2, oy - 2, 5, 5, hex: "#fbbf24")
                buf.fillRect(ox - 1, oy - 1, 3, 3, hex: "#fef08a")
                buf.fillRect(ox, oy, 1, 1, hex: "#ffffff")
                // Orbiting cyan & gold neural tokens swirling around the pet!
                let p1x = cx + Int(round(cos(ang) * 24.0))
                let p1y = 18 + Int(round(sin(ang) * 8.0))
                let p2x = cx - Int(round(cos(ang) * 24.0))
                let p2y = 20 - Int(round(sin(ang) * 7.0))
                let p3x = cx + Int(round(sin(ang * 1.3) * 18.0))
                let p3y = 6 + ((tick / 5) % 2)
                buf.fillRect(p1x - 1, p1y - 1, 3, 3, hex: "#38bdf8")
                buf.fillRect(p1x, p1y, 1, 1, hex: "#ffffff")
                buf.fillRect(p2x - 1, p2y - 1, 3, 3, hex: "#fde047")
                buf.fillRect(p2x, p2y, 1, 1, hex: "#ffffff")
                buf.fillRect(p3x, p3y - 1, 1, 3, hex: "#7dd3fc")
                buf.fillRect(p3x - 1, p3y, 3, 1, hex: "#7dd3fc")
                // Subtle crisp cyan/gold levitation shimmer dashes below floating paws
                let pulse = (tick / 4) % 2
                buf.fillRect(cx - 8 + pulse, 44, 5, 1, hex: "#38bdf8")
                buf.fillRect(cx + 3 - pulse, 44, 5, 1, hex: "#fde047")
                buf.fillRect(cx - 3, 45, 6, 1, hex: "#7dd3fc")

            case .heavyBuild:
                // Stacked glowing pixel build crate + active working paw + flying golden welding sparks!
                let bx = 48
                let by = 30
                // Industrial amber/steel build crate (14×14)
                buf.fillRect(bx, by, 14, 14, hex: outline)
                buf.fillRect(bx + 1, by + 1, 12, 12, hex: "#b45309")
                buf.fillRect(bx + 2, by + 2, 10, 10, hex: "#f59e0b")
                buf.fillRect(bx + 2, by + 2, 10, 2, hex: "#fde047")
                buf.fillRect(bx + 2, by + 10, 10, 2, hex: "#92400e")
                // Cross-brace & glowing cyan compile progress bar inside crate
                buf.fillRect(bx + 3, by + 5, 8, 4, hex: "#1e293b")
                let prog = 2 + ((tick / 3) % 6)
                buf.fillRect(bx + 4, by + 6, prog, 2, hex: "#38bdf8")
                buf.fillRect(bx + 4, by + 6, max(1, prog - 2), 1, hex: "#bae6fd")
                // Raised active working paw pushing/wrenching crate
                let pawCol = genome.markings.whitePaws ? "#faf7f2" : genome.palette.primaryFur
                let hit = (tick / 3) % 2
                buf.fillRect(cx + 10 + hit, baseY - 10, 5, 4, hex: outline)
                buf.fillRect(cx + 11 + hit, baseY - 9, 3, 2, hex: pawCol)
                // Flying bright golden & orange welding sparks!
                let sp = (tick / 3) % 3
                buf.fillRect(bx - 2, by - 2 - sp, 2, 2, hex: "#fde047")
                buf.fillRect(bx + 4, by - 5 + sp, 2, 2, hex: "#fb923c")
                buf.fillRect(bx + 12, by - 3 - (sp % 2), 2, 2, hex: "#fef08a")
                buf.fillRect(bx + 15, by + 2 - sp, 2, 1, hex: "#ffffff")
                buf.fillRect(10, 14 + sp, 2, 2, hex: "#facc15")

            case .watchingVideo:
                // Cozy red-and-white striped pixel popcorn bucket overflowing with buttery kernels + mini cinema play icon!
                let munch = (tick / 6) % 2
                let px = cx - 5
                let py = baseY - 11 - munch
                // Striped popcorn bucket (10×10)
                buf.fillRect(px, py + 2, 10, 9, hex: outline)
                buf.fillRect(px + 1, py + 3, 8, 7, hex: "#fffbeb")
                buf.fillRect(px + 2, py + 3, 2, 7, hex: "#dc2626")
                buf.fillRect(px + 6, py + 3, 2, 7, hex: "#dc2626")
                // Overflowing fluffy golden popcorn puffs
                buf.fillRect(px, py, 3, 3, hex: "#fde047")
                buf.fillRect(px + 3, py - 1, 4, 4, hex: "#fef08a")
                buf.fillRect(px + 7, py, 3, 3, hex: "#facc15")
                buf.fillRect(px + 4, py, 1, 1, hex: "#ffffff")
                // Mini floating blue pixel cinema screen badge on upper right!
                let vx = 53
                let vy = 9 + ((tick / 8) % 2)
                buf.fillRect(vx, vy, 13, 9, hex: outline)
                buf.fillRect(vx + 1, vy + 1, 11, 7, hex: "#1d4ed8")
                buf.fillRect(vx + 2, vy + 2, 9, 5, hex: "#38bdf8")
                // White play triangle inside cinema badge
                buf.fillRect(vx + 5, vy + 3, 1, 3, hex: "#ffffff")
                buf.fillRect(vx + 6, vy + 4, 2, 1, hex: "#ffffff")
                // Cozy cinema sparkle on left
                buf.fillRect(12, 14 - munch, 2, 2, hex: "#fde047")
                buf.fillRect(15, 19 + munch, 1, 1, hex: "#93c5fd")

            case .overheatAlert:
                // Animated large cyan sweat drops beside cheeks + warm crimson-orange thermal steam wisps!
                let fall1 = (tick / 3) % 5
                let fall2 = ((tick + 2) / 3) % 5
                // Large outlined cyan sweat drop on right cheek
                let d1x = cx + 13
                let d1y = 14 + fall1
                buf.fillRect(d1x + 1, d1y, 3, 5, hex: outline)
                buf.fillRect(d1x, d1y + 2, 5, 4, hex: outline)
                buf.fillRect(d1x + 2, d1y + 1, 1, 2, hex: "#38bdf8")
                buf.fillRect(d1x + 1, d1y + 3, 3, 2, hex: "#38bdf8")
                buf.fillRect(d1x + 1, d1y + 3, 1, 1, hex: "#e0f2fe")
                // Second sweat drop on left cheek
                let d2x = cx - 18
                let d2y = 16 + fall2
                buf.fillRect(d2x + 1, d2y, 3, 5, hex: outline)
                buf.fillRect(d2x, d2y + 2, 5, 4, hex: outline)
                buf.fillRect(d2x + 2, d2y + 1, 1, 2, hex: "#38bdf8")
                buf.fillRect(d2x + 1, d2y + 3, 3, 2, hex: "#38bdf8")
                buf.fillRect(d2x + 1, d2y + 3, 1, 1, hex: "#e0f2fe")
                // Rising coral-red heat alert wisps!
                let steam = (tick / 4) % 4
                buf.fillRect(11, 11 - steam, 2, 3, hex: "#fb7185")
                buf.fillRect(13, 8 - steam, 2, 2, hex: "#fda4af")
                buf.fillRect(58, 10 - ((steam + 2) % 4), 2, 3, hex: "#f97316")
                buf.fillRect(56, 7 - ((steam + 2) % 4), 2, 2, hex: "#fdba74")

            case .idle, .playingBall, .strollAndRest:
                break
            }
        }

        // Clip crisp emerald studio ear-cups onto custom headwear when listening to music/focus
        if drawSideEarCupsOnly {
            buf.fillRect(earCupAnchorX - 13, earCupAnchorY, 4, 7, hex: outline)
            buf.fillRect(earCupAnchorX - 12, earCupAnchorY + 1, 2, 5, hex: "#10b981")
            buf.fillRect(earCupAnchorX - 12, earCupAnchorY + 2, 1, 2, hex: "#6ee7b7")
            buf.fillRect(earCupAnchorX + 9, earCupAnchorY, 4, 7, hex: outline)
            buf.fillRect(earCupAnchorX + 10, earCupAnchorY + 1, 2, 5, hex: "#10b981")
            buf.fillRect(earCupAnchorX + 11, earCupAnchorY + 2, 1, 2, hex: "#6ee7b7")
        }

        // Joyful floating ruby-pink pixel heart whenever user clicks to pet (works on top of any action!)
        if isPetted {
            let hx = min(61, max(12, earCupAnchorX + 12))
            let hy = 4 + ((tick / 4) % 2)
            buf.fillRect(hx, hy, 3, 2, hex: outline)
            buf.fillRect(hx + 4, hy, 3, 2, hex: outline)
            buf.fillRect(hx - 1, hy + 1, 9, 4, hex: outline)
            buf.fillRect(hx + 1, hy + 5, 5, 2, hex: outline)
            buf.fillRect(hx + 3, hy + 7, 1, 1, hex: outline)
            buf.fillRect(hx + 1, hy + 1, 2, 2, hex: "#fb7185")
            buf.fillRect(hx + 4, hy + 1, 2, 2, hex: "#fb7185")
            buf.fillRect(hx, hy + 2, 7, 3, hex: "#f43f5e")
            buf.fillRect(hx + 2, hy + 5, 3, 1, hex: "#e11d48")
            buf.fillRect(hx + 1, hy + 2, 1, 1, hex: "#ffffff")
            let spx = max(4, earCupAnchorX - 18)
            buf.fillRect(spx, hy + 4, 1, 3, hex: "#fde047")
            buf.fillRect(spx - 1, hy + 5, 3, 1, hex: "#fde047")
        }
    }

    // MARK: - 6. Duty Diary Pixel Icons (16x16 Transparent Background)

    /// Renders crisp `16×16` transparent-background hand-crafted pixel journal icons
    /// for all 6 `DutyLogCategory` types with warm chocolate `#2b2026` outlines.
    public static func renderDiaryIconCGImage(category: DutyLogCategory) -> CGImage? {
        let buf = PixelBuffer(width: 16, height: 16)

        switch category {
        case .milestone:
            // Golden pixel milestone pennant flag on a wooden mast + star emblem
            // Mast pole
            buf.fillRect(2, 1, 3, 14, hex: outline)
            buf.fillRect(3, 2, 1, 12, hex: "#b58052")
            buf.fillRect(2, 1, 3, 2, hex: "#facc15") // Finial top
            // Waving golden pennant flag
            buf.fillRect(5, 2, 10, 8, hex: outline)
            buf.fillRect(13, 3, 2, 6, hex: outline)
            buf.fillRect(5, 3, 8, 6, hex: "#f59e0b")
            buf.fillRect(5, 3, 7, 2, hex: "#fde047")
            buf.fillRect(5, 8, 7, 1, hex: "#b45309")
            // Sparkling white star in flag center
            buf.fillRect(8, 4, 2, 4, hex: "#fffbeb")
            buf.fillRect(7, 5, 4, 2, hex: "#fffbeb")

        case .badge:
            // Crimson-ribboned miniature golden honor medal
            buf.fillRect(5, 1, 6, 4, hex: outline)
            buf.fillRect(6, 1, 4, 3, hex: "#dc2626")
            buf.fillRect(7, 1, 2, 3, hex: "#f87171")
            // Octagonal golden disc
            buf.fillRect(5, 4, 6, 11, hex: outline)
            buf.fillRect(3, 6, 10, 7, hex: outline)
            buf.fillRect(4, 5, 8, 9, hex: outline)
            buf.fillRect(5, 5, 6, 9, hex: "#f59e0b")
            buf.fillRect(4, 6, 8, 7, hex: "#f59e0b")
            buf.fillRect(5, 5, 6, 2, hex: "#fde047")
            buf.fillRect(5, 13, 6, 1, hex: "#b45309")
            // Crisp white star center
            buf.fillRect(7, 7, 2, 5, hex: "#fef08a")
            buf.fillRect(5, 9, 6, 1, hex: "#fef08a")
            buf.fillRect(7, 9, 2, 1, hex: "#ffffff")

        case .interaction:
            // Plump glossy warm-pink pixel heart + tiny golden sparkle dot
            buf.fillRect(2, 3, 5, 3, hex: outline)
            buf.fillRect(9, 3, 5, 3, hex: outline)
            buf.fillRect(1, 5, 14, 5, hex: outline)
            buf.fillRect(3, 10, 10, 2, hex: outline)
            buf.fillRect(5, 12, 6, 2, hex: outline)
            buf.fillRect(7, 14, 2, 1, hex: outline)
            // Rose-pink heart body
            buf.fillRect(3, 4, 4, 2, hex: "#fb7185")
            buf.fillRect(9, 4, 4, 2, hex: "#fb7185")
            buf.fillRect(2, 5, 12, 4, hex: "#f43f5e")
            buf.fillRect(4, 9, 8, 2, hex: "#e11d48")
            buf.fillRect(6, 11, 4, 2, hex: "#e11d48")
            buf.fillRect(7, 13, 2, 1, hex: "#be123c")
            // Glossy catchlight + floating gold sparkle
            buf.fillRect(3, 5, 2, 2, hex: "#fda4af")
            buf.fillRect(3, 5, 1, 1, hex: "#ffffff")
            buf.fillRect(13, 1, 2, 2, hex: "#fde047")

        case .shop:
            // Warm craft paper shopping tote bag with terracotta handles & tiny gold paw stamp
            // Arched handles
            buf.fillRect(5, 1, 6, 4, hex: outline)
            buf.fillRect(6, 2, 4, 3, hex: "#c94e3a")
            buf.fillRect(7, 3, 2, 2, hex: outline) // Handle hole (transparent-feel dark shadow)
            // Kraft paper bag body
            buf.fillRect(2, 4, 12, 11, hex: outline)
            buf.fillRect(3, 5, 10, 9, hex: "#d99b52")
            buf.fillRect(3, 5, 10, 2, hex: "#f0c27b") // Top fold cuff
            buf.fillRect(3, 12, 10, 2, hex: "#b07432")
            // Cute miniature golden-cream paw emblem on bag front
            buf.fillRect(6, 8, 1, 1, hex: "#fffbeb")
            buf.fillRect(9, 8, 1, 1, hex: "#fffbeb")
            buf.fillRect(6, 10, 4, 2, hex: "#fef08a")

        case .welcome:
            // Radiant warm rising golden pixel sun above cozy terracotta horizon
            // Crisp sun rays
            buf.fillRect(7, 1, 2, 2, hex: "#f59e0b")
            buf.fillRect(2, 3, 2, 2, hex: "#fbbf24")
            buf.fillRect(12, 3, 2, 2, hex: "#fbbf24")
            buf.fillRect(1, 8, 2, 2, hex: "#f59e0b")
            buf.fillRect(13, 8, 2, 2, hex: "#f59e0b")
            // Rising sun dome
            buf.fillRect(5, 4, 6, 7, hex: outline)
            buf.fillRect(4, 5, 8, 6, hex: outline)
            buf.fillRect(5, 5, 6, 6, hex: "#facc15")
            buf.fillRect(4, 6, 8, 5, hex: "#f59e0b")
            buf.fillRect(6, 6, 4, 2, hex: "#fef9c3")
            // Warm horizon hills / cloud ledge below
            buf.fillRect(1, 11, 14, 4, hex: outline)
            buf.fillRect(2, 12, 12, 2, hex: "#d97757")
            buf.fillRect(3, 12, 10, 1, hex: "#f5a376")

        case .duty:
            // Cozy cream open-page pixel journal notebook with terracotta bookmark ribbon
            buf.fillRect(2, 1, 12, 14, hex: outline)
            buf.fillRect(3, 2, 10, 12, hex: "#8c5832") // Leather cover border
            buf.fillRect(4, 3, 8, 10, hex: "#faf3e3") // Warm cream parchment page
            buf.fillRect(4, 3, 8, 1, hex: "#ffffff")
            // Miniature handwritten pixel lines
            buf.fillRect(5, 5, 6, 1, hex: "#8c7258")
            buf.fillRect(5, 7, 5, 1, hex: "#8c7258")
            buf.fillRect(5, 9, 4, 1, hex: "#a88f74")
            // Terracotta silk bookmark ribbon hanging out bottom-right
            buf.fillRect(9, 10, 2, 5, hex: "#dc2626")
            buf.fillRect(9, 10, 1, 4, hex: "#f87171")
        }

        return buf.makeCGImage()
    }

    // MARK: - 7. Pet Studio Full-Body Cozy Fitting Stage (72x56)

    /// Renders a crisp `72×56` Nearest-Neighbor cozy wooden fitting-room alcove showcasing
    /// the pet's full-body sitting pose (`PetSpriteRenderer.drawShowcasePose`), complete with
    /// breed silhouette, coat markings, headwear, eyewear, neckwear, AND equipped `handProp`.
    public static func renderStudioStageCGImage(
        genome: PetGenome,
        state: PetActivityState = .idle
    ) -> CGImage? {
        let w = 72
        let h = 56
        let buf = PixelBuffer(width: w, height: h)

        // 1. Warm sunlit striped study wallpaper & subtle wood wainscoting
        buf.fillRect(0, 0, w, h, hex: "#f2e4ce")
        for x in stride(from: 2, to: w - 1, by: 6) {
            buf.fillRect(x, 1, 2, 37, hex: "#e8d7bc")
        }
        // Overhead warm gallery spotlight
        buf.drawRadialGlow(cx: 36, cy: 22, radius: 30, r: 255, g: 245, b: 218, maxAlpha: 0.45)

        // Wainscoting & warm wooden baseboard
        buf.fillRect(1, 31, w - 2, 7, hex: "#d6be9c")
        buf.fillRect(1, 31, w - 2, 1, hex: "#b89b74")
        buf.fillRect(1, 38, w - 2, 2, hex: "#8f6743")

        // 2. Honey-oak plank floor (y = 40...54)
        buf.fillRect(1, 40, w - 2, 15, hex: "#b5834e")
        buf.fillRect(1, 44, w - 2, 1, hex: "#94673a")
        buf.fillRect(1, 49, w - 2, 1, hex: "#94673a")
        for fx in stride(from: 12, to: w - 2, by: 16) {
            buf.fillRect(fx, 40, 1, 15, hex: "#94673a")
        }

        // Cozy miniature potted sprout in far-left corner for warm room depth
        buf.fillRect(6, 36, 7, 7, hex: outline)
        buf.fillRect(7, 37, 5, 5, hex: "#c96846")
        buf.fillRect(6, 36, 7, 2, hex: "#de7e5b")
        buf.fillRect(7, 31, 5, 5, hex: "#22c55e")
        buf.fillRect(8, 30, 3, 4, hex: "#4ade80")
        buf.fillRect(5, 33, 3, 2, hex: "#4ade80")
        buf.fillRect(11, 33, 3, 2, hex: "#22c55e")

        // Subtle warm twinkling pixel stars in upper wall corners
        buf.fillRect(10, 8, 1, 3, hex: "#f59e0b")
        buf.fillRect(9, 9, 3, 1, hex: "#f59e0b")
        buf.fillRect(10, 9, 1, 1, hex: "#ffffff")
        buf.fillRect(61, 10, 1, 3, hex: "#f59e0b")
        buf.fillRect(60, 11, 3, 1, hex: "#f59e0b")
        buf.fillRect(61, 11, 1, 1, hex: "#ffffff")

        // 3. Cozy woven oval terracotta & cream fitting rug + warm wooden dais shadow
        buf.fillRect(15, 42, 42, 10, hex: "#8f4531")
        buf.fillRect(13, 44, 46, 6, hex: "#8f4531")
        buf.fillRect(16, 43, 40, 8, hex: "#d99b76")
        buf.fillRect(14, 45, 44, 4, hex: "#d99b76")
        buf.fillRect(19, 45, 34, 4, hex: "#f3e3cc")
        buf.fillRect(23, 46, 26, 2, hex: "#d99b76")
        // Grounded contact shadow beneath pet
        buf.blendRect(23, 46, 26, 3, hex: outline, alpha: 0.28)

        // 4. Full-body Kawaii Chibi Sitting Showcase Pet centered on stage!
        PetSpriteRenderer.drawShowcasePose(buf, x: 36, y: 47, genome: genome, tick: 12)

        // 5. Render equipped handProp on the open left side of the rug (never overlaps right-side tails!)
        let px = 15
        let py = 40
        switch genome.accessories.handProp {
        case .none:
            break
        case .coffeeCup:
            buf.blendRect(px + 2, py - 3, 1, 2, hex: "#ffffff", alpha: 0.72)
            buf.blendRect(px + 4, py - 2, 1, 2, hex: "#ffffff", alpha: 0.55)
            buf.fillRect(px, py, 7, 7, hex: outline)
            buf.fillRect(px + 6, py + 2, 2, 3, hex: outline)
            buf.fillRect(px + 1, py + 1, 5, 5, hex: "#faf3e6")
            buf.fillRect(px + 2, py + 1, 3, 1, hex: "#6b3e22")
            buf.fillRect(px + 1, py + 3, 5, 1, hex: "#d97757")
        case .matchaBowl:
            buf.blendRect(px + 3, py - 2, 1, 2, hex: "#ffffff", alpha: 0.70)
            buf.fillRect(px - 1, py + 1, 9, 6, hex: outline)
            buf.fillRect(px, py + 2, 7, 4, hex: "#5c6e58")
            buf.fillRect(px + 1, py + 2, 5, 2, hex: "#86efac")
            buf.fillRect(px + 1, py + 5, 5, 1, hex: "#3f4d3c")
        case .driedFish:
            buf.fillRect(px - 1, py + 3, 10, 4, hex: outline)
            buf.fillRect(px, py + 4, 6, 2, hex: "#f59e0b")
            buf.fillRect(px + 1, py + 4, 3, 1, hex: "#fef08a")
            buf.fillRect(px + 7, py + 3, 2, 4, hex: "#d97706")
        case .miniDriver:
            buf.fillRect(px + 1, py, 4, 5, hex: outline)
            buf.fillRect(px + 2, py + 1, 2, 3, hex: "#ef4444")
            buf.fillRect(px + 2, py + 5, 2, 4, hex: "#cbd5e1")
        }

        // Subtle live state mood accent in upper-right corner if non-idle
        if state == .musicPlaying {
            buf.fillRect(54, 15, 4, 1, hex: "#f59e0b")
            buf.fillRect(54, 15, 1, 4, hex: "#f59e0b")
            buf.fillRect(57, 15, 1, 4, hex: "#f59e0b")
            buf.fillRect(53, 18, 2, 2, hex: "#fde047")
            buf.fillRect(56, 18, 2, 2, hex: "#fde047")
        } else if state == .aiCoding {
            buf.fillRect(53, 16, 2, 1, hex: "#38bdf8")
            buf.fillRect(56, 16, 3, 1, hex: "#4ade80")
            buf.fillRect(54, 18, 4, 1, hex: "#38bdf8")
        }

        // Crisp walnut gallery outer border
        buf.strokeRect(0, 0, w, h, hex: "#4d301c")
        buf.strokeRect(1, 1, w - 2, h - 2, hex: "#c9986b", alpha: 0.45)

        return buf.makeCGImage()
    }

    // MARK: - Showcase Background Helper

    private static func drawShowcaseBackdrop(_ buf: PixelBuffer, darkBackdrop: Bool, wallMounted: Bool) {
        let w = buf.width
        let h = buf.height

        if darkBackdrop {
            // Cozy warm walnut showcase niche so glowing neon pops!
            buf.fillRect(0, 0, w, h, hex: "#38251a")
            for x in stride(from: 2, to: w - 2, by: 6) {
                buf.fillRect(x, 1, 2, 33, hex: "#301f16")
            }
            buf.drawRadialGlow(cx: 22, cy: 18, radius: 19, r: 251, g: 191, b: 36, maxAlpha: 0.24)
        } else {
            // Sunlit warm cream study wallpaper
            buf.fillRect(0, 0, w, h, hex: "#f3e6d3")
            for x in stride(from: 3, to: w - 2, by: 6) {
                buf.fillRect(x, 1, 2, 33, hex: "#ebdcc5")
            }
            // Soft warm overhead display spotlight
            buf.drawRadialGlow(cx: 22, cy: 14, radius: 22, r: 255, g: 247, b: 224, maxAlpha: 0.42)
        }

        // Top cabinet recess shadow
        buf.blendRect(1, 1, w - 2, 2, hex: "#5c3b24", alpha: 0.22)

        // Bottom oak wooden display shelf (y = 33...42)
        buf.fillRect(1, 33, w - 2, 1, hex: "#5c3b24")
        buf.fillRect(1, 34, w - 2, 1, hex: "#c9986b") // Front bevel highlight
        buf.fillRect(1, 35, w - 2, 4, hex: "#9c6c46") // Oak top surface
        buf.fillRect(1, 39, w - 2, 3, hex: "#6e482c") // Front wood face
        buf.fillRect(1, 42, w - 2, 1, hex: "#4d301c")
        // Delicate wood grain accents
        buf.fillRect(5, 36, 9, 1, hex: "#875a37")
        buf.fillRect(26, 37, 11, 1, hex: "#875a37")
        buf.fillRect(10, 40, 14, 1, hex: "#5c3a22")

        // Grounded contact shadow on shelf for tabletop props
        if !wallMounted {
            buf.blendRect(9, 35, 26, 2, hex: outline, alpha: 0.24)
            buf.blendRect(12, 34, 20, 1, hex: outline, alpha: 0.16)
        }
    }

    // MARK: - All 16 Decor Item Pixel Drawings (44x44 Shared Single Source of Truth)

    // 1. decor_brass_lamp — 黄铜台灯
    private static func drawBrassLamp(_ buf: OffsetCanvas, isActive: Bool, includeShowcaseCone: Bool) {
        if includeShowcaseCone && isActive {
            // Warm downward light cone onto oak shelf (shop showcase only; live room renders dynamic lamp cone)
            buf.drawLampCone(
                topY: 18,
                botY: 36,
                topLeftX: 16.0,
                topRightX: 32.0,
                botLeftX: 7.0,
                botRightX: 39.0,
                topRGB: (255, 232, 152),
                botRGB: (255, 202, 108),
                topAlpha: 0.42,
                botAlpha: 0.10
            )
            buf.drawRadialGlow(cx: 24, cy: 20, radius: 11, r: 255, g: 224, b: 130, maxAlpha: 0.30)
        }

        // Weighted brass base
        buf.fillRect(11, 31, 14, 5, hex: outline)
        buf.fillRect(13, 30, 10, 2, hex: outline)
        buf.fillRect(12, 32, 12, 3, hex: "#c8902e")
        buf.fillRect(14, 31, 8, 1, hex: "#f5cb62")
        buf.fillRect(13, 32, 5, 1, hex: "#fef08a")

        // Graceful arched brass neck
        buf.fillRect(15, 15, 4, 16, hex: outline)
        buf.fillRect(16, 16, 2, 15, hex: "#d9a23b")
        buf.fillRect(16, 16, 1, 14, hex: "#fde073")
        // Top bend joint
        buf.fillRect(15, 10, 10, 4, hex: outline)
        buf.fillRect(16, 11, 8, 2, hex: "#d9a23b")
        buf.fillRect(16, 11, 6, 1, hex: "#fef08a")
        // Brass top finial
        buf.fillRect(22, 8, 4, 3, hex: outline)
        buf.fillRect(23, 9, 2, 2, hex: "#f5cb62")

        // Classic emerald dome lampshade
        buf.fillRect(18, 11, 12, 2, hex: outline)
        buf.fillRect(16, 13, 16, 3, hex: outline)
        buf.fillRect(15, 16, 18, 4, hex: outline)
        buf.fillRect(19, 12, 10, 2, hex: "#2f7d60")
        buf.fillRect(17, 14, 14, 2, hex: "#24664d")
        buf.fillRect(16, 16, 16, 3, hex: "#1b523d")
        // Specular green highlight & brass rim
        buf.fillRect(19, 12, 5, 2, hex: "#4fa887")
        buf.fillRect(18, 14, 4, 1, hex: "#4fa887")
        buf.fillRect(16, 18, 16, 1, hex: "#e5b44b")

        // Glowing warm filament bulb under shade (dim when lamp is switched off)
        if isActive {
            buf.fillRect(21, 19, 6, 3, hex: "#fde047")
            buf.fillRect(22, 19, 4, 2, hex: "#fffbeb")
        } else {
            buf.fillRect(21, 19, 6, 2, hex: "#57534e")
        }
    }

    // 2. decor_pixel_clock — 翻页像素钟
    private static func drawPixelClock(_ buf: OffsetCanvas, tick: Int) {
        // Two stubby brass feet
        buf.fillRect(10, 32, 5, 4, hex: outline)
        buf.fillRect(11, 33, 3, 2, hex: "#d9a441")
        buf.fillRect(29, 32, 5, 4, hex: outline)
        buf.fillRect(30, 33, 3, 2, hex: "#d9a441")

        // Retro dark-walnut & charcoal rounded case
        buf.fillRect(8, 12, 28, 21, hex: outline)
        buf.fillRect(7, 14, 30, 17, hex: outline)
        buf.fillRect(9, 13, 26, 19, hex: "#4d3930")
        buf.fillRect(8, 15, 28, 15, hex: "#3d2d26")
        buf.fillRect(9, 13, 26, 2, hex: "#75594a") // Top bevel shine
        // Side brass setting knob
        buf.fillRect(37, 19, 3, 6, hex: outline)
        buf.fillRect(37, 20, 2, 4, hex: "#e5b44b")
        buf.fillRect(37, 20, 1, 2, hex: "#fef08a")

        // Inner dark bezel
        buf.fillRect(10, 15, 24, 15, hex: "#1e1a1d")

        // Left & Right white mechanical flip-cards ("10" : "24")
        buf.fillRect(11, 16, 10, 13, hex: "#faf5eb")
        buf.fillRect(23, 16, 10, 13, hex: "#faf5eb")
        buf.fillRect(11, 23, 10, 6, hex: "#eae1d3") // Lower flap subtle shade
        buf.fillRect(23, 23, 10, 6, hex: "#eae1d3")

        // Crisp dark pixel numerals: Left "10"
        buf.fillRect(13, 18, 2, 9, hex: "#231c21")
        buf.fillRect(12, 19, 1, 1, hex: "#231c21")
        buf.fillRect(16, 18, 4, 9, hex: "#231c21")
        buf.fillRect(17, 20, 2, 5, hex: "#faf5eb")
        buf.fillRect(17, 23, 2, 2, hex: "#eae1d3")

        // Right "24"
        buf.fillRect(24, 18, 4, 2, hex: "#231c21")
        buf.fillRect(26, 20, 2, 2, hex: "#231c21")
        buf.fillRect(24, 22, 4, 2, hex: "#231c21")
        buf.fillRect(24, 24, 2, 2, hex: "#231c21")
        buf.fillRect(24, 25, 4, 2, hex: "#231c21")
        buf.fillRect(29, 18, 1, 5, hex: "#231c21")
        buf.fillRect(31, 18, 1, 9, hex: "#231c21")
        buf.fillRect(29, 22, 3, 2, hex: "#231c21")

        // Mechanical flip center hinge line + metal pins
        buf.fillRect(11, 22, 10, 1, hex: "#7c726b")
        buf.fillRect(23, 22, 10, 1, hex: "#7c726b")
        buf.fillRect(10, 22, 1, 1, hex: "#cbd5e1")
        buf.fillRect(21, 22, 2, 1, hex: "#cbd5e1")
        buf.fillRect(33, 22, 1, 1, hex: "#cbd5e1")

        // Blinking warm amber AM/seconds colon indicator
        if tick == 0 || (tick / 15) % 2 == 0 {
            buf.fillRect(21, 17, 2, 2, hex: "#f59e0b")
            buf.fillRect(21, 25, 2, 2, hex: "#f59e0b")
        }
    }

    // 3. decor_mini_fan — 复古小风扇
    private static func drawMiniFan(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        // Mint-green sculpted retro pedestal base
        buf.fillRect(12, 30, 20, 6, hex: outline)
        buf.fillRect(14, 29, 16, 2, hex: outline)
        buf.fillRect(13, 31, 18, 4, hex: "#2fa88d")
        buf.fillRect(15, 30, 14, 2, hex: "#5eead4")
        buf.fillRect(13, 34, 18, 1, hex: "#1f7a66")
        // Two tiny ivory speed buttons
        buf.fillRect(18, 32, 3, 2, hex: "#faf7f2")
        buf.fillRect(23, 32, 3, 2, hex: "#f59e0b")

        // Support neck
        buf.fillRect(19, 24, 6, 6, hex: outline)
        buf.fillRect(20, 25, 4, 5, hex: "#248f77")
        buf.fillRect(20, 25, 2, 5, hex: "#4cd6b9")

        // Circular chrome wire fan cage (centered at 22, 17, radius ~11)
        buf.fillRect(15, 6, 14, 22, hex: outline)
        buf.fillRect(12, 8, 20, 18, hex: outline)
        buf.fillRect(10, 11, 24, 12, hex: outline)

        // Outer chrome bezel ring
        buf.fillRect(15, 7, 14, 20, hex: "#cbd5e1")
        buf.fillRect(13, 9, 18, 16, hex: "#cbd5e1")
        buf.fillRect(11, 12, 22, 10, hex: "#cbd5e1")
        buf.fillRect(15, 7, 14, 2, hex: "#f8fafc")

        // Deep interior behind blades
        buf.fillRect(16, 9, 12, 16, hex: "#243336")
        buf.fillRect(13, 11, 18, 12, hex: "#243336")

        // 4 curved mint-teal fan blades (smoothly alternates cardinal & diagonal when spinning!)
        let diag = (isActive && tick > 0 && (tick / 3) % 2 == 1)
        if diag {
            buf.fillRect(14, 10, 6, 6, hex: "#38bfa0")
            buf.fillRect(15, 11, 4, 3, hex: "#6ee7cf")
            buf.fillRect(24, 10, 6, 6, hex: "#2a9d83")
            buf.fillRect(25, 11, 4, 3, hex: "#5eead4")
            buf.fillRect(14, 18, 6, 6, hex: "#2a9d83")
            buf.fillRect(15, 19, 3, 3, hex: "#38bfa0")
            buf.fillRect(24, 18, 6, 6, hex: "#38bfa0")
            buf.fillRect(25, 19, 3, 3, hex: "#6ee7cf")
        } else {
            buf.fillRect(19, 9, 6, 6, hex: "#38bfa0")
            buf.fillRect(20, 10, 4, 3, hex: "#6ee7cf")
            buf.fillRect(19, 19, 6, 6, hex: "#2a9d83")
            buf.fillRect(20, 20, 3, 3, hex: "#38bfa0")
            buf.fillRect(13, 14, 6, 6, hex: "#38bfa0")
            buf.fillRect(14, 15, 3, 3, hex: "#6ee7cf")
            buf.fillRect(25, 14, 6, 6, hex: "#2a9d83")
            buf.fillRect(26, 15, 3, 3, hex: "#5eead4")
        }

        // Fine translucent wire grille bars across blades
        buf.blendRect(13, 17, 18, 1, hex: "#e2e8f0", alpha: 0.65)
        buf.blendRect(22, 9, 1, 16, hex: "#e2e8f0", alpha: 0.65)
        buf.blendRect(15, 12, 14, 1, hex: "#cbd5e1", alpha: 0.40)
        buf.blendRect(15, 22, 14, 1, hex: "#cbd5e1", alpha: 0.40)

        // Chrome hub center cap
        buf.fillRect(19, 14, 6, 6, hex: outline)
        buf.fillRect(20, 15, 4, 4, hex: "#e2e8f0")
        buf.fillRect(20, 15, 2, 2, hex: "#ffffff")
    }

    // 4. decor_mac_mini — 银色 Mac mini
    private static func drawMacMini(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        if isActive {
            buf.drawRadialGlow(cx: 33, cy: 31, radius: 7, r: 74, g: 222, b: 128, maxAlpha: 0.22)
        }

        // Recessed matte black bottom foot
        buf.fillRect(10, 32, 24, 4, hex: outline)
        buf.fillRect(11, 33, 22, 2, hex: "#1e2430")

        // Sleek 2.5D top aluminum face (perspective trapezoid)
        buf.fillRect(9, 17, 26, 2, hex: outline)
        buf.fillRect(7, 19, 30, 3, hex: outline)
        buf.fillRect(6, 22, 32, 12, hex: outline)

        // Brushed bright silver top plane
        buf.fillRect(10, 18, 24, 1, hex: "#f8fafc")
        buf.fillRect(8, 19, 28, 3, hex: "#e2e8f0")
        buf.fillRect(11, 19, 12, 2, hex: "#f1f5f9")
        // Subtle machined pixel paw/apple emblem centered on top
        buf.fillRect(20, 19, 4, 2, hex: "#94a3b8")
        buf.fillRect(21, 18, 2, 1, hex: "#cbd5e1")

        // Crisp front anodized silver edge
        buf.fillRect(7, 22, 30, 10, hex: "#cbd5e1")
        buf.fillRect(7, 22, 30, 2, hex: "#f8fafc") // Machined chamfer highlight
        buf.fillRect(7, 30, 30, 2, hex: "#94a3b8") // Bottom curve shade
        // Diagonal specular sheen
        buf.fillRect(11, 24, 4, 6, hex: "#e2e8f0")
        buf.fillRect(15, 24, 2, 6, hex: "#f1f5f9")

        // Front M4 Mac mini USB-C ports, audio jack & glowing power LED
        buf.fillRect(12, 26, 2, 3, hex: "#334155")
        buf.fillRect(16, 26, 2, 3, hex: "#334155")
        buf.fillRect(21, 27, 2, 2, hex: "#475569")
        if isActive {
            let pulse = (tick / 18) % 2 == 0
            buf.fillRect(32, 27, 2, 2, hex: pulse ? "#4ade80" : "#86efac")
            buf.fillRect(32, 27, 1, 1, hex: "#dcfce7")
        } else {
            buf.fillRect(32, 27, 2, 2, hex: "#475569")
        }
    }

    // 5. decor_mac_studio — Mac Studio
    private static func drawMacStudio(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        // Dark circular intake skirt base
        buf.fillRect(11, 32, 22, 4, hex: outline)
        buf.fillRect(12, 33, 20, 2, hex: "#1e2430")
        for px in stride(from: 13, to: 31, by: 3) {
            buf.fillRect(px, 33, 1, 1, hex: "#475569")
        }

        // Tall chunky brushed-aluminum monolith
        buf.fillRect(11, 10, 22, 2, hex: outline)
        buf.fillRect(9, 12, 26, 3, hex: outline)
        buf.fillRect(8, 15, 28, 19, hex: outline)

        // Bright top surface
        buf.fillRect(12, 11, 20, 1, hex: "#f8fafc")
        buf.fillRect(10, 12, 24, 3, hex: "#e2e8f0")
        buf.fillRect(19, 12, 6, 2, hex: "#94a3b8")

        // Tall brushed aluminum front body
        buf.fillRect(9, 15, 26, 17, hex: "#cbd5e1")
        buf.fillRect(9, 15, 26, 2, hex: "#f8fafc")
        buf.fillRect(9, 30, 26, 2, hex: "#94a3b8")
        // Vertical specular metallic sheen bands
        buf.fillRect(12, 17, 5, 13, hex: "#e2e8f0")
        buf.fillRect(17, 17, 2, 13, hex: "#f1f5f9")
        buf.fillRect(31, 17, 4, 13, hex: "#b4c0cf")

        // Iconic Mac Studio front panel: 2 Thunderbolt ports + wide SDXC slot + crisp white power LED
        buf.fillRect(13, 26, 2, 3, hex: "#1e293b")
        buf.fillRect(17, 26, 2, 3, hex: "#1e293b")
        buf.fillRect(21, 27, 6, 2, hex: "#1e293b")
        if isActive {
            let pulse = (tick / 18) % 2 == 0
            buf.fillRect(31, 27, 2, 2, hex: pulse ? "#ffffff" : "#bae6fd")
            buf.drawRadialGlow(cx: 32, cy: 28, radius: 5, r: 186, g: 230, b: 253, maxAlpha: 0.22)
        } else {
            buf.fillRect(31, 27, 2, 2, hex: "#475569")
        }
    }

    // 6. decor_retro_crt — 复古 CRT 显示器
    private static func drawRetroCRT(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        if isActive {
            buf.drawRadialGlow(cx: 22, cy: 19, radius: 14, r: 251, g: 191, b: 36, maxAlpha: 0.18)
        }

        // Swivel base pedestal
        buf.fillRect(13, 30, 18, 4, hex: outline)
        buf.fillRect(14, 31, 16, 2, hex: "#c7b89c")
        buf.fillRect(14, 32, 16, 1, hex: "#a89779")

        // Plump 90s warm-beige all-in-one CRT shell
        buf.fillRect(9, 7, 26, 24, hex: outline)
        buf.fillRect(8, 9, 28, 20, hex: outline)
        buf.fillRect(10, 8, 24, 22, hex: "#ebe2cf")
        buf.fillRect(9, 10, 26, 18, hex: "#e2d6be")
        buf.fillRect(10, 8, 24, 2, hex: "#faf5ea")
        buf.fillRect(10, 28, 24, 2, hex: "#bfb094")

        // Top cooling vents
        for vx in stride(from: 13, to: 31, by: 3) {
            buf.fillRect(vx, 9, 2, 1, hex: "#b0a084")
        }

        // Recessed CRT screen bezel + curved dark glass
        buf.fillRect(11, 11, 22, 14, hex: "#4a433d")
        buf.fillRect(12, 12, 20, 12, hex: "#1e2329")
        // Glowing retro warm-amber & mint terminal scanlines (gently animated when active!)
        if isActive {
            let phase = (tick / 10) % 3
            buf.fillRect(14, 14, 8 + phase, 1, hex: "#4ade80")
            buf.fillRect(14, 16, 13 - phase, 1, hex: "#fbbf24")
            buf.fillRect(14, 18, 10 + (phase % 2), 1, hex: "#38bdf8")
            buf.fillRect(14, 20, 6, 1, hex: "#fbbf24")
            if tick == 0 || (tick / 12) % 2 == 0 {
                buf.fillRect(21, 20, 2, 1, hex: "#fef08a")
            }
        }
        // Subtle CRT glass reflection
        buf.fillRect(28, 13, 2, 1, hex: "#94a3b8")
        buf.fillRect(29, 14, 1, 2, hex: "#64748b")

        // Lower front chin: 3.5" floppy drive slot + tiny rainbow badge + green LED
        buf.fillRect(12, 26, 4, 2, hex: "#ef4444")
        buf.fillRect(13, 26, 2, 2, hex: "#f59e0b")
        buf.fillRect(14, 26, 2, 1, hex: "#22c55e")
        buf.fillRect(20, 26, 9, 2, hex: "#5c5349")
        buf.fillRect(22, 26, 5, 1, hex: "#262220")
        buf.fillRect(30, 26, 2, 2, hex: isActive ? "#4ade80" : "#57534e")

        // Cute miniature matching beige keyboard in front
        buf.fillRect(11, 33, 22, 4, hex: outline)
        buf.fillRect(12, 34, 20, 2, hex: "#ede4d3")
        for kx in stride(from: 13, to: 30, by: 3) {
            buf.fillRect(kx, 34, 2, 1, hex: "#9e9078")
        }
    }

    // 7. decor_hand_pour — 手冲咖啡壶 (True Hollow Handles + Live Steam & Pour Drip!)
    private static func drawHandPourCoffee(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        // Animated gentle curling white pixel steam wisps above ceramic dripper
        let lift = tick > 0 ? ((tick / 10) % 3) : 0
        let sway = tick > 0 ? ((tick / 14) % 2) : 0
        let steamBoost = isActive ? 0.80 : 0.56
        buf.blendRect(28 + sway, 10 - lift, 2, 3, hex: "#ffffff", alpha: steamBoost)
        buf.blendRect(29 - sway, 7 - lift, 2, 3, hex: "#ffffff", alpha: steamBoost * 0.65)
        buf.blendRect(32 - sway, 12 - (lift % 2), 2, 3, hex: "#ffffff", alpha: steamBoost * 0.85)
        if isActive {
            buf.blendRect(31 + sway, 8 - lift, 2, 2, hex: "#fffbeb", alpha: 0.62)
        }

        // Gooseneck curved swan spout extending right over V60 cone
        buf.fillRect(17, 22, 5, 4, hex: outline)
        buf.fillRect(20, 17, 4, 6, hex: outline)
        buf.fillRect(22, 15, 4, 3, hex: outline)
        buf.fillRect(18, 23, 3, 2, hex: "#3d3533")
        buf.fillRect(21, 18, 2, 5, hex: "#574c48")
        buf.fillRect(23, 16, 2, 1, hex: "#756761")
        // Delicate golden-brown coffee pour stream (pulses actively when brewing!)
        if isActive || tick == 0 || (tick / 18) % 2 == 0 {
            buf.fillRect(26, 17, 1, isActive ? 3 : 2, hex: isActive ? "#b45309" : "#8c532e")
        }

        // Kettle body
        buf.fillRect(7, 16, 13, 19, hex: outline)
        buf.fillRect(6, 21, 15, 13, hex: outline)
        buf.fillRect(8, 17, 11, 17, hex: "#38312f")
        buf.fillRect(7, 22, 13, 11, hex: "#2d2726")
        buf.fillRect(9, 18, 3, 15, hex: "#5c514d")
        buf.fillRect(10, 18, 1, 14, hex: "#82736d")
        // Warm copper lid & walnut knob
        buf.fillRect(9, 15, 9, 2, hex: "#c97a40")
        buf.fillRect(10, 15, 4, 1, hex: "#f0a969")
        buf.fillRect(12, 12, 3, 3, hex: outline)
        buf.fillRect(13, 13, 1, 2, hex: "#c97a40")
        // True hollow walnut kettle handle on left (transparent opening — works on ANY background!)
        buf.fillRect(3, 19, 4, 2, hex: outline)
        buf.fillRect(3, 28, 4, 2, hex: outline)
        buf.fillRect(3, 19, 3, 11, hex: outline)
        buf.fillRect(4, 20, 2, 1, hex: "#855736")
        buf.fillRect(4, 28, 2, 1, hex: "#855736")
        buf.fillRect(4, 20, 1, 9, hex: "#855736")

        // Warm ceramic mug + V60 cone dripper (right)
        buf.fillRect(26, 23, 11, 12, hex: outline)
        // True hollow ceramic mug handle on right (transparent interior!)
        buf.fillRect(37, 25, 2, 2, hex: outline)
        buf.fillRect(37, 29, 2, 2, hex: outline)
        buf.fillRect(38, 26, 2, 4, hex: outline)
        buf.fillRect(37, 26, 1, 1, hex: "#faf3e6")
        buf.fillRect(37, 29, 1, 1, hex: "#faf3e6")
        buf.fillRect(38, 26, 1, 4, hex: "#faf3e6")
        // Ceramic mug body
        buf.fillRect(27, 24, 9, 10, hex: "#faf3e6")
        buf.fillRect(27, 24, 3, 10, hex: "#ffffff")
        buf.fillRect(27, 32, 9, 2, hex: "#decbb2")
        // Cozy terracotta band on mug
        buf.fillRect(27, 28, 9, 2, hex: "#d97757")
        // Rich dark coffee surface peeking at top
        buf.fillRect(28, 24, 7, 2, hex: "#6b3e22")
        // Ribbed cream V60 cone sitting on mug rim
        buf.fillRect(26, 17, 11, 7, hex: outline)
        buf.fillRect(27, 18, 9, 5, hex: "#f5ebdc")
        buf.fillRect(28, 18, 7, 2, hex: "#8c532e")
        buf.fillRect(29, 20, 1, 3, hex: "#d6c5ad")
        buf.fillRect(33, 20, 1, 3, hex: "#d6c5ad")
    }

    // 8. decor_pixel_figure — 像素手办 (Chibi Astronaut)
    private static func drawPixelFigure(_ buf: OffsetCanvas, tick: Int) {
        // Round display stand pedestal
        buf.fillRect(13, 32, 18, 4, hex: outline)
        buf.fillRect(14, 33, 16, 2, hex: "#475569")
        buf.fillRect(15, 33, 14, 1, hex: "#94a3b8")

        // Chibi spacesuit boots & legs
        buf.fillRect(15, 28, 6, 5, hex: outline)
        buf.fillRect(23, 28, 6, 5, hex: outline)
        buf.fillRect(16, 29, 4, 3, hex: "#e2e8f0")
        buf.fillRect(24, 29, 4, 3, hex: "#e2e8f0")
        buf.fillRect(16, 31, 4, 1, hex: "#f97316")
        buf.fillRect(24, 31, 4, 1, hex: "#f97316")

        // Plump white spacesuit torso
        buf.fillRect(13, 21, 18, 9, hex: outline)
        buf.fillRect(14, 22, 16, 7, hex: "#f8fafc")
        buf.fillRect(14, 27, 16, 2, hex: "#cbd5e1")
        // Mission control chest panel
        buf.fillRect(18, 23, 8, 4, hex: "#64748b")
        buf.fillRect(19, 24, 2, 2, hex: "#f97316")
        buf.fillRect(22, 24, 3, 1, hex: "#38bdf8")
        buf.fillRect(22, 26, 3, 1, hex: "#4ade80")

        // Stubby outstretched arms (right arm holding a tiny twinkling golden pixel star!)
        buf.fillRect(10, 22, 4, 5, hex: outline)
        buf.fillRect(11, 23, 2, 3, hex: "#e2e8f0")
        buf.fillRect(30, 20, 4, 5, hex: outline)
        buf.fillRect(31, 21, 2, 3, hex: "#e2e8f0")
        let starBob = tick > 0 ? ((tick / 14) % 2) : 0
        buf.fillRect(32, 15 - starBob, 1, 5, hex: "#facc15")
        buf.fillRect(30, 17 - starBob, 5, 1, hex: "#facc15")
        buf.fillRect(31, 16 - starBob, 3, 3, hex: "#fef08a")
        buf.fillRect(32, 17 - starBob, 1, 1, hex: "#ffffff")

        // Oversized cute chibi astronaut helmet
        buf.fillRect(15, 7, 14, 16, hex: outline)
        buf.fillRect(13, 9, 18, 12, hex: outline)
        buf.fillRect(16, 8, 12, 14, hex: "#ffffff")
        buf.fillRect(14, 10, 16, 10, hex: "#f1f5f9")
        buf.fillRect(16, 8, 10, 2, hex: "#ffffff")
        // Orange ear pods on helmet
        buf.fillRect(12, 13, 2, 4, hex: "#f97316")
        buf.fillRect(30, 13, 2, 4, hex: "#f97316")
        // Glossy cosmic navy-cyan helmet visor
        buf.fillRect(16, 11, 12, 8, hex: "#1e293b")
        buf.fillRect(17, 12, 10, 6, hex: "#0f172a")
        buf.fillRect(17, 12, 10, 2, hex: "#1d4ed8")
        buf.fillRect(18, 12, 3, 2, hex: "#7dd3fc")
        buf.fillRect(18, 12, 1, 1, hex: "#ffffff")
        buf.fillRect(25, 16, 2, 1, hex: "#38bdf8")
    }

    // 9. decor_gold_trophy — 金色值班奖杯 (True Hollow Handles + Twinkling Sparkles!)
    private static func drawGoldTrophy(_ buf: OffsetCanvas, tick: Int) {
        buf.drawRadialGlow(cx: 22, cy: 17, radius: 14, r: 250, g: 204, b: 21, maxAlpha: 0.22)

        // Rich mahogany trophy pedestal + engraved gold nameplate
        buf.fillRect(12, 30, 20, 6, hex: outline)
        buf.fillRect(14, 28, 16, 3, hex: outline)
        buf.fillRect(13, 31, 18, 4, hex: "#6b3720")
        buf.fillRect(15, 29, 14, 2, hex: "#8c4a2b")
        buf.fillRect(17, 32, 10, 2, hex: "#facc15")
        buf.fillRect(18, 32, 6, 1, hex: "#fef08a")

        // Sculpted golden stem
        buf.fillRect(19, 22, 6, 7, hex: outline)
        buf.fillRect(20, 23, 4, 5, hex: "#eab308")
        buf.fillRect(20, 23, 2, 5, hex: "#fef08a")

        // Twin curved hollow golden C-handles (transparent center — works on ANY background!)
        // Left handle
        buf.fillRect(8, 11, 5, 3, hex: outline)
        buf.fillRect(8, 17, 5, 3, hex: outline)
        buf.fillRect(8, 11, 3, 9, hex: outline)
        buf.fillRect(9, 12, 3, 1, hex: "#f59e0b")
        buf.fillRect(9, 18, 3, 1, hex: "#d97706")
        buf.fillRect(9, 12, 1, 7, hex: "#f59e0b")
        // Right handle
        buf.fillRect(31, 11, 5, 3, hex: outline)
        buf.fillRect(31, 17, 5, 3, hex: outline)
        buf.fillRect(33, 11, 3, 9, hex: outline)
        buf.fillRect(32, 12, 3, 1, hex: "#d97706")
        buf.fillRect(32, 18, 3, 1, hex: "#b45309")
        buf.fillRect(34, 12, 1, 7, hex: "#d97706")

        // Gleaming solid-gold chalice cup
        buf.fillRect(12, 8, 20, 11, hex: outline)
        buf.fillRect(14, 18, 16, 5, hex: outline)
        buf.fillRect(16, 21, 12, 3, hex: outline)
        buf.fillRect(13, 9, 18, 9, hex: "#f59e0b")
        buf.fillRect(15, 18, 14, 4, hex: "#d97706")
        buf.fillRect(17, 21, 10, 2, hex: "#b45309")
        // Top rim highlight & vertical specular shine
        buf.fillRect(13, 9, 18, 2, hex: "#fde047")
        buf.fillRect(15, 11, 4, 9, hex: "#fef08a")
        buf.fillRect(16, 11, 2, 8, hex: "#ffffff")
        // Subtle embossed star in center
        buf.fillRect(22, 13, 2, 3, hex: "#b45309")
        buf.fillRect(21, 14, 4, 1, hex: "#b45309")

        // Twinkling pixel sparkles!
        let sp = (tick / 12) % 2 == 0
        if sp || tick == 0 {
            buf.fillRect(8, 6, 1, 3, hex: "#ffffff")
            buf.fillRect(7, 7, 3, 1, hex: "#ffffff")
        }
        if !sp || tick == 0 {
            buf.fillRect(35, 7, 1, 3, hex: "#fef08a")
            buf.fillRect(34, 8, 3, 1, hex: "#fef08a")
            buf.fillRect(36, 23, 2, 2, hex: "#ffffff")
        }
    }

    // 10. decor_plush_perch — 奶油软垫窝
    private static func drawPlushPerch(_ buf: OffsetCanvas) {
        // Woven warm rattan basket outer rim
        buf.fillRect(6, 20, 32, 15, hex: outline)
        buf.fillRect(8, 18, 28, 17, hex: outline)
        buf.fillRect(7, 21, 30, 13, hex: "#b8824a")
        buf.fillRect(9, 19, 26, 14, hex: "#c9965d")
        // Braided basket crosshatch weave texture
        for wy in stride(from: 24, to: 33, by: 3) {
            buf.fillRect(7, wy, 30, 1, hex: "#8c5c2e")
            let off = ((wy / 3) % 2 == 0) ? 0 : 3
            for wx in stride(from: 8 + off, to: 36, by: 6) {
                buf.fillRect(wx, wy + 1, 3, 2, hex: "#a6713c")
            }
        }
        buf.fillRect(7, 32, 30, 2, hex: "#754b24")

        // Plush puffy cream-oatmeal cat cushion overflowing the rim!
        buf.fillRect(9, 14, 26, 11, hex: outline)
        buf.fillRect(11, 12, 22, 13, hex: outline)
        buf.fillRect(10, 15, 24, 9, hex: "#faf2e4")
        buf.fillRect(12, 13, 20, 11, hex: "#fffaf0")
        buf.fillRect(12, 21, 20, 3, hex: "#e6d5bc")
        // Cozy central cat nap indentation + terracotta piping
        buf.fillRect(15, 17, 14, 3, hex: "#efe2cd")
        buf.fillRect(11, 23, 22, 1, hex: "#d97757")

        // Compact cozy coral-pink mini paw cushion tucked low in the right inner corner (never clips behind sleeping pets!)
        buf.fillRect(25, 17, 9, 6, hex: outline)
        buf.fillRect(26, 18, 7, 4, hex: "#f48c84")
        buf.fillRect(27, 18, 5, 1, hex: "#fbb6ae")
        buf.fillRect(28, 20, 2, 1, hex: "#fff7ed")
        buf.fillRect(27, 19, 1, 1, hex: "#fff7ed")
        buf.fillRect(30, 19, 1, 1, hex: "#fff7ed")
    }

    // 11. decor_succulent_row — 多肉小排盆
    private static func drawSucculentRow(_ buf: OffsetCanvas, tick: Int) {
        let sway = tick > 0 ? ((tick / 30) % 2) : 0
        // Warm wooden plant tray sitting on oak shelf
        buf.fillRect(5, 31, 34, 5, hex: outline)
        buf.fillRect(6, 32, 32, 3, hex: "#8c5c34")
        buf.fillRect(6, 32, 32, 1, hex: "#b58255")

        // POT 1 (Left — Terracotta pot + Rosette Echeveria)
        buf.fillRect(7, 23, 9, 9, hex: outline)
        buf.fillRect(8, 24, 7, 7, hex: "#c96846")
        buf.fillRect(7, 23, 9, 2, hex: "#de7e5b")
        buf.fillRect(8, 25, 2, 6, hex: "#e89474")
        buf.fillRect(6, 17, 11, 7, hex: outline)
        buf.fillRect(8, 15, 7, 8, hex: outline)
        buf.fillRect(7, 18, 9, 5, hex: "#22c55e")
        buf.fillRect(9, 16, 5, 6, hex: "#4ade80")
        buf.fillRect(10, 17, 3, 3, hex: "#bbf7d0")
        buf.fillRect(11, 18, 1, 1, hex: "#f9a8d4")

        // POT 2 (Center — Cream ceramic pot + Bunny-Ear Cactus with pink bloom!)
        buf.fillRect(17, 23, 10, 9, hex: outline)
        buf.fillRect(18, 24, 8, 7, hex: "#f5ebdc")
        buf.fillRect(18, 24, 8, 2, hex: "#ffffff")
        buf.fillRect(18, 28, 8, 2, hex: "#d9a441")
        buf.fillRect(19, 12, 6, 12, hex: outline)
        buf.fillRect(16, 14, 4, 6, hex: outline)
        buf.fillRect(24, 15, 4, 6, hex: outline)
        buf.fillRect(20, 13, 4, 10, hex: "#16a34a")
        buf.fillRect(21, 13, 2, 9, hex: "#4ade80")
        buf.fillRect(17, 15, 2, 4, hex: "#22c55e")
        buf.fillRect(25, 16, 2, 4, hex: "#22c55e")
        buf.fillRect(20 + sway, 9, 4, 4, hex: outline)
        buf.fillRect(21 + sway, 10, 2, 2, hex: "#f472b6")
        buf.fillRect(21 + sway, 10, 1, 1, hex: "#fbcfe8")

        // POT 3 (Right — Sage pot + Plump Jade Pearls)
        buf.fillRect(28, 23, 9, 9, hex: outline)
        buf.fillRect(29, 24, 7, 7, hex: "#5f8567")
        buf.fillRect(28, 23, 9, 2, hex: "#7ba383")
        buf.fillRect(28, 16, 9, 8, hex: outline)
        buf.fillRect(30, 14, 5, 9, hex: outline)
        buf.fillRect(29, 17, 7, 6, hex: "#15803d")
        buf.fillRect(29, 17, 3, 4, hex: "#4ade80")
        buf.fillRect(33, 18, 3, 4, hex: "#22c55e")
        buf.fillRect(31, 15, 3, 4, hex: "#86efac")
    }

    // 12. decor_vinyl_classic — 黑胶唱机
    private static func drawVinylClassic(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        // Floating cozy golden-coral pixel music notes when active / spinning
        if isActive {
            let bob = tick > 0 ? ((tick / 8) % 2) : 0
            buf.fillRect(13, 7 - bob, 2, 6, hex: "#f59e0b")
            buf.fillRect(15, 7 - bob, 5, 2, hex: "#f59e0b")
            buf.fillRect(19, 7 - bob, 2, 5, hex: "#f59e0b")
            buf.fillRect(11, 11 - bob, 3, 3, hex: "#fbbf24")
            buf.fillRect(17, 11 - bob, 3, 3, hex: "#fbbf24")
            buf.fillRect(31, 9 + bob, 2, 5, hex: "#fb7185")
            buf.fillRect(33, 9 + bob, 2, 2, hex: "#fb7185")
            buf.fillRect(29, 12 + bob, 3, 2, hex: "#fda4af")
        }

        // Little brass feet
        buf.fillRect(8, 33, 4, 3, hex: outline)
        buf.fillRect(9, 34, 2, 1, hex: "#d9a441")
        buf.fillRect(32, 33, 4, 3, hex: outline)
        buf.fillRect(33, 34, 2, 1, hex: "#d9a441")

        // Warm walnut turntable plinth (2.5D top + front)
        buf.fillRect(6, 17, 32, 17, hex: outline)
        buf.fillRect(7, 18, 30, 10, hex: "#8f5c35")
        buf.fillRect(7, 18, 30, 2, hex: "#b58052")
        buf.fillRect(7, 28, 30, 5, hex: "#633d20")
        // Front speed switch & brass volume knob
        buf.fillRect(10, 30, 3, 2, hex: isActive ? "#4ade80" : "#cbd5e1")
        buf.fillRect(31, 29, 3, 3, hex: "#e5b44b")
        buf.fillRect(32, 29, 1, 1, hex: "#fef08a")

        // Glossy spinning black LP vinyl record
        buf.fillRect(11, 18, 16, 10, hex: "#17181f")
        buf.fillRect(13, 17, 12, 12, hex: "#17181f")
        buf.fillRect(12, 19, 14, 8, hex: "#272a36")
        buf.fillRect(14, 20, 10, 6, hex: "#17181f")
        // Rotating light shine across vinyl grooves when spinning!
        let rot = isActive && tick > 0 ? ((tick / 5) % 3) : 0
        buf.fillRect(13 + rot * 2, 19, 3, 1, hex: "#64748b")
        buf.fillRect(22 - rot * 2, 26, 3, 1, hex: "#475569")
        // Warm terracotta LP center label + spindle dot
        buf.fillRect(16, 21, 6, 4, hex: isActive ? "#ea580c" : "#9c5634")
        buf.fillRect(17, 21, 4, 2, hex: isActive ? "#fb923c" : "#b86b42")
        buf.fillRect(18, 22, 2, 1, hex: "#fef08a")

        // Brushed silver S-curve tonearm resting on right edge of vinyl (swings onto groove when active)
        buf.fillRect(31, 19, 4, 4, hex: "#cbd5e1")
        buf.fillRect(32, 20, 2, 2, hex: "#64748b")
        let armShift = isActive ? 0 : 2
        buf.fillRect(29 + armShift, 22, 3, 2, hex: "#e2e8f0")
        buf.fillRect(26 + armShift, 24, 4, 2, hex: "#e2e8f0")
        buf.fillRect(24 + armShift, 25, 3, 2, hex: "#ef4444")
    }

    // 13. decor_studio_monitors — 监听音箱 (Matched Pair)
    private static func drawStudioMonitors(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        let thump = (isActive && tick > 0 && (tick / 6) % 2 == 0) ? 1 : 0
        let xs = [6, 24]
        for sx in xs {
            buf.fillRect(sx, 11, 14, 24, hex: outline)
            buf.fillRect(sx + 1, 12, 12, 22, hex: "#855331")
            buf.fillRect(sx + 1, 12, 12, 2, hex: "#ad7349")
            buf.fillRect(sx + 1, 32, 12, 2, hex: "#5c361d")

            buf.fillRect(sx + 2, 14, 10, 18, hex: "#242731")
            buf.fillRect(sx + 2, 14, 10, 1, hex: "#3c4152")

            // Upper silk-dome tweeter
            buf.fillRect(sx + 5, 16, 4, 4, hex: "#475569")
            buf.fillRect(sx + 6, 17, 2, 2, hex: "#14171f")
            buf.fillRect(sx + 6, 17, 1, 1, hex: "#cbd5e1")

            // Iconic lower golden-kevlar woofer cone (gentle rhythm thump when music playing!)
            buf.fillRect(sx + 4, 22, 6, 8, hex: "#14171f")
            buf.fillRect(sx + 3, 23, 8, 6, hex: "#14171f")
            buf.fillRect(sx + 4 - thump, 23, 6 + thump * 2, 6, hex: "#eab308")
            buf.fillRect(sx + 5, 23, 4, 2, hex: "#fef08a")
            buf.fillRect(sx + 5, 25, 4, 2, hex: "#1e2028")
            buf.fillRect(sx + 6, 25, 1, 1, hex: "#64748b")

            // Subtle emerald power indicator LED
            buf.fillRect(sx + 9, 30, 2, 1, hex: isActive ? "#4ade80" : "#57534e")
        }
    }

    // 14. decor_warm_neon_sign — 暖光灯牌 (Glowing Amber Paw Sign)
    private static func drawWarmNeonSign(_ buf: OffsetCanvas, tick: Int, isActive: Bool) {
        buf.fillRect(21, 5, 2, 2, hex: "#cbd5e1")
        buf.fillRect(16, 7, 12, 1, hex: "#6e482c")

        buf.blendRect(9, 10, 28, 22, hex: "#170e0a", alpha: 0.42)
        buf.fillRect(7, 8, 30, 22, hex: outline)
        buf.fillRect(8, 9, 28, 20, hex: "#3d2518")
        buf.fillRect(8, 9, 28, 2, hex: "#5c3926")
        buf.strokeRect(9, 10, 26, 18, hex: isActive ? "#f59e0b" : "#57534e", alpha: isActive ? 0.62 : 0.40)

        let pulse = (tick / 14) % 2 == 0
        if isActive {
            buf.drawRadialGlow(cx: 22, cy: 19, radius: 13, r: 251, g: 191, b: 36, maxAlpha: pulse ? 0.46 : 0.34)
        }

        let glowHex = isActive ? "#f59e0b" : "#57534e"
        let coreHex = isActive ? (pulse ? "#fef08a" : "#fde047") : "#78716c"
        let hiHex = isActive ? "#ffffff" : "#a8a29e"

        buf.blendRect(13, 12, 4, 5, hex: glowHex, alpha: 0.85)
        buf.blendRect(18, 10, 4, 5, hex: glowHex, alpha: 0.85)
        buf.blendRect(23, 10, 4, 5, hex: glowHex, alpha: 0.85)
        buf.blendRect(28, 12, 4, 5, hex: glowHex, alpha: 0.85)
        buf.blendRect(16, 17, 13, 9, hex: glowHex, alpha: 0.85)

        buf.fillRect(14, 13, 2, 3, hex: coreHex)
        buf.fillRect(19, 11, 2, 3, hex: coreHex)
        buf.fillRect(24, 11, 2, 3, hex: coreHex)
        buf.fillRect(29, 13, 2, 3, hex: coreHex)
        buf.fillRect(14, 13, 1, 2, hex: hiHex)
        buf.fillRect(19, 11, 1, 2, hex: hiHex)
        buf.fillRect(24, 11, 1, 2, hex: hiHex)
        buf.fillRect(29, 13, 1, 2, hex: hiHex)

        buf.fillRect(18, 18, 9, 6, hex: coreHex)
        buf.fillRect(17, 20, 11, 4, hex: coreHex)
        buf.fillRect(19, 19, 7, 4, hex: isActive ? "#fef9c3" : "#a8a29e")
        buf.fillRect(20, 19, 3, 2, hex: hiHex)

        buf.fillRect(21, 30, 2, 4, hex: "#261b18")
    }

    // 15. decor_badge_board — 暖木勋章框 (Wall Frame with 3 Pixel Medals)
    private static func drawBadgeBoard(_ buf: OffsetCanvas) {
        buf.fillRect(21, 4, 2, 2, hex: "#8c5c34")
        buf.fillRect(17, 6, 10, 1, hex: "#a67851")
        buf.blendRect(7, 9, 32, 23, hex: outline, alpha: 0.22)

        buf.fillRect(5, 7, 34, 23, hex: outline)
        buf.fillRect(6, 8, 32, 21, hex: "#9c6b42")
        buf.fillRect(6, 8, 32, 2, hex: "#c79465")
        buf.fillRect(6, 27, 32, 2, hex: "#6e4728")
        buf.fillRect(9, 11, 26, 15, hex: "#dcc3a3")
        buf.fillRect(9, 11, 26, 2, hex: "#c4a782")
        buf.strokeRect(9, 11, 26, 15, hex: "#7d5432", alpha: 0.55)

        buf.fillRect(12, 13, 5, 4, hex: "#dc2626")
        buf.fillRect(13, 13, 3, 3, hex: "#f87171")
        buf.fillRect(11, 16, 7, 7, hex: outline)
        buf.fillRect(12, 17, 5, 5, hex: "#ef4444")
        buf.fillRect(13, 18, 3, 3, hex: "#facc15")
        buf.fillRect(13, 18, 1, 1, hex: "#ffffff")

        buf.fillRect(20, 13, 4, 3, hex: "#f59e0b")
        buf.fillRect(19, 15, 6, 8, hex: outline)
        buf.fillRect(20, 16, 4, 6, hex: "#facc15")
        buf.fillRect(20, 16, 2, 2, hex: "#fef9c3")
        buf.fillRect(21, 18, 2, 2, hex: "#d97706")

        buf.fillRect(27, 13, 5, 4, hex: "#2563eb")
        buf.fillRect(26, 16, 7, 7, hex: outline)
        buf.fillRect(27, 17, 5, 5, hex: "#38bdf8")
        buf.fillRect(28, 18, 3, 3, hex: "#e0f2fe")
        buf.fillRect(29, 19, 1, 1, hex: "#ffffff")
    }

    // 16. decor_botanical_frame — 植物挂画 (Nordic Monstera Print)
    private static func drawBotanicalFrame(_ buf: OffsetCanvas) {
        buf.fillRect(21, 3, 2, 2, hex: "#8c5c34")
        buf.blendRect(11, 7, 24, 26, hex: outline, alpha: 0.22)

        buf.fillRect(9, 5, 26, 26, hex: outline)
        buf.fillRect(10, 6, 24, 24, hex: "#a8774d")
        buf.fillRect(10, 6, 24, 2, hex: "#cc9a6e")
        buf.fillRect(10, 28, 24, 2, hex: "#734c2d")

        buf.fillRect(12, 8, 20, 20, hex: "#fbf7ee")
        buf.fillRect(12, 8, 20, 1, hex: "#e5dcc9")

        buf.fillRect(15, 11, 14, 14, hex: "#f5e3cc")
        buf.fillRect(16, 10, 12, 1, hex: "#f5e3cc")

        buf.fillRect(16, 12, 12, 10, hex: "#15803d")
        buf.fillRect(17, 11, 10, 11, hex: "#22c55e")
        buf.fillRect(18, 12, 5, 5, hex: "#4ade80")
        buf.fillRect(16, 15, 3, 1, hex: "#f5e3cc")
        buf.fillRect(16, 18, 3, 1, hex: "#f5e3cc")
        buf.fillRect(25, 14, 3, 1, hex: "#f5e3cc")
        buf.fillRect(25, 17, 3, 1, hex: "#f5e3cc")
        buf.fillRect(21, 12, 2, 13, hex: "#14532d")
        buf.fillRect(21, 12, 1, 9, hex: "#86efac")
        buf.fillRect(23, 21, 5, 3, hex: "#22c55e")
        buf.fillRect(24, 21, 3, 1, hex: "#4ade80")
    }

    private static func drawFallbackParcel(_ buf: OffsetCanvas) {
        buf.fillRect(12, 16, 20, 19, hex: outline)
        buf.fillRect(13, 17, 18, 17, hex: "#d99b52")
        buf.fillRect(13, 17, 18, 3, hex: "#ebb973")
        buf.fillRect(20, 17, 4, 17, hex: "#e11d48")
        buf.fillRect(13, 24, 18, 3, hex: "#e11d48")
        buf.fillRect(18, 13, 8, 4, hex: "#fb7185")
    }

    // MARK: - Miniature Room Theme Helper

    private struct MiniThemePalette {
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
        let isDarkTheme: Bool
        let isMatcha: Bool
        let isBrick: Bool
        let isOrbital: Bool
    }

    private static func miniPalette(for theme: RoomTheme) -> MiniThemePalette {
        switch theme {
        case .nordicWarm:
            return MiniThemePalette(
                ceiling: "#c9b89e", ceilingTrim: "#e8dcc8",
                wallMain: "#eadec9", wallAccent: "#dfd0b6", wallWainscot: "#cbb494", sideWall: "#d8c6aa",
                baseboard: "#8f6743", floorBase: "#b5834e", floorMid: "#bf8d57", floorFront: "#c89762", floorSeam: "#94673a",
                rugBorder: "#b85d43", rugFill: "#d99b76", rugPattern: "#f3e3cc",
                woodTop: "#855736", woodFront: "#664026", woodDark: "#452917", woodEdge: "#a8754e",
                cushionMain: "#f5e6d0", cushionTrim: "#c86f50",
                lampShade: "#2f6b55", lampBrass: "#d9a441",
                isDarkTheme: false, isMatcha: false, isBrick: false, isOrbital: false
            )
        case .matchaTea:
            return MiniThemePalette(
                ceiling: "#c9c4af", ceilingTrim: "#e4e0ce",
                wallMain: "#ece8d8", wallAccent: "#ded9c3", wallWainscot: "#a8875e", sideWall: "#dfd9c3",
                baseboard: "#6b5035", floorBase: "#aeb682", floorMid: "#b9c08d", floorFront: "#c3ca98", floorSeam: "#4b5947",
                rugBorder: "#4e6e48", rugFill: "#7d9e6f", rugPattern: "#e3ecd4",
                woodTop: "#9e774e", woodFront: "#7c5b3a", woodDark: "#543c24", woodEdge: "#ba9368",
                cushionMain: "#8eb07c", cushionTrim: "#4a6642",
                lampShade: "#f6e6bf", lampBrass: "#a37b4b",
                isDarkTheme: false, isMatcha: true, isBrick: false, isOrbital: false
            )
        case .sunsetLoft:
            return MiniThemePalette(
                ceiling: "#5e332c", ceilingTrim: "#874b3e",
                wallMain: "#914d3f", wallAccent: "#7d3f33", wallWainscot: "#633229", sideWall: "#783d32",
                baseboard: "#47251c", floorBase: "#5c3b2a", floorMid: "#694431", floorFront: "#754d38", floorSeam: "#42281c",
                rugBorder: "#d4844c", rugFill: "#9e5143", rugPattern: "#f2c694",
                woodTop: "#6e442c", woodFront: "#52301d", woodDark: "#361e11", woodEdge: "#946142",
                cushionMain: "#e8b482", cushionTrim: "#8f3f36",
                lampShade: "#d97736", lampBrass: "#e6b450",
                isDarkTheme: false, isMatcha: false, isBrick: true, isOrbital: false
            )
        case .midnightDesk:
            return MiniThemePalette(
                ceiling: "#1c1512", ceilingTrim: "#362822",
                wallMain: "#2e221d", wallAccent: "#261c18", wallWainscot: "#3d2d25", sideWall: "#241a16",
                baseboard: "#1b1310", floorBase: "#2b1f19", floorMid: "#33251e", floorFront: "#3b2b23", floorSeam: "#1d1410",
                rugBorder: "#8c4a32", rugFill: "#5c3128", rugPattern: "#c98b5b",
                woodTop: "#5c3b26", woodFront: "#42291a", woodDark: "#29180f", woodEdge: "#7d5338",
                cushionMain: "#b57d56", cushionTrim: "#6e3828",
                lampShade: "#c78634", lampBrass: "#e5b454",
                isDarkTheme: true, isMatcha: false, isBrick: false, isOrbital: false
            )
        case .retroStudio:
            return MiniThemePalette(
                ceiling: "#59483b", ceilingTrim: "#8c7258",
                wallMain: "#b87a56", wallAccent: "#a36746", wallWainscot: "#6e4934", sideWall: "#9c6244",
                baseboard: "#4f3425", floorBase: "#7a5838", floorMid: "#876340", floorFront: "#946f4a", floorSeam: "#573d26",
                rugBorder: "#567054", rugFill: "#c98b49", rugPattern: "#f5e3c1",
                woodTop: "#8c5c34", woodFront: "#6b4324", woodDark: "#452915", woodEdge: "#b37b4b",
                cushionMain: "#f0dec0", cushionTrim: "#567054",
                lampShade: "#d4882a", lampBrass: "#e3b652",
                isDarkTheme: false, isMatcha: false, isBrick: true, isOrbital: false
            )
        case .orbitalDeck:
            return MiniThemePalette(
                ceiling: "#202530", ceilingTrim: "#4a5568",
                wallMain: "#2b3240", wallAccent: "#242a36", wallWainscot: "#384152", sideWall: "#222834",
                baseboard: "#191e27", floorBase: "#323845", floorMid: "#3a4150", floorFront: "#424a5c", floorSeam: "#242934",
                rugBorder: "#d99a4e", rugFill: "#475266", rugPattern: "#f3e5cc",
                woodTop: "#5a6375", woodFront: "#444c5c", woodDark: "#2a303b", woodEdge: "#8a95a8",
                cushionMain: "#e8dfd1", cushionTrim: "#d99a4e",
                lampShade: "#e8dfd1", lampBrass: "#e0b366",
                isDarkTheme: true, isMatcha: false, isBrick: false, isOrbital: true
            )
        }
    }

    private static func drawMiniWindow(_ buf: PixelBuffer, theme: RoomTheme, p: MiniThemePalette) {
        let wx = 26
        let wy = 7
        let ww = 30
        let wh = 13

        // Frame border
        buf.fillRect(wx - 1, wy - 1, ww + 2, wh + 2, hex: p.isOrbital ? "#64748b" : p.woodDark)
        buf.fillRect(wx, wy, ww, wh, hex: p.isOrbital ? "#0b1020" : "#8fd0f5")

        switch theme {
        case .nordicWarm:
            // Sunny blue sky + fluffy cloud + warm rolling green hills
            buf.fillRect(wx, wy, ww, 5, hex: "#6bb8eb")
            buf.fillRect(wx, wy + 5, ww, 4, hex: "#a8dcf8")
            buf.fillRect(wx + 4, wy + 2, 7, 2, hex: "#ffffff")
            buf.fillRect(wx + 20, wy + 3, 6, 2, hex: "#ffffff")
            buf.fillRect(wx, wy + 9, ww, 4, hex: "#6ea86d")
            buf.fillRect(wx + 12, wy + 8, 12, 2, hex: "#85bf7c")
        case .matchaTea:
            // Soft morning mist + bamboo stalks + shoji wooden lattice
            buf.fillRect(wx, wy, ww, 7, hex: "#dce9cf")
            buf.fillRect(wx, wy + 7, ww, 6, hex: "#b8cfa4")
            buf.fillRect(wx + 6, wy + 1, 2, 11, hex: "#5a7d52")
            buf.fillRect(wx + 21, wy + 2, 2, 10, hex: "#6d9462")
            buf.fillRect(wx + 8, wy + 4, 3, 1, hex: "#5a7d52")
            buf.fillRect(wx + 18, wy + 5, 3, 1, hex: "#6d9462")
            // Shoji crossbars
            buf.fillRect(wx, wy + 6, ww, 1, hex: p.woodFront)
            buf.fillRect(wx + 10, wy, 1, wh, hex: p.woodFront)
            buf.fillRect(wx + 20, wy, 1, wh, hex: p.woodFront)
        case .sunsetLoft:
            // Fiery coral-amber sunset sky + glowing golden sun + city roof silhouette
            buf.fillRect(wx, wy, ww, 4, hex: "#c85a53")
            buf.fillRect(wx, wy + 4, ww, 4, hex: "#ee8858")
            buf.fillRect(wx, wy + 8, ww, 3, hex: "#f7c572")
            buf.fillRect(wx + 12, wy + 5, 6, 5, hex: "#fef08a")
            buf.fillRect(wx, wy + 10, ww, 3, hex: "#542a2b")
            buf.fillRect(wx + 4, wy + 8, 5, 3, hex: "#6e3736")
            buf.fillRect(wx + 21, wy + 9, 6, 2, hex: "#6e3736")
        case .midnightDesk:
            // Deep starry indigo night + glowing crescent moon + distant city lights
            buf.fillRect(wx, wy, ww, 7, hex: "#12182b")
            buf.fillRect(wx, wy + 7, ww, 6, hex: "#1e2742")
            buf.fillRect(wx + 5, wy + 2, 1, 1, hex: "#fef08a")
            buf.fillRect(wx + 14, wy + 3, 1, 1, hex: "#e0f2fe")
            buf.fillRect(wx + 24, wy + 2, 1, 1, hex: "#fef08a")
            buf.fillRect(wx + 19, wy + 5, 1, 1, hex: "#ffffff")
            // Crescent moon
            buf.fillRect(wx + 7, wy + 3, 4, 4, hex: "#fef08a")
            buf.fillRect(wx + 9, wy + 3, 2, 3, hex: "#12182b")
            // Distant lit buildings
            buf.fillRect(wx, wy + 10, ww, 3, hex: "#0e121f")
            buf.fillRect(wx + 4, wy + 11, 1, 1, hex: "#fbbf24")
            buf.fillRect(wx + 16, wy + 11, 2, 1, hex: "#fbbf24")
            buf.fillRect(wx + 25, wy + 11, 1, 1, hex: "#38bdf8")
        case .retroStudio:
            // Golden warm afternoon sky + acoustic loft mullions
            buf.fillRect(wx, wy, ww, 6, hex: "#82b7d9")
            buf.fillRect(wx, wy + 6, ww, 5, hex: "#f5d49f")
            buf.fillRect(wx + 6, wy + 3, 6, 2, hex: "#fffaf0")
            buf.fillRect(wx, wy + 10, ww, 3, hex: "#8f6246")
            buf.fillRect(wx + 14, wy, 2, wh, hex: p.woodDark)
            buf.fillRect(wx, wy + 6, ww, 1, hex: p.woodDark)
        case .orbitalDeck:
            // Deep cosmos + twinkling starfield + glowing cyan-blue Earth limb curvature!
            buf.fillRect(wx, wy, ww, wh, hex: "#070b18")
            buf.fillRect(wx + 4, wy + 2, 1, 1, hex: "#ffffff")
            buf.fillRect(wx + 11, wy + 4, 1, 1, hex: "#bae6fd")
            buf.fillRect(wx + 19, wy + 2, 1, 1, hex: "#fef08a")
            buf.fillRect(wx + 25, wy + 5, 1, 1, hex: "#ffffff")
            buf.fillRect(wx + 7, wy + 6, 1, 1, hex: "#93c5fd")
            // Curved glowing Earth atmosphere arc along lower viewport
            buf.fillRect(wx + 5, wy + 9, 20, 4, hex: "#0284c7")
            buf.fillRect(wx + 2, wy + 10, 26, 3, hex: "#0369a1")
            buf.fillRect(wx + 7, wy + 9, 16, 1, hex: "#7dd3fc") // Atmospheric cyan glow
            buf.fillRect(wx + 10, wy + 10, 5, 2, hex: "#22c55e") // Green continent patch
            buf.fillRect(wx + 19, wy + 11, 4, 2, hex: "#e0f2fe") // Cloud swirl
            // Chamfered viewport corners
            buf.fillRect(wx, wy, 2, 2, hex: "#475569")
            buf.fillRect(wx + ww - 2, wy, 2, 2, hex: "#475569")
            buf.fillRect(wx, wy + wh - 2, 2, 2, hex: "#475569")
            buf.fillRect(wx + ww - 2, wy + wh - 2, 2, 2, hex: "#475569")
        }

        // Window sill ledge
        buf.fillRect(wx - 2, wy + wh, ww + 4, 2, hex: p.isOrbital ? "#8a95a8" : p.woodEdge)
    }
}
