#if os(macOS)
import SwiftUI
import AppKit
import PawStatCore
import PawStatPixelScene

/// Pure AppKit mouse-tracking surface sitting silently inside the physical MacBook notch
/// (or a thin top-center hover strip on non-notched displays).
/// Uses `NSTrackingArea` only — zero timers, zero polling, 0.00% idle CPU.
@MainActor
private final class NotchTriggerTrackingView: NSView {
    var onHoverChange: ((Bool) -> Void)?
    var onClick: (() -> Void)?
    private var trackingAreaRef: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChange?(false)
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        onClick?()
    }
}

/// Zero-permission, zero-idle-CPU Notch Hover Drawer Controller.
/// - Anchors an invisible `NSTrackingArea` panel inside the physical MacBook notch dead-zone
///   (using `NSScreen.auxiliaryTopLeftArea` / `auxiliaryTopRightArea`) so it NEVER intercepts menu bar items.
/// - On hover (with a 180ms intentional-dwell debounce) or click, drops down a sleek black-pill
///   pixel pet + live hardware + focus/music quick drawer directly from the notch.
/// - Completely tears down SwiftUI `NSHostingView` (`contentView = nil`) on collapse for 0 B hidden graphics RAM.
@MainActor
final class NotchHoverDrawerController {
    private var triggerPanels: [CGDirectDisplayID: NSPanel] = [:]
    private var drawerPanel: NSPanel?
    private var drawerHostingView: NSHostingView<NotchDrawerRootView>?
    private weak var boundController: AppController?

    private var isEnabled: Bool = false
    private var hoveredTriggerDisplayID: CGDirectDisplayID? = nil
    private var activeDrawerDisplayID: CGDirectDisplayID? = nil
    private var isHoveringDrawer: Bool = false
    private var isDrawerExpanded: Bool = false

    private var openDebounceTask: Task<Void, Never>?
    private var closeDebounceTask: Task<Void, Never>?

    private let drawerWidth: CGFloat = 520
    private let drawerBodyHeight: CGFloat = 82

    func sync(with controller: AppController) {
        boundController = controller
        let shouldEnable = controller.guardianConfig.notchDrawerEnabled
        if shouldEnable == isEnabled {
            if shouldEnable {
                repositionPanelsForCurrentScreen()
            }
            return
        }
        isEnabled = shouldEnable
        if shouldEnable {
            reconcileTriggerPanels()
        } else {
            closeCompletely()
        }
    }

    func repositionPanelsForCurrentScreen() {
        guard isEnabled else { return }
        reconcileTriggerPanels()
        if isDrawerExpanded, let drawer = drawerPanel {
            if let activeId = activeDrawerDisplayID, let screen = screen(for: activeId) {
                let expandedRect = computeDrawerRect(for: screen)
                drawer.setFrame(expandedRect, display: true)
            } else {
                collapseDrawerImmediate()
            }
        }
    }

    func closeCompletely() {
        openDebounceTask?.cancel()
        closeDebounceTask?.cancel()
        isEnabled = false
        hoveredTriggerDisplayID = nil
        activeDrawerDisplayID = nil
        isHoveringDrawer = false
        collapseDrawerImmediate()
        for (_, panel) in triggerPanels {
            panel.orderOut(nil)
            panel.contentView = nil
        }
        triggerPanels.removeAll()
    }

    // MARK: - Multi-Display Geometry

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return CGDirectDisplayID(num.uint32Value)
        }
        return 0
    }

    private func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { self.displayID(for: $0) == displayID }
    }

    private func notchClearanceTop(for screen: NSScreen) -> CGFloat {
        if screen.safeAreaInsets.top > 0 {
            return max(32, ceil(screen.safeAreaInsets.top))
        }
        return 26
    }

    private func notchDeadZoneWidth(for screen: NSScreen) -> CGFloat {
        if let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           screen.safeAreaInsets.top > 0,
           right.minX > left.maxX + 40 {
            return ceil(right.minX - left.maxX) + 12
        }
        return 0
    }

    private func computeTriggerRect(for screen: NSScreen) -> NSRect {
        let frame = screen.frame
        if let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           screen.safeAreaInsets.top > 0,
           right.minX > left.maxX + 40 {
            let notchW = right.minX - left.maxX
            let notchH = max(24, ceil(screen.safeAreaInsets.top))
            // Stay cleanly inside the black camera notch area so menu bar items left/right are untouched.
            return NSRect(
                x: round(left.maxX + 2),
                y: round(frame.maxY - notchH),
                width: round(max(110, notchW - 4)),
                height: notchH
            )
        }
        // External / non-notched display: thin 6pt top-center edge hover strip.
        let stripW: CGFloat = 180
        let stripH: CGFloat = 6
        return NSRect(
            x: round(frame.midX - stripW * 0.5),
            y: round(frame.maxY - stripH),
            width: stripW,
            height: stripH
        )
    }

    private func computeDrawerRect(for screen: NSScreen) -> NSRect {
        let frame = screen.frame
        let topClearance = notchClearanceTop(for: screen)
        let totalHeight = topClearance + drawerBodyHeight
        let x: CGFloat
        if let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX + 40 {
            let notchCenterX = (left.maxX + right.minX) * 0.5
            x = round(notchCenterX - drawerWidth * 0.5)
        } else {
            x = round(frame.midX - drawerWidth * 0.5)
        }
        let clampedX = max(frame.minX + 12, min(frame.maxX - drawerWidth - 12, x))
        return NSRect(
            x: clampedX,
            y: round(frame.maxY - totalHeight),
            width: drawerWidth,
            height: totalHeight
        )
    }

    // MARK: - Trigger Panels (One Lightweight Tracking Panel per Connected Display)

    private func reconcileTriggerPanels() {
        var liveIDs: Set<CGDirectDisplayID> = []
        for screen in NSScreen.screens {
            let did = displayID(for: screen)
            guard did != 0 else { continue }
            liveIDs.insert(did)
            let trigRect = computeTriggerRect(for: screen)
            if let existing = triggerPanels[did] {
                if existing.frame != trigRect {
                    existing.setFrame(trigRect, display: false)
                }
                existing.orderFrontRegardless()
            } else {
                triggerPanels[did] = makeTriggerPanel(rect: trigRect, displayID: did)
            }
        }
        // Clean up trigger panels for disconnected displays
        for (did, panel) in triggerPanels where !liveIDs.contains(did) {
            panel.orderOut(nil)
            panel.contentView = nil
            triggerPanels.removeValue(forKey: did)
            if hoveredTriggerDisplayID == did {
                hoveredTriggerDisplayID = nil
            }
        }
    }

    private func makeTriggerPanel(rect trigRect: NSRect, displayID: CGDirectDisplayID) -> NSPanel {
        let panel = FloatingHoverNSPanel(
            contentRect: trigRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

        let trackingView = NotchTriggerTrackingView(frame: NSRect(origin: .zero, size: trigRect.size))
        trackingView.autoresizingMask = [.width, .height]
        trackingView.onHoverChange = { [weak self] hovering in
            self?.handleTriggerHover(hovering, displayID: displayID)
        }
        trackingView.onClick = { [weak self] in
            guard let self else { return }
            if self.isDrawerExpanded && self.activeDrawerDisplayID == displayID {
                self.collapseDrawerAnimated()
            } else if let targetScreen = self.screen(for: displayID) {
                self.expandDrawer(on: targetScreen, displayID: displayID)
            }
        }

        panel.contentView = trackingView
        panel.orderFrontRegardless()
        return panel
    }

    // MARK: - Hover State Machine

    private func handleTriggerHover(_ hovering: Bool, displayID: CGDirectDisplayID) {
        if hovering {
            hoveredTriggerDisplayID = displayID
            closeDebounceTask?.cancel()
            if isDrawerExpanded && activeDrawerDisplayID == displayID {
                return
            }
            openDebounceTask?.cancel()
            openDebounceTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self,
                          self.isEnabled,
                          self.hoveredTriggerDisplayID == displayID,
                          let targetScreen = self.screen(for: displayID) else { return }
                    self.expandDrawer(on: targetScreen, displayID: displayID)
                }
            }
        } else {
            if hoveredTriggerDisplayID == displayID {
                hoveredTriggerDisplayID = nil
            }
            openDebounceTask?.cancel()
            scheduleCollapseIfNeeded()
        }
    }

    private func handleDrawerHover(_ hovering: Bool) {
        isHoveringDrawer = hovering
        if hovering {
            closeDebounceTask?.cancel()
        } else {
            scheduleCollapseIfNeeded()
        }
    }

    private func scheduleCollapseIfNeeded() {
        closeDebounceTask?.cancel()
        guard isDrawerExpanded else { return }
        closeDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                if NSEvent.pressedMouseButtons != 0 {
                    self.scheduleCollapseIfNeeded()
                    return
                }
                if self.hoveredTriggerDisplayID == nil && !self.isHoveringDrawer {
                    self.collapseDrawerAnimated()
                }
            }
        }
    }

    // MARK: - Drawer Lifecycle

    private func expandDrawer(on screen: NSScreen, displayID: CGDirectDisplayID) {
        guard isEnabled, let controller = boundController else { return }
        closeDebounceTask?.cancel()
        openDebounceTask?.cancel()

        let finalRect = computeDrawerRect(for: screen)
        let topClearance = notchClearanceTop(for: screen)
        let notchGapW = notchDeadZoneWidth(for: screen)
        let panel = ensureDrawerPanel(frame: finalRect)
        activeDrawerDisplayID = displayID

        let rootView = NotchDrawerRootView(
            controller: controller,
            topClearance: topClearance,
            notchGapWidth: notchGapW,
            onHoverChange: { [weak self] hovering in
                self?.handleDrawerHover(hovering)
            },
            onRequestClose: { [weak self] in
                self?.collapseDrawerAnimated()
            }
        )

        let container = NSView(frame: NSRect(origin: .zero, size: finalRect.size))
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
        drawerHostingView = hosting

        let startRect = NSRect(
            x: finalRect.minX,
            y: finalRect.minY + 14,
            width: finalRect.width,
            height: finalRect.height
        )
        panel.setFrame(startRect, display: false)
        panel.alphaValue = 0.0
        panel.orderFrontRegardless()

        isDrawerExpanded = true
        controller.setNotchDrawerVisible(true)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.20
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(finalRect, display: true)
            panel.animator().alphaValue = 1.0
        }
    }

    private func collapseDrawerAnimated() {
        guard isDrawerExpanded, let panel = drawerPanel else {
            collapseDrawerImmediate()
            return
        }
        isDrawerExpanded = false
        let endRect = NSRect(
            x: panel.frame.minX,
            y: panel.frame.minY + 12,
            width: panel.frame.width,
            height: panel.frame.height
        )
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(endRect, display: true)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, !self.isDrawerExpanded else { return }
                self.collapseDrawerImmediate()
            }
        })
    }

    private func collapseDrawerImmediate() {
        isDrawerExpanded = false
        activeDrawerDisplayID = nil
        drawerPanel?.orderOut(nil)
        drawerPanel?.contentView = nil
        drawerHostingView = nil
        boundController?.setNotchDrawerVisible(false)
    }

    private func ensureDrawerPanel(frame: NSRect) -> NSPanel {
        if let existing = drawerPanel { return existing }
        let p = FloatingHoverNSPanel(
            contentRect: frame,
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
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        p.appearance = NSAppearance(named: .darkAqua)
        drawerPanel = p
        return p
    }
}

// MARK: - Notch Drawer SwiftUI View (Sleek Dynamic Notch-Ears + Equal-Height Telemetry Bar)

private struct NotchDrawerRootView: View {
    @ObservedObject var controller: AppController
    let topClearance: CGFloat
    let notchGapWidth: CGFloat
    let onHoverChange: (Bool) -> Void
    let onRequestClose: () -> Void

    @State private var petBounce: Bool = false

    private var snap: PawStatSnapshot { controller.snapshot }

    private var memUsedGB: Double { Double(snap.memory.usedBytes) / 1_073_741_824.0 }
    private var memTotalGB: Double { max(1.0, Double(snap.memory.totalBytes) / 1_073_741_824.0) }
    private var memPct: Int { Int(round((memUsedGB / memTotalGB) * 100.0)) }

    private var memValueColor: Color {
        switch snap.memory.pressure {
        case .normal: return Color(hex: 0xF4F4F5)
        case .warn: return Color(hex: 0xFBBF24)
        case .critical: return Color(hex: 0xF87171)
        }
    }

    private var tempValueColor: Color {
        if snap.thermal.socCelsius >= 84 { return Color(hex: 0xF87171) }
        if snap.thermal.socCelsius >= 75 { return Color(hex: 0xFBBF24) }
        return Color(hex: 0xF4F4F5)
    }

    var body: some View {
        let _ = controller.appLanguage

        VStack(spacing: 0) {
            // Top Notch-Ears Header Bar (flanks the physical camera notch on notched displays)
            HStack(spacing: 0) {
                // Left ear: Pet identity + understated level tag
                HStack(spacing: 6) {
                    Text(controller.genome.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF4F4F5))
                        .lineLimit(1)
                    Text("Lv.\(controller.petLife.level)")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Spacer(minLength: 4)
                }
                .padding(.leading, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if notchGapWidth > 0 {
                    Spacer().frame(width: notchGapWidth)
                }

                // Right ear: Activity status + subtle Open Dashboard button
                HStack(spacing: 8) {
                    Spacer(minLength: 4)
                    Text(snap.petActivityState.displayName)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.50))
                        .lineLimit(1)
                    Button {
                        onRequestClose()
                        controller.openMainControlWindow()
                    } label: {
                        HStack(spacing: 3) {
                            Text(L("主面板", "Open"))
                                .font(.system(size: 10, weight: .medium))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundStyle(Color.white.opacity(0.82))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.09))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.trailing, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: topClearance)

            // Main Content Row: Strictly Equal-Height (58pt) Horizontal Strip
            HStack(spacing: 10) {
                // 1. Tap-to-Headpat Pixel Pet Avatar (58×58)
                Button {
                    controller.handlePetPetted()
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) {
                        petBounce = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                        withAnimation(.easeOut(duration: 0.18)) { petBounce = false }
                    }
                } label: {
                    ZStack {
                        if let petImg = controller.menuBarPetImage {
                            Image(nsImage: petImg)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 58, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .stroke(Color.white.opacity(petBounce ? 0.34 : 0.12), lineWidth: 1)
                                )
                                .scaleEffect(petBounce ? 1.07 : 1.0)
                        }
                        if petBounce {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: 0xF43F5E))
                                .offset(x: 18, y: -20)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(width: 58, height: 58)
                }
                .buttonStyle(.plain)
                .help(L("点击摸头互动", "Tap to headpat"))

                // 2. Unified 4-Column Matte Monochrome Hardware Strip (58pt height)
                HStack(spacing: 0) {
                    metricColumn(
                        title: "CPU",
                        value: String(format: "%.0f%%", snap.cpu.totalPercent),
                        sub: snap.cpu.tierSummaries.prefix(2).map { String(format: "%@%.0f", $0.tier.shortPrefix, $0.percent) }.joined(separator: "·"),
                        valueColor: snap.cpu.totalPercent >= 88 ? Color(hex: 0xFBBF24) : Color(hex: 0xF4F4F5)
                    )
                    hairlineDivider
                    metricColumn(
                        title: "MEM",
                        value: "\(memPct)%",
                        sub: String(format: "%.0f/%.0fG", memUsedGB, memTotalGB),
                        valueColor: memValueColor
                    )
                    hairlineDivider
                    metricColumn(
                        title: "TEMP",
                        value: String(format: "%.0f°", snap.thermal.socCelsius),
                        sub: String(format: "%.1fW", snap.power.totalWatts),
                        valueColor: tempValueColor
                    )
                    hairlineDivider
                    metricColumn(
                        title: "NET",
                        value: "↓" + compactRate(snap.network.rxBytesPerSec),
                        sub: "↑" + compactRate(snap.network.txBytesPerSec),
                        valueColor: Color(hex: 0xF4F4F5)
                    )
                }
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )

                // 3. Single Matte Context Action Card (58pt height, Music OR Focus)
                quickContextCard
                    .frame(width: 102, height: 58)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 22,
                bottomTrailingRadius: 22,
                topTrailingRadius: 0,
                style: .continuous
            )
            .fill(Color(hex: 0x070709).opacity(0.98))
        )
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 22,
                bottomTrailingRadius: 22,
                topTrailingRadius: 0,
                style: .continuous
            )
            .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                onHoverChange(hovering)
            }
        )
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(width: 1, height: 32)
    }

    @ViewBuilder
    private var quickContextCard: some View {
        if let musicApp = controller.activeMusicAppName, !musicApp.isEmpty {
            Button {
                controller.handleRoomPropInteraction(.vinylPlayer)
            } label: {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "music.note")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.82))
                        Text(musicApp)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xF4F4F5))
                            .lineLimit(1)
                    }
                    Text(L("播放 / 暂停", "Play / Pause"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.white.opacity(0.11), lineWidth: 1))
            }
            .buttonStyle(.plain)
        } else {
            let focusing = controller.pomodoro.isFocusingActive || controller.isPetBreakSleeping
            Button {
                controller.togglePomodoroPause()
            } label: {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: focusing ? "pause.fill" : "timer")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(focusing ? Color(hex: 0xFBBF24) : Color.white.opacity(0.76))
                        Text(focusing ? controller.pomodoro.formattedRemaining : L("番茄专注", "Focus"))
                            .font(.system(size: 11, weight: .semibold, design: focusing ? .monospaced : .default))
                            .foregroundStyle(Color(hex: 0xF4F4F5))
                            .lineLimit(1)
                    }
                    Text(focusing ? L("点击暂停", "Tap Pause") : "\(controller.pomodoro.focusMinutes)m")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(focusing ? Color(hex: 0xF59E0B).opacity(0.12) : Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(focusing ? Color(hex: 0xF59E0B).opacity(0.28) : Color.white.opacity(0.10), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func metricColumn(title: String, value: String, sub: String, valueColor: Color) -> some View {
        VStack(alignment: .center, spacing: 2.5) {
            Text(title)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(0.5)
                .foregroundStyle(Color.white.opacity(0.40))
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(valueColor)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(sub)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.42))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func compactRate(_ bps: UInt64) -> String {
        if bps >= 1_048_576 {
            return String(format: "%.1fM", Double(bps) / 1_048_576.0)
        }
        if bps >= 1024 {
            return "\(bps / 1024)K"
        }
        return "\(bps)B"
    }
}
#endif
