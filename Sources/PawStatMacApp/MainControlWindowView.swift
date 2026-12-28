#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PawStatCore
import PawStatPixelScene

enum MainWindowTab: String, CaseIterable, Identifiable {
    case room = "room"
    case hardware = "hardware"
    case petStudio = "petStudio"
    case career = "career"
    case guardian = "guardian"
    case settings = "settings"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .room: return L("温馨小屋", "Cozy Room")
        case .hardware: return L("硬件详情", "Hardware")
        case .petStudio: return L("宠物工坊", "Pet Workshop")
        case .career: return L("宠物生涯", "Pet Career")
        case .guardian: return L("守护专注", "Guardian & Focus")
        case .settings: return L("设置", "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .room: return "house"
        case .hardware: return "waveform.path.ecg"
        case .petStudio: return "pawprint"
        case .career: return "rosette"
        case .guardian: return "shield.lefthalf.filled"
        case .settings: return "slider.horizontal.3"
        }
    }

    var pixelIconId: String {
        switch self {
        case .room: return "room"
        case .hardware: return "hardware"
        case .petStudio: return "petStudio"
        case .career: return "career"
        case .guardian: return "guardian"
        case .settings: return "settings"
        }
    }
}

private enum PresetSpeciesFilter: String, CaseIterable, Identifiable {
    case all = "all"
    case cat = "cat"
    case dog = "dog"
    case special = "special"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L("全部", "All")
        case .cat: return L("猫系", "Cats")
        case .dog: return L("犬系", "Dogs")
        case .special: return L("彩蛋", "Special")
        }
    }

    func matches(_ preset: PetGenome) -> Bool {
        switch self {
        case .all: return true
        case .cat: return preset.species == .cat
        case .dog: return preset.species == .dog
        case .special: return preset.species == .redPanda || preset.species == .capybara
        }
    }
}

extension Notification.Name {
    static let pawStatMainWindowVisibilityForced = Notification.Name("app.pawstat.mainWindowVisibilityForced")
}

/// Clean multi-row wrapping layout so menu bar order chips never clip horizontally.
private struct PawFlowLayout: Layout {
    var spacing: CGFloat = 6
    var rowSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        var usedW: CGFloat = 0

        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW {
                x = 0
                y += rowH + rowSpacing
                rowH = 0
            }
            usedW = max(usedW, x + sz.width)
            rowH = max(rowH, sz.height)
            x += sz.width + spacing
        }
        return CGSize(width: proposal.width ?? usedW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0

        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX {
                x = bounds.minX
                y += rowH + rowSpacing
                rowH = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            rowH = max(rowH, sz.height)
            x += sz.width + spacing
        }
    }
}

/// Lightweight non-subscribing outer shell for the Native macOS Control Panel Window.
/// Holds NO `@ObservedObject` subscription so closing, minimizing, hiding, or 100% occluding
/// the main window cleanly unmounts `MainControlWindowActiveContent`, tearing down all charts,
/// `RenderBox` backing layers, and telemetry view updates (0.00% CPU, 0 B hidden graphics RAM).
struct MainControlWindowView: View {
    let controller: AppController
    let forceVisible: Bool
    @Environment(\.openWindow) private var openWindow

    @State private var isWindowVisible: Bool = true
    @State private var selectedTab: MainWindowTab
    @State private var careerSubTab: CareerSubTab = .shopAndTheme
    @State private var purePetMode: Bool = false
    @State private var presetSpeciesFilter: PresetSpeciesFilter = .all
    @State private var selectedSensorFilter: SensorCategoryFilter = .all
    @State private var processSearchText: String = ""

    init(controller: AppController, initialTab: MainWindowTab = .room, forceVisible: Bool = false) {
        self.controller = controller
        self.forceVisible = forceVisible
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        Group {
            if forceVisible || isWindowVisible {
                MainControlWindowActiveContent(
                    controller: controller,
                    selectedTab: $selectedTab,
                    careerSubTab: $careerSubTab,
                    purePetMode: $purePetMode,
                    presetSpeciesFilter: $presetSpeciesFilter,
                    selectedSensorFilter: $selectedSensorFilter,
                    processSearchText: $processSearchText
                )
            } else {
                Color(hex: 0x0D0E11)
                    .frame(minWidth: 960, minHeight: 640)
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .background(
            MainWindowVisibilityObserver { visible in
                guard !forceVisible else { return }
                if isWindowVisible != visible {
                    isWindowVisible = visible
                }
                controller.setMainWindowVisible(visible)
            }
            .allowsHitTesting(false)
        )
        .onAppear {
            isWindowVisible = true
            controller.setMainWindowSelectedTab(selectedTab)
            controller.setMainWindowVisible(true)
            controller.openMainWindowHandler = {
                openWindow(id: "main-panel")
            }
        }
        .onChange(of: selectedTab) { _, nextTab in
            controller.setMainWindowSelectedTab(nextTab)
        }
        .onDisappear {
            isWindowVisible = false
            controller.setMainWindowVisible(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: .pawStatMainWindowVisibilityForced)) { note in
            guard !forceVisible, let visible = note.object as? Bool else { return }
            if isWindowVisible != visible {
                isWindowVisible = visible
            }
            controller.setMainWindowVisible(visible)
        }
    }
}

/// Complete Native macOS Control Panel Window Active Content (mounted strictly while visible).
/// Main page (`温馨小屋`) reproduces the hero full-bleed cozy 2.5D Pixel Room with interactive props, pet life capsule & HUD.
private struct MainControlWindowActiveContent: View {
    @ObservedObject var controller: AppController
    @Environment(\.colorScheme) private var systemScheme
    @Binding var selectedTab: MainWindowTab
    @Binding var careerSubTab: CareerSubTab
    @Binding var purePetMode: Bool
    @Binding var presetSpeciesFilter: PresetSpeciesFilter
    @Binding var selectedSensorFilter: SensorCategoryFilter
    @Binding var processSearchText: String

    @State private var copiedJSON: Bool = false
    @State private var showWeeklyReportSheet: Bool = false
    @State private var showMonthlyReportSheet: Bool = false
    @State private var showQuickFocusSheet: Bool = false
    @State private var draggingPopoverMod: PopoverModuleKind? = nil
    @State private var draggingMenuBarItem: MenuBarItemKind? = nil
    @State private var pendingTerminateProcess: ProcessDisplayRow? = nil

    private var theme: PawTheme {
        controller.resolvedTheme(systemScheme: systemScheme)
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(spacing: 0) {
            // Top Warm Walnut & Parchment Pixel-Game Navigation Bar
            pixelTopNavigationBar

            // Active Page Body (keep heroPixelRoomPage permanently mounted while window is open so switching tabs NEVER resets pet state!)
            ZStack {
                heroPixelRoomPage
                    .opacity(selectedTab == .room ? 1 : 0)
                    .allowsHitTesting(selectedTab == .room)
                    .accessibilityHidden(selectedTab != .room)

                if selectedTab != .room {
                    Group {
                        switch selectedTab {
                        case .room:
                            EmptyView()
                        case .hardware:
                            hardwareDetailsPage
                        case .petStudio:
                            petStudioPage
                        case .career:
                            PetCareerHubView(
                                controller: controller,
                                theme: theme,
                                selectedSubTab: $careerSubTab,
                                showWeeklyReportSheet: $showWeeklyReportSheet,
                                showMonthlyReportSheet: $showMonthlyReportSheet
                            )
                        case .guardian:
                            GuardianFocusView(controller: controller, theme: theme)
                        case .settings:
                            settingsHubPage
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.popoverBg)
                    .transaction { $0.animation = nil }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.popoverBg)
            .transaction { $0.animation = nil }
        }
        .frame(minWidth: 960, minHeight: 640)
        .background(theme.popoverBg)
        .preferredColorScheme(controller.effectiveColorScheme)
        .sheet(isPresented: $showWeeklyReportSheet) {
            WeeklyDutyReportSheet(controller: controller, theme: theme)
        }
        .sheet(isPresented: $showMonthlyReportSheet) {
            MonthlyBattleReportSheet(controller: controller, theme: theme)
        }
        .sheet(isPresented: $showQuickFocusSheet) {
            FocusQuickStartSheet(controller: controller, theme: theme) {
                selectedTab = .guardian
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
                "将向「\(target.label)」(PID \(target.pid)) 发送温和退出请求（SIGTERM），未保存的工作可能会提示保存。",
                "Send a gentle quit signal (SIGTERM) to \"\(target.label)\" (PID \(target.pid)). Apps may prompt to save unsaved work."
            ))
        }
    }

    // MARK: - PAGE 1: FULL-BLEED HERO COZY PIXEL ROOM (Fills entire app window edge-to-edge)

    private var heroPixelRoomPage: some View {
        ZStack {
            heroRoomCanvas

            if selectedTab == .room, let toast = controller.roomInteractionToast {
                VStack {
                    Text(toast)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xFEF9EF))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0x0F1013).opacity(0.86))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0xF59E0B).opacity(0.45), lineWidth: 1))
                        .padding(.top, 54)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if selectedTab == .room && !purePetMode {
                VStack {
                    heroRoomTopBar
                    Spacer()
                    heroRoomBottomDock
                }
            } else if selectedTab == .room {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            purePetMode = false
                        } label: {
                            Text(L("退出纯净视图", "Exit Zen View"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color(hex: 0x0F1013).opacity(0.78))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .pawInteractive(cornerRadius: 8, hoverOpacity: 0.14)
                        }
                        .buttonStyle(.plain)
                        .padding(16)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var heroRoomCanvas: some View {
        let snap = controller.snapshot
        let room = controller.petLife.room
        return CyberRoomSpriteView(
            snapshot: snap,
            genome: controller.genome,
            roomState: room,
            pinnedBadgeIds: controller.petLife.pinnedBadgeIds,
            nightMode: controller.nightMode,
            ecoFps: controller.ecoFps,
            burnInShift: controller.burnInShift,
            randomActionNonce: controller.randomActionNonce,
            coffeeActionNonce: controller.coffeeActionNonce,
            ballActionNonce: controller.ballActionNonce,
            randomEventActionNonce: controller.randomEventActionNonce,
            fillContainer: true,
            forceHeadphones: controller.shouldPetWearHeadphones,
            forceSleep: controller.isPetBreakSleeping,
            isVisible: selectedTab == .room,
            onNarrativeChanged: { narrative in
                Task { @MainActor in
                    controller.currentNarrative = narrative
                }
            },
            onPropInteracted: { prop in
                Task { @MainActor in
                    controller.handleRoomPropInteraction(prop)
                    if prop == .badgeWall {
                        careerSubTab = .badgeWall
                        selectedTab = .career
                    }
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
            },
            onRandomEventInteracted: { kind in
                Task { @MainActor in
                    controller.handleRandomEventInteraction(kind)
                }
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x0D0E11))
    }

    private var heroRoomTopBar: some View {
        let snap = controller.snapshot
        let life = controller.petLife
        let fpsLabel = (controller.ecoFps && snap.petActivityState == .idle)
            ? L("15fps 节能", "15fps Eco")
            : L("30fps 流畅", "30fps Smooth")

        return HStack(spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(snap.petActivityState == .overheatOrMemAlert ? theme.accentRed : Color(hex: 0x10B981))
                    .frame(width: 6, height: 6)
                Text("\(snap.hostName) · \(controller.refreshIntervalSeconds)s")
                Text("/").foregroundStyle(Color(hex: 0x52525B))
                Text(fpsLabel)
            }
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(Color(hex: 0xE4E4E7))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(hex: 0x0F1013).opacity(0.80))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))

            Spacer(minLength: 8)

            Button {
                selectedTab = .career
            } label: {
                HStack(spacing: 9) {
                    HStack(spacing: 5) {
                        Text("Lv.\(life.level)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x111214))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0xF59E0B))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        Text(life.careerTitle)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xF4F4F5))
                            .lineLimit(1)
                    }

                    Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 14)

                    roomLifeMicroStat(label: L("亲密", "Bond"), value: life.bond / 100.0, color: Color(hex: 0xF472B6))
                    roomLifeMicroStat(label: L("心情", "Mood"), value: life.mood / 100.0, color: Color(hex: 0x10B981))
                    roomLifeMicroStat(label: L("专注", "Focus"), value: life.focus / 100.0, color: Color(hex: 0x38BDF8))

                    Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 14)

                    HStack(spacing: 4) {
                        Image(systemName: "fish.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color(hex: 0xFBBF24))
                        Text("\(life.pawCoins)")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0xFDE68A))
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(Color(hex: 0x0F1013).opacity(0.82))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))
                .pawInteractive(cornerRadius: 8, hoverOpacity: 0.12)
            }
            .buttonStyle(.plain)

            floatingRoomButton(L("周报", "Report"), active: false) {
                showWeeklyReportSheet = true
            }

            floatingRoomButton(L("纯净", "Zen"), active: purePetMode) {
                purePetMode.toggle()
            }

            Button {
                selectedTab = .hardware
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 11))
                    Text(L("硬件详情", "Hardware"))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(Color(hex: 0xE4E4E7))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Color(hex: 0x0F1013).opacity(0.80))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))
                .pawInteractive(cornerRadius: 8, hoverOpacity: 0.14)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
    }

    private var heroRoomBottomDock: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                heroRoomThemeControls
                heroRoomWeatherControls
                heroRoomSkyControls
                Spacer(minLength: 4)
                heroRoomActionButtons
            }
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            heroRoomBottomHudRow
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(hex: 0x101115).opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .padding(16)
    }

    private var heroRoomThemeControls: some View {
        let life = controller.petLife
        let room = life.room
        let unlockedThemes = RoomTheme.allCases.filter {
            life.unlockedThemeRawValues.contains($0.rawValue) || $0.unlockCost == 0
        }
        return HStack(spacing: 2) {
            ForEach(unlockedThemes) { roomTheme in
                roomFloatingSegmentPill(roomTheme.displayName, active: room.theme == roomTheme) {
                    controller.selectOrPurchaseTheme(roomTheme)
                }
            }
            if unlockedThemes.count < RoomTheme.allCases.count {
                roomFloatingSegmentPill(L("+商店", "+Shop"), active: false) {
                    careerSubTab = .shopAndTheme
                    selectedTab = .career
                }
            }
        }
        .padding(2.5)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var heroRoomWeatherControls: some View {
        let currentWeather = controller.petLife.room.weather
        return HStack(spacing: 2) {
            ForEach(RoomWeather.allCases) { w in
                roomFloatingSegmentPill(weatherShortTitle(w), active: currentWeather == w) {
                    controller.setRoomWeather(w)
                }
            }
        }
        .padding(2.5)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var heroRoomSkyControls: some View {
        let currentSky = controller.petLife.room.skyMode
        return HStack(spacing: 2) {
            ForEach(RoomSkyMode.allCases) { sky in
                roomFloatingSegmentPill(skyShortTitle(sky), active: currentSky == sky) {
                    controller.setRoomSkyMode(sky)
                }
            }
        }
        .padding(2.5)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var heroRoomActionButtons: some View {
        let room = controller.petLife.room
        let drinkTitle = room.theme == .matchaTea ? L("泡抹茶", "Matcha") : L("泡咖啡", "Coffee")
        return HStack(spacing: 8) {
            floatingRoomActionPill(symbol: "cup.and.saucer.fill", title: drinkTitle, active: room.coffeeBrewingTicks > 0) {
                controller.triggerBrewCoffee()
            }
            floatingRoomActionPill(symbol: "soccerball", title: L("扔球", "Ball"), active: false) {
                controller.triggerKickBall()
            }
            floatingRoomActionPill(symbol: "wand.and.stars", title: L("奇遇", "Event"), active: false) {
                controller.triggerRandomEventSurprise()
            }
            floatingRoomActionPill(symbol: "sparkles", title: L("换动作", "Action"), active: false) {
                controller.randomActionNonce += 1
            }
        }
    }

    private var heroRoomBottomHudRow: some View {
        let snap = controller.snapshot
        let totalMem = max(1.0, Double(snap.memory.totalBytes))
        let totalMemGB = Int(round(totalMem / 1_073_741_824.0))
        let usedMemGB = Double(snap.memory.usedBytes) / 1_073_741_824.0
        let memRatio = Double(snap.memory.usedBytes) / totalMem

        return HStack(spacing: 14) {
            HStack(spacing: 8) {
                Text(String(format: "%.1f W", snap.power.totalWatts))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                Text(L("今日 \(controller.todayCostFormatted)", "Today \(controller.todayCostFormatted)"))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xA1A1AA))
            }

            HStack(spacing: 10) {
                hudMiniBar(label: "MEM", value: memRatio, color: Color(hex: 0x3B82F6), text: String(format: "%.1f/%dG", usedMemGB, totalMemGB))
                    .frame(width: 134)
                hudMiniBar(label: "C/G", value: snap.cpu.totalPercent / 100.0, color: Color(hex: 0x10B981), text: String(format: "%.0f%%·%.0f%%", snap.cpu.totalPercent, snap.gpu.utilizationPercent))
                    .frame(width: 126)
            }

            if snap.media.isPlaying {
                let mediaPrefix = snap.media.kind == .music ? L("播放", "Playing") : L("视频", "Video")
                hudPill("\(mediaPrefix) · \(snap.media.appName)")
            } else if let topAI = snap.activeAIApps.first {
                hudPill("\(topAI.displayName) · \(ByteFormatter.formatBytes(topAI.memoryBytes))")
            }

            Spacer(minLength: 4)

            heroRoomFocusQuickButton

            Text(String(format: "%.0f°C · %d RPM", snap.thermal.socCelsius, snap.thermal.fanRpm))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(hex: 0xD4D4D8))
                .lineLimit(1)
        }
    }

    private func weatherShortTitle(_ w: RoomWeather) -> String {
        switch w {
        case .clear: return L("晴", "Clear")
        case .rain: return L("雨", "Rain")
        case .snow: return L("雪", "Snow")
        }
    }

    private func skyShortTitle(_ sky: RoomSkyMode) -> String {
        switch sky {
        case .auto: return L("自动", "Auto")
        case .morning: return L("晨", "AM")
        case .afternoon: return L("午", "PM")
        case .sunset: return L("霞", "Dusk")
        case .night: return L("夜", "Night")
        }
    }

    private var heroRoomFocusQuickButton: some View {
        let iconKey: String = {
            if controller.pomodoro.isFocusingActive || controller.isPetBreakSleeping { return "pomodoro" }
            if controller.guardianConfig.ambientSound != .off { return "sound" }
            return "shield"
        }()
        let labelText: String = {
            if controller.isPetBreakSleeping {
                return L("小憩 💤 \(controller.pomodoro.formattedRemaining)", "Nap 💤 \(controller.pomodoro.formattedRemaining)")
            }
            if controller.pomodoro.isFocusingActive {
                return L("专注 \(controller.pomodoro.formattedRemaining)", "Focus \(controller.pomodoro.formattedRemaining)")
            }
            if controller.guardianConfig.ambientSound != .off {
                return controller.guardianConfig.ambientSound.displayName
            }
            return L("守护专注", "Focus")
        }()
        let fgColor: Color = {
            if controller.isPetBreakSleeping { return Color(hex: 0x86EFAC) }
            if controller.pomodoro.isFocusingActive { return Color(hex: 0xFCD34D) }
            return Color(hex: 0xE4E4E7)
        }()

        return Button {
            showQuickFocusSheet = true
        } label: {
            HStack(spacing: 5) {
                if let ico = ShopPixelAssetCache.guardianIconImage(for: iconKey) {
                    Image(nsImage: ico)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 13, height: 13)
                }
                Text(labelText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(fgColor)
                    .monospacedDigit()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .pawInteractive(cornerRadius: 6, hoverOpacity: 0.14)
        }
        .buttonStyle(.plain)
    }

    private func roomLifeMicroStat(label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color(hex: 0xA1A1AA))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.14))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(width: max(2, geo.size.width * min(1, max(0, value))))
                }
            }
            .frame(width: 34, height: 5)
        }
    }

    private func roomFloatingSegmentPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? Color(hex: 0x111214) : Color(hex: 0xD4D4D8))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4.5)
                .background(active ? Color(hex: 0xF4F4F5) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .pawInteractive(cornerRadius: 5, hoverOpacity: active ? 0.05 : 0.14)
        }
        .buttonStyle(.plain)
    }

    private func floatingRoomActionPill(symbol: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5))
                Text(title)
                    .font(.system(size: 11, weight: active ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(active ? Color(hex: 0x111214) : Color(hex: 0xF4F4F5))
            .padding(.horizontal, 9.5)
            .padding(.vertical, 5)
            .background(active ? Color(hex: 0xFDE68A) : Color.white.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(active ? Color(hex: 0xFDE68A) : Color.white.opacity(0.14), lineWidth: 1))
            .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.06 : 0.14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - PAGE 2: HARDWARE DETAILS (Full 7-Domain Hardware Dashboard)

    private var hardwareDetailsPage: some View {
        let snap = controller.snapshot
        let range = controller.selectedHistoryRange
        let timestamps = controller.historyTimestamps(for: range)
        let bucketCount = controller.historyBucketCount(for: range)
        let isLongRangeAccumulating = (range == .twentyFourHours || range == .sevenDays || range == .thirtyDays) && bucketCount < 6

        let totalMem = max(1.0, Double(snap.memory.totalBytes))
        let totalMemGB = Int(round(totalMem / 1_073_741_824.0))
        let usedMemGB = Double(snap.memory.usedBytes) / 1_073_741_824.0
        let currentMemPct = (Double(snap.memory.usedBytes) / totalMem) * 100.0

        let cpuSeries = controller.historySeries(for: range, metric: \.cpuPercent)
        let gpuSeries = controller.historySeries(for: range, metric: \.gpuPercent)
        let cpuStats = controller.historySummary(for: range, metric: \.cpuPercent)
        let gpuStats = controller.historySummary(for: range, metric: \.gpuPercent)

        let memSeries = controller.historySeries(for: range, metric: \.memoryPercent)
        let memStats = controller.historySummary(for: range, metric: \.memoryPercent)

        let tempSeries = controller.historySeries(for: range, metric: \.socCelsius)
        let wattSeries = controller.historySeries(for: range, metric: \.totalWatts)
        let tempStats = controller.historySummary(for: range, metric: \.socCelsius)
        let wattStats = controller.historySummary(for: range, metric: \.totalWatts)

        let rxSeries = controller.historySeries(for: range, metric: \.netRxKBps)
        let txSeries = controller.historySeries(for: range, metric: \.netTxKBps)
        let rxStats = controller.historySummary(for: range, metric: \.netRxKBps)
        let txStats = controller.historySummary(for: range, metric: \.netTxKBps)
        let netMaxKBps = max(32.0, max(rxStats.max, txStats.max) * 1.15)

        let cores = snap.cpu.perCorePercent.isEmpty ? Array(repeating: snap.cpu.totalPercent, count: 14) : snap.cpu.perCorePercent
        let coreTiers = snap.cpu.resolvedCoreTiers(forCoreCount: cores.count)
        let coreLabels = snap.cpu.resolvedCoreLabels(forCoreCount: cores.count)
        let tierSummaries = snap.cpu.tierSummaries
        let colCount: Int = {
            switch cores.count {
            case ...8: return max(4, cores.count)
            case 9...10: return 5
            case 11...12: return 6
            case 13...14: return 7
            case 15...16: return 8
            case 17...18: return 6
            default: return 8
            }
        }()
        let coreCols = Array(repeating: GridItem(.flexible(), spacing: 5), count: colCount)

        return ScrollView {
            VStack(spacing: 16) {
                // Top 30-Day Telemetry History Range Bar
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.accentBlue)
                        Text(L("历史趋势回溯", "Telemetry History"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text(L("本地 30 天持久化记录 · 当前区间 \(bucketCount) 个采样点", "30-day local history · \(bucketCount) samples in range"))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textMuted)
                            .lineLimit(1)
                        if isLongRangeAccumulating {
                            Text(L("· 持续后台记录中（已录 \(bucketCount) 桶）", "· Recording in background (\(bucketCount) buckets)"))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.accentAmber)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 3) {
                        ForEach(HistoryRange.allCases) { item in
                            let active = range == item
                            Button {
                                controller.selectedHistoryRange = item
                            } label: {
                                Text(item.displayLabel)
                                    .font(.system(size: 11.5, weight: active ? .semibold : .medium, design: .monospaced))
                                    .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5.5)
                                    .background(active ? theme.segActiveBg : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.04 : 0.09)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(theme.segmentedBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(theme.borderSubtle, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.borderDefault, lineWidth: 1))

                // Row 1: CPU & GPU (Dual History Chart + Logical Processor 7×2 Live Line Grid) & Memory (Strictly Equal Width & Height)
                HStack(alignment: .top, spacing: 16) {
                    sectionCard("CPU & GPU · \(snap.chipName)", trailing: String(format: "CPU %.1f%% · GPU %.1f%%", snap.cpu.totalPercent, snap.gpu.utilizationPercent), fillHeight: true) {
                        DualTelemetryLineChart(
                            primary: cpuSeries.isEmpty ? [snap.cpu.totalPercent] : cpuSeries,
                            secondary: gpuSeries.isEmpty ? [snap.gpu.utilizationPercent] : gpuSeries,
                            maxVal: 100,
                            primaryColor: theme.accentBlue,
                            secondaryColor: theme.accentGreen,
                            theme: theme,
                            height: 62,
                            timestamps: timestamps,
                            primaryLabel: "CPU",
                            secondaryLabel: "GPU",
                            unit: "%",
                            range: range
                        )

                        historyStatsFooter(
                            primaryLabel: "CPU",
                            primaryColor: theme.accentBlue,
                            primaryStats: L(
                                String(format: "均 %.1f%% / 峰 %.1f%%", cpuStats.avg, cpuStats.max),
                                String(format: "Avg %.1f%% / Peak %.1f%%", cpuStats.avg, cpuStats.max)
                            ),
                            secondaryLabel: "GPU",
                            secondaryColor: theme.accentGreen,
                            secondaryStats: L(
                                String(format: "均 %.1f%% / 峰 %.1f%%", gpuStats.avg, gpuStats.max),
                                String(format: "Avg %.1f%% / Peak %.1f%%", gpuStats.avg, gpuStats.max)
                            ),
                            bucketCount: cpuStats.count,
                            isLongRangeAccumulating: isLongRangeAccumulating
                        )

                        // Dynamic Per-Core Mini Line-Graph Grid (S / P / E Topology)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(L("全核实时曲线格 (\(cores.count)C)", "Per-Core Graphs (\(cores.count)C)"))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(theme.textMuted)
                                Spacer()
                                HStack(spacing: 10) {
                                    ForEach(Array(tierSummaries.enumerated()), id: \.offset) { _, item in
                                        let col: Color = switch item.tier {
                                        case .superCore: theme.accentAmber
                                        case .performance: theme.accentBlue
                                        case .efficiency: theme.accentGreen
                                        }
                                        memLegendDot(item.tier.shortLabel, color: col)
                                    }
                                }
                            }

                            LazyVGrid(columns: coreCols, spacing: 5) {
                                ForEach(Array(cores.enumerated()), id: \.offset) { idx, pct in
                                    let tier = idx < coreTiers.count ? coreTiers[idx] : .performance
                                    let coreLabel = idx < coreLabels.count ? coreLabels[idx] : "C\(idx)"
                                    let strokeColor: Color = switch tier {
                                    case .superCore: theme.accentAmber
                                    case .performance: theme.accentBlue
                                    case .efficiency: theme.accentGreen
                                    }
                                    CoreLineGraphTile(
                                        label: coreLabel,
                                        values: controller.coreHistorySeries(at: idx, fallback: pct),
                                        currentPercent: pct,
                                        strokeColor: strokeColor,
                                        theme: theme,
                                        height: cores.count > 16 ? 32 : 36,
                                        showPercent: true
                                    )
                                }
                            }
                        }
                        .padding(.top, 2)

                        let tierKvLabel = tierSummaries.map(\.tier.shortLabel).joined(separator: " / ")
                        let tierKvValue = tierSummaries.map { String(format: "%@ %.1f%%", $0.tier.shortPrefix, $0.percent) }.joined(separator: " · ")
                        kvLine(tierKvLabel, tierKvValue)
                        kvLine("User / System / Idle", String(format: "%.1f%% / %.1f%% / %.1f%%", snap.cpu.userPercent, snap.cpu.systemPercent, snap.cpu.idlePercent))
                        kvLine("Load Avg (1/5/15m)", String(format: "%.2f · %.2f · %.2f", snap.cpu.loadAverage1m, snap.cpu.loadAverage5m, snap.cpu.loadAverage15m))
                        kvLine(L("GPU 显存 / 功耗", "GPU VRAM / Power"), String(format: "%@ · %.1f W", ByteFormatter.formatBytes(snap.gpu.inUseMemoryBytes), snap.power.gpuWatts))
                    }

                    sectionCard(L("统一内存 (\(totalMemGB) GB)", "Unified Memory (\(totalMemGB) GB)"), trailing: String(format: "%.1f GB (%d%%)", usedMemGB, Int(round((usedMemGB / Double(max(1, totalMemGB))) * 100))), fillHeight: true) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(String(format: "%.1f", usedMemGB))
                                .font(.system(size: 24, weight: .semibold, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                                .monospacedDigit()
                            Text("/ \(totalMemGB) GB")
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.textMuted)
                            Spacer()
                            Text(snap.memory.pressure.rawValue.uppercased())
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(snap.memory.pressure == .critical ? theme.accentRed : theme.accentGreen)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background((snap.memory.pressure == .critical ? theme.accentRed : theme.accentGreen).opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .padding(.vertical, 2)

                        MemoryStackedBarView(
                            activeRatio: Double(snap.memory.activeBytes) / totalMem,
                            wiredRatio: Double(snap.memory.wiredBytes) / totalMem,
                            compressedRatio: Double(snap.memory.compressedBytes) / totalMem,
                            theme: theme
                        )

                        HStack(spacing: 12) {
                            memLegendDot(L("活跃", "Active"), color: theme.accentBlue)
                            memLegendDot(L("联动", "Wired"), color: theme.accentAmber)
                            memLegendDot(L("压缩", "Compressed"), color: theme.accentComp)
                            Spacer()
                            let freeBytes = snap.memory.totalBytes > snap.memory.usedBytes ? (snap.memory.totalBytes - snap.memory.usedBytes) : 0
                            Text(L("可用 \(ByteFormatter.formatBytes(freeBytes))", "Free \(ByteFormatter.formatBytes(freeBytes))"))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.textMuted)
                        }

                        DualTelemetryLineChart(
                            primary: memSeries.isEmpty ? [currentMemPct] : memSeries,
                            maxVal: 100,
                            primaryColor: theme.accentBlue,
                            theme: theme,
                            height: 54,
                            timestamps: timestamps,
                            primaryLabel: L("内存", "Mem"),
                            unit: "%",
                            range: range
                        )

                        historyStatsFooter(
                            primaryLabel: L("内存占用(\(range.displayLabel))", "Memory (\(range.displayLabel))"),
                            primaryColor: theme.accentBlue,
                            primaryStats: L(
                                String(format: "均值 %.1f%% · 峰值 %.1f%%", memStats.avg, memStats.max),
                                String(format: "Avg %.1f%% · Peak %.1f%%", memStats.avg, memStats.max)
                            ),
                            bucketCount: memStats.count,
                            isLongRangeAccumulating: isLongRangeAccumulating
                        )

                        kvLine(L("Active (活跃)", "Active"), ByteFormatter.formatBytes(snap.memory.activeBytes))
                        kvLine(L("Wired (联动)", "Wired"), ByteFormatter.formatBytes(snap.memory.wiredBytes))
                        kvLine(L("Compressed (压缩)", "Compressed"), ByteFormatter.formatBytes(snap.memory.compressedBytes))
                        kvLine(L("Swap 交换区", "Swap Used"), ByteFormatter.formatBytes(snap.memory.swapUsedBytes))
                        kvLine("Page-in / Page-out", "\(snap.memory.pageIns) / \(snap.memory.pageOuts)")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                // Row 2: Multi-Category Hardware Sensor Deck + Interactive Fan Speed & Custom Curve Card (Equal Width & Height)
                HStack(alignment: .top, spacing: 16) {
                    let filteredSensors = snap.sensors.filter { selectedSensorFilter.matches($0) }
                    sectionCard(L("多域硬件传感器", "Hardware Sensors"), trailing: String(format: "%.0f°C · %.1f W", snap.thermal.socCelsius, snap.power.totalWatts), fillHeight: true) {
                        DualTelemetryLineChart(
                            primary: tempSeries.isEmpty ? [snap.thermal.socCelsius] : tempSeries,
                            secondary: wattSeries.isEmpty ? [snap.power.totalWatts] : wattSeries,
                            maxVal: max(100.0, max(tempStats.max, wattStats.max) * 1.1),
                            primaryColor: theme.accentAmber,
                            secondaryColor: theme.accentBlue,
                            theme: theme,
                            height: 52,
                            timestamps: timestamps,
                            primaryLabel: L("温度", "Temp"),
                            secondaryLabel: L("功耗", "Power"),
                            unit: "°C",
                            secondaryUnit: "W",
                            range: range
                        )
                        historyStatsFooter(
                            primaryLabel: L("温度", "Temp"),
                            primaryColor: theme.accentAmber,
                            primaryStats: L(
                                String(format: "均 %.0f°C/峰 %.0f°C", tempStats.avg, tempStats.max),
                                String(format: "Avg %.0f°C / Peak %.0f°C", tempStats.avg, tempStats.max)
                            ),
                            secondaryLabel: L("功耗", "Power"),
                            secondaryColor: theme.accentBlue,
                            secondaryStats: L(
                                String(format: "均 %.1fW/峰 %.1fW", wattStats.avg, wattStats.max),
                                String(format: "Avg %.1fW / Peak %.1fW", wattStats.avg, wattStats.max)
                            ),
                            bucketCount: tempStats.count,
                            isLongRangeAccumulating: isLongRangeAccumulating
                        )

                        // Sensor Category Filter Pills
                        HStack(spacing: 4) {
                            ForEach(SensorCategoryFilter.allCases) { filter in
                                let active = selectedSensorFilter == filter
                                Button {
                                    selectedSensorFilter = filter
                                } label: {
                                    Text(filter.title)
                                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4.5)
                                        .background(active ? theme.segActiveBg : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.04 : 0.09)
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer(minLength: 4)
                            Text(L("\(filteredSensors.count) 项", "\(filteredSensors.count) items"))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(theme.textMuted)
                        }
                        .padding(3)
                        .background(theme.segmentedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))

                        // Sensor Rows with Monospaced Readout + Compact Pixel-LED Heat/Load Bar
                        VStack(spacing: 6) {
                            ForEach(filteredSensors) { sensor in
                                let (prog, col) = SensorReadingStyle.progressAndColor(sensor, theme: theme)
                                HStack(spacing: 8) {
                                    Text(sensor.label)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(theme.textSecondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 6)
                                    PixelSegmentBar(
                                        progress: prog,
                                        segments: 8,
                                        activeColor: col,
                                        trackColor: theme.controlBg,
                                        height: 5,
                                        spacing: 1.5
                                    )
                                    .frame(width: 68)
                                    Text(SensorReadingStyle.formattedValue(sensor))
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                        .monospacedDigit()
                                        .frame(width: 72, alignment: .trailing)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }

                        Divider().opacity(0.35)
                        kvLine(L("今日预估电费", "Est. Cost Today"), controller.todayCostFormatted, color: theme.accentAmber)
                    }

                    // Dedicated Interactive Fan Speed & Temperature-Curve Card
                    sectionCard(L("风扇速率与温控曲线", "Fans & Thermal Curve"), trailing: "\(controller.fanControlState.mode.displayName) · \(Int(round(controller.activeFanTargetPercent)))%", fillHeight: true) {
                        // Mode Switcher
                        HStack(spacing: 4) {
                            ForEach(FanControlMode.allCases) { mode in
                                let active = controller.fanControlState.mode == mode
                                Button {
                                    controller.fanControlState.mode = mode
                                } label: {
                                    Text(mode.displayName)
                                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5.5)
                                        .background(active ? theme.segActiveBg : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.04 : 0.09)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(theme.segmentedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))

                        // Per-Fan Live Readout Rows
                        if snap.fans.isEmpty {
                            HStack {
                                Text(L("当前设备无内置风扇（被动静音散热）", "No built-in fan detected (passive cooling)"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(theme.textMuted)
                                Spacer()
                                Text("0 RPM")
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        } else {
                            VStack(spacing: 8) {
                                ForEach(snap.fans) { fan in
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 6) {
                                            Text(fan.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(theme.textPrimary)
                                            Text("\(fan.minRpm)–\(fan.maxRpm) RPM")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(theme.textMuted)
                                            Spacer()
                                            Text("\(fan.currentRpm) RPM")
                                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(theme.accentGreen)
                                                .monospacedDigit()
                                            if let target = fan.targetRpm, controller.fanControlState.mode != .auto {
                                                Text(L("→ 目标 \(target)", "→ Target \(target)"))
                                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                    .foregroundStyle(theme.accentBlue)
                                                    .monospacedDigit()
                                            }
                                        }
                                        PixelSegmentBar(
                                            progress: fan.speedPercent / 100.0,
                                            segments: 20,
                                            activeColor: controller.fanControlState.mode == .auto ? theme.accentGreen : theme.accentBlue,
                                            trackColor: theme.controlBg,
                                            height: 6,
                                            spacing: 2
                                        )
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(theme.rowBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))
                                }
                            }
                        }

                        // Mode-Specific Interactive Controls
                        switch controller.fanControlState.mode {
                        case .auto:
                            VStack(alignment: .leading, spacing: 8) {
                                FanCurveInteractiveCanvas(
                                    points: controller.fanControlState.curvePoints,
                                    currentTempCelsius: snap.thermal.socCelsius,
                                    evaluatedSpeedPercent: controller.fanEngine.evaluateCurvePercent(
                                        tempCelsius: snap.thermal.socCelsius,
                                        points: controller.fanControlState.curvePoints
                                    ),
                                    theme: theme,
                                    height: 112,
                                    interactive: false
                                )
                                Text(L(
                                    "当前由 macOS SMC 自动调度散热风扇；切换「手动定速」或「温控曲线」即可实时自定义目标转速。",
                                    "Fans are managed automatically by macOS SMC. Switch to Manual or Custom Curve to set target speeds."
                                ))
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.textMuted)
                            }

                        case .manual:
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(L("手动定速目标", "Manual Target"))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(theme.textSecondary)
                                    Spacer()
                                    Text(String(format: "%.0f%%", controller.fanControlState.manualPercent))
                                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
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
                                .tint(theme.accentBlue)

                                HStack(spacing: 8) {
                                    fanManualPresetPill(L("静音 25%", "Quiet 25%"), pct: 25)
                                    fanManualPresetPill(L("均衡 55%", "Balanced 55%"), pct: 55)
                                    fanManualPresetPill(L("满速 100%", "Max 100%"), pct: 100)
                                }
                            }
                            .padding(10)
                            .background(theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))

                        case .curve:
                            VStack(alignment: .leading, spacing: 8) {
                                // Curve Preset Pills
                                HStack(spacing: 6) {
                                    Text(L("曲线预设", "Presets"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(theme.textMuted)
                                    Spacer()
                                    ForEach(FanCurvePreset.allPresets) { preset in
                                        let matches = controller.fanControlState.curvePoints == preset.points
                                        Button {
                                            controller.applyFanCurvePreset(preset)
                                        } label: {
                                            Text(preset.name)
                                                .font(.system(size: 11, weight: matches ? .semibold : .medium))
                                                .foregroundStyle(matches ? theme.pillActiveText : theme.textSecondary)
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 4)
                                                .background(matches ? theme.pillActiveBg : theme.rowBg)
                                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(matches ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1))
                                                .pawInteractive(cornerRadius: 6, hoverOpacity: matches ? 0.05 : 0.10)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                // Interactive Draggable 4-Point Curve Canvas
                                FanCurveInteractiveCanvas(
                                    points: controller.fanControlState.curvePoints,
                                    currentTempCelsius: snap.thermal.socCelsius,
                                    evaluatedSpeedPercent: controller.fanEngine.evaluateCurvePercent(
                                        tempCelsius: snap.thermal.socCelsius,
                                        points: controller.fanControlState.curvePoints
                                    ),
                                    theme: theme,
                                    height: 152,
                                    interactive: true,
                                    onUpdatePoint: { id, temp, pct in
                                        controller.updateFanCurvePoint(id: id, tempCelsius: temp, speedPercent: pct)
                                    }
                                )

                                // Compact 4-Point Readout Strip
                                let sortedPts = controller.fanControlState.curvePoints.sorted { $0.tempCelsius < $1.tempCelsius }
                                HStack(spacing: 6) {
                                    ForEach(sortedPts) { pt in
                                        Text(String(format: "%.0f°→%.0f%%", pt.tempCelsius, pt.speedPercent))
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(theme.textPrimary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 4)
                                            .background(theme.rowBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.borderSubtle, lineWidth: 1))
                                    }
                                }
                            }
                        }

                        // Optional Fan Helper Onboarding / Live SMC Status Footer
                        if controller.isFanHelperReady {
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(controller.fanControlState.mode == .auto ? theme.accentGreen : theme.accentBlue)
                                    .frame(width: 6, height: 6)
                                Text(controller.fanStatusMessage)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(theme.textMuted)
                                    .lineLimit(1)
                                Spacer()
                                Text(String(format: "SoC %.1f°C", snap.thermal.socCelsius))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(theme.textSecondary)
                                let uninstalling = controller.fanHelperStatus == .uninstalling
                                Button {
                                    controller.uninstallFanHelper()
                                } label: {
                                    Text(uninstalling ? L("卸载中...", "Removing...") : L("卸载 Helper", "Uninstall Helper"))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(theme.textMuted)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(theme.rowBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(theme.borderSubtle, lineWidth: 1))
                                        .pawInteractive(cornerRadius: 5, hoverOpacity: 0.10)
                                }
                                .buttonStyle(.plain)
                                .disabled(uninstalling)
                            }
                        } else {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("需要安装 PawStat Fan Helper 以实时调节风扇转速", "Install PawStat Fan Helper to Control Fan Speed"))
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(theme.textPrimary)
                                    Text(controller.fanHelperNotice ?? L(
                                        "可选组件，不影响其他监控；仅用于写入 AppleSMC，退出 30 秒自动恢复系统温控",
                                        "Optional — only writes AppleSMC speeds and auto-restores system control 30s after quit"
                                    ))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(controller.fanHelperNotice != nil ? theme.accentAmber : theme.textMuted)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: 6)
                                let busy = controller.fanHelperStatus == .installing
                                windowPill(busy ? L("安装中...", "Installing...") : L("安装 Helper", "Install Helper"), active: true) {
                                    if !busy {
                                        controller.installFanHelper()
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(theme.rowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(theme.borderDefault, lineWidth: 1)
                            )
                        }
                    }
                    .onAppear {
                        controller.refreshFanHelperStatus()
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                // Row 3: Battery & Bluetooth Power + Network & Disks (Strictly Equal Width & Height)
                HStack(alignment: .top, spacing: 16) {
                    sectionCard(L("电池与外设电源", "Battery & Peripherals"), trailing: snap.battery.map { "\($0.chargePercent)%" } ?? L("AC 供电", "AC Power"), fillHeight: true) {
                        if let bat = snap.battery {
                            let batSeries = controller.historySeries(for: range, metric: \.batteryPercent)
                            let batStats = controller.historySummary(for: range, metric: \.batteryPercent)
                            DualTelemetryLineChart(
                                primary: batSeries.isEmpty ? [Double(bat.chargePercent)] : batSeries,
                                maxVal: 100,
                                primaryColor: theme.accentGreen,
                                theme: theme,
                                height: 48,
                                timestamps: timestamps,
                                primaryLabel: L("电量", "Bat"),
                                unit: "%",
                                range: range
                            )
                            historyStatsFooter(
                                primaryLabel: L("电量", "Battery"),
                                primaryColor: theme.accentGreen,
                                primaryStats: L(
                                    String(format: "均 %.0f%% / 峰 %.0f%%", batStats.avg, batStats.max),
                                    String(format: "Avg %.0f%% / Peak %.0f%%", batStats.avg, batStats.max)
                                ),
                                bucketCount: batStats.count,
                                isLongRangeAccumulating: isLongRangeAccumulating
                            )
                            kvLine(
                                L("充电状态", "Charging State"),
                                bat.isCharging ? L("充电中", "Charging") : (bat.isPluggedIn ? L("已接通电源", "Plugged In") : L("电池放电中", "Discharging")),
                                color: bat.isCharging ? theme.accentGreen : nil
                            )
                            kvLine(L("充放电功率", "Battery Power"), String(format: "%.1f W", bat.wattage))
                            if let mins = bat.timeRemainingMinutes {
                                kvLine(L("预计剩余时间", "Time Remaining"), L("\(mins / 60) 小时 \(mins % 60) 分", "\(mins / 60)h \(mins % 60)m"))
                            }
                            kvLine(L("电池健康 / 循环", "Health / Cycles"), L("\(bat.healthPercent)% · \(bat.cycleCount) 次", "\(bat.healthPercent)% · \(bat.cycleCount) cycles"))
                            if let adapter = bat.adapterWatts {
                                kvLine(L("外接电源功率", "Adapter Power"), "\(adapter) W")
                            }
                            if let batTemp = bat.temperatureCelsius {
                                kvLine(L("电池温度", "Battery Temp"), String(format: "%.1f °C", batTemp))
                            }
                        } else {
                            DualTelemetryLineChart(
                                primary: wattSeries.isEmpty ? [snap.power.totalWatts] : wattSeries,
                                maxVal: max(40.0, wattStats.max * 1.2),
                                primaryColor: theme.accentAmber,
                                theme: theme,
                                height: 48,
                                timestamps: timestamps,
                                primaryLabel: L("功耗", "Power"),
                                unit: "W",
                                range: range
                            )
                            historyStatsFooter(
                                primaryLabel: L("AC 功耗", "AC Power"),
                                primaryColor: theme.accentAmber,
                                primaryStats: L(
                                    String(format: "均 %.1fW / 峰 %.1fW", wattStats.avg, wattStats.max),
                                    String(format: "Avg %.1fW / Peak %.1fW", wattStats.avg, wattStats.max)
                                ),
                                bucketCount: wattStats.count,
                                isLongRangeAccumulating: isLongRangeAccumulating
                            )
                            kvLine(L("供电方式", "Power Source"), L("桌面主机 (常亮 AC)", "Desktop Mac (AC Power)"))
                        }
                        if !snap.bluetoothDevices.isEmpty {
                            Divider().opacity(0.4)
                            HStack(spacing: 6) {
                                Text(L("蓝牙外设", "Bluetooth Devices"))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(theme.textMuted)
                                Spacer()
                                Text(L("\(snap.bluetoothDevices.count) 台已连接", "\(snap.bluetoothDevices.count) connected"))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(theme.textMuted)
                            }
                            VStack(spacing: 7) {
                                ForEach(snap.bluetoothDevices) { dev in
                                    BluetoothPeripheralRowView(device: dev, theme: theme, compact: false)
                                }
                            }
                        }
                    }

                    sectionCard(L("网络与磁盘存储", "Network & Storage"), trailing: snap.network.activeInterface, fillHeight: true) {
                        DualTelemetryLineChart(
                            primary: rxSeries.isEmpty ? [Double(snap.network.rxBytesPerSec) / 1024.0] : rxSeries,
                            secondary: txSeries.isEmpty ? [Double(snap.network.txBytesPerSec) / 1024.0] : txSeries,
                            maxVal: netMaxKBps,
                            primaryColor: theme.accentBlue,
                            secondaryColor: theme.accentGreen,
                            theme: theme,
                            height: 48,
                            timestamps: timestamps,
                            primaryLabel: "↓",
                            secondaryLabel: "↑",
                            formatAsSpeedKBps: true,
                            range: range
                        )
                        historyStatsFooter(
                            primaryLabel: L("↓下载", "↓Rx"),
                            primaryColor: theme.accentBlue,
                            primaryStats: L(
                                "均 \(ByteFormatter.formatSpeed(UInt64(max(0, rxStats.avg * 1024.0))))/峰 \(ByteFormatter.formatSpeed(UInt64(max(0, rxStats.max * 1024.0))))",
                                "Avg \(ByteFormatter.formatSpeed(UInt64(max(0, rxStats.avg * 1024.0)))) / Peak \(ByteFormatter.formatSpeed(UInt64(max(0, rxStats.max * 1024.0))))"
                            ),
                            secondaryLabel: L("↑上传", "↑Tx"),
                            secondaryColor: theme.accentGreen,
                            secondaryStats: L(
                                "峰 \(ByteFormatter.formatSpeed(UInt64(max(0, txStats.max * 1024.0))))",
                                "Peak \(ByteFormatter.formatSpeed(UInt64(max(0, txStats.max * 1024.0))))"
                            ),
                            bucketCount: rxStats.count,
                            isLongRangeAccumulating: isLongRangeAccumulating
                        )
                        kvLine(L("实时网速", "Throughput"), "↓\(ByteFormatter.formatSpeed(snap.network.rxBytesPerSec)) ↑\(ByteFormatter.formatSpeed(snap.network.txBytesPerSec))")
                        kvLine(L("会话累计流量", "Session Traffic"), "↓\(ByteFormatter.formatBytes(snap.network.totalRxBytes)) ↑\(ByteFormatter.formatBytes(snap.network.totalTxBytes))")
                        kvLine("LAN IP", snap.network.lanIp)
                        if let ts = snap.network.tailscaleIp {
                            kvLine("Tailscale IP", ts, color: theme.accentBlue)
                        }
                        Divider().opacity(0.4)
                        ForEach(snap.volumes) { vol in
                            kvLine(
                                vol.name + (vol.isExternal ? L(" (外接)", " (Ext)") : ""),
                                L("余 \(ByteFormatter.formatBytes(vol.freeBytes)) / \(ByteFormatter.formatBytes(vol.totalBytes))", "\(ByteFormatter.formatBytes(vol.freeBytes)) free / \(ByteFormatter.formatBytes(vol.totalBytes))")
                            )
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                // Row 4: Full-Featured Process & AI Monitor Explorer (Top 10/15/25, Search, Sort, App Grouping)
                let displayedProcs = controller.displayedProcesses(searchQuery: processSearchText)
                let maxProcCpu = max(100.0, displayedProcs.map(\.cpuPercent).max() ?? 100.0)
                let maxProcMem = max(Double(snap.memory.totalBytes) * 0.25, Double(displayedProcs.map(\.memoryBytes).max() ?? 1))

                sectionCard(
                    L("进程与 AI 监控", "Processes & AI Monitor"),
                    trailing: L(
                        "显示 \(displayedProcs.count) / 共 \(snap.topProcesses.count) · 在线 \(ByteFormatter.formatUptime(snap.uptimeSeconds))",
                        "Showing \(displayedProcs.count) of \(snap.topProcesses.count) · Up \(ByteFormatter.formatUptime(snap.uptimeSeconds))"
                    )
                ) {
                    // Process Explorer Toolbar: Search + Sort + Group Toggle + Limit Pills
                    HStack(spacing: 10) {
                        // Compact Search Field
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textMuted)
                            TextField(L("搜索进程 / PID...", "Filter process / PID..."), text: $processSearchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.textPrimary)
                            if !processSearchText.isEmpty {
                                Button {
                                    processSearchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.textMuted)
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: 0.12)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .frame(width: 210)
                        .background(theme.rowBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderDefault, lineWidth: 1))

                        // Sort Switcher
                        HStack(spacing: 3) {
                            ForEach(ProcessSortMode.allCases) { mode in
                                let active = controller.processSortMode == mode
                                Button {
                                    controller.processSortMode = mode
                                } label: {
                                    Text(mode.displayName)
                                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(active ? theme.segActiveBg : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.04 : 0.09)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(theme.segmentedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))

                        // Grouping Switcher
                        HStack(spacing: 3) {
                            ForEach([true, false], id: \.self) { grouped in
                                let active = controller.groupProcessesByApp == grouped
                                Button {
                                    controller.groupProcessesByApp = grouped
                                } label: {
                                    Text(grouped ? L("按应用合并", "Merge Apps") : L("逐进程", "Flat List"))
                                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(active ? theme.segActiveBg : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.04 : 0.09)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(theme.segmentedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))

                        Spacer(minLength: 4)

                        // Display Limit Pills: 10 / 15 / 25
                        HStack(spacing: 3) {
                            ForEach([10, 15, 25], id: \.self) { count in
                                let active = controller.processDisplayLimit == count
                                Button {
                                    controller.processDisplayLimit = count
                                } label: {
                                    Text("Top \(count)")
                                        .font(.system(size: 11, weight: active ? .semibold : .medium, design: .monospaced))
                                        .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(active ? theme.segActiveBg : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.04 : 0.09)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(theme.segmentedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))
                    }

                    if displayedProcs.isEmpty {
                        HStack {
                            Spacer()
                            Text(L("未找到匹配「\(processSearchText)」的活跃进程", "No active processes matching \"\(processSearchText)\""))
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textMuted)
                                .padding(.vertical, 14)
                            Spacer()
                        }
                        .background(theme.rowBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    } else {
                        VStack(spacing: 6) {
                            ForEach(displayedProcs) { proc in
                                let barProgress: Double = controller.processSortMode == .cpu
                                    ? min(1.0, max(0.04, proc.cpuPercent / maxProcCpu))
                                    : min(1.0, max(0.04, Double(proc.memoryBytes) / maxProcMem))
                                let barColor: Color = controller.processSortMode == .cpu ? theme.accentBlue : theme.accentGreen

                                HStack(spacing: 10) {
                                    Text(proc.label)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)

                                    if proc.isGrouped && proc.processCount > 1 {
                                        Text("×\(proc.processCount)")
                                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(theme.accentBlue)
                                            .padding(.horizontal, 5.5)
                                            .padding(.vertical, 1.5)
                                            .background(theme.accentBlue.opacity(0.14))
                                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    } else if !proc.isGrouped {
                                        Text("PID \(proc.pid) · \(proc.executableName)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(theme.textMuted)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 8)

                                    PixelSegmentBar(
                                        progress: barProgress,
                                        segments: 10,
                                        activeColor: barColor,
                                        trackColor: theme.controlBg,
                                        height: 5.5,
                                        spacing: 1.5
                                    )
                                    .frame(width: 82)

                                    Text(String(format: "%.1f%%", proc.cpuPercent))
                                        .font(.system(size: 12, weight: controller.processSortMode == .cpu ? .semibold : .regular, design: .monospaced))
                                        .foregroundStyle(controller.processSortMode == .cpu ? theme.accentBlue : theme.textSecondary)
                                        .monospacedDigit()
                                        .frame(width: 58, alignment: .trailing)

                                    Text(ByteFormatter.formatBytes(proc.memoryBytes))
                                        .font(.system(size: 12, weight: controller.processSortMode == .memory ? .semibold : .regular, design: .monospaced))
                                        .foregroundStyle(controller.processSortMode == .memory ? theme.textPrimary : theme.textSecondary)
                                        .monospacedDigit()
                                        .frame(width: 78, alignment: .trailing)

                                    // Lightweight Process Quick Actions: Copy PID / Reveal in Finder / Gentle Quit
                                    HStack(spacing: 4) {
                                        miniIconBtn("number") {
                                            controller.copyProcessPID(pid: proc.pid)
                                        }
                                        .help(L("拷贝 PID \(proc.pid)", "Copy PID \(proc.pid)"))

                                        miniIconBtn("folder") {
                                            controller.revealProcessInFinder(pid: proc.pid)
                                        }
                                        .help(L("在访达中定位", "Reveal in Finder"))

                                        miniIconBtn("power") {
                                            pendingTerminateProcess = proc
                                        }
                                        .help(L("温和退出 \(proc.label)", "Quit \(proc.label)"))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderSubtle, lineWidth: 1))
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(20)
            .pawThinOverlayScroll()
        }
        .scrollIndicators(.automatic)
    }

    private func fanManualPresetPill(_ title: String, pct: Double) -> some View {
        let active = abs(controller.fanControlState.manualPercent - pct) < 1.0
        return Button {
            controller.fanControlState.mode = .manual
            controller.fanControlState.manualPercent = pct
        } label: {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? theme.pillActiveText : theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(active ? theme.pillActiveBg : theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(active ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1))
                .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.05 : 0.10)
        }
        .buttonStyle(.plain)
    }

    private func historyStatsFooter(
        primaryLabel: String,
        primaryColor: Color,
        primaryStats: String,
        secondaryLabel: String? = nil,
        secondaryColor: Color? = nil,
        secondaryStats: String? = nil,
        bucketCount: Int,
        isLongRangeAccumulating: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1.5).fill(primaryColor).frame(width: 6.5, height: 6.5)
                    Text("\(primaryLabel) \(primaryStats)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if let secondaryLabel, let secondaryColor, let secondaryStats {
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5).fill(secondaryColor).frame(width: 6.5, height: 6.5)
                        Text("\(secondaryLabel) \(secondaryStats)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                } else {
                    Spacer(minLength: 4)
                    if !isLongRangeAccumulating {
                        Text(L("\(bucketCount) 采样点", "\(bucketCount) pts"))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(theme.textMuted)
                    }
                }
            }
            if isLongRangeAccumulating {
                Text(L("持续后台记录中（已录 \(bucketCount) 桶）", "Recording in background (\(bucketCount) buckets)"))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    // MARK: - PAGE 3: PET STUDIO (Warm Walnut × Parchment Pixel Workshop)

    private var studioOuterBg: Color {
        theme.isDark ? Color(hex: 0x261E18) : Color(hex: 0xF7EEDB)
    }

    private var studioCardBg: Color {
        theme.isDark ? Color(hex: 0x32261F) : Color(hex: 0xFFFDF7)
    }

    private var studioWoodBorder: Color {
        theme.isDark ? Color(hex: 0x6B4A33) : Color(hex: 0xB88B63)
    }

    private var studioInkPrimary: Color {
        theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
    }

    private var studioInkSecondary: Color {
        theme.isDark ? Color(hex: 0xD9C2A8) : Color(hex: 0x5C402B)
    }

    private var petStudioPage: some View {
        let filteredPresets = PetGenome.allPresets.filter { presetSpeciesFilter.matches($0) }
        let patternOptions: [(String, String)] = [
            ("solid", L("纯色", "Solid")),
            ("tabby_bicolor", L("虎斑双色", "Tabby Bicolor")),
            ("bicolor", L("双色", "Bicolor")),
            ("calico", L("三花", "Calico")),
            ("tuxedo", L("奶牛", "Tuxedo")),
            ("seal_point", L("暹罗", "Seal Point")),
            ("silver_tabby", L("背纹", "Back Stripes"))
        ]

        return ScrollView {
            VStack(spacing: 18) {
                PetPhotoCustomizationSection(controller: controller, theme: theme)

                HStack(alignment: .top, spacing: 20) {
                // Left: Live Cozy Fitting Stage + Mini Duty Badge + 14 Presets
                VStack(spacing: 16) {
                    // 1. Live Full-Body Fitting Stage
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            if let pawIcon = ShopPixelAssetCache.navIconImage(for: "petStudio") {
                                Image(nsImage: pawIcon)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 16, height: 16)
                            }
                            Text(L("暖屋定妆台", "Pet Fitting Stage"))
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFEF3C7))
                            Text("PET ATELIER")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0xFDE68A))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 2)
                                .background(Color(hex: 0x5A3A24))
                                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                        .stroke(Color(hex: 0xD9A05B).opacity(0.6), lineWidth: 1)
                                )
                            Spacer()
                            Text(controller.genome.name)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0xFDE68A))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Color(hex: 0x5A3A24))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(Color(hex: 0xD9A05B).opacity(0.6), lineWidth: 1)
                                )
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: 0x452A1B), Color(hex: 0x2E1B11)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.5)
                        }

                        VStack(spacing: 12) {
                            // 72×56 Nearest-Neighbor Full-Body Cozy Fitting Stage (cached per genome/state -> 0 Metal uploads per tick)
                            if let stageImg = ShopPixelAssetCache.studioStageImage(
                                genome: controller.genome,
                                state: controller.snapshot.petActivityState
                            ) {
                                Image(nsImage: stageImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .aspectRatio(72.0 / 56.0, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(Color(hex: 0x5A3A24), lineWidth: 2)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(Color(hex: 0xD9A05B).opacity(0.45), lineWidth: 1)
                                            .padding(1)
                                    )
                            }

                            // Mini Duty Badge + Traits + Quick Pixel Actions
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(theme.isDark ? Color(hex: 0x1E140E) : Color(hex: 0xFFFDF7))
                                        .frame(width: 56, height: 56)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(theme.isDark ? Color(hex: 0x9C6A43) : Color(hex: 0x5A3A24), lineWidth: 2)
                                        )
                                    if let img = ShopPixelAssetCache.dutyBadgeImage(genome: controller.genome, state: controller.snapshot.petActivityState, displaySize: 50) {
                                        Image(nsImage: img)
                                            .interpolation(.none)
                                            .resizable()
                                            .frame(width: 50, height: 50)
                                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    }
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    Text("\(controller.genome.name) · \(controller.genome.species.displayName)")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(studioInkPrimary)
                                    Text("\(controller.genome.bodyType.displayName) · \(controller.genome.eyeStyle.displayName) · \(controller.genome.earStyle.displayName)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(theme.isDark ? Color(hex: 0xFBBF24) : Color(hex: 0xB45309))
                                        .lineLimit(1)
                                    HStack(spacing: 7) {
                                        studioActionButton(copiedJSON ? L("已复制 ✓", "Copied ✓") : L("复制造型", "Copy JSON"), highlighted: copiedJSON) {
                                            if let data = try? JSONEncoder().encode(controller.genome),
                                               let str = String(data: data, encoding: .utf8) {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(str, forType: .string)
                                                copiedJSON = true
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedJSON = false }
                                            }
                                        }
                                        studioActionButton(L("恢复默认", "Reset"), highlighted: false) {
                                            let base = PetGenome.allPresets.first(where: { $0.petId == controller.genome.petId }) ?? .orangeCat
                                            controller.resetGenomeToPreset(base)
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(studioCardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(studioWoodBorder.opacity(0.8), lineWidth: 1.1))
                        }
                        .padding(14)
                        .background(studioOuterBg)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0x5A3A24), lineWidth: 1.8)
                    )

                    // 2. 14 Pet Roster Presets
                    studioCard(L("暖屋小宠图鉴", "Pet Presets"), trailing: L("\(PetGenome.allPresets.count) 位小伙伴", "\(PetGenome.allPresets.count) Companions")) {
                        // Species Filter Recessed Wood Tray
                        HStack(spacing: 3.5) {
                            ForEach(PresetSpeciesFilter.allCases) { f in
                                let active = presetSpeciesFilter == f
                                Button {
                                    presetSpeciesFilter = f
                                } label: {
                                    Text(f.title)
                                        .font(.system(size: 11, weight: active ? .bold : .semibold))
                                        .foregroundStyle(active ? navActiveText : navInactiveText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5.5)
                                        .background(active ? navActiveKeyBg : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                        .overlay(alignment: .top) {
                                            if active {
                                                Rectangle()
                                                    .fill(Color(hex: 0xF59E0B))
                                                    .frame(height: 2)
                                                    .padding(.horizontal, 4)
                                            }
                                        }
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                                .stroke(active ? navActiveKeyBorder : Color.clear, lineWidth: 1.1)
                                        )
                                        .background(
                                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                                .fill(active ? navActiveKeyShadow : Color.clear)
                                                .offset(y: 1.5)
                                        )
                                        .pawInteractive(cornerRadius: 4.5, hoverOpacity: active ? 0.04 : 0.10)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 3.5)
                        .padding(.top, 3.5)
                        .padding(.bottom, 5)
                        .background(navTrayBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(navTrayBorder, lineWidth: 1.2))

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(filteredPresets) { preset in
                                let active = controller.genome.petId == preset.petId
                                Button {
                                    controller.resetGenomeToPreset(preset)
                                } label: {
                                    HStack(spacing: 8) {
                                        if let img = ShopPixelAssetCache.roundedDutyBadgeImage(genome: preset, state: .idle, pixelSize: 52, cornerRadiusRatio: 0.22, displaySize: 28) {
                                            Image(nsImage: img)
                                                .interpolation(.none)
                                                .resizable()
                                                .frame(width: 28, height: 28)
                                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                        .stroke(active ? Color(hex: 0x92400E) : studioWoodBorder.opacity(0.7), lineWidth: 1)
                                                )
                                        }
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(preset.name)
                                                .font(.system(size: 12, weight: active ? .bold : .semibold))
                                                .foregroundStyle(active ? Color(hex: 0x3B2314) : studioInkPrimary)
                                                .lineLimit(1)
                                            Text(preset.species.displayName)
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(active ? Color(hex: 0x5A3316) : studioInkSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(active ? Color(hex: 0xFCD34D) : studioCardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(alignment: .top) {
                                        if active {
                                            Rectangle()
                                                .fill(Color(hex: 0xF59E0B))
                                                .frame(height: 2)
                                                .padding(.horizontal, 5)
                                        }
                                    }
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(active ? Color(hex: 0x92400E) : studioWoodBorder.opacity(0.8), lineWidth: active ? 1.5 : 1)
                                    )
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(active ? Color(hex: 0x5A3316) : (theme.isDark ? Color(hex: 0x140D09) : Color(hex: 0x8A5A36).opacity(0.25)))
                                            .offset(y: 1.5)
                                    )
                                    .pawInteractive(cornerRadius: 7, hoverOpacity: active ? 0.05 : 0.10)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(width: 400)

                // Right: Warm Parchment Pixel Editors
                VStack(spacing: 16) {
                    studioCard(L("外观与五官", "Appearance & Traits"), trailing: controller.genome.species.displayName) {
                        HStack {
                            Text(L("宠物昵称", "Pet Name"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(studioInkSecondary)
                            Spacer()
                            TextField(L("给小伙伴起个名字", "Name your companion"), text: $controller.genome.name)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(studioInkPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(width: 196)
                                .background(studioCardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(studioWoodBorder, lineWidth: 1.2)
                                )
                        }

                        HStack {
                            Text(L("物种骨架", "Species"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(studioInkSecondary)
                            Spacer()
                            studioOptionTray(
                                options: PetSpecies.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.species
                            )
                        }

                        HStack {
                            Text(L("体型比例", "Build"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(studioInkSecondary)
                            Spacer()
                            studioOptionTray(
                                options: PetBodyType.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.bodyType
                            )
                        }

                        HStack {
                            Text(L("眼型神态", "Eyes"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(studioInkSecondary)
                            Spacer()
                            studioOptionTray(
                                options: PetEyeStyle.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.eyeStyle
                            )
                        }

                        HStack {
                            Text(L("耳朵形态", "Ears"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(studioInkSecondary)
                            Spacer()
                            studioOptionTray(
                                options: PetEarStyle.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.earStyle
                            )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("毛色花纹", "Coat Pattern"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(studioInkSecondary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 6)], spacing: 7) {
                                ForEach(patternOptions, id: \.0) { code, label in
                                    let active = controller.genome.pattern == code
                                    Button {
                                        let prevPattern = controller.genome.pattern
                                        controller.genome.pattern = code
                                        if code == "silver_tabby" {
                                            controller.genome.markings.backStripes = true
                                        } else if code == "solid" && (prevPattern == "silver_tabby" || prevPattern == "tabby_bicolor") {
                                            controller.genome.markings.backStripes = false
                                        }
                                    } label: {
                                        Text(label)
                                            .font(.system(size: 11, weight: active ? .bold : .semibold))
                                            .foregroundStyle(active ? Color(hex: 0x3B2314) : studioInkSecondary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                            .background(active ? Color(hex: 0xFCD34D) : studioCardBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                                    .stroke(active ? Color(hex: 0x92400E) : studioWoodBorder.opacity(0.8), lineWidth: active ? 1.3 : 1)
                                            )
                                            .background(
                                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                                    .fill(active ? Color(hex: 0x5A3316) : Color.clear)
                                                    .offset(y: 1.5)
                                            )
                                            .pawInteractive(cornerRadius: 5.5, hoverOpacity: active ? 0.05 : 0.10)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // 4 Wearable Accessory Slots
                    studioCard(L("暖屋衣橱", "Wardrobe"), trailing: L("自由搭配", "Mix & Match")) {
                        VStack(alignment: .leading, spacing: 11) {
                            wearableSlotRow(
                                title: L("头饰", "Headwear"),
                                options: PetHeadwear.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.accessories.headwear
                            )
                            wearableSlotRow(
                                title: L("眼饰", "Eyewear"),
                                options: PetEyewear.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.accessories.eyewear
                            )
                            wearableSlotRow(
                                title: L("颈饰", "Neckwear"),
                                options: PetNeckwear.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.accessories.neckwear
                            )
                            wearableSlotRow(
                                title: L("手持道具", "Hand Prop"),
                                options: PetHandProp.allCases.map { ($0, $0.displayName) },
                                selection: $controller.genome.accessories.handProp
                            )
                        }
                    }

                    studioCard(L("毛色与小细节", "Colors & Markings"), trailing: L("调色盘", "Palette")) {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                            studioColorChip(L("主毛色", "Primary Fur"), hex: $controller.genome.palette.primaryFur)
                            studioColorChip(L("花纹色", "Pattern Fur"), hex: $controller.genome.palette.secondaryFur)
                            studioColorChip(L("肚皮白毛", "Belly Fur"), hex: $controller.genome.palette.bellyFur)
                            studioColorChip(
                                controller.genome.eyeStyle == .heterochromia ? L("左眼瞳色", "Left Eye") : L("瞳色", "Eye Color"),
                                hex: $controller.genome.palette.eyes
                            )
                            if controller.genome.eyeStyle == .heterochromia {
                                studioColorChip(L("右眼异瞳", "Right Eye"), hex: $controller.genome.palette.secondaryEye)
                            }
                            studioColorChip(L("项圈色", "Collar"), hex: Binding(
                                get: { controller.genome.palette.collar },
                                set: { newHex in
                                    controller.genome.palette.collar = newHex
                                    if controller.genome.accessories.neckwear == .none {
                                        controller.genome.accessories.neckwear = .bellCollar
                                    }
                                }
                            ))
                            studioColorChip(L("赛博墨镜", "Visor Tint"), hex: Binding(
                                get: { controller.genome.accessories.cyberVisorColor },
                                set: { newHex in
                                    controller.genome.accessories.cyberVisorColor = newHex
                                    if controller.genome.accessories.eyewear != .cyberVisor {
                                        controller.genome.accessories.eyewear = .cyberVisor
                                    }
                                }
                            ))
                        }

                        Rectangle()
                            .fill(studioWoodBorder.opacity(0.45))
                            .frame(height: 1)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 7) {
                            studioToggleChip(L("四爪白袜", "White Paws"), isOn: $controller.genome.markings.whitePaws)
                            studioToggleChip(L("白尾尖", "White Tail Tip"), isOn: $controller.genome.markings.whiteTailTip)
                            studioToggleChip(L("额头虎斑 M 纹", "Forehead M-Mark"), isOn: $controller.genome.markings.foreheadM)
                            studioToggleChip(L("可爱腮红", "Blush Cheeks"), isOn: $controller.genome.markings.blush)
                            studioToggleChip(L("像素胡须", "Whiskers"), isOn: $controller.genome.markings.whiskers)
                            studioToggleChip(L("白色围脖", "White Bib"), isOn: $controller.genome.markings.whiteScarf)
                            studioToggleChip(L("背部条纹", "Back Stripes"), isOn: $controller.genome.markings.backStripes)
                            studioToggleChip(L("项圈小铃铛", "Collar Bell"), isOn: Binding(
                                get: { controller.genome.accessories.collarBell },
                                set: { isOn in
                                    controller.genome.accessories.collarBell = isOn
                                    if isOn && controller.genome.accessories.neckwear == .none {
                                        controller.genome.accessories.neckwear = .bellCollar
                                    }
                                }
                            ))
                        }
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(24)
            .pawThinOverlayScroll()
        }
        .scrollIndicators(.automatic)
        .background(theme.isDark ? Color(hex: 0x1B1410) : Color(hex: 0xF2E6D2))
    }

    private func studioCard<Content: View>(_ title: String, trailing: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFEF3C7))
                Spacer()
                Text(trailing)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xFDE68A))
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(Color.black.opacity(0.24))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Color(hex: 0xD9A05B).opacity(0.45), lineWidth: 0.9))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x452A1B), Color(hex: 0x311D12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.2)
            }

            VStack(alignment: .leading, spacing: 11) {
                content()
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(studioOuterBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0x5A3A24), lineWidth: 1.6)
        )
    }

    private func studioActionButton(_ title: String, highlighted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(highlighted ? Color(hex: 0x14532D) : studioInkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(highlighted ? Color(hex: 0xBBF7D0) : navActiveKeyBg)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(highlighted ? Color(hex: 0x15803D) : studioWoodBorder, lineWidth: 1.2)
                )
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(highlighted ? Color(hex: 0x166534) : navActiveKeyShadow)
                        .offset(y: 1.5)
                )
                .pawInteractive(cornerRadius: 5, hoverOpacity: 0.10)
        }
        .buttonStyle(.plain)
    }

    private func studioOptionTray<T: Hashable>(options: [(T, String)], selection: Binding<T>) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, pair in
                let active = selection.wrappedValue == pair.0
                Button {
                    selection.wrappedValue = pair.0
                } label: {
                    Text(pair.1)
                        .font(.system(size: 11, weight: active ? .bold : .semibold))
                        .foregroundStyle(active ? navActiveText : navInactiveText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 5)
                        .background(active ? navActiveKeyBg : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                        .overlay(alignment: .top) {
                            if active {
                                Rectangle()
                                    .fill(Color(hex: 0xF59E0B))
                                    .frame(height: 2)
                                    .padding(.horizontal, 3)
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .stroke(active ? navActiveKeyBorder : Color.clear, lineWidth: 1.1)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(active ? navActiveKeyShadow : Color.clear)
                                .offset(y: 1.5)
                        )
                        .pawInteractive(cornerRadius: 4.5, hoverOpacity: active ? 0.04 : 0.10)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 3.5)
        .padding(.top, 3)
        .padding(.bottom, 4.5)
        .background(navTrayBg)
        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).stroke(navTrayBorder, lineWidth: 1.1))
    }

    private func studioColorChip(_ label: String, hex: Binding<String>) -> some View {
        let colorBinding = Binding<Color>(
            get: {
                let (r, g, b) = PixelBuffer.parseHex(hex.wrappedValue)
                return Color(.sRGB, red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0)
            },
            set: { newColor in
                if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                    hex.wrappedValue = String(
                        format: "#%02X%02X%02X",
                        Int(round(ns.redComponent * 255)),
                        Int(round(ns.greenComponent * 255)),
                        Int(round(ns.blueComponent * 255))
                    )
                }
            }
        )
        return HStack {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(studioInkSecondary)
            Spacer()
            ColorPicker("", selection: colorBinding, supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(studioCardBg)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(studioWoodBorder.opacity(0.8), lineWidth: 1.1))
    }

    private func studioToggleChip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isOn.wrappedValue ? Color(hex: 0xF59E0B) : navTrayBg)
                        .frame(width: 16, height: 16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(isOn.wrappedValue ? Color(hex: 0x92400E) : navTrayBorder, lineWidth: 1.2)
                        )
                    if isOn.wrappedValue {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(Color(hex: 0x3B2314))
                    }
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isOn.wrappedValue ? .bold : .medium))
                    .foregroundStyle(isOn.wrappedValue ? studioInkPrimary : studioInkSecondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(studioCardBg)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isOn.wrappedValue ? Color(hex: 0xD97706).opacity(0.75) : studioWoodBorder.opacity(0.7), lineWidth: 1.1)
            )
            .pawInteractive(cornerRadius: 7, hoverOpacity: 0.08)
        }
        .buttonStyle(.plain)
    }

    private func wearableSlotRow<T: Hashable>(
        title: String,
        options: [(T, String)],
        selection: Binding<T>
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(studioInkSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 7) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, pair in
                    let active = selection.wrappedValue == pair.0
                    Button {
                        selection.wrappedValue = pair.0
                    } label: {
                        Text(pair.1)
                            .font(.system(size: 11, weight: active ? .bold : .semibold))
                            .foregroundStyle(active ? Color(hex: 0x3B2314) : studioInkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(active ? Color(hex: 0xFCD34D) : studioCardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .stroke(active ? Color(hex: 0x92400E) : studioWoodBorder.opacity(0.8), lineWidth: active ? 1.3 : 1)
                            )
                            .background(
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .fill(active ? Color(hex: 0x5A3316) : Color.clear)
                                    .offset(y: 1.5)
                            )
                            .pawInteractive(cornerRadius: 5.5, hoverOpacity: active ? 0.05 : 0.10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - PAGE 6: SETTINGS (Language, Menu Bar, Appearance & About)

    private var settingsHubPage: some View {
        menuBarAndAppearancePage
            .background(theme.popoverBg)
    }

    private var menuBarAndAppearancePage: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 0. LANGUAGE SELECTOR (Compact Swiss-matte card, live runtime switching)
                sectionCard(L("语言 / Language", "Language"), trailing: controller.appLanguage.displayName) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("界面语言", "Interface Language"))
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                            Text(L("立即生效，无需重启应用", "Takes effect immediately without restarting"))
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textMuted)
                        }
                        Spacer(minLength: 8)
                        pawOptionPills(
                            options: AppLanguage.allCases.map { ($0, $0.displayName) },
                            selection: $controller.appLanguage
                        )
                    }
                }

                // 1. TOP GRAPHICAL MENU BAR LIVE PREVIEW & ORDER BUILDER
                let menuBarTrailingStatus: String = {
                    if controller.menuBarConfig.smartAdaptiveMode {
                        return L("智能自适应", "Smart Adaptive")
                    }
                    if controller.menuBarConfig.iconOnlyMode {
                        return L("全局仅圆角图标", "Icon Only (All)")
                    }
                    if controller.menuBarConfig.notchIconOnlyMode {
                        return controller.isPrimaryScreenNotched
                            ? L("刘海屏 · 仅圆角图标", "Notch · Icon Only")
                            : L("外接屏 · 完整指标", "External · Full Metrics")
                    }
                    return L("已启用 \(controller.menuBarConfig.activeMenuBarItems.count) 项", "\(controller.menuBarConfig.activeMenuBarItems.count) Active")
                }()

                sectionCard(
                    L("顶部菜单栏图形预览与排列组合", "Menu Bar Live Preview & Layout"),
                    trailing: menuBarTrailingStatus
                ) {
                    // Preset Bar + Smart Adaptive / Icon-Only / Auto-Notch-Only & Live Activity Capsule Switches
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            windowPill(L("经典图形全显", "Full Metrics"), active: !controller.menuBarConfig.iconOnlyMode && !controller.menuBarConfig.smartAdaptiveMode && controller.menuBarConfig.activeMenuBarItems.count >= 8) {
                                controller.menuBarConfig.applyPresetFull()
                            }
                            windowPill(L("精简桌搭", "Compact"), active: !controller.menuBarConfig.iconOnlyMode && !controller.menuBarConfig.smartAdaptiveMode && controller.menuBarConfig.activeMenuBarItems.count <= 5) {
                                controller.menuBarConfig.applyPresetCompact()
                            }
                            windowPill(L("智能自适应", "Smart Adaptive"), active: controller.menuBarConfig.smartAdaptiveMode) {
                                controller.menuBarConfig.smartAdaptiveMode.toggle()
                                if controller.menuBarConfig.smartAdaptiveMode {
                                    controller.menuBarConfig.iconOnlyMode = false
                                }
                            }
                            windowPill(L("仅圆角图标（全局）", "Icon Only (All)"), active: controller.menuBarConfig.iconOnlyMode) {
                                controller.menuBarConfig.iconOnlyMode.toggle()
                                if controller.menuBarConfig.iconOnlyMode {
                                    controller.menuBarConfig.smartAdaptiveMode = false
                                }
                            }
                            Spacer()
                        }

                        HStack(spacing: 8) {
                            windowPill(L("刘海屏仅显示圆角图标（外接屏正常）", "Icon Only on Notch (Full on External)"), active: controller.menuBarConfig.notchIconOnlyMode) {
                                controller.menuBarConfig.notchIconOnlyMode.toggle()
                                if controller.menuBarConfig.notchIconOnlyMode {
                                    controller.menuBarConfig.iconOnlyMode = false
                                }
                            }
                            windowPill(L("显示实时活动胶囊（专注 / 音乐 / 长任务）", "Live Activity Pill (Focus / Music / Task)"), active: controller.guardianConfig.notchCompanionEnabled) {
                                controller.setNotchCompanionEnabled(!controller.guardianConfig.notchCompanionEnabled)
                            }
                            Spacer()
                        }

                        if controller.menuBarConfig.smartAdaptiveMode {
                            Text(L(
                                "平时仅显示圆角宠物图标与底部状态细条，仅在高温、高负载、内存紧张或低电量时临时展开简短提醒。",
                                "Shows only the pet icon with a subtle status bar during normal use, peeking a brief readout only on high load, heat, or low battery."
                            ))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(theme.accentBlue)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if controller.menuBarConfig.notchIconOnlyMode {
                            Text(controller.isPrimaryScreenNotched
                                ? L("当前鼠标/活跃屏幕为刘海屏，已自动切换为仅圆角图标。", "Currently on a notched display — showing icon only.")
                                : L("当前鼠标/活跃屏幕为外接屏，正常显示完整指标（移回刘海屏会自动收起为仅图标）。", "Currently on an external display — showing full metrics (auto-collapses to icon when you move to the notched screen)."))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(controller.isPrimaryScreenNotched ? theme.accentAmber : theme.accentGreen)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Text(L(
                            "拖动下方项目可调整顺序，点击即可增删。在刘海屏上开启「刘海屏仅显示圆角图标」或「智能自适应」，可为系统实时活动留出更多空间。",
                            "Drag items below to reorder, or click to add and remove. Enable \"Icon Only on Notch\" or \"Smart Adaptive\" on notched displays to leave more room for macOS Live Activities."
                        ))
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Simulated macOS Top Menu Bar displaying the REAL rendered @2x Retina NSImage strip!
                    let previewLightInk = controller.resolvedMenuBarUseLightInk
                    HStack {
                        Text("   PawStat   File   Edit   View")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(previewLightInk ? Color(hex: 0xE4E4E7) : Color(hex: 0x18181B))
                        Spacer()
                        Image(nsImage: controller.renderPreviewStrip(isDarkBar: previewLightInk))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(previewLightInk ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(previewLightInk ? Color(hex: 0x0B0C0F) : Color(hex: 0xECEEF2))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(previewLightInk ? Color.white.opacity(0.12) : Color.black.opacity(0.12), lineWidth: 1))

                    // Active Ordered Menu Bar Items Strip (Drag-and-Drop Reorder or Left/Right/Remove)
                    if !controller.menuBarConfig.iconOnlyMode && !controller.menuBarConfig.smartAdaptiveMode {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("当前菜单栏顺序（从左到右，可拖动排序）", "Active Order (Left to Right — Drag to Reorder)"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.textMuted)

                            PawFlowLayout(spacing: 6, rowSpacing: 6) {
                                ForEach(Array(controller.menuBarConfig.activeMenuBarItems.enumerated()), id: \.element.id) { idx, item in
                                    let isDragging = draggingMenuBarItem == item
                                    HStack(spacing: 5) {
                                        Image(systemName: "line.3.horizontal")
                                            .font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(theme.textMuted)
                                        if idx > 0 {
                                            miniIconBtn("chevron.left") {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.moveMenuBarItem(item, by: -1)
                                                }
                                            }
                                        }
                                        Text(item == .worldClock ? controller.menuBarConfig.worldClockLabel : item.shortTag)
                                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(theme.textPrimary)
                                        if idx < controller.menuBarConfig.activeMenuBarItems.count - 1 {
                                            miniIconBtn("chevron.right") {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.moveMenuBarItem(item, by: 1)
                                                }
                                            }
                                        }
                                        if controller.menuBarConfig.activeMenuBarItems.count > 1 {
                                            miniIconBtn("xmark") {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.toggleMenuBarItem(item)
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(theme.rowBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(isDragging ? theme.accentBlue : theme.borderDefault, lineWidth: isDragging ? 1.5 : 1)
                                    )
                                    .opacity(isDragging ? 0.55 : 1.0)
                                    .pawInteractive(cornerRadius: 7, hoverOpacity: 0.06)
                                    .onDrag {
                                        draggingMenuBarItem = item
                                        return NSItemProvider(object: item.rawValue as NSString)
                                    }
                                    .onDrop(
                                        of: [.plainText],
                                        delegate: MenuBarItemDropDelegate(
                                            target: item,
                                            dragging: $draggingMenuBarItem,
                                            onMove: { source, dest in
                                                controller.menuBarConfig.moveMenuBarItem(source, beforeOrAt: dest)
                                            }
                                        )
                                    )
                                }
                            }

                            // World Clock inline settings (shown whenever World Clock is added to the menu bar)
                            if controller.menuBarConfig.activeMenuBarItems.contains(.worldClock) {
                                HStack(spacing: 10) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(theme.accentBlue)
                                        Text(L("世界时钟", "World Clock"))
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(theme.textPrimary)
                                    }

                                    Menu {
                                        ForEach(WorldClockCity.presets) { city in
                                            Button {
                                                controller.menuBarConfig.worldClockTimeZoneId = city.id
                                                controller.menuBarConfig.worldClockLabel = city.defaultLabel
                                            } label: {
                                                let preview = MenuBarStripRenderer.formattedWorldClockTime(
                                                    timeZoneId: city.id,
                                                    use24Hour: controller.menuBarConfig.worldClockUse24Hour
                                                )
                                                Text("\(city.displayName)  (\(preview))")
                                            }
                                        }
                                    } label: {
                                        let activeCityName = WorldClockCity.presets.first(where: { $0.id == controller.menuBarConfig.worldClockTimeZoneId })?.displayName
                                            ?? controller.menuBarConfig.worldClockTimeZoneId
                                        HStack(spacing: 5) {
                                            Text(activeCityName)
                                                .font(.system(size: 11, weight: .medium))
                                            Image(systemName: "chevron.up.chevron.down")
                                                .font(.system(size: 9))
                                        }
                                        .foregroundStyle(theme.textPrimary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4.5)
                                        .background(theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.borderDefault, lineWidth: 1))
                                    }
                                    .menuStyle(.borderlessButton)
                                    .fixedSize()

                                    HStack(spacing: 4) {
                                        Text(L("简称", "Tag"))
                                            .font(.system(size: 11))
                                            .foregroundStyle(theme.textMuted)
                                        TextField("UTC", text: Binding(
                                            get: { controller.menuBarConfig.worldClockLabel },
                                            set: { newVal in
                                                controller.menuBarConfig.worldClockLabel = String(newVal.prefix(4)).uppercased()
                                            }
                                        ))
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                        .frame(width: 44)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.borderDefault, lineWidth: 1))
                                    }

                                    windowPill(controller.menuBarConfig.worldClockUse24Hour ? "24h" : "12h", active: controller.menuBarConfig.worldClockUse24Hour) {
                                        controller.menuBarConfig.worldClockUse24Hour.toggle()
                                    }

                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))
                            }

                            // Available Menu Bar Items to Add (Click + or Drag onto Active Strip)
                            let unusedItems = MenuBarItemKind.allCases.filter { !controller.menuBarConfig.activeMenuBarItems.contains($0) }
                            if !unusedItems.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(L("可添加：", "Add:"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.textMuted)
                                    PawFlowLayout(spacing: 6, rowSpacing: 6) {
                                        ForEach(unusedItems) { item in
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.toggleMenuBarItem(item)
                                                }
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Image(systemName: "plus")
                                                        .font(.system(size: 9.5, weight: .bold))
                                                    Text(item.title)
                                                        .font(.system(size: 11))
                                                }
                                                .foregroundStyle(theme.textSecondary)
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 4.5)
                                                .background(theme.controlBg)
                                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                .pawInteractive(cornerRadius: 6, hoverOpacity: 0.12)
                                            }
                                            .buttonStyle(.plain)
                                            .onDrag {
                                                draggingMenuBarItem = item
                                                return NSItemProvider(object: item.rawValue as NSString)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // 1B. MULTI-DISPLAY NOTCH HOVER DRAWER
                sectionCard(
                    L("刘海悬停抽屉", "Notch Hover Drawer"),
                    trailing: controller.guardianConfig.notchDrawerEnabled
                        ? L("已开启", "On")
                        : L("已关闭", "Off")
                ) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L("在屏幕顶部刘海 / 顶边中央悬停呼出抽屉", "Hover Top Notch or Screen Edge to Peek"))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                            Text(L(
                                "鼠标移至任意显示器的刘海处或顶边中央稍作停顿，即可快速查看宠物状态、核心硬件与音乐/专注控制，多显示器均生效。",
                                "Hover at the notch or top-center edge of any connected display for quick access to your pet, core metrics, and focus/music controls."
                            ))
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Toggle("", isOn: Binding(
                            get: { controller.guardianConfig.notchDrawerEnabled },
                            set: { controller.setNotchDrawerEnabled($0) }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                    }
                }

                // 2. TWO-COLUMN POPOVER MODULE ARRANGER
                HStack(alignment: .top, spacing: 16) {
                    // Left Column: Available Popover Modules (Click + or Drag into Right Column to Insert)
                    sectionCard(
                        L("可用弹窗模块（点击 + 或拖入右侧排序）", "Available Popover Modules"),
                        trailing: L("\(PopoverModuleKind.allCases.count) 个模块", "\(PopoverModuleKind.allCases.count) Modules"),
                        fillHeight: true
                    ) {
                        VStack(spacing: 8) {
                            ForEach(PopoverModuleKind.allCases) { mod in
                                let isActive = controller.menuBarConfig.activePopoverModules.contains(mod)
                                let isDraggingFromLeft = draggingPopoverMod == mod && !isActive
                                HStack(spacing: 10) {
                                    Image(systemName: "line.3.horizontal")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(theme.textMuted.opacity(isActive ? 0.35 : 0.85))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mod.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(theme.textPrimary)
                                        Text(mod.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(theme.textMuted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            controller.menuBarConfig.togglePopoverModule(mod)
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: isActive ? "checkmark" : "plus")
                                                .font(.system(size: 10, weight: .bold))
                                            Text(isActive ? L("已启用", "Enabled") : L("添加", "Add"))
                                                .font(.system(size: 11, weight: .medium))
                                        }
                                        .foregroundStyle(isActive ? theme.accentGreen : theme.textPrimary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isActive ? theme.accentGreen.opacity(0.14) : theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .pawInteractive(cornerRadius: 6, hoverOpacity: 0.12)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isDraggingFromLeft ? theme.accentBlue : theme.borderSubtle, lineWidth: isDraggingFromLeft ? 1.5 : 1)
                                )
                                .opacity(isDraggingFromLeft ? 0.55 : 1.0)
                                .pawInteractive(cornerRadius: 8, hoverOpacity: 0.04)
                                .onDrag {
                                    draggingPopoverMod = mod
                                    return NSItemProvider(object: mod.rawValue as NSString)
                                }
                            }
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)

                    // Right Column: Exact True-to-Scale Popover Width (376pt outer -> 344pt real popover card width!)
                    sectionCard(
                        L("下拉面板实时预览（1:1 实际宽度）", "Popover Live Preview (1:1)"),
                        trailing: L("拖动卡片可自由排序 · \(controller.menuBarConfig.activePopoverModules.count) 项", "Drag to reorder · \(controller.menuBarConfig.activePopoverModules.count)"),
                        fillHeight: true
                    ) {
                        VStack(spacing: 10) {
                            ForEach(Array(controller.menuBarConfig.activePopoverModules.enumerated()), id: \.element.id) { idx, mod in
                                let isDragging = draggingPopoverMod == mod
                                VStack(spacing: 6) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "line.3.horizontal")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(isDragging ? theme.accentBlue : theme.textMuted)
                                        Text("\(idx + 1). \(mod.title)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(theme.textSecondary)
                                            .lineLimit(1)
                                        if mod.supportsHoverDetail {
                                            Text(L("历史趋势", "History"))
                                                .font(.system(size: 9.5, design: .monospaced))
                                                .foregroundStyle(theme.accentBlue)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(theme.accentBlue.opacity(0.12))
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                        Spacer()
                                        if idx > 0 {
                                            miniIconBtn("chevron.up") {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.movePopoverModule(mod, by: -1)
                                                }
                                            }
                                        }
                                        if idx < controller.menuBarConfig.activePopoverModules.count - 1 {
                                            miniIconBtn("chevron.down") {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.movePopoverModule(mod, by: 1)
                                                }
                                            }
                                        }
                                        if controller.menuBarConfig.activePopoverModules.count > 1 {
                                            miniIconBtn("xmark") {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    controller.menuBarConfig.togglePopoverModule(mod)
                                                }
                                            }
                                        }
                                    }

                                    PopoverModuleCardView(
                                        module: mod,
                                        controller: controller,
                                        theme: theme,
                                        isCompactPreview: true,
                                        isSceneVisible: selectedTab == .settings
                                    )
                                }
                                .padding(8)
                                .background(theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(isDragging ? theme.accentBlue : theme.borderSubtle, lineWidth: isDragging ? 1.5 : 1)
                                )
                                .opacity(isDragging ? 0.55 : 1.0)
                                .pawInteractive(cornerRadius: 10, hoverOpacity: 0.04)
                                .onDrag {
                                    draggingPopoverMod = mod
                                    return NSItemProvider(object: mod.rawValue as NSString)
                                }
                                .onDrop(
                                    of: [.plainText],
                                    delegate: PopoverModuleDropDelegate(
                                        target: mod,
                                        dragging: $draggingPopoverMod,
                                        onMove: { source, dest in
                                            controller.menuBarConfig.movePopoverModule(source, beforeOrAt: dest)
                                        }
                                    )
                                )
                            }
                        }
                    }
                    .frame(width: 376)
                }
                .fixedSize(horizontal: false, vertical: true)

                // 2.5 QUICK ACTIONS UTILITY BAR CUSTOMIZER
                popoverQuickActionsSettingsCard

                // 3. APPEARANCE & REFRESH FREQUENCY
                sectionCard(
                    L("外观与采样刷新率", "Appearance & Refresh Rate"),
                    trailing: controller.themePref == .system
                        ? L("跟随系统 · \(controller.effectiveIsDark ? "深色" : "浅色")", "System · \(controller.effectiveIsDark ? "Dark" : "Light")")
                        : L("\(controller.refreshIntervalSeconds)s 刷新", "\(controller.refreshIntervalSeconds)s Polling")
                ) {
                    HStack(spacing: 10) {
                        Text(L("界面主题", "Theme"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        pawOptionPills(
                            options: AppThemePreference.allCases.map { ($0, themePrefLabel($0)) },
                            selection: $controller.themePref
                        )
                    }

                    HStack(spacing: 10) {
                        Text(L("菜单栏文字", "Menu Bar Ink"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        pawOptionPills(
                            options: MenuBarInkMode.allCases.map { ($0, menuBarInkModeLabel($0)) },
                            selection: $controller.menuBarConfig.inkMode
                        )
                    }

                    HStack(spacing: 10) {
                        Text(L("硬件采样频率", "Polling Interval"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        pawOptionPills(
                            options: [
                                (1, L("1 秒 (快)", "1s (Fast)")),
                                (2, L("2 秒 (中)", "2s (Balanced)")),
                                (5, L("5 秒 (省电)", "5s (Eco)"))
                            ],
                            selection: $controller.refreshIntervalSeconds
                        )
                    }

                    Divider().opacity(0.4)
                    VStack(spacing: 6) {
                        pawToggleRow(L("小屋 22:00 暖光台灯夜景", "Warm Lamp Night Mode"), isOn: $controller.nightMode)
                        pawToggleRow(L("节能降帧（待机 12fps / 活跃 20fps）", "Eco Frame Rate (12fps Idle / 20fps Active)"), isOn: $controller.ecoFps)
                        pawToggleRow(L("防烧屏整屏微位移 (1–2px)", "OLED Pixel Shift (1–2px)"), isOn: $controller.burnInShift)
                    }
                }

                // 4. ABOUT PAWSTAT (App Icon, Version, Developer & Website)
                sectionCard(L("关于 PawStat", "About PawStat"), trailing: "v\(PawStatAboutPresenter.shortVersion) (\(PawStatAboutPresenter.buildNumber))") {
                    HStack(spacing: 14) {
                        if let icon = PawStatAboutPresenter.appIconImage(
                            genome: controller.genome,
                            state: controller.snapshot.petActivityState
                        ) {
                            Image(nsImage: icon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 58, height: 58)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(PawStatAboutPresenter.appName)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(theme.textPrimary)
                                Text("v\(PawStatAboutPresenter.shortVersion)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(theme.accentBlue)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(theme.accentBlue.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            Text(PawStatAboutPresenter.appSubtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.textSecondary)
                            Text(L(
                                "开发者：\(PawStatAboutPresenter.developerName)  ·  \(PawStatAboutPresenter.copyright)",
                                "Developer: \(PawStatAboutPresenter.developerName)  ·  \(PawStatAboutPresenter.copyright)"
                            ))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.textMuted)
                        }

                        Spacer()

                        HStack(spacing: 8) {
                            windowPill(PawStatAboutPresenter.websiteDisplay, active: false) {
                                NSWorkspace.shared.open(PawStatAboutPresenter.websiteURL)
                            }
                            windowPill(L("关于窗口", "About"), active: true) {
                                PawStatAboutPresenter.showStandardAboutPanel(
                                    genome: controller.genome,
                                    state: controller.snapshot.petActivityState
                                )
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(20)
            .pawThinOverlayScroll()
        }
        .scrollIndicators(.automatic)
        .onDrop(of: [.plainText], isTargeted: nil) { _ in
            draggingPopoverMod = nil
            draggingMenuBarItem = nil
            return false
        }
    }

    private var popoverQuickActionsSettingsCard: some View {
        let apps = controller.quickActionApps
        return sectionCard(
            L("下拉面板快捷操作栏", "Popover Quick Actions"),
            trailing: L("共 \(apps.count) 项 · 支持自定义应用与排序", "\(apps.count) items · Customizable")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text(L(
                    "显示在菜单栏下拉面板底部，一键打开常用系统工具或任意 Mac 应用；也可在下拉面板中右键快捷图标管理。",
                    "Shown at the bottom of the menu bar popover to launch system utilities or any Mac app. You can also right-click icons in the popover."
                ))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textMuted)

                if apps.isEmpty {
                    Text(L("当前未添加快捷应用，点击下方「添加应用」选择任意 .app。", "No quick action apps configured. Click Add App below to pick any .app."))
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.vertical, 6)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(apps.enumerated()), id: \.element.id) { idx, app in
                                HStack(spacing: 7) {
                                    Image(nsImage: PopoverQuickUtilityLauncher.icon(for: app.path, size: 18))
                                        .resizable()
                                        .interpolation(.high)
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 18, height: 18)
                                    Text(app.displayName)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                    HStack(spacing: 3) {
                                        if idx > 0 {
                                            miniIconBtn("chevron.left") {
                                                withAnimation(.easeInOut(duration: 0.14)) {
                                                    controller.moveQuickActionApp(app.id, delta: -1)
                                                }
                                            }
                                        }
                                        if idx < apps.count - 1 {
                                            miniIconBtn("chevron.right") {
                                                withAnimation(.easeInOut(duration: 0.14)) {
                                                    controller.moveQuickActionApp(app.id, delta: 1)
                                                }
                                            }
                                        }
                                        miniIconBtn("xmark") {
                                            withAnimation(.easeInOut(duration: 0.14)) {
                                                controller.removeQuickActionApp(app.id)
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(theme.rowBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(theme.borderDefault, lineWidth: 1)
                                )
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        controller.pickAndAddQuickActionApps()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                            Text(L("添加应用…", "Add App…"))
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(theme.pillActiveText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(theme.pillActiveBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .pawInteractive(cornerRadius: 7, hoverOpacity: 0.08)
                    }
                    .buttonStyle(.plain)

                    windowPill(L("恢复默认（5 项）", "Reset Defaults"), active: false) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            controller.resetQuickActionApps()
                        }
                    }

                    Spacer()
                }
            }
        }
    }

    private func miniIconBtn(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 20, height: 20)
                .background(theme.controlBg)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .pawInteractive(cornerRadius: 5, hoverOpacity: 0.14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private var navTrayBg: Color {
        theme.isDark ? Color(hex: 0x18100B) : Color(hex: 0xDCC6A4)
    }

    private var navTrayBorder: Color {
        theme.isDark ? Color(hex: 0x5A3A24) : Color(hex: 0x7A4F30)
    }

    private var navActiveKeyBg: Color {
        theme.isDark ? Color(hex: 0x4A3121) : Color(hex: 0xFFFDF7)
    }

    private var navActiveKeyBorder: Color {
        theme.isDark ? Color(hex: 0xD9A05B) : Color(hex: 0x2B2026)
    }

    private var navActiveKeyShadow: Color {
        theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x5E3E29)
    }

    private var navActiveText: Color {
        theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
    }

    private var navInactiveText: Color {
        theme.isDark ? Color(hex: 0xC9B093) : Color(hex: 0x5C402B)
    }

    private var pixelTopNavigationBar: some View {
        HStack(spacing: 12) {
            // Left: Carved Walnut Pet Portrait + PawStat + Recessed Chip Nameplate
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(theme.isDark ? Color(hex: 0x1A110C) : Color(hex: 0xFFFDF7))
                        .frame(width: 28, height: 28)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(theme.isDark ? Color(hex: 0x9C6A43) : Color(hex: 0x3D271B), lineWidth: 2)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x5E3E29))
                                .offset(y: 2)
                        )
                    if let img = controller.menuBarPetImage {
                        Image(nsImage: img)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 22, height: 22)
                            .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                    }
                }

                Text("PawStat")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(navActiveText)

                Text(controller.snapshot.chipName)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.isDark ? Color(hex: 0xFBBF24) : Color(hex: 0x5A3A24))
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(navTrayBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(navTrayBorder.opacity(0.85), lineWidth: 1.2)
                    )
            }

            Spacer(minLength: 8)

            // Center: Recessed Warm Wood Tray with 6 Pixel Game Navigation Tabs
            HStack(spacing: 3) {
                ForEach(MainWindowTab.allCases) { tab in
                    let active = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 4.5) {
                            if let iconImg = ShopPixelAssetCache.navIconImage(for: tab.pixelIconId) {
                                Image(nsImage: iconImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 15, height: 15)
                                    .opacity(active ? 1.0 : 0.86)
                            } else {
                                Image(systemName: tab.symbol)
                                    .font(.system(size: 11))
                            }
                            Text(tab.title)
                                .font(.system(size: 11.5, weight: active ? .bold : .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(active ? navActiveText : navInactiveText)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 5.5)
                        .background(active ? navActiveKeyBg : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                        .overlay(alignment: .top) {
                            if active {
                                Rectangle()
                                    .fill(theme.isDark ? Color(hex: 0xFBBF24) : Color(hex: 0xF59E0B))
                                    .frame(height: 2)
                                    .padding(.horizontal, 3.5)
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .stroke(active ? navActiveKeyBorder : Color.clear, lineWidth: 1.5)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(active ? navActiveKeyShadow : Color.clear)
                                .offset(y: 2)
                        )
                        .pawInteractive(cornerRadius: 4.5, hoverOpacity: active ? 0.04 : 0.10)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 3.5)
            .padding(.bottom, 5.5)
            .background(navTrayBg)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(navTrayBorder, lineWidth: 1.5)
            )

            Spacer(minLength: 8)

            // Right: Synced Warm Wood Pixel Theme Switcher Tray
            HStack(spacing: 3) {
                themeToggleBtn(L("跟随系统", "Auto"), pref: .system)
                themeToggleBtn(L("浅色", "Light"), pref: .light)
                themeToggleBtn(L("深色", "Dark"), pref: .dark)
            }
            .padding(.horizontal, 3.5)
            .padding(.top, 3.5)
            .padding(.bottom, 5.5)
            .background(navTrayBg)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(navTrayBorder, lineWidth: 1.5)
            )
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(
            LinearGradient(
                colors: theme.isDark
                    ? [Color(hex: 0x2C1F17), Color(hex: 0x1E1510)]
                    : [Color(hex: 0xF6ECDB), Color(hex: 0xEAD7B8)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(theme.isDark ? Color(hex: 0x9C6A43).opacity(0.42) : Color.white.opacity(0.68))
                .frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(theme.isDark ? Color(hex: 0xB8864B).opacity(0.55) : Color(hex: 0x5E3E29))
                    .frame(height: 1)
                Rectangle()
                    .fill(theme.isDark ? Color(hex: 0x140C08) : Color(hex: 0x3D271B))
                    .frame(height: 2)
            }
        }
    }

    private func themePrefLabel(_ pref: AppThemePreference) -> String {
        switch pref {
        case .system: return L("跟随系统", "Auto")
        case .light: return L("浅色", "Light")
        case .dark: return L("深色", "Dark")
        }
    }

    private func menuBarInkModeLabel(_ mode: MenuBarInkMode) -> String {
        switch mode {
        case .auto: return L("跟随壁纸", "Auto")
        case .light: return L("浅色文字", "Light")
        case .dark: return L("深色文字", "Dark")
        }
    }

    private func themeToggleBtn(_ title: String, pref: AppThemePreference) -> some View {
        let active = controller.themePref == pref
        return Button {
            controller.themePref = pref
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .bold : .medium))
                .foregroundStyle(active ? navActiveText : navInactiveText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 9.5)
                .padding(.vertical, 5.5)
                .background(active ? navActiveKeyBg : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(active ? navActiveKeyBorder : Color.clear, lineWidth: 1.3)
                )
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(active ? navActiveKeyShadow : Color.clear)
                        .offset(y: 2)
                )
                .pawInteractive(cornerRadius: 4, hoverOpacity: active ? 0.04 : 0.10)
        }
        .buttonStyle(.plain)
    }

    private func floatingRoomButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? Color(hex: 0x111214) : Color(hex: 0xE4E4E7))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? Color(hex: 0xF4F4F5) : Color(hex: 0x0F1013).opacity(0.80))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Color.white : Color.white.opacity(0.12), lineWidth: 1))
                .pawInteractive(cornerRadius: 8, hoverOpacity: active ? 0.08 : 0.14)
        }
        .buttonStyle(.plain)
    }

    private func windowPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? theme.pillActiveText : theme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? theme.pillActiveBg : theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(active ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1))
                .pawInteractive(cornerRadius: 7, hoverOpacity: active ? 0.06 : 0.10)
        }
        .buttonStyle(.plain)
    }

    private func pawOptionPills<T: Hashable>(
        options: [(T, String)],
        selection: Binding<T>
    ) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let active = selection.wrappedValue == option.0
                Button {
                    selection.wrappedValue = option.0
                } label: {
                    Text(option.1)
                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? theme.pillActiveText : theme.textSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(active ? theme.pillActiveBg : theme.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(active ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1)
                        )
                        .pawInteractive(cornerRadius: 7, hoverOpacity: active ? 0.06 : 0.10)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pawToggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        let active = isOn.wrappedValue
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                ZStack(alignment: active ? .trailing : .leading) {
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .fill(active ? theme.pillActiveBg : theme.controlBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                .stroke(active ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1)
                        )
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .fill(active ? theme.pillActiveText : theme.textMuted)
                        .frame(width: 13, height: 13)
                        .padding(3)
                }
                .frame(width: 34, height: 19)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background(theme.rowBg)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(theme.borderSubtle, lineWidth: 1)
            )
            .pawInteractive(cornerRadius: 8, hoverOpacity: 0.07)
        }
        .buttonStyle(.plain)
    }

    private func hudMiniBar(label: String, value: Double, color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Color(hex: 0xA1A1AA))
                .frame(width: 26, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(color).frame(width: max(2, geo.size.width * min(1, max(0, value))))
                }
            }
            .frame(height: 4)
            Text(text)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Color(hex: 0xD4D4D8))
                .frame(width: 60, alignment: .trailing)
        }
    }

    private func hudPill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color(hex: 0xE4E4E7))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func memLegendDot(_ label: String, color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func sectionCard<Content: View>(_ title: String, trailing: String, fillHeight: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(trailing)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
            }
            content()
            if fillHeight {
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.borderDefault, lineWidth: 1))
    }

    private func kvLine(_ label: String, _ value: String, color: Color? = nil) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(color ?? theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func hexColorPicker(_ label: String, hex: Binding<String>) -> some View {
        let colorBinding = Binding<Color>(
            get: {
                let (r, g, b) = PixelBuffer.parseHex(hex.wrappedValue)
                return Color(.sRGB, red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0)
            },
            set: { newColor in
                if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                    hex.wrappedValue = String(
                        format: "#%02X%02X%02X",
                        Int(round(ns.redComponent * 255)),
                        Int(round(ns.greenComponent * 255)),
                        Int(round(ns.blueComponent * 255))
                    )
                }
            }
        )
        return HStack {
            Text(label).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
            Spacer()
            ColorPicker("", selection: colorBinding, supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))
    }
}

private struct PopoverModuleDropDelegate: DropDelegate {
    let target: PopoverModuleKind
    @Binding var dragging: PopoverModuleKind?
    let onMove: (PopoverModuleKind, PopoverModuleKind) -> Void

    func dropEntered(info: DropInfo) {
        guard let source = dragging, source != target else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            onMove(source, target)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

private struct MenuBarItemDropDelegate: DropDelegate {
    let target: MenuBarItemKind
    @Binding var dragging: MenuBarItemKind?
    let onMove: (MenuBarItemKind, MenuBarItemKind) -> Void

    func dropEntered(info: DropInfo) {
        guard let source = dragging, source != target else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            onMove(source, target)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

/// Observes `NSWindow` occlusion, miniaturization, close, key activation, and `NSApplication` hide/unhide
/// so both the main control window and the `MenuBarExtra` popover immediately unmount heavy SwiftUI
/// subtrees and throttle background telemetry when not actually visible on screen.
struct MainWindowVisibilityObserver: NSViewRepresentable {
    var ignoreAppHidden: Bool = false
    let onVisibilityChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ObserverNSView {
        let v = ObserverNSView()
        v.ignoreAppHidden = ignoreAppHidden
        v.onVisibilityChanged = onVisibilityChanged
        return v
    }

    func updateNSView(_ nsView: ObserverNSView, context: Context) {
        nsView.ignoreAppHidden = ignoreAppHidden
        nsView.onVisibilityChanged = onVisibilityChanged
    }

    final class ObserverNSView: NSView {
        var ignoreAppHidden: Bool = false
        var onVisibilityChanged: ((Bool) -> Void)?
        nonisolated(unsafe) private var observers: [NSObjectProtocol] = []
        private var lastReported: Bool?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeObservers()
            guard let win = window else {
                DispatchQueue.main.async { [weak self] in
                    self?.emit(false)
                }
                return
            }
            let nc = NotificationCenter.default
            var names: [(Notification.Name, AnyObject?)] = [
                (NSWindow.didChangeOcclusionStateNotification, win),
                (NSWindow.didMiniaturizeNotification, win),
                (NSWindow.didDeminiaturizeNotification, win),
                (NSWindow.didBecomeKeyNotification, win),
                (NSWindow.willCloseNotification, win)
            ]
            if !ignoreAppHidden {
                names.append((NSApplication.didHideNotification, NSApp))
                names.append((NSApplication.didUnhideNotification, NSApp))
            }
            for (name, obj) in names {
                let token = nc.addObserver(forName: name, object: obj, queue: .main) { [weak self] note in
                    let isWillClose = note.name == NSWindow.willCloseNotification
                    MainActor.assumeIsolated {
                        if isWillClose {
                            self?.emit(false)
                        } else {
                            self?.reportCurrentVisibility()
                        }
                    }
                }
                observers.append(token)
            }
            DispatchQueue.main.async { [weak self] in
                self?.reportCurrentVisibility()
            }
        }

        func reportCurrentVisibility() {
            guard let win = window else {
                emit(false)
                return
            }
            let appHidden = ignoreAppHidden ? false : (NSApp?.isHidden ?? false)
            let visible = win.isVisible
                && !win.isMiniaturized
                && !appHidden
                && win.occlusionState.contains(.visible)
            emit(visible)
        }

        private func emit(_ visible: Bool) {
            guard lastReported != visible else { return }
            lastReported = visible
            onVisibilityChanged?(visible)
        }

        private func removeObservers() {
            let nc = NotificationCenter.default
            for token in observers {
                nc.removeObserver(token)
            }
            observers.removeAll()
        }

        deinit {
            let nc = NotificationCenter.default
            for token in observers {
                nc.removeObserver(token)
            }
        }
    }
}
#endif
