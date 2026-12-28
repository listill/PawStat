import Foundation
import CoreGraphics
import CoreText
import PawStatCore

/// Pure CoreGraphics / CoreText + `PixelBuffer` renderer for the shareable
/// 30-Day Monthly Pixel Battle Report ("30 天月度战绩长图") PNG (`960×1320`).
/// Thread-safe (`Sendable`) with zero SwiftUI view-mounting dependencies:
/// 4px stepped pixel borders, top scalloped pixel awning, full-body `.nearest` pet room stage,
/// 30-day daily activity/kWh pixel bar chart, 6 RPG KPI tiles, Walnut × Crimson Velvet 3-slot
/// pinned pixel badge cabinet, monthly highlights scroll, and a red pixel paw wax seal footer.
public enum MonthlyReportImageRenderer {
    public static func renderCGImage(
        report: MonthlyBattleReport,
        genome: PetGenome,
        pinnedBadges: [PawBadgeDefinition] = [],
        width: Int = 960,
        height: Int = 1320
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
        let sy = h / 1320.0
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

        func drawPixelImage(_ cg: CGImage, x: CGFloat, y: CGFloat, rw: CGFloat, rh: CGFloat) {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: rect(x, y, rw, rh))
            ctx.restoreGState()
        }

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
            if let shadowHex {
                fillRect(x + step * 2, y + step, bw - step * 2, bh, hex: shadowHex)
                fillRect(x + step, y + step * 2, bw, bh - step * 2, hex: shadowHex)
            }

            fillRect(x + step, y, bw - step * 2, bh, hex: fillHex)
            fillRect(x, y + step, bw, bh - step * 2, hex: fillHex)

            if let topHighlightHex {
                fillRect(x + step, y + step, bw - step * 2, step, hex: topHighlightHex)
            }
            if let bottomShadeHex {
                fillRect(x + step, y + bh - step * 2, bw - step * 2, step, hex: bottomShadeHex)
            }

            fillRect(x + step, y, bw - step * 2, step, hex: borderHex)
            fillRect(x + step, y + bh - step, bw - step * 2, step, hex: borderHex)
            fillRect(x, y + step, step, bh - step * 2, hex: borderHex)
            fillRect(x + bw - step, y + step, step, bh - step * 2, hex: borderHex)
            fillRect(x + step, y + step, step, step, hex: borderHex)
            fillRect(x + bw - step * 2, y + step, step, step, hex: borderHex)
            fillRect(x + step, y + bh - step * 2, step, step, hex: borderHex)
            fillRect(x + bw - step * 2, y + bh - step * 2, step, step, hex: borderHex)
        }

        func drawCornerRivet(x: CGFloat, y: CGFloat) {
            fillRect(x, y, 12, 12, hex: outlineHex)
            fillRect(x + 2, y + 2, 8, 8, hex: "#D99A26")
            fillRect(x + 2, y + 2, 4, 4, hex: "#FEF08A")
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

        // MARK: 1. Outer Walnut Board Frame & Dotted Warm Parchment Canvas

        fillRect(0, 0, 960, 1320, hex: outlineHex)
        fillRect(6, 6, 948, 1308, hex: "#6F482D")
        fillRect(10, 10, 940, 1300, hex: "#9C6A43")
        fillRect(14, 14, 932, 1292, hex: "#5A3822")
        fillRect(40, 10, 180, 4, hex: "#B8845A")
        fillRect(680, 10, 210, 4, hex: "#B8845A")
        fillRect(120, 1306, 260, 4, hex: "#4D2F1B")

        fillRect(20, 20, 920, 1280, hex: outlineHex)
        fillRect(24, 24, 912, 1272, hex: "#F6ECDB")

        for gy in stride(from: 196, to: 1276, by: 24) {
            for gx in stride(from: 36, to: 924, by: 24) {
                fillRect(CGFloat(gx), CGFloat(gy), 4, 4, hex: "#E4D3B6", alpha: 0.62)
            }
        }

        drawCornerRivet(x: 8, y: 8)
        drawCornerRivet(x: 940, y: 8)
        drawCornerRivet(x: 8, y: 1300)
        drawCornerRivet(x: 940, y: 1300)

        // MARK: 2. Top Pixel Guild Signboard + Scalloped Awning (y: 24...180)

        fillRect(24, 24, 912, 156, hex: "#2D1F18")
        fillRect(24, 96, 912, 4, hex: "#241812")
        fillRect(24, 144, 912, 4, hex: "#241812")
        fillRect(24, 172, 912, 4, hex: "#D9A441")
        fillRect(24, 176, 912, 4, hex: outlineHex)

        if let awningCG = ShopPixelRenderer.renderAwningStripCGImage(width: 224, height: 16) {
            drawPixelImage(awningCG, x: 24, y: 24, rw: 912, rh: 56)
        }

        drawPixelBox(
            x: 52,
            y: 86,
            w: 302,
            h: 32,
            fillHex: "#D97706",
            borderHex: "#1A110D",
            topHighlightHex: "#FBBF24",
            bottomShadeHex: "#B45309",
            step: 4
        )
        drawText("PAWSTAT · 30-DAY CHRONICLE", x: 66, topY: 94, maxWidth: 276, size: 14, bold: true, monospaced: true, hex: "#FFFDF7")
        drawText(L("30 天月度战绩报", "30-Day Monthly Report"), x: 52, topY: 124, maxWidth: 460, size: PawL10n.isEnglish ? 31 : 35, bold: true, hex: "#FFF9EE", pixelShadowHex: "#1A110D")

        drawPixelBox(
            x: 548,
            y: 88,
            w: 360,
            h: 72,
            fillHex: "#1E1410",
            borderHex: "#8C6239",
            topHighlightHex: "#38261D",
            step: 4
        )
        drawText(report.periodLabel, x: 890, topY: 100, maxWidth: 328, size: 15, bold: true, monospaced: true, hex: "#FDE68A", alignRight: true)
        drawText("\(report.hostName) · \(report.chipName)", x: 890, topY: 126, maxWidth: 328, size: 17, bold: true, hex: "#E6D5BE", alignRight: true)

        // MARK: 3. Hero Pet Cozy Room Postcard Stage (y: 196...386)

        drawPixelBox(
            x: 52,
            y: 196,
            w: 856,
            h: 190,
            fillHex: "#FFFAF0",
            borderHex: outlineHex,
            shadowHex: "#D4BFA0",
            topHighlightHex: "#FFFFFF",
            bottomShadeHex: "#F0E2CB",
            step: 4
        )

        // Left walnut frame with crisp 44×42 Nearest-Neighbor pet room vignette
        drawPixelBox(
            x: 72,
            y: 210,
            w: 174,
            h: 162,
            fillHex: "#7A4F30",
            borderHex: outlineHex,
            shadowHex: "#DFCEB4",
            topHighlightHex: "#B58254",
            bottomShadeHex: "#54341D",
            step: 4
        )
        if let vignetteCG = renderPetRoomVignetteCGImage(genome: genome) {
            drawPixelImage(vignetteCG, x: 80, y: 217, rw: 158, rh: 148)
        }

        // Right pet chronicle identity
        drawText(report.petName, x: 268, topY: 216, maxWidth: 340, size: 32, bold: true, hex: "#2B2026")
        drawPixelBox(
            x: 268,
            y: 260,
            w: 96,
            h: 30,
            fillHex: "#D97706",
            borderHex: outlineHex,
            topHighlightHex: "#FCD34D",
            step: 3
        )
        drawText("Lv.\(report.petLevel)", x: 316, topY: 266, maxWidth: 86, size: 15, bold: true, monospaced: true, hex: "#FFFDF7", alignCenter: true)

        drawPixelBox(
            x: 374,
            y: 260,
            w: 230,
            h: 30,
            fillHex: "#F3E5CD",
            borderHex: "#8C6239",
            step: 3
        )
        drawText(report.petRankTitle, x: 489, topY: 266, maxWidth: 212, size: 14, bold: true, hex: "#5C3A21", alignCenter: true)

        drawText(L("主力协战应用：\(report.topAppName)", "Top Companion App: \(report.topAppName)"), x: 268, topY: 304, maxWidth: 590, size: 17, bold: true, hex: "#4A3525")
        drawText(
            L(
                String(format: "30 天累计活跃 %d 天 · 日均整机功耗 %.1f W · 估算电费 ¥%.2f", report.activeDays, report.averageWatts, report.estimatedCostCNY),
                String(format: "%d active days · Avg %.1f W · Est. Cost ¥%.2f", report.activeDays, report.averageWatts, report.estimatedCostCNY)
            ),
            x: 268,
            topY: 336,
            maxWidth: 616,
            size: 15,
            bold: false,
            hex: "#785B45"
        )

        // MARK: 4. 30-Day Daily Activity & kWh Pixel Bar Chart (y: 402...616)

        drawPixelBox(
            x: 52,
            y: 402,
            w: 856,
            h: 214,
            fillHex: "#241914",
            borderHex: outlineHex,
            shadowHex: "#D4BFA0",
            topHighlightHex: "#3C2A21",
            bottomShadeHex: "#18100C",
            step: 4
        )

        drawText(L("30 天每日活跃时长与能耗趋势", "30-Day Activity & Energy Trend"), x: 76, topY: 418, maxWidth: 420, size: 18, bold: true, hex: "#FFF5E0")
        drawText(
            L(
                String(format: "峰值 %.1fW · 日均 %.1fW · 合计 %.2f kWh", report.peakWatts, report.averageWatts, report.totalKwh),
                String(format: "Peak %.1fW · Avg %.1fW · Total %.2f kWh", report.peakWatts, report.averageWatts, report.totalKwh)
            ),
            x: 884,
            topY: 421,
            maxWidth: 420,
            size: 13.5,
            bold: true,
            monospaced: true,
            hex: "#FDE68A",
            alignRight: true
        )

        let chartX: CGFloat = 76
        let chartY: CGFloat = 454
        let chartW: CGFloat = 808
        let chartH: CGFloat = 122

        // Inner pixel chart recessed grid
        fillRect(chartX, chartY, chartW, chartH, hex: "#1A120E")
        fillRect(chartX, chartY + chartH, chartW, 2, hex: "#6F4E37")
        for g in 1...3 {
            let gy = chartY + chartH * CGFloat(g) / 4.0
            for dx in stride(from: Int(chartX), to: Int(chartX + chartW - 8), by: 16) {
                fillRect(CGFloat(dx), gy, 8, 2, hex: "#4A3426", alpha: 0.7)
            }
        }

        let buckets = Array(report.dailyBuckets.suffix(30))
        let slotCount = max(1, min(30, buckets.isEmpty ? 30 : buckets.count))
        let maxMetric = max(1.0, buckets.map { max($0.hours, $0.kwh * 10.0) }.max() ?? 1.0)
        let barStride = chartW / CGFloat(slotCount)
        let barW = max(8.0, floor(barStride - 6.0))

        for idx in 0..<buckets.count {
            let bucket = buckets[idx]
            let score = max(bucket.hours, bucket.kwh * 10.0)
            let ratio = min(1.0, max(0.0, score / maxMetric))
            let barH = score > 0.01 ? max(8.0, floor(ratio * (chartH - 12.0))) : 4.0
            let bx = chartX + CGFloat(idx) * barStride + (barStride - barW) * 0.5
            let by = chartY + chartH - barH

            let fillHex: String
            let capHex: String
            if score <= 0.01 {
                fillHex = "#3A2B22"
                capHex = "#523D30"
            } else if ratio >= 0.72 {
                fillHex = "#F59E0B"
                capHex = "#FEF08A"
            } else if ratio >= 0.35 {
                fillHex = "#34D399"
                capHex = "#A7F3D0"
            } else {
                fillHex = "#38BDF8"
                capHex = "#BAE6FD"
            }

            fillRect(bx, by, barW, barH, hex: fillHex)
            fillRect(bx, by, barW, min(4.0, barH), hex: capHex)
        }

        if let firstLabel = buckets.first?.dateLabel, let lastLabel = buckets.last?.dateLabel {
            drawText(firstLabel, x: chartX, topY: chartY + chartH + 8, maxWidth: 120, size: 12, bold: true, monospaced: true, hex: "#C8B39A")
            if buckets.count >= 3 {
                let midLabel = buckets[buckets.count / 2].dateLabel
                drawText(midLabel, x: chartX + chartW * 0.5, topY: chartY + chartH + 8, maxWidth: 120, size: 12, bold: true, monospaced: true, hex: "#C8B39A", alignCenter: true)
            }
            drawText(lastLabel, x: chartX + chartW, topY: chartY + chartH + 8, maxWidth: 120, size: 12, bold: true, monospaced: true, hex: "#C8B39A", alignRight: true)
        }

        // MARK: 5. Six Pixel RPG KPI Cards (y: 632...846)

        struct KPITile {
            let label: String
            let value: String
            let sub: String
            let accent: String
        }

        let kpis: [KPITile] = [
            KPITile(label: L("累计陪伴时长", "Companion Hours"), value: String(format: "%.1f h", report.totalCompanionHours), sub: L("30 天在线值班", "30-day active watch"), accent: "#D97706"),
            KPITile(label: L("AI 专注编程", "AI Focus Coding"), value: String(format: "%.1f h", report.aiCodingHours), sub: L("代码与推理协战", "Coding & AI assist"), accent: "#0284C7"),
            KPITile(label: L("30 天耗电与电费", "30-Day Energy"), value: L(String(format: "%.2f 度", report.totalKwh), String(format: "%.2f kWh", report.totalKwh)), sub: L(String(format: "约 ¥%.2f 电费", report.estimatedCostCNY), String(format: "Est. ¥%.2f cost", report.estimatedCostCNY)), accent: "#059669"),
            KPITile(label: L("峰值整机功耗", "Peak System Power"), value: String(format: "%.1f W", report.peakWatts), sub: L(String(format: "日均 %.1f W", report.averageWatts), String(format: "Daily avg %.1f W", report.averageWatts)), accent: "#EA580C"),
            KPITile(label: L("最高芯片温度", "Peak SoC Temp"), value: String(format: "%.1f °C", report.peakSocCelsius), sub: report.peakSocCelsius >= 80 ? L("经历过高负载考验", "Tested by heavy loads") : L("散热清爽平稳", "Cool & steady thermals"), accent: "#DC2626"),
            KPITile(label: L("本月活跃天数", "Active Days"), value: L("\(report.activeDays) 天", "\(report.activeDays) d"), sub: L("坚持值班出勤", "Consistent attendance"), accent: "#7C3AED")
        ]

        let tileW: CGFloat = 274
        let tileH: CGFloat = 98
        let tileGapX: CGFloat = 17
        let tileGapY: CGFloat = 16

        for (idx, kpi) in kpis.enumerated() {
            let col = idx % 3
            let row = idx / 3
            let tx = 52 + CGFloat(col) * (tileW + tileGapX)
            let ty = 632 + CGFloat(row) * (tileH + tileGapY)

            drawPixelBox(
                x: tx,
                y: ty,
                w: tileW,
                h: tileH,
                fillHex: "#FFFAF0",
                borderHex: outlineHex,
                shadowHex: "#D4BFA0",
                topHighlightHex: "#FFFFFF",
                bottomShadeHex: "#EFE1C8",
                step: 4
            )
            // Left accent pixel stripe
            fillRect(tx + 8, ty + 14, 6, tileH - 28, hex: kpi.accent)

            drawText(kpi.label, x: tx + 24, topY: ty + 14, maxWidth: tileW - 36, size: 13.5, bold: true, hex: "#7A5D47")
            drawText(kpi.value, x: tx + 24, topY: ty + 37, maxWidth: tileW - 36, size: 25, bold: true, monospaced: true, hex: "#2B2026")
            drawText(kpi.sub, x: tx + 24, topY: ty + 70, maxWidth: tileW - 36, size: 12.5, bold: false, hex: "#8B6E57")
        }

        // MARK: 6. Pinned Pixel Badges Cabinet — Walnut × Crimson Velvet (y: 862...1018)

        drawPixelBox(
            x: 52,
            y: 862,
            w: 856,
            h: 156,
            fillHex: "#3C1A24",
            borderHex: outlineHex,
            shadowHex: "#D4BFA0",
            topHighlightHex: "#5B2938",
            bottomShadeHex: "#261017",
            step: 4
        )
        drawText(L("月度荣誉像素勋章柜", "Monthly Pixel Badge Case"), x: 76, topY: 876, maxWidth: 340, size: 17, bold: true, hex: "#FEF3C7")
        drawText("PINNED BADGES · \(min(3, pinnedBadges.count)) / 3", x: 884, topY: 879, maxWidth: 260, size: 12.5, bold: true, monospaced: true, hex: "#F5C26B", alignRight: true)

        let slotW: CGFloat = 262
        let slotH: CGFloat = 94
        let slotY: CGFloat = 908
        for slotIdx in 0..<3 {
            let bx = 74 + CGFloat(slotIdx) * (slotW + 13)
            if slotIdx < pinnedBadges.count {
                let badge = pinnedBadges[slotIdx]
                drawPixelBox(
                    x: bx,
                    y: slotY,
                    w: slotW,
                    h: slotH,
                    fillHex: "#4E2230",
                    borderHex: "#D9A441",
                    topHighlightHex: "#6D3044",
                    step: 4
                )
                if let badgeCG = BadgePixelRenderer.renderBadgeCGImage(badge: badge, unlocked: true) {
                    drawPixelImage(badgeCG, x: bx + 12, y: slotY + 13, rw: 68, rh: 68)
                }
                drawText(badge.tier.displayName, x: bx + 92, topY: slotY + 16, maxWidth: 152, size: 12, bold: true, hex: "#FDE047")
                drawText(badge.name, x: bx + 92, topY: slotY + 38, maxWidth: 156, size: 17, bold: true, hex: "#FFF7EB")
                drawText(L("+\(badge.rewardCoins) 小鱼干币", "+\(badge.rewardCoins) Fish Coins"), x: bx + 92, topY: slotY + 64, maxWidth: 156, size: 12.5, bold: false, hex: "#E5C6CF")
            } else {
                drawPixelBox(
                    x: bx,
                    y: slotY,
                    w: slotW,
                    h: slotH,
                    fillHex: "#240F15",
                    borderHex: "#57323A",
                    step: 4
                )
                drawText(L("空展位 · 待挂勋章", "Empty Slot · Pin a Badge"), x: bx + slotW * 0.5, topY: slotY + 38, maxWidth: slotW - 24, size: 14, bold: true, hex: "#B9949F", alignCenter: true)
            }
        }

        // MARK: 7. Monthly Highlights Parchment Scroll (y: 1034...1216)

        drawPixelBox(
            x: 52,
            y: 1034,
            w: 856,
            h: 182,
            fillHex: "#FFFDF6",
            borderHex: outlineHex,
            shadowHex: "#D4BFA0",
            topHighlightHex: "#FFFFFF",
            bottomShadeHex: "#EFE2CC",
            step: 4
        )
        drawText(L("本月高光纪要", "Monthly Highlights"), x: 76, topY: 1050, maxWidth: 280, size: 18, bold: true, hex: "#2B2026")
        drawText("MONTHLY HIGHLIGHTS", x: 884, topY: 1053, maxWidth: 240, size: 12.5, bold: true, monospaced: true, hex: "#9E7A56", alignRight: true)
        fillRect(76, 1080, 808, 2, hex: "#E3CFAF")

        let highlightLines = report.highlights.isEmpty
            ? [L("\(report.petName) 陪你平稳值守 \(report.hostName)，记录每一次专注与成长。", "\(report.petName) stood steady watch on \(report.hostName), logging every focus session.")]
            : Array(report.highlights.prefix(3))

        for (idx, line) in highlightLines.enumerated() {
            let ly = 1094 + CGFloat(idx) * 36
            fillRect(78, ly + 6, 8, 8, hex: "#D97706")
            fillRect(80, ly + 8, 4, 4, hex: "#FEF08A")
            drawText(line, x: 98, topY: ly, maxWidth: 784, size: 16, bold: false, hex: "#3D2B1F")
        }

        // MARK: 8. Pixel Paw Wax Seal & `pawstat.app` Footer (y: 1230...1290)

        for dx in stride(from: 52, to: 904, by: 16) {
            fillRect(CGFloat(dx), 1230, 10, 4, hex: "#C9B08E")
        }

        if let sealCG = renderWaxSealCGImage() {
            drawPixelImage(sealCG, x: 52, y: 1244, rw: 40, rh: 40)
        }
        drawText("PawStat · Remote Monitor & Pixel Pet for Mac", x: 104, topY: 1255, maxWidth: 540, size: 17, bold: true, hex: "#594132")

        drawPixelBox(
            x: 710,
            y: 1244,
            w: 198,
            h: 40,
            fillHex: "#2B2026",
            borderHex: "#D9A441",
            shadowHex: "#D4BFA0",
            step: 4
        )
        drawText("pawstat.app", x: 809, topY: 1254, maxWidth: 180, size: 17, bold: true, monospaced: true, hex: "#FEF08A", alignCenter: true)

        return ctx.makeImage()
    }

    // MARK: - Mini Cozy Pixel Room Vignette (44×42 -> Nearest-Neighbor)

    private static func renderPetRoomVignetteCGImage(genome: PetGenome) -> CGImage? {
        let w = 44
        let h = 42
        let buf = PixelBuffer(width: w, height: h)

        buf.fillRect(0, 0, w, h, hex: "#F2E4CE")
        for x in stride(from: 2, to: w, by: 6) {
            buf.fillRect(x, 0, 2, 32, hex: "#E8D7BC")
        }
        buf.drawRadialGlow(cx: 22, cy: 16, radius: 22, r: 255, g: 244, b: 214, maxAlpha: 0.48)

        buf.fillRect(0, 27, w, 5, hex: "#D6BE9C")
        buf.fillRect(0, 31, w, 1, hex: "#8F6743")
        buf.fillRect(0, 32, w, 10, hex: "#B5834E")
        buf.fillRect(0, 35, w, 1, hex: "#94673A")
        buf.fillRect(0, 39, w, 1, hex: "#94673A")
        buf.fillRect(6, 34, 32, 6, hex: "#B85D43")
        buf.fillRect(8, 35, 28, 4, hex: "#D99B76")
        buf.fillRect(10, 36, 24, 2, hex: "#F3E3CC")

        buf.fillRect(6, 5, 1, 3, hex: "#F59E0B")
        buf.fillRect(5, 6, 3, 1, hex: "#F59E0B")
        buf.fillRect(6, 6, 1, 1, hex: "#FFFFFF")
        buf.fillRect(37, 7, 1, 3, hex: "#F59E0B")
        buf.fillRect(36, 8, 3, 1, hex: "#F59E0B")
        buf.fillRect(37, 8, 1, 1, hex: "#FFFFFF")

        buf.blendRect(11, 36, 22, 2, hex: "#2B2026", alpha: 0.28)
        PetSpriteRenderer.drawShowcasePose(buf, x: 22, y: 37, genome: genome, tick: 12)
        buf.strokeRect(0, 0, w, h, hex: "#452917")
        return buf.makeCGImage()
    }

    // MARK: - 16×16 Red Pixel Paw Wax Seal

    private static func renderWaxSealCGImage() -> CGImage? {
        let buf = PixelBuffer(width: 16, height: 16)
        buf.fillRect(4, 1, 8, 14, hex: "#7F1D1D")
        buf.fillRect(2, 2, 12, 12, hex: "#7F1D1D")
        buf.fillRect(1, 4, 14, 8, hex: "#7F1D1D")
        buf.fillRect(4, 2, 8, 12, hex: "#B91C1C")
        buf.fillRect(2, 4, 12, 8, hex: "#B91C1C")
        buf.fillRect(3, 3, 10, 10, hex: "#DC2626")
        // Embossed cream pixel paw inside wax seal
        buf.fillRect(5, 5, 2, 2, hex: "#FDE68A")
        buf.fillRect(9, 5, 2, 2, hex: "#FDE68A")
        buf.fillRect(4, 8, 2, 2, hex: "#FDE68A")
        buf.fillRect(10, 8, 2, 2, hex: "#FDE68A")
        buf.fillRect(6, 8, 4, 3, hex: "#FEF3C7")
        return buf.makeCGImage()
    }
}
