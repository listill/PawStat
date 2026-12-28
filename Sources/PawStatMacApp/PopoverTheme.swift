#if os(macOS)
import SwiftUI
import AppKit
import PawStatCore

/// Unified macOS pointer cursor + full-bounds hit area + subtle hover feedback.
/// Fixes SwiftUI `.buttonStyle(.plain)` ignoring hits on transparent backgrounds (`Color.clear`)
/// and missing pointing-hand cursors.
struct PawInteractiveModifier: ViewModifier {
    let cornerRadius: CGFloat
    let hoverOpacity: Double
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isHovered {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(hoverOpacity))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.arrow.set()
                }
            }
    }
}

/// Synchronously forces macOS overlay thin scroller on ALL ancestor & descendant `NSScrollView`s
/// right as the view attaches to its superview/window (zero `async` 1-frame layout twitch/zoom,
/// zero 15pt legacy right-edge scrollbar gutter!).
private final class PawOverlayScrollerView: NSView {
    override func viewWillMove(toSuperview newSuperview: NSView?) {
        super.viewWillMove(toSuperview: newSuperview)
        if let newSuperview {
            Self.configureAllAncestorScrollViews(startingFrom: newSuperview)
        }
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        Self.configureAllAncestorScrollViews(startingFrom: self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        Self.configureAllAncestorScrollViews(startingFrom: self)
    }

    override func layout() {
        super.layout()
        Self.configureAllAncestorScrollViews(startingFrom: self)
    }

    static func configureAllAncestorScrollViews(startingFrom view: NSView) {
        var cur: NSView? = view
        while let node = cur {
            if let sv = node as? NSScrollView {
                apply(sv)
            }
            cur = node.superview
        }
        if let sv = view.enclosingScrollView {
            apply(sv)
        }
    }

    private static func apply(_ sv: NSScrollView) {
        var needsTile = false
        if sv.scrollerStyle != .overlay {
            sv.scrollerStyle = .overlay
            needsTile = true
        }
        if !sv.autohidesScrollers {
            sv.autohidesScrollers = true
            needsTile = true
        }
        if let v = sv.verticalScroller, v.controlSize != .mini {
            v.controlSize = .mini
            needsTile = true
        }
        if let h = sv.horizontalScroller, h.controlSize != .mini {
            h.controlSize = .mini
            needsTile = true
        }
        if needsTile {
            sv.tile()
        }
    }
}

private struct ThinOverlayScrollerAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> PawOverlayScrollerView {
        let v = PawOverlayScrollerView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }

    func updateNSView(_ nsView: PawOverlayScrollerView, context: Context) {
        PawOverlayScrollerView.configureAllAncestorScrollViews(startingFrom: nsView)
    }
}

extension View {
    func pawInteractive(cornerRadius: CGFloat = 7, hoverOpacity: Double = 0.08) -> some View {
        modifier(PawInteractiveModifier(cornerRadius: cornerRadius, hoverOpacity: hoverOpacity))
    }

    func pawThinOverlayScroll() -> some View {
        background(ThinOverlayScrollerAccessor().allowsHitTesting(false))
    }
}

public enum AppThemePreference: String, CaseIterable, Identifiable {
    case system = "跟随系统"
    case dark = "深色"
    case light = "浅色"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return L("跟随系统", "System")
        case .dark: return L("深色", "Dark")
        case .light: return L("浅色", "Light")
        }
    }
}

/// Light & Dark design tokens for the PawStat popover and control window.
struct PawTheme {
    let isDark: Bool

    var popoverBg: Color { isDark ? Color(hex: 0x17181D) : Color(hex: 0xF5F6F8) }
    var cardBg: Color { isDark ? Color(hex: 0x1D1F25) : Color(hex: 0xFFFFFF) }
    var rowBg: Color { isDark ? Color(hex: 0x14161B) : Color(hex: 0xF8F9FB) }
    var controlBg: Color { isDark ? Color(hex: 0x24272F) : Color(hex: 0xF1F3F5) }
    var segmentedBg: Color { isDark ? Color(hex: 0x111216) : Color(hex: 0xEEF0F3) }
    var segActiveBg: Color { isDark ? Color(hex: 0x2B2E37) : Color(hex: 0xFFFFFF) }

    var borderSubtle: Color { isDark ? Color.white.opacity(0.07) : Color(hex: 0xEBEDF0) }
    var borderDefault: Color { isDark ? Color.white.opacity(0.11) : Color(hex: 0xE2E5EA) }

    var textPrimary: Color { isDark ? Color(hex: 0xF4F4F5) : Color(hex: 0x111827) }
    var textSecondary: Color { isDark ? Color(hex: 0xA1A1AA) : Color(hex: 0x4B5563) }
    var textMuted: Color { isDark ? Color(hex: 0x71717A) : Color(hex: 0x6B7280) }

    var accentBlue: Color { isDark ? Color(hex: 0x3B82F6) : Color(hex: 0x0066FF) }
    var accentGreen: Color { Color(hex: 0x10B981) }
    var accentAmber: Color { Color(hex: 0xF59E0B) }
    var accentRed: Color { isDark ? Color(hex: 0xEF4444) : Color(hex: 0xDC2626) }
    var accentComp: Color { isDark ? Color(hex: 0x94A3B8) : Color(hex: 0x9CA3AF) }

    var pillActiveBg: Color { isDark ? Color(hex: 0xF4F4F5) : Color(hex: 0x111827) }
    var pillActiveText: Color { isDark ? Color(hex: 0x111214) : Color(hex: 0xFFFFFF) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// Crisp live ECharts-inspired sparkline with soft vertical gradient area fill (pure CoreGraphics).
struct MiniSparklineView: View {
    let values: [Double]
    let maxVal: Double
    let strokeColor: Color
    let theme: PawTheme

    var body: some View {
        let strokeCG = CoreGraphicsDrawView.cgColor(strokeColor)
        let topCG = CoreGraphicsDrawView.cgColor(strokeColor, alpha: theme.isDark ? 0.28 : 0.18)
        let botCG = CoreGraphicsDrawView.cgColor(strokeColor, alpha: 0.01)
        let lastVal = Int((values.last ?? 0) * 10)
        let key = "\(theme.isDark ? 1 : 0)|\(values.count)|\(lastVal)|\(Int(maxVal))"

        CoreGraphicsDrawView(redrawKey: key) { cg, rect in
            guard values.count >= 2, rect.width > 1, rect.height > 1 else { return }
            let w = rect.width
            let h = rect.height
            let padY: CGFloat = 4
            let usableH = max(1, h - padY * 2)
            let denom = max(0.001, maxVal)

            let linePath = CGMutablePath()
            let areaPath = CGMutablePath()

            for (idx, val) in values.enumerated() {
                let x = (CGFloat(idx) / CGFloat(values.count - 1)) * w
                let clamped = max(0, min(denom, val))
                let y = h - padY - CGFloat(clamped / denom) * usableH

                if idx == 0 {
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
                topColor: topCG,
                bottomColor: botCG,
                topY: 0,
                bottomY: h
            )
            cg.saveGState()
            cg.addPath(linePath)
            cg.setStrokeColor(strokeCG)
            cg.setLineWidth(1.8)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.strokePath()
            cg.restoreGState()
        }
        .frame(height: 36)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 1)
        )
    }
}

/// 3-Segment Unified Memory bar (Active blue / Wired amber / Compressed slate).
struct MemoryStackedBarView: View {
    let activeRatio: Double
    let wiredRatio: Double
    let compressedRatio: Double
    let theme: PawTheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let aW = max(0, min(w, w * activeRatio))
            let wW = max(0, min(w - aW, w * wiredRatio))
            let cW = max(0, min(w - aW - wW, w * compressedRatio))

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(theme.controlBg)

                HStack(spacing: 1) {
                    if aW > 0.5 {
                        Rectangle().fill(theme.accentBlue).frame(width: aW)
                    }
                    if wW > 0.5 {
                        Rectangle().fill(theme.accentAmber).frame(width: wW)
                    }
                    if cW > 0.5 {
                        Rectangle().fill(theme.accentComp).frame(width: cW)
                    }
                    Spacer(minLength: 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .frame(height: 8)
    }
}
#endif
