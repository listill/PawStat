import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import SwiftUI
import PawStatCore

/// Renders the 32x32 Nearest-Neighbor Duty Officer Pixel Badge directly from `PetGenome` + `PetActivityState`
/// in a warm, soft Kawaii Chibi pixel-art style (mochi-round head, true triangular/bean ears, sparkling eyes,
/// and warm chocolate outline `#2b2026`).
public enum DutyBadgeRenderer {
    private static let outline = "#2b2026"

    public static func renderBuffer(genome: PetGenome, state: PetActivityState) -> PixelBuffer {
        let buf = PixelBuffer(width: 32, height: 32)
        let p = genome.palette
        let furDark = PixelBuffer.shadeHex(p.primaryFur, factor: -0.20)
        let furLight = PixelBuffer.shadeHex(p.primaryFur, factor: 0.22)

        // Warm cozy card tones harmonizing with caramel, cream, orange & pastel fur
        let bg: (String, String) = switch state {
        case .idle: ("#262124", "#322b2f")
        case .aiCoding: ("#1e2533", "#273245")
        case .localLLM: ("#2b241b", "#3b3123")
        case .heavyBuild: ("#2f2419", "#403121")
        case .overheatOrMemAlert: ("#361c20", "#4d262b")
        case .networkBurst: ("#2e271a", "#403622")
        case .watchingVideo: ("#1b2233", "#26314a")
        case .musicPlaying: ("#1b2b27", "#243b35")
        case .offline: ("#232328", "#2e2e36")
        }

        buf.fillRect(0, 0, 32, 32, hex: bg.0)
        buf.fillRect(1, 1, 30, 23, hex: bg.1)

        // Soft warm checkerboard pixel grain
        for y in stride(from: 2, to: 24, by: 2) {
            for x in stride(from: 2 + ((y / 2) % 2), to: 30, by: 2) {
                buf.blendRect(x, y, 1, 1, hex: "#fffbeb", alpha: 0.04)
            }
        }

        // Subtle warm bezel frame
        buf.fillRect(0, 0, 32, 1, hex: "#574d54")
        buf.fillRect(0, 31, 32, 1, hex: "#3d363b")
        buf.fillRect(0, 0, 1, 32, hex: "#574d54")
        buf.fillRect(31, 0, 1, 32, hex: "#3d363b")

        // 1. Plump Shoulders & Neckwear (with coat pattern accents!)
        let shoulderExtra = genome.bodyType == .chubby ? 1 : (genome.bodyType == .slim ? -1 : 0)
        buf.fillRect(8 - shoulderExtra, 23, 16 + shoulderExtra * 2, 8, hex: outline)
        buf.fillRect(9 - shoulderExtra, 24, 14 + shoulderExtra * 2, 7, hex: p.primaryFur)
        if genome.pattern == "cow" || genome.pattern == "tuxedo" {
            buf.fillRect(9 - shoulderExtra, 24, 5, 5, hex: "#1f2430")
            buf.fillRect(19 + shoulderExtra - 1, 25, 4, 4, hex: "#1f2430")
        } else if genome.pattern == "calico" {
            buf.fillRect(9 - shoulderExtra, 24, 5, 4, hex: p.secondaryFur)
            buf.fillRect(19 + shoulderExtra - 1, 25, 4, 4, hex: "#2d2a32")
        } else if genome.pattern == "bicolor" {
            buf.fillRect(10, 24, 12, 7, hex: p.bellyFur)
        } else if genome.markings.backStripes || genome.pattern.contains("tabby") {
            buf.fillRect(10, 25, 12, 1, hex: p.secondaryFur)
            buf.fillRect(11, 27, 10, 1, hex: p.secondaryFur)
        }
        buf.fillRect(12, 25, 8, 6, hex: p.bellyFur)
        if genome.markings.whiteScarf {
            buf.fillRect(10, 23, 12, 3, hex: "#faf7f2")
        }
        switch genome.accessories.neckwear {
        case .none:
            break
        case .bellCollar:
            buf.fillRect(9, 23, 14, 2, hex: p.collar)
            if genome.accessories.collarBell {
                buf.fillRect(15, 24, 2, 2, hex: "#facc15")
                buf.fillRect(15, 24, 1, 1, hex: "#fef9c3")
            }
        case .plaidScarf:
            buf.fillRect(9, 23, 14, 3, hex: "#c83e3b")
            for sx in stride(from: 10, to: 22, by: 3) {
                buf.fillRect(sx, 23, 1, 3, hex: "#fef3c7")
            }
            buf.fillRect(18, 26, 3, 4, hex: "#dc2626")
            buf.fillRect(19, 27, 1, 2, hex: "#fef3c7")
        case .bowtie:
            buf.fillRect(9, 23, 14, 2, hex: p.collar)
            buf.fillRect(13, 24, 2, 2, hex: "#ef4444")
            buf.fillRect(17, 24, 2, 2, hex: "#ef4444")
            buf.fillRect(15, 24, 2, 2, hex: "#facc15")
        case .dutyBadge:
            buf.fillRect(9, 23, 14, 2, hex: "#334155")
            buf.fillRect(14, 25, 4, 4, hex: "#faf7f2")
            buf.fillRect(15, 26, 2, 1, hex: "#38bdf8")
            buf.fillRect(15, 28, 2, 1, hex: "#f59e0b")
        }

        // 2. Cute Sculpted Ears (Capybara default .folded -> signature round bean ears; other earStyles honored for ALL species!)
        if genome.species == .capybara && genome.earStyle == .folded {
            // Adorable snug round bean ears tucked on upper head corners
            buf.fillRect(7, 8, 5, 4, hex: outline)
            buf.fillRect(8, 9, 3, 2, hex: p.secondaryFur)
            buf.fillRect(9, 10, 1, 1, hex: p.earInner)
            buf.fillRect(20, 8, 5, 4, hex: outline)
            buf.fillRect(21, 9, 3, 2, hex: p.secondaryFur)
            buf.fillRect(22, 10, 1, 1, hex: p.earInner)
        } else {
            switch genome.earStyle {
            case .floppy:
                // Soft curved drooping ears with warm upper sheen
                buf.fillRect(4, 11, 5, 9, hex: outline)
                buf.fillRect(5, 19, 3, 2, hex: outline)
                buf.fillRect(5, 12, 3, 7, hex: p.secondaryFur)
                buf.fillRect(6, 12, 2, 2, hex: p.primaryFur)

                buf.fillRect(23, 11, 5, 9, hex: outline)
                buf.fillRect(24, 19, 3, 2, hex: outline)
                buf.fillRect(24, 12, 3, 7, hex: p.secondaryFur)
                buf.fillRect(24, 12, 2, 2, hex: p.primaryFur)

            case .folded:
                // Plump mochi Scottish-fold ear caps hugging head corners
                buf.fillRect(6, 9, 6, 4, hex: outline)
                buf.fillRect(7, 10, 4, 3, hex: p.primaryFur)
                buf.fillRect(7, 12, 3, 1, hex: furDark)
                buf.fillRect(20, 9, 6, 4, hex: outline)
                buf.fillRect(21, 10, 4, 3, hex: p.primaryFur)
                buf.fillRect(22, 12, 3, 1, hex: furDark)

            case .airplane:
                // Playful outward-tilted airplane ears with pink ear hearts
                buf.fillRect(3, 10, 6, 4, hex: outline)
                buf.fillRect(4, 11, 5, 2, hex: p.primaryFur)
                buf.fillRect(5, 12, 3, 1, hex: p.earInner)
                buf.fillRect(23, 10, 6, 4, hex: outline)
                buf.fillRect(23, 11, 5, 2, hex: p.primaryFur)
                buf.fillRect(24, 12, 3, 1, hex: p.earInner)

            case .pointed, .bigEars:
                // True stepped triangular ears tapering gently to a 1-2px rounded tip
                let earH = genome.earStyle == .bigEars ? 6 : 5
                let topY = 10 - earH
                let outerCol = genome.species == .redPanda ? "#faf7f2" : p.primaryFur
                let innerCol = genome.species == .redPanda ? p.secondaryFur : p.earInner
                for i in 0..<earH {
                    let w = i + 2
                    // Left ear
                    buf.fillRect(7, topY + i, w + 1, 1, hex: outline)
                    if i > 0 { buf.fillRect(8, topY + i, w - 1, 1, hex: outerCol) }
                    if i >= 2 { buf.fillRect(9, topY + i, max(1, i - 1), 1, hex: innerCol) }
                    // Right ear
                    buf.fillRect(24 - w, topY + i, w + 1, 1, hex: outline)
                    if i > 0 { buf.fillRect(25 - w, topY + i, w - 1, 1, hex: outerCol) }
                    if i >= 2 { buf.fillRect(24 - i, topY + i, max(1, i - 1), 1, hex: innerCol) }
                }
            }
        }

        // 3. Soft Mochi-Round Head Silhouette (2-level rounded forehead + fluffy lower cheeks!)
        let chubbyExtra = genome.bodyType == .chubby ? 1 : 0
        // Outer mochi outline
        buf.fillRect(10 - chubbyExtra, 9, 12 + chubbyExtra * 2, 15, hex: outline)
        buf.fillRect(8 - chubbyExtra, 10, 16 + chubbyExtra * 2, 13, hex: outline)
        buf.fillRect(7 - chubbyExtra, 12, 18 + chubbyExtra * 2, 10, hex: outline)
        buf.fillRect(6 - chubbyExtra, 15, 20 + chubbyExtra * 2, 6, hex: outline)
        // Soft mochi fur fill
        buf.fillRect(10 - chubbyExtra, 10, 12 + chubbyExtra * 2, 13, hex: p.primaryFur)
        buf.fillRect(8 - chubbyExtra, 11, 16 + chubbyExtra * 2, 11, hex: p.primaryFur)
        buf.fillRect(7 - chubbyExtra, 13, 18 + chubbyExtra * 2, 8, hex: p.primaryFur)
        // Crown highlight + gentle lower chin shading
        buf.fillRect(11, 10, 10, 2, hex: furLight)
        buf.fillRect(10, 11, 12, 1, hex: furLight)
        buf.fillRect(9, 21, 14, 2, hex: furDark)
        buf.fillRect(7, 19, 2, 2, hex: furDark)
        buf.fillRect(23, 19, 2, 2, hex: furDark)

        // Siamese / Seal-Point soft oval face mask (never hides eyes!)
        if genome.pattern == "siamese" || genome.pattern == "seal_point" {
            let maskCol = PixelBuffer.shadeHex(p.secondaryFur, factor: 0.08)
            buf.fillRect(12, 15, 8, 6, hex: maskCol)
            buf.fillRect(11, 16, 10, 4, hex: maskCol)
        }

        // 4. Species-Specific Cute Muzzle, Cheeks & Eyebrows
        switch genome.species {
        case .capybara:
            // Warm caramel mochi face + compact centered soft-tan oval snout (6x4, NEVER a giant pale slab!)
            let snoutCol = PixelBuffer.shadeHex(p.primaryFur, factor: 0.16)
            buf.fillRect(13, 17, 6, 4, hex: snoutCol)
            buf.fillRect(14, 16, 4, 1, hex: snoutCol)

        case .redPanda:
            // Signature pure-white round dot eyebrows ABOVE eyes + plump white cheeks + gentle chestnut tear marks
            buf.fillRect(10, 12, 2, 2, hex: "#faf7f2")
            buf.fillRect(20, 12, 2, 2, hex: "#faf7f2")
            buf.fillRect(7, 16, 5, 5, hex: "#faf7f2")
            buf.fillRect(20, 16, 5, 5, hex: "#faf7f2")
            buf.fillRect(12, 17, 8, 5, hex: "#faf7f2")
            buf.fillRect(11, 18, 2, 2, hex: p.secondaryFur)
            buf.fillRect(19, 18, 2, 2, hex: p.secondaryFur)

        case .dog:
            buf.fillRect(11, 17, 10, 5, hex: p.bellyFur)
            buf.fillRect(12, 16, 8, 1, hex: p.bellyFur)
            // Classic Shiba / Corgi cream bean eyebrows 2px ABOVE eyes
            if genome.pattern == "bicolor" {
                buf.fillRect(10, 12, 2, 1, hex: p.bellyFur)
                buf.fillRect(20, 12, 2, 1, hex: p.bellyFur)
            }

        case .cat:
            if genome.pattern != "siamese" && genome.pattern != "seal_point" {
                buf.fillRect(12, 18, 8, 4, hex: p.bellyFur)
                buf.fillRect(13, 17, 6, 1, hex: p.bellyFur)
            }
        }

        // Markings (Forehead M / Cow / Calico Eye Patch)
        if genome.markings.foreheadM {
            buf.fillRect(13, 10, 1, 3, hex: p.secondaryFur)
            buf.fillRect(15, 11, 2, 2, hex: p.secondaryFur)
            buf.fillRect(18, 10, 1, 3, hex: p.secondaryFur)
            buf.fillRect(8, 16, 2, 1, hex: p.secondaryFur)
            buf.fillRect(22, 16, 2, 1, hex: p.secondaryFur)
        }
        if genome.markings.eyePatch == .left {
            buf.fillRect(9, 13, 5, 5, hex: p.secondaryFur)
        } else if genome.markings.eyePatch == .right {
            buf.fillRect(18, 13, 5, 5, hex: p.secondaryFur)
        }

        // Soft peach-pink Kawaii blush right below/beside eyes
        if genome.markings.blush {
            buf.blendRect(8, 18, 3, 2, hex: "#f9a8b8", alpha: 0.72)
            buf.blendRect(21, 18, 3, 2, hex: "#f9a8b8", alpha: 0.72)
        }

        // 5. Sparkling Kawaii Chibi Eyes (Keep eyes visible during AI Coding unless user explicitly equipped Cyber Visor!)
        let useVisor = genome.accessories.eyewear == .cyberVisor
        if useVisor {
            buf.fillRect(8, 14, 16, 4, hex: "#141926")
            buf.fillRect(9, 15, 6, 2, hex: genome.accessories.cyberVisorColor)
            buf.fillRect(17, 15, 6, 2, hex: genome.accessories.cyberVisorColor)
            buf.fillRect(10, 15, 2, 1, hex: "#ffffff")
            buf.fillRect(18, 15, 2, 1, hex: "#ffffff")
        } else if state == .localLLM {
            // Preserve high-contrast dark rim + symmetric vivid cosmic cyan eyes
            buf.fillRect(9, 14, 5, 4, hex: "#1e1b2e")
            buf.fillRect(18, 14, 5, 4, hex: "#1e1b2e")
            buf.fillRect(10, 15, 3, 2, hex: "#38bdf8")
            buf.fillRect(19, 15, 3, 2, hex: "#38bdf8")
            buf.fillRect(11, 15, 1, 1, hex: "#ffffff")
            buf.fillRect(20, 15, 1, 1, hex: "#ffffff")
        } else {
            let leftEyeCol = p.eyes
            let rightEyeCol = genome.eyeStyle == .heterochromia ? p.secondaryEye : p.eyes
            let lx = 10, rx = 20, ey = 15

            switch genome.eyeStyle {
            case .dot:
                // Glossy black-pearl bean eyes + bright top-left sparkle + subtle lower iris tint (responsive to palette.eyes!)
                buf.fillRect(lx, ey, 2, 2, hex: "#23191d")
                buf.fillRect(rx, ey, 2, 2, hex: "#23191d")
                buf.fillRect(lx, ey + 2, 2, 1, hex: leftEyeCol)
                buf.fillRect(rx, ey + 2, 2, 1, hex: rightEyeCol)
                buf.fillRect(lx, ey, 1, 1, hex: "#ffffff")
                buf.fillRect(rx, ey, 1, 1, hex: "#ffffff")
            case .cool:
                // Gentle relaxed curved half-smile eyes (NOT an angry flat bar!)
                buf.fillRect(lx, ey + 1, 3, 1, hex: outline)
                buf.fillRect(rx - 1, ey + 1, 3, 1, hex: outline)
                buf.fillRect(lx + 1, ey + 2, 2, 1, hex: leftEyeCol)
                buf.fillRect(rx - 1, ey + 2, 2, 1, hex: rightEyeCol)
                buf.fillRect(lx, ey + 2, 1, 1, hex: "#ffffff")
                buf.fillRect(rx + 1, ey + 2, 1, 1, hex: "#ffffff")
            case .round, .heterochromia:
                // Sparkling chibi eyes: glossy dark upper pupil + glowing iris lower crescent + bright white catchlight!
                buf.fillRect(lx, ey, 3, 3, hex: "#24191e")
                buf.fillRect(rx - 1, ey, 3, 3, hex: "#24191e")
                buf.fillRect(lx, ey + 2, 3, 1, hex: leftEyeCol)
                buf.fillRect(lx + 2, ey + 1, 1, 1, hex: leftEyeCol)
                buf.fillRect(rx - 1, ey + 2, 3, 1, hex: rightEyeCol)
                buf.fillRect(rx + 1, ey + 1, 1, 1, hex: rightEyeCol)
                buf.fillRect(lx, ey, 1, 1, hex: "#ffffff")
                buf.fillRect(rx - 1, ey, 1, 1, hex: "#ffffff")
            }

            if genome.accessories.eyewear == .roundGlasses {
                buf.strokeRect(8, 14, 6, 5, hex: "#475569", alpha: 0.90)
                buf.strokeRect(18, 14, 6, 5, hex: "#475569", alpha: 0.90)
                buf.fillRect(14, 16, 4, 1, hex: "#475569")
            } else if genome.accessories.eyewear == .goggles {
                buf.fillRect(8, 14, 16, 4, hex: "#334155")
                buf.fillRect(9, 15, 5, 2, hex: "#38bdf8")
                buf.fillRect(18, 15, 5, 2, hex: "#38bdf8")
                buf.fillRect(10, 15, 1, 1, hex: "#ffffff")
                buf.fillRect(19, 15, 1, 1, hex: "#ffffff")
            }
        }

        // 6. Headwear (Composable with musicPlaying headphones + Capybara signature tangerine!)
        let showHeadphones = state == .musicPlaying || genome.accessories.headwear == .headphones
        if showHeadphones {
            buf.fillRect(8, 7, 16, 2, hex: "#e5e0d8")
            buf.fillRect(5, 12, 3, 7, hex: outline)
            buf.fillRect(6, 13, 1, 5, hex: "#10b981")
            buf.fillRect(24, 12, 3, 7, hex: outline)
            buf.fillRect(25, 13, 1, 5, hex: "#10b981")
        }
        switch genome.accessories.headwear {
        case .none, .headphones:
            // Signature plump rounded bright-orange tangerine + twin lush green leaves on Capybara's head!
            // Shifts neatly ABOVE the white headphone band when headphones are worn (zero clipping!)
            if genome.species == .capybara {
                if showHeadphones {
                    // Compact plump tangerine perched right ON TOP of the headphone band (y: 1..6)
                    buf.fillRect(13, 2, 6, 5, hex: outline)
                    buf.fillRect(12, 3, 8, 3, hex: outline)
                    buf.fillRect(14, 3, 4, 3, hex: "#f97316")
                    buf.fillRect(13, 4, 6, 1, hex: "#f97316")
                    buf.fillRect(14, 3, 2, 1, hex: "#fb923c")
                    buf.fillRect(14, 3, 1, 1, hex: "#ffedd5")
                    buf.fillRect(16, 2, 1, 1, hex: "#15803d")
                    buf.fillRect(13, 1, 2, 1, hex: "#4ade80")
                    buf.fillRect(17, 1, 2, 1, hex: "#22c55e")
                } else {
                    // Rounded 8x6 tangerine silhouette nestled on the forehead crown
                    buf.fillRect(13, 4, 6, 6, hex: outline)
                    buf.fillRect(12, 5, 8, 4, hex: outline)
                    // Plump 6x4 bright orange body with glossy highlight & warm bottom shade
                    buf.fillRect(14, 5, 4, 4, hex: "#f97316")
                    buf.fillRect(13, 6, 6, 2, hex: "#f97316")
                    buf.fillRect(14, 5, 3, 2, hex: "#fb923c")
                    buf.fillRect(13, 6, 2, 1, hex: "#fb923c")
                    buf.fillRect(14, 5, 1, 1, hex: "#ffedd5") // Glossy catchlight
                    // Tiny stem + twin fanned bright green leaves
                    buf.fillRect(16, 4, 1, 1, hex: "#15803d")
                    buf.fillRect(13, 3, 2, 1, hex: "#4ade80")
                    buf.fillRect(14, 4, 2, 1, hex: "#22c55e")
                    buf.fillRect(17, 3, 2, 1, hex: "#4ade80")
                    buf.fillRect(17, 4, 2, 1, hex: "#22c55e")
                }
            }
        case .beanie:
            buf.fillRect(8, 6, 16, 5, hex: "#b45309")
            buf.fillRect(9, 8, 14, 2, hex: "#f59e0b")
            buf.fillRect(14, 4, 4, 2, hex: "#fef3c7")
        case .beret:
            buf.fillRect(7, 6, 18, 4, hex: "#9f1239")
            buf.fillRect(9, 5, 14, 2, hex: "#be123c")
            buf.fillRect(15, 4, 2, 2, hex: "#4c0519")
        case .sprout:
            buf.fillRect(15, 6, 2, 4, hex: "#15803d")
            buf.fillRect(12, 5, 3, 2, hex: "#4ade80")
            buf.fillRect(17, 4, 3, 2, hex: "#22c55e")
        case .crown:
            buf.fillRect(10, 6, 12, 4, hex: "#facc15")
            buf.fillRect(10, 4, 2, 2, hex: "#fde047")
            buf.fillRect(15, 3, 2, 3, hex: "#fde047")
            buf.fillRect(20, 4, 2, 2, hex: "#fde047")
            buf.fillRect(15, 7, 2, 2, hex: "#ef4444")
        }

        // 7. Cute Small Nose & Gentle :3 / ω Smile Mouth (NEVER a harsh stern line!)
        let mouthCol = "#4a3335"
        if genome.species == .dog {
            buf.fillRect(15, 17, 2, 2, hex: p.nose)
            buf.fillRect(14, 19, 1, 1, hex: mouthCol)
            buf.fillRect(17, 19, 1, 1, hex: mouthCol)
            buf.fillRect(15, 20, 2, 1, hex: "#f472b6")
        } else if genome.species == .capybara {
            // Refined tiny 2x1 espresso nose + gentle zen ω smile!
            buf.fillRect(15, 17, 2, 1, hex: p.nose)
            buf.fillRect(15, 18, 2, 1, hex: mouthCol)
            buf.fillRect(14, 19, 1, 1, hex: mouthCol)
            buf.fillRect(17, 19, 1, 1, hex: mouthCol)
        } else {
            buf.fillRect(15, 17, 2, 1, hex: p.nose)
            buf.fillRect(14, 18, 1, 1, hex: mouthCol)
            buf.fillRect(17, 18, 1, 1, hex: mouthCol)
            buf.fillRect(15, 19, 2, 1, hex: mouthCol)
        }

        // Delicate pixel whiskers honored across all 4 species when enabled!
        if genome.markings.whiskers {
            buf.blendRect(7, 17, 2, 1, hex: "#f5efe6", alpha: 0.60)
            buf.blendRect(23, 17, 2, 1, hex: "#f5efe6", alpha: 0.60)
        }

        // Corner status LED & bottom ID strip
        let ledHex: String = switch state {
        case .idle: "#34c759"
        case .aiCoding: "#60a5fa"
        case .localLLM, .heavyBuild: "#f59e0b"
        case .overheatOrMemAlert: "#ff453a"
        case .networkBurst: "#fbbf24"
        case .watchingVideo: "#3b82f6"
        case .musicPlaying: "#10b981"
        case .offline: "#71717a"
        }
        buf.fillRect(27, 3, 3, 3, hex: "#1b1619")
        buf.fillRect(28, 4, 1, 1, hex: ledHex)

        buf.fillRect(1, 29, 30, 2, hex: "#1b1619")
        buf.fillRect(3, 29, 6, 1, hex: ledHex)
        buf.fillRect(11, 29, 10, 1, hex: "#a89f99")
        buf.fillRect(23, 29, 6, 1, hex: "#574d54")

        return buf
    }

    public static func renderCGImage(genome: PetGenome, state: PetActivityState) -> CGImage? {
        renderBuffer(genome: genome, state: state).makeCGImage()
    }

    /// Renders a clean 7×2 visual inspection sheet showcasing all presets side-by-side
    /// (enlarged Nearest-Neighbor 32×32 Duty Officer Badge + live sitting room sprite + name)
    /// for instant visual QA across all 14 pets.
    public static func renderPresetSheetCGImage(presets: [PetGenome] = PetGenome.allPresets) -> CGImage? {
        guard !presets.isEmpty else { return nil }
        let cols = 7
        let rows = max(1, (presets.count + cols - 1) / cols)
        let tileW = 200
        let tileH = 220
        let pad = 16
        let width = cols * tileW + pad * 2
        let height = rows * tileH + pad * 2 + 44

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Warm linen studio canvas
        ctx.setFillColor(CGColor(red: 0.96, green: 0.94, blue: 0.90, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let titleFont = CTFontCreateUIFontForLanguage(.emphasizedSystem, 18, nil)
            ?? CTFontCreateWithName("PingFangSC-Semibold" as CFString, 18, nil)
        let labelFont = CTFontCreateUIFontForLanguage(.emphasizedSystem, 13, nil)
            ?? CTFontCreateWithName("PingFangSC-Semibold" as CFString, 13, nil)

        func drawLabel(_ text: String, x: CGFloat, topY: CGFloat, font: CTFont, color: CGColor) {
            let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
            let attr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(attr)
            var asc: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &asc, nil, nil)
            ctx.saveGState()
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: x, y: CGFloat(height) - topY - asc)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }

        drawLabel(
            "PawStat Kawaii Chibi Preset Sheet (\(presets.count) Pets · Badge + Room Sprite)",
            x: CGFloat(pad),
            topY: 14,
            font: titleFont,
            color: CGColor(red: 0.17, green: 0.13, blue: 0.15, alpha: 1.0)
        )

        for (idx, preset) in presets.enumerated() {
            let col = idx % cols
            let row = idx / cols
            let tx = CGFloat(pad + col * tileW)
            let topY = CGFloat(44 + pad + row * tileH)
            let tileRect = CGRect(
                x: tx + 6,
                y: CGFloat(height) - (topY + CGFloat(tileH) - 6),
                width: CGFloat(tileW - 12),
                height: CGFloat(tileH - 12)
            )
            let path = CGPath(roundedRect: tileRect, cornerWidth: 12, cornerHeight: 12, transform: nil)
            ctx.setFillColor(CGColor(red: 1.0, green: 0.99, blue: 0.97, alpha: 1.0))
            ctx.addPath(path)
            ctx.fillPath()
            ctx.setStrokeColor(CGColor(red: 0.85, green: 0.80, blue: 0.74, alpha: 1.0))
            ctx.setLineWidth(1.5)
            ctx.addPath(path)
            ctx.strokePath()

            // Left: enlarged 32x32 Duty Officer Badge (80x80 Nearest-Neighbor)
            if let badge = renderCGImage(genome: preset, state: .idle) {
                let badgeRect = CGRect(
                    x: tx + 16,
                    y: CGFloat(height) - (topY + 126),
                    width: 80,
                    height: 80
                )
                ctx.saveGState()
                ctx.interpolationQuality = .none
                ctx.draw(badge, in: badgeRect)
                ctx.restoreGState()
            }

            // Right: enlarged live awake sitting Room Sprite rendered onto warm studio backdrop (84x84 Nearest-Neighbor)
            let spriteBuf = PixelBuffer(width: 44, height: 44)
            spriteBuf.fillRect(0, 0, 44, 44, hex: "#eadec9")
            spriteBuf.fillRect(0, 36, 44, 8, hex: "#bf8d57")
            spriteBuf.blendRect(11, 35, 22, 3, hex: "#452917", alpha: 0.25)
            PetSpriteRenderer.drawShowcasePose(spriteBuf, x: 22, y: 36, genome: preset, tick: 12)
            if let spriteCG = spriteBuf.makeCGImage() {
                let spriteRect = CGRect(
                    x: tx + 102,
                    y: CGFloat(height) - (topY + 128),
                    width: 84,
                    height: 84
                )
                ctx.saveGState()
                ctx.interpolationQuality = .none
                ctx.draw(spriteCG, in: spriteRect)
                ctx.restoreGState()
            }

            drawLabel(
                "\(preset.name) · \(preset.species.shortLabel)",
                x: tx + 16,
                topY: topY + 146,
                font: labelFont,
                color: CGColor(red: 0.17, green: 0.13, blue: 0.15, alpha: 1.0)
            )
            drawLabel(
                "\(preset.earStyle.displayName) / \(preset.eyeStyle.displayName)",
                x: tx + 16,
                topY: topY + 170,
                font: CTFontCreateUIFontForLanguage(.system, 11, nil) ?? labelFont,
                color: CGColor(red: 0.45, green: 0.39, blue: 0.35, alpha: 1.0)
            )
        }

        return ctx.makeImage()
    }

    /// Renders a Retina-ready rounded-corner Duty Officer icon (crisp Nearest-Neighbor pixel art inside smooth rounded corners).
    /// Ideal for macOS `MenuBarExtra` status items (72px @4x for 18pt) and Dock icons (256px).
    public static func renderRoundedCGImage(
        genome: PetGenome,
        state: PetActivityState,
        pixelSize: Int = 72,
        cornerRadiusRatio: CGFloat = 0.24
    ) -> CGImage? {
        guard let base = renderCGImage(genome: genome, state: state) else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: pixelSize * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return base
        }

        let rect = CGRect(x: 0, y: 0, width: CGFloat(pixelSize), height: CGFloat(pixelSize))
        let radius = CGFloat(pixelSize) * cornerRadiusRatio
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.interpolationQuality = .none
        ctx.draw(base, in: rect)
        ctx.restoreGState()

        // Subtle crisp inner rim so the rounded badge pops cleanly on both Light and Dark macOS menu bars
        let strokeInset = max(1.0, CGFloat(pixelSize) / 72.0)
        let insetRect = rect.insetBy(dx: strokeInset * 0.5, dy: strokeInset * 0.5)
        let insetRadius = max(1.0, radius - strokeInset * 0.5)
        let borderPath = CGPath(roundedRect: insetRect, cornerWidth: insetRadius, cornerHeight: insetRadius, transform: nil)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.20))
        ctx.setLineWidth(strokeInset)
        ctx.addPath(borderPath)
        ctx.strokePath()

        return ctx.makeImage()
    }

    /// Renders an Apple macOS Human Interface Guidelines (Big Sur – Tahoe) compliant App Icon:
    /// - 1024×1024 canonical grid scaled to `pixelSize`
    /// - `824×824` (`80.47%`) continuous squircle body with `100px` (`9.766%`) transparent outer margin
    /// - Continuous superellipse corner curve (`185.4 / 824 ≈ 22.5%` corner radius)
    /// - Soft grounded macOS Dock drop shadow inside the outer margin
    /// - Crisp Nearest-Neighbor pixel pet artwork + subtle top specular glass rim bevel
    public static func renderMacOSAppIconCGImage(
        genome: PetGenome,
        state: PetActivityState,
        pixelSize: Int = 512
    ) -> CGImage? {
        guard let rawBadge = renderCGImage(genome: genome, state: state) else { return nil }
        // Crop away the 1px flat metallic square border from the 32×32 wall-frame badge
        // so the macOS squircle rim is clean and uninterrupted.
        let innerPixelArt = rawBadge.cropping(to: CGRect(x: 1, y: 1, width: 30, height: 30)) ?? rawBadge

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: pixelSize * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return rawBadge
        }

        let size = CGFloat(pixelSize)
        let scale = size / 1024.0
        // Official Apple macOS App Icon HIG grid: 824×824 body inset by 100px on a 1024×1024 canvas
        let margin = 100.0 * scale
        let bodyRect = CGRect(x: margin, y: margin, width: size - margin * 2.0, height: size - margin * 2.0)
        let cornerRadius = bodyRect.width * 0.225 // 185.4 / 824.0
        let squirclePath = makeContinuousSquirclePath(in: bodyRect, cornerRadius: cornerRadius)

        // 1. Grounded macOS Dock drop shadow (stays cleanly inside the 100px transparent margin)
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -12.0 * scale),
            blur: 24.0 * scale,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.30)
        )
        ctx.setFillColor(CGColor(red: 0.14, green: 0.11, blue: 0.13, alpha: 1.0))
        ctx.addPath(squirclePath)
        ctx.fillPath()
        ctx.restoreGState()

        // 2. Clipped continuous squircle icon body with crisp Nearest-Neighbor pixel art
        ctx.saveGState()
        ctx.addPath(squirclePath)
        ctx.clip()

        ctx.interpolationQuality = .none
        ctx.draw(innerPixelArt, in: bodyRect)

        // Subtle macOS top-down ambient sheen for Liquid Glass / Big Sur–Tahoe Dock harmony
        let sheenColors = [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.11),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
            CGColor(red: 0, green: 0, blue: 0, alpha: 0.10)
        ] as CFArray
        let sheenLocations: [CGFloat] = [0.0, 0.38, 1.0]
        if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: sheenLocations) {
            ctx.drawLinearGradient(
                sheenGrad,
                start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
                end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
                options: []
            )
        }

        // Delicate inner specular rim highlight
        let rimWidth = max(1.5, 4.0 * scale)
        let rimRect = bodyRect.insetBy(dx: rimWidth * 0.5, dy: rimWidth * 0.5)
        let rimPath = makeContinuousSquirclePath(in: rimRect, cornerRadius: max(1.0, cornerRadius - rimWidth * 0.5))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
        ctx.setLineWidth(rimWidth)
        ctx.addPath(rimPath)
        ctx.strokePath()

        ctx.restoreGState()

        return ctx.makeImage()
    }

    /// Uses Apple's official `.continuous` squircle path (`RoundedRectangle(cornerRadius:style:.continuous)`),
    /// matching macOS Big Sur – Tahoe system App Icons pixel-for-pixel.
    private static func makeContinuousSquirclePath(in rect: CGRect, cornerRadius r: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: r, style: .continuous).path(in: rect).cgPath
    }

    /// Exports a complete macOS `.iconset` directory (16×16 through 1024×1024) ready for `iconutil -c icns`.
    public static func exportMacOSAppIconSet(
        to iconsetURL: URL,
        genome: PetGenome = .orangeCat,
        state: PetActivityState = .idle
    ) throws {
        try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
        let specs: [(name: String, px: Int)] = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024)
        ]
        for spec in specs {
            guard let img = renderMacOSAppIconCGImage(genome: genome, state: state, pixelSize: spec.px) else {
                continue
            }
            let outURL = iconsetURL.appendingPathComponent(spec.name)
            if let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
        }
    }
}
