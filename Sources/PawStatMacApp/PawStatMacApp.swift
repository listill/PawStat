#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PawStatCore
import PawStatCollector
import PawStatPixelScene

struct ProcessDisplayRow: Identifiable, Equatable {
    let id: String
    let label: String
    let executableName: String
    let pid: Int32
    let cpuPercent: Double
    let memoryBytes: UInt64
    let processCount: Int
    let isGrouped: Bool
}

/// Isolated menu bar icon state so 1Hz menu bar strip updates ONLY refresh `MenuBarLabelView`
/// without triggering `PawStatMacApp.body` or main-window SwiftUI view-tree invalidations.
@MainActor
final class MenuBarStripModel: ObservableObject {
    @Published var stripImage: NSImage?
    @Published var petImage: NSImage?
    @Published var languageRevision: Int = 0
}

struct MenuBarLabelView: View {
    @ObservedObject var model: MenuBarStripModel

    var body: some View {
        let _ = model.languageRevision
        if let strip = model.stripImage {
            Image(nsImage: strip)
        } else if let icon = model.petImage {
            Image(nsImage: icon)
        } else {
            Image(systemName: "pawprint.fill")
        }
    }
}

@MainActor
final class AppController: ObservableObject {
    @Published var snapshot: PawStatSnapshot
    // Non-published history buffers updated in-place right before assigning `snapshot` (1 objectWillChange/sec instead of 42!)
    var cpuHistory: [Double] = Array(repeating: 0, count: 36)
    var cpuUserHistory: [Double] = Array(repeating: 0, count: 36)
    var cpuSysHistory: [Double] = Array(repeating: 0, count: 36)
    var perCoreHistory: [[Double]] = Array(repeating: Array(repeating: 0, count: 28), count: 14)
    var netRxHistory: [Double] = Array(repeating: 0, count: 36) // KB/s
    var netTxHistory: [Double] = Array(repeating: 0, count: 36) // KB/s
    @Published var selectedHistoryRange: HistoryRange = .oneMinute
    @Published var processDisplayLimit: Int = 10
    @Published var processSortMode: ProcessSortMode = .memory
    @Published var groupProcessesByApp: Bool = true

    let historyStore = TelemetryHistoryStore()
    let fanEngine = FanControlEngine()
    let petLifeStore = PetLifeStore()
    let genomeStore = PetGenomeStore()
    let guardianConfigStore = GuardianConfigStore()
    let customAutomationStore = CustomAutomationStore()
    let guardianEngine = GuardianAlertEngine()
    let ambientSoundEngine = AmbientSoundEngine()
    let floatingPetModel = FloatingPetVisualModel()
    let floatingPetController = FloatingPetWindowController()
    let notchDrawerController = NotchHoverDrawerController()
    let guardianBannerController = GuardianBannerController()

    @Published var customAutomation: CustomAutomationConfig
    @Published var aiCustomizationResult: AIPetCustomizationResult? = nil
    @Published var isAnalyzingPetPhoto: Bool = false
    @Published var aiStudioStatusMessage: String? = nil

    @Published var petLife: PetLifeState {
        didSet {
            if petLife.room.vinylSpinning != oldValue.room.vinylSpinning {
                syncFloatingPetVisualModel()
            }
        }
    }
    @Published var guardianConfig: GuardianConfig {
        didSet {
            syncFloatingPetVisualModel()
        }
    }
    @Published var pomodoro: PomodoroState {
        didSet {
            syncFloatingPetVisualModel()
        }
    }
    @Published var recentGuardianAlerts: [GuardianAlertEvent] = []
    @Published var activeLongTaskSummary: (appName: String, busySeconds: Int)? = nil
    @Published var activeMusicAppName: String? = nil {
        didSet {
            if activeMusicAppName != oldValue {
                syncFloatingPetVisualModel()
            }
        }
    }
    private var lastControlledMusicAppName: String? = nil
    @Published var isPetCelebrating: Bool = false {
        didSet {
            if isPetCelebrating != oldValue {
                syncFloatingPetVisualModel()
            }
        }
    }
    var floatingPetHovered: Bool = false {
        didSet {
            if floatingPetHovered != oldValue {
                syncFloatingPetVisualModel()
            }
        }
    }
    @Published var coffeeActionNonce: Int = 0
    @Published var ballActionNonce: Int = 0
    @Published var randomEventActionNonce: Int = 0
    private var celebrationResetTask: Task<Void, Never>?

    var isPetBreakSleeping: Bool {
        pomodoro.isBreakSleepingActive
    }

    var shouldPetWearHeadphones: Bool {
        !isPetBreakSleeping && (
            pomodoro.isFocusingActive
                || guardianConfig.ambientSound != .off
                || petLife.room.vinylSpinning
                || activeMusicAppName != nil
        )
    }

    /// Compact Retina Live Activity pill rendered right beside the pixel pet icon inside the native macOS Menu Bar.
    /// Suppressed automatically when "Icon Only on Notch Display" is active on a notched screen so macOS's
    /// native System Live Activities beside the notch are never pushed out by menu bar overflow.
    var activeMenuBarLiveActivityTag: (text: String, accentHex: UInt32)? {
        guard guardianConfig.notchCompanionEnabled else { return nil }
        if menuBarConfig.notchIconOnlyMode && isPrimaryScreenNotched {
            return nil
        }
        if pomodoro.isFocusingActive {
            return (L("专注 \(pomodoro.formattedRemaining)", "Focus \(pomodoro.formattedRemaining)"), 0xF59E0B)
        }
        if isPetBreakSleeping {
            return (L("小憩 \(pomodoro.formattedRemaining)", "Nap \(pomodoro.formattedRemaining)"), 0x38BDF8)
        }
        if let task = activeLongTaskSummary {
            return (L("任务 \(GuardianAlertEngine.formatDuration(task.busySeconds))", "Task \(GuardianAlertEngine.formatDuration(task.busySeconds))"), 0x10B981)
        }
        if let musicApp = activeMusicAppName, !musicApp.isEmpty {
            return ("♫ \(musicApp)", 0x10B981)
        }
        if guardianConfig.ambientSound != .off {
            return ("♪ \(guardianConfig.ambientSound.displayName)", 0x10B981)
        }
        return nil
    }

    /// Effective compact pill rendered beside the pet icon in the menu bar.
    /// In Smart Adaptive mode, stays silent (22pt icon + 2px micro status bar) during normal load
    /// and auto-expands ONLY on thermal/CPU/memory/battery/final-minute alerts.
    var effectiveMenuBarLiveTag: (text: String, accentHex: UInt32)? {
        if menuBarConfig.smartAdaptiveMode {
            return MenuBarStripRenderer.smartAdaptiveAlertTag(snapshot: snapshot, pomodoro: pomodoro)
        }
        return activeMenuBarLiveActivityTag
    }

    @Published var fanControlState: FanControlState {
        didSet {
            if fanControlState != oldValue {
                applyFanControlPolicy(persist: true)
            }
        }
    }
    @Published var fanStatusMessage: String = L("系统自动温控", "System Auto")
    @Published var fanHelperStatus: FanHelperStatus = .notInstalled
    @Published var fanHelperNotice: String? = nil

    var isFanHelperReady: Bool {
        if case .installedReady = fanHelperStatus { return true }
        return false
    }

    @Published var appLanguage: AppLanguage = PawL10n.language {
        didSet {
            PawL10n.setLanguage(appLanguage)
            menuBarModel.languageRevision &+= 1
            refreshLocalizedStateAfterLanguageChange()
        }
    }

    @Published var genome: PetGenome {
        didSet {
            if genome != oldValue {
                refreshCachedIcons(force: true)
                refreshMenuBarStrip()
                syncFloatingPetVisualModel()
                scheduleGenomeSave()
            }
        }
    }
    @Published var menuBarConfig = MenuBarDisplayConfig() {
        didSet {
            UserDefaults.standard.set(menuBarConfig.inkMode.rawValue, forKey: Self.menuBarInkPrefKey)
            UserDefaults.standard.set(menuBarConfig.iconOnlyMode, forKey: Self.menuBarIconOnlyPrefKey)
            UserDefaults.standard.set(menuBarConfig.notchIconOnlyMode, forKey: Self.menuBarNotchIconOnlyPrefKey)
            UserDefaults.standard.set(menuBarConfig.smartAdaptiveMode, forKey: Self.menuBarSmartAdaptivePrefKey)
            UserDefaults.standard.set(menuBarConfig.activeMenuBarItems.map(\.rawValue), forKey: Self.menuBarItemsPrefKey)
            UserDefaults.standard.set(menuBarConfig.worldClockTimeZoneId, forKey: Self.worldClockTzPrefKey)
            UserDefaults.standard.set(menuBarConfig.worldClockLabel, forKey: Self.worldClockLabelPrefKey)
            UserDefaults.standard.set(menuBarConfig.worldClockUse24Hour, forKey: Self.worldClock24hPrefKey)
            refreshMenuBarStrip()
        }
    }
    @Published private(set) var isPrimaryScreenNotched: Bool = MenuBarStripRenderer.detectIsActiveScreenNotched()

    /// True when the menu bar should currently collapse to the single rounded pet icon
    /// (globally enabled, Smart Adaptive mode, or auto-triggered on a notched primary display while leaving external displays full).
    var isEffectiveMenuBarIconOnly: Bool {
        menuBarConfig.iconOnlyMode
            || menuBarConfig.smartAdaptiveMode
            || (menuBarConfig.notchIconOnlyMode && isPrimaryScreenNotched)
    }
    private static let quickActionsPrefKey = "app.pawstat.quickActionApps.v1"

    @Published var quickActionApps: [QuickActionAppItem] = QuickActionAppItem.defaults {
        didSet {
            if let data = try? JSONEncoder().encode(quickActionApps) {
                UserDefaults.standard.set(data, forKey: Self.quickActionsPrefKey)
            }
        }
    }

    func addQuickActionApp(path: String) {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: normalized) else { return }
        guard !quickActionApps.contains(where: { $0.path == normalized }) else { return }
        quickActionApps.append(QuickActionAppItem(path: normalized))
    }

    func removeQuickActionApp(_ id: String) {
        quickActionApps.removeAll { $0.id == id }
    }

    func moveQuickActionApp(_ id: String, delta: Int) {
        guard let idx = quickActionApps.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + delta
        guard target >= 0 && target < quickActionApps.count else { return }
        let item = quickActionApps.remove(at: idx)
        quickActionApps.insert(item, at: target)
    }

    func resetQuickActionApps() {
        quickActionApps = QuickActionAppItem.defaults
    }

    func pickAndAddQuickActionApps() {
        let panel = NSOpenPanel()
        panel.title = L("选择要添加到快捷栏的应用", "Choose Applications for Quick Actions")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            for url in panel.urls {
                addQuickActionApp(path: url.path)
            }
        }
    }
    @Published var themePref: AppThemePreference = .system {
        didSet {
            UserDefaults.standard.set(themePref.rawValue, forKey: Self.themePrefKey)
            refreshMenuBarStrip()
        }
    }
    @Published private(set) var systemIsDark: Bool = AppController.readSystemIsDark()
    @Published var nightMode: Bool = false
    @Published var ecoFps: Bool = true // Crisp 12fps calm / 24fps interactive default (ultra-low CPU & battery)
    @Published var burnInShift: Bool = true
    @Published var refreshIntervalSeconds: Int = 2 {
        didSet {
            UserDefaults.standard.set(refreshIntervalSeconds, forKey: Self.refreshIntervalPrefKey)
            startLocalTelemetry()
        }
    }
    @Published var randomActionNonce: Int = 0
    @Published var currentNarrative: String = ""
    @Published var roomInteractionToast: String? = nil
    private var toastClearTask: Task<Void, Never>?
    private var genomeSaveTask: Task<Void, Never>?

    let menuBarModel = MenuBarStripModel()
    var menuBarPetImage: NSImage? { menuBarModel.petImage }
    var menuBarStripImage: NSImage? { menuBarModel.stripImage }

    let electricityPrice: Double = 0.62

    private let engine = HostTelemetryEngine()
    private var pollingTask: Task<Void, Never>?
    private var terminateObserver: NSObjectProtocol?
    private var themeChangeObserver: NSObjectProtocol?
    private var screenChangeObserver: NSObjectProtocol?
    private var activeSpaceObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var lastIconGenome: PetGenome?
    private var lastIconActivityState: PetActivityState?
    private var lastIconOnlyStripKey: String = ""
    private var cachedRoundedBadgeCG: CGImage?
    private var companionSecondsAccumulator: Int = 0
    private var hasSyncedInitialMusic: Bool = false
    private var lastDetectedMusicPlaying: Bool = false
    private var vinylAutoLinked: Bool = false
    private var isMainWindowVisible: Bool = true
    private var isPopoverVisibleState: Bool = false
    private var isNotchDrawerVisibleState: Bool = false
    private var mainWindowSelectedTab: MainWindowTab = .room
    private var lastReportedForegroundActive: Bool? = nil
    private var lastReportedDetailedMonitorVisible: Bool? = nil
    private var lastWidgetBridgeWriteAt: TimeInterval = 0
    private var lastCustomBubbleAt: TimeInterval = 0
    private var customBubbleSeed: Int = 0

    private static let themePrefKey = "app.pawstat.themePref"
    private static let menuBarInkPrefKey = "app.pawstat.menuBarInkMode"
    private static let menuBarIconOnlyPrefKey = "app.pawstat.menuBarIconOnlyMode"
    private static let menuBarNotchIconOnlyPrefKey = "app.pawstat.menuBarNotchIconOnlyMode"
    private static let menuBarSmartAdaptivePrefKey = "app.pawstat.menuBarSmartAdaptiveMode"
    private static let menuBarItemsPrefKey = "app.pawstat.menuBarItems.v1"
    private static let worldClockTzPrefKey = "app.pawstat.worldClockTz"
    private static let worldClockLabelPrefKey = "app.pawstat.worldClockLabel"
    private static let worldClock24hPrefKey = "app.pawstat.worldClock24h"
    private static let refreshIntervalPrefKey = "app.pawstat.refreshIntervalSeconds"

    private static func readSystemIsDark() -> Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    init() {
        let loadedGenome = genomeStore.load()
        self.genome = loadedGenome

        var loadedPetLife = petLifeStore.load()
        let welcomeGreeting = loadedPetLife.checkWelcomeBack(petName: loadedGenome.name)
        _ = loadedPetLife.evaluateBadges(petName: loadedGenome.name)
        self.petLife = loadedPetLife

        let loadedFanState = fanEngine.load()
        self.fanControlState = loadedFanState
        self.fanStatusMessage = loadedFanState.mode == .auto
            ? L("系统自动温控", "System Auto")
            : L("正在同步风扇控速状态...", "Syncing fan control...")

        let loadedGuardian = guardianConfigStore.load()
        self.guardianConfig = loadedGuardian
        let loadedAutomation = customAutomationStore.load()
        self.customAutomation = loadedAutomation
        self.pomodoro = PomodoroState(
            focusMinutes: loadedGuardian.pomodoroFocusMinutes,
            breakMinutes: loadedGuardian.pomodoroBreakMinutes
        )

        let hostId = engine.hostId
        let hostName = engine.hostName

        self.snapshot = PawStatSnapshot(
            hostId: hostId,
            hostName: hostName,
            chipName: engine.chipName,
            timestamp: Int64(Date().timeIntervalSince1970),
            uptimeSeconds: 0,
            petActivityState: .idle,
            cpu: CPUMetrics(totalPercent: 0, pCorePercent: 0, eCorePercent: 0, userPercent: 0, systemPercent: 0),
            gpu: GPUMetrics(utilizationPercent: 0),
            memory: MemoryMetrics(totalBytes: ProcessInfo.processInfo.physicalMemory, usedBytes: 0, activeBytes: 0, wiredBytes: 0, compressedBytes: 0, swapUsedBytes: 0, pressure: .normal),
            power: PowerMetrics(totalWatts: 0, cpuWatts: 0, gpuWatts: 0, aneWatts: 0, todayKwh: 0),
            thermal: ThermalMetrics(socCelsius: 0, fanRpm: 0, thermalState: .nominal),
            network: NetworkMetrics(rxBytesPerSec: 0, txBytesPerSec: 0, lanIp: "127.0.0.1", tailscaleIp: nil),
            volumes: [],
            battery: nil,
            bluetoothDevices: [],
            sensors: [],
            media: .none,
            activeAIApps: [],
            topProcesses: []
        )

        if let savedThemeRaw = UserDefaults.standard.string(forKey: Self.themePrefKey),
           let savedTheme = AppThemePreference(rawValue: savedThemeRaw) {
            self.themePref = savedTheme
        }
        if let savedInkRaw = UserDefaults.standard.string(forKey: Self.menuBarInkPrefKey),
           let savedInk = MenuBarInkMode(rawValue: savedInkRaw) {
            self.menuBarConfig.inkMode = savedInk
        }
        if UserDefaults.standard.object(forKey: Self.menuBarIconOnlyPrefKey) != nil {
            self.menuBarConfig.iconOnlyMode = UserDefaults.standard.bool(forKey: Self.menuBarIconOnlyPrefKey)
        }
        if UserDefaults.standard.object(forKey: Self.menuBarNotchIconOnlyPrefKey) != nil {
            self.menuBarConfig.notchIconOnlyMode = UserDefaults.standard.bool(forKey: Self.menuBarNotchIconOnlyPrefKey)
        }
        if UserDefaults.standard.object(forKey: Self.menuBarSmartAdaptivePrefKey) != nil {
            self.menuBarConfig.smartAdaptiveMode = UserDefaults.standard.bool(forKey: Self.menuBarSmartAdaptivePrefKey)
        }
        if let savedRawItems = UserDefaults.standard.stringArray(forKey: Self.menuBarItemsPrefKey) {
            let parsed = savedRawItems.compactMap { MenuBarItemKind(rawValue: $0) }
            if !parsed.isEmpty {
                self.menuBarConfig.activeMenuBarItems = parsed
            }
        }
        if let savedTz = UserDefaults.standard.string(forKey: Self.worldClockTzPrefKey), !savedTz.isEmpty {
            self.menuBarConfig.worldClockTimeZoneId = savedTz
        }
        if let savedClockLabel = UserDefaults.standard.string(forKey: Self.worldClockLabelPrefKey), !savedClockLabel.isEmpty {
            self.menuBarConfig.worldClockLabel = savedClockLabel
        }
        if UserDefaults.standard.object(forKey: Self.worldClock24hPrefKey) != nil {
            self.menuBarConfig.worldClockUse24Hour = UserDefaults.standard.bool(forKey: Self.worldClock24hPrefKey)
        }
        let savedInterval = UserDefaults.standard.integer(forKey: Self.refreshIntervalPrefKey)
        if savedInterval == 1 || savedInterval == 2 || savedInterval == 5 {
            self.refreshIntervalSeconds = savedInterval
        }
        if let savedQuickData = UserDefaults.standard.data(forKey: Self.quickActionsPrefKey),
           let savedQuick = try? JSONDecoder().decode([QuickActionAppItem].self, from: savedQuickData) {
            self.quickActionApps = savedQuick
        }

        refreshCachedIcons(force: true)
        refreshMenuBarStrip()
        syncFloatingPetVisualModel()
        syncEngineForegroundState()
        syncCustomProcessRulesToEngine()
        refreshFanHelperStatus()
        if let welcomeGreeting {
            showRoomToast(welcomeGreeting)
            petLifeStore.save(petLife)
        }
        if !ProcessInfo.processInfo.arguments.contains("--verify-room-ui") {
            floatingPetController.sync(with: self)
            notchDrawerController.sync(with: self)
            if guardianConfig.ambientSound != .off {
                ambientSoundEngine.setSound(guardianConfig.ambientSound, volume: guardianConfig.ambientVolume)
            }
        }
        startLocalTelemetry()

        let store = self.historyStore
        let fanCtrl = self.fanEngine
        let lifeStore = self.petLifeStore
        let gStore = self.genomeStore
        let guardianStore = self.guardianConfigStore
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            fanCtrl.restoreSystemAuto()
            store.saveNow()
            MainActor.assumeIsolated {
                if let self {
                    self.ambientSoundEngine.stopImmediately()
                    self.floatingPetController.close()
                    self.notchDrawerController.closeCompletely()
                    self.guardianBannerController.close()
                    lifeStore.save(self.petLife)
                    gStore.save(self.genome)
                    guardianStore.save(self.guardianConfig)
                }
            }
        }

        themeChangeObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                MenuBarStripRenderer.invalidateDarkStatusBarCache()
                self.systemIsDark = Self.readSystemIsDark()
                self.refreshMenuBarStrip()
            }
        }

        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.syncActiveScreenNotchState()
                MenuBarStripRenderer.invalidateDarkStatusBarCache()
                self.notchDrawerController.repositionPanelsForCurrentScreen()
                self.refreshMenuBarStrip()
            }
        }

        activeSpaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncActiveScreenNotchState()
            }
        }

        activeAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncActiveScreenNotchState()
            }
        }
    }

    func historySeries(for range: HistoryRange, metric: KeyPath<HistorySample, Double>) -> [Double] {
        historyStore.values(for: range, metric: metric)
    }

    func historyTimestamps(for range: HistoryRange) -> [Int64] {
        historyStore.samples(for: range).map(\.timestamp)
    }

    func historySummary(for range: HistoryRange, metric: KeyPath<HistorySample, Double>) -> (avg: Double, max: Double, min: Double, count: Int) {
        historyStore.summary(for: range, metric: metric)
    }

    func historyBucketCount(for range: HistoryRange) -> Int {
        historyStore.samples(for: range).count
    }

    func coreHistorySeries(at index: Int, fallback: Double) -> [Double] {
        guard index >= 0, index < perCoreHistory.count else {
            return Array(repeating: fallback, count: 28)
        }
        return perCoreHistory[index]
    }

    func displayedProcesses(
        sortBy: ProcessSortMode? = nil,
        grouped: Bool? = nil,
        limit: Int? = nil,
        searchQuery: String = ""
    ) -> [ProcessDisplayRow] {
        let mode = sortBy ?? processSortMode
        let useGrouping = grouped ?? groupProcessesByApp
        let cap = max(1, limit ?? processDisplayLimit)
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let rows: [ProcessDisplayRow]
        if useGrouping {
            let groupedSource = snapshot.groupedProcesses.isEmpty
                ? ProcessMetrics.aggregatedByApp(snapshot.topProcesses, sortBy: mode)
                : GroupedProcessMetric.sorted(snapshot.groupedProcesses, by: mode)
            rows = groupedSource.map { g in
                ProcessDisplayRow(
                    id: "grp-\(g.id)",
                    label: g.label,
                    executableName: g.executableName,
                    pid: g.primaryPid,
                    cpuPercent: g.cpuPercent,
                    memoryBytes: g.memoryBytes,
                    processCount: g.processCount,
                    isGrouped: true
                )
            }
        } else {
            rows = ProcessMetrics.sorted(snapshot.topProcesses, by: mode).map { p in
                ProcessDisplayRow(
                    id: "pid-\(p.pid)",
                    label: p.label,
                    executableName: p.name,
                    pid: p.pid,
                    cpuPercent: p.cpuPercent,
                    memoryBytes: p.memoryBytes,
                    processCount: 1,
                    isGrouped: false
                )
            }
        }

        let filtered: [ProcessDisplayRow]
        if query.isEmpty {
            filtered = rows
        } else {
            filtered = rows.filter { row in
                row.label.lowercased().contains(query)
                    || row.executableName.lowercased().contains(query)
                    || String(row.pid).contains(query)
            }
        }

        return Array(filtered.prefix(cap))
    }

    var activeFanTargetPercent: Double {
        switch fanControlState.mode {
        case .auto:
            guard !snapshot.fans.isEmpty else { return 0 }
            let avg = snapshot.fans.map(\.speedPercent).reduce(0, +) / Double(snapshot.fans.count)
            return avg
        case .manual:
            return fanControlState.manualPercent
        case .curve:
            return fanEngine.evaluateCurvePercent(
                tempCelsius: snapshot.thermal.socCelsius,
                points: fanControlState.curvePoints
            )
        }
    }

    private func syncFanHelperStatus(fromReady ready: Bool) {
        guard fanHelperStatus != .installing && fanHelperStatus != .uninstalling else { return }
        if ready {
            if case .installedReady = fanHelperStatus { return }
            fanHelperStatus = fanEngine.helperClient.probeStatus()
        } else {
            if fanHelperStatus != .notInstalled {
                fanHelperStatus = .notInstalled
            }
        }
    }

    func applyFanControlPolicy(persist: Bool) {
        let result = fanEngine.apply(
            state: fanControlState,
            currentTempCelsius: snapshot.thermal.socCelsius,
            fans: snapshot.fans
        )
        snapshot.fans = result.updatedFans
        fanStatusMessage = result.statusMessage
        syncFanHelperStatus(fromReady: result.helperReady)
        if persist {
            var stateToSave = fanControlState
            stateToSave.writeStatusMessage = result.statusMessage
            fanEngine.save(stateToSave)
        }
    }

    func applyFanCurvePreset(_ preset: FanCurvePreset) {
        var next = fanControlState
        next.mode = .curve
        next.curvePoints = preset.points
        fanControlState = next
    }

    func refreshFanHelperStatus() {
        let status = fanEngine.helperClient.probeStatus()
        fanHelperStatus = status
        if case .installedReady = status, !snapshot.fans.isEmpty {
            fanEngine.invalidateDispatchCache()
            applyFanControlPolicy(persist: false)
        }
    }

    func installFanHelper() {
        guard fanHelperStatus != .installing && fanHelperStatus != .uninstalling else { return }
        fanHelperStatus = .installing
        fanHelperNotice = nil
        Task {
            let outcome = await fanEngine.helperClient.installHelper()
            switch outcome {
            case .installed:
                self.fanHelperStatus = self.fanEngine.helperClient.probeStatus()
                self.fanHelperNotice = nil
                self.fanEngine.invalidateDispatchCache()
                self.applyFanControlPolicy(persist: true)
            case .cancelled:
                self.fanHelperStatus = self.fanEngine.helperClient.probeStatus()
                self.fanHelperNotice = nil
            case .binaryNotFound(let msg), .failed(let msg):
                self.fanHelperStatus = self.fanEngine.helperClient.probeStatus()
                self.fanHelperNotice = msg
            case .uninstalled:
                self.fanHelperStatus = .notInstalled
            }
        }
    }

    func uninstallFanHelper() {
        guard fanHelperStatus != .installing && fanHelperStatus != .uninstalling else { return }
        fanHelperStatus = .uninstalling
        fanHelperNotice = nil
        Task {
            let outcome = await fanEngine.helperClient.uninstallHelper()
            switch outcome {
            case .uninstalled:
                self.fanHelperStatus = .notInstalled
                self.fanHelperNotice = nil
                self.fanEngine.invalidateDispatchCache()
                var next = self.fanControlState
                next.mode = .auto
                self.fanControlState = next
            case .cancelled:
                self.fanHelperStatus = self.fanEngine.helperClient.probeStatus()
            case .binaryNotFound(let msg), .failed(let msg):
                self.fanHelperStatus = self.fanEngine.helperClient.probeStatus()
                self.fanHelperNotice = msg
            case .installed:
                self.fanHelperStatus = self.fanEngine.helperClient.probeStatus()
            }
        }
    }

    func updateFanCurvePoint(id: Int, tempCelsius: Double, speedPercent: Double) {
        var points = fanControlState.curvePoints.sorted { lhs, rhs in
            if lhs.tempCelsius == rhs.tempCelsius { return lhs.id < rhs.id }
            return lhs.tempCelsius < rhs.tempCelsius
        }
        guard let idx = points.firstIndex(where: { $0.id == id }) else { return }
        let minTemp = idx > 0 ? points[idx - 1].tempCelsius + 3.0 : 30.0
        let maxTemp = idx < points.count - 1 ? points[idx + 1].tempCelsius - 3.0 : 100.0
        let clampedTemp = round(min(maxTemp, max(minTemp, tempCelsius)))
        let clampedSpeed = round(min(100.0, max(0.0, speedPercent)))
        points[idx].tempCelsius = clampedTemp
        points[idx].speedPercent = clampedSpeed

        var next = fanControlState
        next.mode = .curve
        next.curvePoints = points
        fanControlState = next
    }

    var effectiveIsDark: Bool {
        switch themePref {
        case .dark: return true
        case .light: return false
        case .system: return systemIsDark
        }
    }

    var effectiveColorScheme: ColorScheme {
        effectiveIsDark ? .dark : .light
    }

    func resolvedTheme(systemScheme: ColorScheme) -> PawTheme {
        PawTheme(isDark: effectiveIsDark)
    }

    var todayCostFormatted: String {
        let cost = max(0.01, (snapshot.power.todayKwh + 0.12) * electricityPrice)
        return String(format: "¥%.2f", cost)
    }

    func refreshCachedIcons(force: Bool = false) {
        let state = snapshot.petActivityState
        guard force || genome != lastIconGenome || state != lastIconActivityState else { return }
        lastIconGenome = genome
        lastIconActivityState = state
        lastIconOnlyStripKey = ""

        if let cg = DutyBadgeRenderer.renderRoundedCGImage(genome: genome, state: state, pixelSize: 72, cornerRadiusRatio: 0.24) {
            self.cachedRoundedBadgeCG = cg
            let img = NSImage(cgImage: cg, size: NSSize(width: 18, height: 18))
            img.isTemplate = false
            self.menuBarModel.petImage = img
        }
        if let dockCG = DutyBadgeRenderer.renderMacOSAppIconCGImage(genome: genome, state: state, pixelSize: 512) {
            let icon = NSImage(cgImage: dockCG, size: NSSize(width: 256, height: 256))
            icon.isTemplate = false
            NSApp?.applicationIconImage = icon
        }
    }

    var resolvedMenuBarUseLightInk: Bool {
        switch menuBarConfig.inkMode {
        case .auto:
            return MenuBarStripRenderer.detectIsDarkStatusBar()
        case .light:
            return true
        case .dark:
            return false
        }
    }

    func syncActiveScreenNotchState() {
        let notched = MenuBarStripRenderer.detectIsActiveScreenNotched()
        if isPrimaryScreenNotched != notched {
            isPrimaryScreenNotched = notched
            refreshMenuBarStrip()
        }
    }

    func refreshMenuBarStrip() {
        if menuBarConfig.notchIconOnlyMode {
            let notched = MenuBarStripRenderer.detectIsActiveScreenNotched()
            if isPrimaryScreenNotched != notched {
                isPrimaryScreenNotched = notched
            }
        }
        let liveTag = effectiveMenuBarLiveTag
        let isDarkBar = resolvedMenuBarUseLightInk
        let effectiveIconOnly = isEffectiveMenuBarIconOnly
        let showMicroBar = menuBarConfig.smartAdaptiveMode
        if effectiveIconOnly && liveTag == nil && !showMicroBar {
            let key = "\(isDarkBar)-\(lastIconActivityState?.rawValue ?? "")-\(genome.petId)-\(genome.name)"
            if key == lastIconOnlyStripKey, menuBarModel.stripImage != nil {
                return
            }
            lastIconOnlyStripKey = key
        } else {
            lastIconOnlyStripKey = ""
        }
        let rendered = MenuBarStripRenderer.renderStrip(
            snapshot: snapshot,
            petBadgeCG: cachedRoundedBadgeCG,
            config: menuBarConfig,
            isDarkBar: isDarkBar,
            liveActivityTag: liveTag,
            effectiveIconOnly: effectiveIconOnly,
            showMicroStatusBar: showMicroBar
        )
        if self.menuBarModel.stripImage !== rendered {
            self.menuBarModel.stripImage = rendered
        }
    }

    func renderPreviewStrip(isDarkBar: Bool) -> NSImage {
        if isDarkBar == resolvedMenuBarUseLightInk, let live = menuBarModel.stripImage {
            return live
        }
        return MenuBarStripRenderer.renderStrip(
            snapshot: snapshot,
            petBadgeCG: cachedRoundedBadgeCG,
            config: menuBarConfig,
            isDarkBar: isDarkBar,
            liveActivityTag: effectiveMenuBarLiveTag,
            useCache: true,
            effectiveIconOnly: isEffectiveMenuBarIconOnly,
            showMicroStatusBar: menuBarConfig.smartAdaptiveMode
        )
    }

    func setMainWindowVisible(_ visible: Bool) {
        guard isMainWindowVisible != visible else { return }
        isMainWindowVisible = visible
        syncEngineForegroundState()
    }

    func setMainWindowSelectedTab(_ tab: MainWindowTab) {
        guard mainWindowSelectedTab != tab else { return }
        mainWindowSelectedTab = tab
        syncEngineForegroundState()
    }

    func setPopoverVisible(_ visible: Bool) {
        guard isPopoverVisibleState != visible else { return }
        isPopoverVisibleState = visible
        syncEngineForegroundState()
    }

    func setNotchDrawerVisible(_ visible: Bool) {
        guard isNotchDrawerVisibleState != visible else { return }
        isNotchDrawerVisibleState = visible
        syncEngineForegroundState()
    }

    private func syncEngineForegroundState() {
        let active = isMainWindowVisible || isPopoverVisibleState || isNotchDrawerVisibleState
        let detailed = isPopoverVisibleState || (isMainWindowVisible && mainWindowSelectedTab == .hardware)
        let activeChanged = (lastReportedForegroundActive != active)
        let detailedChanged = (lastReportedDetailedMonitorVisible != detailed)
        guard activeChanged || detailedChanged else { return }
        lastReportedForegroundActive = active
        lastReportedDetailedMonitorVisible = detailed
        let eng = engine
        Task {
            if activeChanged {
                await eng.setForegroundActive(active)
            }
            if detailedChanged {
                await eng.setDetailedMonitorVisible(detailed)
            }
        }
    }

    func syncFloatingPetVisualModel() {
        let enabled = guardianConfig.floatingPetEnabled
        let act = snapshot.petActivityState
        let trackCPU = (act == .aiCoding || act == .heavyBuild)
        let next = FloatingPetVisualState(
            floatingPetEnabled: enabled,
            floatingPetMode: guardianConfig.floatingPetMode,
            floatingPetHovered: enabled && floatingPetHovered,
            genome: genome,
            petActivityState: act,
            shouldPetWearHeadphones: shouldPetWearHeadphones,
            isPetBreakSleeping: isPetBreakSleeping,
            isPetCelebrating: isPetCelebrating,
            isFocusActive: pomodoro.isFocusingActive,
            pomodoroLabel: (pomodoro.isFocusingActive || isPetBreakSleeping) ? pomodoro.formattedRemaining : "",
            activeMusicAppName: activeMusicAppName,
            ambientSound: guardianConfig.ambientSound,
            roundedTempC: enabled ? Int(round(snapshot.thermal.socCelsius)) : 0,
            roundedWatts: enabled ? Int(round(snapshot.power.totalWatts)) : 0,
            roundedCPUPercent: (enabled && trackCPU) ? Int(round(snapshot.cpu.totalPercent)) : 0
        )
        floatingPetModel.applyIfChanged(next)
    }

    func cyclePresetPet() {
        let all = PetGenome.allPresets
        guard let idx = all.firstIndex(where: { $0.petId == genome.petId }) else {
            genome = .orangeCat
            return
        }
        genome = all[(idx + 1) % all.count]
    }

    func refreshLocalizedStateAfterLanguageChange() {
        lastIconOnlyStripKey = ""
        if !snapshot.fans.isEmpty {
            applyFanControlPolicy(persist: false)
        } else {
            fanStatusMessage = fanControlState.mode == .auto
                ? L("系统自动温控", "System Auto")
                : L("正在同步风扇控速状态...", "Syncing fan control...")
        }
        roomInteractionToast = nil
        fanHelperNotice = nil
        aiStudioStatusMessage = nil
        currentNarrative = ""
        refreshMenuBarStrip()
        syncFloatingPetVisualModel()
    }

    func resetGenomeToPreset(_ preset: PetGenome) {
        genome = preset
        genomeSaveTask?.cancel()
        genomeStore.save(preset)
        showRoomToast(L("已切换宠物预设 · \(preset.name)", "Switched pet preset · \(preset.name)"))
    }

    private func scheduleGenomeSave() {
        genomeSaveTask?.cancel()
        let snapshotGenome = genome
        let store = genomeStore
        genomeSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            store.save(snapshotGenome)
        }
    }

    // MARK: - Cozy Interactive Room, Career Progression, Shop & Weekly Report

    func setRoomTheme(_ theme: RoomTheme) {
        selectOrPurchaseTheme(theme)
    }

    func selectOrPurchaseTheme(_ theme: RoomTheme) {
        let wasUnlocked = petLife.unlockedThemeRawValues.contains(theme.rawValue) || theme.unlockCost == 0
        if petLife.purchaseTheme(theme) {
            if theme == .midnightDesk && petLife.room.lampMode == .off {
                petLife.room.lampMode = .warm
            }
            if !wasUnlocked {
                showRoomToast(L(
                    "已解锁并切换房间主题「\(theme.displayName)」（-\(theme.unlockCost) 小鱼干币）",
                    "Unlocked & applied \"\(theme.displayName)\" (-\(theme.unlockCost) PawCoins)"
                ))
            }
            evaluateAndAnnounceBadges()
            petLifeStore.save(petLife)
        } else {
            showRoomToast(L(
                "解锁「\(theme.displayName)」需要 \(theme.unlockCost) 枚小鱼干币（当前 \(petLife.pawCoins) 枚）",
                "Unlocking \"\(theme.displayName)\" needs \(theme.unlockCost) PawCoins (you have \(petLife.pawCoins))"
            ))
        }
    }

    func purchaseOrEquipDecor(_ itemId: String) {
        guard let item = RoomDecorItem.item(id: itemId) else { return }
        let wasOwned = petLife.ownedDecorIds.contains(item.id) || item.cost == 0
        if petLife.purchaseDecor(itemId, equip: true) {
            if wasOwned {
                showRoomToast(L(
                    "已将「\(item.name)」摆放到\(item.slot.displayName)",
                    "Placed \"\(item.name)\" on \(item.slot.displayName)"
                ))
            } else {
                showRoomToast(L(
                    "已解锁并摆上「\(item.name)」（-\(item.cost) 小鱼干币）",
                    "Unlocked & placed \"\(item.name)\" (-\(item.cost) PawCoins)"
                ))
            }
            evaluateAndAnnounceBadges()
            petLifeStore.save(petLife)
        } else {
            showRoomToast(L(
                "解锁「\(item.name)」需要 \(item.cost) 枚小鱼干币（当前 \(petLife.pawCoins) 枚）",
                "Unlocking \"\(item.name)\" needs \(item.cost) PawCoins (you have \(petLife.pawCoins))"
            ))
        }
    }

    func togglePinBadge(_ badgeId: String) {
        guard petLife.unlockedBadgeIds.contains(badgeId),
              let badge = PawBadgeDefinition.badge(id: badgeId) else { return }
        let wasPinned = petLife.pinnedBadgeIds.contains(badgeId)
        if !wasPinned && petLife.pinnedBadgeIds.count >= 3 {
            showRoomToast(L(
                "暖屋墙面勋章框最多展示 3 枚，请先取消展示其中一枚",
                "Room wall displays up to 3 badges — unpin one first"
            ))
            return
        }
        petLife.togglePinBadge(badgeId)
        petLifeStore.save(petLife)
        showRoomToast(wasPinned
            ? L("已从墙面取下「\(badge.name)」", "Unpinned \"\(badge.name)\" from wall")
            : L("已将「\(badge.name)」挂上暖屋墙面", "Pinned \"\(badge.name)\" to room wall")
        )
    }

    func setCustomRoomTint(wall: String?, floor: String?, lamp: String?) {
        petLife.room.customWallTintHex = wall
        petLife.room.customFloorTintHex = floor
        petLife.room.customLampAccentHex = lamp
        petLifeStore.save(petLife)
    }

    func resetCustomRoomTints() {
        petLife.room.customWallTintHex = nil
        petLife.room.customFloorTintHex = nil
        petLife.room.customLampAccentHex = nil
        petLifeStore.save(petLife)
        showRoomToast(L("已恢复房间默认主题色温", "Restored default room color palette"))
    }

    func buildWeeklyReport() -> WeeklyDutyReport {
        WeeklyDutyReport.build(
            from: historyStore,
            life: petLife,
            genome: genome,
            snapshot: snapshot,
            electricityPrice: electricityPrice
        )
    }

    func renderWeeklyReportImage() -> CGImage? {
        let report = buildWeeklyReport()
        let pinned = petLife.pinnedBadgeIds.compactMap { PawBadgeDefinition.badge(id: $0) }
        return WeeklyReportImageRenderer.renderCGImage(
            report: report,
            genome: genome,
            pinnedBadges: pinned,
            width: 960,
            height: 1200
        )
    }

    func exportWeeklyReportPNG() {
        guard let cgImage = renderWeeklyReportImage() else {
            showRoomToast(L("生成每周值班报图片失败", "Failed to render weekly report image"))
            return
        }
        let panel = NSSavePanel()
        panel.title = L("导出 PawStat 每周值班报", "Export PawStat Weekly Duty Report")
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        let safeName = genome.name.replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "PawStat-WeeklyReport-\(safeName).png"

        if panel.runModal() == .OK, let url = panel.url {
            let rep = NSBitmapImageRep(cgImage: cgImage)
            if let pngData = rep.representation(using: .png, properties: [:]) {
                do {
                    try pngData.write(to: url, options: [.atomic])
                    showRoomToast(L("已保存每周值班报 PNG：\(url.lastPathComponent)", "Saved weekly report PNG: \(url.lastPathComponent)"))
                } catch {
                    showRoomToast(L("保存失败：\(error.localizedDescription)", "Save failed: \(error.localizedDescription)"))
                }
            }
        }
    }

    func copyWeeklyReportImage() {
        guard let cgImage = renderWeeklyReportImage() else {
            showRoomToast(L("生成每周值班报图片失败", "Failed to render weekly report image"))
            return
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        let pb = NSPasteboard.general
        pb.clearContents()
        if let pngData = rep.representation(using: .png, properties: [:]) {
            pb.setData(pngData, forType: .png)
        }
        let nsImg = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
        pb.writeObjects([nsImg])
        showRoomToast(L("已复制每周值班报高清卡片到剪贴板", "Copied weekly report card to clipboard"))
    }

    func buildMonthlyReport() -> MonthlyBattleReport {
        MonthlyBattleReport.build(
            from: historyStore,
            life: petLife,
            genome: genome,
            snapshot: snapshot,
            electricityPrice: electricityPrice
        )
    }

    func renderMonthlyReportImage() -> CGImage? {
        let report = buildMonthlyReport()
        let pinned = petLife.pinnedBadgeIds.compactMap { PawBadgeDefinition.badge(id: $0) }
        return MonthlyReportImageRenderer.renderCGImage(
            report: report,
            genome: genome,
            pinnedBadges: pinned,
            width: 960,
            height: 1320
        )
    }

    func exportMonthlyReportPNG() {
        guard let cgImage = renderMonthlyReportImage() else {
            showRoomToast(L("生成 30 天月度战绩长图失败", "Failed to render 30-day report image"))
            return
        }
        let panel = NSSavePanel()
        panel.title = L("导出 PawStat 30 天月度战绩长图", "Export PawStat 30-Day Report")
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        let safeName = genome.name.replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "PawStat-MonthlyBattleReport-\(safeName).png"

        if panel.runModal() == .OK, let url = panel.url {
            let rep = NSBitmapImageRep(cgImage: cgImage)
            if let pngData = rep.representation(using: .png, properties: [:]) {
                do {
                    try pngData.write(to: url, options: [.atomic])
                    showRoomToast(L("已保存 30 天月度战绩长图 PNG：\(url.lastPathComponent)", "Saved 30-day report PNG: \(url.lastPathComponent)"))
                } catch {
                    showRoomToast(L("保存失败：\(error.localizedDescription)", "Save failed: \(error.localizedDescription)"))
                }
            }
        }
    }

    func copyMonthlyReportImage() {
        guard let cgImage = renderMonthlyReportImage() else {
            showRoomToast(L("生成 30 天月度战绩长图失败", "Failed to render 30-day report image"))
            return
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        let pb = NSPasteboard.general
        pb.clearContents()
        if let pngData = rep.representation(using: .png, properties: [:]) {
            pb.setData(pngData, forType: .png)
        }
        let nsImg = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
        pb.writeObjects([nsImg])
        showRoomToast(L("已复制 30 天月度战绩高清长图到剪贴板", "Copied 30-day report image to clipboard"))
    }

    // MARK: - Custom Process Rules & Pet Bubble Quotes

    private func persistCustomAutomationAndSync() {
        customAutomationStore.save(customAutomation)
        syncCustomProcessRulesToEngine()
    }

    private func syncCustomProcessRulesToEngine() {
        let rules = customAutomation.processRules
        let eng = engine
        Task {
            await eng.setCustomProcessRules(rules)
        }
    }

    func addCustomProcessRule(_ rule: CustomProcessRule) {
        let kw = rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return }
        var next = customAutomation
        next.processRules.removeAll { $0.id == rule.id || $0.keyword.caseInsensitiveCompare(kw) == .orderedSame }
        next.processRules.insert(rule, at: 0)
        customAutomation = next
        persistCustomAutomationAndSync()
        showRoomToast(L("已添加进程规则「\(rule.displayName)」", "Added process rule \"\(rule.displayName)\""))
    }

    func toggleCustomProcessRule(id: String) {
        var next = customAutomation
        guard let idx = next.processRules.firstIndex(where: { $0.id == id }) else { return }
        next.processRules[idx].isEnabled.toggle()
        customAutomation = next
        persistCustomAutomationAndSync()
    }

    func deleteCustomProcessRule(id: String) {
        var next = customAutomation
        next.processRules.removeAll { $0.id == id }
        customAutomation = next
        persistCustomAutomationAndSync()
    }

    func addCustomPetQuote(_ quote: CustomPetQuote) {
        let text = quote.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var next = customAutomation
        next.petQuotes.insert(
            CustomPetQuote(id: quote.id, triggerState: quote.triggerState, text: text, isEnabled: quote.isEnabled),
            at: 0
        )
        customAutomation = next
        persistCustomAutomationAndSync()
        showRoomToast(L("已添加宠物气泡台词", "Added pet speech quote"))
    }

    func toggleCustomPetQuote(id: String) {
        var next = customAutomation
        guard let idx = next.petQuotes.firstIndex(where: { $0.id == id }) else { return }
        next.petQuotes[idx].isEnabled.toggle()
        customAutomation = next
        persistCustomAutomationAndSync()
    }

    func deleteCustomPetQuote(id: String) {
        var next = customAutomation
        next.petQuotes.removeAll { $0.id == id }
        customAutomation = next
        persistCustomAutomationAndSync()
    }

    func triggerCustomQuotePreview(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        currentNarrative = trimmed
        showRoomToast(L("💬 \(genome.name)：\(trimmed)", "💬 \(genome.name): \(trimmed)"))
    }

    func previewCustomProcessRule(_ rule: CustomProcessRule) {
        let bubble = (rule.customBubbleText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? rule.customBubbleText!.trimmingCharacters(in: .whitespacesAndNewlines)
            : L(
                "检测到 \(rule.displayName)，切换至「\(rule.targetState.displayName)」状态！",
                "Detected \(rule.displayName) — switching to \"\(rule.targetState.displayName)\"!"
            )
        currentNarrative = bubble
        randomActionNonce += 1
        showRoomToast(L("💬 \(genome.name)：\(bubble)", "💬 \(genome.name): \(bubble)"))
    }

    private func clampLifeStat(_ value: Double) -> Double {
        min(100.0, max(0.0, value))
    }

    private func evaluateAndAnnounceBadges() {
        let newlyUnlocked = petLife.evaluateBadges(petName: genome.name)
        if !newlyUnlocked.isEmpty {
            let names = newlyUnlocked.map(\.name).joined(separator: L("、", ", "))
            let totalReward = newlyUnlocked.map(\.rewardCoins).reduce(0, +)
            showRoomToast(L(
                "解锁新勋章 · \(names)（+\(totalReward) 小鱼干币）",
                "Badge unlocked · \(names) (+\(totalReward) PawCoins)"
            ))
        }
    }

    func setRoomSkyMode(_ skyMode: RoomSkyMode) {
        petLife.room.skyMode = skyMode
        nightMode = (skyMode == .night)
        petLifeStore.save(petLife)
    }

    func setRoomWeather(_ weather: RoomWeather) {
        petLife.room.weather = weather
        petLifeStore.save(petLife)
    }

    func toggleNightMode() {
        let currentlyNight = nightMode || petLife.room.skyMode == .night
        if currentlyNight {
            nightMode = false
            petLife.room.skyMode = RoomSkyMode.auto.resolvedSky() == .night ? .afternoon : .auto
        } else {
            nightMode = true
            petLife.room.skyMode = .night
            if petLife.room.lampMode == .off {
                petLife.room.lampMode = .warm
            }
        }
        petLifeStore.save(petLife)
    }

    func showRoomToast(_ text: String) {
        toastClearTask?.cancel()
        roomInteractionToast = text
        toastClearTask = Task {
            try? await Task.sleep(for: .milliseconds(2400))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self.roomInteractionToast == text {
                    self.roomInteractionToast = nil
                }
            }
        }
    }

    private static let clockTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    func handleRoomPropInteraction(_ prop: RoomPropKind) {
        switch prop {
        case .deskLamp:
            let leftDecorId = petLife.room.decorItem(for: .leftDesk).id
            switch leftDecorId {
            case "decor_pixel_clock":
                let timeStr = Self.clockTimeFormatter.string(from: Date())
                showRoomToast(L(
                    "翻页像素钟 · 现在 \(timeStr)，累计已陪伴值班 \(petLife.totalCompanionMinutes) 分钟",
                    "Pixel Flip Clock · \(timeStr) · \(petLife.totalCompanionMinutes) min on duty"
                ))
            case "decor_mini_fan":
                showRoomToast(L(
                    String(format: "复古小风扇 · 呼呼吹出清凉微风，SoC 当前 %.0f°C", snapshot.thermal.socCelsius),
                    String(format: "Retro Mini Fan · Cool breeze · SoC %.0f°C", snapshot.thermal.socCelsius)
                ))
            default:
                petLife.room.lampMode = petLife.room.lampMode.next()
                showRoomToast(L(
                    "黄铜台灯 · 已切换为「\(petLife.room.lampMode.displayName)」",
                    "Brass Desk Lamp · \(petLife.room.lampMode.displayName)"
                ))
            }
        case .coffeeStation:
            petLife.room.coffeeBrewingTicks = 120
            petLife.coffeesDrunk += 1
            petLife.focus = clampLifeStat(petLife.focus + 6)
            petLife.gainXP(15, coins: 3, moodDelta: 6, energyDelta: 12, bondDelta: 3)
            let drink = petLife.room.theme == .matchaTea
                ? L("热抹茶", "Hot Matcha")
                : L("手冲热咖啡", "Pour-Over Coffee")
            showRoomToast(L(
                "\(drink)已泡好，\(genome.name) 闻香跑过来了 · XP +15",
                "\(drink) is ready — \(genome.name) trotted over · XP +15"
            ))
        case .window:
            petLife.room.blindsClosed.toggle()
            showRoomToast(L(
                "观景窗百叶帘 · \(petLife.room.blindsClosed ? "已拉上" : "已打开")",
                "Window Blinds · \(petLife.room.blindsClosed ? "Closed" : "Open")"
            ))
        case .plant:
            petLife.room.plantStage = (petLife.room.plantStage + 1) % 4
            petLife.plantsWatered += 1
            petLife.focus = clampLifeStat(petLife.focus + 2)
            petLife.gainXP(10, coins: 2, moodDelta: 4, bondDelta: 2)
            let stageNames = [
                L("新嫩芽", "Fresh Sprout"),
                L("抽绿叶", "Leafy Growth"),
                L("结花苞", "Budding"),
                L("盛开花朵", "Full Bloom")
            ]
            let stageName = stageNames[min(3, max(0, petLife.room.plantStage))]
            showRoomToast(L(
                "给盆栽浇水 · \(stageName)！XP +10",
                "Watered plant · \(stageName)! XP +10"
            ))
        case .vinylPlayer:
            let wasSpinning = petLife.room.vinylSpinning
            petLife.room.vinylSpinning.toggle()
            vinylAutoLinked = false
            petLife.focus = clampLifeStat(petLife.focus + 4)
            petLife.gainXP(8, moodDelta: 5)
            let shelfMidName = petLife.room.decorItem(for: .shelfMid).name

            if wasSpinning && !petLife.room.vinylSpinning {
                if let playingApp = activeMusicAppName {
                    lastControlledMusicAppName = playingApp
                    let res = MediaPlaybackController.setMusicPlayback(playing: false, appName: playingApp)
                    switch res {
                    case .succeeded(let app):
                        showRoomToast(L(
                            "已反向暂停「\(app)」· 唱机停转，\(genome.name) 摘下耳机",
                            "Paused \"\(app)\" · Turntable stopped, \(genome.name) took off headphones"
                        ))
                    case .needsAccessibilityPermission(let app):
                        showRoomToast(L(
                            "已暂停暖屋唱机（在「守护专注」授权辅助功能后即可反向控制 \(app)）",
                            "Paused room turntable (grant Accessibility in Guardian & Focus to control \(app))"
                        ))
                    case .noActivePlayer:
                        showRoomToast(L(
                            "\(shelfMidName) · 已暂停，\(genome.name) 摘下耳机",
                            "\(shelfMidName) · Paused, \(genome.name) took off headphones"
                        ))
                    }
                } else {
                    showRoomToast(L(
                        "\(shelfMidName) · 已暂停，\(genome.name) 摘下耳机",
                        "\(shelfMidName) · Paused, \(genome.name) took off headphones"
                    ))
                }
            } else {
                if activeMusicAppName == nil, let prevApp = lastControlledMusicAppName {
                    let res = MediaPlaybackController.setMusicPlayback(playing: true, appName: prevApp)
                    switch res {
                    case .succeeded(let app):
                        showRoomToast(L(
                            "已恢复播放「\(app)」· \(genome.name) 戴上耳机跟着节奏摇摆 ♫",
                            "Resumed \"\(app)\" · \(genome.name) put on headphones ♫"
                        ))
                    case .needsAccessibilityPermission, .noActivePlayer:
                        showRoomToast(L(
                            "\(shelfMidName) · 开启播放，\(genome.name) 戴上耳机跟着节奏摇摆 ♫",
                            "\(shelfMidName) · Playing, \(genome.name) put on headphones ♫"
                        ))
                    }
                } else {
                    showRoomToast(L(
                        "\(shelfMidName) · 开启播放，\(genome.name) 戴上耳机跟着节奏摇摆 ♫",
                        "\(shelfMidName) · Playing, \(genome.name) put on headphones ♫"
                    ))
                }
            }
        case .toyBall:
            petLife.ballsChased += 1
            petLife.gainXP(12, coins: 2, moodDelta: 8, energyDelta: -2, bondDelta: 4)
            showRoomToast(L(
                "\(genome.name) 冲下桌追扑毛线球！XP +12",
                "\(genome.name) dashed after the yarn ball! XP +12"
            ))
        case .catPerch:
            petLife.gainXP(6, moodDelta: 3)
            if petLife.room.decorItem(for: .shelfTop).id == "decor_succulent_row" {
                showRoomToast(L(
                    "\(genome.name) 跳上书架闻了闻多肉小排盆 · XP +6",
                    "\(genome.name) hopped up to sniff the succulents · XP +6"
                ))
            } else {
                showRoomToast(L(
                    "\(genome.name) 跳进藤编软垫猫窝蜷成团准备打盹 · XP +6",
                    "\(genome.name) curled up in the woven cat bed for a nap · XP +6"
                ))
            }
        case .deskMac:
            petLife.focus = clampLifeStat(petLife.focus + 5)
            petLife.gainXP(5)
            showRoomToast(L(
                "轻敲书桌 · 呼唤 \(genome.name) 上桌陪伴 · XP +5",
                "Tapped the desk · Calling \(genome.name) up to join you · XP +5"
            ))
        case .badgeWall:
            showRoomToast(RoomPropKind.badgeWallHoverHint(pinnedIds: petLife.pinnedBadgeIds))
        }
        evaluateAndAnnounceBadges()
        petLifeStore.save(petLife)
    }

    func handlePetPetted() {
        petLife.petsCount += 1
        petLife.gainXP(8, coins: 1, moodDelta: 6, bondDelta: 3)
        showRoomToast(L(
            "轻抚了 \(genome.name) · 亲密 +3 · XP +8",
            "Petted \(genome.name) · Bond +3 · XP +8"
        ))
        evaluateAndAnnounceBadges()
        petLifeStore.save(petLife)
    }

    func handlePetDropped(_ zone: RoomZone) {
        petLife.gainXP(5, moodDelta: 4, bondDelta: 2)
        showRoomToast(L(
            "把 \(genome.name) 放到了「\(zone.displayName)」· XP +5",
            "Placed \(genome.name) on \"\(zone.displayName)\" · XP +5"
        ))
        evaluateAndAnnounceBadges()
        petLifeStore.save(petLife)
    }

    func triggerBrewCoffee() {
        coffeeActionNonce += 1
        handleRoomPropInteraction(.coffeeStation)
    }

    func triggerKickBall() {
        ballActionNonce += 1
        handleRoomPropInteraction(.toyBall)
    }

    func triggerRandomEventSurprise() {
        randomEventActionNonce += 1
        showRoomToast(L(
            "房间里悄悄出现了一个随机奇遇，点击互动拿奖励 ✨",
            "A surprise event appeared in the room — click to interact ✨"
        ))
    }

    func handleRandomEventInteraction(_ kind: RoomRandomEventKind) {
        petLife.randomEventsCompleted += 1
        petLife.focus = clampLifeStat(petLife.focus + 3)
        switch kind {
        case .butterfly:
            petLife.gainXP(12, coins: 3, moodDelta: 7, bondDelta: 3)
            showRoomToast(L(
                "和 \(genome.name) 一起捕捉了迷路小蝴蝶 🦋 · 鱼干 +3 · XP +12",
                "Caught a wandering butterfly with \(genome.name) 🦋 · +3 Coins · XP +12"
            ))
        case .windowBird:
            petLife.gainXP(10, coins: 2, moodDelta: 6, bondDelta: 2)
            showRoomToast(L(
                "窗边小肥啾唱了首歌并留下幸运羽毛 🐦 · 鱼干 +2 · XP +10",
                "A plump window bird sang and left a lucky feather 🐦 · +2 Coins · XP +10"
            ))
        case .mysteryParcel:
            petLife.gainXP(15, coins: 5, moodDelta: 9, bondDelta: 4)
            let surprise = genome.species == .cat
                ? L("钻进了快递纸箱探头探脑", "hopped right into the cardboard box")
                : L("拆出了一根超大骨头啃得超香", "unboxed a giant chew bone")
            showRoomToast(L(
                "拆开神秘快递盒！\(genome.name) \(surprise) 📦 · 鱼干 +5 · XP +15",
                "Opened the mystery parcel! \(genome.name) \(surprise) 📦 · +5 Coins · XP +15"
            ))
        case .sunbeamSpot:
            petLife.gainXP(10, coins: 2, moodDelta: 8, energyDelta: 8, bondDelta: 2)
            showRoomToast(L(
                "和 \(genome.name) 一起在暖阳金光斑里打滚晒太阳 ☀️ · 心情 +8 · XP +10",
                "Basked in the golden sunbeam with \(genome.name) ☀️ · Mood +8 · XP +10"
            ))
        case .laserDot:
            petLife.gainXP(12, coins: 3, moodDelta: 8, bondDelta: 3)
            showRoomToast(L(
                "成功按住了满屋乱窜的小红点！\(genome.name) 兴奋极了 · 鱼干 +3 · XP +12",
                "Pounced on the runaway laser dot! \(genome.name) is thrilled · +3 Coins · XP +12"
            ))
        }
        petLife.appendDiary(
            category: .interaction,
            title: L("暖屋奇遇 · \(kind.displayName)", "Room Event · \(kind.displayName)"),
            detail: L(
                "和 \(genome.name) 完成了「\(kind.displayName)」互动奇遇。",
                "Completed \"\(kind.displayName)\" event with \(genome.name)."
            ),
            symbol: "sparkles"
        )
        evaluateAndAnnounceBadges()
        petLifeStore.save(petLife)
    }

    func startLocalTelemetry() {
        pollingTask?.cancel()
        let interval = max(1, refreshIntervalSeconds)
        pollingTask = Task {
            while !Task.isCancelled {
                // Single background-thread capture returning both telemetry snapshot & CoreAudio active music app (0ms main-thread CoreAudio IPC!)
                var (snap, detectedMusicAppName) = await engine.captureSnapshotWithMusic()
                let fanResult = self.fanEngine.apply(
                    state: self.fanControlState,
                    currentTempCelsius: snap.thermal.socCelsius,
                    fans: snap.fans
                )
                snap.fans = fanResult.updatedFans
                if self.fanStatusMessage != fanResult.statusMessage {
                    self.fanStatusMessage = fanResult.statusMessage
                }
                self.syncFanHelperStatus(fromReady: fanResult.helperReady)
                self.historyStore.record(snapshot: snap)

                // Mutate non-published history buffers in-place BEFORE the single `self.snapshot = snap` publish
                self.cpuHistory.append(snap.cpu.totalPercent)
                if self.cpuHistory.count > 36 { self.cpuHistory.removeFirst() }

                self.cpuUserHistory.append(snap.cpu.userPercent)
                if self.cpuUserHistory.count > 36 { self.cpuUserHistory.removeFirst() }

                self.cpuSysHistory.append(snap.cpu.systemPercent)
                if self.cpuSysHistory.count > 36 { self.cpuSysHistory.removeFirst() }

                let coreVals = snap.cpu.perCorePercent.isEmpty
                    ? Array(repeating: snap.cpu.totalPercent, count: 14)
                    : snap.cpu.perCorePercent
                if self.perCoreHistory.count != coreVals.count {
                    var resized: [[Double]] = []
                    resized.reserveCapacity(coreVals.count)
                    for idx in 0..<coreVals.count {
                        if idx < self.perCoreHistory.count {
                            resized.append(self.perCoreHistory[idx])
                        } else {
                            resized.append(Array(repeating: 0, count: 28))
                        }
                    }
                    self.perCoreHistory = resized
                }
                for idx in 0..<coreVals.count {
                    self.perCoreHistory[idx].append(coreVals[idx])
                    if self.perCoreHistory[idx].count > 28 {
                        self.perCoreHistory[idx].removeFirst()
                    }
                }

                self.netRxHistory.append(Double(snap.network.rxBytesPerSec) / 1024.0)
                if self.netRxHistory.count > 36 { self.netRxHistory.removeFirst() }

                self.netTxHistory.append(Double(snap.network.txBytesPerSec) / 1024.0)
                if self.netTxHistory.count > 36 { self.netTxHistory.removeFirst() }

                // Auto-link Music App (QQ 音乐 / Apple Music / Spotify / 网易云音乐...) -> Vinyl Turntable + Pet Headphones
                // Driven authoritatively by background-thread CoreAudio per-process output detection!
                if self.activeMusicAppName != detectedMusicAppName {
                    self.activeMusicAppName = detectedMusicAppName
                }
                if let detectedMusicAppName, !detectedMusicAppName.isEmpty {
                    self.lastControlledMusicAppName = detectedMusicAppName
                }
                let musicAppPlaying = detectedMusicAppName != nil
                if !self.hasSyncedInitialMusic {
                    self.hasSyncedInitialMusic = true
                    self.lastDetectedMusicPlaying = musicAppPlaying
                    if self.petLife.room.vinylSpinning != musicAppPlaying {
                        self.petLife.room.vinylSpinning = musicAppPlaying
                    }
                    self.vinylAutoLinked = musicAppPlaying
                } else if musicAppPlaying != self.lastDetectedMusicPlaying {
                    self.lastDetectedMusicPlaying = musicAppPlaying
                    if musicAppPlaying {
                        self.petLife.room.vinylSpinning = true
                        self.vinylAutoLinked = true
                        let appLabel = (detectedMusicAppName?.isEmpty == false) ? detectedMusicAppName! : L("音乐 App", "Music App")
                        self.showRoomToast(L(
                            "黑胶唱机联动「\(appLabel)」自动开启 · \(self.genome.name) 戴上耳机 ♫",
                            "Turntable synced with \"\(appLabel)\" · \(self.genome.name) put on headphones ♫"
                        ))
                        self.petLifeStore.save(self.petLife)
                    } else {
                        if self.petLife.room.vinylSpinning {
                            self.petLife.room.vinylSpinning = false
                            self.vinylAutoLinked = false
                            self.showRoomToast(L(
                                "音乐已暂停 · 黑胶唱机停转，\(self.genome.name) 摘下耳机",
                                "Music paused · Turntable stopped, \(self.genome.name) took off headphones"
                            ))
                            self.petLifeStore.save(self.petLife)
                        }
                    }
                }

                // Cozy brewing steam timer, thermal peak tracking & passive companion XP every 60s (never punitive!)
                if snap.thermal.socCelsius > self.petLife.peakSocTempSeen {
                    self.petLife.peakSocTempSeen = snap.thermal.socCelsius
                }
                if self.petLife.room.coffeeBrewingTicks > 0 {
                    self.petLife.room.coffeeBrewingTicks = max(0, self.petLife.room.coffeeBrewingTicks - max(1, interval * 6))
                }
                self.companionSecondsAccumulator += interval
                if self.companionSecondsAccumulator >= 60 {
                    self.companionSecondsAccumulator -= 60
                    self.petLife.totalCompanionMinutes += 1
                    self.petLife.lastActiveTimestamp = Int64(Date().timeIntervalSince1970)
                    if snap.petActivityState == .aiCoding {
                        self.petLife.aiCodingMinutes += 1
                        self.petLife.focus = self.clampLifeStat(self.petLife.focus + 1.5)
                    } else if snap.petActivityState == .localLLM {
                        self.petLife.localLLMMinutes += 1
                        self.petLife.focus = self.clampLifeStat(self.petLife.focus + 1.5)
                    } else {
                        self.petLife.focus = self.clampLifeStat(self.petLife.focus + 0.5)
                    }
                    if self.petLife.room.vinylSpinning || snap.petActivityState == .musicPlaying {
                        self.petLife.musicMinutes += 1
                    }
                    if snap.thermal.socCelsius > 0 && snap.thermal.socCelsius < 68.0 {
                        self.petLife.coolDutyStreakMinutes += 1
                    } else if snap.thermal.socCelsius >= 78.0 {
                        self.petLife.coolDutyStreakMinutes = 0
                    }

                    let isDeepWork = snap.petActivityState == .aiCoding
                        || snap.petActivityState == .localLLM
                        || snap.petActivityState == .heavyBuild
                    self.petLife.gainXP(
                        isDeepWork ? 12 : 6,
                        coins: isDeepWork ? 2 : 1,
                        moodDelta: isDeepWork ? 1.5 : 1.0,
                        energyDelta: 1.0,
                        bondDelta: isDeepWork ? 1.0 : 0.5
                    )
                    self.evaluateAndAnnounceBadges()
                    self.petLifeStore.save(self.petLife)
                }

                // Phase 3: Proactive hardware guardian & long-task completion watcher
                let nowEpoch = Int64(Date().timeIntervalSince1970)
                let newAlerts = self.guardianEngine.evaluate(
                    snapshot: snap,
                    config: self.guardianConfig,
                    now: nowEpoch
                )
                let nextLongTask = self.guardianEngine.activeLongTaskSummary
                if self.activeLongTaskSummary?.appName != nextLongTask?.appName
                    || self.activeLongTaskSummary?.busySeconds != nextLongTask?.busySeconds {
                    self.activeLongTaskSummary = nextLongTask
                }
                for ev in newAlerts {
                    self.handleGuardianAlert(ev)
                }

                // Phase 3: Pomodoro focus timer tick
                if self.pomodoro.isRunning {
                    for _ in 0..<interval {
                        let tickEvent = self.pomodoro.tick()
                        self.handlePomodoroTickEvent(tickEvent)
                    }
                }

                // Single consolidated snapshot publish per tick (replaces 42/sec objectWillChange storm!)
                self.snapshot = snap
                self.refreshCachedIcons()
                self.refreshMenuBarStrip()
                self.syncFloatingPetVisualModel()

                // Throttled local snapshot write for ScreenSaver (at most once every 30s)
                let uptimeNow = ProcessInfo.processInfo.systemUptime
                if (!self.customAutomation.processRules.isEmpty || !self.customAutomation.petQuotes.isEmpty)
                    && self.isMainWindowVisible
                    && (uptimeNow - self.lastCustomBubbleAt >= 75.0) {
                    self.customBubbleSeed &+= 1
                    if let customLine = self.customAutomation.matchingBubble(
                        for: snap.activeAIApps,
                        state: snap.petActivityState,
                        seed: self.customBubbleSeed
                    ) {
                        self.lastCustomBubbleAt = uptimeNow
                        self.currentNarrative = customLine
                        if self.mainWindowSelectedTab == .room {
                            self.showRoomToast(L("💬 \(self.genome.name)：\(customLine)", "💬 \(self.genome.name): \(customLine)"))
                        }
                    }
                }
                if uptimeNow - self.lastWidgetBridgeWriteAt >= 30.0 {
                    self.lastWidgetBridgeWriteAt = uptimeNow
                    let widgetSnap = SharedWidgetSnapshot(
                        snapshot: snap,
                        genome: self.genome,
                        isOnline: true,
                        pomodoroRemainingSeconds: (self.pomodoro.isFocusingActive || self.isPetBreakSleeping)
                            ? self.pomodoro.remainingSeconds : nil,
                        activeLongTask: self.activeLongTaskSummary?.appName
                    )
                    _ = SharedWidgetSnapshotBridge.save(widgetSnap)
                }

                let anyUIVisible = self.isMainWindowVisible
                    || self.isPopoverVisibleState
                    || self.isNotchDrawerVisibleState
                let effectiveSleepSeconds: Int = {
                    if !anyUIVisible && self.isEffectiveMenuBarIconOnly && !self.pomodoro.isRunning {
                        return max(interval, 4)
                    }
                    return interval
                }()
                try? await Task.sleep(for: .seconds(effectiveSleepSeconds))
            }
        }
    }

    // MARK: - Phase 3: Floating Pet, Menu Bar Live Activity, Ambient Sound, Pomodoro & Process Quick Actions

    func updateGuardianConfig(_ mutate: (inout GuardianConfig) -> Void) {
        var next = guardianConfig
        mutate(&next)
        guardianConfig = next
        guardianConfigStore.save(next)
    }

    func setFloatingPetEnabled(_ enabled: Bool) {
        updateGuardianConfig { $0.floatingPetEnabled = enabled }
        floatingPetController.sync(with: self)
    }

    func setFloatingPetMode(_ mode: FloatingPetMode) {
        updateGuardianConfig { $0.floatingPetMode = mode }
        floatingPetController.sync(with: self)
    }

    func setFloatingPetSnapToEdge(_ snap: Bool) {
        updateGuardianConfig { $0.floatingPetSnapToEdge = snap }
    }

    func setNotchCompanionEnabled(_ enabled: Bool) {
        updateGuardianConfig { $0.notchCompanionEnabled = enabled }
        refreshMenuBarStrip()
    }

    func setNotchDrawerEnabled(_ enabled: Bool) {
        updateGuardianConfig { $0.notchDrawerEnabled = enabled }
        notchDrawerController.sync(with: self)
    }

    func setAmbientSound(_ kind: AmbientSoundKind) {
        updateGuardianConfig { $0.ambientSound = kind }
        ambientSoundEngine.setSound(kind, volume: guardianConfig.ambientVolume)
        refreshMenuBarStrip()
    }

    func setAmbientVolume(_ volume: Double) {
        let clamped = min(1.0, max(0.0, volume))
        updateGuardianConfig { $0.ambientVolume = clamped }
        ambientSoundEngine.setSound(guardianConfig.ambientSound, volume: clamped)
    }

    func cycleAmbientSound() {
        let all = AmbientSoundKind.allCases
        let idx = all.firstIndex(of: guardianConfig.ambientSound) ?? 0
        let next = all[(idx + 1) % all.count]
        setAmbientSound(next)
    }

    func selectPomodoroDuration(_ minutes: Int) {
        updateGuardianConfig { $0.pomodoroFocusMinutes = minutes }
        pomodoro.focusMinutes = minutes
        if !pomodoro.isRunning {
            pomodoro.phase = .idle
            pomodoro.remainingSeconds = minutes * 60
        }
        refreshMenuBarStrip()
    }

    func startPomodoroBreak() {
        pomodoro.startBreak()
        refreshMenuBarStrip()
        showRoomToast(L(
            "进入 \(pomodoro.breakMinutes) 分钟小憩时间，\(genome.name) 摘下耳机蜷成团陪你眯一会儿 Zzz",
            "\(pomodoro.breakMinutes)-min break started — \(genome.name) curled up for a nap Zzz"
        ))
    }

    var openMainWindowHandler: (() -> Void)? = nil

    /// Brings the single main control window to front (deminiaturizing if needed), or invokes fallback `openAction`
    /// only when no main window exists yet — guaranteeing zero duplicate stacked main windows.
    func bringOrOpenMainWindow(openAction: (() -> Void)? = nil) {
        let wasAccessory = NSApp.activationPolicy() != .regular
        if wasAccessory {
            NSApp.setActivationPolicy(.regular)
            if let icon = PawStatAboutPresenter.appIconImage(genome: genome, state: snapshot.petActivityState) {
                NSApp.applicationIconImage = icon
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        if let mainWin = NSApp.windows.first(where: { win in
            let cls = NSStringFromClass(type(of: win))
            let isSpecialPanel = win is NSPanel || cls.contains("StatusBar") || cls.contains("MenuBarExtra")
            return !isSpecialPanel && (win.identifier?.rawValue == "main-panel" || win.title == "PawStat")
        }) {
            if mainWin.isMiniaturized {
                mainWin.deminiaturize(nil)
            }
            NotificationCenter.default.post(name: .pawStatMainWindowVisibilityForced, object: true)
            setMainWindowVisible(true)
            mainWin.makeKeyAndOrderFront(nil)
            if wasAccessory {
                DispatchQueue.main.async {
                    NSApp.activate(ignoringOtherApps: true)
                    mainWin.makeKeyAndOrderFront(nil)
                }
            }
            return
        }
        (openAction ?? openMainWindowHandler)?()
    }

    func openMainControlWindow() {
        bringOrOpenMainWindow(openAction: openMainWindowHandler)
    }

    func togglePomodoroPause() {
        let wasIdle = pomodoro.phase == .idle || pomodoro.phase == .completed
        pomodoro.togglePause()
        refreshMenuBarStrip()
        if wasIdle && pomodoro.isFocusingActive {
            showRoomToast(L(
                "番茄专注已开启（\(pomodoro.focusMinutes) 分钟）· \(genome.name) 戴上降噪耳机陪你",
                "Focus session started (\(pomodoro.focusMinutes) min) · \(genome.name) put on headphones"
            ))
        }
    }

    func resetPomodoro() {
        pomodoro.reset()
        refreshMenuBarStrip()
    }

    private func triggerPetCelebrationBurst() {
        isPetCelebrating = true
        celebrationResetTask?.cancel()
        celebrationResetTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(5500))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.isPetCelebrating = false
            }
        }
    }

    private func handleGuardianAlert(_ event: GuardianAlertEvent) {
        recentGuardianAlerts.insert(event, at: 0)
        if recentGuardianAlerts.count > 30 {
            recentGuardianAlerts.removeLast(recentGuardianAlerts.count - 30)
        }

        if event.kind == .longTaskCompleted {
            petLife.gainXP(15, coins: 10, moodDelta: 6, bondDelta: 3)
            petLife.appendDiary(
                category: .duty,
                title: event.title,
                detail: event.message,
                symbol: "flag.fill"
            )
            evaluateAndAnnounceBadges()
            petLifeStore.save(petLife)
            triggerPetCelebrationBurst()
            ambientSoundEngine.playGentleChime()
        } else {
            petLife.appendDiary(
                category: .duty,
                title: event.title,
                detail: event.message,
                symbol: "shield.fill"
            )
            petLifeStore.save(petLife)
        }

        showRoomToast("\(event.title) · \(event.message)")
        guardianBannerController.present(event: event, petName: genome.name)
    }

    private func handlePomodoroTickEvent(_ tickEvent: PomodoroTickEvent) {
        switch tickEvent {
        case .none:
            return
        case .focusCompleted(let minutes):
            petLife.focus = clampLifeStat(petLife.focus + 12)
            petLife.gainXP(40, coins: 25, moodDelta: 8, bondDelta: 6)
            let msg = L(
                "与 \(genome.name) 一起完成了 \(minutes) 分钟深度专注！奖励 +25 鱼干 · +40 XP",
                "Completed a \(minutes)-min focus session with \(genome.name)! +25 PawCoins · +40 XP"
            )
            petLife.appendDiary(
                category: .milestone,
                title: L("番茄专注达成（\(minutes) 分钟）", "Focus Complete (\(minutes) min)"),
                detail: msg,
                symbol: "timer"
            )
            evaluateAndAnnounceBadges()
            petLifeStore.save(petLife)
            triggerPetCelebrationBurst()
            ambientSoundEngine.playGentleChime()
            let bannerEvent = GuardianAlertEvent(
                kind: .pomodoroCompleted,
                title: L("番茄专注完成！", "Focus Session Complete!"),
                message: msg,
                severity: .info,
                timestamp: Int64(Date().timeIntervalSince1970)
            )
            recentGuardianAlerts.insert(bannerEvent, at: 0)
            showRoomToast(msg)
            guardianBannerController.present(event: bannerEvent, petName: genome.name)
        case .breakCompleted:
            ambientSoundEngine.playGentleChime()
            let bannerEvent = GuardianAlertEvent(
                kind: .pomodoroCompleted,
                title: L("小憩时间到啦", "Break Time Over"),
                message: L(
                    "\(genome.name) 伸了个懒腰，准备好开启下一轮专注了吗？",
                    "\(genome.name) stretched awake — ready for the next focus round?"
                ),
                severity: .info,
                timestamp: Int64(Date().timeIntervalSince1970)
            )
            guardianBannerController.present(event: bannerEvent, petName: genome.name)
        }
    }

    func triggerDemoLongTaskComplete() {
        let ev = GuardianAlertEvent(
            kind: .longTaskCompleted,
            title: L("长任务完成：xcodebuild", "Long Task Finished: xcodebuild"),
            message: L(
                "xcodebuild 连续忙碌 2 分 18 秒后已顺利完工，\(genome.name) 举起小旗恭喜你！",
                "xcodebuild finished after 2m 18s — \(genome.name) waves a tiny flag for you!"
            ),
            severity: .info,
            timestamp: Int64(Date().timeIntervalSince1970),
            relatedAppName: "xcodebuild",
            durationSeconds: 138
        )
        handleGuardianAlert(ev)
    }

    func triggerDemoHighTempAlert() {
        let ev = GuardianAlertEvent(
            kind: .highTemp,
            title: L("芯片持续高温提醒", "Sustained High SoC Temp"),
            message: L(
                "SoC 温度连续高于 \(Int(guardianConfig.highTempThresholdC))°C，建议留意通风或拉高风扇曲线。",
                "SoC stayed above \(Int(guardianConfig.highTempThresholdC))°C — check airflow or raise the fan curve."
            ),
            severity: .warning,
            timestamp: Int64(Date().timeIntervalSince1970)
        )
        handleGuardianAlert(ev)
    }

    func copyProcessPID(pid: Int32) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(String(pid), forType: .string)
        showRoomToast(L("已复制 PID \(pid)", "Copied PID \(pid)"))
    }

    func revealProcessInFinder(pid: Int32) {
        guard pid > 0, let path = ProcessCollector.executablePath(forPid: pid), !path.isEmpty else {
            showRoomToast(L("未能定位 PID \(pid) 的可执行路径", "Could not locate executable for PID \(pid)"))
            return
        }
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @discardableResult
    func terminateUserProcess(pid: Int32, name: String) -> Bool {
        let selfPid = ProcessInfo.processInfo.processIdentifier
        guard pid > 1, pid != selfPid else {
            showRoomToast(L("已拦截系统关键进程或本程序自身（PID \(pid)）", "Blocked critical system process or PawStat itself (PID \(pid))"))
            return false
        }
        if let app = NSRunningApplication(processIdentifier: pid) {
            if app.terminate() {
                showRoomToast(L("已向「\(name)」(PID \(pid)) 发送温和退出请求", "Sent gentle quit request to \"\(name)\" (PID \(pid))"))
                return true
            }
        }
        if kill(pid, SIGTERM) == 0 {
            showRoomToast(L("已向「\(name)」(PID \(pid)) 发送温和终止信号 (SIGTERM)", "Sent SIGTERM to \"\(name)\" (PID \(pid))"))
            return true
        }
        showRoomToast(L("无法温和退出「\(name)」(PID \(pid))，可能受权限保护", "Unable to quit \"\(name)\" (PID \(pid)) — protected by permissions"))
        return false
    }

    // MARK: - On-Device Pet Photo Customization

    @discardableResult
    func customizePetFromPhoto(
        imageData: Data,
        petName: String,
        preferredSpecies: PetSpecies?
    ) async -> AIPetCustomizationResult? {
        guard !imageData.isEmpty else {
            aiStudioStatusMessage = L("未读取到有效照片数据", "Could not read valid photo data")
            return nil
        }

        isAnalyzingPetPhoto = true
        aiStudioStatusMessage = L("正在本机抠图并识别毛色、花纹与五官…", "Analyzing fur colors, pattern & features on-device…")
        defer { isAnalyzingPetPhoto = false }

        let resolvedName = petName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? genome.name
            : petName.trimmingCharacters(in: .whitespacesAndNewlines)

        let result = await Task.detached(priority: .userInitiated) {
            PetPhotoAnalyzer.analyzeLocally(
                fromImageData: imageData,
                petName: resolvedName,
                preferredSpecies: preferredSpecies
            )
        }.value

        guard let result else {
            aiStudioStatusMessage = L("未能识别所选图片，请选择清晰的 PNG / JPEG / HEIC 照片", "Could not analyze image — pick a clear PNG / JPEG / HEIC photo")
            return nil
        }

        aiCustomizationResult = result
        aiStudioStatusMessage = L(
            "已通过本机识别生成「\(result.genome.name)」· \(result.breedHint)",
            "Generated \"\(result.genome.name)\" on-device · \(result.breedHint)"
        )
        return result
    }

    #if DEBUG
    func pauseTelemetryForExport() {
        pollingTask?.cancel()
        pollingTask = nil
    }
    #endif

    func applyAIPetResult(_ result: AIPetCustomizationResult) {
        genome = result.genome
        genomeStore.save(result.genome)
        refreshCachedIcons(force: true)
        refreshMenuBarStrip()
        showRoomToast(L(
            "已将「\(result.genome.name)」应用到温馨小屋、桌面小宠与菜单栏",
            "Applied \"\(result.genome.name)\" to Room, Desktop Pet & Menu Bar"
        ))
    }
}

private final class PopoverAppearanceBridgeView: NSView {
    var isDark: Bool = false
    var onWindow: ((NSWindow) -> Void)?

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if let newWindow {
            applyAppearance(to: newWindow)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let win = window {
            applyAppearance(to: win)
            DispatchQueue.main.async { [weak self, weak win] in
                guard let win else { return }
                self?.onWindow?(win)
            }
        }
    }

    func applyAppearance(to win: NSWindow) {
        win.acceptsMouseMovedEvents = true
        let targetName: NSAppearance.Name = isDark ? .darkAqua : .aqua
        if win.appearance?.name != targetName {
            win.appearance = NSAppearance(named: targetName)
        }
    }
}

struct QuickActionAppItem: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var path: String
    var customName: String?

    init(id: String = UUID().uuidString, path: String, customName: String? = nil) {
        self.id = id
        self.path = path
        self.customName = customName
    }

    var displayName: String {
        if let customName, !customName.isEmpty { return customName }
        switch path {
        case "/System/Applications/Utilities/Activity Monitor.app":
            return L("活动监视器", "Activity Monitor")
        case "/System/Applications/Utilities/Console.app":
            return L("控制台", "Console")
        case "/System/Applications/Utilities/Terminal.app":
            return L("终端", "Terminal")
        case "/System/Applications/Utilities/System Information.app":
            return L("系统信息", "System Information")
        case "/System/Applications/System Settings.app":
            return L("系统设置", "System Settings")
        default:
            let name = FileManager.default.displayName(atPath: path)
            return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        }
    }

    static var defaults: [QuickActionAppItem] {
        [
            QuickActionAppItem(id: "builtin_activity_monitor", path: "/System/Applications/Utilities/Activity Monitor.app"),
            QuickActionAppItem(id: "builtin_console", path: "/System/Applications/Utilities/Console.app"),
            QuickActionAppItem(id: "builtin_terminal", path: "/System/Applications/Utilities/Terminal.app"),
            QuickActionAppItem(id: "builtin_system_info", path: "/System/Applications/Utilities/System Information.app"),
            QuickActionAppItem(id: "builtin_system_settings", path: "/System/Applications/System Settings.app")
        ]
    }
}

@MainActor
enum PopoverQuickUtilityLauncher {
    private static var iconCache: [String: NSImage] = [:]

    static func icon(for path: String, size: CGFloat = 24) -> NSImage {
        let key = "\(path)#\(Int(size))"
        if let cached = iconCache[key] {
            return cached
        }
        let img: NSImage
        if FileManager.default.fileExists(atPath: path) {
            img = NSWorkspace.shared.icon(forFile: path)
        } else {
            img = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) ?? NSImage()
        }
        img.size = NSSize(width: size, height: size)
        iconCache[key] = img
        return img
    }

    static func open(path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
    }
}

private struct PopoverWindowAccessor: NSViewRepresentable {
    let isDark: Bool
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> PopoverAppearanceBridgeView {
        let v = PopoverAppearanceBridgeView()
        v.isDark = isDark
        v.onWindow = onWindow
        return v
    }

    func updateNSView(_ nsView: PopoverAppearanceBridgeView, context: Context) {
        nsView.isDark = isDark
        nsView.onWindow = onWindow
        if let win = nsView.window {
            nsView.applyAppearance(to: win)
            DispatchQueue.main.async {
                onWindow(win)
            }
        }
    }
}

/// Lightweight non-subscribing shell for `MenuBarExtra(.window)`.
/// macOS keeps `MenuBarExtra` root views alive after dismissal, so this outer shell holds NO
/// `@ObservedObject` subscription and mounts `MenuBarPopoverActiveBody` strictly while open —
/// guaranteeing 0.00% CPU and 0 B `RenderBox` graphics memory once the popover closes.
struct MenuBarPopoverView: View {
    let controller: AppController
    @State private var isOpen: Bool = false
    @State private var detailPanel = HoverDetailPanelController()

    private let mainColWidth: CGFloat = 352
    private let popoverHeight: CGFloat = 678

    var body: some View {
        Group {
            if isOpen {
                MenuBarPopoverActiveBody(controller: controller, detailPanel: detailPanel)
            } else {
                Color.clear
                    .frame(width: mainColWidth, height: popoverHeight)
            }
        }
        .background(
            MainWindowVisibilityObserver(ignoreAppHidden: true) { visible in
                if visible {
                    if !isOpen {
                        isOpen = true
                    }
                    controller.setPopoverVisible(true)
                } else {
                    if isOpen {
                        isOpen = false
                    }
                    detailPanel.hideImmediate()
                    controller.setPopoverVisible(false)
                }
            }
            .allowsHitTesting(false)
        )
        .onAppear {
            isOpen = true
            controller.setPopoverVisible(true)
        }
        .onDisappear {
            isOpen = false
            detailPanel.hideImmediate()
            controller.setPopoverVisible(false)
        }
    }
}

/// High-Density Modular MenuBarExtra Popover Active Body (Fixed 352×678pt — NEVER crops!).
/// Mounted only while the popover is actually visible on screen; torn down on dismiss to release
/// all 10 hardware cards, 14-core charts, mini pixel room, and RenderBox layers immediately.
struct MenuBarPopoverActiveBody: View {
    @ObservedObject var controller: AppController
    let detailPanel: HoverDetailPanelController
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.openWindow) private var openWindow

    @State private var anchorWindow: NSWindow? = nil
    @State private var hoveredModule: PopoverModuleKind? = nil

    private var theme: PawTheme {
        controller.resolvedTheme(systemScheme: systemScheme)
    }

    private let mainColWidth: CGFloat = 352
    private let popoverHeight: CGFloat = 678
    private let pinnedRoomHeight: CGFloat = 198

    var body: some View {
        let _ = controller.appLanguage
        let showPinnedRoom = controller.menuBarConfig.activePopoverModules.contains(.pixelRoom)
        let scrollableModules = controller.menuBarConfig.activePopoverModules.filter { $0 != .pixelRoom }
        let snap = controller.snapshot

        let hasLiveBar = controller.pomodoro.isFocusingActive
            || controller.isPetBreakSleeping
            || controller.activeLongTaskSummary != nil
            || controller.guardianConfig.ambientSound != .off
            || controller.activeMusicAppName != nil
        let liveBarHeight: CGFloat = hasLiveBar ? 34 : 0
        let liveBarTitle: String = {
            if controller.isPetBreakSleeping {
                return L("小憩睡觉 \(controller.pomodoro.formattedRemaining)", "Nap \(controller.pomodoro.formattedRemaining)")
            }
            if controller.pomodoro.isFocusingActive {
                return L("专注中 \(controller.pomodoro.formattedRemaining)", "Focus \(controller.pomodoro.formattedRemaining)")
            }
            if let task = controller.activeLongTaskSummary {
                let dur = GuardianAlertEngine.formatDuration(task.busySeconds)
                return L("守护 \(task.appName) \(dur)", "Watching \(task.appName) \(dur)")
            }
            if let appName = controller.activeMusicAppName {
                return "♫ \(appName)"
            }
            return "♪ \(controller.guardianConfig.ambientSound.displayName)"
        }()

        VStack(spacing: 0) {
            if hasLiveBar {
                HStack(spacing: 7) {
                    Circle()
                        .fill(controller.isPetBreakSleeping ? Color(hex: 0x38BDF8) : (controller.pomodoro.isFocusingActive ? Color(hex: 0xF59E0B) : Color(hex: 0x10B981)))
                        .frame(width: 6, height: 6)
                    Text(liveBarTitle)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xFEF3C7))
                    .monospacedDigit()
                    .lineLimit(1)

                    Spacer(minLength: 4)

                    if controller.pomodoro.isFocusingActive || controller.isPetBreakSleeping {
                        Button {
                            controller.togglePomodoroPause()
                        } label: {
                            Text(controller.pomodoro.isRunning ? L("暂停", "Pause") : L("继续", "Resume"))
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0x3B2314))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(hex: 0xFBBF24))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            if controller.isPetBreakSleeping {
                                controller.resetPomodoro()
                            } else {
                                controller.startPomodoroBreak()
                            }
                        } label: {
                            Text(controller.isPetBreakSleeping ? L("结束", "End") : L("小憩", "Break"))
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFEF3C7))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(hex: 0x4A3121))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    if controller.guardianConfig.ambientSound != .off {
                        Button {
                            controller.setAmbientSound(.off)
                        } label: {
                            Text(L("关白噪", "Mute"))
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFEF3C7))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(hex: 0x4A3121))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(width: mainColWidth, height: liveBarHeight)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0x3A2418), Color(hex: 0x261710)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color(hex: 0x8A5A36).opacity(0.65)).frame(height: 1)
                }
            }

            if showPinnedRoom {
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
                        isVisible: true,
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
                        },
                        onRandomEventInteracted: { kind in
                            Task { @MainActor in
                                controller.handleRandomEventInteraction(kind)
                            }
                        }
                    )
                    .frame(width: mainColWidth, height: pinnedRoomHeight)
                    .background(Color(hex: 0x0D0E11))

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
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
                .frame(width: mainColWidth, height: pinnedRoomHeight)
                .clipped()
                .overlay(alignment: .bottom) {
                    Rectangle().fill(theme.borderSubtle).frame(height: 1)
                }
                .overlay(
                    AlwaysActiveHoverOverlay { hovering in
                        if hovering {
                            hoveredModule = nil
                            detailPanel.scheduleHide()
                        }
                    }
                )
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(scrollableModules) { mod in
                        PopoverModuleCardView(
                            module: mod,
                            controller: controller,
                            theme: theme,
                            isCompactPreview: false,
                            isHovered: hoveredModule == mod,
                            isSceneVisible: true
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onTapGesture {
                            guard mod.supportsHoverDetail else { return }
                            hoveredModule = mod
                            detailPanel.show(module: mod, anchorWindow: anchorWindow, controller: controller)
                        }
                        .overlay(
                            AlwaysActiveHoverOverlay { hovering in
                                if hovering {
                                    hoveredModule = mod
                                    if mod.supportsHoverDetail {
                                        detailPanel.show(module: mod, anchorWindow: anchorWindow, controller: controller)
                                    } else {
                                        detailPanel.scheduleHide()
                                    }
                                } else {
                                    if hoveredModule == mod { hoveredModule = nil }
                                    detailPanel.scheduleHide()
                                }
                            }
                        )
                    }

                    // Quick Launch macOS System Utilities Card (matching module card rhythm cleanly at bottom of scroll)
                    popoverQuickActionsBar
                }
                .padding(12)
                .pawThinOverlayScroll()
            }
            .frame(width: mainColWidth, height: popoverHeight - (showPinnedRoom ? pinnedRoomHeight : 0) - liveBarHeight - 44)
            .clipped()

            // Clean Footer Bar
            HStack(spacing: 6) {
                let isNightActive = controller.nightMode || controller.petLife.room.skyMode == .night
                mattePill(L("换动作", "Action"), active: false) { controller.randomActionNonce += 1 }
                mattePill(isNightActive ? L("日间", "Day") : L("夜景", "Night"), active: isNightActive) { controller.toggleNightMode() }
                mattePill(controller.genome.name, active: false) { controller.cyclePresetPet() }
                Spacer()
                mattePill(L("打开主面板", "Open App"), active: true) {
                    detailPanel.hideImmediate()
                    controller.bringOrOpenMainWindow {
                        openWindow(id: "main-panel")
                    }
                }
                Button {
                    detailPanel.hideImmediate()
                    PawStatAppDelegate.quitApplicationCompletely()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(theme.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(theme.borderDefault, lineWidth: 1)
                        )
                        .pawInteractive(cornerRadius: 6)
                }
                .buttonStyle(.plain)
                .help(L("完全退出 PawStat", "Quit PawStat"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(width: mainColWidth, height: 44)
            .background(theme.popoverBg)
            .overlay(alignment: .top) {
                Rectangle().fill(theme.borderSubtle).frame(height: 1)
            }
        }
        .frame(width: mainColWidth, height: popoverHeight)
        .background(theme.popoverBg)
        .background(
            PopoverWindowAccessor(isDark: controller.effectiveIsDark) { win in
                anchorWindow = win
            }
        )
        .preferredColorScheme(controller.effectiveColorScheme)
        .onDisappear {
            hoveredModule = nil
            detailPanel.hideImmediate()
        }
    }

    private var popoverQuickActionsBar: some View {
        let items = controller.quickActionApps
        return Group {
            if items.isEmpty {
                Button {
                    detailPanel.hideImmediate()
                    controller.pickAndAddQuickActionApps()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 12, weight: .medium))
                        Text(L("添加快捷操作应用…", "Add Quick Action App…"))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .pawInteractive(cornerRadius: 7, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 4) {
                    ForEach(items) { app in
                        Button {
                            detailPanel.hideImmediate()
                            PopoverQuickUtilityLauncher.open(path: app.path)
                        } label: {
                            Image(nsImage: PopoverQuickUtilityLauncher.icon(for: app.path, size: 24))
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 24, height: 24)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .pawInteractive(cornerRadius: 7, hoverOpacity: 0.12)
                        }
                        .buttonStyle(.plain)
                        .help(app.displayName)
                        .contextMenu {
                            Button(L("打开 \(app.displayName)", "Open \(app.displayName)")) {
                                detailPanel.hideImmediate()
                                PopoverQuickUtilityLauncher.open(path: app.path)
                            }
                            Divider()
                            Button(L("添加应用…", "Add App…")) {
                                detailPanel.hideImmediate()
                                controller.pickAndAddQuickActionApps()
                            }
                            Button(L("移除", "Remove"), role: .destructive) {
                                controller.removeQuickActionApp(app.id)
                            }
                            Button(L("恢复默认", "Reset Defaults")) {
                                controller.resetQuickActionApps()
                            }
                        }
                    }
                }
            }
        }
        .padding(5)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.borderDefault, lineWidth: 1)
        )
        .overlay(
            AlwaysActiveHoverOverlay { hovering in
                if hovering {
                    hoveredModule = nil
                    detailPanel.scheduleHide()
                }
            }
        )
    }

    private func mattePill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? theme.pillActiveText : theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(active ? theme.pillActiveBg : theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(active ? theme.pillActiveBg : theme.borderDefault, lineWidth: 1))
                .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.06 : 0.10)
        }
        .buttonStyle(.plain)
    }
}

@MainActor
enum PawStatAboutPresenter {
    static let appName = "PawStat"
    static var appSubtitle: String {
        L("Mac 硬件监控与像素桌搭宠物", "Hardware Monitor & Pixel Pet for Mac")
    }
    static var shortVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.1.1"
    }
    static var buildNumber: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }
    static let developerName = "listill"
    static let websiteDisplay = "github.com/listill/PawStat"
    static let websiteURL = URL(string: "https://github.com/listill/PawStat")!
    static var copyright: String {
        L("© 2026 listill. 开源免费 (GPLv3)。", "© 2026 listill. Open Source (GPLv3).")
    }

    static func appIconImage(genome: PetGenome = .orangeCat, state: PetActivityState = .idle) -> NSImage? {
        guard let cg = DutyBadgeRenderer.renderMacOSAppIconCGImage(
            genome: genome,
            state: state,
            pixelSize: 512
        ) else {
            return nil
        }
        let img = NSImage(cgImage: cg, size: NSSize(width: 256, height: 256))
        img.isTemplate = false
        return img
    }

    static func showStandardAboutPanel(genome: PetGenome = .orangeCat, state: PetActivityState = .idle) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 3

        let credits = NSMutableAttributedString()
        credits.append(NSAttributedString(
            string: "\(appSubtitle)\n",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraph
            ]
        ))
        credits.append(NSAttributedString(
            string: L("开发者：\(developerName)\n", "Developer: \(developerName)\n"),
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraph
            ]
        ))
        credits.append(NSAttributedString(
            string: websiteDisplay,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.linkColor,
                .link: websiteURL,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .paragraphStyle: paragraph
            ]
        ))

        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: appName,
            .applicationVersion: shortVersion,
            .version: buildNumber,
            .credits: credits,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): copyright
        ]
        if let icon = appIconImage(genome: genome, state: state) {
            options[.applicationIcon] = icon
            NSApp.applicationIconImage = icon
        }

        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: options)
    }
}

@MainActor
final class PawStatAppDelegate: NSObject, NSApplicationDelegate {
    private static var allowFullTermination: Bool = false
    static weak var sharedController: AppController?
    nonisolated(unsafe) private var windowCloseObserver: NSObjectProtocol?
    nonisolated(unsafe) private var powerOffObserver: NSObjectProtocol?

    static func quitApplicationCompletely() {
        allowFullTermination = true
        NSApp.terminate(nil)
    }

    static func hideMainWindowsAndDockIcon() {
        for win in NSApp.windows where isStandardMainWindow(win) {
            win.orderOut(nil)
        }
        NotificationCenter.default.post(name: .pawStatMainWindowVisibilityForced, object: false)
        sharedController?.setMainWindowVisible(false)
        NSApp.setActivationPolicy(.accessory)
    }

    private static func isStandardMainWindow(_ win: NSWindow) -> Bool {
        let cls = NSStringFromClass(type(of: win))
        let isSpecialPanel = win is NSPanel || cls.contains("StatusBar") || cls.contains("MenuBarExtra")
        guard !isSpecialPanel else { return false }
        return win.identifier?.rawValue == "main-panel" || win.title == "PawStat"
    }

    private static func isSystemShutdownOrLogoutEvent() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        let quitReasonKey: AEKeyword = 0x7768793F // 'why?' (kAEQuitReason)
        guard let reason = event.paramDescriptor(forKeyword: quitReasonKey)?.enumCodeValue else { return false }
        let shutDown: OSType = 0x73687574      // 'shut' (kAEShutDown)
        let restart: OSType = 0x72657374       // 'rest' (kAERestart)
        let logOut: OSType = 0x6C6F676F        // 'logo' (kAELogOut)
        let reallyLogOut: OSType = 0x726C676F  // 'rlgo' (kAEReallyLogOut)
        return reason == shutDown || reason == restart || reason == logOut || reason == reallyLogOut
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let icon = PawStatAboutPresenter.appIconImage(genome: .orangeCat, state: .idle) {
            NSApp.applicationIconImage = icon
        }
        NSApp.activate(ignoringOtherApps: true)

        // When the main control window is closed, remove the Dock icon automatically
        // while keeping the Menu Bar monitor and pixel pet running in the background.
        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let closingWin = note.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                guard Self.isStandardMainWindow(closingWin) else { return }
                DispatchQueue.main.async {
                    let hasOpenMainWindow = NSApp.windows.contains { win in
                        win !== closingWin && Self.isStandardMainWindow(win) && (win.isVisible || win.isMiniaturized)
                    }
                    if !hasOpenMainWindow {
                        NSApp.setActivationPolicy(.accessory)
                    }
                }
            }
        }

        // Never block macOS shutdown, restart, or logout.
        powerOffObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                Self.allowFullTermination = true
            }
        }
    }

    deinit {
        if let token = windowCloseObserver {
            NotificationCenter.default.removeObserver(token)
        }
        if let token = powerOffObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            Self.sharedController?.openMainControlWindow()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if Self.allowFullTermination || Self.isSystemShutdownOrLogoutEvent() {
            return .terminateNow
        }
        // Quitting from the Dock or Cmd+Q hides the main window and Dock icon
        // while keeping PawStat alive in the Menu Bar. Use the Menu Bar Quit button
        // (or Option+Cmd+Q) to fully exit the app.
        Self.hideMainWindowsAndDockIcon()
        return .terminateCancel
    }
}

#if DEBUG
@MainActor
enum LiveAppSelfTestRunner {
    private static func findPointerView(in view: NSView) -> MacRoomPointerNSView? {
        if let p = view as? MacRoomPointerNSView { return p }
        for sub in view.subviews {
            if let p = findPointerView(in: sub) { return p }
        }
        return nil
    }

    private static func windowPoint(in pointerView: MacRoomPointerNSView, canonicalX cx: CGFloat, canonicalY cy: CGFloat) -> NSPoint {
        let sz = pointerView.bounds.size
        let scale = max(sz.width / 320.0, sz.height / 180.0)
        let offsetX = (sz.width - 320.0 * scale) * 0.5
        let offsetY = (sz.height - 180.0 * scale) * 0.5
        let localPt = NSPoint(x: offsetX + cx * scale, y: offsetY + cy * scale)
        return pointerView.convert(localPt, to: nil)
    }

    private static func saveWindowSnapshot(mainWin: NSWindow, contentView: NSView, outDir: String, name: String) {
        let path = "\(outDir)/\(name).png"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        proc.arguments = ["-x", "-o", "-l", String(mainWin.windowNumber), path]
        try? proc.run()
        proc.waitUntilExit()
        if FileManager.default.fileExists(atPath: path) {
            print("[VERIFY SHOT] Saved \(path)")
        } else if let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
                print("[VERIFY SHOT] Saved fallback bitmap \(path)")
            }
        }
    }

    static func runIfRequested(controller: AppController) {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--verify-room-ui") else { return }
        let outDir = (idx + 1 < args.count) ? args[idx + 1] : "/tmp/pawstat-live-verify"
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        Task { @MainActor in
            // Allow SwiftUI WindowGroup + SpriteKit + initial live telemetry to settle
            try? await Task.sleep(for: .milliseconds(1600))

            var failures: [String] = []
            func check(_ cond: Bool, _ msg: String) {
                print(cond ? "[VERIFY PASS] \(msg)" : "[VERIFY FAIL] \(msg)")
                if !cond { failures.append(msg) }
            }

            guard let mainWin = NSApp.windows.first(where: { $0.frame.width >= 800 && $0.contentView != nil }),
                  let contentView = mainWin.contentView,
                  let pointerView = findPointerView(in: contentView) else {
                print("[VERIFY FAIL] Could not find main PawStat window or MacRoomPointerNSView (windows=\(NSApp.windows.count))")
                PawStatAppDelegate.quitApplicationCompletely()
                exit(1)
            }

            check(mainWin.acceptsMouseMovedEvents, "Main window acceptsMouseMovedEvents == true")
            check(!pointerView.trackingAreas.isEmpty, "MacRoomPointerNSView has active NSTrackingArea (count=\(pointerView.trackingAreas.count))")
            check(pointerView.bounds.width >= 800 && pointerView.bounds.height >= 450, "Pointer overlay fills canvas (\(Int(pointerView.bounds.width))x\(Int(pointerView.bounds.height)))")

            // 1. Verify AppKit hitTest lands on MacRoomPointerNSView (not swallowed by SKView or HUD!)
            let plantPt = windowPoint(in: pointerView, canonicalX: 59, canonicalY: 84)
            let hit = contentView.hitTest(contentView.convert(plantPt, from: nil))
            check(hit === pointerView, "AppKit hitTest(plant) lands on MacRoomPointerNSView (actual=\(String(describing: type(of: hit))))")

            // 2. Hover over plant -> verify hoveredProp, hoveredHintText, and capture screenshot!
            if let moveEv = NSEvent.mouseEvent(with: .mouseMoved, location: plantPt, modifierFlags: [], timestamp: 0, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 1, clickCount: 0, pressure: 0) {
                pointerView.mouseMoved(with: moveEv)
            }
            if let dbg = pointerView.debugInspector?() {
                check(dbg.hoveredProp == .plant, "Hover plant sets hoveredProp == .plant (got \(String(describing: dbg.hoveredProp)))")
                check((dbg.hoveredHint ?? "").contains(L("盆栽", "Plant")), "Hover plant displays tooltip: \(dbg.hoveredHint ?? "nil")")
            }
            try? await Task.sleep(for: .milliseconds(200))
            saveWindowSnapshot(mainWin: mainWin, contentView: contentView, outDir: outDir, name: "01_hover_plant")

            // 3. Hover + Click desk lamp -> verify lampMode cycles & toast appears
            let prevLamp = controller.petLife.room.lampMode
            let lampPt = windowPoint(in: pointerView, canonicalX: 102, canonicalY: 84)
            if let m = NSEvent.mouseEvent(with: .mouseMoved, location: lampPt, modifierFlags: [], timestamp: 0.1, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 2, clickCount: 0, pressure: 0),
               let d = NSEvent.mouseEvent(with: .leftMouseDown, location: lampPt, modifierFlags: [], timestamp: 0.11, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 3, clickCount: 1, pressure: 1),
               let u = NSEvent.mouseEvent(with: .leftMouseUp, location: lampPt, modifierFlags: [], timestamp: 0.12, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 4, clickCount: 1, pressure: 0) {
                pointerView.mouseMoved(with: m)
                pointerView.mouseDown(with: d)
                pointerView.mouseUp(with: u)
            }
            try? await Task.sleep(for: .milliseconds(350))
            check(controller.petLife.room.lampMode != prevLamp, "Click lamp cycled mode \(prevLamp) -> \(controller.petLife.room.lampMode)")
            check((controller.roomInteractionToast ?? "").contains(L("台灯", "Lamp")), "Click lamp showed toast: \(controller.roomInteractionToast ?? "nil")")
            saveWindowSnapshot(mainWin: mainWin, contentView: contentView, outDir: outDir, name: "02_click_lamp")

            // 4. Click coffee station -> wait 3.2s while live telemetry ticks -> verify pet walks to coffeeBar & stays sipping!
            let coffeePt = windowPoint(in: pointerView, canonicalX: 274, canonicalY: 96)
            if let d = NSEvent.mouseEvent(with: .leftMouseDown, location: coffeePt, modifierFlags: [], timestamp: 0.2, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 5, clickCount: 1, pressure: 1),
               let u = NSEvent.mouseEvent(with: .leftMouseUp, location: coffeePt, modifierFlags: [], timestamp: 0.22, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 6, clickCount: 1, pressure: 0) {
                pointerView.mouseDown(with: d)
                pointerView.mouseUp(with: u)
            }
            try? await Task.sleep(for: .milliseconds(3200))
            if let dbg = pointerView.debugInspector?() {
                check(dbg.zone == .coffeeBar, "After 3.2s live telemetry, pet arrived & stayed at .coffeeBar (got \(dbg.zone), x=\(Int(dbg.x)), y=\(Int(dbg.y)))")
                check(dbg.activeDrinkTimer > 0, "Pet is actively sipping coffee/tea (activeDrinkTimer=\(dbg.activeDrinkTimer))")
            }
            saveWindowSnapshot(mainWin: mainWin, contentView: contentView, outDir: outDir, name: "03_click_coffee_no_interrupt")

            // 5. Drag pet from its current position onto the windowsill -> wait 1.8s -> verify pet stays on windowsill!
            if let startDbg = pointerView.debugInspector?() {
                let startPt = windowPoint(in: pointerView, canonicalX: CGFloat(startDbg.x), canonicalY: CGFloat(startDbg.y - 12))
                let midPt = windowPoint(in: pointerView, canonicalX: 210, canonicalY: 100)
                let endPt = windowPoint(in: pointerView, canonicalX: 165, canonicalY: 72)
                if let d = NSEvent.mouseEvent(with: .leftMouseDown, location: startPt, modifierFlags: [], timestamp: 0.4, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 7, clickCount: 1, pressure: 1),
                   let g1 = NSEvent.mouseEvent(with: .leftMouseDragged, location: midPt, modifierFlags: [], timestamp: 0.42, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 8, clickCount: 1, pressure: 1),
                   let g2 = NSEvent.mouseEvent(with: .leftMouseDragged, location: endPt, modifierFlags: [], timestamp: 0.44, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 9, clickCount: 1, pressure: 1),
                   let u = NSEvent.mouseEvent(with: .leftMouseUp, location: endPt, modifierFlags: [], timestamp: 0.46, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 10, clickCount: 1, pressure: 0) {
                    pointerView.mouseDown(with: d)
                    pointerView.mouseDragged(with: g1)
                    pointerView.mouseDragged(with: g2)
                    pointerView.mouseUp(with: u)
                }
            }
            try? await Task.sleep(for: .milliseconds(1800))
            if let dbg = pointerView.debugInspector?() {
                check(dbg.zone == .windowsill, "After dragging pet to windowsill + 1.8s live telemetry, pet stayed on .windowsill (got \(dbg.zone))")
                check(dbg.isUserRelaxing, "Pet stays in relaxed companion mode on windowsill (isUserRelaxing=\(dbg.isUserRelaxing))")
                if controller.petLife.room.vinylSpinning {
                    check(dbg.headphonesDrop > 0.75, "Vinyl/Music combo puts headphones on pet even on windowsill (headphonesDrop=\(String(format: "%.2f", dbg.headphonesDrop)))")
                }
            }
            saveWindowSnapshot(mainWin: mainWin, contentView: contentView, outDir: outDir, name: "04_drag_windowsill")

            // 6. Verify Vinyl Turntable toggle + Pet Headphones combo directly
            let vinylPt = windowPoint(in: pointerView, canonicalX: 34, canonicalY: 82)
            if !controller.petLife.room.vinylSpinning {
                if let d = NSEvent.mouseEvent(with: .leftMouseDown, location: vinylPt, modifierFlags: [], timestamp: 0.6, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 11, clickCount: 1, pressure: 1),
                   let u = NSEvent.mouseEvent(with: .leftMouseUp, location: vinylPt, modifierFlags: [], timestamp: 0.62, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 12, clickCount: 1, pressure: 0) {
                    pointerView.mouseDown(with: d)
                    pointerView.mouseUp(with: u)
                }
                try? await Task.sleep(for: .milliseconds(900))
            }
            if let m = NSEvent.mouseEvent(with: .mouseMoved, location: vinylPt, modifierFlags: [], timestamp: 0.7, windowNumber: mainWin.windowNumber, context: nil, eventNumber: 13, clickCount: 0, pressure: 0) {
                pointerView.mouseMoved(with: m)
            }
            if let dbg = pointerView.debugInspector?() {
                check(controller.petLife.room.vinylSpinning, "Vinyl turntable is spinning")
                check(dbg.headphonesDrop > 0.75, "Pet wears headphones while vinyl/music is active (headphonesDrop=\(String(format: "%.2f", dbg.headphonesDrop)))")
                check((dbg.hoveredHint ?? "").contains(L("耳机", "Headphones")), "Vinyl hover tooltip mentions headphones combo: \(dbg.hoveredHint ?? "nil")")
            }
            try? await Task.sleep(for: .milliseconds(200))
            saveWindowSnapshot(mainWin: mainWin, contentView: contentView, outDir: outDir, name: "05_vinyl_headphones_combo")

            // 7. Verify Phase 2 PetGenome v2 presets, 6 themes, 20 badges, and Weekly Report PNG rendering
            check(PetGenome.allPresets.count == 14, "Phase 2 PetGenome presets count == 14 (got \(PetGenome.allPresets.count))")
            check(RoomTheme.allCases.count == 6, "Phase 2 RoomTheme count == 6 (got \(RoomTheme.allCases.count))")
            check(PawBadgeDefinition.allBadges.count == 20, "Phase 2 PawBadgeDefinition count == 20 (got \(PawBadgeDefinition.allBadges.count))")
            let weeklyImg = controller.renderWeeklyReportImage()
            check(weeklyImg != nil, "WeeklyReportImageRenderer renders CGImage cleanly (\(weeklyImg?.width ?? 0)x\(weeklyImg?.height ?? 0))")
            let shopDecorReady = RoomDecorItem.allItems.allSatisfy { ShopPixelRenderer.renderDecorPreviewCGImage(itemId: $0.id) != nil }
            let shopThemeReady = RoomTheme.allCases.allSatisfy { ShopPixelRenderer.renderThemePreviewCGImage(theme: $0) != nil }
            check(shopDecorReady && shopThemeReady && ShopPixelRenderer.renderAwningStripCGImage() != nil && ShopPixelRenderer.renderFishCoinCGImage() != nil, "ShopPixelRenderer renders all 16 decor previews, 6 theme dioramas, awning & fish coin")
            let badgeWallReady = PawBadgeDefinition.allBadges.allSatisfy { badge in
                guard let unlockedImg = BadgePixelRenderer.renderBadgeCGImage(badge: badge, unlocked: true),
                      let lockedImg = BadgePixelRenderer.renderBadgeCGImage(badge: badge, unlocked: false) else {
                    return false
                }
                return unlockedImg.width == 28 && unlockedImg.height == 28 && lockedImg.width == 28 && lockedImg.height == 28
            }
            check(badgeWallReady, "BadgePixelRenderer renders 28x28 CGImage for all 20 badges (unlocked & locked)")
            let navIconsReady = MainWindowTab.allCases.allSatisfy { tab in
                guard let img = ShopPixelRenderer.renderNavIconCGImage(id: tab.pixelIconId) else { return false }
                return img.width == 14 && img.height == 14
            }
            check(navIconsReady, "ShopPixelRenderer renders 14x14 pixel nav icons for all 5 main tabs")
            let diaryIconsReady = DutyLogCategory.allCases.allSatisfy { cat in
                guard let img = ShopPixelRenderer.renderDiaryIconCGImage(category: cat) else { return false }
                return img.width == 16 && img.height == 16
            }
            let studioStageImg = ShopPixelRenderer.renderStudioStageCGImage(genome: .orangeCat, state: .idle)
            check(diaryIconsReady && studioStageImg?.width == 72 && studioStageImg?.height == 56, "ShopPixelRenderer renders all 6 16x16 diary icons and 72x56 studio fitting stage")
            let guardianNavImg = ShopPixelRenderer.renderNavIconCGImage(id: "guardian")
            let guardianIconsReady = ["shield", "pomodoro", "sound", "floating", "notch", "flag"].allSatisfy { id in
                guard let img = ShopPixelRenderer.renderGuardianIconCGImage(id: id) else { return false }
                return img.width == 16 && img.height == 16
            }
            let floatingActionsReady = FloatingPetAction.allCases.allSatisfy { action in
                guard let img = ShopPixelRenderer.renderFloatingPetCGImage(
                    genome: .orangeCat,
                    state: .aiCoding,
                    wearingHeadphones: action == .listeningMusic,
                    tick: 2,
                    isCelebrating: action == .celebrateFlag,
                    isPetted: action == .idle,
                    isSleeping: action == .curledNap,
                    action: action
                ) else { return false }
                return img.width == 72 && img.height == 48
            }
            check(guardianNavImg?.width == 14 && guardianIconsReady && FloatingPetAction.allCases.count == 16 && floatingActionsReady, "Phase 3 ShopPixelRenderer renders guardian nav icon, 6 guardian icons & all 16 72x48 floating pet actions")

            print("[VERIFY SUMMARY] totalFailures=\(failures.count)")
            exit(failures.isEmpty ? 0 : 1)
        }
    }
}
#endif

@main
struct PawStatMacApp: App {
    @NSApplicationDelegateAdaptor(PawStatAppDelegate.self) private var appDelegate
    // Non-observed reference in `App.body` so 1Hz telemetry NEVER triggers full Scene re-evaluation!
    private let controller: AppController

    init() {
        let ctrl = AppController()
        self.controller = ctrl
        PawStatAppDelegate.sharedController = ctrl
    }

    var body: some Scene {
        // 1. Single-Instance Primary Control Panel Window (macOS 13+ Window scene prevents duplicate stacked windows)
        Window("PawStat", id: "main-panel") {
            MainControlWindowView(controller: controller)
                #if DEBUG
                .onAppear {
                    LiveAppSelfTestRunner.runIfRequested(controller: controller)
                    ReadmeScreenshotExporter.runIfRequested(controller: controller)
                }
                #endif
        }
        .defaultSize(width: 1080, height: 660)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L("关于 PawStat", "About PawStat")) {
                    PawStatAboutPresenter.showStandardAboutPanel(
                        genome: controller.genome,
                        state: controller.snapshot.petActivityState
                    )
                }
            }
            CommandGroup(replacing: .appTermination) {
                Button(L("隐藏主面板（保留菜单栏）", "Hide Main Window (Keep Menu Bar)")) {
                    PawStatAppDelegate.hideMainWindowsAndDockIcon()
                }
                .keyboardShortcut("q", modifiers: [.command])
                Divider()
                Button(L("完全退出 PawStat", "Quit PawStat")) {
                    PawStatAppDelegate.quitApplicationCompletely()
                }
                .keyboardShortcut("q", modifiers: [.command, .option])
            }
        }

        // 2. Graphical macOS Menu Bar Extra (Isolated `MenuBarLabelView` subscribes ONLY to `MenuBarStripModel`)
        MenuBarExtra {
            MenuBarPopoverView(controller: controller)
        } label: {
            MenuBarLabelView(model: controller.menuBarModel)
        }
        .menuBarExtraStyle(.window)
    }
}
#endif
