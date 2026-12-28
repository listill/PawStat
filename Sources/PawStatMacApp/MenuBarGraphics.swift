#if os(macOS)
import Foundation
import SwiftUI
import AppKit
import CoreGraphics
import PawStatCore
import PawStatPixelScene

// MARK: - Configurable Graphical Menu Bar Items (No Weather / Astronomy)

public enum MenuBarItemKind: String, CaseIterable, Identifiable, Codable {
    case petIcon = "pet_icon"
    case cpuCapsule = "cpu_capsule"
    case gpuCapsule = "gpu_capsule"
    case memCapsule = "mem_capsule"
    case ssdCapsule = "ssd_capsule"
    case networkDualLine = "net_dual"
    case tempStacked = "temp_stacked"
    case loadStacked = "load_stacked"
    case wattsStacked = "watts_stacked"
    case batteryStacked = "bat_stacked"
    case worldClock = "utc_clock"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .petIcon: return L("像素宠物圆角图标", "Pixel Pet Icon")
        case .cpuCapsule: return L("CPU 竖条胶囊仪", "CPU Vertical Meter")
        case .gpuCapsule: return L("GPU 竖条胶囊仪", "GPU Vertical Meter")
        case .memCapsule: return L("MEM 内存胶囊仪", "Memory Vertical Meter")
        case .ssdCapsule: return L("SSD 磁盘胶囊仪", "SSD Vertical Meter")
        case .networkDualLine: return L("网络双行实时速", "Network Speed (Up/Down)")
        case .tempStacked: return L("CPU 温度双行", "CPU Temp")
        case .loadStacked: return L("平均负载双行", "Load Average")
        case .wattsStacked: return L("整机功耗双行", "System Power (W)")
        case .batteryStacked: return L("电池余时 / 电量", "Battery & Time Left")
        case .worldClock: return L("世界时钟", "World Clock")
        }
    }

    public var shortTag: String {
        switch self {
        case .petIcon: return L("宠物", "Pet")
        case .cpuCapsule: return L("CPU条", "CPU")
        case .gpuCapsule: return L("GPU条", "GPU")
        case .memCapsule: return L("MEM条", "MEM")
        case .ssdCapsule: return L("SSD条", "SSD")
        case .networkDualLine: return L("网速", "Net")
        case .tempStacked: return L("温度", "Temp")
        case .loadStacked: return L("负载", "Load")
        case .wattsStacked: return L("功耗", "Power")
        case .batteryStacked: return L("电池", "Battery")
        case .worldClock: return "UTC"
        }
    }
}

// MARK: - Configurable Popover Modules (Drag/Reorder/Toggle like modular hardware monitors)

public enum PopoverModuleKind: String, CaseIterable, Identifiable, Codable {
    case pixelRoom = "pixel_room"
    case cpuHistory = "cpu_history"
    case coreRings = "core_rings"
    case loadUptime = "load_uptime"
    case gpuGauges = "gpu_gauges"
    case memoryRings = "memory_rings"
    case disks = "disks"
    case networkBidirectional = "network_bi"
    case sensorsFans = "sensors_fans"
    case batteryBluetooth = "battery_bt"
    case topProcesses = "top_processes"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pixelRoom: return L("像素小屋实时预览", "Live Pixel Room")
        case .cpuHistory: return L("CPU 历史折线图", "CPU History Graph")
        case .coreRings: return L("全核实时曲线格", "Per-Core Sparklines")
        case .loadUptime: return L("平均负载与开机时间", "Load Average & Uptime")
        case .gpuGauges: return L("GPU 算力格卡", "GPU Compute Cards")
        case .memoryRings: return L("统一内存", "Unified Memory")
        case .disks: return L("磁盘容量与外接盘", "Disks & External Drives")
        case .networkBidirectional: return L("网络实时折线图", "Live Network Graph")
        case .sensorsFans: return L("传感器与风扇格卡", "Sensors & Fans")
        case .batteryBluetooth: return L("电池与蓝牙外设", "Battery & Bluetooth")
        case .topProcesses: return L("活跃进程与 AI 监控", "Top Processes & AI Monitor")
        }
    }

    public var subtitle: String {
        switch self {
        case .pixelRoom: return L("320×180 暖色 2.5D 交互像素小屋", "320×180 cozy 2.5D interactive pixel room")
        case .cpuHistory: return L("用户/系统双折线趋势 + SoC 温度", "User/System trend lines + SoC temp")
        case .coreRings: return L("14 核逻辑处理器实时折线格阵", "Per-core live utilization sparkline grid")
        case .loadUptime: return L("1/5/15 分钟负载 + 持续在线时长", "1/5/15 min load average + system uptime")
        case .gpuGauges: return L("GPU / 显存 / 温度 / 功耗格栅卡", "GPU load, VRAM, temp & power tiles")
        case .memoryRings: return L("60 格像素内存矩阵 + 压力格条明细", "60-cell pixel memory grid + pressure breakdown")
        case .disks: return L("Macintosh HD 像素格条与外接盘", "Macintosh HD capacity bar & external volumes")
        case .networkBidirectional: return L("下行/上行双折线实时网速", "Live download/upload dual sparkline")
        case .sensorsFans: return L("CPU 温度 / GPU 温度 / 风扇格卡", "CPU temp, GPU temp & fan RPM tiles")
        case .batteryBluetooth: return L("像素电量格条、余时与蓝牙外设", "Pixel charge bar, time remaining & Bluetooth")
        case .topProcesses: return L("支持 Top 10/15/25、按应用合并与 CPU/内存排序", "Top 10/15/25, app grouping & CPU/RAM sorting")
        }
    }

    public var supportsHoverDetail: Bool {
        self != .pixelRoom
    }
}

public enum MenuBarInkMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto = "跟随壁纸"
    case light = "浅色文字"
    case dark = "深色文字"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return L("跟随壁纸", "Auto")
        case .light: return L("浅色文字", "Light")
        case .dark: return L("深色文字", "Dark")
        }
    }
}

public struct WorldClockCity: Equatable, Identifiable, Sendable {
    public let id: String          // IANA TimeZone identifier (e.g. "Asia/Tokyo")
    public let defaultLabel: String // Compact 3-char menu bar tag (e.g. "TYO")
    public let zhName: String
    public let enName: String

    public var displayName: String { L(zhName, enName) }

    public static let presets: [WorldClockCity] = [
        WorldClockCity(id: "UTC", defaultLabel: "UTC", zhName: "协调世界时 (UTC)", enName: "UTC"),
        WorldClockCity(id: "Asia/Shanghai", defaultLabel: "BJS", zhName: "北京 / 上海", enName: "Beijing / Shanghai"),
        WorldClockCity(id: "Asia/Tokyo", defaultLabel: "TYO", zhName: "东京", enName: "Tokyo"),
        WorldClockCity(id: "Asia/Singapore", defaultLabel: "SGP", zhName: "新加坡", enName: "Singapore"),
        WorldClockCity(id: "Asia/Dubai", defaultLabel: "DXB", zhName: "迪拜", enName: "Dubai"),
        WorldClockCity(id: "Europe/London", defaultLabel: "LON", zhName: "伦敦", enName: "London"),
        WorldClockCity(id: "Europe/Berlin", defaultLabel: "BER", zhName: "柏林 / 巴黎", enName: "Berlin / Paris"),
        WorldClockCity(id: "America/New_York", defaultLabel: "NYC", zhName: "纽约 (美东)", enName: "New York (ET)"),
        WorldClockCity(id: "America/Los_Angeles", defaultLabel: "SFO", zhName: "旧金山 / 洛杉矶 (美西)", enName: "San Francisco (PT)"),
        WorldClockCity(id: "Australia/Sydney", defaultLabel: "SYD", zhName: "悉尼", enName: "Sydney")
    ]
}

public struct MenuBarDisplayConfig: Equatable {
    public var iconOnlyMode: Bool = false
    /// When enabled, automatically switches to rounded pet icon only on notched displays
    /// (`NSScreen.safeAreaInsets.top > 0`), while keeping full metrics on external/non-notched displays.
    public var notchIconOnlyMode: Bool = false
    /// Smart Adaptive mode: stays a 22pt rounded pet icon with a 2px bottom micro status bar during normal load,
    /// and automatically peeks a compact alert pill (e.g. `84°`, `92%`, `MEM!`, `12%`) only during spikes/alerts.
    public var smartAdaptiveMode: Bool = false
    public var inkMode: MenuBarInkMode = .auto
    public var worldClockTimeZoneId: String = "UTC"
    public var worldClockLabel: String = "UTC"
    public var worldClockUse24Hour: Bool = true
    public var activeMenuBarItems: [MenuBarItemKind] = [
        .petIcon,
        .cpuCapsule,
        .gpuCapsule,
        .memCapsule,
        .ssdCapsule,
        .networkDualLine,
        .tempStacked,
        .loadStacked,
        .batteryStacked
    ]
    public var activePopoverModules: [PopoverModuleKind] = [
        .pixelRoom,
        .cpuHistory,
        .coreRings,
        .loadUptime,
        .memoryRings,
        .disks,
        .networkBidirectional,
        .sensorsFans,
        .batteryBluetooth,
        .topProcesses
    ]

    public mutating func toggleMenuBarItem(_ item: MenuBarItemKind) {
        if let idx = activeMenuBarItems.firstIndex(of: item) {
            if activeMenuBarItems.count > 1 {
                activeMenuBarItems.remove(at: idx)
            }
        } else {
            activeMenuBarItems.append(item)
        }
    }

    public mutating func moveMenuBarItem(_ item: MenuBarItemKind, by offset: Int) {
        guard let idx = activeMenuBarItems.firstIndex(of: item) else { return }
        let dest = idx + offset
        guard dest >= 0 && dest < activeMenuBarItems.count else { return }
        activeMenuBarItems.swapAt(idx, dest)
    }

    public mutating func moveMenuBarItem(_ source: MenuBarItemKind, beforeOrAt target: MenuBarItemKind) {
        guard source != target else { return }
        guard let toIdx = activeMenuBarItems.firstIndex(of: target) else { return }
        if let fromIdx = activeMenuBarItems.firstIndex(of: source) {
            guard fromIdx != toIdx else { return }
            activeMenuBarItems.move(fromOffsets: IndexSet(integer: fromIdx), toOffset: toIdx > fromIdx ? toIdx + 1 : toIdx)
        } else {
            activeMenuBarItems.insert(source, at: toIdx)
        }
    }

    public mutating func togglePopoverModule(_ mod: PopoverModuleKind) {
        if let idx = activePopoverModules.firstIndex(of: mod) {
            if activePopoverModules.count > 1 {
                activePopoverModules.remove(at: idx)
            }
        } else {
            activePopoverModules.append(mod)
        }
    }

    public mutating func movePopoverModule(_ mod: PopoverModuleKind, by offset: Int) {
        guard let idx = activePopoverModules.firstIndex(of: mod) else { return }
        let dest = idx + offset
        guard dest >= 0 && dest < activePopoverModules.count else { return }
        activePopoverModules.swapAt(idx, dest)
    }

    public mutating func movePopoverModule(_ source: PopoverModuleKind, beforeOrAt target: PopoverModuleKind) {
        guard source != target else { return }
        guard let toIdx = activePopoverModules.firstIndex(of: target) else { return }
        if let fromIdx = activePopoverModules.firstIndex(of: source) {
            guard fromIdx != toIdx else { return }
            activePopoverModules.move(fromOffsets: IndexSet(integer: fromIdx), toOffset: toIdx > fromIdx ? toIdx + 1 : toIdx)
        } else {
            activePopoverModules.insert(source, at: toIdx)
        }
    }

    public mutating func applyPresetFull() {
        iconOnlyMode = false
        smartAdaptiveMode = false
        activeMenuBarItems = [.petIcon, .cpuCapsule, .gpuCapsule, .memCapsule, .ssdCapsule, .networkDualLine, .tempStacked, .loadStacked, .batteryStacked]
        activePopoverModules = [.pixelRoom, .cpuHistory, .coreRings, .loadUptime, .memoryRings, .disks, .networkBidirectional, .sensorsFans, .batteryBluetooth, .topProcesses]
    }

    public mutating func applyPresetCompact() {
        iconOnlyMode = false
        smartAdaptiveMode = false
        activeMenuBarItems = [.petIcon, .cpuCapsule, .memCapsule, .wattsStacked, .tempStacked]
        activePopoverModules = [.pixelRoom, .cpuHistory, .memoryRings, .sensorsFans, .topProcesses]
    }

    public mutating func applyPresetIconOnly() {
        iconOnlyMode = true
        smartAdaptiveMode = false
    }
}

// MARK: - Crisp Retina Graphical macOS Menu Bar Strip Renderer

public enum MenuBarStripRenderer {
    @MainActor private static var lastLoggedStatusAppearance: String = ""
    @MainActor private static var lastStableIsDarkBar: Bool = true
    @MainActor private static var consecutiveLightBarReads: Int = 0
    @MainActor private static let appStartTime: TimeInterval = ProcessInfo.processInfo.systemUptime
    @MainActor private static var lastDarkBarProbeTime: TimeInterval = 0
    private static let darkBarCacheTTL: TimeInterval = 10.0

    @MainActor
    public static func invalidateDarkStatusBarCache() {
        lastDarkBarProbeTime = 0
    }

    @MainActor
    public static func screenHasNotch(_ screen: NSScreen) -> Bool {
        if screen.safeAreaInsets.top > 0 {
            return true
        }
        if screen.auxiliaryTopLeftArea != nil || screen.auxiliaryTopRightArea != nil {
            return true
        }
        return false
    }

    /// Detects whether the display the user is currently operating on has a physical camera notch.
    /// In multi-monitor setups (e.g. external Main Display + built-in notched MacBook display),
    /// follows the display containing the cursor so moving onto the notched MacBook immediately
    /// collapses the menu bar to icon-only while working on the external monitor keeps full metrics.
    @MainActor
    public static func detectIsActiveScreenNotched() -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        if screens.count == 1 {
            return screenHasNotch(screens[0])
        }
        let mouse = NSEvent.mouseLocation
        if let underMouse = screens.first(where: { $0.frame.contains(mouse) }) {
            return screenHasNotch(underMouse)
        }
        if let main = NSScreen.main {
            return screenHasNotch(main)
        }
        return screenHasNotch(screens[0])
    }

    /// Inspects the real `NSStatusBarWindow` / `NSStatusBarButton` appearance managed by macOS WindowServer.
    /// Strictly filters to the thin top status bar strip (`height <= 50pt`, non-popover, visible),
    /// debounces transient un-composited `VibrantLight` reads at launch / click, and caches steady-state
    /// results for 10 seconds to avoid per-tick AppKit window/appearance traversal.
    @MainActor
    public static func detectIsDarkStatusBar() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let uptimeSinceLaunch = now - appStartTime
        if uptimeSinceLaunch >= 3.0 && lastDarkBarProbeTime > 0 && (now - lastDarkBarProbeTime) < darkBarCacheTTL {
            return lastStableIsDarkBar
        }

        guard let app = NSApp else { return lastStableIsDarkBar }
        let statusWindow = app.windows.first { win in
            let cls = NSStringFromClass(type(of: win))
            let isStatusBarCls = cls == "NSStatusBarWindow"
                || (cls.contains("StatusBar") && !cls.contains("Popover") && !cls.contains("MenuBarExtra"))
            guard isStatusBarCls else { return false }
            return win.isVisible && win.frame.width > 1 && win.frame.height > 0 && win.frame.height <= 50
        }
        guard let statusWindow else { return lastStableIsDarkBar }

        let buttonView = findStatusBarButton(in: statusWindow.contentView)
        let targetAppearance = buttonView?.effectiveAppearance
            ?? statusWindow.contentView?.effectiveAppearance
            ?? statusWindow.effectiveAppearance

        let match = targetAppearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight])
        let rawIsDarkBar = (match == .darkAqua || match == .vibrantDark)

        // Avoid transient 1-frame dark->light flash while macOS is first compositing NSStatusBarWindow
        // over the wallpaper or highlighting the status button on click.
        if rawIsDarkBar {
            consecutiveLightBarReads = 0
            lastStableIsDarkBar = true
        } else {
            if uptimeSinceLaunch < 1.2 {
                // Keep white ink during the initial 1.2s compositing window
                return lastStableIsDarkBar
            }
            consecutiveLightBarReads += 1
            if consecutiveLightBarReads >= 2 {
                lastStableIsDarkBar = false
            }
        }
        lastDarkBarProbeTime = now

        let logKey = "\(targetAppearance.name.rawValue)->\(match?.rawValue ?? "nil")->\(lastStableIsDarkBar)"
        if logKey != lastLoggedStatusAppearance {
            lastLoggedStatusAppearance = logKey
            print("[PawStat] StatusBar appearance detected: \(logKey) (window=\(statusWindow.effectiveAppearance.name.rawValue), app=\(app.effectiveAppearance.name.rawValue))")
            fflush(stdout)
        }
        return lastStableIsDarkBar
    }

    @MainActor
    private static func findStatusBarButton(in view: NSView?) -> NSView? {
        guard let view else { return nil }
        let cls = NSStringFromClass(type(of: view))
        if cls.contains("StatusBarButton") || view is NSButton {
            return view
        }
        for sub in view.subviews {
            if let found = findStatusBarButton(in: sub) {
                return found
            }
        }
        return nil
    }

    @MainActor private static var cachedClockFormatterKey: String = ""
    @MainActor private static var cachedClockFormatter: DateFormatter?

    @MainActor
    public static func formattedWorldClockTime(timeZoneId: String, use24Hour: Bool) -> String {
        let key = "\(timeZoneId)|\(use24Hour)"
        let formatter: DateFormatter
        if let existing = cachedClockFormatter, cachedClockFormatterKey == key {
            formatter = existing
        } else {
            let f = DateFormatter()
            f.timeZone = TimeZone(identifier: timeZoneId) ?? TimeZone(identifier: "UTC")
            f.dateFormat = use24Hour ? "HH:mm" : "h:mm"
            cachedClockFormatter = f
            cachedClockFormatterKey = key
            formatter = f
        }
        return formatter.string(from: Date())
    }

    @MainActor
    private static func sanitizedWorldClockLabel(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "UTC" }
        return String(trimmed.prefix(4)).uppercased()
    }

    // Pre-allocated static fonts, paragraph styles & shadows (zero per-tick allocation!)
    @MainActor private static let livePillFont = NSFont.monospacedSystemFont(ofSize: 10.0, weight: .bold)
    @MainActor private static let capsuleLabelFont = NSFont.systemFont(ofSize: 6.1, weight: .bold)
    @MainActor private static let font80Bold = NSFont.monospacedDigitSystemFont(ofSize: 8.0, weight: .bold)
    @MainActor private static let font88Semi = NSFont.monospacedDigitSystemFont(ofSize: 8.8, weight: .semibold)
    @MainActor private static let font92Semi = NSFont.monospacedDigitSystemFont(ofSize: 9.2, weight: .semibold)
    @MainActor private static let font95Semi = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold)
    @MainActor private static let font100Bold = NSFont.monospacedDigitSystemFont(ofSize: 10.0, weight: .bold)
    @MainActor private static let font105Bold = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)

    @MainActor private static let paraCenter: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        return p
    }()
    @MainActor private static let paraRight: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.alignment = .right
        return p
    }()
    @MainActor private static let paraTruncTail: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byTruncatingTail
        return p
    }()

    @MainActor private static let darkTextShadow: NSShadow = {
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0.0, alpha: 0.55)
        sh.shadowOffset = NSSize(width: 0, height: -0.6)
        sh.shadowBlurRadius = 1.6
        return sh
    }()

    @MainActor private static let capsuleAttrsDark: [NSAttributedString.Key: Any] = [
        .font: capsuleLabelFont,
        .foregroundColor: NSColor(white: 0.98, alpha: 0.96),
        .shadow: darkTextShadow
    ]
    @MainActor private static let capsuleAttrsLight: [NSAttributedString.Key: Any] = [
        .font: capsuleLabelFont,
        .foregroundColor: NSColor(white: 0.12, alpha: 0.96)
    ]

    @MainActor private static let primaryTextDark = NSColor.white
    @MainActor private static let primaryTextLight = NSColor(white: 0.05, alpha: 1.0)
    @MainActor private static let labelTextDark = NSColor(white: 0.98, alpha: 0.96)
    @MainActor private static let labelTextLight = NSColor(white: 0.12, alpha: 0.96)
    @MainActor private static let capsuleStrokeDark = NSColor(white: 1.0, alpha: 0.90)
    @MainActor private static let capsuleStrokeLight = NSColor(white: 0.12, alpha: 0.88)
    @MainActor private static let capsuleBgDark = NSColor(white: 0.0, alpha: 0.30)
    @MainActor private static let capsuleBgLight = NSColor(white: 0.0, alpha: 0.08)
    @MainActor private static let blueFill = NSColor(srgbRed: 0.08, green: 0.56, blue: 1.0, alpha: 1.0)
    @MainActor private static let amberFill = NSColor(srgbRed: 0.98, green: 0.65, blue: 0.06, alpha: 1.0)
    @MainActor private static let slateFill = NSColor(srgbRed: 0.62, green: 0.68, blue: 0.78, alpha: 1.0)
    @MainActor private static let redFill = NSColor(srgbRed: 0.96, green: 0.28, blue: 0.28, alpha: 1.0)
    @MainActor private static let livePillBgDark = NSColor(srgbRed: 0.14, green: 0.10, blue: 0.08, alpha: 0.86)
    @MainActor private static let livePillBgLight = NSColor(srgbRed: 0.98, green: 0.95, blue: 0.88, alpha: 0.94)
    @MainActor private static let livePillTextDark = NSColor(srgbRed: 0.996, green: 0.953, blue: 0.780, alpha: 1.0)
    @MainActor private static let livePillTextLight = NSColor(srgbRed: 0.17, green: 0.11, blue: 0.07, alpha: 1.0)

    @MainActor private static var lastStripFingerprint: String = ""
    @MainActor private static var lastCachedStripImage: NSImage?

    /// Computes a compact auto-expanding alert tag for Smart Adaptive mode.
    /// Returns `nil` during calm operation so the menu bar stays a single 22pt rounded pet icon.
    public static func smartAdaptiveAlertTag(
        snapshot: PawStatSnapshot,
        pomodoro: PomodoroState
    ) -> (text: String, accentHex: UInt32)? {
        if snapshot.thermal.socCelsius >= 80.0 {
            let color: UInt32 = snapshot.thermal.socCelsius >= 90.0 ? 0xEF4444 : 0xF59E0B
            return (String(format: "%.0f°", snapshot.thermal.socCelsius), color)
        }
        if snapshot.memory.pressure == .critical {
            return ("MEM!", 0xEF4444)
        }
        if snapshot.cpu.totalPercent >= 85.0 {
            return (String(format: "%.0f%%", snapshot.cpu.totalPercent), 0x3B82F6)
        }
        if let bat = snapshot.battery, !bat.isPluggedIn, bat.chargePercent <= 15 {
            return ("\(bat.chargePercent)%", 0xEF4444)
        }
        if pomodoro.isFocusingActive && pomodoro.remainingSeconds > 0 && pomodoro.remainingSeconds <= 60 {
            return (pomodoro.formattedRemaining, 0xF59E0B)
        }
        return nil
    }

    @MainActor
    private static func buildFingerprint(
        items: [MenuBarItemKind],
        snapshot: PawStatSnapshot,
        petBadgeCG: CGImage?,
        config: MenuBarDisplayConfig,
        isDarkBar: Bool,
        liveActivityTag: (text: String, accentHex: UInt32)?,
        showMicroStatusBar: Bool
    ) -> String {
        var fp = (isDarkBar ? "D" : "L") + "|" + PawL10n.resolved.rawValue
        if showMicroStatusBar {
            let loadBucket = Int((microStatusSeverity(snapshot: snapshot) * 10.0).rounded())
            fp += "|MB:\(loadBucket)"
        }
        if let tag = liveActivityTag {
            fp += "|LA:\(tag.text):\(tag.accentHex)"
        }
        for item in items {
            switch item {
            case .petIcon:
                let ptrId = petBadgeCG.map { UInt(bitPattern: Unmanaged.passUnretained($0).toOpaque()) } ?? 0
                fp += "|P:\(ptrId)"
            case .cpuCapsule:
                let u = Int((min(100, max(0, snapshot.cpu.userPercent)) * 0.15).rounded())
                let s = Int((min(100, max(0, snapshot.cpu.systemPercent)) * 0.15).rounded())
                fp += "|C:\(u),\(s)"
            case .gpuCapsule:
                let g = Int((min(100, max(0, snapshot.gpu.utilizationPercent)) * 0.15).rounded())
                fp += "|G:\(g)"
            case .memCapsule:
                let total = max(1.0, Double(snapshot.memory.totalBytes))
                let a = Int((Double(snapshot.memory.activeBytes) / total * 15.0).rounded())
                let w = Int((Double(snapshot.memory.wiredBytes) / total * 15.0).rounded())
                let c = Int((Double(snapshot.memory.compressedBytes) / total * 15.0).rounded())
                fp += "|M:\(a),\(w),\(c)"
            case .ssdCapsule:
                let vol = snapshot.volumes.first(where: { !$0.isExternal }) ?? snapshot.volumes.first
                let f = (vol != nil && vol!.totalBytes > 0)
                    ? Int((Double(vol!.totalBytes > vol!.freeBytes ? vol!.totalBytes - vol!.freeBytes : 0) / Double(vol!.totalBytes) * 15.0).rounded())
                    : 8
                fp += "|S:\(f)"
            case .networkDualLine:
                fp += "|N:\(compactSpeed(snapshot.network.txBytesPerSec))/\(compactSpeed(snapshot.network.rxBytesPerSec))"
            case .tempStacked:
                fp += "|T:\(Int(snapshot.thermal.socCelsius.rounded()))"
            case .loadStacked:
                fp += "|O:\(Int((snapshot.cpu.loadAverage1m * 10.0).rounded()))"
            case .wattsStacked:
                fp += "|W:\(Int(snapshot.power.totalWatts.rounded()))"
            case .batteryStacked:
                if let bat = snapshot.battery {
                    fp += "|B:\(bat.chargePercent):\(bat.timeRemainingMinutes ?? -1):\(bat.isPluggedIn ? 1 : 0)"
                } else {
                    fp += "|B:AC:\(Int(snapshot.power.totalWatts.rounded()))"
                }
            case .worldClock:
                let label = sanitizedWorldClockLabel(config.worldClockLabel)
                let timeStr = formattedWorldClockTime(timeZoneId: config.worldClockTimeZoneId, use24Hour: config.worldClockUse24Hour)
                fp += "|U:\(label):\(timeStr)"
            }
        }
        return fp
    }

    private static func microStatusSeverity(snapshot: PawStatSnapshot) -> Double {
        let cpuFrac = min(1.0, max(0.0, snapshot.cpu.totalPercent / 100.0))
        let tempFrac = min(1.0, max(0.0, (snapshot.thermal.socCelsius - 40.0) / 55.0))
        let memBoost: Double = snapshot.memory.pressure == .critical ? 0.95 : (snapshot.memory.pressure == .warn ? 0.68 : 0.0)
        return max(0.12, max(cpuFrac, max(tempFrac, memBoost)))
    }

    @MainActor
    private static func drawPetMicroStatusBar(x: CGFloat, snapshot: PawStatSnapshot, isDarkBar: Bool) {
        let barW: CGFloat = 18
        let barH: CGFloat = 2.0
        let barY: CGFloat = 0.5
        let severity = microStatusSeverity(snapshot: snapshot)
        let fillW = max(3.0, barW * CGFloat(severity))

        let trackColor = isDarkBar ? NSColor(white: 1.0, alpha: 0.22) : NSColor(white: 0.0, alpha: 0.18)
        let fillColor: NSColor
        if severity >= 0.85 {
            fillColor = redFill
        } else if severity >= 0.65 {
            fillColor = amberFill
        } else if severity >= 0.42 {
            fillColor = blueFill
        } else {
            fillColor = NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1.0)
        }

        let trackPath = NSBezierPath(roundedRect: NSRect(x: x, y: barY, width: barW, height: barH), xRadius: 1, yRadius: 1)
        trackColor.setFill()
        trackPath.fill()

        let fillPath = NSBezierPath(roundedRect: NSRect(x: x, y: barY, width: fillW, height: barH), xRadius: 1, yRadius: 1)
        fillColor.setFill()
        fillPath.fill()
    }

    /// Renders a pixel-sharp @2x macOS menu bar NSImage containing vertical capsule meters,
    /// stacked 2-line telemetry cells, optional Menu Bar Live Activity pill, and the rounded pixel pet icon (height = 22pt).
    @MainActor
    public static func renderStrip(
        snapshot: PawStatSnapshot,
        petBadgeCG: CGImage?,
        config: MenuBarDisplayConfig,
        isDarkBar: Bool,
        liveActivityTag: (text: String, accentHex: UInt32)? = nil,
        useCache: Bool = true,
        effectiveIconOnly: Bool? = nil,
        showMicroStatusBar: Bool = false
    ) -> NSImage {
        let iconOnly = effectiveIconOnly ?? config.iconOnlyMode
        let items: [MenuBarItemKind] = iconOnly
            ? [.petIcon]
            : (config.activeMenuBarItems.isEmpty ? [.petIcon] : config.activeMenuBarItems)

        let fingerprint = useCache
            ? buildFingerprint(
                items: items,
                snapshot: snapshot,
                petBadgeCG: petBadgeCG,
                config: config,
                isDarkBar: isDarkBar,
                liveActivityTag: liveActivityTag,
                showMicroStatusBar: showMicroStatusBar
            )
            : ""
        if useCache, fingerprint == lastStripFingerprint, let cached = lastCachedStripImage {
            return cached
        }

        let heightPt: CGFloat = 22
        let gapPt: CGFloat = 6
        let padX: CGFloat = 2

        let livePillWidth: CGFloat = {
            guard let tag = liveActivityTag, !tag.text.isEmpty else { return 0 }
            let sz = NSAttributedString(string: tag.text, attributes: [.font: livePillFont]).size()
            return min(78, ceil(sz.width) + 16)
        }()
        let hasLivePill = livePillWidth > 0
        let petIconIdx = items.firstIndex(of: .petIcon)

        let widths = items.map { widthForItem($0, snapshot: snapshot) }
        let itemsWidth = widths.reduce(0, +) + CGFloat(max(0, items.count - 1)) * gapPt
        let extraLiveWidth = hasLivePill ? (livePillWidth + gapPt) : 0
        let totalWidthPt = max(20, padX * 2 + itemsWidth + extraLiveWidth)

        let scale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0
        let pxW = Int(ceil(totalWidthPt * scale))
        let pxH = Int(ceil(heightPt * scale))

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        rep.size = NSSize(width: totalWidthPt, height: heightPt)

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            let cg = ctx.cgContext

            let primaryText = isDarkBar ? primaryTextDark : primaryTextLight
            let labelText = isDarkBar ? labelTextDark : labelTextLight
            let capsuleStroke = isDarkBar ? capsuleStrokeDark : capsuleStrokeLight
            let capsuleBg = isDarkBar ? capsuleBgDark : capsuleBgLight
            let textShadow: NSShadow? = isDarkBar ? darkTextShadow : nil
            let letterAttrs = isDarkBar ? capsuleAttrsDark : capsuleAttrsLight

            var x = padX
            if hasLivePill && petIconIdx == nil, let tag = liveActivityTag {
                drawLiveActivityPill(x: x, width: livePillWidth, text: tag.text, accentHex: tag.accentHex, isDarkBar: isDarkBar, font: livePillFont)
                x += livePillWidth + gapPt
            }

            for (idx, item) in items.enumerated() {
                let w = widths[idx]
                switch item {
                case .petIcon:
                    if let badge = petBadgeCG {
                        let iconY: CGFloat = showMicroStatusBar ? 3.5 : 2.0
                        let iconSize: CGFloat = showMicroStatusBar ? 16.5 : 18.0
                        let iconX: CGFloat = x + (18.0 - iconSize) * 0.5
                        let iconRect = CGRect(x: iconX, y: iconY, width: iconSize, height: iconSize)
                        cg.draw(badge, in: iconRect)
                    }
                    if showMicroStatusBar {
                        drawPetMicroStatusBar(x: x, snapshot: snapshot, isDarkBar: isDarkBar)
                    }

                case .cpuCapsule:
                    let userFrac = CGFloat(min(1, max(0, snapshot.cpu.userPercent / 100.0)))
                    let sysFrac = CGFloat(min(1 - userFrac, max(0, snapshot.cpu.systemPercent / 100.0)))
                    drawVerticalCapsule(
                        x: x, label: ["C", "P", "U"],
                        segments: [(sysFrac, amberFill), (userFrac, blueFill)],
                        letterAttrs: letterAttrs, stroke: capsuleStroke, bg: capsuleBg, shadow: textShadow
                    )

                case .gpuCapsule:
                    let gpuFrac = CGFloat(min(1, max(0, snapshot.gpu.utilizationPercent / 100.0)))
                    drawVerticalCapsule(
                        x: x, label: ["G", "P", "U"],
                        segments: [(gpuFrac, blueFill)],
                        letterAttrs: letterAttrs, stroke: capsuleStroke, bg: capsuleBg, shadow: textShadow
                    )

                case .memCapsule:
                    let total = max(1.0, Double(snapshot.memory.totalBytes))
                    let act = CGFloat(min(1, max(0, Double(snapshot.memory.activeBytes) / total)))
                    let wir = CGFloat(min(1 - act, max(0, Double(snapshot.memory.wiredBytes) / total)))
                    let cmp = CGFloat(min(1 - act - wir, max(0, Double(snapshot.memory.compressedBytes) / total)))
                    drawVerticalCapsule(
                        x: x, label: ["M", "E", "M"],
                        segments: [(act, blueFill), (wir, amberFill), (cmp, slateFill)],
                        letterAttrs: letterAttrs, stroke: capsuleStroke, bg: capsuleBg, shadow: textShadow
                    )

                case .ssdCapsule:
                    let vol = snapshot.volumes.first(where: { !$0.isExternal }) ?? snapshot.volumes.first
                    let usedFrac: CGFloat = {
                        guard let v = vol, v.totalBytes > 0 else { return 0.5 }
                        let used = v.totalBytes > v.freeBytes ? (v.totalBytes - v.freeBytes) : 0
                        return CGFloat(min(1, max(0.06, Double(used) / Double(v.totalBytes))))
                    }()
                    drawVerticalCapsule(
                        x: x, label: ["S", "S", "D"],
                        segments: [(usedFrac, blueFill)],
                        letterAttrs: letterAttrs, stroke: capsuleStroke, bg: capsuleBg, shadow: textShadow
                    )

                case .networkDualLine:
                    let txStr = "↑ " + compactSpeed(snapshot.network.txBytesPerSec)
                    let rxStr = "↓ " + compactSpeed(snapshot.network.rxBytesPerSec)
                    drawDualLineText(
                        x: x, width: w,
                        top: txStr, bottom: rxStr,
                        topColor: primaryText, bottomColor: primaryText,
                        topFont: font92Semi, bottomFont: font92Semi,
                        alignRight: true, shadow: textShadow
                    )

                case .tempStacked:
                    drawDualLineText(
                        x: x, width: w,
                        top: "CPU", bottom: String(format: "%.0f°", snapshot.thermal.socCelsius),
                        topColor: labelText, bottomColor: snapshot.thermal.socCelsius >= 82 ? redFill : primaryText,
                        topFont: font80Bold, bottomFont: font105Bold,
                        alignRight: false, shadow: textShadow
                    )

                case .loadStacked:
                    drawDualLineText(
                        x: x, width: w,
                        top: "LOA", bottom: String(format: "%.1f", snapshot.cpu.loadAverage1m),
                        topColor: labelText, bottomColor: primaryText,
                        topFont: font80Bold, bottomFont: font105Bold,
                        alignRight: false, shadow: textShadow
                    )

                case .wattsStacked:
                    drawDualLineText(
                        x: x, width: w,
                        top: "PWR", bottom: String(format: "%.0fW", snapshot.power.totalWatts),
                        topColor: labelText, bottomColor: primaryText,
                        topFont: font80Bold, bottomFont: font105Bold,
                        alignRight: false, shadow: textShadow
                    )

                case .batteryStacked:
                    if let bat = snapshot.battery {
                        let topText: String
                        if let mins = bat.timeRemainingMinutes {
                            topText = String(format: "%d:%02d", mins / 60, mins % 60)
                        } else {
                            topText = bat.isPluggedIn ? "AC" : "BAT"
                        }
                        drawDualLineText(
                            x: x, width: w,
                            top: topText, bottom: "\(bat.chargePercent)%",
                            topColor: primaryText, bottomColor: primaryText,
                            topFont: font88Semi, bottomFont: font100Bold,
                            alignRight: false, shadow: textShadow
                        )
                    } else {
                        drawDualLineText(
                            x: x, width: w,
                            top: "AC", bottom: String(format: "%.0fW", snapshot.power.totalWatts),
                            topColor: labelText, bottomColor: primaryText,
                            topFont: font80Bold, bottomFont: font100Bold,
                            alignRight: false, shadow: textShadow
                        )
                    }

                case .worldClock:
                    let clockTop = sanitizedWorldClockLabel(config.worldClockLabel)
                    let clockBottom = formattedWorldClockTime(timeZoneId: config.worldClockTimeZoneId, use24Hour: config.worldClockUse24Hour)
                    drawDualLineText(
                        x: x, width: w,
                        top: clockTop, bottom: clockBottom,
                        topColor: labelText, bottomColor: primaryText,
                        topFont: font80Bold, bottomFont: font95Semi,
                        alignRight: false, shadow: textShadow
                    )
                }

                x += w + gapPt

                if hasLivePill && petIconIdx == idx, let tag = liveActivityTag {
                    drawLiveActivityPill(x: x, width: livePillWidth, text: tag.text, accentHex: tag.accentHex, isDarkBar: isDarkBar, font: livePillFont)
                    x += livePillWidth + gapPt
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        let img = NSImage(size: NSSize(width: totalWidthPt, height: heightPt))
        img.addRepresentation(rep)
        img.isTemplate = false
        if useCache {
            lastStripFingerprint = fingerprint
            lastCachedStripImage = img
        }
        return img
    }

    @MainActor
    private static func drawLiveActivityPill(
        x: CGFloat,
        width: CGFloat,
        text: String,
        accentHex: UInt32,
        isDarkBar: Bool,
        font: NSFont
    ) {
        let r = CGFloat((accentHex >> 16) & 0xFF) / 255.0
        let g = CGFloat((accentHex >> 8) & 0xFF) / 255.0
        let b = CGFloat(accentHex & 0xFF) / 255.0
        let accent = NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)

        let pillRect = NSRect(x: x, y: 2.5, width: width, height: 17.0)
        let path = NSBezierPath(roundedRect: pillRect, xRadius: 5.0, yRadius: 5.0)
        (isDarkBar ? livePillBgDark : livePillBgLight).setFill()
        path.fill()

        accent.withAlphaComponent(isDarkBar ? 0.85 : 0.90).setStroke()
        path.lineWidth = 1.0
        path.stroke()

        let dotRect = NSRect(x: x + 5.0, y: pillRect.midY - 2.6, width: 5.2, height: 5.2)
        let dotPath = NSBezierPath(ovalIn: dotRect)
        accent.setFill()
        dotPath.fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: isDarkBar ? livePillTextDark : livePillTextLight,
            .paragraphStyle: paraTruncTail
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let textRect = NSRect(
            x: x + 13.0,
            y: pillRect.midY - (s.size().height * 0.5) - 0.3,
            width: max(8, width - 17.0),
            height: s.size().height
        )
        s.draw(in: textRect)
    }

    private static func widthForItem(_ item: MenuBarItemKind, snapshot: PawStatSnapshot) -> CGFloat {
        switch item {
        case .petIcon: return 18
        case .cpuCapsule, .gpuCapsule, .memCapsule, .ssdCapsule: return 18
        case .networkDualLine: return 58
        case .tempStacked: return 26
        case .loadStacked: return 26
        case .wattsStacked: return 28
        case .batteryStacked: return 34 // Fits "100%" without ever clipping!
        case .worldClock: return 34
        }
    }

    private static func drawVerticalCapsule(
        x: CGFloat,
        label: [String],
        segments: [(CGFloat, NSColor)],
        letterAttrs: [NSAttributedString.Key: Any],
        stroke: NSColor,
        bg: NSColor,
        shadow: NSShadow?
    ) {
        let ys: [CGFloat] = [13.5, 7.6, 1.7]
        for (i, ch) in label.prefix(3).enumerated() {
            let s = NSAttributedString(string: ch, attributes: letterAttrs)
            let sz = s.size()
            s.draw(at: NSPoint(x: x + (7.0 - sz.width) * 0.5, y: ys[i]))
        }

        let capRect = NSRect(x: x + 8.5, y: 2.2, width: 8.4, height: 17.6)
        let outerPath = NSBezierPath(roundedRect: capRect, xRadius: 2.5, yRadius: 2.5)
        bg.setFill()
        outerPath.fill()

        let innerRect = capRect.insetBy(dx: 1.5, dy: 1.5)
        let clipPath = NSBezierPath(roundedRect: innerRect, xRadius: 1.3, yRadius: 1.3)
        NSGraphicsContext.saveGraphicsState()
        clipPath.addClip()
        var curY = innerRect.minY
        for (frac, color) in segments where frac > 0.005 {
            let segH = max(1.8, innerRect.height * frac)
            color.setFill()
            NSRect(x: innerRect.minX, y: curY, width: innerRect.width, height: segH).fill()
            curY += segH
        }
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        if let shadow { shadow.set() }
        stroke.setStroke()
        outerPath.lineWidth = 1.15
        outerPath.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    @MainActor
    private static func drawDualLineText(
        x: CGFloat,
        width: CGFloat,
        top: String,
        bottom: String,
        topColor: NSColor,
        bottomColor: NSColor,
        topFont: NSFont,
        bottomFont: NSFont,
        alignRight: Bool,
        shadow: NSShadow?
    ) {
        let para = alignRight ? paraRight : paraCenter

        var topAttrs: [NSAttributedString.Key: Any] = [
            .font: topFont,
            .foregroundColor: topColor,
            .paragraphStyle: para
        ]
        var botAttrs: [NSAttributedString.Key: Any] = [
            .font: bottomFont,
            .foregroundColor: bottomColor,
            .paragraphStyle: para
        ]
        if let shadow {
            topAttrs[.shadow] = shadow
            botAttrs[.shadow] = shadow
        }

        NSString(string: top).draw(in: NSRect(x: x, y: 11.2, width: width, height: 10.5), withAttributes: topAttrs)
        NSString(string: bottom).draw(in: NSRect(x: x, y: 0.7, width: width, height: 11.5), withAttributes: botAttrs)
    }

    private static func compactSpeed(_ bps: UInt64) -> String {
        if bps >= 1_048_576 {
            return String(format: "%.1f MB/s", Double(bps) / 1_048_576.0)
        }
        let kb = max(0, bps / 1024)
        return "\(kb) KB/s"
    }
}
#endif
