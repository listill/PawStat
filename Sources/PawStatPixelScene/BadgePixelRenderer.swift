import Foundation
import CoreGraphics
import PawStatCore

/// Hand-crafted `28×28` Nearest-Neighbor pixel medal renderer for all 20 `PawBadgeDefinition` items.
/// Uses PawStat's warm chocolate `#2b2026` outline, distinct tier silhouettes & ribbons
/// (`bronze` shield, `silver` octagon, `gold` starburst, `legend` crowned prism),
/// 20 unique pixel center emblems, and an etched dark lock state for unearned badges.
public enum BadgePixelRenderer {
    private static let outline = "#2b2026"

    /// Renders a crisp `28×28` transparent-background pixel badge (`CGImage`).
    /// Scale with `.interpolation(.none)` in SwiftUI for razor-sharp pixel edges.
    public static func renderBadgeCGImage(badge: PawBadgeDefinition, unlocked: Bool) -> CGImage? {
        let buf = PixelBuffer(width: 28, height: 28)

        if unlocked {
            drawUnlockedRibbonAndFrame(buf, tier: badge.tier)
            drawEmblem(buf, badgeId: badge.id, accentHex: badge.accentHex, locked: false)
            drawTierSparkles(buf, tier: badge.tier)
        } else {
            drawLockedRibbonAndFrame(buf, tier: badge.tier)
            drawEmblem(buf, badgeId: badge.id, accentHex: "#5c5054", locked: true)
            drawBrassPadlock(buf)
        }

        return buf.makeCGImage()
    }

    // MARK: - 1. Tier Silhouettes & Ribbons (Unlocked)

    private static func drawUnlockedRibbonAndFrame(_ buf: PixelBuffer, tier: PawBadgeTier) {
        switch tier {
        case .bronze:
            // Warm cinnamon ribbon + classic antique bronze shield
            drawTopRibbon(buf, main: "#b45309", light: "#d97706", shade: "#78350f", stripe: "#fef3c7")
            // Shield outer outline (x: 5..22, y: 7..25)
            buf.fillRect(6, 7, 16, 12, hex: outline)
            buf.fillRect(5, 8, 18, 10, hex: outline)
            buf.fillRect(7, 19, 14, 3, hex: outline)
            buf.fillRect(9, 22, 10, 2, hex: outline)
            buf.fillRect(11, 24, 6, 2, hex: outline)
            // Antique bronze metallic bevel
            buf.fillRect(7, 8, 14, 11, hex: "#b86b35")
            buf.fillRect(6, 9, 16, 9, hex: "#b86b35")
            buf.fillRect(8, 19, 12, 2, hex: "#945124")
            buf.fillRect(10, 21, 8, 2, hex: "#945124")
            buf.fillRect(12, 23, 4, 2, hex: "#783f1a")
            // Upper rim shine
            buf.fillRect(7, 8, 14, 2, hex: "#e5a067")
            buf.fillRect(7, 8, 5, 1, hex: "#fde2c4")
            // Deep warm walnut inner medallion well
            buf.fillRect(8, 10, 12, 9, hex: "#382420")
            buf.fillRect(9, 19, 10, 2, hex: "#2d1c19")
            buf.fillRect(11, 21, 6, 1, hex: "#2d1c19")

        case .silver:
            // Ice-blue twin ribbon + gleaming silver octagonal medal
            drawTopRibbon(buf, main: "#0284c7", light: "#38bdf8", shade: "#075985", stripe: "#e0f2fe")
            // Crisp octagon outline (centered at 14, 16)
            buf.fillRect(9, 7, 10, 19, hex: outline)
            buf.fillRect(7, 9, 14, 15, hex: outline)
            buf.fillRect(5, 11, 18, 11, hex: outline)
            // Brushed silver body
            buf.fillRect(9, 8, 10, 17, hex: "#cbd5e1")
            buf.fillRect(7, 10, 14, 13, hex: "#cbd5e1")
            buf.fillRect(6, 12, 16, 9, hex: "#b8c5d6")
            // Bright specular silver highlight + lower steel shade
            buf.fillRect(9, 8, 10, 2, hex: "#f8fafc")
            buf.fillRect(7, 10, 5, 2, hex: "#f1f5f9")
            buf.fillRect(9, 23, 10, 2, hex: "#64748b")
            buf.fillRect(7, 21, 14, 2, hex: "#94a3b8")
            // Deep indigo-slate inner medallion well
            buf.fillRect(10, 10, 8, 13, hex: "#242b3d")
            buf.fillRect(8, 12, 12, 9, hex: "#242b3d")

        case .gold:
            // Crimson royal ribbon + radiant solid-gold scalloped starburst medal
            drawTopRibbon(buf, main: "#dc2626", light: "#f87171", shade: "#991b1b", stripe: "#fef08a")
            // 8-point starburst outer points
            buf.fillRect(12, 5, 4, 22, hex: outline)
            buf.fillRect(3, 14, 22, 4, hex: outline)
            buf.fillRect(7, 7, 14, 18, hex: outline)
            buf.fillRect(5, 9, 18, 14, hex: outline)
            // Radiant solid gold fill
            buf.fillRect(13, 6, 2, 20, hex: "#facc15")
            buf.fillRect(4, 15, 20, 2, hex: "#facc15")
            buf.fillRect(8, 8, 12, 16, hex: "#f59e0b")
            buf.fillRect(6, 10, 16, 12, hex: "#f59e0b")
            // Luminous top highlights & warm burnished bottom
            buf.fillRect(8, 8, 12, 2, hex: "#fef08a")
            buf.fillRect(6, 10, 5, 2, hex: "#fde047")
            buf.fillRect(13, 6, 2, 2, hex: "#ffffff")
            buf.fillRect(8, 22, 12, 2, hex: "#b45309")
            // Rich espresso-plum inner jewel field
            buf.fillRect(9, 10, 10, 12, hex: "#2e1e26")
            buf.fillRect(8, 12, 12, 8, hex: "#2e1e26")

        case .legend:
            // Royal amethyst & gold twin ribbons + crowned prismatic grand medal!
            // Side royal purple ribbons peeking behind
            buf.fillRect(4, 3, 7, 6, hex: outline)
            buf.fillRect(5, 4, 5, 4, hex: "#7c3aed")
            buf.fillRect(6, 4, 2, 4, hex: "#c084fc")
            buf.fillRect(17, 3, 7, 6, hex: outline)
            buf.fillRect(18, 4, 5, 4, hex: "#7c3aed")
            buf.fillRect(20, 4, 2, 4, hex: "#c084fc")

            // Prismatic diamond/star outer aura
            buf.fillRect(11, 5, 6, 22, hex: outline)
            buf.fillRect(3, 13, 22, 6, hex: outline)
            buf.fillRect(6, 7, 16, 18, hex: outline)
            buf.fillRect(4, 9, 20, 14, hex: outline)
            // Gleaming royal gold + amethyst corner accents
            buf.fillRect(12, 6, 4, 20, hex: "#facc15")
            buf.fillRect(4, 14, 20, 4, hex: "#facc15")
            buf.fillRect(7, 8, 14, 16, hex: "#f59e0b")
            buf.fillRect(5, 10, 18, 12, hex: "#eab308")
            // Top & left bright gold highlights
            buf.fillRect(7, 8, 14, 2, hex: "#fef9c3")
            buf.fillRect(5, 10, 6, 2, hex: "#fde047")
            // 4 prismatic corner gems (violet / cyan)
            buf.fillRect(6, 9, 2, 2, hex: "#a855f7")
            buf.fillRect(20, 9, 2, 2, hex: "#38bdf8")
            buf.fillRect(6, 21, 2, 2, hex: "#38bdf8")
            buf.fillRect(20, 21, 2, 2, hex: "#a855f7")
            // Deep royal starry midnight well
            buf.fillRect(8, 10, 12, 12, hex: "#1e1633")
            buf.fillRect(7, 12, 14, 8, hex: "#1e1633")

            // Miniature golden top crown perched on legend frame
            buf.fillRect(9, 1, 10, 6, hex: outline)
            buf.fillRect(10, 2, 2, 4, hex: "#facc15")
            buf.fillRect(13, 2, 2, 4, hex: "#fef08a")
            buf.fillRect(16, 2, 2, 4, hex: "#facc15")
            buf.fillRect(10, 4, 8, 2, hex: "#f59e0b")
            buf.fillRect(13, 4, 2, 1, hex: "#ef4444") // Crown ruby
        }
    }

    private static func drawTopRibbon(_ buf: PixelBuffer, main: String, light: String, shade: String, stripe: String) {
        buf.fillRect(8, 1, 12, 7, hex: outline)
        buf.fillRect(9, 2, 10, 5, hex: main)
        buf.fillRect(9, 2, 3, 5, hex: light)
        buf.fillRect(16, 2, 3, 5, hex: shade)
        buf.fillRect(13, 2, 2, 5, hex: stripe)
        // Top metal bar clasp
        buf.fillRect(7, 1, 14, 2, hex: outline)
        buf.fillRect(8, 1, 12, 1, hex: "#e5d3b3")
    }

    // MARK: - 2. Locked Etched Silhouette & Miniature Brass Padlock

    private static func drawLockedRibbonAndFrame(_ buf: PixelBuffer, tier: PawBadgeTier) {
        // Muted dark ribbon silhouette
        buf.fillRect(8, 1, 12, 7, hex: outline)
        buf.fillRect(9, 2, 10, 5, hex: "#362d31")
        buf.fillRect(13, 2, 2, 5, hex: "#4a3f44")

        switch tier {
        case .bronze:
            buf.fillRect(6, 7, 16, 12, hex: outline)
            buf.fillRect(5, 8, 18, 10, hex: outline)
            buf.fillRect(7, 19, 14, 3, hex: outline)
            buf.fillRect(9, 22, 10, 2, hex: outline)
            buf.fillRect(11, 24, 6, 2, hex: outline)
            buf.fillRect(7, 8, 14, 11, hex: "#403539")
            buf.fillRect(6, 9, 16, 9, hex: "#403539")
            buf.fillRect(8, 19, 12, 2, hex: "#332a2d")
            buf.fillRect(10, 21, 8, 2, hex: "#332a2d")
            buf.fillRect(8, 10, 12, 9, hex: "#261e22")
            buf.fillRect(9, 19, 10, 2, hex: "#261e22")

        case .silver:
            buf.fillRect(9, 7, 10, 19, hex: outline)
            buf.fillRect(7, 9, 14, 15, hex: outline)
            buf.fillRect(5, 11, 18, 11, hex: outline)
            buf.fillRect(9, 8, 10, 17, hex: "#443a3f")
            buf.fillRect(7, 10, 14, 13, hex: "#3b3236")
            buf.fillRect(6, 12, 16, 9, hex: "#3b3236")
            buf.fillRect(10, 10, 8, 13, hex: "#251e22")
            buf.fillRect(8, 12, 12, 9, hex: "#251e22")

        case .gold, .legend:
            buf.fillRect(12, 5, 4, 22, hex: outline)
            buf.fillRect(3, 14, 22, 4, hex: outline)
            buf.fillRect(7, 7, 14, 18, hex: outline)
            buf.fillRect(5, 9, 18, 14, hex: outline)
            buf.fillRect(13, 6, 2, 20, hex: "#473c40")
            buf.fillRect(4, 15, 20, 2, hex: "#473c40")
            buf.fillRect(8, 8, 12, 16, hex: "#3c3236")
            buf.fillRect(6, 10, 16, 12, hex: "#3c3236")
            buf.fillRect(9, 10, 10, 12, hex: "#251e22")
            buf.fillRect(8, 12, 12, 8, hex: "#251e22")
        }
    }

    private static func drawBrassPadlock(_ buf: PixelBuffer) {
        // Crisp antique brass padlock anchored cleanly in bottom-right corner (x: 17..26, y: 16..26)
        // Steel shackle arc
        buf.fillRect(19, 16, 6, 5, hex: outline)
        buf.fillRect(20, 17, 4, 3, hex: "#cbd5e1")
        buf.fillRect(21, 18, 2, 2, hex: outline)
        // Brass lock body
        buf.fillRect(17, 19, 10, 8, hex: outline)
        buf.fillRect(18, 20, 8, 6, hex: "#d97706")
        buf.fillRect(18, 20, 8, 2, hex: "#fbbf24")
        buf.fillRect(18, 20, 2, 2, hex: "#fef08a")
        buf.fillRect(18, 24, 8, 2, hex: "#92400e")
        // Tiny dark keyhole
        buf.fillRect(21, 22, 2, 2, hex: outline)
        buf.fillRect(21, 24, 2, 1, hex: "#451a03")
    }

    // MARK: - 3. All 20 Hand-Crafted Center Pixel Emblems (Centered around x: 14, y: 16)

    private static func drawEmblem(_ buf: PixelBuffer, badgeId: String, accentHex: String, locked: Bool) {
        let primary = locked ? "#5a4d52" : accentHex
        let hi = locked ? "#73646a" : "#ffffff"
        let soft = locked ? "#473c40" : PixelBuffer.shadeHex(accentHex, factor: 0.35)
        let dark = locked ? "#332a2e" : PixelBuffer.shadeHex(accentHex, factor: -0.30)

        switch badgeId {
        case "first_pet":
            // Cute plump pixel paw print (4 toe beans + heart-like pad)
            let padCol = locked ? primary : "#fbbf24"
            let hiCol = locked ? hi : "#fef3c7"
            buf.fillRect(10, 13, 2, 2, hex: padCol)
            buf.fillRect(12, 11, 2, 2, hex: hiCol)
            buf.fillRect(15, 11, 2, 2, hex: hiCol)
            buf.fillRect(17, 13, 2, 2, hex: padCol)
            buf.fillRect(11, 15, 6, 4, hex: padCol)
            buf.fillRect(12, 15, 4, 2, hex: hiCol)
            buf.fillRect(12, 19, 4, 1, hex: dark)

        case "pet_lover_20":
            // Glossy ruby-pink pixel heart with bright catchlight
            let hCol = locked ? primary : "#f43f5e"
            let hLight = locked ? hi : "#fda4af"
            buf.fillRect(10, 12, 3, 2, hex: hCol)
            buf.fillRect(15, 12, 3, 2, hex: hCol)
            buf.fillRect(9, 13, 10, 3, hex: hCol)
            buf.fillRect(10, 16, 8, 2, hex: hCol)
            buf.fillRect(12, 18, 4, 2, hex: hCol)
            buf.fillRect(13, 20, 2, 1, hex: dark)
            buf.fillRect(10, 13, 2, 2, hex: hLight)
            buf.fillRect(10, 13, 1, 1, hex: hi)

        case "first_coffee":
            // Steaming ceramic coffee mug + rising steam wisps
            let cupCol = locked ? primary : "#faf5eb"
            let coffeeCol = locked ? dark : "#92400e"
            buf.fillRect(12, 11, 1, 2, hex: locked ? soft : "#e2e8f0")
            buf.fillRect(15, 10, 1, 3, hex: locked ? soft : "#ffffff")
            buf.fillRect(10, 14, 7, 6, hex: cupCol)
            buf.fillRect(11, 14, 5, 1, hex: coffeeCol)
            buf.fillRect(10, 17, 7, 2, hex: locked ? dark : "#d97706")
            buf.fillRect(17, 15, 2, 3, hex: cupCol)
            buf.fillRect(17, 16, 1, 1, hex: "#2e1e26")

        case "caffeine_10":
            // Tall layered barista latte cup + foam crown + straw
            let straw = locked ? hi : "#f97316"
            buf.fillRect(15, 10, 1, 4, hex: straw)
            buf.fillRect(16, 10, 2, 1, hex: straw)
            buf.fillRect(11, 12, 6, 2, hex: locked ? hi : "#fffbeb") // Milk foam
            buf.fillRect(11, 14, 6, 2, hex: locked ? primary : "#d97706") // Espresso layer
            buf.fillRect(11, 16, 6, 2, hex: locked ? soft : "#fde68a") // Milk layer
            buf.fillRect(12, 18, 4, 2, hex: locked ? dark : "#92400e") // Rich base

        case "ball_hunter_5":
            // Striped coral-orange yarn ball + playful trailing thread
            let bCol = locked ? primary : "#f97316"
            let bHi = locked ? hi : "#fed7aa"
            buf.fillRect(11, 12, 6, 8, hex: bCol)
            buf.fillRect(10, 13, 8, 6, hex: bCol)
            buf.fillRect(11, 13, 5, 1, hex: bHi)
            buf.fillRect(11, 15, 6, 1, hex: dark)
            buf.fillRect(11, 17, 5, 1, hex: bHi)
            buf.fillRect(17, 19, 3, 1, hex: bHi) // Yarn tail

        case "ball_master_25":
            // Blazing fiery comet yarn ball
            let fireOut = locked ? primary : "#ef4444"
            let fireMid = locked ? soft : "#f59e0b"
            let fireCore = locked ? hi : "#fef08a"
            buf.fillRect(13, 10, 2, 2, hex: fireOut)
            buf.fillRect(11, 11, 6, 3, hex: fireOut)
            buf.fillRect(10, 14, 8, 5, hex: fireOut)
            buf.fillRect(11, 13, 6, 5, hex: fireMid)
            buf.fillRect(12, 15, 4, 3, hex: fireCore)
            buf.fillRect(13, 16, 2, 1, hex: hi)

        case "green_thumb_3":
            // Glossy turquoise-sky pixel water drop
            let wCol = locked ? primary : "#38bdf8"
            let wDark = locked ? dark : "#0284c7"
            buf.fillRect(13, 11, 2, 2, hex: wCol)
            buf.fillRect(12, 13, 4, 2, hex: wCol)
            buf.fillRect(11, 15, 6, 4, hex: wCol)
            buf.fillRect(12, 19, 4, 1, hex: wDark)
            buf.fillRect(12, 15, 2, 2, hex: locked ? hi : "#e0f2fe")
            buf.fillRect(12, 15, 1, 1, hex: hi)

        case "botanist_12":
            // Blooming green sprout with pink flower blossom
            let leaf = locked ? primary : "#22c55e"
            let leafHi = locked ? soft : "#86efac"
            let petal = locked ? hi : "#f472b6"
            buf.fillRect(13, 14, 2, 6, hex: leaf)
            buf.fillRect(10, 16, 3, 2, hex: leafHi)
            buf.fillRect(15, 15, 3, 2, hex: leafHi)
            buf.fillRect(12, 11, 4, 4, hex: petal)
            buf.fillRect(13, 12, 2, 2, hex: locked ? dark : "#fef08a")

        case "random_encounter_3":
            // Twin golden magic 4-point sparkles
            let s1 = locked ? hi : "#fde047"
            let s2 = locked ? primary : "#c084fc"
            // Big left-center star
            buf.fillRect(12, 11, 2, 8, hex: s1)
            buf.fillRect(9, 14, 8, 2, hex: s1)
            buf.fillRect(11, 13, 4, 4, hex: hi)
            // Small upper-right companion star
            buf.fillRect(17, 11, 1, 5, hex: s2)
            buf.fillRect(15, 13, 5, 1, hex: s2)
            buf.fillRect(17, 13, 1, 1, hex: hi)

        case "random_encounter_15":
            // Glowing shooting comet star with trailing sparkle tail
            let cStar = locked ? hi : "#fef08a"
            let cTail = locked ? primary : "#a855f7"
            buf.fillRect(10, 18, 2, 2, hex: cTail)
            buf.fillRect(11, 16, 3, 2, hex: cTail)
            buf.fillRect(13, 14, 3, 2, hex: locked ? soft : "#facc15")
            buf.fillRect(15, 11, 2, 6, hex: cStar)
            buf.fillRect(13, 13, 6, 2, hex: cStar)
            buf.fillRect(15, 13, 2, 2, hex: hi)

        case "companion_1h":
            // Crisp round pixel clock face with hands
            let face = locked ? soft : "#f8fafc"
            let rim = locked ? primary : "#60a5fa"
            buf.fillRect(11, 11, 6, 10, hex: rim)
            buf.fillRect(10, 12, 8, 8, hex: rim)
            buf.fillRect(11, 12, 6, 8, hex: face)
            buf.fillRect(13, 13, 1, 4, hex: outline) // Hour/minute hand
            buf.fillRect(14, 16, 3, 1, hex: locked ? dark : "#ef4444")

        case "companion_10h":
            // Golden-framed pixel hourglass with amber sand
            let frame = locked ? primary : "#facc15"
            let sand = locked ? soft : "#38bdf8"
            buf.fillRect(10, 11, 8, 1, hex: frame)
            buf.fillRect(10, 20, 8, 1, hex: frame)
            buf.fillRect(11, 12, 6, 2, hex: locked ? hi : "#e0f2fe")
            buf.fillRect(12, 13, 4, 2, hex: sand)
            buf.fillRect(13, 15, 2, 2, hex: sand)
            buf.fillRect(12, 17, 4, 2, hex: locked ? hi : "#e0f2fe")
            buf.fillRect(11, 18, 6, 2, hex: sand)

        case "ai_coder_1h":
            // Crisp cyan `</>` pixel code emblem
            let cCol = locked ? hi : "#38bdf8"
            // "<"
            buf.fillRect(11, 13, 1, 1, hex: cCol)
            buf.fillRect(10, 14, 1, 1, hex: cCol)
            buf.fillRect(9, 15, 1, 2, hex: cCol)
            buf.fillRect(10, 17, 1, 1, hex: cCol)
            buf.fillRect(11, 18, 1, 1, hex: cCol)
            // "/"
            buf.fillRect(15, 12, 1, 2, hex: locked ? primary : "#fef08a")
            buf.fillRect(14, 14, 1, 2, hex: locked ? primary : "#fef08a")
            buf.fillRect(13, 16, 1, 2, hex: locked ? primary : "#fef08a")
            buf.fillRect(12, 18, 1, 2, hex: locked ? primary : "#fef08a")
            // ">"
            buf.fillRect(16, 13, 1, 1, hex: cCol)
            buf.fillRect(17, 14, 1, 1, hex: cCol)
            buf.fillRect(18, 15, 1, 2, hex: cCol)
            buf.fillRect(17, 17, 1, 1, hex: cCol)
            buf.fillRect(16, 18, 1, 1, hex: cCol)

        case "ai_coder_10h":
            // Retro glowing terminal `>_`
            let tBg = locked ? dark : "#0f172a"
            let tPrompt = locked ? hi : "#4ade80"
            buf.fillRect(9, 12, 10, 8, hex: locked ? primary : "#38bdf8")
            buf.fillRect(10, 13, 8, 6, hex: tBg)
            // ">"
            buf.fillRect(11, 14, 1, 1, hex: tPrompt)
            buf.fillRect(12, 15, 1, 1, hex: tPrompt)
            buf.fillRect(11, 16, 1, 1, hex: tPrompt)
            // "_"
            buf.fillRect(14, 17, 3, 1, hex: locked ? hi : "#fef08a")

        case "llm_whisperer":
            // Glowing golden AI silicon chip with gold pins
            let pin = locked ? soft : "#fef08a"
            let chip = locked ? primary : "#f59e0b"
            // Pins (top, bottom, left, right)
            buf.fillRect(11, 11, 1, 2, hex: pin)
            buf.fillRect(14, 11, 1, 2, hex: pin)
            buf.fillRect(16, 11, 1, 2, hex: pin)
            buf.fillRect(11, 19, 1, 2, hex: pin)
            buf.fillRect(14, 19, 1, 2, hex: pin)
            buf.fillRect(16, 19, 1, 2, hex: pin)
            buf.fillRect(9, 14, 2, 1, hex: pin)
            buf.fillRect(9, 17, 2, 1, hex: pin)
            buf.fillRect(17, 14, 2, 1, hex: pin)
            buf.fillRect(17, 17, 2, 1, hex: pin)
            // Core die
            buf.fillRect(11, 13, 6, 6, hex: chip)
            buf.fillRect(12, 14, 4, 4, hex: locked ? dark : "#1e1b2e")
            buf.fillRect(13, 15, 2, 2, hex: locked ? hi : "#38bdf8")

        case "lofi_dj":
            // Beaming emerald eighth music note
            let nCol = locked ? hi : "#34d399"
            let nLight = locked ? soft : "#a7f3d0"
            buf.fillRect(12, 12, 6, 2, hex: nCol)
            buf.fillRect(12, 12, 2, 6, hex: nCol)
            buf.fillRect(16, 12, 2, 6, hex: nCol)
            buf.fillRect(10, 17, 3, 3, hex: nLight)
            buf.fillRect(14, 17, 3, 3, hex: nLight)

        case "cool_guardian":
            // Crisp ice-cyan 6-point pixel snowflake
            let ice = locked ? hi : "#67e8f9"
            let iceMid = locked ? primary : "#06b6d4"
            buf.fillRect(13, 11, 2, 10, hex: ice)
            buf.fillRect(9, 15, 10, 2, hex: ice)
            buf.fillRect(11, 13, 2, 2, hex: iceMid)
            buf.fillRect(15, 13, 2, 2, hex: iceMid)
            buf.fillRect(11, 17, 2, 2, hex: iceMid)
            buf.fillRect(15, 17, 2, 2, hex: iceMid)
            buf.fillRect(13, 15, 2, 2, hex: hi)

        case "thermal_survivor":
            // Glass thermometer with glowing crimson mercury bulb
            let tube = locked ? soft : "#e2e8f0"
            let merc = locked ? primary : "#ef4444"
            buf.fillRect(12, 11, 4, 7, hex: tube)
            buf.fillRect(13, 12, 2, 6, hex: merc)
            buf.fillRect(11, 17, 6, 4, hex: merc)
            buf.fillRect(12, 18, 2, 1, hex: locked ? hi : "#fecaca")
            buf.fillRect(16, 12, 2, 1, hex: tube)
            buf.fillRect(16, 14, 2, 1, hex: tube)

        case "decor_collector":
            // Cozy wooden gift / treasure crate with red ribbon bow
            let boxCol = locked ? primary : "#d97706"
            let ribCol = locked ? hi : "#f43f5e"
            buf.fillRect(10, 13, 8, 7, hex: boxCol)
            buf.fillRect(10, 13, 8, 2, hex: locked ? soft : "#fbbf24")
            buf.fillRect(13, 13, 2, 7, hex: ribCol)
            buf.fillRect(10, 16, 8, 1, hex: ribCol)
            buf.fillRect(11, 11, 2, 2, hex: ribCol)
            buf.fillRect(15, 11, 2, 2, hex: ribCol)

        case "level_15_architect":
            // Gleaming royal golden crown with ruby & sapphire jewels
            let cGold = locked ? primary : "#facc15"
            let cHi = locked ? hi : "#fef9c3"
            buf.fillRect(9, 13, 2, 6, hex: cGold)
            buf.fillRect(13, 11, 2, 8, hex: cHi)
            buf.fillRect(17, 13, 2, 6, hex: cGold)
            buf.fillRect(9, 16, 10, 4, hex: cGold)
            buf.fillRect(9, 19, 10, 1, hex: dark)
            buf.fillRect(10, 17, 2, 1, hex: locked ? soft : "#38bdf8")
            buf.fillRect(13, 17, 2, 1, hex: locked ? hi : "#ef4444")
            buf.fillRect(16, 17, 2, 1, hex: locked ? soft : "#38bdf8")

        default:
            buf.fillRect(13, 12, 2, 8, hex: primary)
            buf.fillRect(10, 15, 8, 2, hex: primary)
            buf.fillRect(13, 15, 2, 2, hex: hi)
        }
    }

    private static func drawTierSparkles(_ buf: PixelBuffer, tier: PawBadgeTier) {
        switch tier {
        case .bronze:
            break
        case .silver:
            buf.fillRect(5, 7, 1, 1, hex: "#ffffff")
            buf.fillRect(22, 21, 1, 1, hex: "#e0f2fe")
        case .gold:
            buf.fillRect(4, 6, 1, 3, hex: "#ffffff")
            buf.fillRect(3, 7, 3, 1, hex: "#ffffff")
            buf.fillRect(23, 20, 1, 3, hex: "#fef08a")
            buf.fillRect(22, 21, 3, 1, hex: "#fef08a")
        case .legend:
            buf.fillRect(3, 6, 1, 3, hex: "#ffffff")
            buf.fillRect(2, 7, 3, 1, hex: "#ffffff")
            buf.fillRect(24, 6, 1, 3, hex: "#fef08a")
            buf.fillRect(23, 7, 3, 1, hex: "#fef08a")
            buf.fillRect(24, 21, 1, 3, hex: "#c084fc")
            buf.fillRect(23, 22, 3, 1, hex: "#c084fc")
        }
    }
}
