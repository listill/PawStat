import Foundation
import CoreGraphics
import CoreText
import PawStatCore

/// Pure CoreGraphics / CoreText + `PixelBuffer` renderer for the shareable
/// Pixel RPG Game Duty Certificate / Cozy Room Postcard ("每周值班报") PNG (`960×1200`).
/// Thread-safe (`Sendable`) with zero SwiftUI view-mounting dependencies:
/// 4px stepped pixel borders (zero smooth SaaS rounded corners), top scalloped pixel awning,
/// full-body Nearest-Neighbor pet room vignette, 6 RPG stat tiles with hand-drawn `20×20`
/// pixel icons, Walnut × Crimson Velvet 3-slot medal cabinet using `BadgePixelRenderer`,
/// and a red pixel paw wax seal footer.
public enum WeeklyReportImageRenderer {
    public static func renderCGImage(
        report: WeeklyDutyReport,
        genome: PetGenome,
        pinnedBadges: [PawBadgeDefinition] = [],
        width: Int = 960,
        height: Int = 1200
    ) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let w = CGFloat(width)
        let h = CGFloat(height)
        let sx = w / 960.0
        let sy = h / 1200.0
        let s = min(sx, sy)
        let outlineHex = "#2B2026"

        func rect(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat) -> CGRect {
            CGRect(
                x: x * sx,
                y: h - (y + rh) * sy,
                width: rw * sx,
                height: rh * sy
            )
        }

        func cgColor(_ hex: String, alpha: CGFloat = 1.0) -> CGColor {
            let (r, g, b) = PixelBuffer.parseHex(hex)
            return CGColor(
                colorSpace: colorSpace,
                components: [CGFloat(r) / 255.0, CGFloat(g) / 255.0, CGFloat(b) / 255.0, alpha]
            ) ?? CGColor(red: 0, green: 0, blue: 0, alpha: alpha)
        }

        func fillRect(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, hex: String, alpha: CGFloat = 1.0) {
            ctx.setFillColor(cgColor(hex, alpha: alpha))
            ctx.fill(rect(x, y, rw, rh))
        }

        /// Draws a crisp Nearest-Neighbor `CGImage` into top-left logical design coordinates.
        func drawPixelImage(_ cg: CGImage, x: CGFloat, y: CGFloat, rw: CGFloat, rh: CGFloat) {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: rect(x, y, rw, rh))
            ctx.restoreGState()
        }

        /// Draws a genuine stepped pixel-art box (NO smooth Bezier rounded corners!)
        /// with 4px stepped corner cutouts, crisp pixel outline, optional hard pixel shadow,
        /// and optional top bevel highlight.
        func drawPixelBox(
            x: CGFloat,
            y: CGFloat,
            w bw: CGFloat,
            h bh: CGFloat,
            fillHex: String,
            borderHex: String = outlineHex,
            shadowHex: String? = nil,
            topHighlightHex: String? = nil,
            bottomShadeHex: String? = nil,
            step: CGFloat = 4
        ) {
            // Hard offset pixel drop shadow
            if let shadowHex {
                fillRect(x + step * 2, y + step, bw - step * 2, bh, hex: shadowHex)
                fillRect(x + step, y + step * 2, bw, bh - step * 2, hex: shadowHex)
            }

            // Stepped pixel fill (2 overlapping rects leave crisp 1-step corner cutouts!)
            fillRect(x + step, y, bw - step * 2, bh, hex: fillHex)
            fillRect(x, y + step, bw, bh - step * 2, hex: fillHex)

            // Optional inner bevel highlight / bottom shade
            if let topHighlightHex {
                fillRect(x + step, y + step, bw - step * 2, step, hex: topHighlightHex)
            }
            if let bottomShadeHex {
                fillRect(x + step, y + bh - step * 2, bw - step * 2, step, hex: bottomShadeHex)
            }

            // Crisp stepped pixel outline (top, bottom, left, right + 4 inner corner step pixels)
            fillRect(x + step, y, bw - step * 2, step, hex: borderHex)
            fillRect(x + step, y + bh - step, bw - step * 2, step, hex: borderHex)
            fillRect(x, y + step, step, bh - step * 2, hex: borderHex)
            fillRect(x + bw - step, y + step, step, bh - step * 2, hex: borderHex)
            // 4 corner pixels connecting horizontal & vertical edges
            fillRect(x + step, y + step, step, step, hex: borderHex)
            fillRect(x + bw - step * 2, y + step, step, step, hex: borderHex)
            fillRect(x + step, y + bh - step * 2, step, step, hex: borderHex)
            fillRect(x + bw - step * 2, y + bh - step * 2, step, step, hex: borderHex)
        }

        /// Draws a golden pixel corner rivet (`12×12`).
        func drawCornerRivet(x: CGFloat, y: CGFloat) {
            fillRect(x, y, 12, 12, hex: outlineHex)
            fillRect(x + 2, y + 2, 8, 8, hex: "#D99A26")
            fillRect(x + 2, y + 2, 4, 4, hex: "#FEF08A")
        }

        /// Draws a crisp pixel 4-point sparkle star centered at `(cx, cy)`.
        func drawPixelSparkle(cx: CGFloat, cy: CGFloat, hex: String, size: CGFloat = 4) {
            fillRect(cx - size * 0.5, cy - size * 1.5, size, size * 3, hex: hex)
            fillRect(cx - size * 1.5, cy - size * 0.5, size * 3, size, hex: hex)
            fillRect(cx - size * 0.5, cy - size * 0.5, size, size, hex: "#FFFFFF")
        }

        func drawText(
            _ text: String,
            x: CGFloat,
            topY: CGFloat,
            maxWidth: CGFloat = 800,
            size: CGFloat,
            bold: Bool = false,
            monospaced: Bool = false,
            hex: String,
            alignRight: Bool = false,
            alignCenter: Bool = false,
            pixelShadowHex: String? = nil
        ) {
            let fontSize = max(8.0, size * s)
            let font: CTFont = {
                if monospaced {
                    let base = CTFontCreateUIFontForLanguage(.userFixedPitch, fontSize, nil)
                        ?? CTFontCreateWithName("Menlo-Regular" as CFString, fontSize, nil)
                    if bold, let boldFont = CTFontCreateCopyWithSymbolicTraits(base, fontSize, nil, .boldTrait, .boldTrait) {
                        return boldFont
                    }
                    return base
                } else {
                    let uiType: CTFontUIFontType = bold ? .emphasizedSystem : .system
                    return CTFontCreateUIFontForLanguage(uiType, fontSize, nil)
                        ?? CTFontCreateWithName("PingFangSC-Semibold" as CFString, fontSize, nil)
                }
            }()

            func makeLine(colorHex: String) -> CTLine {
                let attrs: [CFString: Any] = [
                    kCTFontAttributeName: font,
                    kCTForegroundColorAttributeName: cgColor(colorHex)
                ]
                let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary)!
                var line = CTLineCreateWithAttributedString(attrStr)
                let allowedW = Double(maxWidth * sx)
                let measured = CTLineGetTypographicBounds(line, nil, nil, nil)
                if measured > allowedW && allowedW > 20 {
                    let truncAttrs = CFAttributedStringCreate(kCFAllocatorDefault, "…" as CFString, attrs as CFDictionary)!
                    let truncToken = CTLineCreateWithAttributedString(truncAttrs)
                    if let truncated = CTLineCreateTruncatedLine(line, allowedW, .end, truncToken) {
                        line = truncated
                    }
                }
                return line
            }

            let mainLine = makeLine(colorHex: hex)
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let lineWidth = CGFloat(CTLineGetTypographicBounds(mainLine, &ascent, &descent, &leading))

            let drawX: CGFloat
            if alignRight {
                drawX = x * sx - lineWidth
            } else if alignCenter {
                drawX = x * sx - lineWidth * 0.5
            } else {
                drawX = x * sx
            }
            let baselineY = h - topY * sy - ascent

            if let pixelShadowHex {
                let shadowLine = makeLine(colorHex: pixelShadowHex)
                ctx.saveGState()
                ctx.textMatrix = .identity
                ctx.textPosition = CGPoint(x: drawX + 2.0 * sx, y: baselineY - 2.0 * sy)
                CTLineDraw(shadowLine, ctx)
                ctx.restoreGState()
            }

            ctx.saveGState()
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: drawX, y: baselineY)
            CTLineDraw(mainLine, ctx)
            ctx.restoreGState()
        }

        // MARK: 1. Outer Walnut Game Board Frame + Dotted Warm Parchment Canvas

        // Deep chocolate outer matte canvas
        fillRect(0, 0, 960, 1200, hex: outlineHex)
        // Outer walnut wooden board frame (double-layer pixel wood trim)
        fillRect(6, 6, 948, 1188, hex: "#6F482D")
        fillRect(10, 10, 940, 1180, hex: "#9C6A43")
        fillRect(14, 14, 932, 1172, hex: "#5A3822")
        // Subtle walnut wood grain highlights on frame edges
        fillRect(40, 10, 180, 4, hex: "#B8845A")
        fillRect(680, 10, 210, 4, hex: "#B8845A")
        fillRect(120, 1186, 260, 4, hex: "#4D2F1B")

        // Inner warm cream pixel parchment sheet
        fillRect(20, 20, 920, 1160, hex: outlineHex)
        fillRect(24, 24, 912, 1152, hex: "#F6ECDB")

        // Crisp 4px pixel dot parchment grid texture
        for gy in stride(from: 196, to: 1156, by: 24) {
            for gx in stride(from: 36, to: 924, by: 24) {
                fillRect(CGFloat(gx), CGFloat(gy), 4, 4, hex: "#E4D3B6", alpha: 0.65)
            }
        }

        // 4 Golden Pixel Corner Rivets on the outer walnut frame
        drawCornerRivet(x: 8, y: 8)
        drawCornerRivet(x: 940, y: 8)
        drawCornerRivet(x: 8, y: 1180)
        drawCornerRivet(x: 940, y: 1180)

        // MARK: 2. Top Pixel Guild Signboard + Scalloped Striped Shop Awning

        // Deep warm walnut signboard behind awning (y: 24...180)
        fillRect(24, 24, 912, 156, hex: "#2D1F18")
        // Subtle horizontal dark wood planks on signboard
        fillRect(24, 96, 912, 4, hex: "#241812")
        fillRect(24, 144, 912, 4, hex: "#241812")
        // Golden stitch bottom border of header signboard
        fillRect(24, 172, 912, 4, hex: "#D9A441")
        fillRect(24, 176, 912, 4, hex: outlineHex)

        // Top scalloped terracotta & cream pixel striped awning! (14 exact full stripes = 224px, Nearest-Neighbor!)
        if let awningCG = ShopPixelRenderer.renderAwningStripCGImage(width: 224, height: 16) {
            drawPixelImage(awningCG, x: 24, y: 24, rw: 912, rh: 56)
        }

        // Left: Golden Pixel Guild Tag + Bold Pixel-Shadowed Title
        drawPixelBox(
            x: 52,
            y: 86,
            w: 274,
            h: 32,
            fillHex: "#D97706",
            borderHex: "#1A110D",
            topHighlightHex: "#FBBF24",
            bottomShadeHex: "#B45309",
            step: 4
        )
        drawText("PAWSTAT · PIXEL DUTY LOG", x: 68, topY: 94, maxWidth: 244, size: 14, bold: true, monospaced: true, hex: "#FFFDF7")
        drawText(L("每周值班报", "Weekly Duty Report"), x: 52, topY: 124, maxWidth: 480, size: PawL10n.isEnglish ? 32 : 36, bold: true, hex: "#FFF9EE", pixelShadowHex: "#1A110D")

        // Right: Dark Brass Date & Chip Plaque
        let dateFormatter = DateFormatter()
        dateFormatter.locale = PawL10n.currentLocale
        dateFormatter.dateFormat = "yyyy.MM.dd"
        let dateString = dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(report.generatedAt)))
        drawPixelBox(
            x: 564,
            y: 88,
            w: 344,
            h: 72,
            fillHex: "#1E1410",
            borderHex: "#8C6239",
            topHighlightHex: "#38261D",
            step: 4
        )
        drawText("WEEKLY DUTY · \(dateString)", x: 890, topY: 100, maxWidth: 312, size: 15, bold: true, monospaced: true, hex: "#FDE68A", alignRight: true)
        drawText("\(report.hostName) · \(report.chipName)", x: 890, topY: 126, maxWidth: 312, size: 18, bold: true, hex: "#E6D5BE", alignRight: true)

        // MARK: 3. Hero Pet Cozy Room Postcard Showcase (y: 196...414)

        drawPixelBox(
            x: 52,
            y: 196,
            w: 856,
            h: 218,
            fillHex: "#FFFAF0",
            borderHex: outlineHex,
            shadowHex: "#D4BFA0",
            topHighlightHex: "#FFFFFF",
            bottomShadeHex: "#F0E2CB",
            step: 4
        )

        // Left: Walnut Picture Frame housing a live 44×42 Cozy Pixel Room Vignette with full-body Pet!
        drawPixelBox(
            x: 74,
            y: 214,
            w: 192,
            h: 182,
            fillHex: "#7A4F30",
            borderHex: outlineHex,
            shadowHex: "#DFCEB4",
            topHighlightHex: "#B58254",
            bottomShadeHex: "#54341D",
            step: 4
        )
        if let vignetteCG = renderPetRoomVignetteCGImage(genome: genome) {
            // 44×42 drawn at exact 4× scale (176×168) for razor-sharp Nearest-Neighbor pixels!
            drawPixelImage(vignetteCG, x: 82, y: 221, rw: 176, rh: 168)
        }
        // Tiny golden pixel pin on top of pet portrait frame
        fillRect(166, 210, 8, 8, hex: "#FACC15")
        fillRect(168, 212, 4, 4, hex: "#FEF9C3")

        // Right: Pet Identity, Golden RPG Level Badge, Career Rank & Parchment Title Scroll
        drawText(report.petName, x: 292, topY: 218, maxWidth: 340, size: 42, bold: true, hex: outlineHex, pixelShadowHex: "#E6D5BC")

        // Golden RPG Level Ribbon (`Lv.X · 物种`)
        drawPixelBox(
            x: 648,
            y: 222,
            w: 236,
            h: 40,
            fillHex: "#2D1F18",
            borderHex: "#D99A26",
            shadowHex: "#E3D2B8",
            topHighlightHex: "#453024",
            step: 4
        )
        drawText("★ Lv.\(report.level) · \(report.speciesName)", x: 868, topY: 232, maxWidth: 210, size: 17, bold: true, hex: "#FEF08A", alignRight: true)

        // Career Rank line with pixel diamond accent
        fillRect(292, 282, 8, 8, hex: "#D97706")
        drawText(L("当前值班职级：\(report.careerTitle)", "Duty Rank: \(report.careerTitle)"), x: 310, topY: 274, maxWidth: 560, size: 20, bold: true, hex: "#6B4E3B")

        // RPG Gold-Bordered Parchment Title Scroll (`★ 本周称号 · ...`)
        // Left & right scroll wooden rollers
        fillRect(290, 316, 12, 64, hex: outlineHex)
        fillRect(294, 320, 4, 56, hex: "#D99A26")
        fillRect(870, 316, 12, 64, hex: outlineHex)
        fillRect(874, 320, 4, 56, hex: "#D99A26")

        drawPixelBox(
            x: 300,
            y: 320,
            w: 572,
            h: 56,
            fillHex: "#FEF3C7",
            borderHex: "#B45309",
            shadowHex: "#E3D2B8",
            topHighlightHex: "#FFFBEB",
            bottomShadeHex: "#FDE68A",
            step: 4
        )
        drawPixelSparkle(cx: 324, cy: 348, hex: "#F59E0B", size: 4)
        drawText(L("本周称号 · \(report.weeklyTitle)", "Weekly Title · \(report.weeklyTitle)"), x: 346, topY: 336, maxWidth: 484, size: PawL10n.isEnglish ? 19 : 21, bold: true, hex: "#78350F")
        drawPixelSparkle(cx: 848, cy: 348, hex: "#F59E0B", size: 4)

        // MARK: 4. 2×3 Pixel RPG Stat Tiles (Each with Hand-Drawn 20×20 Pixel Icon!)

        struct RPGStatTile {
            let title: String
            let value: String
            let detail: String
            let accentHex: String
            let icon: StatIcon
            let cpuBarRatio: Double?
        }

        let tiles: [RPGStatTile] = [
            RPGStatTile(
                title: L("本周陪伴时长", "Companion Time"),
                value: formatDuration(minutes: report.companionMinutes),
                detail: L("暖屋常驻守护值班记录", "Cozy room on-duty watch log"),
                accentHex: "#D97706",
                icon: .clock,
                cpuBarRatio: nil
            ),
            RPGStatTile(
                title: L("AI 编程并肩时长", "AI Coding Together"),
                value: formatDuration(minutes: report.aiCodingMinutes),
                detail: L("深度写码与算力协作时刻", "Deep coding & AI pair sessions"),
                accentHex: "#0284C7",
                icon: .codeScreen,
                cpuBarRatio: nil
            ),
            RPGStatTile(
                title: L("CPU 均值 / 峰值", "CPU Avg / Peak"),
                value: String(format: "%.1f%%", report.avgCpuPercent),
                detail: L(String(format: "峰值 %.1f%%", report.peakCpuPercent), String(format: "Peak %.1f%%", report.peakCpuPercent)),
                accentHex: "#4F46E5",
                icon: .cpuChip,
                cpuBarRatio: min(1.0, max(0.05, report.avgCpuPercent / 100.0))
            ),
            RPGStatTile(
                title: L("SoC 峰值温度", "Peak SoC Temp"),
                value: String(format: "%.1f°C", report.peakSocCelsius),
                detail: L(String(format: "平均整机功耗 %.1f W", report.avgWatts), String(format: "Avg System Power %.1f W", report.avgWatts)),
                accentHex: "#DC2626",
                icon: .thermometer,
                cpuBarRatio: nil
            ),
            RPGStatTile(
                title: L("预估耗电与电费", "Est. Energy & Cost"),
                value: String(format: "%.2f kWh", report.estimatedKwh),
                detail: L(String(format: "本周预估电费约 ¥%.2f", report.estimatedCostCNY), String(format: "Est. Weekly Cost ¥%.2f", report.estimatedCostCNY)),
                accentHex: "#059669",
                icon: .fishPower,
                cpuBarRatio: nil
            ),
            RPGStatTile(
                title: L("最活跃应用 & 互动", "Top App & Interactions"),
                value: report.topAppName,
                detail: L("本周暖屋互动 \(report.totalInteractions) 次", "\(report.totalInteractions) cozy room interactions"),
                accentHex: "#E11D48",
                icon: .heart,
                cpuBarRatio: nil
            )
        ]

        let cardW: CGFloat = 416
        let cardH: CGFloat = 128
        let gapX: CGFloat = 24
        let gapY: CGFloat = 18
        let gridStartX: CGFloat = 52
        let gridStartY: CGFloat = 434

        for (index, tile) in tiles.enumerated() {
            let col = index % 2
            let row = index / 2
            let cx = gridStartX + CGFloat(col) * (cardW + gapX)
            let cy = gridStartY + CGFloat(row) * (cardH + gapY)

            // Stepped pixel parchment tile with hard pixel drop shadow
            drawPixelBox(
                x: cx,
                y: cy,
                w: cardW,
                h: cardH,
                fillHex: "#FFFAF0",
                borderHex: outlineHex,
                shadowHex: "#D4BFA0",
                topHighlightHex: "#FFFFFF",
                bottomShadeHex: "#EFE1C8",
                step: 4
            )
            // Colored pixel accent notch on top-right corner
            fillRect(cx + cardW - 24, cy + 8, 12, 8, hex: tile.accentHex)

            // Recessed dark walnut icon socket (56×56) + 40×40 Nearest-Neighbor pixel icon!
            drawPixelBox(
                x: cx + 16,
                y: cy + 20,
                w: 56,
                h: 56,
                fillHex: "#2D1F18",
                borderHex: "#8C6239",
                topHighlightHex: "#422E24",
                step: 4
            )
            if tile.icon == .fishPower, let fishCG = ShopPixelRenderer.renderFishCoinCGImage() {
                drawPixelImage(fishCG, x: cx + 28, y: cy + 32, rw: 32, rh: 32)
            } else if let iconCG = renderStatIconCGImage(kind: tile.icon) {
                drawPixelImage(iconCG, x: cx + 24, y: cy + 28, rw: 40, rh: 40)
            }

            // Title, crisp large RPG value & detail line
            drawText(tile.title, x: cx + 86, topY: cy + 18, maxWidth: cardW - 116, size: 16, bold: true, hex: "#7A5E4B")
            drawText(
                tile.value,
                x: cx + 86,
                topY: cy + 44,
                maxWidth: cardW - 104,
                size: 30,
                bold: true,
                monospaced: index != 5,
                hex: outlineHex
            )

            if let ratio = tile.cpuBarRatio {
                // Mini 10-segment RPG Pixel Load Bar right next to peak text!
                drawText(tile.detail, x: cx + 86, topY: cy + 92, maxWidth: 136, size: 14, bold: true, hex: "#5C473B")
                let barX = cx + 210
                let barY = cy + 93
                let segCount = 10
                let filled = max(1, Int(round(ratio * Double(segCount))))
                drawPixelBox(x: barX - 4, y: barY - 4, w: CGFloat(segCount * 18 + 6), h: 20, fillHex: "#2B2026", borderHex: "#8C6239", step: 2)
                for seg in 0..<segCount {
                    let sxSeg = barX + CGFloat(seg * 18)
                    let segHex: String
                    if seg < filled {
                        segHex = seg >= 8 ? "#EF4444" : (seg >= 5 ? "#F59E0B" : "#4ADE80")
                    } else {
                        segHex = "#45373C"
                    }
                    fillRect(sxSeg, barY, 14, 12, hex: segHex)
                    if seg < filled {
                        fillRect(sxSeg, barY, 14, 3, hex: "#FFFFFF", alpha: 0.35)
                    }
                }
            } else {
                drawText(tile.detail, x: cx + 86, topY: cy + 92, maxWidth: cardW - 104, size: 15, bold: false, hex: "#7D6656")
            }
        }

        // MARK: 5. Bottom Walnut × Deep-Crimson Velvet Pixel Badge Cabinet (y: 874...1088)

        let cabX: CGFloat = 52
        let cabY: CGFloat = 874
        let cabW: CGFloat = 856
        let cabH: CGFloat = 214

        // Outer walnut wooden cabinet frame
        drawPixelBox(
            x: cabX,
            y: cabY,
            w: cabW,
            h: cabH,
            fillHex: "#6F482D",
            borderHex: outlineHex,
            shadowHex: "#C9B393",
            topHighlightHex: "#B58254",
            bottomShadeHex: "#4D2F1C",
            step: 4
        )

        // Header golden brass plaque inside cabinet top rail
        drawPixelBox(
            x: cabX + 20,
            y: cabY + 14,
            w: 392,
            h: 34,
            fillHex: "#2D1F18",
            borderHex: "#D9A441",
            step: 4
        )
        drawText(L("★ 像素勋章展示柜 · 已解锁 \(report.unlockedBadgeCount) / \(report.totalBadgeCount)", "★ Pixel Badge Case · \(report.unlockedBadgeCount) / \(report.totalBadgeCount) Unlocked"), x: cabX + 36, topY: cabY + 21, maxWidth: 364, size: PawL10n.isEnglish ? 14.5 : 16, bold: true, hex: "#FEF08A")
        drawText(L("暖屋墙面实景挂墙徽记", "Mounted on Cozy Room Wall"), x: cabX + cabW - 24, topY: cabY + 22, maxWidth: 280, size: 15, bold: true, hex: "#F5DFC2", alignRight: true)

        // Plush Deep-Crimson Velvet Interior
        let velX = cabX + 16
        let velY = cabY + 56
        let velW = cabW - 32
        let velH = cabH - 72
        drawPixelBox(
            x: velX,
            y: velY,
            w: velW,
            h: velH,
            fillHex: "#3A1D24",
            borderHex: "#1E0D12",
            topHighlightHex: "#291218",
            step: 4
        )
        // Delicate velvet woven stipple dots
        for vy in stride(from: Int(velY + 12), to: Int(velY + velH - 8), by: 16) {
            for vx in stride(from: Int(velX + 14), to: Int(velX + velW - 10), by: 16) {
                fillRect(CGFloat(vx), CGFloat(vy), 4, 4, hex: "#2A1218", alpha: 0.70)
            }
        }

        // 3 Horizontal Velvet Badge Pedestals (Real BadgePixelRenderer 28×28 scaled 3× -> 84×84!)
        let displayBadges = Array(pinnedBadges.prefix(3))
        let slotW: CGFloat = 256
        let slotH: CGFloat = 116
        let slotGap: CGFloat = 16
        let slotStartX = velX + 12
        let slotY = velY + 13
        let fishCoinCG = ShopPixelRenderer.renderFishCoinCGImage()

        for slotIndex in 0..<3 {
            let bx = slotStartX + CGFloat(slotIndex) * (slotW + slotGap)

            if slotIndex < displayBadges.count {
                let badge = displayBadges[slotIndex]
                // Recessed dark-velvet illuminated pedestal
                drawPixelBox(
                    x: bx,
                    y: slotY,
                    w: slotW,
                    h: slotH,
                    fillHex: "#2A1218",
                    borderHex: "#A67546",
                    topHighlightHex: "#3F1E27",
                    step: 4
                )

                // Hand-drawn 28×28 pixel badge rendered crisp Nearest-Neighbor at 84×84!
                if let badgeCG = BadgePixelRenderer.renderBadgeCGImage(badge: badge, unlocked: true) {
                    drawPixelImage(badgeCG, x: bx + 10, y: slotY + 16, rw: 84, rh: 84)
                }

                // Tier pixel ribbon pill
                let tierBg: String = switch badge.tier {
                case .bronze: "#92400E"
                case .silver: "#0369A1"
                case .gold: "#B91C1C"
                case .legend: "#6D28D9"
                }
                drawPixelBox(x: bx + 102, y: slotY + 14, w: 62, h: 24, fillHex: tierBg, borderHex: "#1A0D11", step: 2)
                drawText(badge.tier.displayName, x: bx + 133, topY: slotY + 18, maxWidth: 54, size: 12, bold: true, hex: "#FFFDF7", alignCenter: true)

                // Badge Name
                drawText(badge.name, x: bx + 102, topY: slotY + 46, maxWidth: 144, size: 18, bold: true, hex: "#FFF7EB")

                // Fish coin reward readout
                if let fishCoinCG {
                    drawPixelImage(fishCoinCG, x: bx + 102, y: slotY + 78, rw: 20, rh: 20)
                }
                drawText(L("+\(badge.rewardCoins) 鱼干", "+\(badge.rewardCoins) Coins"), x: bx + 126, topY: slotY + 79, maxWidth: 118, size: 14, bold: true, hex: "#FDE047")
            } else {
                // Recessed empty velvet socket with dashed golden pixel stitch & tiny brass mounting pin!
                drawPixelBox(
                    x: bx,
                    y: slotY,
                    w: slotW,
                    h: slotH,
                    fillHex: "#240F15",
                    borderHex: "#57323A",
                    step: 4
                )
                // Dashed brass pixel inner border
                for dx in stride(from: Int(bx + 12), to: Int(bx + slotW - 14), by: 16) {
                    fillRect(CGFloat(dx), slotY + 10, 8, 2, hex: "#8C6239", alpha: 0.65)
                    fillRect(CGFloat(dx), slotY + slotH - 12, 8, 2, hex: "#8C6239", alpha: 0.65)
                }
                // Tiny centered antique brass hanging pin
                fillRect(bx + slotW * 0.5 - 6, slotY + 28, 12, 12, hex: "#1A0B0F")
                fillRect(bx + slotW * 0.5 - 4, slotY + 30, 8, 8, hex: "#C8902E")
                fillRect(bx + slotW * 0.5 - 4, slotY + 30, 4, 4, hex: "#FEF08A")

                drawText(L("空展位 · 待挂像素勋章", "Empty Slot · Pin a Badge"), x: bx + slotW * 0.5, topY: slotY + 58, maxWidth: slotW - 24, size: 14, bold: true, hex: "#C7A6AF", alignCenter: true)
                drawText(L("陪伴值班解锁后可钉选展示", "Unlock on duty & pin to display"), x: bx + slotW * 0.5, topY: slotY + 82, maxWidth: slotW - 24, size: 12, bold: false, hex: "#96727C", alignCenter: true)
            }
        }

        // MARK: 6. Pixel Paw Wax Seal & Brass Signature Footer (y: 1106...1166)

        // Pixel dashed parchment divider
        for dx in stride(from: 52, to: 904, by: 16) {
            fillRect(CGFloat(dx), 1104, 10, 4, hex: "#C9B08E")
        }

        // Red Pixel Paw Wax Seal on bottom-left (16×16 scaled 2.5× -> 40×40)
        if let sealCG = renderWaxSealCGImage() {
            drawPixelImage(sealCG, x: 52, y: 1118, rw: 40, rh: 40)
        }
        drawText("PawStat · Remote Monitor & Pixel Pet for Mac", x: 104, topY: 1129, maxWidth: 520, size: 17, bold: true, hex: "#594132")

        // Stepped dark chocolate & gold signature plaque on bottom-right (`pawstat.app`)
        drawPixelBox(
            x: 710,
            y: 1118,
            w: 198,
            h: 40,
            fillHex: "#2B2026",
            borderHex: "#D9A441",
            shadowHex: "#D4BFA0",
            step: 4
        )
        drawText(report.signature, x: 809, topY: 1128, maxWidth: 180, size: 17, bold: true, monospaced: true, hex: "#FEF08A", alignCenter: true)

        return ctx.makeImage()
    }

    // MARK: - Mini Cozy Pixel Room Vignette (44×42 -> 176×168 at 4×)

    private static func renderPetRoomVignetteCGImage(genome: PetGenome) -> CGImage? {
        let w = 44
        let h = 42
        let buf = PixelBuffer(width: w, height: h)

        // Warm sunlit cozy study wallpaper with subtle vertical stripes
        buf.fillRect(0, 0, w, h, hex: "#F2E4CE")
        for x in stride(from: 2, to: w, by: 6) {
            buf.fillRect(x, 0, 2, 32, hex: "#E8D7BC")
        }
        // Soft sunlit window glow from top-left
        buf.drawRadialGlow(cx: 22, cy: 16, radius: 22, r: 255, g: 244, b: 214, maxAlpha: 0.48)

        // Tiny cozy wooden wainscoting + honey-oak plank floor
        buf.fillRect(0, 27, w, 5, hex: "#D6BE9C")
        buf.fillRect(0, 31, w, 1, hex: "#8F6743")
        buf.fillRect(0, 32, w, 10, hex: "#B5834E")
        buf.fillRect(0, 35, w, 1, hex: "#94673A")
        buf.fillRect(0, 39, w, 1, hex: "#94673A")
        // Mini warm coral rug strip under pet
        buf.fillRect(6, 34, 32, 6, hex: "#B85D43")
        buf.fillRect(8, 35, 28, 4, hex: "#D99B76")
        buf.fillRect(10, 36, 24, 2, hex: "#F3E3CC")

        // Subtle pixel sparkle stars floating in upper corners
        buf.fillRect(6, 5, 1, 3, hex: "#F59E0B")
        buf.fillRect(5, 6, 3, 1, hex: "#F59E0B")
        buf.fillRect(6, 6, 1, 1, hex: "#FFFFFF")
        buf.fillRect(37, 7, 1, 3, hex: "#F59E0B")
        buf.fillRect(36, 8, 3, 1, hex: "#F59E0B")
        buf.fillRect(37, 8, 1, 1, hex: "#FFFFFF")

        // Grounded contact shadow beneath sitting pet
        buf.blendRect(11, 36, 22, 2, hex: "#2B2026", alpha: 0.28)

        // Full-body Kawaii Chibi sitting showcase pose!
        PetSpriteRenderer.drawShowcasePose(buf, x: 22, y: 37, genome: genome, tick: 12)

        // Crisp inner vignette border
        buf.strokeRect(0, 0, w, h, hex: "#452917")
        return buf.makeCGImage()
    }

    // MARK: - Bespoke 20×20 Hand-Drawn Pixel Stat Icons

    private enum StatIcon {
        case clock
        case codeScreen
        case cpuChip
        case thermometer
        case fishPower
        case heart
    }

    private static func renderStatIconCGImage(kind: StatIcon) -> CGImage? {
        let buf = PixelBuffer(width: 20, height: 20)
        let ol = "#1A110D"

        switch kind {
        case .clock:
            // Cozy round golden desk clock with twin bells
            buf.fillRect(3, 2, 4, 3, hex: "#F59E0B")
            buf.fillRect(13, 2, 4, 3, hex: "#F59E0B")
            buf.fillRect(5, 4, 10, 13, hex: ol)
            buf.fillRect(4, 5, 12, 11, hex: ol)
            buf.fillRect(6, 5, 8, 11, hex: "#FACC15")
            buf.fillRect(5, 6, 10, 9, hex: "#FACC15")
            buf.fillRect(6, 6, 8, 9, hex: "#FFFDF7")
            buf.fillRect(9, 7, 2, 4, hex: "#2B2026") // Minute hand
            buf.fillRect(10, 10, 3, 2, hex: "#DC2626") // Hour hand
            buf.fillRect(5, 16, 3, 2, hex: "#D97706")
            buf.fillRect(12, 16, 3, 2, hex: "#D97706")

        case .codeScreen:
            // Glowing retro terminal monitor with cyan `</>`
            buf.fillRect(2, 3, 16, 12, hex: "#94A3B8")
            buf.fillRect(3, 4, 14, 10, hex: "#0F172A")
            // "<"
            buf.fillRect(6, 7, 1, 1, hex: "#38BDF8")
            buf.fillRect(5, 8, 1, 2, hex: "#38BDF8")
            buf.fillRect(6, 10, 1, 1, hex: "#38BDF8")
            // "/"
            buf.fillRect(10, 6, 1, 2, hex: "#FDE047")
            buf.fillRect(9, 8, 1, 2, hex: "#FDE047")
            buf.fillRect(8, 10, 1, 2, hex: "#FDE047")
            // ">"
            buf.fillRect(13, 7, 1, 1, hex: "#38BDF8")
            buf.fillRect(14, 8, 1, 2, hex: "#38BDF8")
            buf.fillRect(13, 10, 1, 1, hex: "#38BDF8")
            // Stand
            buf.fillRect(8, 15, 4, 2, hex: "#CBD5E1")
            buf.fillRect(6, 17, 8, 2, hex: "#E2E8F0")

        case .cpuChip:
            // Golden-pin Apple Silicon CPU die
            for p in [6, 9, 12] {
                buf.fillRect(p, 2, 2, 3, hex: "#FDE047")
                buf.fillRect(p, 15, 2, 3, hex: "#FDE047")
                buf.fillRect(2, p, 3, 2, hex: "#FDE047")
                buf.fillRect(15, p, 3, 2, hex: "#FDE047")
            }
            buf.fillRect(4, 4, 12, 12, hex: "#6366F1")
            buf.fillRect(5, 5, 10, 10, hex: "#1E1B4B")
            buf.fillRect(7, 7, 6, 6, hex: "#818CF8")
            buf.fillRect(8, 8, 3, 3, hex: "#E0E7FF")

        case .thermometer:
            // Glass thermometer with glowing red-orange mercury bulb
            buf.fillRect(7, 2, 6, 11, hex: "#E2E8F0")
            buf.fillRect(8, 3, 4, 10, hex: "#334155")
            buf.fillRect(9, 5, 2, 8, hex: "#EF4444")
            buf.fillRect(6, 11, 8, 7, hex: "#DC2626")
            buf.fillRect(7, 12, 6, 5, hex: "#EF4444")
            buf.fillRect(8, 12, 2, 2, hex: "#FCA5A5")
            // Scale ticks
            buf.fillRect(14, 4, 3, 1, hex: "#FDE047")
            buf.fillRect(14, 7, 2, 1, hex: "#F59E0B")
            buf.fillRect(14, 10, 3, 1, hex: "#EF4444")

        case .heart:
            // Plump glossy ruby-rose pixel heart
            buf.fillRect(4, 4, 5, 3, hex: "#F43F5E")
            buf.fillRect(11, 4, 5, 3, hex: "#F43F5E")
            buf.fillRect(3, 6, 14, 5, hex: "#F43F5E")
            buf.fillRect(4, 11, 12, 2, hex: "#E11D48")
            buf.fillRect(6, 13, 8, 2, hex: "#E11D48")
            buf.fillRect(8, 15, 4, 2, hex: "#BE123C")
            buf.fillRect(9, 17, 2, 1, hex: "#BE123C")
            buf.fillRect(5, 6, 3, 2, hex: "#FDA4AF")
            buf.fillRect(5, 6, 1, 1, hex: "#FFFFFF")

        case .fishPower:
            buf.fillRect(6, 6, 8, 8, hex: "#FACC15")
        }

        return buf.makeCGImage()
    }

    // MARK: - Red Pixel Paw Wax Seal (16×16)

    private static func renderWaxSealCGImage() -> CGImage? {
        let buf = PixelBuffer(width: 16, height: 16)
        let ol = "#2B2026"

        // Scalloped wax seal outer blob
        buf.fillRect(4, 1, 8, 14, hex: ol)
        buf.fillRect(2, 3, 12, 10, hex: ol)
        buf.fillRect(1, 5, 14, 6, hex: ol)
        // Rich crimson wax body
        buf.fillRect(4, 2, 8, 12, hex: "#B91C1C")
        buf.fillRect(3, 3, 10, 10, hex: "#DC2626")
        buf.fillRect(2, 5, 12, 6, hex: "#DC2626")
        // Top-left wax shine + lower shade
        buf.fillRect(4, 3, 6, 2, hex: "#F87171")
        buf.fillRect(4, 12, 8, 2, hex: "#991B1B")
        // Embossed warm gold/cream mini paw print in center!
        buf.fillRect(5, 6, 1, 2, hex: "#FEF3C7")
        buf.fillRect(7, 5, 2, 2, hex: "#FEF3C7")
        buf.fillRect(10, 6, 1, 2, hex: "#FEF3C7")
        buf.fillRect(6, 8, 4, 3, hex: "#FDE68A")

        return buf.makeCGImage()
    }

    private static func formatDuration(minutes: Int) -> String {
        let clamped = max(0, minutes)
        if clamped >= 60 {
            let hours = clamped / 60
            let mins = clamped % 60
            return mins == 0 ? L("\(hours) 小时", "\(hours)h") : L("\(hours) 小时 \(mins) 分", "\(hours)h \(mins)m")
        }
        return L("\(clamped) 分钟", "\(clamped)m")
    }
}
