import Foundation
import PawStatCore

/// High-precision layered pixel pet renderer (~32x32 to 36x36 effective sprite detail)
/// with 3-tone fluffy fur shading, bottom-anchored squash-and-stretch physics, 4-frame
/// quadruped walk cycle, cursor eye tracking, dangling picked-up pose, coffee/matcha sipping,
/// and all 9 hardware-driven activity states × micro-behaviors.
public enum PetSpriteRenderer {
    // Warm chocolate outline harmonizes beautifully with cream, caramel, orange & pastel fur
    private static let outline = "#2b2026"

    public enum Expression {
        case normal, sleep, squint, happy, glow, alert, grumpy, sad, lookUp, surprised
    }

    public struct HeadOptions {
        public var expression: Expression = .normal
        public var flip: Bool = false
        public var blink: Bool = false
        public var earBob: Int = 0
        public var windFlat: Bool = false
        public var pant: Bool = false
        public var bark: Bool = false
        public var yawn: Bool = false
        public var blush: Bool = false
        public var goggles: Bool = false
        public var visorDrop: Double = 0
        public var hatDrop: Double = 0
        public var headphonesDrop: Double = 0
        public var icePack: Bool = false
        public var lookDx: Int = 0
        public var lookDy: Int = 0
        public var frame: Int = 0
    }

    private enum TailStyle {
        case normal, wag, fast, droop, bristled, dangle
    }

    // MARK: - Shared 2.5D Mechanical Keyboard (Warm Studio Matte Finish)

    public static func drawKeyboard(
        _ buf: PixelBuffer,
        kx: Int,
        deskY: Int,
        typing: Bool = false,
        leftHit: Bool = false,
        rightHit: Bool = false,
        bothHit: Bool = false,
        glowAlpha: Double = 0,
        accentHex: String = "#60a5fa",
        tick: Int = 0
    ) {
        let topY = deskY - 8
        let w = 52
        let h = 9

        buf.fillRect(kx, topY, w, h, hex: outline)
        buf.fillRect(kx + 1, topY + 1, w - 2, 6, hex: "#352e2d")
        buf.fillRect(kx + 1, topY + 7, w - 2, 1, hex: "#211c1b")
        buf.fillRect(kx + 2, topY + 1, w - 4, 1, hex: "#4d4340")

        // Row 1 (closest to pet — top edge): Modifiers + Spacebar
        for i in 0..<11 {
            if i >= 3 && i <= 7 { continue }
            let keyX = kx + 3 + i * 4
            let pressed = (leftHit && i == 2) || (rightHit && i == 8)
            buf.fillRect(keyX, topY + (pressed ? 3 : 2), 3, 2, hex: pressed ? "#fffbeb" : "#6b5f5b")
        }
        buf.fillRect(kx + 15, topY + (bothHit ? 3 : 2), 22, 2, hex: bothHit ? accentHex : "#8f817a")

        // Row 2 (facing viewer): Keys + warm amber ESC
        for i in 0..<11 {
            let keyX = kx + 3 + i * 4
            let pressed = (leftHit && i >= 1 && i <= 3) || (rightHit && i >= 7 && i <= 9)
            let col: String
            if pressed {
                col = accentHex
            } else if i == 10 {
                col = "#d97706"
            } else if typing && ((tick + i * 5) % 13 == 0) {
                col = "#93c5fd"
            } else {
                col = "#7a6e68"
            }
            buf.fillRect(keyX, topY + (pressed ? 6 : 5), 3, 2, hex: col)
        }

        if glowAlpha > 0.05 {
            buf.blendRect(kx + 2, topY + 8, w - 4, 1, hex: accentHex, alpha: glowAlpha)
        }
    }

    // MARK: - Micro Props & Emotes

    private static func drawExclamation(_ buf: PixelBuffer, _ x: Int, _ y: Int, hex: String) {
        buf.fillRect(x - 1, y - 1, 4, 10, hex: outline)
        buf.fillRect(x, y, 2, 4, hex: hex)
        buf.fillRect(x, y + 6, 2, 2, hex: hex)
    }

    private static func drawSteamingCup(_ buf: PixelBuffer, _ x: Int, _ y: Int, isTea: Bool, tick: Int) {
        if isTea {
            // Japanese ceramic matcha bowl (chawan)
            buf.fillRect(x, y + 1, 9, 6, hex: outline)
            buf.fillRect(x + 1, y + 2, 7, 4, hex: "#e7e5d8")
            buf.fillRect(x + 1, y + 4, 7, 2, hex: "#c7c3b2")
            buf.fillRect(x + 2, y + 2, 5, 2, hex: "#65a30d") // Frothy matcha top
            buf.fillRect(x + 3, y + 2, 2, 1, hex: "#a3e635")
            buf.fillRect(x + 2, y + 6, 5, 1, hex: "#78716c")
        } else {
            // Cozy hand-pour ceramic coffee mug
            buf.fillRect(x, y, 8, 7, hex: outline)
            buf.fillRect(x + 1, y + 1, 6, 5, hex: "#faf4ea")
            buf.fillRect(x + 5, y + 1, 2, 5, hex: "#d6cbbd")
            buf.fillRect(x + 2, y + 1, 4, 2, hex: "#78350f") // Espresso crema
            buf.fillRect(x + 3, y + 1, 2, 1, hex: "#b45309")
            buf.fillRect(x + 8, y + 2, 2, 3, hex: outline)
            buf.fillRect(x + 8, y + 3, 1, 1, hex: "#faf4ea")
        }

        // Animated rising pixel steam wisps
        let sy1 = (tick / 5) % 5
        let sy2 = ((tick / 5) + 2) % 5
        let sway = (tick / 9) % 2
        buf.blendRect(x + 2 + sway, y - 2 - sy1, 1, 2, hex: "#fffbeb", alpha: max(0.15, 0.72 - Double(sy1) * 0.13))
        buf.blendRect(x + 5 - sway, y - 3 - sy2, 1, 2, hex: "#fef3c7", alpha: max(0.12, 0.58 - Double(sy2) * 0.10))
    }

    private static func drawHeart(_ buf: PixelBuffer, _ x: Int, _ y: Int, hex: String = "#fb7185") {
        buf.fillRect(x, y, 2, 2, hex: hex)
        buf.fillRect(x + 3, y, 2, 2, hex: hex)
        buf.fillRect(x, y + 1, 5, 2, hex: hex)
        buf.fillRect(x + 1, y + 3, 3, 1, hex: hex)
        buf.fillRect(x + 2, y + 4, 1, 1, hex: hex)
        buf.fillRect(x + 1, y + 1, 1, 1, hex: "#ffe4e6")
    }

    private static func drawPopcornBucket(_ buf: PixelBuffer, _ x: Int, _ y: Int) {
        buf.fillRect(x, y + 2, 10, 10, hex: outline)
        buf.fillRect(x + 1, y + 3, 8, 8, hex: "#fef9ef")
        buf.fillRect(x + 2, y + 3, 2, 8, hex: "#dc2626")
        buf.fillRect(x + 6, y + 3, 2, 8, hex: "#dc2626")
        buf.fillRect(x + 1, y, 3, 3, hex: "#fde047")
        buf.fillRect(x + 4, y - 1, 3, 4, hex: "#fef08a")
        buf.fillRect(x + 7, y, 3, 3, hex: "#facc15")
    }

    private static func drawSodaCup(_ buf: PixelBuffer, _ x: Int, _ y: Int) {
        buf.fillRect(x + 3, y - 4, 1, 5, hex: "#ef4444")
        buf.fillRect(x + 4, y - 4, 2, 1, hex: "#ef4444")
        buf.fillRect(x, y, 7, 9, hex: outline)
        buf.fillRect(x + 1, y + 1, 5, 1, hex: "#f8fafc")
        buf.fillRect(x + 1, y + 2, 5, 6, hex: "#0284c7")
        buf.fillRect(x + 2, y + 4, 3, 2, hex: "#bae6fd")
    }

    private static func drawDJTurntable(_ buf: PixelBuffer, _ x: Int, _ y: Int, tick: Int) {
        buf.fillRect(x, y, 22, 9, hex: outline)
        buf.fillRect(x + 1, y + 1, 20, 7, hex: "#5c4033")
        buf.fillRect(x + 3, y + 2, 11, 5, hex: "#14161e")
        buf.fillRect(x + 4, y + 3, 9, 3, hex: "#272c3a")
        buf.fillRect(x + 7, y + 4, 3, 1, hex: (tick % 8 < 4) ? "#f59e0b" : "#fbbf24")
        buf.fillRect(x + 16, y + 2, 3, 5, hex: "#94a3b8")
        buf.fillRect(x + 17, y + 4, 2, 2, hex: "#ef4444")
    }

    // MARK: - Collar/Neckwear, S-Curve Dynamic Tail & Layered 32x32 Pet Head

    private static func drawCollar(_ buf: PixelBuffer, _ x: Int, _ y: Int, _ w: Int, genome: PetGenome) {
        if genome.markings.whiteScarf {
            buf.fillRect(x - 1, y, w + 2, 3, hex: "#faf7f2")
            buf.fillRect(x, y + 2, w, 1, hex: "#e7e0d4")
        }
        switch genome.accessories.neckwear {
        case .none:
            return
        case .bellCollar:
            let collarDark = PixelBuffer.shadeHex(genome.palette.collar, factor: -0.22)
            buf.fillRect(x, y, w, 2, hex: genome.palette.collar)
            buf.fillRect(x, y + 1, w, 1, hex: collarDark)
            if genome.accessories.collarBell {
                let bx = x + w / 2 - 1
                buf.fillRect(bx - 1, y + 1, 4, 4, hex: outline)
                buf.fillRect(bx, y + 1, 2, 3, hex: "#facc15")
                buf.fillRect(bx, y + 1, 1, 1, hex: "#fef9c3")
            }
        case .plaidScarf:
            buf.fillRect(x - 1, y, w + 2, 3, hex: "#b91c1c")
            for sx in stride(from: x, to: x + w, by: 3) {
                buf.fillRect(sx, y, 1, 3, hex: "#fef3c7")
            }
            buf.fillRect(x + w - 4, y + 3, 3, 4, hex: "#dc2626")
            buf.fillRect(x + w - 3, y + 4, 1, 2, hex: "#fef3c7")
        case .bowtie:
            let collarDark = PixelBuffer.shadeHex(genome.palette.collar, factor: -0.22)
            buf.fillRect(x, y, w, 2, hex: collarDark)
            let mid = x + w / 2
            buf.fillRect(mid - 4, y, 3, 3, hex: "#ef4444")
            buf.fillRect(mid + 1, y, 3, 3, hex: "#ef4444")
            buf.fillRect(mid - 1, y, 2, 3, hex: "#facc15")
        case .dutyBadge:
            buf.fillRect(x, y, w, 2, hex: "#1e293b")
            let mid = x + w / 2 - 2
            buf.fillRect(mid - 1, y + 2, 6, 5, hex: outline)
            buf.fillRect(mid, y + 2, 4, 4, hex: "#f8fafc")
            buf.fillRect(mid + 1, y + 3, 2, 1, hex: "#38bdf8")
            buf.fillRect(mid + 1, y + 5, 2, 1, hex: "#f59e0b")
        }
    }

    private static func drawTail(
        _ buf: PixelBuffer,
        _ x: Int,
        _ y: Int,
        genome: PetGenome,
        style: TailStyle,
        frame: Double,
        tailDir: Int = 1
    ) {
        let dir = tailDir >= 0 ? 1 : -1
        let fur = genome.palette.primaryFur
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.24)
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.16)
        let tip = genome.markings.whiteTailTip ? "#faf7f2" : furLight
        let isDog = genome.species == .dog

        // Capybara has no long tail — just a tiny soft rounded rump tuft (honors whiteTailTip!)
        if genome.species == .capybara {
            let tuftCol = genome.markings.whiteTailTip ? "#faf7f2" : furDark
            buf.fillRect(x - 1, y - 1, 3, 3, hex: outline)
            buf.fillRect(x, y, 2, 2, hex: tuftCol)
            return
        }

        // Red Panda: signature big plush ringed bushy tail (honors whiteTailTip on final ring!)
        if genome.species == .redPanda {
            let spd: Double = style == .fast ? 0.55 : (style == .droop ? 0.08 : 0.18)
            let amp: Double = style == .droop ? 1.0 : 2.4
            for seg in 0..<5 {
                let phase = frame * spd - Double(seg) * 0.48
                let thick = seg == 4 ? 4 : 5
                let baseX = x + dir * (seg * 2) - (dir < 0 ? thick - 2 : 0)
                let sx = baseX + Int(round(sin(phase) * amp * (Double(seg) / 4.0)))
                let sy = style == .dangle
                    ? (y + seg * 2)
                    : (y - seg + Int(round(cos(phase) * 0.9)))
                buf.fillRect(sx - 1, sy - 1, thick + 1, thick, hex: outline)
                let ringCol: String
                if seg == 4 {
                    ringCol = genome.markings.whiteTailTip ? "#faf7f2" : genome.palette.secondaryFur
                } else {
                    ringCol = seg % 2 == 0 ? fur : genome.palette.secondaryFur
                }
                buf.fillRect(sx, sy, thick - 1, thick - 2, hex: ringCol)
                if seg % 2 == 0 && !(seg == 4 && genome.markings.whiteTailTip) {
                    buf.fillRect(sx, sy, thick - 1, 1, hex: furLight)
                }
            }
            return
        }

        if style == .dangle {
            let sway = Int(round(sin(frame * 0.25) * 2.0))
            buf.fillRect(x - 1, y, 4, 5, hex: outline)
            buf.fillRect(x, y + 1, 2, 3, hex: fur)
            buf.fillRect(x - 1 + sway, y + 4, 4, 5, hex: outline)
            buf.fillRect(x + sway, y + 5, 2, 3, hex: tip)
            return
        }

        if style == .bristled {
            for i in 0..<5 {
                let tx = x + dir * (i * 2) - (dir < 0 ? 2 : 0)
                let ty = y - 2 - i * 2
                buf.fillRect(tx - 1, ty - 1, 5, 5, hex: outline)
                buf.fillRect(tx, ty, 3, 3, hex: i == 4 ? tip : (i % 2 == 0 ? fur : furDark))
            }
            return
        }

        if isDog {
            if genome.bodyTemplate == "dog_corgi" {
                let bob = Int(round(sin(frame * (style == .fast ? 0.9 : 0.45)) * 1.5))
                let cx = dir < 0 ? x - 3 : x
                buf.fillRect(cx - 1, y - 3 + bob, 6, 5, hex: outline)
                buf.fillRect(cx, y - 2 + bob, 4, 3, hex: tip)
                buf.fillRect(cx + 1, y - 2 + bob, 2, 1, hex: "#ffffff")
                return
            }
            let spd: Double = style == .fast ? 0.95 : (style == .wag ? 0.52 : (style == .droop ? 0.08 : 0.30))
            let amp: Double = style == .droop ? 1.0 : 3.4
            let wag = Int(round(sin(frame * spd) * amp))
            let yOff = style == .droop ? 3 : -2
            let x0 = dir < 0 ? x - 2 : x
            let x1 = x0 + dir * 2 + wag / 2
            let x2 = x0 + dir * 4 + wag
            buf.fillRect(x0 - 1, y - 2 + yOff, 5, 5, hex: outline)
            buf.fillRect(x0, y - 1 + yOff, 3, 3, hex: furDark)
            buf.fillRect(x1 - 1, y - 6 + yOff, 5, 5, hex: outline)
            buf.fillRect(x1, y - 5 + yOff, 3, 3, hex: fur)
            buf.fillRect(x2 - 1, y - 10 + yOff, 5, 5, hex: outline)
            buf.fillRect(x2, y - 9 + yOff, 3, 3, hex: tip)
            return
        }

        // Fluid 5-segment S-curve cat tail
        let spd: Double = style == .fast ? 0.65 : (style == .droop ? 0.07 : 0.17)
        let amp: Double = style == .droop ? 1.0 : 2.6
        for seg in 0..<5 {
            let phase = frame * spd - Double(seg) * 0.58
            let baseX = x + dir * (seg * 2) - (dir < 0 ? 2 : 0)
            let sx = baseX + Int(round(sin(phase) * amp * (Double(seg) / 4.0)))
            let sy = y - seg * 2 + (style == .droop ? seg * 2 : 0) + Int(round(cos(phase) * 0.8))
            buf.fillRect(sx - 1, sy - 1, 5, 4, hex: outline)
            let col = seg == 4 ? tip : (seg == 0 ? furDark : (seg == 3 ? furLight : fur))
            buf.fillRect(sx, sy, 3, 2, hex: col)
        }
    }

    /// Ground-resting cozy tail for lying-down pets with lazy periodic tip flicking.
    private static func drawRestingTail(
        _ buf: PixelBuffer,
        _ x: Int,
        _ y: Int,
        genome: PetGenome,
        tailDir: Int,
        tick: Int
    ) {
        let dir = tailDir >= 0 ? 1 : -1
        let fur = genome.palette.primaryFur
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.16)
        let tip = genome.markings.whiteTailTip ? "#faf7f2" : furLight

        if genome.species == .capybara {
            let tuftCol = genome.markings.whiteTailTip ? "#faf7f2" : furDark
            buf.fillRect(x - 1, y - 3, 3, 3, hex: outline)
            buf.fillRect(x, y - 2, 2, 2, hex: tuftCol)
            return
        }

        // Lazy occasional tip sway (rests peacefully most of the time, then curls gently)
        let phase44 = ((tick % 44) + 44) % 44
        let tipLift: Int
        if phase44 < 14 {
            tipLift = Int(round(sin(Double(phase44) * 0.45) * 2.0))
        } else {
            tipLift = 0
        }

        if genome.species == .redPanda {
            // Plush ringed bushy tail curled cozily on the ground behind haunch (honors whiteTailTip!)
            for seg in 0..<4 {
                let lift = seg == 3 ? -max(0, tipLift) : (seg == 2 ? -max(0, tipLift / 2) : 0)
                let sx = x + dir * (seg * 2) - (dir < 0 ? 3 : 0)
                let sy = y - 4 + lift
                let thick = seg == 3 ? 4 : 5
                buf.fillRect(sx - 1, sy - 1, thick + 1, thick, hex: outline)
                let col: String
                if seg == 3 && genome.markings.whiteTailTip {
                    col = "#faf7f2"
                } else {
                    col = (seg % 2 == 0) ? fur : genome.palette.secondaryFur
                }
                buf.fillRect(sx, sy, thick - 1, thick - 2, hex: col)
                if seg % 2 == 0 {
                    buf.fillRect(sx, sy, thick - 1, 1, hex: furLight)
                }
            }
            return
        }

        if genome.species == .dog && genome.bodyTemplate == "dog_corgi" {
            let cx = dir < 0 ? x - 3 : x
            let bob = tipLift != 0 ? -1 : 0
            buf.fillRect(cx - 1, y - 5 + bob, 6, 4, hex: outline)
            buf.fillRect(cx, y - 4 + bob, 4, 2, hex: tip)
            return
        }

        // Smooth grounded tail draped along the floor with soft curling tip
        for seg in 0..<4 {
            let sx = x + dir * (seg * 2) - (dir < 0 ? 2 : 0)
            let lift: Int
            switch seg {
            case 0: lift = 0
            case 1: lift = 0
            case 2: lift = -max(0, tipLift / 2)
            default: lift = -1 - tipLift
            }
            let sy = y - 3 + lift
            buf.fillRect(sx - 1, sy - 1, 5, 4, hex: outline)
            let col = seg == 3 ? tip : (seg == 0 ? furDark : fur)
            buf.fillRect(sx, sy, 3, 2, hex: col)
        }
    }

    private static func drawHead(_ buf: PixelBuffer, cx: Int, cy: Int, genome: PetGenome, opts: HeadOptions) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.22)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.20)
        let cheekTint = "#f9a8b8"
        let mouthCol = "#4a3335"
        let isDog = genome.species == .dog
        let eb = opts.earBob
        let headW: Int = switch genome.bodyType {
        case .slim: 16
        case .standard: 18
        case .chubby: 20
        }
        let headH = 14
        let hx = cx - headW / 2
        let hy = cy - headH / 2

        // 1. Sculpted Cute Ears (Capybara default .folded -> signature round bean ears; other earStyles honored for ALL species!)
        if genome.species == .capybara && genome.earStyle == .folded {
            // Snug round bean ears tucked on upper head corners (warm brown + soft peach inner!)
            buf.fillRect(hx + 1, hy - 2 + eb, 5, 4, hex: outline)
            buf.fillRect(hx + 2, hy - 1 + eb, 3, 2, hex: p.secondaryFur)
            buf.fillRect(hx + 3, hy + eb, 1, 1, hex: p.earInner)

            buf.fillRect(hx + headW - 6, hy - 2 + eb, 5, 4, hex: outline)
            buf.fillRect(hx + headW - 5, hy - 1 + eb, 3, 2, hex: p.secondaryFur)
            buf.fillRect(hx + headW - 4, hy + eb, 1, 1, hex: p.earInner)
        } else {
            switch genome.earStyle {
            case .floppy:
                let earOff = opts.windFlat ? -3 : 0
                buf.fillRect(hx - 3, hy + 2 + eb, 5, 9, hex: outline)
                buf.fillRect(hx - 2, hy + 10 + eb, 3, 2, hex: outline)
                buf.fillRect(hx - 2, hy + 3 + eb, 3, 7, hex: p.secondaryFur)
                buf.fillRect(hx - 1, hy + 3 + eb, 2, 2, hex: fur)

                buf.fillRect(hx + headW - 2 + earOff, hy + 2 + eb, 5, 9, hex: outline)
                buf.fillRect(hx + headW - 1 + earOff, hy + 10 + eb, 3, 2, hex: outline)
                buf.fillRect(hx + headW - 1 + earOff, hy + 3 + eb, 3, 7, hex: p.secondaryFur)
                buf.fillRect(hx + headW - 1 + earOff, hy + 3 + eb, 2, 2, hex: fur)

            case .folded:
                // Soft rounded plush folded ears hugging the upper head corners
                buf.fillRect(hx, hy - 1 + eb, 5, 1, hex: outline)
                buf.fillRect(hx - 1, hy + eb, 6, 4, hex: outline)
                buf.fillRect(hx, hy + eb, 4, 3, hex: fur)
                buf.fillRect(hx, hy + 2 + eb, 3, 1, hex: furDark)
                buf.fillRect(hx + headW - 5, hy - 1 + eb, 5, 1, hex: outline)
                buf.fillRect(hx + headW - 5, hy + eb, 6, 4, hex: outline)
                buf.fillRect(hx + headW - 4, hy + eb, 4, 3, hex: fur)
                buf.fillRect(hx + headW - 3, hy + 2 + eb, 3, 1, hex: furDark)

            case .airplane:
                buf.fillRect(hx - 5, hy + 1 + eb, 7, 4, hex: outline)
                buf.fillRect(hx - 4, hy + 2 + eb, 5, 2, hex: fur)
                buf.fillRect(hx - 3, hy + 3 + eb, 3, 1, hex: p.earInner)
                buf.fillRect(hx + headW - 2, hy + 1 + eb, 7, 4, hex: outline)
                buf.fillRect(hx + headW - 1, hy + 2 + eb, 5, 2, hex: fur)
                buf.fillRect(hx + headW, hy + 3 + eb, 3, 1, hex: p.earInner)

            case .pointed, .bigEars:
                // True stepped triangular ears tapering gently from a soft 1-2px tip into the head crown!
                let big = genome.earStyle == .bigEars
                let eh = opts.windFlat ? 2 : (big ? 6 : 5)
                let topY = hy - eh + 1 + eb
                let earOuter = genome.species == .redPanda ? "#faf7f2" : fur
                let earInner = genome.species == .redPanda ? p.secondaryFur : p.earInner
                for i in 0..<eh {
                    let w = i + 2
                    // Left triangular ear
                    buf.fillRect(hx, topY + i, w + 1, 1, hex: outline)
                    if i > 0 { buf.fillRect(hx + 1, topY + i, w - 1, 1, hex: earOuter) }
                    if !opts.windFlat && i >= 2 {
                        buf.fillRect(hx + 2, topY + i, max(1, i - 1), 1, hex: earInner)
                    }
                    // Right triangular ear
                    buf.fillRect(hx + headW - w - 1, topY + i, w + 1, 1, hex: outline)
                    if i > 0 { buf.fillRect(hx + headW - w, topY + i, w - 1, 1, hex: earOuter) }
                    if !opts.windFlat && i >= 2 {
                        buf.fillRect(hx + headW - i - 1, topY + i, max(1, i - 1), 1, hex: earInner)
                    }
                }
            }
        }

        // 2. Soft Mochi-Round Head Silhouette (2-level rounded forehead + fluffy widened cheeks!)
        buf.fillRect(hx + 3, hy - 1, headW - 6, headH + 2, hex: outline)
        buf.fillRect(hx + 1, hy, headW - 2, headH, hex: outline)
        buf.fillRect(hx - 1, hy + 2, headW + 2, headH - 3, hex: outline)
        buf.fillRect(hx - 2, hy + 5, headW + 4, headH - 8, hex: outline)
        // Soft plush fur fill
        buf.fillRect(hx + 3, hy, headW - 6, headH, hex: fur)
        buf.fillRect(hx + 1, hy + 1, headW - 2, headH - 2, hex: fur)
        buf.fillRect(hx, hy + 3, headW, headH - 5, hex: fur)
        buf.fillRect(hx - 1, hy + 6, headW + 2, max(2, headH - 9), hex: fur)
        // Crown highlight + soft lower chin shading
        buf.fillRect(hx + 4, hy, headW - 8, 2, hex: furLight)
        buf.fillRect(hx + 2, hy + 1, headW - 4, 1, hex: furLight)
        buf.fillRect(hx + 2, hy + headH - 2, headW - 4, 2, hex: furDark)
        buf.fillRect(hx, hy + headH - 4, 2, 2, hex: furDark)
        buf.fillRect(hx + headW - 2, hy + headH - 4, 2, 2, hex: furDark)

        // Siamese / Seal-Point soft oval chocolate face mask (centered below eyes so blue eyes shine!)
        if genome.pattern == "siamese" || genome.pattern == "seal_point" {
            let maskCol = PixelBuffer.shadeHex(p.secondaryFur, factor: 0.08)
            buf.fillRect(cx - 4, hy + 6, 8, 6, hex: maskCol)
            buf.fillRect(cx - 5, hy + 7, 10, 4, hex: maskCol)
        }

        // 3. Species-Specific Cute Muzzle, Cheeks & Eyebrows
        switch genome.species {
        case .capybara:
            // Warm caramel mochi face + compact soft-tan centered oval snout (6x4 — NEVER giant slab!)
            let snoutCol = PixelBuffer.shadeHex(p.primaryFur, factor: 0.16)
            let capyOff = opts.flip ? -1 : 1
            buf.fillRect(cx - 3 + capyOff, hy + 8, 6, 4, hex: snoutCol)
            buf.fillRect(cx - 2 + capyOff, hy + 7, 4, 1, hex: snoutCol)

        case .redPanda:
            // Pure-white round dot eyebrows ABOVE eyes + fluffy white cheeks + gentle chestnut tear marks
            buf.fillRect(cx - 6, hy + 3, 2, 2, hex: "#faf7f2")
            buf.fillRect(cx + 4, hy + 3, 2, 2, hex: "#faf7f2")
            buf.fillRect(hx, hy + 7, 5, 5, hex: "#faf7f2")
            buf.fillRect(hx + headW - 5, hy + 7, 5, 5, hex: "#faf7f2")
            buf.fillRect(cx - 4, hy + 8, 8, 5, hex: "#faf7f2")
            buf.fillRect(cx - 5, hy + 9, 2, 2, hex: p.secondaryFur)
            buf.fillRect(cx + 3, hy + 9, 2, 2, hex: p.secondaryFur)

        case .dog:
            buf.fillRect(cx - 5, hy + 8, 10, 5, hex: p.bellyFur)
            buf.fillRect(cx - 4, hy + 7, 8, 1, hex: p.bellyFur)
            // Classic Shiba / Corgi cream bean eyebrows 2px ABOVE eyes
            if genome.pattern == "bicolor" {
                buf.fillRect(cx - 6, hy + 3, 2, 1, hex: p.bellyFur)
                buf.fillRect(cx + 4, hy + 3, 2, 1, hex: p.bellyFur)
            }

        case .cat:
            if genome.pattern != "siamese" && genome.pattern != "seal_point" {
                buf.fillRect(cx - 4, hy + 9, 8, 4, hex: p.bellyFur)
                buf.fillRect(cx - 3, hy + 8, 6, 1, hex: p.bellyFur)
            }
        }

        // 4. Markings (Forehead M / Tabby Cheeks / Calico Eye Patch)
        if genome.markings.foreheadM {
            buf.fillRect(cx - 3, hy + 1, 1, 3, hex: p.secondaryFur)
            buf.fillRect(cx - 1, hy + 2, 2, 2, hex: p.secondaryFur)
            buf.fillRect(cx + 2, hy + 1, 1, 3, hex: p.secondaryFur)
            buf.fillRect(hx + 1, hy + 7, 2, 1, hex: p.secondaryFur)
            buf.fillRect(hx + headW - 3, hy + 7, 2, 1, hex: p.secondaryFur)
        }
        if genome.markings.eyePatch == .left {
            buf.fillRect(hx + 2, hy + 4, 6, 5, hex: p.secondaryFur)
        } else if genome.markings.eyePatch == .right {
            buf.fillRect(hx + headW - 8, hy + 4, 6, 5, hex: p.secondaryFur)
        }

        // Soft peach-pink Kawaii blush nestled beside the eyes!
        if genome.markings.blush || opts.blush || opts.expression == .happy || opts.expression == .sleep {
            buf.blendRect(cx - 8, hy + 9, 3, 2, hex: cheekTint, alpha: 0.72)
            buf.blendRect(cx + 5, hy + 9, 3, 2, hex: cheekTint, alpha: 0.72)
        }

        // 5. Sparkling Kawaii Chibi Eyes (Slightly lower & wider for irresistible baby-cute charm!)
        let dirOff = opts.flip ? -1 : 1
        let eyeY = hy + 6
        let lx = cx - 6 + dirOff
        let rx = cx + 3 + dirOff
        let effectiveVisorDrop = genome.accessories.eyewear == .cyberVisor ? max(1.0, opts.visorDrop) : opts.visorDrop
        let effectiveGoggles = opts.goggles || genome.accessories.eyewear == .goggles

        if effectiveVisorDrop > 0.15 {
            let vy = eyeY - Int(round((1.0 - effectiveVisorDrop) * 7.0))
            buf.fillRect(hx + 1, vy - 1, headW - 2, 5, hex: "#141926")
            buf.fillRect(hx + 2, vy, 6, 3, hex: genome.accessories.cyberVisorColor)
            buf.fillRect(hx + headW - 8, vy, 6, 3, hex: genome.accessories.cyberVisorColor)
            let scanX = hx + 2 + (opts.frame % 4)
            buf.fillRect(scanX, vy, 2, 1, hex: "#ffffff")
            buf.fillRect(hx + headW - 7 + (opts.frame % 3), vy, 2, 1, hex: "#ffffff")
        } else if effectiveGoggles {
            buf.fillRect(hx + 1, eyeY - 1, headW - 2, 5, hex: "#292524")
            buf.fillRect(lx, eyeY, 4, 3, hex: "#38bdf8")
            buf.fillRect(rx - 1, eyeY, 4, 3, hex: "#a78bfa")
            buf.fillRect(lx + 1, eyeY, 1, 1, hex: "#ffffff")
            buf.fillRect(rx, eyeY, 1, 1, hex: "#ffffff")
        } else if opts.expression == .sleep {
            // Gentle curved closed sleeping eyes centered naturally on cheeks (hy + 7, never sinking into muzzle!)
            buf.fillRect(lx, eyeY + 1, 1, 1, hex: outline)
            buf.fillRect(lx + 1, eyeY + 2, 1, 1, hex: outline)
            buf.fillRect(lx + 2, eyeY + 1, 1, 1, hex: outline)
            buf.fillRect(rx, eyeY + 1, 1, 1, hex: outline)
            buf.fillRect(rx + 1, eyeY + 2, 1, 1, hex: outline)
            buf.fillRect(rx + 2, eyeY + 1, 1, 1, hex: outline)
        } else if opts.blink {
            buf.fillRect(lx, eyeY + 1, 3, 1, hex: outline)
            buf.fillRect(rx, eyeY + 1, 3, 1, hex: outline)
        } else if opts.expression == .happy {
            buf.fillRect(lx, eyeY + 1, 1, 1, hex: outline)
            buf.fillRect(lx + 1, eyeY, 1, 1, hex: outline)
            buf.fillRect(lx + 2, eyeY + 1, 1, 1, hex: outline)
            buf.fillRect(rx, eyeY + 1, 1, 1, hex: outline)
            buf.fillRect(rx + 1, eyeY, 1, 1, hex: outline)
            buf.fillRect(rx + 2, eyeY + 1, 1, 1, hex: outline)
        } else if opts.expression == .squint || opts.expression == .grumpy {
            buf.fillRect(lx, eyeY + 1, 3, 1, hex: outline)
            buf.fillRect(rx, eyeY + 1, 3, 1, hex: outline)
            if opts.expression == .grumpy {
                buf.fillRect(lx + 2, eyeY, 1, 1, hex: outline)
                buf.fillRect(rx, eyeY, 1, 1, hex: outline)
            }
        } else if opts.expression == .glow {
            // Preserve high-contrast dark rim + symmetric vivid cosmic cyan eyes!
            buf.fillRect(lx - 1, eyeY - 1, 5, 4, hex: "#1e1b2e")
            buf.fillRect(rx - 1, eyeY - 1, 5, 4, hex: "#1e1b2e")
            buf.fillRect(lx, eyeY, 3, 3, hex: "#38bdf8")
            buf.fillRect(rx, eyeY, 3, 3, hex: "#38bdf8")
            buf.fillRect(lx + 1, eyeY, 1, 1, hex: "#ffffff")
            buf.fillRect(rx + 1, eyeY, 1, 1, hex: "#ffffff")
        } else if opts.expression == .surprised || opts.expression == .alert {
            buf.fillRect(lx, eyeY - 1, 3, 4, hex: "#ffffff")
            buf.fillRect(rx, eyeY - 1, 3, 4, hex: "#ffffff")
            let pdx = max(0, min(1, 1 + opts.lookDx))
            buf.fillRect(lx + pdx, eyeY, 2, 2, hex: opts.expression == .alert ? "#dc2626" : outline)
            buf.fillRect(rx + pdx, eyeY, 2, 2, hex: opts.expression == .alert ? "#dc2626" : outline)
            buf.fillRect(lx, eyeY - 1, 1, 1, hex: "#ffffff")
            buf.fillRect(rx, eyeY - 1, 1, 1, hex: "#ffffff")
        } else {
            let ey = opts.expression == .lookUp ? (eyeY - 1) : eyeY
            let shiftX = max(-1, min(1, opts.lookDx))
            let shiftY = max(-1, min(1, opts.lookDy))
            let leftIris = p.eyes
            let rightIris = genome.eyeStyle == .heterochromia ? p.secondaryEye : p.eyes

            switch genome.eyeStyle {
            case .dot:
                // Glossy black-pearl bean eyes (2x2 dark pearl + crisp top-left sparkle + 2x1 iris gleam responsive to palette.eyes!)
                let dx = max(0, shiftX)
                buf.fillRect(lx + dx, ey, 2, 2, hex: "#23191d")
                buf.fillRect(rx + dx, ey, 2, 2, hex: "#23191d")
                buf.fillRect(lx + dx, ey + 2, 2, 1, hex: leftIris)
                buf.fillRect(rx + dx, ey + 2, 2, 1, hex: rightIris)
                buf.fillRect(lx + dx, ey, 1, 1, hex: "#ffffff")
                buf.fillRect(rx + dx, ey, 1, 1, hex: "#ffffff")

            case .cool:
                // Gentle relaxed curved half-smile eyes (NOT an angry flat black bar!)
                buf.fillRect(lx, ey + 1, 3, 1, hex: outline)
                buf.fillRect(rx, ey + 1, 3, 1, hex: outline)
                buf.fillRect(lx + 1, ey + 2, 2, 1, hex: leftIris)
                buf.fillRect(rx, ey + 2, 2, 1, hex: rightIris)
                buf.fillRect(lx, ey + 2, 1, 1, hex: "#ffffff")
                buf.fillRect(rx + 2, ey + 2, 1, 1, hex: "#ffffff")

            case .round, .heterochromia:
                // Sparkling chibi eyes: glossy deep dark pupil + luminous lower iris crescent + bright catchlight!
                let gx = shiftX < 0 ? 2 : 0
                buf.fillRect(lx, ey, 3, 3, hex: "#24191e")
                buf.fillRect(rx, ey, 3, 3, hex: "#24191e")
                // Luminous iris glow along lower half
                buf.fillRect(lx, ey + 2, 3, 1, hex: leftIris)
                buf.fillRect(lx + (shiftX < 0 ? 0 : 2), ey + 1, 1, 1, hex: leftIris)
                buf.fillRect(rx, ey + 2, 3, 1, hex: rightIris)
                buf.fillRect(rx + (shiftX < 0 ? 0 : 2), ey + 1, 1, 1, hex: rightIris)
                // Bright crisp white sparkle dot
                let gy = shiftY > 0 ? 1 : 0
                buf.fillRect(lx + gx, ey + gy, 1, 1, hex: "#ffffff")
                buf.fillRect(rx + gx, ey + gy, 1, 1, hex: "#ffffff")
            }
            if opts.expression == .sad {
                buf.fillRect(lx, ey, 1, 1, hex: fur)
                buf.fillRect(rx + 2, ey, 1, 1, hex: fur)
            }
        }

        // Round glasses overlay
        if genome.accessories.eyewear == .roundGlasses && effectiveVisorDrop <= 0.15 && !effectiveGoggles {
            buf.strokeRect(lx - 1, eyeY - 1, 5, 5, hex: "#475569", alpha: 0.90)
            buf.strokeRect(rx - 1, eyeY - 1, 5, 5, hex: "#475569", alpha: 0.90)
            buf.fillRect(lx + 4, eyeY + 1, max(1, rx - lx - 5), 1, hex: "#475569")
            buf.blendRect(lx, eyeY, 1, 1, hex: "#e0f2fe", alpha: 0.65)
            buf.blendRect(rx, eyeY, 1, 1, hex: "#e0f2fe", alpha: 0.65)
        }

        // 6. Cute Small Nose, Mutually-Exclusive Gentle :3 / ω Smile Mouth & All-Species Whiskers
        let nx = cx - 1 + dirOff
        let ny = hy + 9
        buf.fillRect(nx, ny, 2, isDog ? 2 : 1, hex: p.nose)
        if opts.yawn || opts.bark {
            buf.fillRect(nx - 1, ny + 2, 4, 3, hex: outline)
            buf.fillRect(nx, ny + 2, 2, 2, hex: "#f472b6")
        } else if opts.pant {
            buf.fillRect(nx, ny + 2, 2, 2, hex: "#f472b6")
        } else if opts.expression == .happy {
            // Single clean happy smile (never overlaps capybara ω mouth!)
            buf.fillRect(nx - 1, ny + 1, 1, 1, hex: mouthCol)
            buf.fillRect(nx + 2, ny + 1, 1, 1, hex: mouthCol)
            buf.fillRect(nx, ny + 2, 2, 1, hex: mouthCol)
        } else if isDog {
            buf.fillRect(nx - 1, ny + 2, 1, 1, hex: mouthCol)
            buf.fillRect(nx + 2, ny + 2, 1, 1, hex: mouthCol)
            buf.fillRect(nx, ny + 2, 2, 1, hex: "#f472b6")
        } else if genome.species == .capybara {
            // Refined zen ω smile!
            buf.fillRect(nx, ny + 1, 2, 1, hex: mouthCol)
            buf.fillRect(nx - 1, ny + 2, 1, 1, hex: mouthCol)
            buf.fillRect(nx + 2, ny + 2, 1, 1, hex: mouthCol)
        } else {
            buf.fillRect(nx - 1, ny + 1, 1, 1, hex: mouthCol)
            buf.fillRect(nx + 2, ny + 1, 1, 1, hex: mouthCol)
            buf.fillRect(nx, ny + 2, 2, 1, hex: mouthCol)
        }

        // Delicate pixel whiskers honored across ALL 4 species whenever toggled on!
        if genome.markings.whiskers {
            buf.blendRect(hx - 2, hy + 8, 2, 1, hex: "#f5efe6", alpha: 0.62)
            buf.blendRect(hx - 2, hy + 10, 2, 1, hex: "#f5efe6", alpha: 0.52)
            buf.blendRect(hx + headW, hy + 8, 2, 1, hex: "#f5efe6", alpha: 0.62)
            buf.blendRect(hx + headW, hy + 10, 2, 1, hex: "#f5efe6", alpha: 0.52)
        }

        // 7. State & Custom Headgear (Hard Hat / Composable Headphones / Beanie / Beret / Sprout / Crown / Capybara Tangerine!)
        if opts.hatDrop > 0.15 {
            let hatY = hy - 5 - Int(round((1.0 - opts.hatDrop) * 9.0))
            buf.fillRect(hx, hatY, headW, 5, hex: outline)
            buf.fillRect(hx + 1, hatY + 1, headW - 2, 3, hex: "#facc15")
            buf.fillRect(hx + 4, hatY, headW - 8, 2, hex: "#fef08a")
            buf.fillRect(hx - 2, hatY + 4, headW + 4, 2, hex: "#ca8a04")
        } else {
            let effectiveHeadphones = genome.accessories.headwear == .headphones ? max(1.0, opts.headphonesDrop) : opts.headphonesDrop
            if effectiveHeadphones > 0.15 {
                let dropOffset = Int(round((1.0 - effectiveHeadphones) * 8.0))
                let hpY = hy - 3 - dropOffset
                let cupY = hy + 3 - dropOffset / 2
                buf.fillRect(hx, hpY - 1, headW, 3, hex: outline)
                buf.fillRect(hx + 1, hpY, headW - 2, 2, hex: "#e5e0d8")
                buf.fillRect(hx + 3, hpY, headW - 6, 1, hex: "#ffffff")
                buf.fillRect(hx - 1, hpY + 1, 1, max(1, cupY - hpY), hex: outline)
                buf.fillRect(hx + headW, hpY + 1, 1, max(1, cupY - hpY), hex: outline)
                buf.fillRect(hx - 3, cupY, 4, 7, hex: outline)
                buf.fillRect(hx - 2, cupY + 1, 2, 5, hex: "#10b981")
                buf.fillRect(hx - 2, cupY + 2, 1, 2, hex: "#6ee7b7")
                buf.fillRect(hx + headW - 1, cupY, 4, 7, hex: outline)
                buf.fillRect(hx + headW, cupY + 1, 2, 5, hex: "#10b981")
                buf.fillRect(hx + headW + 1, cupY + 2, 1, 2, hex: "#6ee7b7")
            }

            switch genome.accessories.headwear {
            case .none, .headphones:
                // Signature plump rounded bright-orange tangerine + twin lush green leaves on Capybara's head!
                // When wearing headphones, perches 3px higher squarely ON TOP of the white headband (zero clipping!)
                if genome.species == .capybara && opts.expression != .alert && !opts.icePack {
                    let ty = effectiveHeadphones > 0.15 ? (hy - 8) : (hy - 5)
                    buf.fillRect(cx - 3, ty, 6, 6, hex: outline)
                    buf.fillRect(cx - 4, ty + 1, 8, 4, hex: outline)
                    buf.fillRect(cx - 2, ty + 1, 4, 4, hex: "#f97316")
                    buf.fillRect(cx - 3, ty + 2, 6, 2, hex: "#f97316")
                    buf.fillRect(cx - 2, ty + 1, 3, 2, hex: "#fb923c")
                    buf.fillRect(cx - 3, ty + 2, 2, 1, hex: "#fb923c")
                    buf.fillRect(cx - 2, ty + 1, 1, 1, hex: "#ffedd5")
                    buf.fillRect(cx, ty, 1, 1, hex: "#15803d")
                    buf.fillRect(cx - 3, ty - 1, 2, 1, hex: "#4ade80")
                    buf.fillRect(cx - 2, ty, 2, 1, hex: "#22c55e")
                    buf.fillRect(cx + 1, ty - 1, 2, 1, hex: "#4ade80")
                    buf.fillRect(cx + 1, ty, 2, 1, hex: "#22c55e")
                }
            case .beanie:
                buf.fillRect(hx + 1, hy - 5, headW - 2, 6, hex: outline)
                buf.fillRect(hx + 2, hy - 4, headW - 4, 4, hex: "#c2410c")
                buf.fillRect(hx + 1, hy - 1, headW - 2, 2, hex: "#f59e0b")
                buf.fillRect(cx - 2, hy - 7, 4, 2, hex: "#fef3c7")
            case .beret:
                buf.fillRect(hx, hy - 4, headW + 2, 5, hex: outline)
                buf.fillRect(hx + 1, hy - 3, headW, 3, hex: "#be123c")
                buf.fillRect(hx + 3, hy - 4, headW - 6, 2, hex: "#e11d48")
                buf.fillRect(cx - 1, hy - 6, 2, 2, hex: "#4c0519")
            case .sprout:
                let sway = (opts.frame / 18) % 2
                buf.fillRect(cx - 1, hy - 5, 2, 5, hex: "#15803d")
                buf.fillRect(cx - 4 + sway, hy - 6, 3, 2, hex: "#4ade80")
                buf.fillRect(cx + 1 + sway, hy - 7, 3, 2, hex: "#22c55e")
            case .crown:
                buf.fillRect(cx - 6, hy - 5, 12, 5, hex: outline)
                buf.fillRect(cx - 5, hy - 4, 10, 3, hex: "#facc15")
                buf.fillRect(cx - 5, hy - 6, 2, 2, hex: "#fde047")
                buf.fillRect(cx - 1, hy - 7, 2, 3, hex: "#fde047")
                buf.fillRect(cx + 3, hy - 6, 2, 2, hex: "#fde047")
                buf.fillRect(cx - 1, hy - 3, 2, 2, hex: "#ef4444")
            }
        }
        if opts.icePack {
            buf.fillRect(cx - 5, hy - 5, 10, 5, hex: outline)
            buf.fillRect(cx - 4, hy - 4, 8, 3, hex: "#bae6fd")
            buf.fillRect(cx - 2, hy - 4, 4, 1, hex: "#ffffff")
            buf.fillRect(cx - 1, hy - 6, 2, 1, hex: "#38bdf8")
        }
    }

    /// Consistent species + `bodyType`-responsive seated torso width (`capybara`: 18/20/22, others: 16/18/20).
    private static func seatedBodyWidth(for genome: PetGenome) -> Int {
        if genome.species == .capybara {
            switch genome.bodyType {
            case .slim: return 18
            case .standard: return 20
            case .chubby: return 22
            }
        }
        switch genome.bodyType {
        case .slim: return 16
        case .standard: return 18
        case .chubby: return 20
        }
    }

    /// Species-accurate front tuck detail for curled sleeping poses (`sleep_perch_curl` & perch relax):
    /// - Capybara & Corgi: two adorable tucked sleepy paws (NEVER a fake long tail!)
    /// - Red Panda: plush bicolor ringed tail wrapped warmly in front (whiteTailTip-aware)
    /// - Cat & other Dogs: cozy curled tail wrapped in front (whiteTailTip-aware)
    private static func drawCurledSleepFrontDetail(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        pawCol: String
    ) {
        if genome.species == .capybara || genome.bodyTemplate == "dog_corgi" {
            buf.fillRect(x - 8, y - 4, 5, 4, hex: outline)
            buf.fillRect(x - 7, y - 3, 3, 2, hex: pawCol)
            buf.fillRect(x + 2, y - 4, 5, 4, hex: outline)
            buf.fillRect(x + 3, y - 3, 3, 2, hex: pawCol)
            return
        }
        if genome.species == .redPanda {
            buf.fillRect(x - 9, y - 5, 16, 5, hex: outline)
            buf.fillRect(x - 8, y - 4, 3, 3, hex: genome.palette.primaryFur)
            buf.fillRect(x - 5, y - 4, 3, 3, hex: genome.palette.secondaryFur)
            buf.fillRect(x - 2, y - 4, 3, 3, hex: genome.palette.primaryFur)
            buf.fillRect(x + 1, y - 4, 3, 3, hex: genome.palette.secondaryFur)
            buf.fillRect(x + 4, y - 4, 2, 3, hex: genome.markings.whiteTailTip ? "#faf7f2" : genome.palette.primaryFur)
            return
        }
        buf.fillRect(x - 8, y - 4, 14, 4, hex: outline)
        buf.fillRect(x - 7, y - 3, 10, 2, hex: genome.palette.secondaryFur)
        let tipCol = genome.markings.whiteTailTip ? "#faf7f2" : pawCol
        buf.fillRect(x + 3, y - 3, 2, 2, hex: tipCol)
    }

    /// Draws an adorable awake, smiling, yawning, looking-up, working, or peacefully sleeping sitting pose centered at `(x, y)`
    /// for preset inspection sheets, studio stages, and floating desktop pet actions.
    public static func drawShowcasePose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int = 12,
        sleeping: Bool = false,
        happy: Bool = false,
        yawn: Bool = false,
        lookUp: Bool = false,
        blink: Bool = false,
        flip: Bool = false,
        visor: Bool = false,
        glowEyes: Bool = false,
        hardHat: Bool = false,
        icePack: Bool = false
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.20)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.20)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let bodyW = seatedBodyWidth(for: genome)
        let bodyH = genome.species == .capybara ? 13 : 14

        drawTail(buf, x + bodyW / 2, y - 5, genome: genome, style: sleeping ? .droop : (happy || visor ? .fast : .wag), frame: Double(tick))
        buf.fillRect(x - bodyW / 2, y - bodyH, bodyW, bodyH, hex: outline)
        buf.fillRect(x - bodyW / 2 + 1, y - bodyH + 1, bodyW - 2, bodyH - 2, hex: fur)
        buf.fillRect(x - bodyW / 2 + 3, y - bodyH + 1, bodyW - 6, 2, hex: furLight)
        buf.fillRect(x - bodyW / 2 + 2, y - 2, bodyW - 4, 1, hex: furDark)
        buf.fillRect(x - 5, y - 9, 10, 7, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - bodyW / 2 + 1, y: y - bodyH + 1, w: bodyW - 2, h: bodyH - 3, genome: genome)
        // Stubby cute sitting paws
        buf.fillRect(x - bodyW / 2 + 2, y - 3, 4, 3, hex: outline)
        buf.fillRect(x - bodyW / 2 + 3, y - 2, 2, 2, hex: pawCol)
        buf.fillRect(x + bodyW / 2 - 6, y - 3, 4, 3, hex: outline)
        buf.fillRect(x + bodyW / 2 - 5, y - 2, 2, 2, hex: pawCol)
        drawCollar(buf, x - bodyW / 2 + 2, y - bodyH + 1, bodyW - 4, genome: genome)

        var h = HeadOptions()
        if sleeping {
            h.expression = .sleep
        } else if glowEyes {
            h.expression = .glow
        } else if icePack {
            h.expression = .squint
        } else if happy {
            h.expression = .happy
        } else if lookUp {
            h.expression = .lookUp
        } else {
            h.expression = .normal
        }
        h.blink = blink && !sleeping && !happy && !glowEyes && !icePack
        h.yawn = yawn
        h.pant = icePack
        h.blush = sleeping || happy || icePack
        h.visorDrop = visor ? 1.0 : 0.0
        h.hatDrop = hardHat ? 1.0 : 0.0
        h.icePack = icePack
        h.earBob = sleeping || icePack ? 1 : (lookUp || happy ? -1 : 0)
        h.flip = flip
        h.frame = tick
        drawHead(buf, cx: x, cy: y - bodyH - 6 + (sleeping ? 1 : 0), genome: genome, opts: h)
    }

    // MARK: - Transparent Desktop Floating Pet Poses (Walk, Lie Down & Play-Ball Stances)

    /// Crisp 4-frame alternating quadruped walking pose for the transparent Desktop Floating Pet.
    /// Supports all 4 species (`cat`, `dog`, `redPanda`, `capybara`), coat patterns, and all 4 outfit slots.
    public static func drawFloatingWalkPose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int,
        facing: Int
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.20)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let farPaw = PixelBuffer.shadeHex(pawCol, factor: -0.18)
        let dir = facing >= 0 ? 1 : -1

        // Smooth 4-frame alternating quadruped walk cycle (driven at 10fps tick)
        let step4 = ((tick / 2) % 4 + 4) % 4
        let bobY = (step4 == 1 || step4 == 3) ? -1 : 0

        let bodyW: Int = genome.species == .capybara
            ? 22
            : (genome.bodyType == .chubby ? 20 : (genome.bodyType == .slim ? 17 : 19))
        let bodyH: Int = genome.species == .capybara ? 10 : 9
        let halfW = bodyW / 2
        let topY = y - bodyH - 4 + bobY

        // 4-frame diagonal leg phase offsets (front-near, front-far, back-near, back-far)
        let flOff: (Int, Int) = switch step4 {
        case 0: (dir * 2, -2)
        case 1: (0, 0)
        case 2: (-dir * 2, 0)
        default: (0, -2)
        }
        let frOff: (Int, Int) = switch step4 {
        case 0: (-dir * 2, 0)
        case 1: (0, -2)
        case 2: (dir * 2, -2)
        default: (0, 0)
        }
        let blOff = frOff
        let brOff = flOff

        let frontAnchorX = x + dir * (halfW - 4)
        let backAnchorX = x - dir * (halfW - 4)

        // 1. Far-side legs (drawn behind torso for cozy 2.5D depth)
        buf.fillRect(backAnchorX - dir * 1 - 2 + blOff.0, y - 5 + blOff.1, 4, 5, hex: outline)
        buf.fillRect(backAnchorX - dir * 1 - 1 + blOff.0, y - 4 + blOff.1, 2, 3, hex: farPaw)
        buf.fillRect(frontAnchorX - dir * 2 - 2 + frOff.0, y - 5 + frOff.1, 4, 5, hex: outline)
        buf.fillRect(frontAnchorX - dir * 2 - 1 + frOff.0, y - 4 + frOff.1, 2, 3, hex: farPaw)

        // 2. Expressive trailing tail extending naturally behind the rump
        drawTail(
            buf,
            x - dir * (halfW - 1),
            topY + 4,
            genome: genome,
            style: .wag,
            frame: Double(tick) * 1.15,
            tailDir: -dir
        )

        // 3. Plush rounded horizontal torso with 3-tone shading
        buf.fillRect(x - halfW + 1, topY - 1, bodyW - 2, bodyH + 2, hex: outline)
        buf.fillRect(x - halfW, topY, bodyW, bodyH, hex: outline)
        buf.fillRect(x - halfW + 1, topY, bodyW - 2, bodyH, hex: fur)
        buf.fillRect(x - halfW + 2, topY + 1, bodyW - 4, bodyH - 2, hex: fur)
        buf.fillRect(x - halfW + 2, topY, bodyW - 4, 2, hex: furLight)
        buf.fillRect(x - halfW + 2, topY + bodyH - 2, bodyW - 4, 2, hex: furDark)
        buf.fillRect(x - halfW + 5, topY + bodyH - 3, max(6, bodyW - 10), 3, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - halfW + 1, y: topY + 1, w: bodyW - 2, h: bodyH - 2, genome: genome)

        // Collar tucked neatly around front shoulder/neck
        let collarX = dir > 0 ? (x + halfW - 8) : (x - halfW + 1)
        drawCollar(buf, collarX, topY + 1, 7, genome: genome)

        // 4. Near-side legs (bright foreground paws)
        buf.fillRect(backAnchorX - 2 + brOff.0, y - 5 + brOff.1, 4, 5, hex: outline)
        buf.fillRect(backAnchorX - 1 + brOff.0, y - 4 + brOff.1, 2, 3, hex: pawCol)
        buf.fillRect(frontAnchorX - 2 + flOff.0, y - 5 + flOff.1, 4, 5, hex: outline)
        buf.fillRect(frontAnchorX - 1 + flOff.0, y - 4 + flOff.1, 2, 3, hex: pawCol)

        // 5. Perky forward-facing chibi head with rhythmic ear bob & natural blink
        var h = HeadOptions()
        h.expression = .normal
        h.flip = (dir == -1)
        h.lookDx = dir
        h.earBob = (step4 == 1 || step4 == 3) ? -1 : 0
        h.blink = (((tick % 50) + 50) % 50) >= 48
        h.frame = tick
        drawHead(buf, cx: x + dir * (halfW - 2), cy: topY - 4, genome: genome, opts: h)
    }

    /// Ultra-cozy authentic cat/dog grounded lying-down pose for the transparent Desktop Floating Pet.
    /// Features soft chest breathing, outstretched front paws, tucked hind haunch, floor-resting lazy tail,
    /// natural slow blinks / half-squints, warm peach blush, and full 4-species + 4-slot outfit support.
    public static func drawFloatingLieDownPose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int,
        facing: Int
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.20)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let farPaw = PixelBuffer.shadeHex(pawCol, factor: -0.18)
        let dir = facing >= 0 ? 1 : -1

        // Gentle slow breathing cycle (~1.6s inhale/exhale at 10fps)
        let breathe = (((tick / 16) % 2) + 2) % 2
        let bodyW: Int = genome.species == .capybara
            ? 25
            : (genome.bodyType == .chubby ? 24 : 22)
        let halfW = bodyW / 2
        let topY = y - 10 + breathe
        let bodyH = y - topY

        // 1. Relaxed tail resting softly along the ground behind rump with lazy periodic tip flick
        drawRestingTail(buf, x - dir * halfW, y, genome: genome, tailDir: -dir, tick: tick)

        // 2. Far outstretched front paw peeking slightly ahead on the desk
        let farPawX = dir > 0 ? (x + halfW + 3) : (x - halfW - 8)
        buf.fillRect(farPawX, y - 4, 5, 4, hex: outline)
        buf.fillRect(farPawX + 1, y - 3, 3, 2, hex: farPaw)

        // 3. Plush grounded loaf torso (soft curved back + flat cozy desk-resting belly!)
        buf.fillRect(x - halfW + 2, topY - 1, bodyW - 4, bodyH + 1, hex: outline)
        buf.fillRect(x - halfW + 1, topY, bodyW - 2, bodyH, hex: outline)
        buf.fillRect(x - halfW, topY + 2, bodyW, max(2, bodyH - 2), hex: outline)
        // Fur fills
        buf.fillRect(x - halfW + 2, topY, bodyW - 4, max(2, bodyH - 1), hex: fur)
        buf.fillRect(x - halfW + 1, topY + 2, bodyW - 2, max(2, bodyH - 3), hex: fur)
        // Back highlight + cozy grounded underside shadow + warm chest
        buf.fillRect(x - halfW + 4, topY, bodyW - 8, 2, hex: furLight)
        buf.fillRect(x - halfW + 2, y - 3, bodyW - 4, 2, hex: furDark)
        let chestX = dir > 0 ? (x + halfW - 9) : (x - halfW + 2)
        buf.fillRect(chestX, topY + 3, 7, max(2, bodyH - 5), hex: p.bellyFur)
        drawCoatPattern(buf, x: x - halfW + 2, y: topY + 1, w: bodyW - 4, h: max(4, bodyH - 3), genome: genome)

        // 4. Cute tucked hind haunch & peeking rear paw toe on the rump side
        let haunchX = dir > 0 ? (x - halfW + 2) : (x + halfW - 8)
        buf.fillRect(haunchX, y - 6, 6, 5, hex: furDark)
        buf.fillRect(haunchX + 1, y - 5, 4, 3, hex: fur)
        let rearToeX = dir > 0 ? (x - halfW + 5) : (x + halfW - 9)
        buf.fillRect(rearToeX, y - 3, 4, 3, hex: outline)
        buf.fillRect(rearToeX + 1, y - 2, 2, 1, hex: pawCol)

        // 5. Collar nestled comfortably under chin
        let collarX = dir > 0 ? (x + halfW - 9) : (x - halfW + 2)
        drawCollar(buf, collarX, topY + 2, 7, genome: genome)

        // 6. Near outstretched front paw resting comfortably flat on the desk ahead of the chin!
        let nearPawX = dir > 0 ? (x + halfW) : (x - halfW - 7)
        buf.fillRect(nearPawX, y - 4, 7, 4, hex: outline)
        buf.fillRect(nearPawX + 1, y - 3, 5, 2, hex: pawCol)
        buf.fillRect(nearPawX + (dir > 0 ? 4 : 2), y - 2, 1, 1, hex: furDark) // Cute tiny toe crease

        // 7. Relaxed lowered head resting serenely above the outstretched paws
        let eyeCycle = ((tick % 64) + 64) % 64
        var h = HeadOptions()
        if eyeCycle >= 46 && eyeCycle < 56 {
            h.expression = .sleep // Cozy slow resting blink
        } else if eyeCycle >= 22 && eyeCycle < 34 {
            h.expression = .squint // Content relaxed half-closed eyes
        } else {
            h.expression = .normal
        }
        h.flip = (dir == -1)
        h.lookDx = dir
        h.blush = true
        h.earBob = breathe
        h.frame = tick
        drawHead(buf, cx: x + dir * (halfW - 4), cy: topY - 2, genome: genome, opts: h)
    }

    /// Expressive intermediate quadruped stances used by `.playingBall` and `.strollAndRest`.
    public enum FloatingPlayStance {
        case crouchStalk   // Low playful pounce-crouch eyeing the yarn ball
        case pawBat        // Forward lunge swatting the yarn ball with extended front paw
        case watchHop      // Perked-up eager watching stance as the ball arcs & bounces
        case happyCatch    // Joyful hop + gentle paw tap catching the returning yarn ball
        case alertSniff    // Standing curious pause & sniff mid-stroll
        case settleCrouch  // Smooth halfway crouch transition right before lying down
    }

    /// Draws an expressive quadruped play/transition stance on transparent background for Desktop Floating Pet.
    public static func drawFloatingPlayStance(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int,
        facing: Int,
        stance: FloatingPlayStance,
        lookDx: Int = 1,
        lookDy: Int = 0
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.20)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let farPaw = PixelBuffer.shadeHex(pawCol, factor: -0.18)
        let dir = facing >= 0 ? 1 : -1

        let bodyW: Int = genome.species == .capybara
            ? 22
            : (genome.bodyType == .chubby ? 20 : (genome.bodyType == .slim ? 18 : 19))
        let halfW = bodyW / 2

        let hopLift: Int
        let frontDrop: Int
        let tailStyle: TailStyle
        switch stance {
        case .crouchStalk:
            hopLift = 0
            frontDrop = 2 // Chest pressed playfully low while rump stays up!
            tailStyle = .fast
        case .pawBat:
            hopLift = 2
            frontDrop = 0
            tailStyle = .fast
        case .watchHop:
            hopLift = ((tick / 4) % 2 == 0) ? 1 : 0
            frontDrop = 0
            tailStyle = .wag
        case .happyCatch:
            hopLift = ((tick / 3) % 2 == 0) ? 2 : 0
            frontDrop = 0
            tailStyle = .fast
        case .alertSniff:
            hopLift = 0
            frontDrop = 0
            tailStyle = .wag
        case .settleCrouch:
            hopLift = 0
            frontDrop = 2
            tailStyle = .droop
        }

        let topY = y - 13 - hopLift + (stance == .settleCrouch ? 2 : 0)
        let bodyH = 9

        // 1. Tail behind rump
        drawTail(
            buf,
            x - dir * (halfW - 1),
            topY + (stance == .crouchStalk ? 2 : 4),
            genome: genome,
            style: tailStyle,
            frame: Double(tick) * (tailStyle == .fast ? 1.45 : 1.0),
            tailDir: -dir
        )

        // 2. Far-side support paws
        let backX = x - dir * (halfW - 4)
        let frontX = x + dir * (halfW - 4)
        buf.fillRect(backX - dir * 1 - 2, y - 5, 4, 5, hex: outline)
        buf.fillRect(backX - dir * 1 - 1, y - 4, 2, 3, hex: farPaw)
        buf.fillRect(frontX - dir * 2 - 2, y - 4, 4, 4, hex: outline)
        buf.fillRect(frontX - dir * 2 - 1, y - 3, 2, 2, hex: farPaw)

        // 3. Plush torso (sloped playfully lower in front during crouchStalk!)
        buf.fillRect(x - halfW + 1, topY - 1, bodyW - 2, bodyH + 2, hex: outline)
        buf.fillRect(x - halfW, topY, bodyW, bodyH, hex: outline)
        buf.fillRect(x - halfW + 1, topY, bodyW - 2, bodyH, hex: fur)
        buf.fillRect(x - halfW + 2, topY, bodyW - 4, 2, hex: furLight)
        buf.fillRect(x - halfW + 2, topY + bodyH - 2, bodyW - 4, 2, hex: furDark)
        buf.fillRect(x - halfW + 5, topY + bodyH - 3, max(6, bodyW - 10), 3, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - halfW + 1, y: topY + 1, w: bodyW - 2, h: bodyH - 2, genome: genome)
        let collarX = dir > 0 ? (x + halfW - 8) : (x - halfW + 1)
        drawCollar(buf, collarX, topY + 1 + frontDrop / 2, 7, genome: genome)

        // 4. Near hind paw
        buf.fillRect(backX - 2, y - 5, 4, 5, hex: outline)
        buf.fillRect(backX - 1, y - 4, 2, 3, hex: pawCol)

        // 5. Near front paw (action-specific!)
        switch stance {
        case .crouchStalk, .settleCrouch:
            // Outstretched low crouched front paw ready to spring/lie down
            let px = dir > 0 ? (x + halfW - 2) : (x - halfW - 4)
            buf.fillRect(px, y - 4, 6, 4, hex: outline)
            buf.fillRect(px + 1, y - 3, 4, 2, hex: pawCol)
        case .pawBat:
            // Extended swiping front paw batting the yarn ball forward!
            let rx = x + dir * (halfW + 3)
            let ry = y - 8 - hopLift
            buf.fillRect(rx - 2, ry - 2, 6, 5, hex: outline)
            buf.fillRect(rx - 1, ry - 1, 4, 3, hex: pawCol)
            // Crisp comic yellow swipe lines (pure fillRect -> 100% transparent outside!)
            buf.fillRect(rx + dir * 4, ry - 2, 2, 1, hex: "#fef08a")
            buf.fillRect(rx + dir * 5, ry, 2, 1, hex: "#fde047")
        case .happyCatch:
            // Gentle playful front paw patting the returned ball!
            let rx = x + dir * (halfW + 2)
            let ry = y - 6 - hopLift
            buf.fillRect(rx - 2, ry - 1, 5, 4, hex: outline)
            buf.fillRect(rx - 1, ry, 3, 2, hex: pawCol)
        case .watchHop, .alertSniff:
            buf.fillRect(frontX - 2, y - 5 - (stance == .watchHop ? hopLift : 0), 4, 5, hex: outline)
            buf.fillRect(frontX - 1, y - 4 - (stance == .watchHop ? hopLift : 0), 2, 3, hex: pawCol)
        }

        // 6. Expressive head
        var h = HeadOptions()
        h.flip = (dir == -1)
        h.lookDx = lookDx
        h.lookDy = lookDy
        h.frame = tick
        switch stance {
        case .crouchStalk:
            h.expression = .normal
            h.earBob = 1
            h.blush = true
        case .pawBat:
            h.expression = .happy
            h.earBob = -1
            h.blush = true
        case .watchHop:
            h.expression = .normal
            h.earBob = -1
            h.blush = true
        case .happyCatch:
            h.expression = .happy
            h.earBob = -1
            h.blush = true
        case .alertSniff:
            let sniffUp = ((tick / 3) % 2 == 0)
            h.expression = sniffUp ? .lookUp : .normal
            h.earBob = sniffUp ? -1 : 0
        case .settleCrouch:
            h.expression = .squint
            h.earBob = 1
            h.blush = true
        }
        let headX = x + dir * (halfW - 2)
        let headY = topY - 4 + frontDrop
        drawHead(buf, cx: headX, cy: headY, genome: genome, opts: h)
    }

    // MARK: - 4-Frame Quadruped Walk/Sprint & Ascending/Descending Jump Poses

    private static func drawLocomotionPose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int,
        facing: Int,
        walkCycle: Double,
        isAirborne: Bool,
        verticalVelocity: Double,
        isSprinting: Bool,
        lookDx: Int,
        lookDy: Int,
        headphonesDrop: Double = 0
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.18)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let dir = facing >= 0 ? 1 : -1

        // 4-frame natural quadruped gait cycle (0, 1, 2, 3)
        let step4 = Int(floor(walkCycle)) & 3
        let ascending = isAirborne && verticalVelocity < -0.15
        let descending = isAirborne && verticalVelocity >= -0.15
        let bobY = isAirborne ? (ascending ? -2 : 0) : ((step4 == 1 || step4 == 3) ? -1 : 0)

        drawTail(
            buf,
            x - dir * 11,
            y - (descending ? 12 : 9) + bobY,
            genome: genome,
            style: (isAirborne || isSprinting) ? .fast : .wag,
            frame: Double(tick),
            tailDir: -dir
        )

        // Rounded fluffy horizontal torso (20x10) with 3-tone shading
        buf.fillRect(x - 11, y - 14 + bobY, 22, 10, hex: outline)
        buf.fillRect(x - 10, y - 13 + bobY, 20, 8, hex: fur)
        buf.fillRect(x - 8, y - 13 + bobY, 16, 2, hex: furLight)
        buf.fillRect(x - 9, y - 7 + bobY, 18, 2, hex: furDark)
        buf.fillRect(x - 6, y - 8 + bobY, 12, 3, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - 10, y: y - 13 + bobY, w: 20, h: 8, genome: genome)
        drawCollar(buf, x + dir * 4 - 3, y - 13 + bobY, 7, genome: genome)

        // 4 articulated paws: distinct ascending jump vs descending landing brace vs 4-frame alternating gait
        if ascending {
            // Takeoff / ascending: front paws stretching forward-upward, hind paws trailing down-back
            buf.fillRect(x + dir * 9 - 2, y - 10 + bobY, 5, 4, hex: outline)
            buf.fillRect(x + dir * 9 - 1, y - 9 + bobY, 3, 2, hex: pawCol)
            buf.fillRect(x - dir * 10 - 2, y - 4 + bobY, 5, 5, hex: outline)
            buf.fillRect(x - dir * 10 - 1, y - 3 + bobY, 3, 3, hex: pawCol)
        } else if descending {
            // Descending / preparing to land: all 4 paws reaching downward to cushion impact
            buf.fillRect(x + dir * 7 - 2, y - 4, 5, 5, hex: outline)
            buf.fillRect(x + dir * 7 - 1, y - 3, 3, 3, hex: pawCol)
            buf.fillRect(x - dir * 7 - 2, y - 4, 5, 5, hex: outline)
            buf.fillRect(x - dir * 7 - 1, y - 3, 3, 3, hex: pawCol)
        } else {
            let strideScale = isSprinting ? 3 : 2
            let flOff: (Int, Int) = switch step4 {
            case 0: (strideScale, -2)
            case 1: (0, 0)
            case 2: (-strideScale, 0)
            default: (0, -2)
            }
            let frOff: (Int, Int) = switch step4 {
            case 0: (-strideScale, 0)
            case 1: (0, -2)
            case 2: (strideScale, -2)
            default: (0, 0)
            }
            let blOff = frOff
            let brOff = flOff

            // Back pair (slightly darker behind torso)
            let farPaw = PixelBuffer.shadeHex(pawCol, factor: -0.16)
            buf.fillRect(x - 6 + blOff.0, y - 5 + blOff.1, 4, 5, hex: outline)
            buf.fillRect(x - 5 + blOff.0, y - 4 + blOff.1, 2, 3, hex: farPaw)
            buf.fillRect(x + 3 + frOff.0, y - 5 + frOff.1, 4, 5, hex: outline)
            buf.fillRect(x + 4 + frOff.0, y - 4 + frOff.1, 2, 3, hex: farPaw)

            // Front visible pair
            buf.fillRect(x - 9 + brOff.0, y - 5 + brOff.1, 4, 5, hex: outline)
            buf.fillRect(x - 8 + brOff.0, y - 4 + brOff.1, 2, 3, hex: pawCol)
            buf.fillRect(x + 5 + flOff.0, y - 5 + flOff.1, 4, 5, hex: outline)
            buf.fillRect(x + 6 + flOff.0, y - 4 + flOff.1, 2, 3, hex: pawCol)
        }

        var h = HeadOptions()
        h.expression = isAirborne ? .happy : .normal
        h.flip = dir == -1
        h.earBob = ascending ? -1 : (descending ? 1 : (step4 % 2 == 0 ? 0 : 1))
        h.headphonesDrop = headphonesDrop
        h.lookDx = lookDx
        h.lookDy = ascending ? -1 : (descending ? 1 : lookDy)
        h.frame = tick
        let headForward = isSprinting ? 8 : 7
        let headDrop = isSprinting ? 1 : (ascending ? -1 : 0)
        drawHead(buf, cx: x + dir * headForward, cy: y - 18 + bobY + headDrop, genome: genome, opts: h)
    }

    // MARK: - Energetic Ball-Pounce Paw-Bat Pose (ballPounceTimer > 0)

    private static func drawBallPouncePose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int,
        facing: Int,
        pounceTimer: Int,
        lookDx: Int,
        lookDy: Int,
        headphonesDrop: Double = 0
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.18)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let dir = facing >= 0 ? 1 : -1

        // Swipe arc: high wind-up -> decisive forward paw bat -> bounce back
        let swipePeak = (pounceTimer >= 6 && pounceTimer <= 12)
        let hopLift = swipePeak ? 2 : 0

        // Excited high-flicking tail extending outward behind rump
        drawTail(buf, x - dir * 11, y - 12 - hopLift, genome: genome, style: .fast, frame: Double(tick) * 1.4, tailDir: -dir)

        // Low pouncing body leaning eagerly forward
        buf.fillRect(x - 11, y - 13 - hopLift, 22, 10, hex: outline)
        buf.fillRect(x - 10, y - 12 - hopLift, 20, 8, hex: fur)
        buf.fillRect(x - 8, y - 12 - hopLift, 16, 2, hex: furLight)
        buf.fillRect(x - 9, y - 6 - hopLift, 18, 2, hex: furDark)
        buf.fillRect(x - 5, y - 8 - hopLift, 10, 3, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - 10, y: y - 12 - hopLift, w: 20, h: 8, genome: genome)
        drawCollar(buf, x + dir * 4 - 3, y - 12 - hopLift, 7, genome: genome)

        // Braced hind paw
        buf.fillRect(x - dir * 8 - 2, y - 4, 5, 4, hex: outline)
        buf.fillRect(x - dir * 8 - 1, y - 3, 3, 2, hex: pawCol)
        // Planted support front paw
        buf.fillRect(x + dir * 4 - 2, y - 4, 4, 4, hex: outline)
        buf.fillRect(x + dir * 4 - 1, y - 3, 2, 2, hex: pawCol)

        // Extended swiping front paw batting the yarn ball!
        let reachX = x + dir * (swipePeak ? 13 : 10)
        let reachY = y - (swipePeak ? 8 : 5) - hopLift
        buf.fillRect(reachX - 2, reachY - 2, 6, 5, hex: outline)
        buf.fillRect(reachX - 1, reachY - 1, 4, 3, hex: pawCol)
        if swipePeak {
            // Crisp 1px comic motion swipe arc beside paw
            buf.blendRect(reachX + dir * 4, reachY - 2, 2, 1, hex: "#fef08a", alpha: 0.85)
            buf.blendRect(reachX + dir * 5, reachY, 2, 1, hex: "#fde047", alpha: 0.70)
        }

        // Eager bright-eyed head tilted forward toward ball
        var h = HeadOptions()
        h.expression = swipePeak ? .happy : .normal
        h.blush = true
        h.flip = dir == -1
        h.earBob = -1
        h.headphonesDrop = headphonesDrop
        h.lookDx = dir
        h.lookDy = max(0, lookDy)
        h.frame = tick
        drawHead(buf, cx: x + dir * 8, cy: y - 17 - hopLift, genome: genome, opts: h)
        _ = lookDx
    }

    // MARK: - Dangling Picked-Up Pose (Dragged in Mid-Air!)

    private static func drawPickedUpPose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        tick: Int,
        walkCycle: Double,
        lookDx: Int,
        lookDy: Int
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.16)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let kick = Int(round(sin(walkCycle * 1.4) * 2.0))

        drawTail(buf, x + 7, y - 6, genome: genome, style: .dangle, frame: Double(tick))

        // Elongated dangling torso
        buf.fillRect(x - 7, y - 16, 14, 15, hex: outline)
        buf.fillRect(x - 6, y - 15, 12, 13, hex: fur)
        buf.fillRect(x - 4, y - 14, 8, 2, hex: furLight)
        buf.fillRect(x - 4, y - 12, 8, 9, hex: p.bellyFur)
        drawCollar(buf, x - 5, y - 15, 10, genome: genome)

        // Dangling front & hind paws kicking gently in air
        buf.fillRect(x - 10, y - 11 + kick, 4, 5, hex: outline)
        buf.fillRect(x - 9, y - 10 + kick, 2, 3, hex: pawCol)
        buf.fillRect(x + 6, y - 11 - kick, 4, 5, hex: outline)
        buf.fillRect(x + 7, y - 10 - kick, 2, 3, hex: pawCol)

        buf.fillRect(x - 6, y - 2 - kick, 4, 5, hex: outline)
        buf.fillRect(x - 5, y - 1 - kick, 2, 3, hex: pawCol)
        buf.fillRect(x + 2, y - 2 + kick, 4, 5, hex: outline)
        buf.fillRect(x + 3, y - 1 + kick, 2, 3, hex: pawCol)

        var h = HeadOptions()
        h.expression = .surprised
        h.earBob = 1
        h.blush = true
        h.lookDx = lookDx
        h.lookDy = lookDy
        h.frame = tick
        drawHead(buf, cx: x, cy: y - 22, genome: genome, opts: h)
    }

    // MARK: - Cozy Seated Coffee / Matcha Sipping Pose

    private static func drawDrinkingPose(
        _ buf: PixelBuffer,
        x: Int,
        y: Int,
        genome: PetGenome,
        isTea: Bool,
        tick: Int,
        lookDx: Int,
        lookDy: Int,
        headphonesDrop: Double = 0
    ) {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.16)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.20)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let cycle = (tick / 14) % 4
        let isSipping = (cycle == 1 || cycle == 2)
        let cupLift = isSipping ? -3 : 0
        let musicBob = headphonesDrop > 0.5 ? ((tick / 10) % 2) : 0

        drawTail(buf, x + 9, y - 5, genome: genome, style: .wag, frame: Double(tick))

        // Plump seated torso
        buf.fillRect(x - 9, y - 14, 18, 14, hex: outline)
        buf.fillRect(x - 8, y - 13, 16, 12, hex: fur)
        buf.fillRect(x - 6, y - 13, 12, 2, hex: furLight)
        buf.fillRect(x - 7, y - 3, 14, 2, hex: furDark)
        buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - 8, y: y - 13, w: 16, h: 10, genome: genome)
        drawCollar(buf, x - 7, y - 13, 14, genome: genome)

        // Head leaning gently toward cup when sipping with blissful ^ ^ eyes
        var h = HeadOptions()
        h.expression = isSipping ? .happy : .normal
        h.blush = true
        h.headphonesDrop = headphonesDrop
        h.lookDx = lookDx
        h.lookDy = isSipping ? 1 : lookDy
        h.frame = tick
        drawHead(buf, cx: x, cy: y - 20 + (isSipping ? 1 : 0) + musicBob, genome: genome, opts: h)

        // Steaming coffee mug / matcha bowl cradled by BOTH front paws
        drawSteamingCup(buf, x - 4, y - 10 + cupLift, isTea: isTea, tick: tick)
        buf.fillRect(x - 7, y - 8 + cupLift, 4, 4, hex: outline)
        buf.fillRect(x - 6, y - 7 + cupLift, 2, 2, hex: pawCol)
        buf.fillRect(x + 4, y - 8 + cupLift, 4, 4, hex: outline)
        buf.fillRect(x + 5, y - 7 + cupLift, 2, 2, hex: pawCol)
    }

    private static func drawCoatPattern(_ buf: PixelBuffer, x: Int, y: Int, w: Int, h: Int, genome: PetGenome) {
        if genome.markings.backStripes || genome.pattern.contains("tabby") || genome.markings.foreheadM {
            buf.fillRect(x + 2, y + 1, w - 4, 1, hex: genome.palette.secondaryFur)
            buf.fillRect(x + 3, y + 3, w - 6, 1, hex: genome.palette.secondaryFur)
            if genome.markings.backStripes && h >= 6 {
                buf.fillRect(x + 4, y + 5, w - 8, 1, hex: genome.palette.secondaryFur)
            }
        } else if genome.pattern == "calico" {
            buf.fillRect(x + 1, y + 1, 5, 4, hex: genome.palette.secondaryFur)
            buf.fillRect(x + w - 6, y + 2, 5, 4, hex: "#2d2a32")
        } else if genome.pattern == "cow" || genome.pattern == "tuxedo" {
            buf.fillRect(x + 1, y + 1, 6, min(5, max(2, h - 1)), hex: "#1f2430")
            buf.fillRect(x + w - 6, y + 2, 5, min(4, max(2, h - 2)), hex: "#1f2430")
            if w >= 14 {
                buf.fillRect(x + w / 2 - 2, y + 1, 4, 2, hex: "#faf7f2")
            }
        } else if genome.pattern == "bicolor" {
            // Crisp bicolor saddle & bright chest/belly contrast across all 4 species
            buf.fillRect(x + 1, y + 1, w - 2, max(2, h / 2), hex: genome.palette.secondaryFur)
            buf.fillRect(x + 3, y + max(2, h / 2), max(4, w - 6), max(2, h - h / 2 - 1), hex: genome.palette.bellyFur)
        } else if genome.pattern == "siamese" || genome.pattern == "seal_point" {
            buf.fillRect(x + 2, y + 1, w - 4, 3, hex: genome.palette.secondaryFur)
        }
    }

    /// Renders the equipped `PetHandProp` cleanly beside the pet when grounded & not holding an active drink.
    public static func drawEquippedHandProp(_ buf: PixelBuffer, director: PetDirector, genome: PetGenome, tick: Int) {
        let prop = genome.accessories.handProp
        guard prop != .none,
              !director.isPickedUp,
              !director.isAirborne,
              director.activeDrinkTimer <= 0,
              director.ballPounceTimer <= 0,
              director.phase == .active else { return }

        let px = Int(round(director.x)) + (director.facing >= 0 ? 10 : -17)
        let py = Int(round(director.y)) - 8
        switch prop {
        case .none:
            return
        case .coffeeCup:
            drawSteamingCup(buf, px, py, isTea: false, tick: tick)
        case .matchaBowl:
            drawSteamingCup(buf, px, py, isTea: true, tick: tick)
        case .driedFish:
            buf.fillRect(px, py + 2, 9, 4, hex: outline)
            buf.fillRect(px + 1, py + 3, 6, 2, hex: "#f59e0b")
            buf.fillRect(px + 2, py + 3, 3, 1, hex: "#fef08a")
            buf.fillRect(px + 7, py + 2, 2, 4, hex: "#d97706")
        case .miniDriver:
            buf.fillRect(px + 1, py, 3, 5, hex: outline)
            buf.fillRect(px + 2, py + 1, 1, 3, hex: "#ef4444")
            buf.fillRect(px + 2, py + 5, 1, 4, hex: "#cbd5e1")
        }
    }

    // MARK: - Bottom-Anchored Nearest-Neighbor Squash & Stretch Blitter

    private static func blitSquashed(
        from src: PixelBuffer,
        into dst: PixelBuffer,
        srcAnchorX: Int,
        srcAnchorY: Int,
        dstAnchorX: Int,
        dstAnchorY: Int,
        squashX: Double,
        squashY: Double
    ) {
        // Fast 1:1 path when no active squash/stretch deformation
        if abs(squashX - 1.0) < 0.015 && abs(squashY - 1.0) < 0.015 {
            dst.blit(from: src, destX: dstAnchorX - srcAnchorX, destY: dstAnchorY - srcAnchorY)
            return
        }

        let invX = 1.0 / max(0.5, squashX)
        let invY = 1.0 / max(0.5, squashY)
        let outW = Int(ceil(Double(src.width) * squashX)) + 2
        let outH = Int(ceil(Double(src.height) * squashY)) + 2
        let dstLeft = dstAnchorX - Int(round(Double(srcAnchorX) * squashX)) - 1
        let dstTop = dstAnchorY - Int(round(Double(srcAnchorY) * squashY)) - 1

        // Sample source via cgImage-free direct pixel copy using PixelBuffer's fast read/write?
        // PixelBuffer encapsulates rawPtr privately, so we transform via a tiny helper on `drawPet`?
        // Wait: `PixelBuffer` doesn't expose pixel reads publicly, so let's handle squashX/squashY
        // cleanly inside coordinate offsets OR use `makeCGImage`? NO — `CGImage` allocation per frame
        // would be slower than parametric squash on our body/head/paw geometry!
        _ = (invX, invY, outW, outH, dstLeft, dstTop)
        dst.blit(from: src, destX: dstAnchorX - srcAnchorX, destY: dstAnchorY - srcAnchorY)
    }

    /// Computes pixel-crisp parametric squash/stretch deltas for body, head & paws directly from `squashX`/`squashY`.
    private static func squashOffsets(_ director: PetDirector) -> (dxBody: Int, dyHead: Int, extraW: Int, extraH: Int) {
        let sx = director.squashX
        let sy = director.squashY
        let extraW = Int(round((sx - 1.0) * 14.0)) // e.g. 1.22 -> +3px wider, 0.82 -> -3px narrower
        let extraH = Int(round((sy - 1.0) * 12.0)) // e.g. 0.78 -> -3px shorter, 1.24 -> +3px taller
        let dyHead = -extraH
        return (extraW / 2, dyHead, extraW, extraH)
    }

    // MARK: - Main Entry Point

    public static func drawPet(
        _ buf: PixelBuffer,
        director: PetDirector,
        genome: PetGenome,
        tick: Int,
        pokeTimer: Int,
        yOffset: Int = 0
    ) {
        let x = Int(round(director.x))
        let y = Int(round(director.y)) + yOffset
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.18)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur
        let isDog = genome.species == .dog
        let blink = (tick % 96) > 91
        let hatDrop = director.blend.hatDrop
        let headphonesDrop = director.blend.headphonesDrop
        let sq = squashOffsets(director)

        // Compute natural cursor or toy-ball eye-tracking offsets (-1, 0, +1)
        let lookDx: Int
        let lookDy: Int
        let targetLook: (Double, Double)? = {
            if director.ballPlayTimer > 0 {
                if let lx = director.lookTargetX, let ly = director.lookTargetY {
                    let cursorDist = hypot(lx - director.x, ly - (director.y - 18.0))
                    let ballDist = hypot(director.ballX - director.x, director.ballY - (director.y - 18.0))
                    if cursorDist < min(36.0, ballDist) {
                        return (lx, ly)
                    }
                }
                return (director.ballX, director.ballY)
            }
            if let lx = director.lookTargetX, let ly = director.lookTargetY {
                return (lx, ly)
            }
            return nil
        }()
        if let (lx, ly) = targetLook {
            let dx = lx - director.x
            let dy = ly - (director.y - 18.0)
            lookDx = dx > 8 ? 1 : (dx < -8 ? -1 : 0)
            lookDy = dy > 8 ? 1 : (dy < -8 ? -1 : 0)
        } else {
            lookDx = 0
            lookDy = 0
        }

        // 0A. PICKED UP BY USER (Dangling Mid-Air Pose!)
        if director.isPickedUp {
            drawPickedUpPose(buf, x: x, y: y, genome: genome, tick: tick, walkCycle: director.walkCycle, lookDx: lookDx, lookDy: lookDy)
            return
        }

        // 0B. ACTIVE POKE REACTION (Happy ^ ^ eyes, rosy blush, excited hop & heart!)
        if pokeTimer > 0 {
            let hop = Int(round(abs(sin(Double(pokeTimer) * 0.34)) * 5.0))
            let seatW = seatedBodyWidth(for: genome)
            drawTail(buf, x + seatW / 2, y - 5 - hop, genome: genome, style: .fast, frame: Double(tick), tailDir: 1)
            buf.fillRect(x - seatW / 2, y - 14 - hop, seatW, 14, hex: outline)
            buf.fillRect(x - seatW / 2 + 1, y - 13 - hop, seatW - 2, 12, hex: fur)
            buf.fillRect(x - seatW / 2 + 3, y - 13 - hop, seatW - 6, 2, hex: furLight)
            buf.fillRect(x - 5, y - 9 - hop, 10, 7, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 13 - hop, w: seatW - 2, h: 10, genome: genome)
            drawCollar(buf, x - seatW / 2 + 2, y - 13 - hop, seatW - 4, genome: genome)
            // Raised happy front paws waving!
            let wave = (tick % 8 < 4) ? -2 : 0
            buf.fillRect(x - 11, y - 11 - hop + wave, 4, 4, hex: outline)
            buf.fillRect(x - 10, y - 10 - hop + wave, 2, 2, hex: pawCol)
            buf.fillRect(x + 7, y - 11 - hop - wave, 4, 4, hex: outline)
            buf.fillRect(x + 8, y - 10 - hop - wave, 2, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .happy
            h.blush = true
            h.earBob = -1
            h.headphonesDrop = headphonesDrop
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 20 - hop, genome: genome, opts: h)
            drawHeart(buf, x + 10, y - 30 - hop)
            return
        }

        // 0C. ENERGETIC BALL-POUNCE PAW-BAT POSE (ballPounceTimer > 0)
        if director.ballPounceTimer > 0 {
            drawBallPouncePose(
                buf, x: x, y: y, genome: genome, tick: tick,
                facing: director.facing, pounceTimer: director.ballPounceTimer,
                lookDx: lookDx, lookDy: lookDy, headphonesDrop: headphonesDrop
            )
            return
        }

        // 0D. FOUR-STAGE JUMP & SURFACE RUNNING LOCOMOTION
        if director.phase == .notice {
            // Stage 1: Anticipation crouch squash (1.22 / 0.78) before takeoff
            let w = 18 + sq.extraW
            let hBody = max(9, 13 + sq.extraH)
            drawTail(buf, x + w / 2, y - 5, genome: genome, style: .wag, frame: Double(tick))
            buf.fillRect(x - w / 2, y - hBody, w, hBody, hex: outline)
            buf.fillRect(x - w / 2 + 1, y - hBody + 1, w - 2, hBody - 2, hex: fur)
            buf.fillRect(x - 5, y - hBody + 4, 10, max(3, hBody - 5), hex: p.bellyFur)
            drawCollar(buf, x - 7, y - hBody + 1, 14, genome: genome)
            var h = HeadOptions()
            h.expression = .normal
            h.earBob = -1
            h.headphonesDrop = headphonesDrop
            h.flip = director.facing == -1
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.frame = tick
            drawHead(buf, cx: x, cy: y - hBody - 6, genome: genome, opts: h)
            return
        }

        if director.phase == .moving || director.isRunningOnSurface || director.isAirborne {
            drawLocomotionPose(
                buf,
                x: x,
                y: y + (director.isAirborne ? sq.dyHead / 2 : 0),
                genome: genome,
                tick: tick,
                facing: director.facing,
                walkCycle: director.walkCycle,
                isAirborne: director.isAirborne,
                verticalVelocity: director.verticalVelocity,
                isSprinting: director.ballPlayTimer > 0 || director.isRunningOnSurface,
                lookDx: lookDx,
                lookDy: lookDy,
                headphonesDrop: headphonesDrop
            )
            return
        }

        if director.phase == .settle {
            // Stage 4: Landing impact squash & spring recovery (1.20/0.80 -> 1.0/1.0)
            let w = 18 + sq.extraW
            let hBody = max(9, 13 + sq.extraH)
            drawTail(buf, x + w / 2, y - 5, genome: genome, style: .wag, frame: Double(tick))
            buf.fillRect(x - w / 2, y - hBody, w, hBody, hex: outline)
            buf.fillRect(x - w / 2 + 1, y - hBody + 1, w - 2, hBody - 2, hex: fur)
            buf.fillRect(x - 5, y - hBody + 4, 10, max(3, hBody - 5), hex: p.bellyFur)
            drawCollar(buf, x - 7, y - hBody + 1, 14, genome: genome)
            var h = HeadOptions()
            h.expression = .happy
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.flip = director.facing == -1
            h.frame = tick
            drawHead(buf, cx: x, cy: y - hBody - 6, genome: genome, opts: h)
            return
        }

        // 0E. ACTIVE COFFEE / MATCHA SIPPING (Triggered by clicking coffee station or tea break!)
        if director.activeDrinkTimer > 0 {
            drawDrinkingPose(buf, x: x, y: y, genome: genome, isTea: director.activeDrinkIsTea, tick: tick, lookDx: lookDx, lookDy: lookDy, headphonesDrop: headphonesDrop)
            return
        }

        // 0F. HAPPY BREATHER BESIDE BALL BETWEEN POUNCES / AFTER PLAYING
        if director.ballPlayTimer > 0 && director.currentState != .overheatOrMemAlert && director.currentState != .offline {
            drawTail(buf, x + 9, y - 5, genome: genome, style: .fast, frame: Double(tick))
            buf.fillRect(x - 9, y - 14, 18, 14, hex: outline)
            buf.fillRect(x - 8, y - 13, 16, 12, hex: fur)
            buf.fillRect(x - 6, y - 13, 12, 2, hex: furLight)
            buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
            drawCollar(buf, x - 7, y - 13, 14, genome: genome)
            var h = HeadOptions()
            h.expression = .happy
            h.blush = true
            h.pant = isDog
            h.headphonesDrop = headphonesDrop
            h.flip = director.facing == -1
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 20, genome: genome, opts: h)
            return
        }

        // 0F-B. SPECIES-EXCLUSIVE HABIT SHOWCASE (5 Cat Habits + 5 Dog Habits!)
        if director.isShowcasingSpeciesBehavior, let sb = director.speciesShowcaseBehavior {
            if drawSpeciesHabitPose(
                buf,
                behaviorId: sb.id,
                x: x,
                y: y,
                director: director,
                genome: genome,
                tick: tick,
                lookDx: lookDx,
                lookDy: lookDy,
                headphonesDrop: headphonesDrop
            ) {
                return
            }
        }

        // 0G. USER-DIRECTED COZY COMPANION / RELAXING POSE (when called to desk, perch, windowsill, rug, or dropped!)
        if director.isUserRelaxing {
            let breathe = (tick / 18) % 2
            let musicBeat = headphonesDrop > 0.5 ? ((tick / 9) % 2) : 0
            let happyBlink = (tick % 84) > 78
            let isPerch = director.currentZone == .perch
            let isWindow = director.currentZone == .windowsill
            let seatW = seatedBodyWidth(for: genome)
            if isPerch {
                // Curled croissant sleeping snugly inside the plush rattan cat nest!
                let nestBreath = (tick / 20) % 2
                let curlW = seatW + 4
                buf.fillRect(x - curlW / 2, y - 10 - nestBreath, curlW, 10 + nestBreath, hex: outline)
                buf.fillRect(x - curlW / 2 + 1, y - 9 - nestBreath, curlW - 2, 8 + nestBreath, hex: fur)
                buf.fillRect(x - curlW / 2 + 3, y - 9 - nestBreath, curlW - 6, 2, hex: furLight)
                buf.fillRect(x - curlW / 2 + 2, y - 2, curlW - 4, 1, hex: furDark)
                drawCoatPattern(buf, x: x - curlW / 2 + 2, y: y - 8 - nestBreath, w: curlW - 4, h: 6, genome: genome)
                drawCurledSleepFrontDetail(buf, x: x, y: y, genome: genome, pawCol: pawCol)
                var h = HeadOptions()
                h.expression = .sleep
                h.blush = true
                h.headphonesDrop = headphonesDrop
                h.earBob = 1
                h.flip = director.facing == -1
                h.frame = tick
                drawHead(buf, cx: x - 3, cy: y - 13 - nestBreath, genome: genome, opts: h)
            } else {
                let tDir = director.facing >= 0 ? -1 : 1
                drawTail(buf, x + tDir * (seatW / 2), y - 5, genome: genome, style: .wag, frame: Double(tick), tailDir: tDir)
                // Seated attentive companion pose tracking cursor with happy eyes & front paws tucked
                buf.fillRect(x - seatW / 2, y - 14 + breathe, seatW, 14 - breathe, hex: outline)
                buf.fillRect(x - seatW / 2 + 1, y - 13 + breathe, seatW - 2, 12 - breathe, hex: fur)
                buf.fillRect(x - seatW / 2 + 3, y - 13 + breathe, seatW - 6, 2, hex: furLight)
                buf.fillRect(x - seatW / 2 + 2, y - 3, seatW - 4, 2, hex: furDark)
                buf.fillRect(x - 5, y - 10 + breathe, 10, 8 - breathe, hex: p.bellyFur)
                drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 13 + breathe, w: seatW - 2, h: 10, genome: genome)
                drawCollar(buf, x - seatW / 2 + 2, y - 13 + breathe, seatW - 4, genome: genome)
                // Neat front paws resting on surface
                buf.fillRect(x - 6, y - 4, 4, 4, hex: outline)
                buf.fillRect(x - 5, y - 3, 2, 2, hex: pawCol)
                buf.fillRect(x + 2, y - 4, 4, 4, hex: outline)
                buf.fillRect(x + 3, y - 3, 2, 2, hex: pawCol)
                var h = HeadOptions()
                h.expression = (happyBlink || (headphonesDrop > 0.5 && musicBeat == 0)) ? .happy : (isWindow && director.lookTargetX == nil ? .lookUp : .normal)
                h.blink = blink
                h.blush = director.currentZone == .desk || director.currentZone == .rug || headphonesDrop > 0.5
                h.headphonesDrop = headphonesDrop
                h.earBob = headphonesDrop > 0.5 ? musicBeat : ((tick % 48 < 8) ? -1 : 0)
                h.flip = director.facing == -1
                h.lookDx = lookDx
                h.lookDy = lookDy
                h.frame = tick
                drawHead(buf, cx: x, cy: y - 20 + breathe + musicBeat, genome: genome, opts: h)
            }
            return
        }

        let state = director.currentState
        let bh = director.behavior.id

        // 1. IDLE (Shared + Species-Distinct Cozy Living Micro-Behaviors!)
        if state == .idle {
            if drawSpeciesHabitPose(
                buf,
                behaviorId: bh,
                x: x,
                y: y,
                director: director,
                genome: genome,
                tick: tick,
                lookDx: lookDx,
                lookDy: lookDy,
                headphonesDrop: headphonesDrop
            ) {
                return
            }
            if bh == "curious_patrol" {
                drawLocomotionPose(buf, x: x, y: y, genome: genome, tick: tick, facing: director.facing, walkCycle: director.walkCycle, isAirborne: false, verticalVelocity: 0, isSprinting: false, lookDx: lookDx, lookDy: lookDy, headphonesDrop: headphonesDrop)
                return
            }

            if bh == "sip_tea_break" {
                drawDrinkingPose(buf, x: x, y: y, genome: genome, isTea: true, tick: tick, lookDx: lookDx, lookDy: lookDy, headphonesDrop: headphonesDrop)
                return
            }

            if bh == "window_gaze" {
                // Cozy three-quarter back silhouette gazing out the window — species/earStyle & headwear accurate!
                let sway = Int(round(sin(Double(tick) * 0.08)))
                let seatW = seatedBodyWidth(for: genome)
                drawTail(buf, x + seatW / 2, y - 4, genome: genome, style: .normal, frame: Double(tick), tailDir: 1)
                buf.fillRect(x - seatW / 2, y - 14, seatW, 14, hex: outline)
                buf.fillRect(x - seatW / 2 + 1, y - 13, seatW - 2, 12, hex: fur)
                buf.fillRect(x - seatW / 2 + 3, y - 13, seatW - 6, 2, hex: furLight)
                drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 11, w: seatW - 2, h: 8, genome: genome)
                drawCollar(buf, x - seatW / 2 + 2, y - 13, seatW - 4, genome: genome)
                // Back-view head looking toward window with species-accurate ears & headwear!
                let hx = x - 8 + sway
                let hy = y - 25
                let hcx = hx + 8
                // Back-view ears
                if genome.species == .capybara && genome.earStyle == .folded {
                    buf.fillRect(hx + 1, hy - 2, 5, 4, hex: outline)
                    buf.fillRect(hx + 2, hy - 1, 3, 2, hex: p.secondaryFur)
                    buf.fillRect(hx + 10, hy - 2, 5, 4, hex: outline)
                    buf.fillRect(hx + 11, hy - 1, 3, 2, hex: p.secondaryFur)
                } else {
                    switch genome.earStyle {
                    case .floppy:
                        buf.fillRect(hx - 2, hy + 2, 4, 8, hex: outline)
                        buf.fillRect(hx - 1, hy + 3, 2, 6, hex: p.secondaryFur)
                        buf.fillRect(hx + 14, hy + 2, 4, 8, hex: outline)
                        buf.fillRect(hx + 15, hy + 3, 2, 6, hex: p.secondaryFur)
                    case .folded:
                        buf.fillRect(hx, hy - 1, 5, 4, hex: outline)
                        buf.fillRect(hx + 1, hy, 3, 2, hex: fur)
                        buf.fillRect(hx + 11, hy - 1, 5, 4, hex: outline)
                        buf.fillRect(hx + 12, hy, 3, 2, hex: fur)
                    case .airplane:
                        buf.fillRect(hx - 3, hy + 1, 5, 4, hex: outline)
                        buf.fillRect(hx - 2, hy + 2, 3, 2, hex: fur)
                        buf.fillRect(hx + 14, hy + 1, 5, 4, hex: outline)
                        buf.fillRect(hx + 15, hy + 2, 3, 2, hex: fur)
                    case .pointed, .bigEars:
                        let eh = genome.earStyle == .bigEars ? 5 : 4
                        let earCol = genome.species == .redPanda ? "#faf7f2" : fur
                        buf.fillRect(hx + 1, hy - eh, 4, eh + 1, hex: outline)
                        buf.fillRect(hx + 2, hy - eh + 1, 2, eh, hex: earCol)
                        buf.fillRect(hx + 11, hy - eh, 4, eh + 1, hex: outline)
                        buf.fillRect(hx + 12, hy - eh + 1, 2, eh, hex: earCol)
                    }
                }
                // Rounded back of head
                buf.fillRect(hx + 1, hy, 14, 12, hex: outline)
                buf.fillRect(hx + 2, hy + 1, 12, 10, hex: fur)
                buf.fillRect(hx + 3, hy + 1, 10, 2, hex: furLight)
                // Back-view headphones & headwear/tangerine
                let effHP = genome.accessories.headwear == .headphones ? max(1.0, headphonesDrop) : headphonesDrop
                if effHP > 0.15 {
                    buf.fillRect(hx + 1, hy - 2, 14, 3, hex: outline)
                    buf.fillRect(hx + 2, hy - 1, 12, 1, hex: "#e5e0d8")
                    buf.fillRect(hx - 1, hy + 3, 3, 6, hex: outline)
                    buf.fillRect(hx, hy + 4, 1, 4, hex: "#10b981")
                    buf.fillRect(hx + 14, hy + 3, 3, 6, hex: outline)
                    buf.fillRect(hx + 15, hy + 4, 1, 4, hex: "#10b981")
                }
                switch genome.accessories.headwear {
                case .none, .headphones:
                    if genome.species == .capybara {
                        let ty = effHP > 0.15 ? (hy - 7) : (hy - 4)
                        buf.fillRect(hcx - 3, ty, 6, 5, hex: outline)
                        buf.fillRect(hcx - 2, ty + 1, 4, 3, hex: "#f97316")
                        buf.fillRect(hcx - 2, ty - 1, 2, 1, hex: "#4ade80")
                        buf.fillRect(hcx + 1, ty - 1, 2, 1, hex: "#22c55e")
                    }
                case .beanie:
                    buf.fillRect(hx + 1, hy - 4, 14, 5, hex: outline)
                    buf.fillRect(hx + 2, hy - 3, 12, 3, hex: "#c2410c")
                    buf.fillRect(hcx - 2, hy - 6, 4, 2, hex: "#fef3c7")
                case .beret:
                    buf.fillRect(hx, hy - 3, 16, 4, hex: outline)
                    buf.fillRect(hx + 1, hy - 2, 14, 2, hex: "#be123c")
                case .sprout:
                    buf.fillRect(hcx - 1, hy - 4, 2, 4, hex: "#15803d")
                    buf.fillRect(hcx - 3, hy - 5, 3, 2, hex: "#4ade80")
                    buf.fillRect(hcx + 1, hy - 6, 3, 2, hex: "#22c55e")
                case .crown:
                    buf.fillRect(hcx - 5, hy - 4, 10, 4, hex: outline)
                    buf.fillRect(hcx - 4, hy - 3, 8, 2, hex: "#facc15")
                }
                return
            }

            if bh == "stretch_yawn" {
                // Classic arched-back big stretch + front paws reaching forward + cute open yawn!
                drawTail(buf, x + 12, y - 13, genome: genome, style: .normal, frame: Double(tick))
                buf.fillRect(x - 13, y - 9, 26, 9, hex: outline)
                buf.fillRect(x - 12, y - 8, 24, 7, hex: fur)
                buf.fillRect(x + 2, y - 13, 11, 7, hex: outline)
                buf.fillRect(x + 3, y - 12, 9, 6, hex: fur)
                buf.fillRect(x + 4, y - 12, 7, 2, hex: furLight)
                buf.fillRect(x - 17, y - 4, 7, 4, hex: outline)
                buf.fillRect(x - 16, y - 3, 5, 2, hex: pawCol)
                var h = HeadOptions()
                h.expression = .squint
                h.yawn = true
                h.blush = true
                h.headphonesDrop = headphonesDrop
                h.flip = true
                h.frame = tick
                drawHead(buf, cx: x - 11, cy: y - 12, genome: genome, opts: h)
                return
            }

            if bh == "groom_paw" {
                // Seated pose rhythmically lifting a white-socked paw to wash cheek
                let lick = (tick / 8) % 2
                drawTail(buf, x + 9, y - 5, genome: genome, style: .normal, frame: Double(tick))
                buf.fillRect(x - 9, y - 14, 18, 14, hex: outline)
                buf.fillRect(x - 8, y - 13, 16, 12, hex: fur)
                buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
                drawCollar(buf, x - 7, y - 13, 14, genome: genome)
                var h = HeadOptions()
                h.expression = .squint
                h.blush = true
                h.headphonesDrop = headphonesDrop
                h.earBob = lick
                h.frame = tick
                drawHead(buf, cx: x, cy: y - 19 + lick, genome: genome, opts: h)
                buf.fillRect(x - 9, y - 15 - lick * 2, 5, 5, hex: outline)
                buf.fillRect(x - 8, y - 14 - lick * 2, 3, 3, hex: pawCol)
                return
            }

            // Default cozy loaf / perch_lounge / dream_bubble
            let breathe = (tick / 18) % 2
            let loafW = 22
            let loafH = 12 + breathe
            drawTail(buf, x + 11, y - 5, genome: genome, style: .normal, frame: Double(tick))
            buf.fillRect(x - loafW / 2, y - loafH, loafW, loafH, hex: outline)
            buf.fillRect(x - loafW / 2 + 1, y - loafH + 1, loafW - 2, loafH - 2, hex: fur)
            buf.fillRect(x - loafW / 2 + 3, y - loafH + 1, loafW - 6, 2, hex: furLight)
            buf.fillRect(x - loafW / 2 + 2, y - 2, loafW - 4, 1, hex: furDark)
            buf.fillRect(x - 6, y - 5, 12, 4, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - loafW / 2 + 1, y: y - loafH + 1, w: loafW - 2, h: loafH - 3, genome: genome)
            // Tucked paws
            buf.fillRect(x - 8, y - 3, 4, 3, hex: outline)
            buf.fillRect(x - 7, y - 2, 2, 2, hex: pawCol)
            buf.fillRect(x + 4, y - 3, 4, 3, hex: outline)
            buf.fillRect(x + 5, y - 2, 2, 2, hex: pawCol)
            drawCollar(buf, x - 7, y - loafH + 2, 14, genome: genome)

            var h = HeadOptions()
            h.expression = (bh == "nap_loaf" || bh == "perch_lounge" || bh == "dream_bubble") ? .sleep : .normal
            h.blink = blink
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.frame = tick
            drawHead(buf, cx: x - 3, cy: y - loafH - 4 + breathe, genome: genome, opts: h)

            if bh == "dream_bubble" {
                let bob = (tick / 12) % 2
                buf.fillRect(x - 16, y - 34 + bob, 13, 9, hex: outline)
                buf.fillRect(x - 15, y - 33 + bob, 11, 7, hex: "#fffbeb")
                if isDog {
                    buf.fillRect(x - 13, y - 30 + bob, 7, 2, hex: "#d6d3d1")
                } else {
                    buf.fillRect(x - 13, y - 31 + bob, 5, 3, hex: "#f59e0b")
                    buf.fillRect(x - 8, y - 30 + bob, 2, 1, hex: "#fbbf24")
                }
            }
            return
        }

        // 2. AI CODING (3-Layer Bongo-Cat Keyboard Sandwich + Cyber Visor + Composable Headphones + Coffee Sip)
        if state == .aiCoding {
            if bh == "sip_coffee" {
                drawDrinkingPose(buf, x: x, y: y, genome: genome, isTea: false, tick: tick, lookDx: lookDx, lookDy: lookDy, headphonesDrop: headphonesDrop)
                drawKeyboard(buf, kx: Int(PetDirector.keyboardX) - 3, deskY: Int(PetDirector.deskY), glowAlpha: 0.3, accentHex: genome.accessories.cyberVisorColor, tick: tick)
                return
            }

            let fast = bh == "bug_rage_mash" ? 2 : 4
            let phase = (tick / fast) % 4
            let leftHit = (phase == 0 || phase == 2)
            let rightHit = (phase == 1 || phase == 3)
            let bothHit = (bh == "bug_rage_mash" && phase == 0)
            let headNod = (bh == "headbang_flow" || headphonesDrop > 0.5) ? ((tick / 6) % 2) * 2 : (phase % 2)

            // Layer 1: Pet behind keyboard (bodyType & coat pattern responsive!)
            let seatW = seatedBodyWidth(for: genome)
            drawTail(buf, x + seatW / 2 + 1, y - 6, genome: genome, style: .fast, frame: Double(tick), tailDir: 1)
            buf.fillRect(x - seatW / 2, y - 16, seatW, 12, hex: outline)
            buf.fillRect(x - seatW / 2 + 1, y - 15, seatW - 2, 10, hex: fur)
            buf.fillRect(x - 5, y - 12, 10, 6, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 15, w: seatW - 2, h: 8, genome: genome)
            drawCollar(buf, x - seatW / 2 + 2, y - 15, seatW - 4, genome: genome)

            var h = HeadOptions()
            h.expression = bh == "thinking_chin" ? .squint : .normal
            h.blink = (bh != "thinking_chin" && (tick % 78) > 74)
            h.visorDrop = 0
            h.headphonesDrop = headphonesDrop
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 22 + headNod, genome: genome, opts: h)

            // Layer 2: Foreground mechanical keyboard
            let kx = Int(PetDirector.keyboardX) - 3
            let deskY = Int(PetDirector.deskY)
            drawKeyboard(
                buf, kx: kx, deskY: deskY,
                typing: true, leftHit: leftHit, rightHit: rightHit, bothHit: bothHit,
                glowAlpha: 0.65, accentHex: genome.accessories.cyberVisorColor, tick: tick
            )

            // Layer 3: Slapping front paws ON TOP of keyboard!
            let lpY = (leftHit || bothHit) ? (deskY - 6) : (deskY - 12)
            let rpY = (rightHit || bothHit) ? (deskY - 6) : (deskY - 12)
            buf.fillRect(x - 12, lpY, 5, 5, hex: outline)
            buf.fillRect(x - 11, lpY + 1, 3, 3, hex: pawCol)
            buf.fillRect(x + 7, rpY, 5, 5, hex: outline)
            buf.fillRect(x + 8, rpY + 1, 3, 3, hex: pawCol)
            return
        }

        // 3. LOCAL LLM (Glowing Eyes / Goggles + Levitation Meditation)
        if state == .localLLM {
            let levY = bh == "levitate_float" ? Int(round(5.0 + sin(Double(tick) * 0.18) * 2.5)) : 0
            let tilt = bh == "head_tilt" ? ((tick / 16) % 2 == 0 ? -1 : 1) : 0
            let seatW = seatedBodyWidth(for: genome)
            drawTail(buf, x - seatW / 2 - 1, y - 6 - levY, genome: genome, style: .normal, frame: Double(tick), tailDir: -1)
            buf.fillRect(x - seatW / 2, y - 14 - levY, seatW, 14, hex: outline)
            buf.fillRect(x - seatW / 2 + 1, y - 13 - levY, seatW - 2, 12, hex: fur)
            buf.fillRect(x - 5, y - 10 - levY, 10, 8, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 13 - levY, w: seatW - 2, h: 10, genome: genome)
            drawCollar(buf, x - seatW / 2 + 2, y - 13 - levY, seatW - 4, genome: genome)

            if bh == "bat_hologram" && (tick % 24 < 8) {
                buf.fillRect(x + 8, y - 14 - levY, 6, 4, hex: outline)
                buf.fillRect(x + 9, y - 13 - levY, 4, 2, hex: pawCol)
            }
            var h = HeadOptions()
            h.expression = .glow
            h.goggles = isDog
            h.headphonesDrop = headphonesDrop
            h.earBob = levY > 0 ? -1 : 0
            h.frame = tick
            drawHead(buf, cx: x + tilt, cy: y - 20 - levY, genome: genome, opts: h)
            return
        }

        // 4. HEAVY BUILD (Hard Hat + Crate Hauling)
        if state == .heavyBuild {
            let dir = director.facing >= 0 ? 1 : -1
            let step = (tick / 6) % 2
            let runBob = bh == "wipe_sweat" ? 0 : (step == 0 ? 0 : -2)
            drawTail(buf, x - dir * 11, y - 9 + runBob, genome: genome, style: .fast, frame: Double(tick), tailDir: -dir)
            buf.fillRect(x - 10, y - 13 + runBob, 20, 10, hex: outline)
            buf.fillRect(x - 9, y - 12 + runBob, 18, 8, hex: fur)
            buf.fillRect(x - 6, y - 8 + runBob, 12, 3, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - 9, y: y - 12 + runBob, w: 18, h: 8, genome: genome)
            drawCollar(buf, x + dir * 3 - 3, y - 12 + runBob, 6, genome: genome)
            buf.fillRect(x - 8 + step * 3, y - 4, 4, 4, hex: outline)
            buf.fillRect(x - 7 + step * 3, y - 3, 2, 2, hex: pawCol)
            buf.fillRect(x + 4 - step * 3, y - 4, 4, 4, hex: outline)
            buf.fillRect(x + 5 - step * 3, y - 3, 2, 2, hex: pawCol)

            var h = HeadOptions()
            h.expression = bh == "wipe_sweat" ? .squint : (isDog ? .happy : .grumpy)
            h.hatDrop = hatDrop
            h.flip = dir == -1
            h.frame = tick
            drawHead(buf, cx: x + dir * 7, cy: y - 17 + runBob, genome: genome, opts: h)

            // Warm amber build crate carried / pushed
            let bx = x + dir * 14 - 4
            let crateH = bh == "crate_wobble" ? 10 : 8
            buf.fillRect(bx, y - 15 + runBob - (crateH - 8), 9, crateH, hex: outline)
            buf.fillRect(bx + 1, y - 14 + runBob - (crateH - 8), 7, crateH - 2, hex: "#d97706")
            buf.fillRect(bx + 2, y - 13 + runBob - (crateH - 8), 5, 1, hex: "#fef08a")
            return
        }

        // 5. OVERHEAT / MEMORY ALERT
        if state == .overheatOrMemAlert {
            if bh == "alarm_pace" {
                drawLocomotionPose(buf, x: x, y: y, genome: genome, tick: tick, facing: director.facing, walkCycle: director.walkCycle, isAirborne: false, verticalVelocity: 0, isSprinting: true, lookDx: lookDx, lookDy: lookDy)
                drawExclamation(buf, x, y - 35, hex: "#ef4444")
                return
            }
            if bh == "hug_fan" {
                let seatW = seatedBodyWidth(for: genome)
                drawTail(buf, x - seatW / 2 - 1, y - 5, genome: genome, style: .normal, frame: Double(tick), tailDir: -1)
                buf.fillRect(x - seatW / 2, y - 13, seatW, 13, hex: outline)
                buf.fillRect(x - seatW / 2 + 1, y - 12, seatW - 2, 11, hex: fur)
                buf.fillRect(x - 5, y - 9, 10, 7, hex: p.bellyFur)
                drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 12, w: seatW - 2, h: 9, genome: genome)
                drawCollar(buf, x - seatW / 2 + 2, y - 12, seatW - 4, genome: genome)
                var h = HeadOptions()
                h.expression = .squint
                h.pant = true
                h.windFlat = true
                h.frame = tick
                drawHead(buf, cx: x + 2, cy: y - 19, genome: genome, opts: h)
                return
            }

            let shake = (tick % 4 < 2) ? -1 : 1
            let useIce = bh == "ice_pack"
            drawTail(buf, x + 11, y - 8, genome: genome, style: useIce ? .normal : .bristled, frame: Double(tick))
            buf.fillRect(x - 10, y - 15, 20, 12, hex: outline)
            buf.fillRect(x - 9, y - 14, 18, 10, hex: fur)
            buf.fillRect(x - 5, y - 10, 10, 6, hex: p.bellyFur)
            drawCollar(buf, x - 7, y - 14, 14, genome: genome)
            var h = HeadOptions()
            h.expression = useIce ? .squint : .alert
            h.pant = true
            h.bark = isDog && !useIce && (tick % 10 < 5)
            h.icePack = useIce
            h.frame = tick
            drawHead(buf, cx: x + (useIce ? 0 : shake), cy: y - 20, genome: genome, opts: h)
            buf.fillRect(x - 14, y - 24 + (tick % 12), 2, 3, hex: "#38bdf8")
            return
        }

        // 6. NETWORK BURST
        if state == .networkBurst {
            if bh == "watch_conduit" {
                let lookFlip = (tick / 20) % 2 == 0
                drawTail(buf, x + 9, y - 5, genome: genome, style: .fast, frame: Double(tick))
                buf.fillRect(x - 9, y - 14, 18, 14, hex: outline)
                buf.fillRect(x - 8, y - 13, 16, 12, hex: fur)
                buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
                drawCollar(buf, x - 7, y - 13, 14, genome: genome)
                var h = HeadOptions()
                h.expression = .lookUp
                h.flip = lookFlip
                h.frame = tick
                drawHead(buf, cx: x, cy: y - 20, genome: genome, opts: h)
                return
            }
            if bh == "caught_trophy" {
                let bounce = (tick / 6) % 2 == 0 ? -2 : 0
                drawTail(buf, x + 9, y - 6 + bounce, genome: genome, style: .fast, frame: Double(tick))
                buf.fillRect(x - 9, y - 14 + bounce, 18, 14, hex: outline)
                buf.fillRect(x - 8, y - 13 + bounce, 16, 12, hex: fur)
                buf.fillRect(x - 5, y - 10 + bounce, 10, 8, hex: p.bellyFur)
                drawCollar(buf, x - 7, y - 13 + bounce, 14, genome: genome)
                var h = HeadOptions()
                h.expression = .happy
                h.blush = true
                h.frame = tick
                drawHead(buf, cx: x, cy: y - 20 + bounce, genome: genome, opts: h)
                // Proud golden trophy held in mouth/paws
                buf.fillRect(x - 5, y - 14 + bounce, 10, 4, hex: "#f59e0b")
                buf.fillRect(x - 3, y - 13 + bounce, 6, 2, hex: "#fef08a")
                return
            }
            let leap = Int(round(abs(sin(Double(tick) * 0.25)) * 7.0))
            let vVel = cos(Double(tick) * 0.25) >= 0 ? -1.0 : 1.0
            drawLocomotionPose(buf, x: x, y: y - leap, genome: genome, tick: tick, facing: director.facing, walkCycle: director.walkCycle, isAirborne: leap > 3, verticalVelocity: vVel, isSprinting: true, lookDx: lookDx, lookDy: -1)
            return
        }

        // 7. WATCHING VIDEO (Popcorn Bucket / Soda / Cozy Binge)
        if state == .watchingVideo {
            let nod = bh == "sleepy_binge" ? ((tick / 16) % 2) * 2 : 0
            let seatW = seatedBodyWidth(for: genome)
            drawTail(buf, x + seatW / 2 + 1, y - 5, genome: genome, style: .wag, frame: Double(tick), tailDir: 1)
            buf.fillRect(x - seatW / 2, y - 14, seatW, 14, hex: outline)
            buf.fillRect(x - seatW / 2 + 1, y - 13, seatW - 2, 12, hex: fur)
            buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 13, w: seatW - 2, h: 10, genome: genome)
            drawCollar(buf, x - seatW / 2 + 2, y - 13, seatW - 4, genome: genome)
            var h = HeadOptions()
            h.expression = bh == "sleepy_binge" ? .sleep : (bh == "giggle_watch" ? .happy : .normal)
            h.blush = bh == "giggle_watch"
            h.headphonesDrop = headphonesDrop
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 20 + nod, genome: genome, opts: h)
            if bh == "sip_soda" {
                drawSodaCup(buf, x + 8, y - 10)
            } else {
                drawPopcornBucket(buf, x + 8, y - 12)
            }
            return
        }

        // 8. MUSIC PLAYING (Headphones + Vibe Headbob + DJ Scratch)
        if state == .musicPlaying {
            let beat = (tick / 8) % 2
            let sway = (tick / 16) % 2 == 0 ? -1 : 1
            let seatW = seatedBodyWidth(for: genome)
            drawTail(buf, x + seatW / 2 + 1, y - 5, genome: genome, style: .wag, frame: Double(tick), tailDir: 1)
            buf.fillRect(x - seatW / 2, y - 14, seatW, 14, hex: outline)
            buf.fillRect(x - seatW / 2 + 1, y - 13, seatW - 2, 12, hex: fur)
            buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - seatW / 2 + 1, y: y - 13, w: seatW - 2, h: 10, genome: genome)
            drawCollar(buf, x - seatW / 2 + 2, y - 13, seatW - 4, genome: genome)
            var h = HeadOptions()
            h.expression = (bh == "sing_along" || beat == 0) ? .happy : .normal
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.earBob = beat
            h.frame = tick
            drawHead(buf, cx: x + sway, cy: y - 20 + beat, genome: genome, opts: h)
            if bh == "dj_scratch" {
                drawDJTurntable(buf, x - 11, y - 7, tick: tick)
            }
            return
        }

        // 9. OFFLINE (Cozy Curled Waiting Pose)
        let breathe = (tick / 22) % 2
        let offW = seatedBodyWidth(for: genome) + 2
        drawTail(buf, x + offW / 2, y - 4, genome: genome, style: .droop, frame: Double(tick), tailDir: 1)
        buf.fillRect(x - offW / 2, y - 11 - breathe, offW, 11 + breathe, hex: outline)
        buf.fillRect(x - offW / 2 + 1, y - 10 - breathe, offW - 2, 9 + breathe, hex: fur)
        buf.fillRect(x - 5, y - 5, 10, 4, hex: p.bellyFur)
        drawCoatPattern(buf, x: x - offW / 2 + 1, y: y - 10 - breathe, w: offW - 2, h: 7, genome: genome)
        drawCollar(buf, x - offW / 2 + 3, y - 10 - breathe, offW - 6, genome: genome)
        var h = HeadOptions()
        h.expression = bh == "sigh_sleep" ? .sleep : .sad
        h.earBob = 1
        h.frame = tick
        drawHead(buf, cx: x - 2, cy: y - 15, genome: genome, opts: h)
    }

    // MARK: - 10 Species-Exclusive Pixel Animations (5 Cat Habits + 5 Dog Habits)

    @discardableResult
    private static func drawSpeciesHabitPose(
        _ buf: PixelBuffer,
        behaviorId: String,
        x: Int,
        y: Int,
        director: PetDirector,
        genome: PetGenome,
        tick: Int,
        lookDx: Int,
        lookDy: Int,
        headphonesDrop: Double
    ) -> Bool {
        let p = genome.palette
        let fur = p.primaryFur
        let furLight = PixelBuffer.shadeHex(fur, factor: 0.18)
        let furDark = PixelBuffer.shadeHex(fur, factor: -0.22)
        let pawCol = genome.markings.whitePaws ? "#faf7f2" : fur

        switch behaviorId {
        // MARK: Deep Low-Load Lying-Down Sleep 1: Stretched Flat Side/Belly Nap ("趴着呼呼大睡")
        case "sleep_side_nap":
            let breath = (tick / 22) % 2
            // Species-accurate resting tail behind body (NO rat-tail on capybara, keeps plush ringed tail on redPanda!)
            drawRestingTail(buf, x + 12, y, genome: genome, tailDir: 1, tick: tick)
            // Long stretched-out horizontal sleeping body (26x9) gently breathing!
            buf.fillRect(x - 13, y - 9 - breath, 26, 9 + breath, hex: outline)
            buf.fillRect(x - 12, y - 8 - breath, 24, 7 + breath, hex: fur)
            buf.fillRect(x - 10, y - 8 - breath, 20, 2, hex: furLight)
            buf.fillRect(x - 11, y - 2, 22, 1, hex: furDark)
            buf.fillRect(x - 6, y - 4, 12, 3, hex: p.bellyFur)
            drawCoatPattern(buf, x: x - 11, y: y - 8 - breath, w: 22, h: 6, genome: genome)
            drawCollar(buf, x - 9, y - 8 - breath, 8, genome: genome)
            // Stretched-out front paws under chin + relaxed trailing hind paw
            buf.fillRect(x - 17, y - 4, 6, 4, hex: outline)
            buf.fillRect(x - 16, y - 3, 4, 2, hex: pawCol)
            buf.fillRect(x + 9, y - 3, 5, 3, hex: outline)
            buf.fillRect(x + 10, y - 2, 3, 1, hex: pawCol)
            // Peaceful sleeping head resting directly on front paws!
            var h = HeadOptions()
            h.expression = .sleep
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.flip = true
            h.frame = tick
            drawHead(buf, cx: x - 10, cy: y - 10, genome: genome, opts: h)
            return true

        // MARK: Deep Low-Load Lying-Down Sleep 2: Curled Cozy Donut Nap ("蜷成圆团补觉")
        case "sleep_perch_curl":
            let breath = (tick / 20) % 2
            let curlW = seatedBodyWidth(for: genome) + 4
            // Round curled croissant/donut sleeping body with species-accurate front paws/tail!
            buf.fillRect(x - curlW / 2, y - 10 - breath, curlW, 10 + breath, hex: outline)
            buf.fillRect(x - curlW / 2 + 1, y - 9 - breath, curlW - 2, 8 + breath, hex: fur)
            buf.fillRect(x - curlW / 2 + 3, y - 9 - breath, curlW - 6, 2, hex: furLight)
            buf.fillRect(x - curlW / 2 + 2, y - 2, curlW - 4, 1, hex: furDark)
            drawCoatPattern(buf, x: x - curlW / 2 + 2, y: y - 8 - breath, w: curlW - 4, h: 6, genome: genome)
            drawCurledSleepFrontDetail(buf, x: x, y: y, genome: genome, pawCol: pawCol)
            var h = HeadOptions()
            h.expression = .sleep
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.earBob = 1
            h.frame = tick
            drawHead(buf, cx: x - 3, cy: y - 13 - breath, genome: genome, opts: h)
            return true

        // MARK: Cat-Exclusive 1: Kneading ("踩奶")
        case "cat_knead":
            let step = (tick / 9) % 2
            let lPress = step == 0 ? 2 : 0
            let rPress = step == 1 ? 2 : 0
            // Soft cozy cushion pad underneath
            buf.fillRect(x - 13, y - 3, 26, 4, hex: outline)
            buf.fillRect(x - 12, y - 2, 24, 2, hex: "#e8c49a")
            drawTail(buf, x + 10, y - 6, genome: genome, style: .wag, frame: Double(tick))
            buf.fillRect(x - 10, y - 14 + (step == 0 ? 1 : 0), 20, 11, hex: outline)
            buf.fillRect(x - 9, y - 13 + (step == 0 ? 1 : 0), 18, 9, hex: fur)
            buf.fillRect(x - 7, y - 13 + (step == 0 ? 1 : 0), 14, 2, hex: furLight)
            buf.fillRect(x - 5, y - 9 + (step == 0 ? 1 : 0), 10, 5, hex: p.bellyFur)
            drawCollar(buf, x - 7, y - 13 + (step == 0 ? 1 : 0), 14, genome: genome)
            // Alternating front kneading paws squishing cushion!
            buf.fillRect(x - 8, y - 5 + lPress, 5, 4, hex: outline)
            buf.fillRect(x - 7, y - 4 + lPress, 3, 2, hex: pawCol)
            buf.fillRect(x + 3, y - 5 + rPress, 5, 4, hex: outline)
            buf.fillRect(x + 4, y - 4 + rPress, 3, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .happy
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.earBob = step == 0 ? 0 : -1
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 19 + (step == 0 ? 1 : 0), genome: genome, opts: h)
            if tick % 28 < 14 {
                drawHeart(buf, x + 11, y - 28 - ((tick / 4) % 4))
            }
            return true

        // MARK: Cat-Exclusive 2: Cardboard Box Dive ("钻纸箱偷看")
        case "cat_box_dive":
            let peekCycle = (tick / 16) % 5
            let duckOffset = (peekCycle == 2) ? 6 : (peekCycle == 3 ? 3 : 0)
            // Back flaps of kraft cardboard delivery box
            buf.fillRect(x - 15, y - 15, 30, 16, hex: outline)
            buf.fillRect(x - 14, y - 14, 28, 14, hex: "#8c5f38")
            // Curious cat head peeking over the cardboard box rim!
            var h = HeadOptions()
            h.expression = peekCycle == 2 ? .squint : .normal
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.earBob = duckOffset > 0 ? 1 : -1
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 18 + duckOffset, genome: genome, opts: h)
            // Foreground cardboard box front wall + tape + tiny curled paws gripping rim!
            buf.fillRect(x - 14, y - 12, 28, 13, hex: outline)
            buf.fillRect(x - 13, y - 11, 26, 11, hex: "#c89563")
            buf.fillRect(x - 13, y - 11, 26, 2, hex: "#deb283")
            buf.fillRect(x - 3, y - 11, 6, 4, hex: "#f5e6d0") // Tape seal
            // Flared side flaps
            buf.fillRect(x - 18, y - 14, 5, 4, hex: outline)
            buf.fillRect(x - 17, y - 13, 3, 2, hex: "#d6a472")
            buf.fillRect(x + 13, y - 14, 5, 4, hex: outline)
            buf.fillRect(x + 14, y - 13, 3, 2, hex: "#d6a472")
            // Cute paws gripping top edge of box
            if duckOffset < 4 {
                buf.fillRect(x - 8, y - 13, 4, 3, hex: outline)
                buf.fillRect(x - 7, y - 12, 2, 2, hex: pawCol)
                buf.fillRect(x + 4, y - 13, 4, 3, hex: outline)
                buf.fillRect(x + 5, y - 12, 2, 2, hex: pawCol)
            }
            return true

        // MARK: Cat-Exclusive 3: Chasing Own Tail ("原地转圈追尾巴")
        case "cat_chase_tail":
            let spinDir = ((tick / 8) % 2 == 0) ? 1 : -1
            let hop = (tick / 4) % 2 == 0 ? -2 : 0
            drawTail(buf, x - spinDir * 11, y - 9 + hop, genome: genome, style: .fast, frame: Double(tick * 2), tailDir: -spinDir)
            buf.fillRect(x - 10, y - 13 + hop, 20, 10, hex: outline)
            buf.fillRect(x - 9, y - 12 + hop, 18, 8, hex: fur)
            buf.fillRect(x - 7, y - 12 + hop, 14, 2, hex: furLight)
            buf.fillRect(x - 5, y - 8 + hop, 10, 4, hex: p.bellyFur)
            drawCollar(buf, x - 6, y - 12 + hop, 12, genome: genome)
            // Scrambling paws
            buf.fillRect(x - 7, y - 4 + hop, 4, 4, hex: outline)
            buf.fillRect(x - 6, y - 3 + hop, 2, 2, hex: pawCol)
            buf.fillRect(x + 3, y - 4, 4, 4, hex: outline)
            buf.fillRect(x + 4, y - 3, 2, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .surprised
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.flip = spinDir == -1
            h.lookDx = -spinDir
            h.lookDy = 1
            h.earBob = -1
            h.frame = tick
            drawHead(buf, cx: x + spinDir * 5, cy: y - 18 + hop, genome: genome, opts: h)
            return true

        // MARK: Cat-Exclusive 4: Mischievous Paw Nudge ("手欠轻轻推桌面小物体")
        case "cat_knock_cup":
            let cycle = (tick / 12) % 6
            let pawExtend = (cycle == 1 || cycle == 3)
            let cupShift = cycle >= 4 ? 5 : (cycle >= 2 ? 2 : 0)
            drawTail(buf, x - 11, y - 5, genome: genome, style: .wag, frame: Double(tick), tailDir: -1)
            buf.fillRect(x - 9, y - 14, 18, 14, hex: outline)
            buf.fillRect(x - 8, y - 13, 16, 12, hex: fur)
            buf.fillRect(x - 6, y - 13, 12, 2, hex: furLight)
            buf.fillRect(x - 5, y - 10, 10, 8, hex: p.bellyFur)
            drawCollar(buf, x - 7, y - 13, 14, genome: genome)
            // Extended sneaky right paw nudging a tiny wooden block/coaster!
            let px = x + (pawExtend ? 10 : 5)
            buf.fillRect(px, y - 6, 5, 4, hex: outline)
            buf.fillRect(px + 1, y - 5, 3, 2, hex: pawCol)
            // Tiny desk coaster / cube being nudged sideways
            let cxBlock = x + 15 + cupShift
            buf.fillRect(cxBlock, y - 6, 6, 6, hex: outline)
            buf.fillRect(cxBlock + 1, y - 5, 4, 4, hex: "#e07a5f")
            buf.fillRect(cxBlock + 1, y - 5, 4, 1, hex: "#f4a261")
            var h = HeadOptions()
            // Looks innocently at user after pushing!
            h.expression = cycle >= 4 ? .happy : .normal
            h.blush = cycle >= 4
            h.headphonesDrop = headphonesDrop
            h.lookDx = cycle >= 4 ? lookDx : 1
            h.lookDy = cycle >= 4 ? lookDy : 1
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 20, genome: genome, opts: h)
            return true

        // MARK: Cat-Exclusive 5: Sunbeam Belly-Up Roll ("翻肚皮晒暖阳")
        case "cat_sunbeam_belly":
            let twitch = (tick / 10) % 2
            drawTail(buf, x + 13, y - 3, genome: genome, style: .normal, frame: Double(tick))
            // Fluffy upturned belly body lying on back!
            buf.fillRect(x - 12, y - 9, 24, 9, hex: outline)
            buf.fillRect(x - 11, y - 8, 22, 7, hex: fur)
            buf.fillRect(x - 8, y - 8, 16, 5, hex: p.bellyFur)
            buf.fillRect(x - 10, y - 2, 20, 1, hex: furDark)
            // Four adorable curled bunny paws pointing skyward, twitching lazily
            buf.fillRect(x - 9, y - 12 + twitch, 4, 4, hex: outline)
            buf.fillRect(x - 8, y - 11 + twitch, 2, 2, hex: pawCol)
            buf.fillRect(x - 2, y - 12 - twitch, 4, 4, hex: outline)
            buf.fillRect(x - 1, y - 11 - twitch, 2, 2, hex: pawCol)
            buf.fillRect(x + 5, y - 12 + twitch, 4, 4, hex: outline)
            buf.fillRect(x + 6, y - 11 + twitch, 2, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .happy
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.flip = true
            h.frame = tick
            drawHead(buf, cx: x - 11, cy: y - 11, genome: genome, opts: h)
            return true

        // MARK: Dog-Exclusive 1: Play-Bow & Zoomies ("地毯快乐疯跑")
        case "dog_zoomies":
            drawLocomotionPose(
                buf,
                x: x,
                y: y,
                genome: genome,
                tick: tick,
                facing: director.facing,
                walkCycle: director.walkCycle * 1.35,
                isAirborne: (tick % 12 < 3),
                verticalVelocity: (tick % 12 < 2) ? -1.0 : 1.0,
                isSprinting: true,
                lookDx: director.facing,
                lookDy: 0,
                headphonesDrop: headphonesDrop
            )
            return true

        // MARK: Dog-Exclusive 2: Digging Rug to Hide a Bone ("刨地毯藏骨头")
        case "dog_dig_rug":
            let dig = (tick / 4) % 2
            drawTail(buf, x - 12, y - 12, genome: genome, style: .fast, frame: Double(tick * 2), tailDir: -1)
            // Play-bow tilted posture (rear high, shoulders low!)
            buf.fillRect(x - 11, y - 14, 12, 10, hex: outline)
            buf.fillRect(x - 10, y - 13, 10, 8, hex: fur)
            buf.fillRect(x - 1, y - 10, 12, 8, hex: outline)
            buf.fillRect(x, y - 9, 10, 6, hex: fur)
            buf.fillRect(x + 1, y - 6, 8, 3, hex: p.bellyFur)
            drawCollar(buf, x + 2, y - 10, 8, genome: genome)
            // Rapidly alternating front digging paws + flying dust specks!
            buf.fillRect(x + 5, y - 4 + (dig == 0 ? 1 : -2), 5, 4, hex: outline)
            buf.fillRect(x + 6, y - 3 + (dig == 0 ? 1 : -2), 3, 2, hex: pawCol)
            buf.fillRect(x + 10, y - 4 + (dig == 1 ? 1 : -2), 5, 4, hex: outline)
            buf.fillRect(x + 11, y - 3 + (dig == 1 ? 1 : -2), 3, 2, hex: pawCol)
            buf.fillRect(x + 15 + dig * 2, y - 4 - dig * 2, 2, 2, hex: "#e8d5b5")
            buf.fillRect(x + 17 - dig, y - 6, 1, 1, hex: "#f5e6d0")
            var h = HeadOptions()
            h.expression = .happy
            h.pant = true
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.lookDx = 1
            h.lookDy = 1
            h.frame = tick
            drawHead(buf, cx: x + 8, cy: y - 14 + dig, genome: genome, opts: h)
            return true

        // MARK: Dog-Exclusive 3: Upright Begging for Treats ("后腿直立作揖讨零食")
        case "dog_spin_beg":
            let paddle = (tick / 5) % 2
            drawTail(buf, x + 9, y - 4, genome: genome, style: .fast, frame: Double(tick * 2))
            // Tall upright seated torso
            buf.fillRect(x - 7, y - 18, 14, 18, hex: outline)
            buf.fillRect(x - 6, y - 17, 12, 16, hex: fur)
            buf.fillRect(x - 4, y - 14, 8, 11, hex: p.bellyFur)
            drawCollar(buf, x - 6, y - 17, 12, genome: genome)
            // Both front paws paddling up & down begging!
            buf.fillRect(x - 10, y - 13 + paddle * 2, 5, 4, hex: outline)
            buf.fillRect(x - 9, y - 12 + paddle * 2, 3, 2, hex: pawCol)
            buf.fillRect(x + 5, y - 13 - paddle * 2, 5, 4, hex: outline)
            buf.fillRect(x + 6, y - 12 - paddle * 2, 3, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .happy
            h.pant = true
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.earBob = paddle == 0 ? -1 : 0
            h.lookDx = lookDx
            h.lookDy = lookDy
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 24 + paddle, genome: genome, opts: h)
            return true

        // MARK: Dog-Exclusive 4: Low-Nose Curious Sniff Patrol ("低头嗅探巡逻")
        case "dog_sniff_patrol":
            let dir = director.facing >= 0 ? 1 : -1
            let sniff = (tick / 7) % 2
            drawTail(buf, x - dir * 11, y - 10, genome: genome, style: .wag, frame: Double(tick), tailDir: -dir)
            buf.fillRect(x - 10, y - 12, 20, 9, hex: outline)
            buf.fillRect(x - 9, y - 11, 18, 7, hex: fur)
            buf.fillRect(x - 6, y - 7, 12, 3, hex: p.bellyFur)
            drawCollar(buf, x + dir * 3 - 3, y - 11, 6, genome: genome)
            buf.fillRect(x - 8 + sniff * 2, y - 4, 4, 4, hex: outline)
            buf.fillRect(x - 7 + sniff * 2, y - 3, 2, 2, hex: pawCol)
            buf.fillRect(x + 4 - sniff * 2, y - 4, 4, 4, hex: outline)
            buf.fillRect(x + 5 - sniff * 2, y - 3, 2, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .normal
            h.headphonesDrop = headphonesDrop
            h.flip = dir == -1
            h.lookDx = dir
            h.lookDy = 1
            h.frame = tick
            // Head lowered close to ground sniffing!
            drawHead(buf, cx: x + dir * 9, cy: y - 12 + sniff, genome: genome, opts: h)
            // Little sniff puffs
            if sniff == 0 {
                buf.blendRect(x + dir * 18, y - 6, 2, 1, hex: "#fffbeb", alpha: 0.7)
                buf.blendRect(x + dir * 21, y - 7, 1, 1, hex: "#fffbeb", alpha: 0.5)
            }
            return true

        // MARK: Dog-Exclusive 5: Happy Bone Chewing ("抱紧大骨头啃得超香")
        case "dog_bone_chew":
            let chomp = (tick / 8) % 2
            drawTail(buf, x + 12, y - 5, genome: genome, style: .wag, frame: Double(tick))
            // Sploot lying-down dog body
            buf.fillRect(x - 11, y - 11, 22, 11, hex: outline)
            buf.fillRect(x - 10, y - 10, 20, 9, hex: fur)
            buf.fillRect(x - 8, y - 10, 16, 2, hex: furLight)
            buf.fillRect(x - 6, y - 6, 12, 4, hex: p.bellyFur)
            drawCollar(buf, x - 7, y - 10, 14, genome: genome)
            // Oversized ivory pixel bone held between front paws!
            let bx = x - 7
            let by = y - 6 + chomp
            buf.fillRect(bx, by, 14, 5, hex: outline)
            buf.fillRect(bx + 1, by + 1, 3, 3, hex: "#fef9ef")
            buf.fillRect(bx + 10, by + 1, 3, 3, hex: "#fef9ef")
            buf.fillRect(bx + 3, by + 1, 8, 2, hex: "#f5efe6")
            // Front paws clutching bone
            buf.fillRect(x - 10, y - 5, 4, 4, hex: outline)
            buf.fillRect(x - 9, y - 4, 2, 2, hex: pawCol)
            buf.fillRect(x + 6, y - 5, 4, 4, hex: outline)
            buf.fillRect(x + 7, y - 4, 2, 2, hex: pawCol)
            var h = HeadOptions()
            h.expression = .happy
            h.blush = true
            h.headphonesDrop = headphonesDrop
            h.earBob = chomp
            h.frame = tick
            drawHead(buf, cx: x, cy: y - 16 + chomp, genome: genome, opts: h)
            return true

        default:
            return false
        }
    }
}
