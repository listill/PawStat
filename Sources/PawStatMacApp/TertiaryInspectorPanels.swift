#if os(macOS)
import SwiftUI
import AppKit
import Combine
import PawStatCore
import PawStatCollector

// MARK: - Generalized Level-3 Panel Content & Controller

enum TertiaryPanelContent: Equatable {
    case historyChart(TertiaryChartMetric)
    case networkDetail(preferredInterface: String?)
    case allSensors(initialFilter: SensorCategoryFilter)
    case fanControl
    case processInspector(label: String, primaryPid: Int32, isGrouped: Bool)
    case diskDetail(mountPoint: String, volumeName: String)
    case batteryDetail
    case bluetoothDetail(deviceName: String)
    case memoryVMDetail

    var panelWidth: CGFloat {
        switch self {
        case .historyChart: return 396
        case .networkDetail: return 372
        case .allSensors: return 372
        case .fanControl: return 368
        case .processInspector: return 376
        case .diskDetail: return 372
        case .batteryDetail: return 368
        case .bluetoothDetail: return 340
        case .memoryVMDetail: return 372
        }
    }

    var initialHeight: CGFloat {
        switch self {
        case .historyChart: return 236
        case .networkDetail: return 468
        case .allSensors: return 520
        case .fanControl: return 420
        case .processInspector: return 420
        case .diskDetail: return 420
        case .batteryDetail: return 420
        case .bluetoothDetail: return 270
        case .memoryVMDetail: return 460
        }
    }

    var minHeight: CGFloat {
        switch self {
        case .historyChart: return 236
        default: return 180
        }
    }

    var maxHeight: CGFloat {
        switch self {
        case .historyChart: return 236
        default: return 668
        }
    }

    var usesFixedHeight: Bool {
        if case .historyChart = self { return true }
        return false
    }

    var contentIdentity: String {
        switch self {
        case .historyChart(let m): return "chart_\(m.rawValue)"
        case .networkDetail(let iface): return "net_\(iface ?? "auto")"
        case .allSensors(let f): return "sensors_\(f.rawValue)"
        case .fanControl: return "fan_control"
        case .processInspector(let label, let pid, let grp): return "proc_\(label)_\(pid)_\(grp)"
        case .diskDetail(let mp, _): return "disk_\(mp)"
        case .batteryDetail: return "battery_detail"
        case .bluetoothDetail(let name): return "bt_\(name)"
        case .memoryVMDetail: return "mem_vm_detail"
        }
    }
}

private struct TertiaryInspectorHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

/// Borderless non-activating NSPanel that preserves its exact requested screen frame
/// so Level-2 and Level-3 panels stay pixel-aligned with the Level-1 MenuBarExtra top edge.
final class FloatingHoverNSPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// Generalized Level-3 standalone floating inspector panel positioned flush to the left of Level-2.
/// Supports expanded history charts, Network/IP/DNS/Wi-Fi details, All Sensors, Fan Studio, and Process Inspector.
@MainActor
final class TertiaryPanelController {
    private var panel: NSPanel?
    private var hostingView: NSHostingView<TertiaryPanelHostShellView>?
    private var currentContent: TertiaryPanelContent?
    private var hideTask: Task<Void, Never>?
    private var isHoveringPanel: Bool = false
    private weak var lastAnchorPanel: NSWindow?

    func show(
        content: TertiaryPanelContent,
        anchorPanel: NSWindow?,
        controller: AppController,
        onHoverChange: @escaping (Bool) -> Void
    ) {
        hideTask?.cancel()
        if let anchorPanel {
            lastAnchorPanel = anchorPanel
        }
        let contentChanged = (currentContent != content)
        currentContent = content

        let panel = ensurePanel(width: content.panelWidth, height: content.initialHeight)
        panel.minSize = NSSize(width: content.panelWidth, height: content.minHeight)
        panel.maxSize = NSSize(width: content.panelWidth, height: content.maxHeight)

        let targetAppearanceName: NSAppearance.Name = controller.effectiveIsDark ? .darkAqua : .aqua
        if panel.appearance?.name != targetAppearanceName {
            panel.appearance = NSAppearance(named: targetAppearanceName)
        }

        if hostingView == nil || contentChanged {
            let rootView = TertiaryPanelHostShellView(
                content: content,
                controller: controller,
                onHoverChange: { [weak self] hovering in
                    guard let self else { return }
                    self.isHoveringPanel = hovering
                    onHoverChange(hovering)
                    if hovering {
                        self.cancelScheduledHide()
                    } else {
                        self.scheduleHide(onHidden: { onHoverChange(false) })
                    }
                },
                onHeightMeasured: { [weak self] measured in
                    self?.updateHeight(measured, expectedContent: content)
                }
            )
            let container = NSView(frame: NSRect(x: 0, y: 0, width: content.panelWidth, height: content.initialHeight))
            container.autoresizingMask = [.width, .height]
            let hosting = NSHostingView(rootView: rootView)
            hosting.sizingOptions = []
            hosting.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(hosting)
            NSLayoutConstraint.activate([
                hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                hosting.topAnchor.constraint(equalTo: container.topAnchor),
                hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
            panel.contentView = container
            self.hostingView = hosting
            applyFrame(width: content.panelWidth, height: content.initialHeight, to: panel, anchorPanel: anchorPanel ?? lastAnchorPanel)
        } else {
            applyFrame(width: content.panelWidth, height: panel.frame.height, to: panel, anchorPanel: anchorPanel ?? lastAnchorPanel)
        }

        panel.orderFrontRegardless()
    }

    func updateHeight(_ rawHeight: CGFloat, expectedContent: TertiaryPanelContent) {
        guard !expectedContent.usesFixedHeight, rawHeight > 0 else { return }
        let clamped = min(expectedContent.maxHeight, max(expectedContent.minHeight, ceil(rawHeight)))
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, self.currentContent == expectedContent else { return }
            if abs(panel.frame.height - clamped) >= 2 {
                self.applyFrame(width: expectedContent.panelWidth, height: clamped, to: panel, anchorPanel: self.lastAnchorPanel)
            }
        }
    }

    func alignToAnchor(_ anchorPanel: NSWindow?) {
        if let anchorPanel {
            lastAnchorPanel = anchorPanel
        }
        guard let panel, panel.isVisible, let content = currentContent else { return }
        applyFrame(width: content.panelWidth, height: panel.frame.height, to: panel, anchorPanel: anchorPanel ?? lastAnchorPanel)
    }

    func scheduleHide(onHidden: (() -> Void)? = nil) {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if NSEvent.pressedMouseButtons != 0 {
                    self.scheduleHide(onHidden: onHidden)
                    return
                }
                if !self.isHoveringPanel {
                    self.hideImmediate()
                    onHidden?()
                }
            }
        }
    }

    func cancelScheduledHide() {
        hideTask?.cancel()
    }

    func hideImmediate() {
        hideTask?.cancel()
        isHoveringPanel = false
        currentContent = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        hostingView = nil
    }

    private func applyFrame(width: CGFloat, height rawHeight: CGFloat, to panel: NSPanel, anchorPanel: NSWindow?) {
        if let anchor = anchorPanel, anchor.isVisible {
            let anchorFrame = anchor.frame
            let screenFrame = (anchor.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

            var x = anchorFrame.minX - width - 8
            if x < screenFrame.minX + 6 {
                x = max(screenFrame.minX + 6, anchorFrame.minX - width + 40)
            }
            let targetTop = round(anchorFrame.maxY)
            let maxAllowedHeight = max(180, floor(targetTop - screenFrame.minY - 8))
            let height = min(rawHeight, maxAllowedHeight)
            let y = max(screenFrame.minY + 8, targetTop - height)
            panel.setFrame(NSRect(x: round(x), y: round(y), width: width, height: height), display: true)
            panel.level = NSWindow.Level(rawValue: max(anchor.level.rawValue + 1, NSWindow.Level.popUpMenu.rawValue + 2))
        } else {
            let mouse = NSEvent.mouseLocation
            let screenFrame = (NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main)?.visibleFrame
                ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let height = min(rawHeight, max(180, floor(screenFrame.height - 20)))
            let x = max(screenFrame.minX + 8, min(screenFrame.maxX - width - 8, mouse.x - width - 20))
            let y = max(screenFrame.minY + 8, screenFrame.maxY - height - 8)
            panel.setFrame(NSRect(x: round(x), y: round(y), width: width, height: height), display: true)
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 2)
        }
        panel.invalidateShadow()
    }

    private func ensurePanel(width: CGFloat, height: CGFloat) -> NSPanel {
        if let existing = panel { return existing }
        let p = FloatingHoverNSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.acceptsMouseMovedEvents = true
        p.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]
        p.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 2)
        self.panel = p
        return p
    }
}

// MARK: - Level-3 Root Shell

private struct TertiaryPanelHostShellView: View {
    let content: TertiaryPanelContent
    @ObservedObject var controller: AppController
    @Environment(\.colorScheme) private var systemScheme
    let onHoverChange: (Bool) -> Void
    let onHeightMeasured: (CGFloat) -> Void

    private var theme: PawTheme {
        controller.resolvedTheme(systemScheme: systemScheme)
    }

    var body: some View {
        let _ = controller.appLanguage
        Group {
            switch content {
            case .historyChart(let metric):
                TertiaryHistoryChartPanelView(
                    metric: metric,
                    controller: controller,
                    onHoverChange: onHoverChange
                )
            case .networkDetail(let preferredInterface):
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryNetworkDetailView(
                        preferredInterface: preferredInterface,
                        controller: controller,
                        theme: theme
                    )
                }
            case .allSensors(let initialFilter):
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryAllSensorsView(
                        initialFilter: initialFilter,
                        controller: controller,
                        theme: theme
                    )
                }
            case .fanControl:
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryFanControlView(
                        controller: controller,
                        theme: theme
                    )
                }
            case .processInspector(let label, let primaryPid, let isGrouped):
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryProcessInspectorView(
                        label: label,
                        primaryPid: primaryPid,
                        isGrouped: isGrouped,
                        controller: controller,
                        theme: theme
                    )
                }
            case .diskDetail(let mountPoint, let volumeName):
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryDiskDetailView(
                        mountPoint: mountPoint,
                        volumeName: volumeName,
                        controller: controller,
                        theme: theme
                    )
                }
            case .batteryDetail:
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryBatteryDetailView(
                        controller: controller,
                        theme: theme
                    )
                }
            case .bluetoothDetail(let deviceName):
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryBluetoothDetailView(
                        deviceName: deviceName,
                        controller: controller,
                        theme: theme
                    )
                }
            case .memoryVMDetail:
                TertiaryScrollShell(theme: theme, onHeightMeasured: onHeightMeasured, onHoverChange: onHoverChange) {
                    TertiaryMemoryVMDetailView(
                        controller: controller,
                        theme: theme
                    )
                }
            }
        }
        .id(content.contentIdentity)
        .preferredColorScheme(controller.effectiveColorScheme)
    }
}

/// Shared matte rounded container + auto-height measurement + thin overlay scrolling for Level-3 inspectors.
private struct TertiaryScrollShell<Content: View>: View {
    let theme: PawTheme
    let onHeightMeasured: (CGFloat) -> Void
    let onHoverChange: (Bool) -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            content()
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: TertiaryInspectorHeightKey.self, value: geo.size.height)
                    }
                )
                .pawThinOverlayScroll()
        }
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
        .onPreferenceChange(TertiaryInspectorHeightKey.self) { height in
            if height > 0 {
                onHeightMeasured(ceil(height + 2))
            }
        }
    }
}

// MARK: - Shared Mini UI Helpers for Level-3 Cards

struct TertiaryCard<Content: View>: View {
    let title: String
    var trailingBadge: String? = nil
    var trailingColor: Color? = nil
    let theme: PawTheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let badge = trailingBadge, !badge.isEmpty {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(trailingColor ?? theme.textSecondary)
                        .lineLimit(1)
                }
            }
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(theme.borderDefault, lineWidth: 1))
    }
}

struct TertiaryCopyableRow: View {
    let label: String
    let value: String
    var valueColor: Color? = nil
    let theme: PawTheme
    @Binding var copiedKey: String?

    private var rowKey: String { "\(label):\(value)" }

    var body: some View {
        let isCopied = copiedKey == rowKey
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            copiedKey = rowKey
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                if copiedKey == rowKey { copiedKey = nil }
            }
        } label: {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if isCopied {
                    Text(L("已复制", "Copied"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.accentGreen)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(theme.accentGreen.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                } else {
                    Text(value)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(valueColor ?? theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .pawInteractive(cornerRadius: 5, hoverOpacity: 0.08)
        }
        .buttonStyle(.plain)
        .help(L("点击复制：\(value)", "Click to copy: \(value)"))
    }
}

// MARK: - 1. Level-3 Network / Interface / DNS / Wi-Fi Inspector

private struct TertiaryNetworkDetailView: View {
    let preferredInterface: String?
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var inspection: NetworkInspectionSnapshot? = nil
    @State private var selectedIfName: String? = nil
    @State private var copiedKey: String? = nil

    private var activeInterface: NetworkInterfaceDetail? {
        guard let inspection else { return nil }
        if let sel = selectedIfName,
           let match = inspection.interfaces.first(where: { $0.name == sel }) {
            return match
        }
        if let pref = preferredInterface,
           let match = inspection.interfaces.first(where: { $0.name == pref }) {
            return match
        }
        return inspection.interfaces.first(where: { $0.isPrimary }) ?? inspection.interfaces.first
    }

    private func refreshAsync() async {
        let captured = await Task.detached(priority: .utility) {
            NetworkDetailInspector.capture()
        }.value
        guard !Task.isCancelled else { return }
        inspection = captured
        if selectedIfName == nil {
            selectedIfName = preferredInterface ?? captured.primaryInterface ?? captured.interfaces.first?.name
        }
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(alignment: .leading, spacing: 10) {
            headerBar
            if let inspection {
                interfaceSwitcher(inspection)
                if let iface = activeInterface {
                    addressCard(iface)
                }
                if let wifi = inspection.wifi, activeInterface == nil || activeInterface?.name == wifi.interfaceName {
                    wifiRadioCard(wifi)
                }
                dnsAndProxyCard(inspection)
                if let iface = activeInterface {
                    trafficAndSettingsCard(iface)
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取网卡信息…", "Inspecting network interfaces…"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.vertical, 12)
            }
        }
        .task {
            while !Task.isCancelled {
                await refreshAsync()
                try? await Task.sleep(for: .seconds(3.0))
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Text(L("网卡与网络详情", "Network & Interface Details"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button {
                Task { await refreshAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 22, height: 22)
                    .background(theme.rowBg)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.borderSubtle, lineWidth: 1))
                    .pawInteractive(cornerRadius: 5, hoverOpacity: 0.10)
            }
            .buttonStyle(.plain)
            .help(L("立即刷新网络状态", "Refresh network status"))
        }
    }

    @ViewBuilder
    private func interfaceSwitcher(_ inspection: NetworkInspectionSnapshot) -> some View {
        if !inspection.interfaces.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(inspection.interfaces) { iface in
                        let selected = activeInterface?.name == iface.name
                        Button {
                            selectedIfName = iface.name
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(iface.isUp && iface.isRunning ? theme.accentGreen : theme.textMuted)
                                    .frame(width: 5.5, height: 5.5)
                                Text(iface.name)
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(selected ? theme.pillActiveText : theme.textPrimary)
                                Text(iface.displayName)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(selected ? theme.pillActiveText.opacity(0.85) : theme.textMuted)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(selected ? theme.pillActiveBg : theme.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(selected ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1)
                            )
                            .pawInteractive(cornerRadius: 6, hoverOpacity: selected ? 0.05 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func addressCard(_ iface: NetworkInterfaceDetail) -> some View {
        let badge: String = {
            var parts: [String] = []
            parts.append(iface.isUp && iface.isRunning ? L("活跃", "Up") : L("离线", "Down"))
            if let spd = iface.linkSpeedMbps {
                parts.append(spd >= 1000 ? String(format: "%.1f Gbps", Double(spd) / 1000.0) : "\(spd) Mbps")
            }
            return parts.joined(separator: " · ")
        }()

        return TertiaryCard(
            title: "\(iface.displayName) (\(iface.name))",
            trailingBadge: badge,
            trailingColor: iface.isUp && iface.isRunning ? theme.accentGreen : theme.textMuted,
            theme: theme
        ) {
            VStack(spacing: 2) {
                if let v4 = iface.ipv4 {
                    TertiaryCopyableRow(label: "IPv4", value: v4, valueColor: theme.accentBlue, theme: theme, copiedKey: $copiedKey)
                }
                if let mask = iface.netmask {
                    TertiaryCopyableRow(label: L("子网掩码", "Subnet Mask"), value: mask, theme: theme, copiedKey: $copiedKey)
                }
                if iface.isPrimary, let router = inspection?.routerIp {
                    TertiaryCopyableRow(label: L("默认网关", "Router"), value: router, theme: theme, copiedKey: $copiedKey)
                }
                if let v6 = iface.ipv6Global {
                    TertiaryCopyableRow(label: "IPv6", value: v6, theme: theme, copiedKey: $copiedKey)
                }
                if let v6ll = iface.ipv6LinkLocal {
                    TertiaryCopyableRow(label: L("IPv6 本地链路", "IPv6 Link-Local"), value: v6ll, valueColor: theme.textSecondary, theme: theme, copiedKey: $copiedKey)
                }
                if let mac = iface.macAddress {
                    TertiaryCopyableRow(label: L("MAC 地址", "MAC Address"), value: mac, theme: theme, copiedKey: $copiedKey)
                }
                if let mtu = iface.mtu {
                    HStack {
                        Text("MTU")
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Text("\(mtu)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                }
            }
            Text(L("点击任意地址即可复制", "Click any address to copy"))
                .font(.system(size: 9))
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, 5)
        }
    }

    private func wifiRadioCard(_ wifi: WiFiRadioDetail) -> some View {
        let signalQuality: Double = min(1.0, max(0.08, Double(wifi.rssiDbm + 95) / 55.0))
        let signalColor: Color = wifi.rssiDbm >= -60 ? theme.accentGreen : (wifi.rssiDbm >= -75 ? theme.accentAmber : theme.accentRed)
        let chLabel: String = {
            var segs: [String] = [wifi.band]
            if let ch = wifi.channelNumber { segs.append("Ch \(ch)") }
            if let w = wifi.channelWidthMHz { segs.append("\(w) MHz") }
            return segs.joined(separator: " · ")
        }()

        return TertiaryCard(
            title: L("Wi-Fi 射频信息", "Wi-Fi Radio"),
            trailingBadge: wifi.securityLabel,
            trailingColor: theme.accentBlue,
            theme: theme
        ) {
            VStack(spacing: 4) {
                if let ssid = wifi.ssid, !ssid.isEmpty {
                    TertiaryCopyableRow(label: "SSID", value: ssid, valueColor: theme.textPrimary, theme: theme, copiedKey: $copiedKey)
                }
                if let bssid = wifi.bssid, !bssid.isEmpty {
                    TertiaryCopyableRow(label: "BSSID", value: bssid, valueColor: theme.textSecondary, theme: theme, copiedKey: $copiedKey)
                }
                HStack {
                    Text(L("频段与信道", "Band & Channel"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text(chLabel)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)

                HStack(spacing: 6) {
                    Text(L("信号 / 噪声", "RSSI / Noise"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text("\(wifi.rssiDbm) / \(wifi.noiseDbm) dBm (SNR \(wifi.snrDb))")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(signalColor)
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)

                PixelSegmentBar(progress: signalQuality, segments: 18, activeColor: signalColor, trackColor: theme.controlBg, height: 4.5, spacing: 1.5)
                    .padding(.horizontal, 5)

                if wifi.txRateMbps > 0 {
                    HStack {
                        Text(L("物理协商速率", "Tx Rate"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Text(String(format: "%.0f Mbps", wifi.txRateMbps))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.accentBlue)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func dnsAndProxyCard(_ inspection: NetworkInspectionSnapshot) -> some View {
        TertiaryCard(
            title: L("DNS 与系统代理", "DNS & System Proxy"),
            trailingBadge: inspection.proxies.hasAnyProxy ? L("代理已启用", "Proxy Active") : L("直连", "Direct"),
            trailingColor: inspection.proxies.hasAnyProxy ? theme.accentAmber : theme.accentGreen,
            theme: theme
        ) {
            VStack(spacing: 3) {
                if inspection.dnsServers.isEmpty {
                    HStack {
                        Text("DNS")
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Text("—")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(theme.textMuted)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                } else {
                    ForEach(Array(inspection.dnsServers.prefix(4).enumerated()), id: \.offset) { idx, server in
                        TertiaryCopyableRow(
                            label: idx == 0 ? "DNS" : "DNS \(idx + 1)",
                            value: server,
                            valueColor: theme.accentBlue,
                            theme: theme,
                            copiedKey: $copiedKey
                        )
                    }
                }
                if !inspection.searchDomains.isEmpty {
                    TertiaryCopyableRow(
                        label: L("搜索域", "Search Domain"),
                        value: inspection.searchDomains.joined(separator: ", "),
                        valueColor: theme.textSecondary,
                        theme: theme,
                        copiedKey: $copiedKey
                    )
                }
                if inspection.proxies.hasAnyProxy {
                    Divider().opacity(0.3).padding(.vertical, 2)
                    if let http = inspection.proxies.httpEndpoint {
                        TertiaryCopyableRow(label: "HTTP Proxy", value: http, valueColor: theme.accentAmber, theme: theme, copiedKey: $copiedKey)
                    }
                    if let https = inspection.proxies.httpsEndpoint, https != inspection.proxies.httpEndpoint {
                        TertiaryCopyableRow(label: "HTTPS Proxy", value: https, valueColor: theme.accentAmber, theme: theme, copiedKey: $copiedKey)
                    }
                    if let socks = inspection.proxies.socksEndpoint {
                        TertiaryCopyableRow(label: "SOCKS Proxy", value: socks, valueColor: theme.accentAmber, theme: theme, copiedKey: $copiedKey)
                    }
                    if let pac = inspection.proxies.pacURL, !pac.isEmpty {
                        TertiaryCopyableRow(label: "PAC", value: pac, valueColor: theme.accentAmber, theme: theme, copiedKey: $copiedKey)
                    }
                }
            }
        }
    }

    private func trafficAndSettingsCard(_ iface: NetworkInterfaceDetail) -> some View {
        TertiaryCard(title: L("接口累计流量（自开机）", "Interface Lifetime Traffic"), theme: theme) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("总下载 ↓", "Total Rx ↓"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(theme.textMuted)
                    Text(ByteFormatter.formatBytes(iface.rxBytes))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.accentBlue)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(7)
                .background(theme.rowBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(L("总上传 ↑", "Total Tx ↑"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(theme.textMuted)
                    Text(ByteFormatter.formatBytes(iface.txBytes))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.accentGreen)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(7)
                .background(theme.rowBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "network")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("打开系统网络设置", "Open Network Settings"))
                        .font(.system(size: 10.5, weight: .medium))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(theme.rowBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.borderSubtle, lineWidth: 1))
                .pawInteractive(cornerRadius: 6, hoverOpacity: 0.10)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - 2. Level-3 All Hardware Sensors Inspector

private enum AllSensorsTab: String, CaseIterable, Identifiable {
    case all, temp, power, voltage, current, fan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L("全部", "All")
        case .temp: return L("温度", "Temp")
        case .power: return L("功耗", "Power")
        case .voltage: return L("电压", "Volt")
        case .current: return L("电流", "Amp")
        case .fan: return L("风扇", "Fan")
        }
    }

    init(from filter: SensorCategoryFilter) {
        switch filter {
        case .all: self = .all
        case .temp: self = .temp
        case .power: self = .power
        case .electrical: self = .voltage
        }
    }

    func matches(_ s: SensorReading) -> Bool {
        switch self {
        case .all: return true
        default: return s.category == rawValue
        }
    }
}

private struct TertiaryAllSensorsView: View {
    let initialFilter: SensorCategoryFilter
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var selectedTab: AllSensorsTab = .all
    @State private var useFahrenheit: Bool = false
    @State private var sessionPeaks: [String: Double] = [:]

    private func formatSensor(_ sensor: SensorReading, value: Double) -> String {
        if sensor.category == "temp" && useFahrenheit {
            let f = value * 9.0 / 5.0 + 32.0
            return String(format: "%.1f °F", f)
        }
        switch sensor.unit {
        case "RPM":
            return "\(Int(round(value))) RPM"
        case "V", "A":
            return String(format: "%.2f %@", value, sensor.unit)
        default:
            return String(format: "%.1f %@", value, sensor.unit)
        }
    }

    private var thermalStateBadge: (String, Color) {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return (L("散热正常", "Nominal"), theme.accentGreen)
        case .fair: return (L("温热", "Fair"), theme.accentAmber)
        case .serious: return (L("高热", "Serious"), theme.accentAmber)
        case .critical: return (L("热节流", "Critical"), theme.accentRed)
        @unknown default: return (L("正常", "Nominal"), theme.accentGreen)
        }
    }

    var body: some View {
        let _ = controller.appLanguage
        let snap = controller.snapshot
        let allSensors = snap.sensors
        let filtered = allSensors.filter { selectedTab.matches($0) }
        let thermal = thermalStateBadge

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L("全量硬件传感器", "All Hardware Sensors"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("\(filtered.count)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.accentBlue)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(theme.accentBlue.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                Spacer(minLength: 4)
                Button {
                    useFahrenheit.toggle()
                } label: {
                    Text(useFahrenheit ? "°F" : "°C")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(theme.rowBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.borderDefault, lineWidth: 1))
                        .pawInteractive(cornerRadius: 5, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)
                .help(L("切换摄氏度 / 华氏度", "Toggle Celsius / Fahrenheit"))
            }

            // Category Filter Bar
            HStack(spacing: 2) {
                ForEach(AllSensorsTab.allCases) { tab in
                    let active = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        Text(tab.title)
                            .font(.system(size: 9.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(active ? theme.segActiveBg : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                            .pawInteractive(cornerRadius: 4.5, hoverOpacity: active ? 0.04 : 0.10)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(theme.segmentedBg)
            .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6.5).stroke(theme.borderSubtle, lineWidth: 1))

            // Thermal & Power Summary Strip
            HStack(spacing: 6) {
                sensorMiniKPI(
                    label: L("热状态", "Thermal"),
                    value: thermal.0,
                    color: thermal.1
                )
                sensorMiniKPI(
                    label: L("整机功耗", "System Power"),
                    value: String(format: "%.1f W", snap.power.totalWatts),
                    color: theme.accentAmber
                )
                sensorMiniKPI(
                    label: L("今日电费", "Cost Today"),
                    value: controller.todayCostFormatted,
                    color: theme.accentGreen
                )
            }

            // Complete Sensor Rows with Heat Bars & Session Peaks
            TertiaryCard(
                title: L("传感器读数与会话峰值", "Live Readings & Session Peaks"),
                trailingBadge: L("当前 / 峰值", "Now / Peak"),
                theme: theme
            ) {
                if filtered.isEmpty {
                    Text(L("当前分类暂无可用传感器", "No sensors available in this category"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 5.5) {
                        ForEach(filtered) { s in
                            let (prog, col) = SensorReadingStyle.progressAndColor(s, theme: theme)
                            let peak = max(s.value, sessionPeaks[s.id] ?? s.value)
                            HStack(spacing: 6) {
                                Text(s.label)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(theme.textSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                PixelSegmentBar(progress: prog, segments: 6, activeColor: col, trackColor: theme.controlBg, height: 4.5, spacing: 1.5)
                                    .frame(width: 40)
                                Text(formatSensor(s, value: s.value))
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(theme.textPrimary)
                                    .monospacedDigit()
                                    .frame(width: 58, alignment: .trailing)
                                Text(formatSensor(s, value: peak))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(theme.textMuted)
                                    .monospacedDigit()
                                    .frame(width: 52, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            selectedTab = AllSensorsTab(from: initialFilter)
            recordPeaks(snap.sensors)
        }
        .onChange(of: snap.sensors) { _, next in
            recordPeaks(next)
        }
    }

    private func recordPeaks(_ sensors: [SensorReading]) {
        for s in sensors {
            if let existing = sessionPeaks[s.id] {
                if s.value > existing { sessionPeaks[s.id] = s.value }
            } else {
                sessionPeaks[s.id] = s.value
            }
        }
    }

    private func sensorMiniKPI(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderDefault, lineWidth: 1))
    }
}

// MARK: - 3. Level-3 Fan & Thermal Control Studio

private struct TertiaryFanControlView: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme

    private var thermalStateInfo: (String, Color) {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return (L("散热正常", "Nominal"), theme.accentGreen)
        case .fair: return (L("温热", "Fair"), theme.accentAmber)
        case .serious: return (L("高热", "Serious"), theme.accentAmber)
        case .critical: return (L("热节流", "Critical"), theme.accentRed)
        @unknown default: return (L("正常", "Nominal"), theme.accentGreen)
        }
    }

    var body: some View {
        let _ = controller.appLanguage
        let snap = controller.snapshot
        let thermal = thermalStateInfo

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L("风扇与散热控制", "Fan & Thermal Control"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle().fill(thermal.1).frame(width: 6, height: 6)
                    Text(String(format: "%.0f°C · %@", snap.thermal.socCelsius, thermal.0))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(thermal.1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(thermal.1.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            // Mode Switcher + Live Fan RPM Bars
            TertiaryCard(
                title: L("运行模式与风扇阵列", "Mode & Fan Array"),
                trailingBadge: String(format: L("目标 %.0f%%", "Target %.0f%%"), controller.activeFanTargetPercent),
                trailingColor: theme.accentBlue,
                theme: theme
            ) {
                HStack(spacing: 4) {
                    ForEach(FanControlMode.allCases) { mode in
                        let active = controller.fanControlState.mode == mode
                        Button {
                            controller.fanControlState.mode = mode
                        } label: {
                            Text(mode.shortLabel)
                                .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? theme.pillActiveText : theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(active ? theme.pillActiveBg : theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 5.5).stroke(active ? theme.pillActiveBg : theme.borderSubtle, lineWidth: 1))
                                .pawInteractive(cornerRadius: 5.5, hoverOpacity: active ? 0.05 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if snap.fans.isEmpty {
                    Text(L("未检测到内置风扇（被动散热机型）", "No internal fans detected (fanless Mac)"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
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
                                segments: 18,
                                activeColor: theme.accentGreen,
                                trackColor: theme.controlBg,
                                height: 5,
                                spacing: 1.5
                            )
                        }
                    }
                }
            }

            // Mode-specific Controls (Manual Slider or Interactive Curve Studio)
            modeControlCard(snap)

            // Helper Status / Optional Install Banner
            helperStatusCard
        }
        .onAppear {
            controller.refreshFanHelperStatus()
        }
    }

    @ViewBuilder
    private func modeControlCard(_ snap: PawStatSnapshot) -> some View {
        switch controller.fanControlState.mode {
        case .manual:
            TertiaryCard(title: L("手动定速调节", "Manual Speed Override"), theme: theme) {
                HStack {
                    Text(L("目标转速占比", "Target Speed"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    let pct = controller.fanControlState.manualPercent
                    let estRpm: String = {
                        guard let firstFan = snap.fans.first else { return "" }
                        let span = max(0, firstFan.maxRpm - firstFan.minRpm)
                        let target = firstFan.minRpm + Int(round(Double(span) * pct / 100.0))
                        return " · \(target) RPM"
                    }()
                    Text(String(format: "%.0f%%%@", pct, estRpm))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.accentBlue)
                        .monospacedDigit()
                }

                Slider(
                    value: Binding(
                        get: { controller.fanControlState.manualPercent },
                        set: { controller.fanControlState.manualPercent = round($0) }
                    ),
                    in: 0...100,
                    step: 1
                )
                .controlSize(.small)
                .tint(theme.accentBlue)

                HStack(spacing: 4) {
                    ForEach([25.0, 50.0, 75.0, 100.0], id: \.self) { presetPct in
                        let active = abs(controller.fanControlState.manualPercent - presetPct) < 0.5
                        Button {
                            controller.fanControlState.manualPercent = presetPct
                        } label: {
                            Text("\(Int(presetPct))%")
                                .font(.system(size: 10, weight: active ? .semibold : .medium, design: .monospaced))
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
            }

        case .curve, .auto:
            TertiaryCard(
                title: controller.fanControlState.mode == .curve
                    ? L("自定义温控曲线编辑器", "Custom Temperature Curve")
                    : L("温控曲线预览（拖动节点即可切入自定义）", "Curve Preview (Drag handle to customize)"),
                theme: theme
            ) {
                HStack(spacing: 4) {
                    ForEach(FanCurvePreset.allPresets) { preset in
                        let matches = controller.fanControlState.mode == .curve
                            && controller.fanControlState.curvePoints == preset.points
                        Button {
                            controller.applyFanCurvePreset(preset)
                        } label: {
                            Text(preset.name)
                                .font(.system(size: 9.5, weight: matches ? .semibold : .medium))
                                .foregroundStyle(matches ? theme.pillActiveText : theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(matches ? theme.pillActiveBg : theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(matches ? theme.pillActiveBg : theme.borderSubtle, lineWidth: 1))
                                .pawInteractive(cornerRadius: 5, hoverOpacity: matches ? 0.05 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                }

                FanCurveInteractiveCanvas(
                    points: controller.fanControlState.curvePoints,
                    currentTempCelsius: snap.thermal.socCelsius,
                    evaluatedSpeedPercent: controller.fanEngine.evaluateCurvePercent(
                        tempCelsius: snap.thermal.socCelsius,
                        points: controller.fanControlState.curvePoints
                    ),
                    theme: theme,
                    height: 124,
                    interactive: true,
                    onUpdatePoint: { id, temp, pct in
                        controller.updateFanCurvePoint(id: id, tempCelsius: temp, speedPercent: pct)
                    }
                )

                let sortedPts = controller.fanControlState.curvePoints.sorted { $0.tempCelsius < $1.tempCelsius }
                HStack(spacing: 4) {
                    ForEach(sortedPts) { pt in
                        Text(String(format: "%.0f°→%.0f%%", pt.tempCelsius, pt.speedPercent))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3.5)
                            .background(theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(theme.borderSubtle, lineWidth: 1))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var helperStatusCard: some View {
        if controller.isFanHelperReady {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(controller.fanControlState.mode == .auto ? theme.accentGreen : theme.accentBlue)
                    .frame(width: 5.5, height: 5.5)
                Text(controller.fanStatusMessage)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(theme.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderDefault, lineWidth: 1))
        } else {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("安装风扇控制 Helper 以生效", "Install Fan Helper to Apply"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text(controller.fanHelperNotice ?? L("可选组件 · 仅用于写入 SMC 调节转速", "Optional · Used only for SMC fan speed writes"))
                        .font(.system(size: 9))
                        .foregroundStyle(controller.fanHelperNotice != nil ? theme.accentAmber : theme.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                let busy = controller.fanHelperStatus == .installing
                Button {
                    controller.installFanHelper()
                } label: {
                    Text(busy ? L("安装中...", "Installing...") : L("安装 Helper", "Install Helper"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.pillActiveText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(theme.pillActiveBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                        .pawInteractive(cornerRadius: 5.5, hoverOpacity: 0.08)
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(theme.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderDefault, lineWidth: 1))
        }
    }
}

// MARK: - 4. Level-3 Process & Grouped App Inspector

private struct TertiaryProcessInspectorView: View {
    let label: String
    let primaryPid: Int32
    let isGrouped: Bool
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var detail: ProcessInspectionSnapshot? = nil
    @State private var copiedKey: String? = nil
    @State private var confirmForceQuit: Bool = false
    @State private var statusBanner: String? = nil

    /// Lightweight zero-syscall seed rendered immediately on frame 1 while background inspection runs.
    private var fallbackSeed: ProcessInspectionSnapshot {
        let live = controller.snapshot.topProcesses
        let targetNorm = ProcessMetrics.normalizedGroupLabel(for: label).lowercased()
        let matching = live.filter { proc in
            if !isGrouped { return proc.pid == primaryPid }
            let norm = ProcessMetrics.normalizedGroupLabel(for: proc.label).lowercased()
            return proc.pid == primaryPid || norm == targetNorm || proc.label.lowercased() == label.lowercased()
        }
        let members = matching.map { proc in
            ProcessMemberDetail(
                pid: proc.pid,
                parentPid: 0,
                name: proc.name,
                executablePath: nil,
                cpuPercent: proc.cpuPercent,
                memoryBytes: proc.memoryBytes,
                threadCount: 1,
                architecture: "Apple Silicon",
                cpuTimeSeconds: 0,
                isMainApp: proc.pid == primaryPid
            )
        }
        let totalCpu = (members.reduce(0.0) { $0 + $1.cpuPercent } * 10).rounded() / 10
        let totalMem = members.reduce(UInt64(0)) { $0 &+ $1.memoryBytes }
        return ProcessInspectionSnapshot(
            groupLabel: label,
            isGrouped: isGrouped,
            primaryPid: primaryPid,
            bundlePath: nil,
            executablePath: nil,
            architecture: "Apple Silicon",
            totalCpuPercent: totalCpu,
            totalMemoryBytes: totalMem,
            totalThreads: max(1, members.count),
            members: members,
            canTerminate: false
        )
    }

    private func reloadAsync(scanAllSystemPids: Bool) async {
        let live = controller.snapshot.topProcesses
        let knownPids = detail?.members.map(\.pid) ?? []
        let targetLabel = label
        let targetPid = primaryPid
        let grouped = isGrouped
        let inspected = await Task.detached(priority: .utility) {
            ProcessDetailInspector.inspect(
                label: targetLabel,
                primaryPid: targetPid,
                isGrouped: grouped,
                liveProcesses: live,
                knownMemberPids: knownPids,
                scanAllSystemPids: scanAllSystemPids
            )
        }.value
        guard !Task.isCancelled else { return }
        detail = inspected
    }

    private func formatCPUTime(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    var body: some View {
        let _ = controller.appLanguage
        let info = detail ?? fallbackSeed
        let isRosetta = info.architecture.contains("Rosetta")

        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 6) {
                Text(info.groupLabel)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                if info.members.count > 1 {
                    Text("×\(info.members.count)")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.accentBlue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(theme.accentBlue.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                Spacer(minLength: 4)
                Text(info.architecture)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isRosetta ? theme.accentAmber : theme.accentGreen)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background((isRosetta ? theme.accentAmber : theme.accentGreen).opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            }

            // KPI Overview Strip
            HStack(spacing: 6) {
                procKPI(L("总 CPU", "Total CPU"), String(format: "%.1f%%", info.totalCpuPercent), theme.accentBlue)
                procKPI(L("物理内存", "Phys Mem"), ByteFormatter.formatBytes(info.totalMemoryBytes), theme.textPrimary)
                procKPI(L("线程", "Threads"), "\(info.totalThreads)", theme.accentGreen)
                procKPI("PID", "\(info.primaryPid)", theme.textSecondary)
            }

            // Path & Quick Actions Card
            if let path = info.bundlePath ?? info.executablePath {
                TertiaryCard(title: L("路径与快捷操作", "Location & Controls"), theme: theme) {
                    TertiaryCopyableRow(
                        label: info.bundlePath != nil ? L("应用包", "App Bundle") : L("可执行文件", "Binary"),
                        value: path,
                        valueColor: theme.textSecondary,
                        theme: theme,
                        copiedKey: $copiedKey
                    )

                    HStack(spacing: 6) {
                        Button {
                            ProcessDetailInspector.revealInFinder(path: path)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "folder")
                                    .font(.system(size: 10))
                                Text(L("在访达中显示", "Reveal"))
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundStyle(theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background(theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.borderSubtle, lineWidth: 1))
                            .pawInteractive(cornerRadius: 6, hoverOpacity: 0.10)
                        }
                        .buttonStyle(.plain)

                        if info.canTerminate {
                            Button {
                                let pids = info.members.map(\.pid)
                                if ProcessDetailInspector.terminate(pids: pids, force: false) {
                                    statusBanner = L("已发送退出信号", "Quit signal sent")
                                    Task {
                                        try? await Task.sleep(for: .milliseconds(600))
                                        await reloadAsync(scanAllSystemPids: false)
                                    }
                                }
                            } label: {
                                Text(L("退出", "Quit"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.accentAmber)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(theme.accentAmber.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.accentAmber.opacity(0.32), lineWidth: 1))
                                    .pawInteractive(cornerRadius: 6, hoverOpacity: 0.10)
                            }
                            .buttonStyle(.plain)

                            Button {
                                if confirmForceQuit {
                                    let pids = info.members.map(\.pid)
                                    if ProcessDetailInspector.terminate(pids: pids, force: true) {
                                        statusBanner = L("已强制结束进程", "Process force-quit")
                                        confirmForceQuit = false
                                        Task {
                                            try? await Task.sleep(for: .milliseconds(400))
                                            await reloadAsync(scanAllSystemPids: false)
                                        }
                                    }
                                } else {
                                    confirmForceQuit = true
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                                        confirmForceQuit = false
                                    }
                                }
                            } label: {
                                Text(confirmForceQuit ? L("确认强杀?", "Confirm?") : L("强杀", "Force"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(confirmForceQuit ? Color.white : theme.accentRed)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(confirmForceQuit ? theme.accentRed : theme.accentRed.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.accentRed.opacity(0.4), lineWidth: 1))
                                    .pawInteractive(cornerRadius: 6, hoverOpacity: 0.10)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let statusBanner {
                        Text(statusBanner)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(theme.accentGreen)
                            .padding(.top, 2)
                    }
                }
            }

            // Member Processes Breakdown
            TertiaryCard(
                title: info.members.count > 1
                    ? L("子进程与关联进程明细 (\(info.members.count))", "Member Processes (\(info.members.count))")
                    : L("进程实时明细", "Process Details"),
                trailingBadge: "CPU · RAM",
                theme: theme
            ) {
                if info.members.isEmpty {
                    Text(L("该进程已退出", "Process has exited"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                } else {
                    VStack(spacing: 5) {
                        ForEach(info.members.prefix(12)) { member in
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(member.name)
                                        .font(.system(size: 10.5, weight: member.isMainApp ? .semibold : .regular))
                                        .foregroundStyle(member.isMainApp ? theme.textPrimary : theme.textSecondary)
                                        .lineLimit(1)
                                    Text("PID \(member.pid) · \(member.threadCount)T · \(formatCPUTime(member.cpuTimeSeconds))")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(theme.textMuted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                VStack(alignment: .trailing, spacing: 1.5) {
                                    Text(String(format: "%.1f%%", member.cpuPercent))
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(member.cpuPercent >= 5.0 ? theme.accentBlue : theme.textSecondary)
                                        .monospacedDigit()
                                    Text(ByteFormatter.formatBytes(member.memoryBytes))
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                        .monospacedDigit()
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        if info.members.count > 12 {
                            Text(L("另有 \(info.members.count - 12) 个轻量辅助进程", "+ \(info.members.count - 12) more lightweight helper processes"))
                                .font(.system(size: 9.5))
                                .foregroundStyle(theme.textMuted)
                                .padding(.top, 2)
                        }
                    }
                }
            }
        }
        .task {
            var isFirstPass = true
            while !Task.isCancelled {
                await reloadAsync(scanAllSystemPids: isFirstPass)
                isFirstPass = false
                try? await Task.sleep(for: .seconds(3.0))
            }
        }
    }

    private func procKPI(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderDefault, lineWidth: 1))
    }
}
#endif
