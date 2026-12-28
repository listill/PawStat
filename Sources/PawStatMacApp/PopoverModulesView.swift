#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PawStatCore
import PawStatPixelScene

// MARK: - Zero-Overhead Native macOS Bluetooth Hardware Icon Cache & Peripheral Row Views

/// Caches macOS native 3D hardware icons (`UTType` -> `NSWorkspace.shared.icon(for:)`) and
/// SF Symbol availability lookups so each device type is resolved at most once (< 50KB RAM, 0% CPU).
@MainActor
final class BluetoothDeviceIconCache {
    static let shared = BluetoothDeviceIconCache()

    private var iconCache: [String: NSImage?] = [:]
    private var symbolAvailabilityCache: [String: Bool] = [:]

    private init() {}

    func nativeIcon(for device: BluetoothBatteryDevice) -> NSImage? {
        let uti = device.systemUTTypeIdentifier
        if let cached = iconCache[uti] {
            return cached
        }
        var resolved: NSImage? = nil
        if let ut = UTType(uti), ut.isDeclared {
            let img = NSWorkspace.shared.icon(for: ut)
            if img.size.width > 0 && img.size.height > 0 {
                resolved = img
            }
        }
        iconCache[uti] = resolved
        return resolved
    }

    func resolvedSymbol(_ primary: String, fallback: String) -> String {
        if let ok = symbolAvailabilityCache[primary] {
            return ok ? primary : fallback
        }
        let exists = NSImage(systemSymbolName: primary, accessibilityDescription: nil) != nil
        symbolAvailabilityCache[primary] = exists
        return exists ? primary : fallback
    }
}

/// Renders the native macOS `CoreTypes` hardware icon for a Bluetooth peripheral inside a subtle
/// Swiss-matte well, falling back gracefully to an official SF Symbol on older macOS releases.
struct BluetoothDeviceIconView: View {
    let device: BluetoothBatteryDevice
    var size: CGFloat = 22
    let theme: PawTheme

    var body: some View {
        let corner = max(5, size * 0.24)
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(theme.rowBg)
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .stroke(theme.borderSubtle, lineWidth: 0.75)
                )

            if let nsImg = BluetoothDeviceIconCache.shared.nativeIcon(for: device) {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size - 3, height: size - 3)
            } else {
                let sym = BluetoothDeviceIconCache.shared.resolvedSymbol(
                    device.sfSymbolName,
                    fallback: "dot.radiowaves.left.and.right"
                )
                Image(systemName: sym)
                    .font(.system(size: size * 0.52, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Reusable Swiss-matte Bluetooth peripheral row supporting both compact (Menu Bar Popover)
/// and expanded (Hover Inspector & Main Window Hardware Details) layouts, including split
/// AirPods/Beats Left / Right / Charging Case battery meters.
struct BluetoothPeripheralRowView: View {
    let device: BluetoothBatteryDevice
    let theme: PawTheme
    var compact: Bool = true

    private func levelColor(for percent: Int, charging: Bool = false) -> Color {
        if charging { return theme.accentGreen }
        if percent <= 10 { return theme.accentRed }
        if percent < 20 { return theme.accentAmber }
        return theme.accentBlue
    }

    private func textColor(for percent: Int, charging: Bool = false) -> Color {
        if charging { return theme.accentGreen }
        if percent <= 10 { return theme.accentRed }
        if percent < 20 { return theme.accentAmber }
        return theme.textPrimary
    }

    private var leftBudSymbol: String {
        let cache = BluetoothDeviceIconCache.shared
        switch device.kind {
        case .airPodsPro:
            return cache.resolvedSymbol("airpodpro.left", fallback: "l.circle.fill")
        case .airPodsGen3Or4:
            return cache.resolvedSymbol("airpod.gen3.left", fallback: "l.circle.fill")
        case .beatsEarbuds:
            return cache.resolvedSymbol("beats.fit.pro.left", fallback: "l.circle.fill")
        default:
            return cache.resolvedSymbol("airpod.left", fallback: "l.circle.fill")
        }
    }

    private var rightBudSymbol: String {
        let cache = BluetoothDeviceIconCache.shared
        switch device.kind {
        case .airPodsPro:
            return cache.resolvedSymbol("airpodpro.right", fallback: "r.circle.fill")
        case .airPodsGen3Or4:
            return cache.resolvedSymbol("airpod.gen3.right", fallback: "r.circle.fill")
        case .beatsEarbuds:
            return cache.resolvedSymbol("beats.fit.pro.right", fallback: "r.circle.fill")
        default:
            return cache.resolvedSymbol("airpod.right", fallback: "r.circle.fill")
        }
    }

    private var pairBudSymbol: String {
        BluetoothDeviceIconCache.shared.resolvedSymbol(device.sfSymbolName, fallback: "headphones")
    }

    private var caseSymbol: String {
        BluetoothDeviceIconCache.shared.resolvedSymbol(device.caseSFSymbolName, fallback: "battery.100")
    }

    var body: some View {
        if compact {
            compactLayout
        } else {
            expandedLayout
        }
    }

    private var compactLayout: some View {
        HStack(spacing: 8) {
            BluetoothDeviceIconView(device: device, size: 22, theme: theme)

            VStack(alignment: .leading, spacing: 1) {
                Text(device.name)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: 4) {
                    Text(device.typeDisplayName)
                        .font(.system(size: 9))
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                    if device.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(theme.accentGreen)
                    }
                }
            }

            Spacer(minLength: 4)

            if device.hasSplitEarbudBattery {
                HStack(spacing: 6) {
                    if device.leftPercent != nil || device.rightPercent != nil {
                        let minBud = min(device.leftPercent ?? 100, device.rightPercent ?? 100)
                        let budText: String = {
                            if let l = device.leftPercent, let r = device.rightPercent {
                                return l == r ? "\(l)%" : "L\(l) R\(r)"
                            } else if let l = device.leftPercent {
                                return "L \(l)%"
                            } else if let r = device.rightPercent {
                                return "R \(r)%"
                            }
                            return "\(device.percent)%"
                        }()
                        HStack(spacing: 2.5) {
                            Image(systemName: pairBudSymbol)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(minBud < 20 ? levelColor(for: minBud) : theme.textSecondary)
                            Text(budText)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(textColor(for: minBud, charging: device.isCharging))
                        }
                    }

                    if let casePct = device.casePercent {
                        HStack(spacing: 2.5) {
                            Image(systemName: caseSymbol)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(casePct < 20 ? levelColor(for: casePct) : theme.textMuted)
                            Text("\(casePct)%")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(textColor(for: casePct))
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            } else {
                let barColor = levelColor(for: device.percent, charging: device.isCharging)
                HStack(spacing: 6) {
                    PixelSegmentBar(
                        progress: Double(device.percent) / 100.0,
                        segments: 8,
                        activeColor: barColor,
                        trackColor: theme.controlBg,
                        height: 5,
                        spacing: 1.5
                    )
                    .frame(width: 50)
                    Text("\(device.percent)%")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(textColor(for: device.percent, charging: device.isCharging))
                        .frame(width: 32, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, 1)
    }

    private var expandedLayout: some View {
        let primaryColor = levelColor(for: device.percent, charging: device.isCharging)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 9) {
                BluetoothDeviceIconView(device: device, size: 28, theme: theme)

                VStack(alignment: .leading, spacing: 3) {
                    Text(device.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    HStack(spacing: 5) {
                        Text(device.typeDisplayName)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(theme.controlBg)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                        if device.isCharging {
                            HStack(spacing: 2) {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 8))
                                Text(L("充电中", "Charging"))
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(theme.accentGreen)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(theme.accentGreen.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                }

                Spacer(minLength: 4)

                if !device.hasSplitEarbudBattery {
                    Text("\(device.percent)%")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(textColor(for: device.percent, charging: device.isCharging))
                }
            }

            if device.hasSplitEarbudBattery {
                HStack(spacing: 6) {
                    if let l = device.leftPercent {
                        splitCell(title: L("左耳", "Left"), symbol: leftBudSymbol, percent: l, charging: device.isCharging)
                    }
                    if let r = device.rightPercent {
                        splitCell(title: L("右耳", "Right"), symbol: rightBudSymbol, percent: r, charging: device.isCharging)
                    }
                    if let c = device.casePercent {
                        splitCell(title: L("充电盒", "Case"), symbol: caseSymbol, percent: c, charging: false)
                    }
                }
            } else {
                PixelSegmentBar(
                    progress: Double(device.percent) / 100.0,
                    segments: 18,
                    activeColor: primaryColor,
                    trackColor: theme.controlBg,
                    height: 6,
                    spacing: 2
                )
            }
        }
        .padding(8)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 0.75)
        )
    }

    private func splitCell(title: String, symbol: String, percent: Int, charging: Bool) -> some View {
        let barColor = levelColor(for: percent, charging: charging)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(percent < 20 ? barColor : theme.textSecondary)
                Text(title)
                    .font(.system(size: 9.5))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(percent)%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(textColor(for: percent, charging: charging))
            }
            PixelSegmentBar(
                progress: Double(percent) / 100.0,
                segments: 8,
                activeColor: barColor,
                trackColor: theme.controlBg,
                height: 4.5,
                spacing: 1.5
            )
        }
        .padding(.horizontal, 6.5)
        .padding(.vertical, 5.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 0.75)
        )
    }
}

// MARK: - Signature PawStat Pixel-Block Meters & Oscilloscope Telemetry Line Charts (Zero Circular Rings!)

/// Lightweight CoreGraphics drawing surface that bypasses SwiftUI `Canvas` / Metal `RenderBox`,
/// preventing macOS 26/27 from allocating a 4 MB volatile GPU tile pool per chart or bar.
struct CoreGraphicsDrawView: NSViewRepresentable {
    let redrawKey: String
    let drawBlock: (CGContext, CGRect) -> Void

    final class DrawNSView: NSView {
        var redrawKey: String = ""
        var drawBlock: ((CGContext, CGRect) -> Void)?

        override var isFlipped: Bool { true }
        override var isOpaque: Bool { false }

        override func draw(_ dirtyRect: NSRect) {
            guard let cg = NSGraphicsContext.current?.cgContext else { return }
            drawBlock?(cg, bounds)
        }
    }

    func makeNSView(context: Context) -> DrawNSView {
        let v = DrawNSView()
        v.wantsLayer = true
        v.layerContentsRedrawPolicy = .onSetNeedsDisplay
        v.redrawKey = redrawKey
        v.drawBlock = drawBlock
        return v
    }

    func updateNSView(_ nsView: DrawNSView, context: Context) {
        nsView.drawBlock = drawBlock
        if nsView.redrawKey != redrawKey {
            nsView.redrawKey = redrawKey
            nsView.needsDisplay = true
        }
    }

    static func cgColor(_ color: Color, alpha: CGFloat? = nil) -> CGColor {
        let base = NSColor(color)
        if let alpha {
            return base.withAlphaComponent(alpha).cgColor
        }
        return base.cgColor
    }

    nonisolated static func fillVerticalGradient(
        in cg: CGContext,
        path: CGPath,
        topColor: CGColor,
        bottomColor: CGColor,
        topY: CGFloat,
        bottomY: CGFloat
    ) {
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        if let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [topColor, bottomColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            cg.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: topY),
                end: CGPoint(x: 0, y: bottomY),
                options: []
            )
        }
        cg.restoreGState()
    }
}

/// Discrete horizontal LED pixel-block bar rendered via pure CoreGraphics (0 Metal RenderBox pools).
struct PixelSegmentBar: View {
    let progress: Double // 0...1
    let segments: Int
    let activeColor: Color
    let trackColor: Color
    var height: CGFloat = 7
    var spacing: CGFloat = 2

    var body: some View {
        let count = max(1, segments)
        let filled = Int(round(min(1, max(0, progress)) * Double(count)))
        let activeCG = CoreGraphicsDrawView.cgColor(activeColor)
        let trackCG = CoreGraphicsDrawView.cgColor(trackColor)
        let key = "\(filled)/\(count)/\(Int(height))/\(activeCG.components?.first ?? 0)/\(trackCG.components?.first ?? 0)"

        CoreGraphicsDrawView(redrawKey: key) { cg, rect in
            guard rect.width > 0, rect.height > 0 else { return }
            let totalGap = spacing * CGFloat(max(0, count - 1))
            let segW = max(1, (rect.width - totalGap) / CGFloat(count))
            for idx in 0..<count {
                let x = CGFloat(idx) * (segW + spacing)
                let box = CGRect(x: x, y: 0, width: segW, height: rect.height)
                cg.setFillColor(idx < filled ? activeCG : trackCG)
                cg.addPath(CGPath(roundedRect: box, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
                cg.fillPath()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
}

/// Multi-category 2D Pixel Matrix (e.g., 20×3 = 60 blocks) rendered via pure CoreGraphics (0 Metal RenderBox pools).
struct PixelMemoryMatrix: View {
    let columns: Int
    let rows: Int
    let activeFraction: Double
    let wiredFraction: Double
    let compressedFraction: Double
    let activeColor: Color
    let wiredColor: Color
    let compressedColor: Color
    let emptyColor: Color

    var body: some View {
        let cols = max(1, columns)
        let rowCount = max(1, rows)
        let total = cols * rowCount
        let activeCount = Int(round(min(1, max(0, activeFraction)) * Double(total)))
        let wiredCount = Int(round(min(1 - activeFraction, max(0, wiredFraction)) * Double(total)))
        let compCount = Int(round(min(1 - activeFraction - wiredFraction, max(0, compressedFraction)) * Double(total)))
        let cellH: CGFloat = 8
        let gap: CGFloat = 2.5
        let totalH = CGFloat(rowCount) * cellH + CGFloat(max(0, rowCount - 1)) * gap

        let activeCG = CoreGraphicsDrawView.cgColor(activeColor)
        let wiredCG = CoreGraphicsDrawView.cgColor(wiredColor)
        let compCG = CoreGraphicsDrawView.cgColor(compressedColor)
        let emptyCG = CoreGraphicsDrawView.cgColor(emptyColor)
        let key = "\(activeCount):\(wiredCount):\(compCount):\(cols)x\(rowCount):\(emptyCG.components?.first ?? 0)"

        CoreGraphicsDrawView(redrawKey: key) { cg, rect in
            guard rect.width > 0, rect.height > 0 else { return }
            let cellW = max(1, (rect.width - gap * CGFloat(max(0, cols - 1))) / CGFloat(cols))
            for r in 0..<rowCount {
                let y = CGFloat(r) * (cellH + gap)
                for c in 0..<cols {
                    let idx = r * cols + c
                    let fillCG: CGColor
                    if idx < activeCount {
                        fillCG = activeCG
                    } else if idx < activeCount + wiredCount {
                        fillCG = wiredCG
                    } else if idx < activeCount + wiredCount + compCount {
                        fillCG = compCG
                    } else {
                        fillCG = emptyCG
                    }
                    let x = CGFloat(c) * (cellW + gap)
                    cg.setFillColor(fillCG)
                    cg.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: cellW, height: cellH), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
                    cg.fillPath()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: totalH)
    }
}

/// Windows Task Manager "Logical Processors" style mini scrolling oscilloscope line-graph tile (pure CoreGraphics).
struct CoreLineGraphTile: View {
    let label: String
    let values: [Double]
    let currentPercent: Double
    let strokeColor: Color
    let theme: PawTheme
    var height: CGFloat = 34
    var showPercent: Bool = false

    var body: some View {
        let series = values.count >= 2 ? values : [currentPercent, currentPercent]
        let strokeCG = CoreGraphicsDrawView.cgColor(strokeColor)
        let topGradCG = CoreGraphicsDrawView.cgColor(strokeColor, alpha: theme.isDark ? 0.30 : 0.20)
        let botGradCG = CoreGraphicsDrawView.cgColor(strokeColor, alpha: 0.03)
        let gridCG = CoreGraphicsDrawView.cgColor(theme.borderSubtle)
        let lastVal = Int((series.last ?? currentPercent).rounded())
        let midVal = Int((series[series.count / 2]).rounded())
        let firstVal = Int((series.first ?? currentPercent).rounded())
        let key = "\(theme.isDark ? 1 : 0)|\(series.count)|\(firstVal)|\(midVal)|\(lastVal)|\(Int(currentPercent.rounded()))"

        ZStack(alignment: .topLeading) {
            CoreGraphicsDrawView(redrawKey: key) { cg, rect in
                let w = rect.width
                let h = rect.height
                guard w > 1, h > 1 else { return }
                let padTop: CGFloat = 11
                let padBottom: CGFloat = 2
                let usableH = max(4, h - padTop - padBottom)

                // Subtle 2×2 oscilloscope internal gridlines
                cg.saveGState()
                cg.setStrokeColor(gridCG)
                cg.setLineWidth(0.6)
                cg.setLineDash(phase: 0, lengths: [1.5, 1.5])
                let midY = padTop + usableH * 0.5
                cg.move(to: CGPoint(x: 0, y: midY))
                cg.addLine(to: CGPoint(x: w, y: midY))
                let midX = w * 0.5
                cg.move(to: CGPoint(x: midX, y: 0))
                cg.addLine(to: CGPoint(x: midX, y: h))
                cg.strokePath()
                cg.restoreGState()

                let linePath = CGMutablePath()
                let areaPath = CGMutablePath()
                for (i, v) in series.enumerated() {
                    let x = (CGFloat(i) / CGFloat(max(1, series.count - 1))) * w
                    let norm = max(0, min(1, v / 100.0))
                    let y = h - padBottom - CGFloat(norm) * usableH
                    if i == 0 {
                        linePath.move(to: CGPoint(x: x, y: y))
                        areaPath.move(to: CGPoint(x: 0, y: h))
                        areaPath.addLine(to: CGPoint(x: x, y: y))
                    } else {
                        linePath.addLine(to: CGPoint(x: x, y: y))
                        areaPath.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                areaPath.addLine(to: CGPoint(x: w, y: h))
                areaPath.closeSubpath()

                CoreGraphicsDrawView.fillVerticalGradient(
                    in: cg,
                    path: areaPath,
                    topColor: topGradCG,
                    bottomColor: botGradCG,
                    topY: padTop,
                    bottomY: h
                )

                cg.saveGState()
                cg.addPath(linePath)
                cg.setStrokeColor(strokeCG)
                cg.setLineWidth(1.25)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.strokePath()
                cg.restoreGState()
            }

            HStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                if showPercent {
                    Spacer(minLength: 0)
                    Text(String(format: "%.0f%%", currentPercent))
                        .font(.system(size: 7.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 3.5)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 0.9)
        )
    }
}

/// Crisp interactive dual- or single-series oscilloscope telemetry line chart with subtle gridlines,
/// soft area fill, and live mouse-hover crosshair + timestamp/value readout pill (pure CoreGraphics).
struct DualTelemetryLineChart: View {
    let primary: [Double]
    var secondary: [Double] = []
    let maxVal: Double
    let primaryColor: Color
    var secondaryColor: Color = .clear
    let theme: PawTheme
    var height: CGFloat = 46
    var timestamps: [Int64] = []
    var primaryLabel: String = ""
    var secondaryLabel: String = ""
    var unit: String = "%"
    var secondaryUnit: String? = nil
    var formatAsSpeedKBps: Bool = false
    var range: HistoryRange = .oneMinute

    @State private var hoveredIndex: Int? = nil

    private static let fmt1M: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private static let fmtHourDay: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let fmtMultiDay: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd HH:mm"
        return f
    }()

    private func formatTimestamp(at index: Int) -> String {
        guard index >= 0 && index < timestamps.count else {
            let offset = max(0, primary.count - 1 - index)
            return offset == 0 ? L("当前", "Now") : L("-\(offset)点", "-\(offset)")
        }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamps[index]))
        switch range {
        case .oneMinute:
            return Self.fmt1M.string(from: date)
        case .oneHour, .twentyFourHours:
            return Self.fmtHourDay.string(from: date)
        case .sevenDays, .thirtyDays:
            return Self.fmtMultiDay.string(from: date)
        }
    }

    private func formatValue(_ value: Double, customUnit: String) -> String {
        if formatAsSpeedKBps {
            return ByteFormatter.formatSpeed(UInt64(max(0, value * 1024.0)))
        }
        if customUnit == "°C" || customUnit == "%" || customUnit == "W" {
            return String(format: "%.1f%@", value, customUnit)
        }
        return String(format: "%.1f %@", value, customUnit)
    }

    private func hoverReadoutText(for index: Int) -> String {
        let timeStr = formatTimestamp(at: index)
        let pVal = index < primary.count ? primary[index] : 0
        let pPrefix = primaryLabel.isEmpty ? "" : "\(primaryLabel) "
        var parts = [timeStr, "\(pPrefix)\(formatValue(pVal, customUnit: unit))"]
        if !secondary.isEmpty && index < secondary.count {
            let sVal = secondary[index]
            let sPrefix = secondaryLabel.isEmpty ? "" : "\(secondaryLabel) "
            let sUnit = secondaryUnit ?? unit
            parts.append("\(sPrefix)\(formatValue(sVal, customUnit: sUnit))")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        GeometryReader { geo in
            let chartW = max(1, geo.size.width)
            let activeIdx: Int? = {
                guard let idx = hoveredIndex, !primary.isEmpty else { return nil }
                return min(primary.count - 1, max(0, idx))
            }()
            let placeOnRight: Bool = {
                guard let idx = activeIdx, primary.count > 1 else { return false }
                return CGFloat(idx) / CGFloat(primary.count - 1) < 0.48
            }()

            let gridCG = CoreGraphicsDrawView.cgColor(theme.borderSubtle)
            let primaryCG = CoreGraphicsDrawView.cgColor(primaryColor)
            let primaryTopCG = CoreGraphicsDrawView.cgColor(primaryColor, alpha: theme.isDark ? 0.24 : 0.16)
            let primaryBotCG = CoreGraphicsDrawView.cgColor(primaryColor, alpha: 0.01)
            let primaryHaloCG = CoreGraphicsDrawView.cgColor(primaryColor, alpha: 0.28)
            let secondaryCG = CoreGraphicsDrawView.cgColor(secondaryColor)
            let secondaryHaloCG = CoreGraphicsDrawView.cgColor(secondaryColor, alpha: 0.26)
            let crosshairCG = CoreGraphicsDrawView.cgColor(theme.textPrimary, alpha: 0.45)
            let pLast = Int((primary.last ?? 0) * 10)
            let sLast = Int((secondary.last ?? 0) * 10)
            let key = "\(theme.isDark ? 1 : 0)|\(primary.count)|\(pLast)|\(sLast)|\(Int(maxVal))|\(activeIdx ?? -1)|\(timestamps.last ?? 0)"

            ZStack(alignment: placeOnRight ? .topTrailing : .topLeading) {
                CoreGraphicsDrawView(redrawKey: key) { cg, rect in
                    let w = rect.width
                    let h = rect.height
                    guard w > 1, h > 1 else { return }
                    let padY: CGFloat = 4
                    let usableH = max(1, h - padY * 2)
                    let denom = max(0.001, maxVal)

                    // Subtle horizontal oscilloscope gridlines (25% / 50% / 75%)
                    cg.saveGState()
                    cg.setStrokeColor(gridCG)
                    cg.setLineWidth(0.8)
                    cg.setLineDash(phase: 0, lengths: [2, 2])
                    for step in 1...3 {
                        let gy = padY + usableH * CGFloat(step) / 4.0
                        cg.move(to: CGPoint(x: 0, y: gy))
                        cg.addLine(to: CGPoint(x: w, y: gy))
                    }
                    cg.strokePath()
                    cg.restoreGState()

                    func xPos(index: Int, count: Int) -> CGFloat {
                        if count <= 1 { return w - 4 }
                        return (CGFloat(index) / CGFloat(count - 1)) * w
                    }

                    func yPos(value: Double) -> CGFloat {
                        let norm = max(0, min(1, value / denom))
                        return h - padY - CGFloat(norm) * usableH
                    }

                    func drawSeries(_ values: [Double], strokeCG: CGColor, fillArea: Bool, dashed: Bool) {
                        guard !values.isEmpty else { return }

                        if values.count == 1 {
                            let y = yPos(value: values[0])
                            let linePath = CGMutablePath()
                            linePath.move(to: CGPoint(x: 0, y: y))
                            linePath.addLine(to: CGPoint(x: w - 4, y: y))
                            if fillArea {
                                let areaPath = CGMutablePath()
                                areaPath.move(to: CGPoint(x: 0, y: h))
                                areaPath.addLine(to: CGPoint(x: 0, y: y))
                                areaPath.addLine(to: CGPoint(x: w - 4, y: y))
                                areaPath.addLine(to: CGPoint(x: w - 4, y: h))
                                areaPath.closeSubpath()
                                CoreGraphicsDrawView.fillVerticalGradient(
                                    in: cg,
                                    path: areaPath,
                                    topColor: primaryTopCG,
                                    bottomColor: primaryBotCG,
                                    topY: 0,
                                    bottomY: h
                                )
                            }
                            cg.saveGState()
                            cg.addPath(linePath)
                            cg.setStrokeColor(strokeCG)
                            cg.setLineWidth(1.4)
                            cg.setLineCap(.round)
                            cg.setLineDash(phase: 0, lengths: [3, 3])
                            cg.strokePath()
                            cg.restoreGState()

                            cg.setFillColor(strokeCG)
                            cg.addPath(CGPath(roundedRect: CGRect(x: w - 6.5, y: y - 2.5, width: 5, height: 5), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
                            cg.fillPath()
                            return
                        }

                        let linePath = CGMutablePath()
                        let areaPath = CGMutablePath()
                        var lastPt = CGPoint.zero

                        for (i, v) in values.enumerated() {
                            let pt = CGPoint(x: xPos(index: i, count: values.count), y: yPos(value: v))
                            lastPt = pt
                            if i == 0 {
                                linePath.move(to: pt)
                                areaPath.move(to: CGPoint(x: 0, y: h))
                                areaPath.addLine(to: pt)
                            } else {
                                linePath.addLine(to: pt)
                                areaPath.addLine(to: pt)
                            }
                        }
                        if fillArea {
                            areaPath.addLine(to: CGPoint(x: w, y: h))
                            areaPath.closeSubpath()
                            CoreGraphicsDrawView.fillVerticalGradient(
                                in: cg,
                                path: areaPath,
                                topColor: primaryTopCG,
                                bottomColor: primaryBotCG,
                                topY: 0,
                                bottomY: h
                            )
                        }
                        cg.saveGState()
                        cg.addPath(linePath)
                        cg.setStrokeColor(strokeCG)
                        cg.setLineWidth(dashed ? 1.4 : 1.8)
                        cg.setLineCap(.round)
                        cg.setLineJoin(.round)
                        if dashed {
                            cg.setLineDash(phase: 0, lengths: [3, 2])
                        }
                        cg.strokePath()
                        cg.restoreGState()

                        if !dashed && activeIdx == nil {
                            let sqRect = CGRect(x: max(0, lastPt.x - 2.5), y: lastPt.y - 2.5, width: 5, height: 5)
                            cg.setFillColor(strokeCG)
                            cg.addPath(CGPath(roundedRect: sqRect, cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
                            cg.fillPath()
                        }
                    }

                    drawSeries(primary, strokeCG: primaryCG, fillArea: true, dashed: false)
                    if !secondary.isEmpty {
                        drawSeries(secondary, strokeCG: secondaryCG, fillArea: false, dashed: true)
                    }

                    // Live Hover Hairline Crosshair + Glowing Square Pixel Markers
                    if let idx = activeIdx {
                        let hx = xPos(index: idx, count: primary.count)
                        cg.saveGState()
                        cg.setStrokeColor(crosshairCG)
                        cg.setLineWidth(1.0)
                        cg.setLineDash(phase: 0, lengths: [2, 2])
                        cg.move(to: CGPoint(x: hx, y: 0))
                        cg.addLine(to: CGPoint(x: hx, y: h))
                        cg.strokePath()
                        cg.restoreGState()

                        let py = yPos(value: primary[idx])
                        cg.setFillColor(primaryHaloCG)
                        cg.addPath(CGPath(roundedRect: CGRect(x: hx - 5, y: py - 5, width: 10, height: 10), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
                        cg.fillPath()
                        cg.setFillColor(primaryCG)
                        cg.addPath(CGPath(roundedRect: CGRect(x: hx - 2.75, y: py - 2.75, width: 5.5, height: 5.5), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
                        cg.fillPath()

                        if !secondary.isEmpty && idx < secondary.count {
                            let sy = yPos(value: secondary[idx])
                            cg.setFillColor(secondaryHaloCG)
                            cg.addPath(CGPath(roundedRect: CGRect(x: hx - 4.5, y: sy - 4.5, width: 9, height: 9), cornerWidth: 2, cornerHeight: 2, transform: nil))
                            cg.fillPath()
                            cg.setFillColor(secondaryCG)
                            cg.addPath(CGPath(roundedRect: CGRect(x: hx - 2.5, y: sy - 2.5, width: 5, height: 5), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
                            cg.fillPath()
                        }
                    }
                }

                if let idx = activeIdx {
                    Text(hoverReadoutText(for: idx))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(theme.cardBg.opacity(0.92))
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .stroke(theme.borderDefault, lineWidth: 0.8)
                        )
                        .padding(4)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    guard !primary.isEmpty else {
                        hoveredIndex = nil
                        return
                    }
                    if primary.count == 1 {
                        hoveredIndex = 0
                    } else {
                        let ratio = min(1.0, max(0.0, location.x / chartW))
                        hoveredIndex = Int(round(ratio * CGFloat(primary.count - 1)))
                    }
                case .ended:
                    hoveredIndex = nil
                }
            }
        }
        .frame(height: height)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - Multi-Category Sensor Helpers & Interactive 4-Point Fan Temperature Curve Editor

enum SensorCategoryFilter: String, CaseIterable, Identifiable {
    case all = "all"
    case temp = "temp"
    case power = "power"
    case electrical = "electrical"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L("全部", "All")
        case .temp: return L("温度", "Temp")
        case .power: return L("功耗", "Power")
        case .electrical: return L("电压电流", "V / A")
        }
    }

    func matches(_ sensor: SensorReading) -> Bool {
        switch self {
        case .all: return true
        case .temp: return sensor.category == "temp"
        case .power: return sensor.category == "power"
        case .electrical: return sensor.category == "voltage" || sensor.category == "current"
        }
    }
}

enum SensorReadingStyle {
    static func formattedValue(_ sensor: SensorReading) -> String {
        switch sensor.unit {
        case "RPM":
            return "\(Int(round(sensor.value))) RPM"
        case "V", "A":
            return String(format: "%.2f %@", sensor.value, sensor.unit)
        default:
            return String(format: "%.1f %@", sensor.value, sensor.unit)
        }
    }

    static func progressAndColor(_ sensor: SensorReading, theme: PawTheme) -> (Double, Color) {
        switch sensor.category {
        case "temp":
            let p = min(1.0, max(0.06, sensor.value / 100.0))
            let c = sensor.value >= 82 ? theme.accentRed : (sensor.value >= 68 ? theme.accentAmber : theme.accentBlue)
            return (p, c)
        case "fan":
            let p = min(1.0, max(0.05, sensor.value / 5500.0))
            return (p, theme.accentGreen)
        case "power":
            let p = min(1.0, max(0.05, sensor.value / 45.0))
            return (p, theme.accentAmber)
        case "voltage":
            let p = min(1.0, max(0.10, sensor.value / 24.0))
            return (p, theme.accentBlue)
        case "current":
            let p = min(1.0, max(0.08, abs(sensor.value) / 6.0))
            return (p, theme.accentGreen)
        default:
            return (min(1.0, max(0.08, sensor.value / 100.0)), theme.accentBlue)
        }
    }
}

/// Interactive Draggable 4-Point Temperature → Fan Speed Curve Canvas (`X: 30°C–100°C`, `Y: 0%–100%`).
/// Zero circular rings: crisp oscilloscope grid, blue curve polyline + area fill, live amber/green SoC crosshair,
/// and draggable square pixel control handles.
struct FanCurveInteractiveCanvas: View {
    let points: [FanCurvePoint]
    let currentTempCelsius: Double
    let evaluatedSpeedPercent: Double
    let theme: PawTheme
    var height: CGFloat = 148
    var interactive: Bool = true
    var onUpdatePoint: ((Int, Double, Double) -> Void)? = nil

    @State private var draggingPointId: Int? = nil

    private let minTemp: Double = 30.0
    private let maxTemp: Double = 100.0

    private var sortedPoints: [FanCurvePoint] {
        points.sorted { lhs, rhs in
            if lhs.tempCelsius == rhs.tempCelsius { return lhs.id < rhs.id }
            return lhs.tempCelsius < rhs.tempCelsius
        }
    }

    var body: some View {
        let padL: CGFloat = interactive ? 26 : 8
        let padR: CGFloat = interactive ? 10 : 8
        let padT: CGFloat = interactive ? 10 : 6
        let padB: CGFloat = interactive ? 18 : 6

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let usableW = max(10, w - padL - padR)
            let usableH = max(10, h - padT - padB)

            let xForTemp: (Double) -> CGFloat = { temp in
                let clamped = min(maxTemp, max(minTemp, temp))
                return padL + CGFloat((clamped - minTemp) / (maxTemp - minTemp)) * usableW
            }
            let yForSpeed: (Double) -> CGFloat = { pct in
                let clamped = min(100.0, max(0.0, pct))
                return padT + CGFloat(1.0 - clamped / 100.0) * usableH
            }

            let pts = sortedPoints

            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    let gridStyle = StrokeStyle(lineWidth: 0.75, dash: [2, 2])

                    // Horizontal gridlines (25%, 50%, 75%)
                    for pct in [25.0, 50.0, 75.0] {
                        let y = yForSpeed(pct)
                        var p = Path()
                        p.move(to: CGPoint(x: padL, y: y))
                        p.addLine(to: CGPoint(x: size.width - padR, y: y))
                        ctx.stroke(p, with: .color(theme.borderSubtle), style: gridStyle)
                    }

                    // Vertical gridlines (45°, 65°, 85°)
                    for t in [45.0, 65.0, 85.0] {
                        let x = xForTemp(t)
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: padT))
                        p.addLine(to: CGPoint(x: x, y: size.height - padB))
                        ctx.stroke(p, with: .color(theme.borderSubtle), style: gridStyle)
                    }

                    // Piecewise-linear curve polyline + soft area fill
                    if let first = pts.first, let last = pts.last {
                        var linePath = Path()
                        var areaPath = Path()
                        let bottomY = padT + usableH

                        let startPt = CGPoint(x: padL, y: yForSpeed(first.speedPercent))
                        linePath.move(to: startPt)
                        areaPath.move(to: CGPoint(x: padL, y: bottomY))
                        areaPath.addLine(to: startPt)

                        for pt in pts {
                            let cg = CGPoint(x: xForTemp(pt.tempCelsius), y: yForSpeed(pt.speedPercent))
                            linePath.addLine(to: cg)
                            areaPath.addLine(to: cg)
                        }

                        let endPt = CGPoint(x: padL + usableW, y: yForSpeed(last.speedPercent))
                        linePath.addLine(to: endPt)
                        areaPath.addLine(to: endPt)
                        areaPath.addLine(to: CGPoint(x: padL + usableW, y: bottomY))
                        areaPath.closeSubpath()

                        let grad = Gradient(colors: [
                            theme.accentBlue.opacity(theme.isDark ? 0.28 : 0.18),
                            theme.accentBlue.opacity(0.02)
                        ])
                        ctx.fill(
                            areaPath,
                            with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: padT), endPoint: CGPoint(x: 0, y: bottomY))
                        )
                        ctx.stroke(
                            linePath,
                            with: .color(theme.accentBlue),
                            style: StrokeStyle(lineWidth: interactive ? 2.0 : 1.6, lineCap: .round, lineJoin: .round)
                        )
                    }

                    // Live glowing vertical & horizontal crosshair at current SoC temp
                    let curX = xForTemp(currentTempCelsius)
                    let curY = yForSpeed(evaluatedSpeedPercent)
                    let liveColor = currentTempCelsius >= 80 ? theme.accentRed : (currentTempCelsius >= 68 ? theme.accentAmber : theme.accentGreen)

                    var vCross = Path()
                    vCross.move(to: CGPoint(x: curX, y: padT))
                    vCross.addLine(to: CGPoint(x: curX, y: padT + usableH))
                    ctx.stroke(vCross, with: .color(liveColor.opacity(0.70)), style: StrokeStyle(lineWidth: 1.1, dash: [3, 2]))

                    var hCross = Path()
                    hCross.move(to: CGPoint(x: padL, y: curY))
                    hCross.addLine(to: CGPoint(x: curX, y: curY))
                    ctx.stroke(hCross, with: .color(liveColor.opacity(0.45)), style: StrokeStyle(lineWidth: 1.0, dash: [2, 2]))

                    // Glowing live square pixel marker (zero circular rings!)
                    let haloRect = CGRect(x: curX - 5.5, y: curY - 5.5, width: 11, height: 11)
                    ctx.fill(Path(roundedRect: haloRect, cornerRadius: 2.5), with: .color(liveColor.opacity(0.28)))
                    let coreRect = CGRect(x: curX - 3, y: curY - 3, width: 6, height: 6)
                    ctx.fill(Path(roundedRect: coreRect, cornerRadius: 1.5), with: .color(liveColor))

                    // Static mini handles when non-interactive
                    if !interactive {
                        for pt in pts {
                            let cx = xForTemp(pt.tempCelsius)
                            let cy = yForSpeed(pt.speedPercent)
                            let r = CGRect(x: cx - 2.5, y: cy - 2.5, width: 5, height: 5)
                            ctx.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(theme.accentBlue))
                        }
                    }
                }

                // Axis tick labels (interactive mode)
                if interactive {
                    // Y axis labels
                    Text("100%")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .position(x: 13, y: padT + 4)
                    Text("50%")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .position(x: 13, y: yForSpeed(50))
                    Text("0%")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .position(x: 13, y: padT + usableH - 2)

                    // X axis labels
                    Text("30°C")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .position(x: padL + 10, y: h - 8)
                    Text("65°C")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .position(x: xForTemp(65), y: h - 8)
                    Text("100°C")
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .position(x: w - padR - 12, y: h - 8)

                    // Live floating current SoC readout tag
                    let liveColor = currentTempCelsius >= 80 ? theme.accentRed : (currentTempCelsius >= 68 ? theme.accentAmber : theme.accentGreen)
                    Text(String(format: "%.0f°→%.0f%%", currentTempCelsius, evaluatedSpeedPercent))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(liveColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(theme.cardBg.opacity(0.92))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(liveColor.opacity(0.55), lineWidth: 0.8))
                        .position(
                            x: min(w - padR - 34, max(padL + 34, xForTemp(currentTempCelsius))),
                            y: padT + 10
                        )
                        .allowsHitTesting(false)

                    // 4 Draggable Control Handles
                    ForEach(pts) { pt in
                        let isActive = draggingPointId == pt.id
                        let cx = xForTemp(pt.tempCelsius)
                        let cy = yForSpeed(pt.speedPercent)

                        ZStack {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(isActive ? theme.accentAmber : theme.cardBg)
                                .frame(width: isActive ? 13 : 11, height: isActive ? 13 : 11)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .stroke(isActive ? theme.accentAmber : theme.accentBlue, lineWidth: 2)
                                )
                                .shadow(color: (isActive ? theme.accentAmber : theme.accentBlue).opacity(0.35), radius: isActive ? 4 : 2)
                        }
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                        .pawInteractive(cornerRadius: 6, hoverOpacity: 0)
                        .position(x: cx, y: cy)
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("fanCurveSpace"))
                                .onChanged { value in
                                    draggingPointId = pt.id
                                    let clampedX = min(padL + usableW, max(padL, value.location.x))
                                    let clampedY = min(padT + usableH, max(padT, value.location.y))
                                    let nextTemp = minTemp + Double((clampedX - padL) / usableW) * (maxTemp - minTemp)
                                    let nextSpeed = (1.0 - Double((clampedY - padT) / usableH)) * 100.0
                                    onUpdatePoint?(pt.id, nextTemp, nextSpeed)
                                }
                                .onEnded { _ in
                                    draggingPointId = nil
                                }
                        )
                    }
                }
            }
            .coordinateSpace(name: "fanCurveSpace")
        }
        .frame(height: height)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - Popover Module Dispatcher (Used in both Real MenuBarExtra Popover and Live Settings Preview)

struct PopoverModuleCardView: View {
    let module: PopoverModuleKind
    @ObservedObject var controller: AppController
    let theme: PawTheme
    let isCompactPreview: Bool
    var isHovered: Bool = false
    var isSceneVisible: Bool = true

    @State private var pendingTerminateProcess: ProcessDisplayRow? = nil

    var body: some View {
        let _ = controller.appLanguage
        let snap = controller.snapshot
        Group {
            switch module {
            case .pixelRoom:
                pixelRoomCard(snap)
            case .cpuHistory:
                cpuHistoryCard(snap)
            case .coreRings:
                coreMatrixCard(snap)
            case .loadUptime:
                loadUptimeCard(snap)
            case .gpuGauges:
                gpuTileMatrixCard(snap)
            case .memoryRings:
                memoryPixelMatrixCard(snap)
            case .disks:
                disksBlockCard(snap)
            case .networkBidirectional:
                networkLineChartCard(snap)
            case .sensorsFans:
                sensorsTileMatrixCard(snap)
            case .batteryBluetooth:
                batteryPixelCard(snap)
            case .topProcesses:
                topProcessesCard(snap)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isHovered && module.supportsHoverDetail ? theme.accentBlue.opacity(0.65) : Color.clear, lineWidth: 1.2)
                .allowsHitTesting(false)
        )
    }

    // 1. Pixel Room Hero Module (Always shows live 2.5D cozy interactive pixel room!)
    private func pixelRoomCard(_ snap: PawStatSnapshot) -> some View {
        ZStack(alignment: .bottom) {
            CyberRoomSpriteView(
                snapshot: snap,
                genome: controller.genome,
                roomState: controller.petLife.room,
                pinnedBadgeIds: controller.petLife.pinnedBadgeIds,
                nightMode: controller.nightMode,
                ecoFps: true,
                burnInShift: controller.burnInShift,
                randomActionNonce: controller.randomActionNonce,
                coffeeActionNonce: controller.coffeeActionNonce,
                ballActionNonce: controller.ballActionNonce,
                randomEventActionNonce: controller.randomEventActionNonce,
                fillContainer: true,
                forceHeadphones: controller.shouldPetWearHeadphones,
                forceSleep: controller.isPetBreakSleeping,
                isVisible: isSceneVisible,
                onNarrativeChanged: { narrative in
                    Task { @MainActor in
                        controller.currentNarrative = narrative
                    }
                },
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
                }
            )
            .frame(height: 186)
            .background(Color(hex: 0x0D0E11))
            .pawInteractive(cornerRadius: 10, hoverOpacity: 0)

            HStack {
                Text("\(snap.hostName) · \(snap.chipName)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF4F4F5))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text("\(controller.genome.name) · \(snap.petActivityState.displayName)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xD4D4D8))
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(Color(hex: 0x0F1013).opacity(0.84))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderDefault, lineWidth: 1))
    }

    // 2. CPU Dual-Series Telemetry Line Chart (User blue + System amber)
    private func cpuHistoryCard(_ snap: PawStatSnapshot) -> some View {
        cardShell {
            HStack {
                Text(L("CPU 趋势", "CPU Trend"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(String(format: "%.0f%% · %.0f°C", snap.cpu.totalPercent, snap.thermal.socCelsius))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .monospacedDigit()
            }

            DualTelemetryLineChart(
                primary: controller.cpuHistory,
                secondary: controller.cpuSysHistory,
                maxVal: 100,
                primaryColor: theme.accentBlue,
                secondaryColor: theme.accentAmber,
                theme: theme,
                height: 44,
                primaryLabel: L("总", "Tot"),
                secondaryLabel: L("系统", "Sys"),
                unit: "%"
            )

            HStack {
                legendSquare(L("用户", "User"), color: theme.accentBlue)
                Text(String(format: "%.0f%%", snap.cpu.userPercent))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                legendSquare(L("系统", "System"), color: theme.accentAmber)
                Text(String(format: "%.0f%%", snap.cpu.systemPercent))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text(L(
                    String(format: "空闲 %.0f%%", snap.cpu.idlePercent),
                    String(format: "Idle %.0f%%", snap.cpu.idlePercent)
                ))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    // 3. Per-Core Logical Processor Mini Line-Graph Grid (Dynamic S / P / E Core Topology)
    private func coreTierColor(_ tier: CPUCoreTier) -> Color {
        switch tier {
        case .superCore: return theme.accentAmber
        case .performance: return theme.accentBlue
        case .efficiency: return theme.accentGreen
        }
    }

    private func coreGridColumnCount(for totalCores: Int) -> Int {
        switch totalCores {
        case ...8: return max(4, totalCores)
        case 9...10: return 5
        case 11...12: return 6
        case 13...14: return 7
        case 15...16: return 8
        case 17...18: return 6
        case 19...24: return 8
        default: return 8
        }
    }

    private func coreMatrixCard(_ snap: PawStatSnapshot) -> some View {
        let cores = snap.cpu.perCorePercent.isEmpty ? Array(repeating: snap.cpu.totalPercent, count: 14) : snap.cpu.perCorePercent
        let tiers = snap.cpu.resolvedCoreTiers(forCoreCount: cores.count)
        let labels = snap.cpu.resolvedCoreLabels(forCoreCount: cores.count)
        let summaries = snap.cpu.tierSummaries
        let summaryText = summaries.map { String(format: "%@ %.0f%%", $0.tier.shortPrefix, $0.percent) }.joined(separator: " · ")
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: coreGridColumnCount(for: cores.count))

        return cardShell {
            HStack {
                Text(L("全核实时曲线格 (\(cores.count)C)", "Per-Core Graphs (\(cores.count)C)"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(summaryText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
            }

            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(Array(cores.enumerated()), id: \.offset) { idx, pct in
                    let tier = idx < tiers.count ? tiers[idx] : .performance
                    let coreLabel = idx < labels.count ? labels[idx] : "C\(idx)"
                    CoreLineGraphTile(
                        label: coreLabel,
                        values: controller.coreHistorySeries(at: idx, fallback: pct),
                        currentPercent: pct,
                        strokeColor: coreTierColor(tier),
                        theme: theme,
                        height: cores.count > 16 ? 28 : 32,
                        showPercent: false
                    )
                }
            }

            HStack(spacing: 10) {
                ForEach(Array(summaries.enumerated()), id: \.offset) { idx, item in
                    if idx > 0 { Spacer(minLength: 4) }
                    legendSquare(item.tier.displayName, color: coreTierColor(item.tier))
                }
            }
        }
    }

    // 4. Load Average & Uptime
    private func loadUptimeCard(_ snap: PawStatSnapshot) -> some View {
        cardShell {
            HStack {
                Text(L("平均负载量", "Load Average"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(String(format: "%.2f · %.2f · %.2f", snap.cpu.loadAverage1m, snap.cpu.loadAverage5m, snap.cpu.loadAverage15m))
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
            }
            Divider().opacity(0.35)
            HStack {
                Text(L("持续在线时间", "Uptime"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(ByteFormatter.formatUptime(snap.uptimeSeconds))
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
            }
        }
    }

    // 5. GPU 4-Tile Pixel Grid Card (Zero Circles!)
    private func gpuTileMatrixCard(_ snap: PawStatSnapshot) -> some View {
        let totalMem = max(1.0, Double(snap.memory.totalBytes))
        let vramPct = min(100, (Double(snap.gpu.inUseMemoryBytes) / totalMem) * 100.0)
        let gpuTemp = max(32, snap.thermal.socCelsius + 3.2)

        return cardShell {
            HStack {
                Text(L("GPU 算力格卡", "GPU Compute"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(L("\(ByteFormatter.formatBytes(snap.gpu.inUseMemoryBytes)) 显存", "\(ByteFormatter.formatBytes(snap.gpu.inUseMemoryBytes)) VRAM"))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
            }

            HStack(spacing: 6) {
                pixelMetricTile(label: "GPU", value: String(format: "%.0f%%", snap.gpu.utilizationPercent), progress: snap.gpu.utilizationPercent / 100.0, color: theme.accentBlue)
                pixelMetricTile(label: L("显存", "VRAM"), value: String(format: "%.0f%%", vramPct), progress: vramPct / 100.0, color: theme.accentComp)
                pixelMetricTile(label: L("温度", "Temp"), value: String(format: "%.0f°", gpuTemp), progress: min(1, gpuTemp / 100.0), color: gpuTemp >= 80 ? theme.accentRed : theme.accentAmber)
                pixelMetricTile(label: L("功耗", "Power"), value: String(format: "%.1fW", snap.power.gpuWatts), progress: min(1, snap.power.gpuWatts / 25.0), color: theme.accentGreen)
            }
        }
    }

    // 6. Unified Memory 60-Block Pixel Matrix (Signature PawStat Widget!)
    private func memoryPixelMatrixCard(_ snap: PawStatSnapshot) -> some View {
        let total = max(1.0, Double(snap.memory.totalBytes))
        let totalGB = Int(round(total / 1_073_741_824.0))
        let usedGB = Double(snap.memory.usedBytes) / 1_073_741_824.0
        let usedPct = Int(round((Double(snap.memory.usedBytes) / total) * 100.0))
        let pressurePct: Int = {
            let base = Int(round((Double(snap.memory.usedBytes) / total) * 72.0))
            switch snap.memory.pressure {
            case .normal: return min(60, max(12, base))
            case .warn: return max(62, min(82, base + 14))
            case .critical: return max(85, min(99, base + 22))
            }
        }()
        let freeBytes = snap.memory.totalBytes > snap.memory.usedBytes ? (snap.memory.totalBytes - snap.memory.usedBytes) : 0

        return cardShell {
            HStack(alignment: .firstTextBaseline) {
                Text(L("统一内存 (\(totalGB) GB)", "Unified Memory (\(totalGB) GB)"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(String(format: "%.1f GB (%d%%)", usedGB, usedPct))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
            }

            // 20×3 = 60 discrete pixel LED cells showing Active / Wired / Compressed / Free!
            PixelMemoryMatrix(
                columns: 20,
                rows: 3,
                activeFraction: Double(snap.memory.activeBytes) / total,
                wiredFraction: Double(snap.memory.wiredBytes) / total,
                compressedFraction: Double(snap.memory.compressedBytes) / total,
                activeColor: theme.accentBlue,
                wiredColor: theme.accentAmber,
                compressedColor: theme.accentComp,
                emptyColor: theme.controlBg
            )

            // Pressure 12-cell LED bar
            HStack(spacing: 8) {
                Text(L("内存压力", "Pressure"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
                PixelSegmentBar(
                    progress: Double(pressurePct) / 100.0,
                    segments: 12,
                    activeColor: snap.memory.pressure == .critical ? theme.accentRed : (snap.memory.pressure == .warn ? theme.accentAmber : theme.accentGreen),
                    trackColor: theme.controlBg,
                    height: 6,
                    spacing: 2
                )
                Text("\(pressurePct)%")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 30, alignment: .trailing)
            }

            // Compact 2×2 breakdown
            HStack(spacing: 12) {
                VStack(spacing: 4) {
                    memBreakdownRow(L("活跃", "Active"), ByteFormatter.formatBytes(snap.memory.activeBytes), color: theme.accentBlue)
                    memBreakdownRow(L("压缩", "Compressed"), ByteFormatter.formatBytes(snap.memory.compressedBytes), color: theme.accentComp)
                }
                VStack(spacing: 4) {
                    memBreakdownRow(L("联动", "Wired"), ByteFormatter.formatBytes(snap.memory.wiredBytes), color: theme.accentAmber)
                    memBreakdownRow(L("可用", "Free"), ByteFormatter.formatBytes(freeBytes), color: theme.controlBg)
                }
            }
        }
    }

    // 7. Disks Pixel Block Bars (Zero Circles!)
    private func disksBlockCard(_ snap: PawStatSnapshot) -> some View {
        let vols = snap.volumes.isEmpty
            ? [VolumeMetrics(name: "Macintosh HD", mountPoint: "/", isExternal: false, totalBytes: 500_000_000_000, freeBytes: 250_000_000_000, readBytesPerSec: 0, writeBytesPerSec: 0)]
            : snap.volumes

        return cardShell {
            ForEach(vols.prefix(3)) { vol in
                let used = vol.totalBytes > vol.freeBytes ? (vol.totalBytes - vol.freeBytes) : 0
                let pct = vol.totalBytes > 0 ? Int(round(Double(used) / Double(vol.totalBytes) * 100.0)) : 0
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(vol.name + (vol.isExternal ? L(" (外接)", " (Ext)") : ""))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text(L("\(ByteFormatter.formatBytes(vol.freeBytes)) 可用 · \(pct)%", "\(ByteFormatter.formatBytes(vol.freeBytes)) free · \(pct)%"))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                    }
                    PixelSegmentBar(
                        progress: Double(pct) / 100.0,
                        segments: 18,
                        activeColor: pct >= 88 ? theme.accentRed : theme.accentBlue,
                        trackColor: theme.controlBg,
                        height: 6,
                        spacing: 2
                    )
                }
            }
        }
    }

    // 8. Dual-Series Network Live Line Chart (Download Blue + Upload Emerald)
    private func networkLineChartCard(_ snap: PawStatSnapshot) -> some View {
        let maxNet = max(32.0, (controller.netRxHistory + controller.netTxHistory).max() ?? 32.0)

        return cardShell {
            HStack {
                Text(L("网络实时折线 · \(snap.network.activeInterface)", "Network · \(snap.network.activeInterface)"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5).fill(theme.accentBlue).frame(width: 7, height: 7)
                        Text("↓\(ByteFormatter.formatSpeed(snap.network.rxBytesPerSec))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                    }
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5).fill(theme.accentGreen).frame(width: 7, height: 7)
                        Text("↑\(ByteFormatter.formatSpeed(snap.network.txBytesPerSec))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                    }
                }
            }

            DualTelemetryLineChart(
                primary: controller.netRxHistory,
                secondary: controller.netTxHistory,
                maxVal: maxNet,
                primaryColor: theme.accentBlue,
                secondaryColor: theme.accentGreen,
                theme: theme,
                height: 44,
                primaryLabel: "↓",
                secondaryLabel: "↑",
                formatAsSpeedKBps: true
            )
        }
    }

    // 9. Sensors & Fans Multi-Tile Pixel Block Grid (Zero Circles!)
    private func sensorsTileMatrixCard(_ snap: PawStatSnapshot) -> some View {
        let cpuTemp = snap.thermal.socCelsius
        let gpuTemp = snap.sensors.first(where: { $0.id == "gpu_core" })?.value ?? max(32, cpuTemp + 3.2)
        let fans = snap.fans
        let fanModeTag = controller.fanControlState.mode == .auto ? "" : " · \(controller.fanControlState.mode.shortLabel)"

        return cardShell {
            HStack {
                Text(L("传感器与散热\(fanModeTag)", "Thermals & Fans\(fanModeTag)"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(L(
                    String(format: "%.1fW · 今日 %@", snap.power.totalWatts, controller.todayCostFormatted),
                    String(format: "%.1fW · Today %@", snap.power.totalWatts, controller.todayCostFormatted)
                ))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.accentAmber)
            }

            HStack(spacing: 8) {
                pixelSensorTile(
                    label: L("CPU 温度", "CPU Temp"),
                    value: String(format: "%.0f°C", cpuTemp),
                    sub: String(format: "%.1fW", snap.power.cpuWatts),
                    progress: min(1, cpuTemp / 100.0),
                    color: cpuTemp >= 80 ? theme.accentRed : theme.accentBlue
                )
                pixelSensorTile(
                    label: L("GPU 温度", "GPU Temp"),
                    value: String(format: "%.0f°C", gpuTemp),
                    sub: String(format: "%.1fW", snap.power.gpuWatts),
                    progress: min(1, gpuTemp / 100.0),
                    color: gpuTemp >= 80 ? theme.accentRed : theme.accentAmber
                )
                if fans.count >= 2 {
                    let avgPct = (fans[0].speedPercent + fans[1].speedPercent) / 2.0
                    pixelSensorTile(
                        label: L("左/右风扇", "L/R Fans"),
                        value: "\(fans[0].currentRpm)",
                        sub: "R \(fans[1].currentRpm) RPM",
                        progress: min(1, max(0.04, avgPct / 100.0)),
                        color: theme.accentGreen
                    )
                } else if let fan = fans.first {
                    let pct = Int(round(fan.speedPercent))
                    pixelSensorTile(
                        label: fan.name,
                        value: "\(fan.currentRpm)",
                        sub: fan.targetRpm.map { L("目标 \($0)", "Target \($0)") } ?? "RPM (\(pct)%)",
                        progress: min(1, max(0.04, fan.speedPercent / 100.0)),
                        color: theme.accentGreen
                    )
                } else {
                    let fanPct = min(100, max(0, Int(round(Double(snap.thermal.fanRpm) / 5000.0 * 100.0))))
                    pixelSensorTile(
                        label: L("散热状态", "Cooling"),
                        value: snap.thermal.fanRpm > 0 ? "\(snap.thermal.fanRpm)" : L("静音", "Silent"),
                        sub: snap.thermal.fanRpm > 0 ? "RPM (\(fanPct)%)" : L("被动散热", "Passive"),
                        progress: snap.thermal.fanRpm > 0 ? Double(fanPct) / 100.0 : 0.12,
                        color: theme.accentGreen
                    )
                }
            }
        }
    }

    // 10. Battery Pixel-LED Bar & Bluetooth Peripherals
    private func batteryPixelCard(_ snap: PawStatSnapshot) -> some View {
        cardShell {
            if let bat = snap.battery {
                HStack {
                    Text(L("电池电量", "Battery"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textMuted)
                    Spacer()
                    if let mins = bat.timeRemainingMinutes {
                        let timeStr = "\(mins / 60):\(String(format: "%02d", mins % 60))"
                        let status = bat.isCharging
                            ? L("还需 \(timeStr) 充满", "\(timeStr) to full")
                            : L("剩余 \(timeStr)", "\(timeStr) left")
                        Text("\(bat.chargePercent)% · \(status)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                    } else {
                        Text("\(bat.chargePercent)% · \(bat.isPluggedIn ? L("AC 供电", "AC Power") : String(format: "%.1fW", bat.wattage))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                    }
                }

                PixelSegmentBar(
                    progress: Double(bat.chargePercent) / 100.0,
                    segments: 20,
                    activeColor: bat.isCharging ? theme.accentGreen : (bat.chargePercent <= 20 ? theme.accentAmber : theme.accentBlue),
                    trackColor: theme.controlBg,
                    height: 8,
                    spacing: 2
                )
            } else {
                HStack {
                    Text(L("电源供电", "Power"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textMuted)
                    Spacer()
                    Text(L(
                        String(format: "AC 常亮 · %.1fW · 今日 %@", snap.power.totalWatts, controller.todayCostFormatted),
                        String(format: "AC Power · %.1fW · Today %@", snap.power.totalWatts, controller.todayCostFormatted)
                    ))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                }
            }

            if !snap.bluetoothDevices.isEmpty {
                Divider().opacity(0.35)
                VStack(spacing: 6) {
                    ForEach(snap.bluetoothDevices.prefix(5)) { dev in
                        BluetoothPeripheralRowView(device: dev, theme: theme, compact: true)
                    }
                }
            }
        }
    }

    // 11. Active Processes & AI Monitor (Configurable 5/10/15, Sort Memory/CPU, Group by App)
    private func topProcessesCard(_ snap: PawStatSnapshot) -> some View {
        let effectiveLimit = isCompactPreview ? 5 : min(15, controller.processDisplayLimit)
        let rows = controller.displayedProcesses(limit: effectiveLimit)

        return cardShell {
            HStack(spacing: 6) {
                Text(L("活跃进程与 AI 监控", "Top Processes & AI"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(String(format: "%.1fW", snap.power.totalWatts))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.accentGreen)
            }

            if !isCompactPreview {
                HStack(spacing: 5) {
                    // Count pills: 5 / 10 / 15
                    HStack(spacing: 2) {
                        ForEach([5, 10, 15], id: \.self) { cnt in
                            let active = effectiveLimit == cnt
                            Button {
                                controller.processDisplayLimit = cnt
                            } label: {
                                Text("\(cnt)")
                                    .font(.system(size: 9.5, weight: active ? .semibold : .medium, design: .monospaced))
                                    .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 2.5)
                                    .background(active ? theme.segActiveBg : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .pawInteractive(cornerRadius: 4, hoverOpacity: active ? 0.04 : 0.10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(theme.segmentedBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    // Sort toggle: 内存 / CPU
                    HStack(spacing: 2) {
                        ForEach(ProcessSortMode.allCases) { mode in
                            let active = controller.processSortMode == mode
                            Button {
                                controller.processSortMode = mode
                            } label: {
                                Text(mode.shortLabel)
                                    .font(.system(size: 9.5, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(active ? theme.segActiveBg : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .pawInteractive(cornerRadius: 4, hoverOpacity: active ? 0.04 : 0.10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(theme.segmentedBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Spacer(minLength: 2)

                    // Group by App toggle
                    Button {
                        controller.groupProcessesByApp.toggle()
                    } label: {
                        Text(controller.groupProcessesByApp ? L("已合并", "Grouped") : L("合并", "Group"))
                            .font(.system(size: 9.5, weight: controller.groupProcessesByApp ? .semibold : .medium))
                            .foregroundStyle(controller.groupProcessesByApp ? theme.accentBlue : theme.textMuted)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(controller.groupProcessesByApp ? theme.accentBlue.opacity(0.14) : theme.segmentedBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(controller.groupProcessesByApp ? theme.accentBlue.opacity(0.45) : theme.borderSubtle, lineWidth: 0.8)
                            )
                            .pawInteractive(cornerRadius: 5, hoverOpacity: 0.10)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 5) {
                ForEach(rows) { proc in
                    HStack(spacing: 6) {
                        Text(proc.label)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        if proc.isGrouped && proc.processCount > 1 {
                            Text("×\(proc.processCount)")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(theme.accentBlue)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(theme.accentBlue.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                        }
                        Spacer(minLength: 4)
                        Text(String(format: "%.1f%%", proc.cpuPercent))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(controller.processSortMode == .cpu ? theme.accentBlue : theme.textSecondary)
                            .frame(width: 44, alignment: .trailing)
                        Text(ByteFormatter.formatBytes(proc.memoryBytes))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(controller.processSortMode == .memory ? theme.textPrimary : theme.textSecondary)
                            .frame(width: 58, alignment: .trailing)

                        if !isCompactPreview {
                            HStack(spacing: 3) {
                                Button {
                                    controller.copyProcessPID(pid: proc.pid)
                                } label: {
                                    Image(systemName: "number")
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundStyle(theme.textMuted)
                                        .frame(width: 16, height: 16)
                                        .background(theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help(L("拷贝 PID \(proc.pid)", "Copy PID \(proc.pid)"))

                                Button {
                                    controller.revealProcessInFinder(pid: proc.pid)
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundStyle(theme.textMuted)
                                        .frame(width: 16, height: 16)
                                        .background(theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help(L("在访达中定位", "Reveal in Finder"))

                                Button {
                                    pendingTerminateProcess = proc
                                } label: {
                                    Image(systemName: "power")
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundStyle(theme.accentRed.opacity(0.85))
                                        .frame(width: 16, height: 16)
                                        .background(theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help(L("温和退出 \(proc.label)", "Quit \(proc.label)"))
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(theme.rowBg)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
            .alert(
                L("确认温和退出进程？", "Quit Process?"),
                isPresented: Binding(
                    get: { pendingTerminateProcess != nil },
                    set: { if !$0 { pendingTerminateProcess = nil } }
                ),
                presenting: pendingTerminateProcess
            ) { target in
                Button(L("取消", "Cancel"), role: .cancel) {
                    pendingTerminateProcess = nil
                }
                Button(L("温和退出", "Quit"), role: .destructive) {
                    _ = controller.terminateUserProcess(pid: target.pid, name: target.label)
                    pendingTerminateProcess = nil
                }
            } message: { target in
                Text(L(
                    "将向「\(target.label)」(PID \(target.pid)) 发送温和退出请求（SIGTERM）。",
                    "Send a gentle quit signal (SIGTERM) to \"\(target.label)\" (PID \(target.pid))."
                ))
            }
        }
    }

    // MARK: - Helpers

    private func cardShell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderDefault, lineWidth: 1))
    }

    private func legendSquare(_ text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 7, height: 7)
            Text(text).font(.system(size: 10.5)).foregroundStyle(theme.textSecondary)
        }
    }

    private func memBreakdownRow(_ title: String, _ value: String, color: Color) -> some View {
        HStack {
            legendSquare(title, color: color)
            Spacer()
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
        }
    }

    private func pixelMetricTile(label: String, value: String, progress: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(theme.textMuted)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            PixelSegmentBar(progress: progress, segments: 6, activeColor: color, trackColor: theme.controlBg, height: 4.5, spacing: 1.5)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderSubtle, lineWidth: 1))
    }

    private func pixelSensorTile(label: String, value: String, sub: String, progress: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(theme.textMuted)
            Text(value)
                .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
            Text(sub)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            PixelSegmentBar(progress: progress, segments: 8, activeColor: color, trackColor: theme.controlBg, height: 5, spacing: 1.5)
                .padding(.top, 2)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))
    }
}

// MARK: - Standalone Floating Hover Detail Panel (Separate Non-Activating NSPanel to the Left of MenuBarExtra!)

enum TertiaryChartMetric: String, Equatable {
    case cpu
    case gpu
    case memory
    case network
    case sensors
    case battery

    var title: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return L("统一内存", "Memory")
        case .network: return L("网络吞吐", "Network")
        case .sensors: return L("温控与功耗", "Thermals & Power")
        case .battery: return L("电池与功耗", "Battery & Power")
        }
    }
}

@MainActor
final class HoverDetailPanelState: ObservableObject {
    @Published var module: PopoverModuleKind? = nil
    @Published var isHoveringPanel: Bool = false
    @Published var isHoveringTertiary: Bool = false
    @Published var activeTertiaryContent: TertiaryPanelContent? = nil
}

private struct HoverInspectorMetrics: Equatable {
    var headerHeight: CGFloat = 0
    var bodyHeight: CGFloat = 0
}

private struct HoverInspectorMetricsKey: PreferenceKey {
    static let defaultValue = HoverInspectorMetrics()
    static func reduce(value: inout HoverInspectorMetrics, nextValue: () -> HoverInspectorMetrics) {
        let next = nextValue()
        if next.headerHeight > 0 { value.headerHeight = next.headerHeight }
        if next.bodyHeight > 0 { value.bodyHeight = next.bodyHeight }
    }
}

/// Transparent AppKit tracking overlay using `.activeAlways` so hover events fire reliably
/// inside `MenuBarExtra(.window)` and non-activating `NSPanel`s even when another app is active.
/// Returns `nil` from `hitTest` so scrolling, clicking, and charts pass through completely untouched.
struct AlwaysActiveHoverOverlay: NSViewRepresentable {
    let onHover: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingNSView {
        let view = TrackingNSView()
        view.onHover = onHover
        return view
    }

    func updateNSView(_ nsView: TrackingNSView, context: Context) {
        nsView.onHover = onHover
    }

    final class TrackingNSView: NSView {
        var onHover: ((Bool) -> Void)?
        private var trackingArea: NSTrackingArea?
        private var isInside: Bool = false

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            isInside = true
            onHover?(true)
        }

        override func mouseExited(with event: NSEvent) {
            isInside = false
            onHover?(false)
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil && isInside {
                isInside = false
                onHover?(false)
            }
        }
    }
}

/// Transparent AppKit mouse-scrub tracking overlay (`.activeAlways` + `.mouseMoved`)
/// so chart scrubbing works seamlessly even inside non-activating Level-3 `NSPanel`s.
struct AlwaysActiveScrubOverlay: NSViewRepresentable {
    let onPositionChanged: (CGFloat?) -> Void

    func makeNSView(context: Context) -> ScrubTrackingNSView {
        let view = ScrubTrackingNSView()
        view.onPositionChanged = onPositionChanged
        return view
    }

    func updateNSView(_ nsView: ScrubTrackingNSView, context: Context) {
        nsView.onPositionChanged = onPositionChanged
    }

    final class ScrubTrackingNSView: NSView {
        var onPositionChanged: ((CGFloat?) -> Void)?
        private var trackingArea: NSTrackingArea?

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        private func emitNormalizedX(from event: NSEvent) {
            let local = convert(event.locationInWindow, from: nil)
            let w = max(1, bounds.width)
            let ratio = min(1.0, max(0.0, local.x / w))
            onPositionChanged?(ratio)
        }

        override func mouseEntered(with event: NSEvent) {
            emitNormalizedX(from: event)
        }

        override func mouseMoved(with event: NSEvent) {
            emitNormalizedX(from: event)
        }

        override func mouseExited(with event: NSEvent) {
            onPositionChanged?(nil)
        }
    }
}

/// Level-3 Expanded Interactive History Graph Panel View (large scrubbable chart + floating dark timestamp tooltip + range selector).
struct TertiaryHistoryChartPanelView: View {
    let metric: TertiaryChartMetric
    @ObservedObject var controller: AppController
    @Environment(\.colorScheme) private var systemScheme
    let onHoverChange: (Bool) -> Void

    @State private var scrubRatio: CGFloat? = nil

    private var theme: PawTheme {
        controller.resolvedTheme(systemScheme: systemScheme)
    }

    private struct SeriesBundle {
        let primary: [Double]
        let secondary: [Double]
        let maxVal: Double
        let primaryColor: Color
        let secondaryColor: Color
        let primaryLabel: String
        let secondaryLabel: String
        let unit: String
        let secondaryUnit: String?
        let formatAsSpeedKBps: Bool
        let statsLine: String
        let count: Int
    }

    private func resolveSeries() -> SeriesBundle {
        let range = controller.selectedHistoryRange
        let snap = controller.snapshot
        switch metric {
        case .cpu:
            let p = controller.historySeries(for: range, metric: \.cpuPercent)
            let s = controller.historySeries(for: range, metric: \.cpuSystemPercent)
            let st = controller.historySummary(for: range, metric: \.cpuPercent)
            return SeriesBundle(
                primary: p.isEmpty ? [snap.cpu.totalPercent] : p,
                secondary: s.isEmpty ? [snap.cpu.systemPercent] : s,
                maxVal: 100,
                primaryColor: theme.accentBlue,
                secondaryColor: Color(hex: 0xF43F5E),
                primaryLabel: L("总占用", "Total"),
                secondaryLabel: L("系统", "System"),
                unit: "%",
                secondaryUnit: nil,
                formatAsSpeedKBps: false,
                statsLine: L(String(format: "均值 %.1f%% · 峰值 %.1f%%", st.avg, st.max), String(format: "Avg %.1f%% · Peak %.1f%%", st.avg, st.max)),
                count: st.count
            )
        case .gpu:
            let p = controller.historySeries(for: range, metric: \.gpuPercent)
            let st = controller.historySummary(for: range, metric: \.gpuPercent)
            return SeriesBundle(
                primary: p.isEmpty ? [snap.gpu.utilizationPercent] : p,
                secondary: [],
                maxVal: 100,
                primaryColor: theme.accentGreen,
                secondaryColor: .clear,
                primaryLabel: "GPU",
                secondaryLabel: "",
                unit: "%",
                secondaryUnit: nil,
                formatAsSpeedKBps: false,
                statsLine: L(String(format: "均值 %.1f%% · 峰值 %.1f%%", st.avg, st.max), String(format: "Avg %.1f%% · Peak %.1f%%", st.avg, st.max)),
                count: st.count
            )
        case .memory:
            let p = controller.historySeries(for: range, metric: \.memoryPercent)
            let st = controller.historySummary(for: range, metric: \.memoryPercent)
            let cur = snap.memory.totalBytes > 0 ? (Double(snap.memory.usedBytes) / Double(snap.memory.totalBytes)) * 100.0 : 0
            return SeriesBundle(
                primary: p.isEmpty ? [cur] : p,
                secondary: [],
                maxVal: 100,
                primaryColor: theme.accentBlue,
                secondaryColor: .clear,
                primaryLabel: L("内存", "Memory"),
                secondaryLabel: "",
                unit: "%",
                secondaryUnit: nil,
                formatAsSpeedKBps: false,
                statsLine: L(String(format: "均值 %.1f%% · 峰值 %.1f%%", st.avg, st.max), String(format: "Avg %.1f%% · Peak %.1f%%", st.avg, st.max)),
                count: st.count
            )
        case .network:
            let rx = controller.historySeries(for: range, metric: \.netRxKBps)
            let tx = controller.historySeries(for: range, metric: \.netTxKBps)
            let rxSt = controller.historySummary(for: range, metric: \.netRxKBps)
            let txSt = controller.historySummary(for: range, metric: \.netTxKBps)
            let peak = max(32.0, max(rxSt.max, txSt.max) * 1.15)
            let avgRx = ByteFormatter.formatSpeed(UInt64(max(0, rxSt.avg * 1024.0)))
            let maxRx = ByteFormatter.formatSpeed(UInt64(max(0, rxSt.max * 1024.0)))
            return SeriesBundle(
                primary: rx.isEmpty ? [Double(snap.network.rxBytesPerSec) / 1024.0] : rx,
                secondary: tx.isEmpty ? [Double(snap.network.txBytesPerSec) / 1024.0] : tx,
                maxVal: peak,
                primaryColor: theme.accentBlue,
                secondaryColor: theme.accentGreen,
                primaryLabel: L("下载 ↓", "Down ↓"),
                secondaryLabel: L("上传 ↑", "Up ↑"),
                unit: "",
                secondaryUnit: nil,
                formatAsSpeedKBps: true,
                statsLine: L("↓均值 \(avgRx) · 峰值 \(maxRx)", "↓Avg \(avgRx) · Peak \(maxRx)"),
                count: rxSt.count
            )
        case .sensors:
            let t = controller.historySeries(for: range, metric: \.socCelsius)
            let w = controller.historySeries(for: range, metric: \.totalWatts)
            let tSt = controller.historySummary(for: range, metric: \.socCelsius)
            let wSt = controller.historySummary(for: range, metric: \.totalWatts)
            return SeriesBundle(
                primary: t.isEmpty ? [snap.thermal.socCelsius] : t,
                secondary: w.isEmpty ? [snap.power.totalWatts] : w,
                maxVal: max(100.0, max(tSt.max, wSt.max) * 1.1),
                primaryColor: theme.accentAmber,
                secondaryColor: theme.accentBlue,
                primaryLabel: L("SoC 温度", "SoC Temp"),
                secondaryLabel: L("整机功耗", "Power"),
                unit: "°C",
                secondaryUnit: "W",
                formatAsSpeedKBps: false,
                statsLine: L(
                    String(format: "均 %.0f°C / %.1fW · 峰 %.0f°C / %.1fW", tSt.avg, wSt.avg, tSt.max, wSt.max),
                    String(format: "Avg %.0f°C / %.1fW · Peak %.0f°C / %.1fW", tSt.avg, wSt.avg, tSt.max, wSt.max)
                ),
                count: tSt.count
            )
        case .battery:
            if let bat = snap.battery {
                let p = controller.historySeries(for: range, metric: \.batteryPercent)
                let st = controller.historySummary(for: range, metric: \.batteryPercent)
                return SeriesBundle(
                    primary: p.isEmpty ? [Double(bat.chargePercent)] : p,
                    secondary: [],
                    maxVal: 100,
                    primaryColor: theme.accentGreen,
                    secondaryColor: .clear,
                    primaryLabel: L("电池电量", "Battery"),
                    secondaryLabel: "",
                    unit: "%",
                    secondaryUnit: nil,
                    formatAsSpeedKBps: false,
                    statsLine: L(String(format: "均值 %.0f%% · 峰值 %.0f%%", st.avg, st.max), String(format: "Avg %.0f%% · Peak %.0f%%", st.avg, st.max)),
                    count: st.count
                )
            } else {
                let p = controller.historySeries(for: range, metric: \.totalWatts)
                let st = controller.historySummary(for: range, metric: \.totalWatts)
                return SeriesBundle(
                    primary: p.isEmpty ? [snap.power.totalWatts] : p,
                    secondary: [],
                    maxVal: max(40.0, st.max * 1.2),
                    primaryColor: theme.accentAmber,
                    secondaryColor: .clear,
                    primaryLabel: L("整机功耗", "Power"),
                    secondaryLabel: "",
                    unit: "W",
                    secondaryUnit: nil,
                    formatAsSpeedKBps: false,
                    statsLine: L(String(format: "均值 %.1fW · 峰值 %.1fW", st.avg, st.max), String(format: "Avg %.1fW · Peak %.1fW", st.avg, st.max)),
                    count: st.count
                )
            }
        }
    }

    private func formatValue(_ value: Double, unit: String, formatAsSpeedKBps: Bool) -> String {
        if formatAsSpeedKBps {
            return ByteFormatter.formatSpeed(UInt64(max(0, value * 1024.0)))
        }
        if unit == "W" {
            return String(format: "%.1fW", value)
        }
        return String(format: "%.0f%@", value, unit)
    }

    private func formatTimestamp(index: Int, count: Int, timestamps: [Int64], range: HistoryRange) -> String {
        if index < timestamps.count, timestamps[index] > 0 {
            let dt = Date(timeIntervalSince1970: TimeInterval(timestamps[index]))
            let fmt = DateFormatter()
            fmt.locale = PawL10n.currentLocale
            switch range {
            case .oneMinute, .oneHour:
                fmt.dateFormat = "HH:mm:ss"
            case .twentyFourHours:
                fmt.dateFormat = "HH:mm"
            case .sevenDays, .thirtyDays:
                fmt.dateFormat = "MM-dd HH:mm"
            }
            return fmt.string(from: dt)
        }
        let back = max(0, count - 1 - index)
        return back == 0 ? L("当前", "Now") : "-\(back)"
    }

    var body: some View {
        let _ = controller.appLanguage
        let range = controller.selectedHistoryRange
        let bundle = resolveSeries()
        let timestamps = controller.historyTimestamps(for: range)
        let activeIdx: Int? = {
            guard let ratio = scrubRatio, !bundle.primary.isEmpty else { return nil }
            if bundle.primary.count == 1 { return 0 }
            return min(bundle.primary.count - 1, max(0, Int(round(ratio * CGFloat(bundle.primary.count - 1)))))
        }()

        VStack(alignment: .leading, spacing: 10) {
            // Header: Metric Title + 1M/1H/24H/7D/30D Range Switcher
            HStack(spacing: 8) {
                Text(metric.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    ForEach(HistoryRange.allCases) { item in
                        let active = controller.selectedHistoryRange == item
                        Button {
                            controller.selectedHistoryRange = item
                        } label: {
                            Text(item.displayLabel)
                                .font(.system(size: 9.5, weight: active ? .semibold : .medium, design: .monospaced))
                                .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 3)
                                .background(active ? theme.segActiveBg : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .pawInteractive(cornerRadius: 4, hoverOpacity: active ? 0.04 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(theme.segmentedBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.borderSubtle, lineWidth: 1))
            }

            // Large Interactive Bar + Line History Graph with Floating Dark Readout Card
            GeometryReader { geo in
                let chartW = max(1, geo.size.width)
                let chartH = max(1, geo.size.height)

                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        let w = size.width
                        let h = size.height
                        let padTop: CGFloat = 8
                        let padBot: CGFloat = 2
                        let plotH = max(10, h - padTop - padBot)
                        let safeMax = max(1.0, bundle.maxVal)

                        // Horizontal dashed guide lines (25% / 50% / 75%)
                        for frac in [0.25, 0.5, 0.75] {
                            let y = padTop + plotH * CGFloat(1.0 - frac)
                            var grid = Path()
                            grid.move(to: CGPoint(x: 0, y: y))
                            grid.addLine(to: CGPoint(x: w, y: y))
                            ctx.stroke(grid, with: .color(theme.borderSubtle.opacity(0.65)), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))
                        }

                        let count = bundle.primary.count
                        guard count > 0 else { return }
                        let step = count > 1 ? w / CGFloat(count) : w
                        let barW = max(1.6, min(6.0, step * 0.72))

                        for i in 0..<count {
                            let cx = count > 1 ? (CGFloat(i) + 0.5) * step : w * 0.5
                            let pVal = max(0, min(safeMax, bundle.primary[i]))
                            let pH = CGFloat(pVal / safeMax) * plotH
                            let pRect = CGRect(x: cx - barW * 0.5, y: h - padBot - pH, width: barW, height: max(1, pH))
                            let isActive = (activeIdx == i)
                            ctx.fill(
                                Path(roundedRect: pRect, cornerRadius: 1),
                                with: .color(bundle.primaryColor.opacity(isActive ? 1.0 : 0.72))
                            )

                            if !bundle.secondary.isEmpty && i < bundle.secondary.count {
                                let sVal = max(0, min(safeMax, bundle.secondary[i]))
                                let sH = CGFloat(sVal / safeMax) * plotH
                                let sRect = CGRect(x: cx - barW * 0.5, y: h - padBot - sH, width: barW, height: max(1, sH))
                                ctx.fill(
                                    Path(roundedRect: sRect, cornerRadius: 1),
                                    with: .color(bundle.secondaryColor.opacity(isActive ? 1.0 : 0.80))
                                )
                            }
                        }

                        if let idx = activeIdx {
                            let hx = count > 1 ? (CGFloat(idx) + 0.5) * step : w * 0.5
                            var vLine = Path()
                            vLine.move(to: CGPoint(x: hx, y: 0))
                            vLine.addLine(to: CGPoint(x: hx, y: h))
                            ctx.stroke(vLine, with: .color(theme.textPrimary.opacity(0.65)), style: StrokeStyle(lineWidth: 1.0))
                        }
                    }

                    // Floating Dark Readout Card beside Crosshair
                    if let idx = activeIdx {
                        let count = max(1, bundle.primary.count)
                        let step = count > 1 ? chartW / CGFloat(count) : chartW
                        let hx = count > 1 ? (CGFloat(idx) + 0.5) * step : chartW * 0.5
                        let cardW: CGFloat = 122
                        let preferLeft = (hx + 10 + cardW > chartW)
                        let cardX = preferLeft ? max(6, hx - cardW - 10) : min(chartW - cardW - 6, hx + 10)
                        let tsText = formatTimestamp(index: idx, count: count, timestamps: timestamps, range: range)
                        let pStr = formatValue(bundle.primary[idx], unit: bundle.unit, formatAsSpeedKBps: bundle.formatAsSpeedKBps)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(tsText)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.92))
                                .frame(maxWidth: .infinity, alignment: .center)
                            if !bundle.secondary.isEmpty && idx < bundle.secondary.count {
                                let sStr = formatValue(bundle.secondary[idx], unit: bundle.secondaryUnit ?? bundle.unit, formatAsSpeedKBps: bundle.formatAsSpeedKBps)
                                HStack(spacing: 5) {
                                    Circle().fill(bundle.secondaryColor).frame(width: 6, height: 6)
                                    Text(bundle.secondaryLabel)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.85))
                                    Spacer(minLength: 4)
                                    Text(sStr)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                }
                            }
                            HStack(spacing: 5) {
                                Circle().fill(bundle.primaryColor).frame(width: 6, height: 6)
                                Text(bundle.primaryLabel)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                Spacer(minLength: 4)
                                Text(pStr)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .frame(width: cardW)
                        .background(Color(hex: 0x0B0C0F).opacity(0.92))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
                        .offset(x: cardX, y: 10)
                        .allowsHitTesting(false)
                    }
                }
                .frame(width: chartW, height: chartH)
                .overlay(
                    AlwaysActiveScrubOverlay { ratio in
                        scrubRatio = ratio
                    }
                )
            }
            .frame(height: 146)
            .background(theme.rowBg)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))

            // Footer: Live Stats Summary
            HStack(spacing: 6) {
                Text(bundle.statsLine)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(L("\(bundle.count)点 · 悬停查看时刻", "\(bundle.count) pts · Hover to scrub"))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.popoverBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.borderDefault, lineWidth: 1)
        )
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                onHoverChange(hovering)
            }
        )
        .preferredColorScheme(controller.effectiveColorScheme)
    }
}

@MainActor
final class HoverDetailPanelController {
    static let panelWidth: CGFloat = 348
    static let minPanelHeight: CGFloat = 160
    static let maxPanelHeight: CGFloat = 668

    let state = HoverDetailPanelState()
    private let tertiaryController = TertiaryPanelController()
    private var panel: NSPanel?
    private var hostingView: NSHostingView<ActiveHoverDetailShellView>?
    private var hideTask: Task<Void, Never>?
    private weak var lastAnchorWindow: NSWindow?
    private weak var lastController: AppController?

    func show(module: PopoverModuleKind, anchorWindow: NSWindow?, controller: AppController) {
        hideTask?.cancel()
        lastController = controller
        if let anchorWindow {
            lastAnchorWindow = anchorWindow
        } else if lastAnchorWindow == nil || lastAnchorWindow?.isVisible == false {
            lastAnchorWindow = findVisibleMenuBarPopoverWindow()
        }

        let moduleChanged = (state.module != module)
        state.module = module
        if moduleChanged {
            state.activeTertiaryContent = nil
            state.isHoveringTertiary = false
            tertiaryController.hideImmediate()
        }

        let panel = ensurePanel()
        let targetAppearanceName: NSAppearance.Name = controller.effectiveIsDark ? .darkAqua : .aqua
        if panel.appearance?.name != targetAppearanceName {
            panel.appearance = NSAppearance(named: targetAppearanceName)
        }

        let targetHeight = initialEstimatedHeight(for: module)
        if hostingView == nil || moduleChanged {
            let rootView = ActiveHoverDetailShellView(
                state: state,
                module: module,
                controller: controller,
                onHoverChange: { [weak self] hovering in
                    guard let self else { return }
                    self.state.isHoveringPanel = hovering
                    if hovering {
                        self.cancelScheduledHide()
                    } else {
                        self.scheduleHide()
                    }
                },
                onHeightMeasured: { [weak self] height in
                    self?.updateHeight(height)
                },
                onHoverTertiary: { [weak self] content in
                    guard let self else { return }
                    if let content {
                        self.showTertiary(content)
                    } else {
                        self.scheduleHideTertiary()
                    }
                }
            )
            let container = NSView(frame: NSRect(x: 0, y: 0, width: Self.panelWidth, height: targetHeight))
            container.autoresizingMask = [.width, .height]
            let hosting = NSHostingView(rootView: rootView)
            // Pin NSHostingView to a plain NSView container via Auto Layout so NSPanel resizes
            // always keep NSHostingView.frame == NSNextStepFrame.bounds (never clipping the top edge).
            hosting.sizingOptions = []
            hosting.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(hosting)
            NSLayoutConstraint.activate([
                hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                hosting.topAnchor.constraint(equalTo: container.topAnchor),
                hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
            panel.contentView = container
            self.hostingView = hosting
            applyFrame(height: targetHeight, to: panel)
        } else {
            applyFrame(height: panel.frame.height, to: panel)
        }

        // CRITICAL: MenuBarExtra(.window) often opens while NSApp.isActive == false (e.g. in .accessory mode
        // or when another app is frontmost). AppKit silently ignores `orderFront(nil)` for inactive apps,
        // so we MUST use `orderFrontRegardless()` for the 2nd-level floating detail panel to always appear.
        panel.orderFrontRegardless()
    }

    private func showTertiary(_ content: TertiaryPanelContent) {
        guard let controller = lastController else { return }
        cancelScheduledHide()
        state.activeTertiaryContent = content
        tertiaryController.show(
            content: content,
            anchorPanel: panel,
            controller: controller,
            onHoverChange: { [weak self] hovering in
                guard let self else { return }
                self.state.isHoveringTertiary = hovering
                if hovering {
                    self.cancelScheduledHide()
                } else {
                    self.scheduleHide()
                }
            }
        )
    }

    private func scheduleHideTertiary() {
        tertiaryController.scheduleHide { [weak self] in
            self?.state.activeTertiaryContent = nil
            self?.state.isHoveringTertiary = false
        }
    }

    func updateHeight(_ rawHeight: CGFloat) {
        guard let activeModule = state.module, rawHeight > 0 else { return }
        let clamped = clampHeight(rawHeight)
        // Defer NSPanel resize outside SwiftUI's synchronous onPreferenceChange layout pass:
        // calling panel.setFrame re-entrantly during NSHostingView.layout() leaves NSHostingView
        // stuck at the old taller frame while NSNextStepFrame shrinks, clipping the top corners.
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, self.state.module == activeModule else { return }
            if abs(panel.frame.height - clamped) >= 2 {
                self.applyFrame(height: clamped, to: panel)
            }
        }
    }

    func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if NSEvent.pressedMouseButtons != 0 {
                    self.scheduleHide()
                    return
                }
                if !self.state.isHoveringPanel && !self.state.isHoveringTertiary {
                    self.hideImmediate()
                }
            }
        }
    }

    func cancelScheduledHide() {
        hideTask?.cancel()
    }

    func hideImmediate() {
        hideTask?.cancel()
        tertiaryController.hideImmediate()
        state.isHoveringPanel = false
        state.isHoveringTertiary = false
        state.activeTertiaryContent = nil
        state.module = nil
        panel?.orderOut(nil)
        // Detach SwiftUI hosting tree while hidden -> 0% idle CPU & 0 stale sizing constraints
        panel?.contentView = nil
        hostingView = nil
    }

    private func clampHeight(_ height: CGFloat) -> CGFloat {
        min(Self.maxPanelHeight, max(Self.minPanelHeight, ceil(height)))
    }

    private func initialEstimatedHeight(for module: PopoverModuleKind) -> CGFloat {
        switch module {
        case .cpuHistory, .coreRings, .loadUptime, .topProcesses, .memoryRings, .sensorsFans:
            return Self.maxPanelHeight
        case .gpuGauges, .networkBidirectional:
            return 480
        case .disks, .batteryBluetooth:
            return 360
        case .pixelRoom:
            return 320
        }
    }

    private func findVisibleMenuBarPopoverWindow() -> NSWindow? {
        NSApp.windows.first { win in
            guard win.isVisible, win !== panel else { return false }
            let cls = NSStringFromClass(type(of: win))
            return cls.contains("MenuBarExtra") || cls.contains("Popover") || (abs(win.frame.width - 352) <= 24 && win.frame.height >= 400)
        }
    }

    private func applyFrame(height rawHeight: CGFloat, to panel: NSPanel) {
        let width = Self.panelWidth
        let anchor = (lastAnchorWindow?.isVisible == true ? lastAnchorWindow : nil) ?? findVisibleMenuBarPopoverWindow()
        if let anchor {
            lastAnchorWindow = anchor
            // Measure MenuBarExtra's actual visible contentView rect in screen coordinates so
            // Level-1, Level-2, and Level-3 share the exact same top edge to 0.0pt.
            let anchorFrame: NSRect = {
                if let cv = anchor.contentView {
                    return anchor.convertToScreen(cv.convert(cv.bounds, to: nil))
                }
                return anchor.contentRect(forFrameRect: anchor.frame)
            }()
            let screen = anchor.screen ?? NSScreen.main
            let screenFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

            var x = anchorFrame.minX - width - 8
            if x < screenFrame.minX + 6 {
                x = anchorFrame.maxX + 8
            }
            let targetTop = round(anchorFrame.maxY)
            let maxAllowedHeight = min(Self.maxPanelHeight, max(Self.minPanelHeight, floor(targetTop - screenFrame.minY - 8)))
            let height = min(clampHeight(rawHeight), maxAllowedHeight)
            let y = max(screenFrame.minY + 8, targetTop - height)
            panel.setFrame(NSRect(x: round(x), y: round(y), width: width, height: height), display: true)
            panel.level = NSWindow.Level(rawValue: max(anchor.level.rawValue + 1, NSWindow.Level.popUpMenu.rawValue + 1))
            panel.invalidateShadow()
            tertiaryController.alignToAnchor(panel)
        } else {
            let mouse = NSEvent.mouseLocation
            let screenFrame = (NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main)?.visibleFrame
                ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let maxAllowedHeight = min(Self.maxPanelHeight, max(Self.minPanelHeight, floor(screenFrame.height - 20)))
            let height = min(clampHeight(rawHeight), maxAllowedHeight)
            let x = max(screenFrame.minX + 8, min(screenFrame.maxX - width - 8, mouse.x - width - 16))
            let y = max(screenFrame.minY + 8, screenFrame.maxY - height - 8)
            panel.setFrame(NSRect(x: round(x), y: round(y), width: width, height: height), display: true)
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
            panel.invalidateShadow()
            tertiaryController.alignToAnchor(panel)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel { return existing }

        let p = FloatingHoverNSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: 320),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.minSize = NSSize(width: Self.panelWidth, height: Self.minPanelHeight)
        p.maxSize = NSSize(width: Self.panelWidth, height: Self.maxPanelHeight)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.acceptsMouseMovedEvents = true
        p.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]
        p.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        self.panel = p
        return p
    }
}

private struct ActiveHoverDetailShellView: View {
    @ObservedObject var state: HoverDetailPanelState
    let module: PopoverModuleKind
    @ObservedObject var controller: AppController
    @Environment(\.colorScheme) private var systemScheme
    let onHoverChange: (Bool) -> Void
    let onHeightMeasured: (CGFloat) -> Void
    let onHoverTertiary: (TertiaryPanelContent?) -> Void

    private var theme: PawTheme {
        controller.resolvedTheme(systemScheme: systemScheme)
    }

    var body: some View {
        let _ = controller.appLanguage
        HoverDetailInspectorView(
            module: module,
            controller: controller,
            theme: theme,
            maxPanelHeight: HoverDetailPanelController.maxPanelHeight,
            activeTertiaryContent: state.activeTertiaryContent,
            onHeightMeasured: onHeightMeasured,
            onHoverTertiary: onHoverTertiary
        )
        .id(module)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.popoverBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.borderDefault, lineWidth: 1)
        )
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                onHoverChange(hovering)
            }
        )
        .preferredColorScheme(controller.effectiveColorScheme)
    }
}

struct HoverDetailInspectorView: View {
    let module: PopoverModuleKind
    @ObservedObject var controller: AppController
    let theme: PawTheme
    var maxPanelHeight: CGFloat = HoverDetailPanelController.maxPanelHeight
    var activeTertiaryContent: TertiaryPanelContent? = nil
    var onHeightMeasured: ((CGFloat) -> Void)? = nil
    var onHoverTertiary: ((TertiaryPanelContent?) -> Void)? = nil

    @State private var metrics = HoverInspectorMetrics()
    @State private var sensorFilter: SensorCategoryFilter = .all

    var body: some View {
        let _ = controller.appLanguage
        let snap = controller.snapshot

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(module.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                compactHistoryRangeSwitcher
                    .layoutPriority(1)
            }
            .padding(.bottom, 2)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: HoverInspectorMetricsKey.self,
                        value: HoverInspectorMetrics(headerHeight: geo.size.height, bodyHeight: 0)
                    )
                }
            )

            ScrollView(.vertical, showsIndicators: false) {
                drilldownContent(snap)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(bodyHeightReader)
                    .pawThinOverlayScroll()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onPreferenceChange(HoverInspectorMetricsKey.self) { updated in
            if updated != metrics {
                metrics = updated
            }
            if updated.bodyHeight > 0 {
                let headerH = updated.headerHeight > 0 ? updated.headerHeight : 28
                let total = ceil(headerH + 10 + updated.bodyHeight + 28)
                onHeightMeasured?(total)
            }
        }
    }

    private var bodyHeightReader: some View {
        GeometryReader { geo in
            Color.clear.preference(
                key: HoverInspectorMetricsKey.self,
                value: HoverInspectorMetrics(headerHeight: 0, bodyHeight: geo.size.height)
            )
        }
    }

    @ViewBuilder
    private func drilldownContent(_ snap: PawStatSnapshot) -> some View {
        VStack(spacing: 10) {
            switch module {
            case .cpuHistory, .coreRings, .loadUptime, .topProcesses:
                cpuDrilldown(snap)
            case .gpuGauges:
                gpuDrilldown(snap)
            case .memoryRings:
                memoryDrilldown(snap)
            case .disks:
                disksDrilldown(snap)
            case .networkBidirectional:
                networkDrilldown(snap)
            case .sensorsFans:
                sensorsDrilldown(snap)
            case .batteryBluetooth:
                batteryDrilldown(snap)
            case .pixelRoom:
                EmptyView()
            }
        }
    }

    private var compactHistoryRangeSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(HistoryRange.allCases) { range in
                let active = controller.selectedHistoryRange == range
                Button {
                    controller.selectedHistoryRange = range
                } label: {
                    Text(range.displayLabel)
                        .font(.system(size: 9.5, weight: active ? .semibold : .medium, design: .monospaced))
                        .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 3)
                        .background(active ? theme.segActiveBg : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .pawInteractive(cornerRadius: 4, hoverOpacity: active ? 0.04 : 0.10)
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(2)
        .background(theme.segmentedBg)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 1)
        )
    }

    private func historyTrendBox(
        title: String,
        primary: [Double],
        secondary: [Double] = [],
        maxVal: Double,
        primaryColor: Color,
        secondaryColor: Color = .clear,
        primaryLabel: String = "",
        secondaryLabel: String = "",
        unit: String = "%",
        secondaryUnit: String? = nil,
        formatAsSpeedKBps: Bool = false,
        statsLine: String,
        bucketCount: Int,
        tertiaryMetric: TertiaryChartMetric? = nil
    ) -> some View {
        let range = controller.selectedHistoryRange
        let timestamps = controller.historyTimestamps(for: range)
        let targetContent: TertiaryPanelContent? = tertiaryMetric.map { .historyChart($0) }
        let isTertiaryActive = (targetContent != nil && activeTertiaryContent == targetContent)
        return detailBox(L("\(title) · 过去 \(range.displayLabel)", "\(title) · Last \(range.displayLabel)")) {
            DualTelemetryLineChart(
                primary: primary,
                secondary: secondary,
                maxVal: maxVal,
                primaryColor: primaryColor,
                secondaryColor: secondaryColor,
                theme: theme,
                height: 52,
                timestamps: timestamps,
                primaryLabel: primaryLabel,
                secondaryLabel: secondaryLabel,
                unit: unit,
                secondaryUnit: secondaryUnit,
                formatAsSpeedKBps: formatAsSpeedKBps,
                range: range
            )

            HStack(spacing: 6) {
                Text(statsLine)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer(minLength: 4)
                if range != .oneMinute && bucketCount < 6 {
                    Text(L("记录中(\(bucketCount)桶)", "Logging(\(bucketCount))"))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                } else {
                    Text(L("\(bucketCount)点", "\(bucketCount) pts"))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                }
                if targetContent != nil {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(isTertiaryActive ? theme.accentBlue : theme.textMuted)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isTertiaryActive ? theme.accentBlue.opacity(0.65) : Color.clear, lineWidth: 1.2)
                .allowsHitTesting(false)
        )
        .onTapGesture {
            if let targetContent {
                onHoverTertiary?(targetContent)
            }
        }
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                guard let targetContent else { return }
                if hovering {
                    onHoverTertiary?(targetContent)
                } else {
                    onHoverTertiary?(nil)
                }
            }
        )
    }

    @ViewBuilder
    private func cpuDrilldown(_ snap: PawStatSnapshot) -> some View {
        let range = controller.selectedHistoryRange
        let cpuSeries = controller.historySeries(for: range, metric: \.cpuPercent)
        let sysSeries = controller.historySeries(for: range, metric: \.cpuSystemPercent)
        let stats = controller.historySummary(for: range, metric: \.cpuPercent)

        historyTrendBox(
            title: L("CPU 历史趋势", "CPU History"),
            primary: cpuSeries.isEmpty ? [snap.cpu.totalPercent] : cpuSeries,
            secondary: sysSeries.isEmpty ? [snap.cpu.systemPercent] : sysSeries,
            maxVal: 100,
            primaryColor: theme.accentBlue,
            secondaryColor: theme.accentAmber,
            primaryLabel: L("总", "Tot"),
            secondaryLabel: L("系统", "Sys"),
            unit: "%",
            statsLine: L(
                String(format: "均值 %.1f%% · 峰值 %.1f%%", stats.avg, stats.max),
                String(format: "Avg %.1f%% · Peak %.1f%%", stats.avg, stats.max)
            ),
            bucketCount: stats.count,
            tertiaryMetric: .cpu
        )

        let hoverLimit = min(15, controller.processDisplayLimit)
        let cpuRows = controller.displayedProcesses(sortBy: .cpu, limit: hoverLimit)
        hoverProcessListBox(
            title: L("CPU Top \(hoverLimit) 进程", "Top \(hoverLimit) CPU Processes"),
            rows: cpuRows,
            activeLimit: hoverLimit,
            highlightCPU: true
        )
        PopoverModuleCardView(module: .gpuGauges, controller: controller, theme: theme, isCompactPreview: false)
        detailBox(L("负载与核心分布", "Load & Distribution")) {
            detailRow(L("用户 / 系统 / 空闲", "User / Sys / Idle"), String(format: "%.0f%% / %.0f%% / %.0f%%", snap.cpu.userPercent, snap.cpu.systemPercent, snap.cpu.idlePercent))
            detailRow(L("1 / 5 / 15m 负载", "Load Avg (1/5/15m)"), String(format: "%.2f · %.2f · %.2f", snap.cpu.loadAverage1m, snap.cpu.loadAverage5m, snap.cpu.loadAverage15m))
            detailRow(L("持续在线时间", "Uptime"), ByteFormatter.formatUptime(snap.uptimeSeconds))
        }
    }

    @ViewBuilder
    private func gpuDrilldown(_ snap: PawStatSnapshot) -> some View {
        let range = controller.selectedHistoryRange
        let gpuSeries = controller.historySeries(for: range, metric: \.gpuPercent)
        let stats = controller.historySummary(for: range, metric: \.gpuPercent)

        historyTrendBox(
            title: L("GPU 算力趋势", "GPU Compute History"),
            primary: gpuSeries.isEmpty ? [snap.gpu.utilizationPercent] : gpuSeries,
            maxVal: 100,
            primaryColor: theme.accentGreen,
            primaryLabel: "GPU",
            unit: "%",
            statsLine: L(
                String(format: "均值 %.1f%% · 峰值 %.1f%%", stats.avg, stats.max),
                String(format: "Avg %.1f%% · Peak %.1f%%", stats.avg, stats.max)
            ),
            bucketCount: stats.count,
            tertiaryMetric: .gpu
        )

        PopoverModuleCardView(module: .gpuGauges, controller: controller, theme: theme, isCompactPreview: false)
        detailBox(L("GPU 算力与 AI 任务", "GPU & AI Workloads")) {
            detailRow(L("实时 GPU 占用", "GPU Utilization"), String(format: "%.1f%%", snap.gpu.utilizationPercent))
            detailRow(L("显存占用", "VRAM In Use"), ByteFormatter.formatBytes(snap.gpu.inUseMemoryBytes))
            detailRow(L("GPU / ANE 功耗", "GPU / ANE Power"), String(format: "%.1fW / %.1fW", snap.power.gpuWatts, snap.power.aneWatts))
            ForEach(snap.activeAIApps.prefix(4)) { app in
                detailRow(app.displayName, ByteFormatter.formatBytes(app.memoryBytes), valueColor: theme.accentGreen)
            }
        }
    }

    @ViewBuilder
    private func memoryDrilldown(_ snap: PawStatSnapshot) -> some View {
        let range = controller.selectedHistoryRange
        let memSeries = controller.historySeries(for: range, metric: \.memoryPercent)
        let stats = controller.historySummary(for: range, metric: \.memoryPercent)
        let currentMemPct = snap.memory.totalBytes > 0
            ? (Double(snap.memory.usedBytes) / Double(snap.memory.totalBytes)) * 100.0
            : 0

        historyTrendBox(
            title: L("统一内存趋势", "Unified Memory History"),
            primary: memSeries.isEmpty ? [currentMemPct] : memSeries,
            maxVal: 100,
            primaryColor: theme.accentBlue,
            primaryLabel: L("内存", "Mem"),
            unit: "%",
            statsLine: L(
                String(format: "均值 %.1f%% · 峰值 %.1f%%", stats.avg, stats.max),
                String(format: "Avg %.1f%% · Peak %.1f%%", stats.avg, stats.max)
            ),
            bucketCount: stats.count,
            tertiaryMetric: .memory
        )

        let hoverLimit = min(15, controller.processDisplayLimit)
        let memRows = controller.displayedProcesses(sortBy: .memory, limit: hoverLimit)
        hoverProcessListBox(
            title: L("内存 Top \(hoverLimit) 进程", "Top \(hoverLimit) Memory Processes"),
            rows: memRows,
            activeLimit: hoverLimit,
            highlightCPU: false
        )
        let isMemVMActive = (activeTertiaryContent == .memoryVMDetail)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("VM 分页与交换区 (Swap)", "VM Paging & Swap"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L("完整拆解", "VM Details"))
                        .font(.system(size: 9.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(isMemVMActive ? theme.accentBlue : theme.textMuted)
            }
            detailRow(L("读取分页 (Page-in)", "Page-in"), "\(snap.memory.pageIns)")
            detailRow(L("写入分页 (Page-out)", "Page-out"), "\(snap.memory.pageOuts)")
            Divider().opacity(0.3)
            let swapGB = Double(snap.memory.swapUsedBytes) / 1_073_741_824.0
            let swapCap = max(2.0, ceil(swapGB + 1.0))
            detailRow(L("当前 Swap", "Swap Used"), String(format: "%.1f GB / %.0f GB", swapGB, swapCap), valueColor: theme.accentBlue)
            PixelSegmentBar(progress: min(1, swapGB / swapCap), segments: 16, activeColor: theme.accentBlue, trackColor: theme.controlBg, height: 6, spacing: 2)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isMemVMActive ? theme.accentBlue.opacity(0.65) : theme.borderDefault, lineWidth: isMemVMActive ? 1.2 : 1)
        )
        .onTapGesture {
            onHoverTertiary?(.memoryVMDetail)
        }
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                if hovering {
                    onHoverTertiary?(.memoryVMDetail)
                } else {
                    onHoverTertiary?(nil)
                }
            }
        )
    }

    @ViewBuilder
    private func disksDrilldown(_ snap: PawStatSnapshot) -> some View {
        detailBox(L("全部分区与读写速率", "Volumes & Disk I/O")) {
            let vols = snap.volumes
            ForEach(Array(vols.enumerated()), id: \.element.id) { idx, vol in
                let diskContent = TertiaryPanelContent.diskDetail(mountPoint: vol.mountPoint, volumeName: vol.name)
                let isDiskActive = (activeTertiaryContent == diskContent)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(vol.name + (vol.isExternal ? L(" (外接)", " (Ext)") : ""))
                            .font(.system(size: 11, weight: isDiskActive ? .semibold : .medium))
                            .foregroundStyle(isDiskActive ? theme.textPrimary : theme.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(L("余 \(ByteFormatter.formatBytes(vol.freeBytes))", "\(ByteFormatter.formatBytes(vol.freeBytes)) free"))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .monospacedDigit()
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(isDiskActive ? theme.accentBlue : theme.textMuted.opacity(0.65))
                    }
                    detailRow(
                        L("总容量 · 读写", "Total · R/W"),
                        "\(ByteFormatter.formatBytes(vol.totalBytes)) · R \(ByteFormatter.formatSpeed(vol.readBytesPerSec)) / W \(ByteFormatter.formatSpeed(vol.writeBytesPerSec))",
                        valueColor: theme.textSecondary
                    )
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(isDiskActive ? theme.rowBg : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(isDiskActive ? theme.accentBlue.opacity(0.55) : Color.clear, lineWidth: 1)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    onHoverTertiary?(diskContent)
                }
                .overlay(
                    AlwaysActiveHoverOverlay { hovering in
                        if hovering {
                            onHoverTertiary?(diskContent)
                        } else {
                            onHoverTertiary?(nil)
                        }
                    }
                )
                if idx < vols.count - 1 {
                    Divider().opacity(0.3)
                }
            }
        }
    }

    @ViewBuilder
    private func networkDrilldown(_ snap: PawStatSnapshot) -> some View {
        let range = controller.selectedHistoryRange
        let rxSeries = controller.historySeries(for: range, metric: \.netRxKBps)
        let txSeries = controller.historySeries(for: range, metric: \.netTxKBps)
        let rxStats = controller.historySummary(for: range, metric: \.netRxKBps)
        let txStats = controller.historySummary(for: range, metric: \.netTxKBps)
        let peakKBps = max(32.0, max(rxStats.max, txStats.max) * 1.15)
        let avgRxStr = ByteFormatter.formatSpeed(UInt64(max(0, rxStats.avg * 1024.0)))
        let maxRxStr = ByteFormatter.formatSpeed(UInt64(max(0, rxStats.max * 1024.0)))

        historyTrendBox(
            title: L("网络吞吐趋势 (↓/↑)", "Network Throughput (↓/↑)"),
            primary: rxSeries.isEmpty ? [Double(snap.network.rxBytesPerSec) / 1024.0] : rxSeries,
            secondary: txSeries.isEmpty ? [Double(snap.network.txBytesPerSec) / 1024.0] : txSeries,
            maxVal: peakKBps,
            primaryColor: theme.accentBlue,
            secondaryColor: theme.accentGreen,
            primaryLabel: "↓",
            secondaryLabel: "↑",
            formatAsSpeedKBps: true,
            statsLine: L("↓均值 \(avgRxStr) · 峰值 \(maxRxStr)", "↓Avg \(avgRxStr) · Peak \(maxRxStr)"),
            bucketCount: rxStats.count,
            tertiaryMetric: .network
        )

        let netTertiary = TertiaryPanelContent.networkDetail(preferredInterface: snap.network.activeInterface)
        let isNetDetailActive: Bool = {
            if case .networkDetail = activeTertiaryContent { return true }
            return false
        }()

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("网络接口与地址", "Interfaces & Addresses"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L("IP · DNS · Wi-Fi", "IP · DNS · Wi-Fi"))
                        .font(.system(size: 9.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(isNetDetailActive ? theme.accentBlue : theme.textMuted)
            }
            detailRow(L("活跃网卡", "Active Interface"), snap.network.activeInterface, valueColor: theme.accentBlue)
            detailRow("LAN IP", snap.network.lanIp)
            if let ts = snap.network.tailscaleIp {
                detailRow("Tailscale IP", ts, valueColor: theme.accentGreen)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isNetDetailActive ? theme.accentBlue.opacity(0.65) : theme.borderDefault, lineWidth: isNetDetailActive ? 1.2 : 1)
        )
        .onTapGesture {
            onHoverTertiary?(netTertiary)
        }
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                if hovering {
                    onHoverTertiary?(netTertiary)
                } else {
                    onHoverTertiary?(nil)
                }
            }
        )
        detailBox(L("会话累计流量", "Session Traffic")) {
            detailRow(L("累计下载 (Rx)", "Total Download (Rx)"), ByteFormatter.formatBytes(snap.network.totalRxBytes), valueColor: theme.accentBlue)
            detailRow(L("累计上传 (Tx)", "Total Upload (Tx)"), ByteFormatter.formatBytes(snap.network.totalTxBytes), valueColor: theme.accentGreen)
        }
    }

    @ViewBuilder
    private func sensorsDrilldown(_ snap: PawStatSnapshot) -> some View {
        let range = controller.selectedHistoryRange
        let tempSeries = controller.historySeries(for: range, metric: \.socCelsius)
        let wattSeries = controller.historySeries(for: range, metric: \.totalWatts)
        let tempStats = controller.historySummary(for: range, metric: \.socCelsius)
        let wattStats = controller.historySummary(for: range, metric: \.totalWatts)
        let filteredSensors = snap.sensors.filter { sensorFilter.matches($0) }

        historyTrendBox(
            title: L("温控与功耗趋势", "Thermals & Power History"),
            primary: tempSeries.isEmpty ? [snap.thermal.socCelsius] : tempSeries,
            secondary: wattSeries.isEmpty ? [snap.power.totalWatts] : wattSeries,
            maxVal: max(100.0, max(tempStats.max, wattStats.max) * 1.1),
            primaryColor: theme.accentAmber,
            secondaryColor: theme.accentBlue,
            primaryLabel: L("温", "Temp"),
            secondaryLabel: L("功", "Pwr"),
            unit: "°C",
            secondaryUnit: "W",
            statsLine: L(
                String(format: "均 %.0f°C/%.1fW · 峰 %.0f°C/%.1fW", tempStats.avg, wattStats.avg, tempStats.max, wattStats.max),
                String(format: "Avg %.0f°C/%.1fW · Peak %.0f°C/%.1fW", tempStats.avg, wattStats.avg, tempStats.max, wattStats.max)
            ),
            bucketCount: tempStats.count,
            tertiaryMetric: .sensors
        )

        // Compact Fan Summary Card -> hover/click opens full interactive Fan Studio in Level-3
        let isFanStudioActive = (activeTertiaryContent == .fanControl)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("风扇控制与散热", "Fan & Thermal Control"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L("调速与曲线", "Curve & Speed"))
                        .font(.system(size: 9.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(isFanStudioActive ? theme.accentBlue : theme.textMuted)
            }

            HStack(spacing: 4) {
                ForEach(FanControlMode.allCases) { mode in
                    let active = controller.fanControlState.mode == mode
                    Button {
                        controller.fanControlState.mode = mode
                    } label: {
                        Text(mode.shortLabel)
                            .font(.system(size: 10, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? theme.pillActiveText : theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(active ? theme.pillActiveBg : theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? theme.pillActiveBg : theme.borderSubtle, lineWidth: 1))
                            .pawInteractive(cornerRadius: 5, hoverOpacity: active ? 0.05 : 0.10)
                    }
                    .buttonStyle(.plain)
                }
            }

            if snap.fans.isEmpty {
                detailRow(L("风扇阵列", "Fans"), L("无内置风扇（被动散热）", "Fanless (Passive)"), valueColor: theme.textMuted)
            } else {
                ForEach(snap.fans) { fan in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(fan.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            if let target = fan.targetRpm, controller.fanControlState.mode != .auto {
                                Text("\(fan.currentRpm) → \(target) RPM")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(theme.accentBlue)
                            } else {
                                Text("\(fan.currentRpm) RPM")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(theme.textPrimary)
                            }
                        }
                        PixelSegmentBar(
                            progress: fan.speedPercent / 100.0,
                            segments: 16,
                            activeColor: theme.accentGreen,
                            trackColor: theme.controlBg,
                            height: 5,
                            spacing: 1.5
                        )
                    }
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isFanStudioActive ? theme.accentBlue.opacity(0.65) : theme.borderDefault, lineWidth: isFanStudioActive ? 1.2 : 1)
        )
        .onTapGesture {
            onHoverTertiary?(.fanControl)
        }
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                if hovering {
                    onHoverTertiary?(.fanControl)
                } else {
                    onHoverTertiary?(nil)
                }
            }
        )
        .onAppear {
            controller.refreshFanHelperStatus()
        }

        // Expanded Multi-Category Sensors -> hover/click opens complete All Sensors inspector in Level-3
        let isAllSensorsActive: Bool = {
            if case .allSensors = activeTertiaryContent { return true }
            return false
        }()
        let allSensorsContent = TertiaryPanelContent.allSensors(initialFilter: sensorFilter)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("多域传感器与分项功耗", "Sensors & Power Breakdown"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L("全部 \(snap.sensors.count) 项", "All \(snap.sensors.count)"))
                        .font(.system(size: 9.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(isAllSensorsActive ? theme.accentBlue : theme.textMuted)
            }

            HStack(spacing: 3) {
                ForEach(SensorCategoryFilter.allCases) { filter in
                    let active = sensorFilter == filter
                    Button {
                        sensorFilter = filter
                    } label: {
                        Text(filter.title)
                            .font(.system(size: 9.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(active ? theme.segActiveBg : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .pawInteractive(cornerRadius: 4, hoverOpacity: active ? 0.04 : 0.10)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(2)
            .background(theme.segmentedBg)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            ForEach(filteredSensors.prefix(8)) { s in
                let (prog, col) = SensorReadingStyle.progressAndColor(s, theme: theme)
                HStack(spacing: 6) {
                    Text(s.label)
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    PixelSegmentBar(progress: prog, segments: 6, activeColor: col, trackColor: theme.controlBg, height: 4.5, spacing: 1.5)
                        .frame(width: 44)
                    Text(SensorReadingStyle.formattedValue(s))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .monospacedDigit()
                        .frame(width: 64, alignment: .trailing)
                }
            }
            Divider().opacity(0.35)
            detailRow(L("整机估算功耗", "Est. Total Power"), String(format: "%.1f W", snap.power.totalWatts), valueColor: theme.accentGreen)
            detailRow(L("今日预估电费", "Est. Cost Today"), controller.todayCostFormatted, valueColor: theme.accentAmber)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isAllSensorsActive ? theme.accentBlue.opacity(0.65) : theme.borderDefault, lineWidth: isAllSensorsActive ? 1.2 : 1)
        )
        .onTapGesture {
            onHoverTertiary?(allSensorsContent)
        }
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                if hovering {
                    onHoverTertiary?(allSensorsContent)
                } else {
                    onHoverTertiary?(nil)
                }
            }
        )
    }

    @ViewBuilder
    private func batteryDrilldown(_ snap: PawStatSnapshot) -> some View {
        let range = controller.selectedHistoryRange
        if let bat = snap.battery {
            let batSeries = controller.historySeries(for: range, metric: \.batteryPercent)
            let stats = controller.historySummary(for: range, metric: \.batteryPercent)
            historyTrendBox(
                title: L("电池电量趋势", "Battery Level History"),
                primary: batSeries.isEmpty ? [Double(bat.chargePercent)] : batSeries,
                maxVal: 100,
                primaryColor: theme.accentGreen,
                primaryLabel: L("电量", "Bat"),
                unit: "%",
                statsLine: L(
                    String(format: "均值 %.0f%% · 峰值 %.0f%%", stats.avg, stats.max),
                    String(format: "Avg %.0f%% · Peak %.0f%%", stats.avg, stats.max)
                ),
                bucketCount: stats.count,
                tertiaryMetric: .battery
            )
        } else {
            let wattSeries = controller.historySeries(for: range, metric: \.totalWatts)
            let stats = controller.historySummary(for: range, metric: \.totalWatts)
            historyTrendBox(
                title: L("AC 整机功耗趋势", "AC System Power History"),
                primary: wattSeries.isEmpty ? [snap.power.totalWatts] : wattSeries,
                maxVal: max(40.0, stats.max * 1.2),
                primaryColor: theme.accentAmber,
                primaryLabel: L("功耗", "Pwr"),
                unit: "W",
                statsLine: L(
                    String(format: "均值 %.1fW · 峰值 %.1fW", stats.avg, stats.max),
                    String(format: "Avg %.1fW · Peak %.1fW", stats.avg, stats.max)
                ),
                bucketCount: stats.count,
                tertiaryMetric: .battery
            )
        }

        let isBatDetailActive = (activeTertiaryContent == .batteryDetail)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("电池健康与电源", "Battery Health & Power"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text(L("电芯 · 适配器", "Cells · Adapter"))
                        .font(.system(size: 9.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(isBatDetailActive ? theme.accentBlue : theme.textMuted)
            }
            if let bat = snap.battery {
                detailRow(
                    L("电量 / 状态", "Charge / Status"),
                    "\(bat.chargePercent)% · \(bat.isCharging ? L("充电中", "Charging") : (bat.isPluggedIn ? "AC" : L("放电", "Discharging")))",
                    valueColor: theme.accentGreen
                )
                detailRow(L("充放电功率", "Battery Power"), String(format: "%.1f W", bat.wattage))
                detailRow(L("健康度 / 循环", "Health / Cycles"), L("\(bat.healthPercent)% · \(bat.cycleCount) 次", "\(bat.healthPercent)% · \(bat.cycleCount) cycles"))
                if let adapter = bat.adapterWatts {
                    detailRow(L("适配器功率", "Adapter"), "\(adapter) W")
                }
                if let t = bat.temperatureCelsius {
                    detailRow(L("电池温度", "Battery Temp"), String(format: "%.1f °C", t))
                }
            } else {
                detailRow(L("供电方式", "Power Source"), L("桌面主机 (常亮 AC)", "Desktop Mac (AC Power)"))
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isBatDetailActive ? theme.accentBlue.opacity(0.65) : theme.borderDefault, lineWidth: isBatDetailActive ? 1.2 : 1)
        )
        .onTapGesture {
            onHoverTertiary?(.batteryDetail)
        }
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                if hovering {
                    onHoverTertiary?(.batteryDetail)
                } else {
                    onHoverTertiary?(nil)
                }
            }
        )

        detailBox(snap.bluetoothDevices.isEmpty ? L("蓝牙外设电量", "Bluetooth Battery") : L("蓝牙外设电量 (\(snap.bluetoothDevices.count))", "Bluetooth Battery (\(snap.bluetoothDevices.count))")) {
            if snap.bluetoothDevices.isEmpty {
                detailRow(L("未检测到外设", "No devices detected"), "—", valueColor: theme.textMuted)
            } else {
                VStack(spacing: 5) {
                    ForEach(snap.bluetoothDevices) { d in
                        let btContent = TertiaryPanelContent.bluetoothDetail(deviceName: d.name)
                        let isBtActive = (activeTertiaryContent == btContent)
                        HStack(spacing: 5) {
                            BluetoothPeripheralRowView(device: d, theme: theme, compact: false)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(isBtActive ? theme.accentBlue : theme.textMuted.opacity(0.6))
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3.5)
                        .background(isBtActive ? theme.rowBg : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(isBtActive ? theme.accentBlue.opacity(0.55) : Color.clear, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onHoverTertiary?(btContent)
                        }
                        .overlay(
                            AlwaysActiveHoverOverlay { hovering in
                                if hovering {
                                    onHoverTertiary?(btContent)
                                } else {
                                    onHoverTertiary?(nil)
                                }
                            }
                        )
                    }
                }
            }
        }
    }

    private func hoverProcessListBox(
        title: String,
        rows: [ProcessDisplayRow],
        activeLimit: Int,
        highlightCPU: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    ForEach([5, 10, 15], id: \.self) { cnt in
                        let active = activeLimit == cnt
                        Button {
                            controller.processDisplayLimit = cnt
                        } label: {
                            Text("\(cnt)")
                                .font(.system(size: 9, weight: active ? .semibold : .medium, design: .monospaced))
                                .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(active ? theme.segActiveBg : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                .pawInteractive(cornerRadius: 3.5, hoverOpacity: active ? 0.04 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(1.5)
                .background(theme.segmentedBg)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                Button {
                    controller.groupProcessesByApp.toggle()
                } label: {
                    Text(L("合并", "Group"))
                        .font(.system(size: 9, weight: controller.groupProcessesByApp ? .semibold : .medium))
                        .foregroundStyle(controller.groupProcessesByApp ? theme.accentBlue : theme.textMuted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                        .background(controller.groupProcessesByApp ? theme.accentBlue.opacity(0.14) : theme.segmentedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .pawInteractive(cornerRadius: 4, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)
            }

            ForEach(rows) { row in
                let procContent = TertiaryPanelContent.processInspector(
                    label: row.label,
                    primaryPid: row.pid,
                    isGrouped: row.isGrouped
                )
                let isRowActive = (activeTertiaryContent == procContent)
                HStack(spacing: 5) {
                    Text(row.label)
                        .font(.system(size: 11, weight: isRowActive ? .medium : .regular))
                        .foregroundStyle(isRowActive ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                    if row.isGrouped && row.processCount > 1 {
                        Text("×\(row.processCount)")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.accentBlue)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(theme.accentBlue.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                    }
                    Spacer(minLength: 4)
                    Text(highlightCPU ? String(format: "%.1f%%", row.cpuPercent) : ByteFormatter.formatBytes(row.memoryBytes))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(highlightCPU ? theme.accentBlue : theme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(isRowActive ? theme.accentBlue : theme.textMuted.opacity(0.55))
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2.5)
                .background(isRowActive ? theme.rowBg : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture {
                    onHoverTertiary?(procContent)
                }
                .overlay(
                    AlwaysActiveHoverOverlay { hovering in
                        if hovering {
                            onHoverTertiary?(procContent)
                        } else {
                            onHoverTertiary?(nil)
                        }
                    }
                )
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderDefault, lineWidth: 1))
    }

    private func detailBox<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textMuted)
            content()
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderDefault, lineWidth: 1))
    }

    private func detailRow(_ label: String, _ value: String, valueColor: Color? = nil) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(valueColor ?? theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}
#endif
