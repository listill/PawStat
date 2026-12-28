#if os(macOS)
import SwiftUI
import AppKit
import PawStatCore
import PawStatCollector
import PawStatPixelScene

/// Phase 3: Warm Walnut × Parchment Pixel-Game View for Desktop Reach, Pomodoro Focus,
/// Procedural White Noise, and Proactive Hardware & Long-Task Guardian.
struct GuardianFocusView: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme
    @State private var accessibilityTrusted: Bool = MediaPlaybackController.isAccessibilityTrusted

    // Custom Process Rules editor draft state
    @State private var ruleKeywordDraft: String = ""
    @State private var ruleDisplayNameDraft: String = ""
    @State private var ruleTargetStateDraft: PetActivityState = .aiCoding
    @State private var ruleMinCPUDraft: Double = 8.0
    @State private var ruleBubbleDraft: String = ""

    // Custom Pet Bubble Quotes editor draft state
    @State private var quoteTriggerStateDraft: PetActivityState? = nil
    @State private var quoteTextDraft: String = ""

    private static let alertTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private var pageBg: Color {
        theme.isDark ? Color(hex: 0x1B1410) : Color(hex: 0xF2E6D2)
    }

    private var outerBg: Color {
        theme.isDark ? Color(hex: 0x261E18) : Color(hex: 0xF7EEDB)
    }

    private var cardBg: Color {
        theme.isDark ? Color(hex: 0x32261F) : Color(hex: 0xFFFDF7)
    }

    private var woodBorder: Color {
        theme.isDark ? Color(hex: 0x6B4A33) : Color(hex: 0xB88B63)
    }

    private var trayBg: Color {
        theme.isDark ? Color(hex: 0x18100B) : Color(hex: 0xDCC6A4)
    }

    private var trayBorder: Color {
        theme.isDark ? Color(hex: 0x5A3A24) : Color(hex: 0x7A4F30)
    }

    private var keyActiveBg: Color {
        theme.isDark ? Color(hex: 0x4A3121) : Color(hex: 0xFFFDF7)
    }

    private var keyActiveBorder: Color {
        theme.isDark ? Color(hex: 0xD9A05B) : Color(hex: 0x2B2026)
    }

    private var keyShadow: Color {
        theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x5E3E29)
    }

    private var inkPrimary: Color {
        theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
    }

    private var inkSecondary: Color {
        theme.isDark ? Color(hex: 0xD9C2A8) : Color(hex: 0x5C402B)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Row 1: Desktop Reach (Floating Pet + Top Notch Companion)
                HStack(alignment: .top, spacing: 16) {
                    floatingPetCard
                    notchCompanionCard
                }

                // Row 2: Pomodoro Focus + Ambient White Noise
                HStack(alignment: .top, spacing: 16) {
                    pomodoroCard
                    ambientSoundCard
                }

                // Row 3: Proactive Hardware Guardian & Long-Task Watcher
                guardianAlertCard

                // Row 4: Custom Process Rules & Custom Pet Bubble Quotes
                HStack(alignment: .top, spacing: 16) {
                    customProcessRulesCard
                    customPetQuotesCard
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(24)
            .pawThinOverlayScroll()
        }
        .scrollIndicators(.automatic)
        .background(pageBg)
    }

    // MARK: - 1. Desktop Floating Pet Card

    private var floatingPetCard: some View {
        let cfg = controller.guardianConfig
        return walnutCard(iconId: "floating", title: "桌面悬浮小宠", tag: cfg.floatingPetEnabled ? "运行中" : "已收起") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("开启桌面置顶小宠")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(inkPrimary)
                        Text("可自由拖拽到桌面任意角落，轻拍会冒粉红爱心")
                            .font(.system(size: 11))
                            .foregroundStyle(inkSecondary)
                    }
                    Spacer()
                    pixelSwitch(isOn: Binding(
                        get: { controller.guardianConfig.floatingPetEnabled },
                        set: { controller.setFloatingPetEnabled($0) }
                    ))
                }

                HStack {
                    Text("展示形态")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(inkSecondary)
                    Spacer()
                    HStack(spacing: 3.5) {
                        ForEach(FloatingPetMode.allCases) { mode in
                            let active = cfg.floatingPetMode == mode
                            Button {
                                controller.setFloatingPetMode(mode)
                            } label: {
                                Text(mode.displayName)
                                    .font(.system(size: 11, weight: active ? .bold : .semibold))
                                    .foregroundStyle(active ? inkPrimary : inkSecondary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(active ? keyActiveBg : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                    .overlay(alignment: .top) {
                                        if active {
                                            Rectangle().fill(Color(hex: 0xF59E0B)).frame(height: 2).padding(.horizontal, 3.5)
                                        }
                                    }
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                            .stroke(active ? keyActiveBorder : Color.clear, lineWidth: 1.2)
                                    )
                                    .background(
                                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                            .fill(active ? keyShadow : Color.clear)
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
                    .background(trayBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6.5).stroke(trayBorder, lineWidth: 1.1))
                }

                HStack {
                    Text("靠近边缘自动磁吸（≤ 52pt）")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(inkSecondary)
                    Spacer()
                    pixelSwitch(isOn: Binding(
                        get: { controller.guardianConfig.floatingPetSnapToEdge },
                        set: { controller.setFloatingPetSnapToEdge($0) }
                    ))
                }
            }
        }
    }

    // MARK: - 2. Menu Bar Live Activity Card (菜单栏实时活动)

    private var notchCompanionCard: some View {
        let cfg = controller.guardianConfig
        let currentTag = controller.activeMenuBarLiveActivityTag
        return walnutCard(iconId: "notch", title: "菜单栏实时活动", tag: cfg.notchCompanionEnabled ? (currentTag?.text ?? "待机静默") : "已关闭") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("集成进顶部菜单栏图标旁")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(inkPrimary)
                        Text("专注倒计时、小憩睡觉、长任务与音乐动态紧贴宠物图标显示，零额外浮窗")
                            .font(.system(size: 11))
                            .foregroundStyle(inkSecondary)
                    }
                    Spacer()
                    pixelSwitch(isOn: Binding(
                        get: { controller.guardianConfig.notchCompanionEnabled },
                        set: { controller.setNotchCompanionEnabled($0) }
                    ))
                }

                HStack(spacing: 8) {
                    Circle()
                        .fill(currentTag != nil ? Color(hex: currentTag!.accentHex) : Color(hex: 0x34D399))
                        .frame(width: 7, height: 7)
                    Text(currentTag != nil ? "当前菜单栏展示：\(currentTag!.text)" : "已预置 Apple ActivityKit 跨端接口，供 iOS 伴侣联动")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(inkSecondary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(woodBorder.opacity(0.7), lineWidth: 1))

                // Reverse Music Control Accessibility Status Strip
                HStack(spacing: 8) {
                    Text("黑胶反向暂停音乐 App（辅助功能）")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(inkSecondary)
                        .lineLimit(1)
                    Spacer()
                    if accessibilityTrusted {
                        Text("已授权 ✓")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x15803D))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color(hex: 0xBBF7D0))
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    } else {
                        Button {
                            MediaPlaybackController.promptAccessibilityPermission()
                            accessibilityTrusted = MediaPlaybackController.isAccessibilityTrusted
                        } label: {
                            Text("授权反向暂停音乐")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0x3B2314))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color(hex: 0xFCD34D))
                                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(Color(hex: 0x92400E), lineWidth: 1))
                                .pawInteractive(cornerRadius: 4.5, hoverOpacity: 0.08)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onAppear {
                    accessibilityTrusted = MediaPlaybackController.isAccessibilityTrusted
                }
            }
        }
    }

    // MARK: - 3. Pixel Pomodoro Focus Card

    private var pomodoroCard: some View {
        let pomo = controller.pomodoro
        return walnutCard(iconId: "pomodoro", title: "像素番茄专注", tag: "今日完成 \(pomo.completedSessionsToday) 次") {
            VStack(spacing: 12) {
                // Retro Pixel Clock Face
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pomo.isBreakSleepingActive ? "小憩睡觉中 💤" : pomo.phase.displayName)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(
                                pomo.isBreakSleepingActive
                                    ? Color(hex: 0x86EFAC)
                                    : (pomo.isFocusingActive ? Color(hex: 0xFBBF24) : Color(hex: 0xD9C2A8))
                            )
                        Text(pomo.formattedRemaining)
                            .font(.system(size: 32, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(hex: 0xFEF3C7))
                            .monospacedDigit()
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 6) {
                        HStack(spacing: 4) {
                            ForEach([15, 25, 45], id: \.self) { mins in
                                let active = pomo.focusMinutes == mins
                                Button {
                                    controller.selectPomodoroDuration(mins)
                                } label: {
                                    Text("\(mins)分")
                                        .font(.system(size: 10.5, weight: active ? .bold : .semibold, design: .monospaced))
                                        .foregroundStyle(active ? Color(hex: 0x3B2314) : Color(hex: 0xDFC6AA))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(active ? Color(hex: 0xFBBF24) : Color(hex: 0x3F281A))
                                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(Color(hex: 0x9C6A43), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text(
                            pomo.isBreakSleepingActive
                                ? "\(controller.genome.name) 已摘下耳机蜷成团陪睡 Zzz"
                                : "专注完成奖励 +25 鱼干与 +40 XP"
                        )
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(pomo.isBreakSleepingActive ? Color(hex: 0x86EFAC) : Color(hex: 0xD9C2A8))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color(hex: 0x251711))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(pomo.isBreakSleepingActive ? Color(hex: 0x34D399).opacity(0.75) : Color(hex: 0x8A5A36), lineWidth: 1.5))

                PixelSegmentBar(
                    progress: pomo.progress,
                    segments: 24,
                    activeColor: pomo.phase == .shortBreak ? theme.accentGreen : Color(hex: 0xF59E0B),
                    trackColor: trayBg,
                    height: 7,
                    spacing: 2
                )

                HStack(spacing: 8) {
                    pixelButton(
                        pomo.isRunning ? "暂停计时" : (pomo.phase == .idle || pomo.phase == .completed ? "开始专注" : "继续计时"),
                        style: .gold
                    ) {
                        controller.togglePomodoroPause()
                    }
                    pixelButton(pomo.isBreakSleepingActive ? "小憩中 💤" : "小憩睡觉（\(pomo.breakMinutes) 分）", style: pomo.isBreakSleepingActive ? .mint : .warm) {
                        controller.startPomodoroBreak()
                    }
                    pixelButton("重置", style: .warm) {
                        controller.resetPomodoro()
                    }
                    Spacer()
                }
            }
        }
    }

    // MARK: - 4. Procedural Ambient White-Noise Card

    private var ambientSoundCard: some View {
        let cfg = controller.guardianConfig
        return walnutCard(iconId: "sound", title: "暖屋白噪音", tag: cfg.ambientSound.displayName) {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                    ForEach(AmbientSoundKind.allCases) { kind in
                        let active = cfg.ambientSound == kind
                        Button {
                            controller.setAmbientSound(kind)
                        } label: {
                            Text(kind.displayName)
                                .font(.system(size: 11.5, weight: active ? .bold : .semibold))
                                .foregroundStyle(active ? Color(hex: 0x3B2314) : inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7.5)
                                .background(active ? Color(hex: 0xFCD34D) : cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(alignment: .top) {
                                    if active {
                                        Rectangle().fill(Color(hex: 0xF59E0B)).frame(height: 2).padding(.horizontal, 4)
                                    }
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(active ? Color(hex: 0x92400E) : woodBorder.opacity(0.8), lineWidth: active ? 1.4 : 1)
                                )
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(active ? Color(hex: 0x5A3316) : Color.clear)
                                        .offset(y: 1.5)
                                )
                                .pawInteractive(cornerRadius: 6, hoverOpacity: active ? 0.05 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 10) {
                    Text("音量")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(inkSecondary)
                    Slider(
                        value: Binding(
                            get: { controller.guardianConfig.ambientVolume },
                            set: { controller.setAmbientVolume($0) }
                        ),
                        in: 0.05...1.0
                    )
                    .tint(Color(hex: 0xF59E0B))
                    Text("\(Int(round(cfg.ambientVolume * 100)))%")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(inkPrimary)
                        .monospacedDigit()
                        .frame(width: 38, alignment: .trailing)
                }

                HStack(spacing: 10) {
                    pixelButton("试听像素提醒铃", style: .warm) {
                        controller.ambientSoundEngine.playGentleChime()
                    }
                    Text("开启白噪音或专注时，暖屋小伙伴会自动戴上耳机")
                        .font(.system(size: 11))
                        .foregroundStyle(inkSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: - 5. Proactive Hardware Guardian & Long-Task Watcher Card

    private var guardianAlertCard: some View {
        let cfg = controller.guardianConfig
        return walnutCard(iconId: "shield", title: "主动守护与长任务监听", tag: controller.activeLongTaskSummary == nil ? "静默值班中" : "守护长任务中") {
            VStack(alignment: .leading, spacing: 14) {
                // Live Long-Task Status Bar
                HStack(spacing: 10) {
                    if let ico = ShopPixelAssetCache.guardianIconImage(for: controller.activeLongTaskSummary != nil ? "flag" : "shield") {
                        Image(nsImage: ico)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 18, height: 18)
                    }
                    if let task = controller.activeLongTaskSummary {
                        Text("正在守护长任务：\(task.appName)（已持续运行 \(GuardianAlertEngine.formatDuration(task.busySeconds))）")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(theme.accentGreen)
                    } else {
                        Text("静默监听编译、转码与本地推理任务，完成后 \(controller.genome.name) 会举起小旗提醒你")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(inkSecondary)
                    }
                    Spacer()
                    pixelButton("模拟长任务完成", style: .gold) {
                        controller.triggerDemoLongTaskComplete()
                    }
                    pixelButton("模拟高温提醒", style: .warm) {
                        controller.triggerDemoHighTempAlert()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder.opacity(0.85), lineWidth: 1.2))

                // 6 Guardian Rules Grid
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 9) {
                    guardianRuleRow(
                        title: "芯片持续高温",
                        detail: "≥ \(Int(cfg.highTempThresholdC))°C 持续 \(cfg.highTempSustainedSeconds) 秒",
                        isOn: Binding(
                            get: { controller.guardianConfig.highTempEnabled },
                            set: { val in controller.updateGuardianConfig { $0.highTempEnabled = val } }
                        ),
                        stepperAction: (
                            minus: { controller.updateGuardianConfig { $0.highTempThresholdC = max(65, $0.highTempThresholdC - 2) } },
                            plus: { controller.updateGuardianConfig { $0.highTempThresholdC = min(100, $0.highTempThresholdC + 2) } }
                        )
                    )

                    guardianRuleRow(
                        title: "内存与 Swap 高压",
                        detail: "内存告急或 Swap ≥ \(Int(cfg.swapThresholdGB)) GB",
                        isOn: Binding(
                            get: { controller.guardianConfig.memoryAlertEnabled },
                            set: { val in controller.updateGuardianConfig { $0.memoryAlertEnabled = val } }
                        ),
                        stepperAction: (
                            minus: { controller.updateGuardianConfig { $0.swapThresholdGB = max(2, $0.swapThresholdGB - 2) } },
                            plus: { controller.updateGuardianConfig { $0.swapThresholdGB = min(32, $0.swapThresholdGB + 2) } }
                        )
                    )

                    guardianRuleRow(
                        title: "磁盘可用空间不足",
                        detail: "剩余低于 \(Int(cfg.lowDiskMinGB)) GB",
                        isOn: Binding(
                            get: { controller.guardianConfig.lowDiskEnabled },
                            set: { val in controller.updateGuardianConfig { $0.lowDiskEnabled = val } }
                        ),
                        stepperAction: (
                            minus: { controller.updateGuardianConfig { $0.lowDiskMinGB = max(2, $0.lowDiskMinGB - 2) } },
                            plus: { controller.updateGuardianConfig { $0.lowDiskMinGB = min(50, $0.lowDiskMinGB + 2) } }
                        )
                    )

                    guardianRuleRow(
                        title: "单进程异常飙高",
                        detail: "CPU ≥ \(Int(cfg.runawayCpuThreshold))% 持续 \(cfg.runawaySustainedSeconds) 秒",
                        isOn: Binding(
                            get: { controller.guardianConfig.runawayProcessEnabled },
                            set: { val in controller.updateGuardianConfig { $0.runawayProcessEnabled = val } }
                        ),
                        stepperAction: (
                            minus: { controller.updateGuardianConfig { $0.runawayCpuThreshold = max(100, $0.runawayCpuThreshold - 20) } },
                            plus: { controller.updateGuardianConfig { $0.runawayCpuThreshold = min(400, $0.runawayCpuThreshold + 20) } }
                        )
                    )

                    guardianRuleRow(
                        title: "低瓦慢充提醒",
                        detail: "外接供电不足导致掉电时提醒",
                        isOn: Binding(
                            get: { controller.guardianConfig.slowChargingEnabled },
                            set: { val in controller.updateGuardianConfig { $0.slowChargingEnabled = val } }
                        ),
                        stepperAction: nil
                    )

                    guardianRuleRow(
                        title: "长任务完成举旗",
                        detail: "高负载满 \(cfg.longTaskMinBusySeconds) 秒回落空闲即提醒",
                        isOn: Binding(
                            get: { controller.guardianConfig.longTaskEnabled },
                            set: { val in controller.updateGuardianConfig { $0.longTaskEnabled = val } }
                        ),
                        stepperAction: nil
                    )
                }

                // Recent Guardian Event Log
                if !controller.recentGuardianAlerts.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("最近守护播报")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(inkPrimary)
                            Spacer()
                            Button {
                                controller.recentGuardianAlerts.removeAll()
                            } label: {
                                Text("清空记录")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(controller.recentGuardianAlerts.prefix(6)) { event in
                            HStack(spacing: 10) {
                                let iconId = event.kind == .longTaskCompleted ? "flag" : (event.kind == .pomodoroCompleted ? "pomodoro" : "shield")
                                if let ico = ShopPixelAssetCache.guardianIconImage(for: iconId) {
                                    Image(nsImage: ico)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: 16, height: 16)
                                }
                                Text(event.title)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(inkPrimary)
                                Text(event.message)
                                    .font(.system(size: 11))
                                    .foregroundStyle(inkSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                Text(Self.alertTimeFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(event.timestamp))))
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(inkSecondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(woodBorder.opacity(0.65), lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    // MARK: - 6. Custom Process Rules Card

    private var customProcessRulesCard: some View {
        let rules = controller.customAutomation.processRules
        let stateOptions: [(PetActivityState, String)] = [
            (.aiCoding, "专注写码"),
            (.localLLM, "本地炼丹"),
            (.heavyBuild, "编译构建"),
            (.watchingVideo, "影音追剧")
        ]
        let cpuOptions: [Double] = [5, 8, 15, 25]

        return walnutCard(iconId: "flag", title: "自定义进程规则", tag: "\(rules.count) 条规则") {
            VStack(alignment: .leading, spacing: 10) {
                Text("为任意应用（如 Blender、Final Cut Pro、Python 脚本）绑定宠物动作与气泡台词，命中时自动联动小屋。")
                    .font(.system(size: 11))
                    .foregroundStyle(inkSecondary)

                // Quick Preset Chips
                HStack(spacing: 6) {
                    Text("一键预设")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(inkSecondary)
                    ForEach(CustomAutomationConfig.sampleProcessRulePresets) { preset in
                        let exists = rules.contains { $0.keyword.caseInsensitiveCompare(preset.keyword) == .orderedSame }
                        Button {
                            controller.addCustomProcessRule(preset)
                        } label: {
                            Text(exists ? "\(preset.displayName) ✓" : "+ \(preset.displayName)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(exists ? inkSecondary : inkPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(exists ? trayBg.opacity(0.6) : cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(woodBorder.opacity(0.75), lineWidth: 1))
                                .pawInteractive(cornerRadius: 5, hoverOpacity: 0.10)
                        }
                        .buttonStyle(.plain)
                        .disabled(exists)
                    }
                    Spacer(minLength: 0)
                }

                // Inline Add Form
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        warmInputField("进程关键词（如 blender）", text: $ruleKeywordDraft)
                        warmInputField("展示名称（如 Blender 3D）", text: $ruleDisplayNameDraft)
                    }

                    HStack(spacing: 6) {
                        Text("状态")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(inkSecondary)
                        ForEach(stateOptions, id: \.0) { pair in
                            let active = ruleTargetStateDraft == pair.0
                            Button {
                                ruleTargetStateDraft = pair.0
                            } label: {
                                Text(pair.1)
                                    .font(.system(size: 10, weight: active ? .bold : .semibold))
                                    .foregroundStyle(active ? Color(hex: 0x3B2314) : inkPrimary)
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 4)
                                    .background(active ? Color(hex: 0xFBBF24) : cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? Color(hex: 0x7A4F30) : woodBorder.opacity(0.7), lineWidth: 1))
                                    .pawInteractive(cornerRadius: 5)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 4)

                        Text("CPU≥")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(inkSecondary)
                        ForEach(cpuOptions, id: \.self) { thr in
                            let active = abs(ruleMinCPUDraft - thr) < 0.5
                            Button {
                                ruleMinCPUDraft = thr
                            } label: {
                                Text("\(Int(thr))%")
                                    .font(.system(size: 9.5, weight: active ? .bold : .semibold, design: .monospaced))
                                    .foregroundStyle(active ? Color(hex: 0x3B2314) : inkPrimary)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 3.5)
                                    .background(active ? Color(hex: 0xFBBF24) : cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(woodBorder.opacity(0.7), lineWidth: 0.9))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 8) {
                        warmInputField("命中时的宠物气泡台词（可选）", text: $ruleBubbleDraft)
                        Button {
                            let kw = ruleKeywordDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !kw.isEmpty else { return }
                            let name = ruleDisplayNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            let bubble = ruleBubbleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            let newRule = CustomProcessRule(
                                keyword: kw,
                                displayName: name.isEmpty ? kw : name,
                                category: .custom,
                                targetState: ruleTargetStateDraft,
                                customBubbleText: bubble.isEmpty ? nil : bubble,
                                minCPUPercent: ruleMinCPUDraft,
                                isEnabled: true
                            )
                            controller.addCustomProcessRule(newRule)
                            ruleKeywordDraft = ""
                            ruleDisplayNameDraft = ""
                            ruleBubbleDraft = ""
                        } label: {
                            Text("添加规则")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: 0x3B2314))
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(Color(hex: 0xFBBF24))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x7A4F30), lineWidth: 1.2))
                                .pawInteractive(cornerRadius: 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(ruleKeywordDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(10)
                .background(trayBg.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder.opacity(0.6), lineWidth: 1))

                if rules.isEmpty {
                    Text("尚未添加自定义规则，可点击上方预设快速体验。")
                        .font(.system(size: 11))
                        .foregroundStyle(inkSecondary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 6) {
                        ForEach(rules) { rule in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2.5) {
                                    HStack(spacing: 5) {
                                        Text(rule.displayName)
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(inkPrimary)
                                        Text(rule.keyword)
                                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(inkSecondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(trayBg.opacity(0.75))
                                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        Text("\(rule.targetState.displayName) · ≥\(Int(rule.minCPUPercent))%")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(Color(hex: 0xD97706))
                                    }
                                    if let bubble = rule.customBubbleText, !bubble.isEmpty {
                                        Text("“\(bubble)”")
                                            .font(.system(size: 10))
                                            .foregroundStyle(inkSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 4)

                                Button {
                                    controller.previewCustomProcessRule(rule)
                                } label: {
                                    Text("试触发")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(inkPrimary)
                                        .padding(.horizontal, 7.5)
                                        .padding(.vertical, 4)
                                        .background(trayBg.opacity(0.7))
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(woodBorder.opacity(0.75), lineWidth: 1))
                                        .pawInteractive(cornerRadius: 5)
                                }
                                .buttonStyle(.plain)

                                pixelSwitch(isOn: Binding(
                                    get: { rule.isEnabled },
                                    set: { _ in controller.toggleCustomProcessRule(id: rule.id) }
                                ))

                                Button {
                                    controller.deleteCustomProcessRule(id: rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(inkSecondary)
                                        .frame(width: 24, height: 24)
                                        .pawInteractive(cornerRadius: 5)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7.5)
                            .background(cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder.opacity(0.7), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 7. Custom Pet Bubble Quotes Card

    private var customPetQuotesCard: some View {
        let quotes = controller.customAutomation.petQuotes
        let quoteStates: [(PetActivityState?, String)] = [
            (nil, "任意状态"),
            (.idle, "发呆"),
            (.aiCoding, "写码"),
            (.localLLM, "炼丹"),
            (.heavyBuild, "构建"),
            (.overheatOrMemAlert, "高温")
        ]

        return walnutCard(iconId: "notch", title: "自定义宠物气泡台词", tag: "\(quotes.count) 句台词") {
            VStack(alignment: .leading, spacing: 10) {
                Text("写下想让 \(controller.genome.name) 陪你工作时说的话，按状态触发或日常随机冒泡。")
                    .font(.system(size: 11))
                    .foregroundStyle(inkSecondary)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4.5) {
                        Text("时机")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(inkSecondary)
                        ForEach(Array(quoteStates.enumerated()), id: \.offset) { _, pair in
                            let active = quoteTriggerStateDraft == pair.0
                            Button {
                                quoteTriggerStateDraft = pair.0
                            } label: {
                                Text(pair.1)
                                    .font(.system(size: 10, weight: active ? .bold : .semibold))
                                    .foregroundStyle(active ? Color(hex: 0x3B2314) : inkPrimary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(active ? Color(hex: 0xFBBF24) : cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? Color(hex: 0x7A4F30) : woodBorder.opacity(0.7), lineWidth: 1))
                                    .pawInteractive(cornerRadius: 5)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 8) {
                        warmInputField("例如：别忘了喝水，今天也要早点收工！", text: $quoteTextDraft)
                        Button {
                            let trimmed = quoteTextDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            controller.addCustomPetQuote(
                                CustomPetQuote(triggerState: quoteTriggerStateDraft, text: trimmed, isEnabled: true)
                            )
                            quoteTextDraft = ""
                        } label: {
                            Text("添加台词")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: 0x3B2314))
                                .padding(.horizontal, 11)
                                .frame(height: 28)
                                .background(Color(hex: 0xFBBF24))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x7A4F30), lineWidth: 1.2))
                                .pawInteractive(cornerRadius: 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(quoteTextDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            if let line = controller.customAutomation.matchingBubble(
                                for: controller.snapshot.activeAIApps,
                                state: controller.snapshot.petActivityState,
                                seed: Int.random(in: 0...9999)
                            ) {
                                controller.triggerCustomQuotePreview(text: line)
                            } else {
                                controller.triggerCustomQuotePreview(text: "\(controller.genome.name) 正在认真替你看着机器状态哦～")
                            }
                        } label: {
                            Text("试说一句")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(inkPrimary)
                                .padding(.horizontal, 9.5)
                                .frame(height: 28)
                                .background(cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(woodBorder.opacity(0.8), lineWidth: 1.1))
                                .pawInteractive(cornerRadius: 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .background(trayBg.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder.opacity(0.6), lineWidth: 1))

                if quotes.isEmpty {
                    Text("还没有自定义台词，写一句专属于你和 \(controller.genome.name) 的日常暗号吧。")
                        .font(.system(size: 11))
                        .foregroundStyle(inkSecondary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 6) {
                        ForEach(quotes) { quote in
                            HStack(spacing: 8) {
                                Text(quote.triggerState?.displayName ?? "任意状态")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(Color(hex: 0xD97706))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(trayBg.opacity(0.75))
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                                Text(quote.text)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(inkPrimary)
                                    .lineLimit(2)

                                Spacer(minLength: 4)

                                Button {
                                    controller.triggerCustomQuotePreview(text: quote.text)
                                } label: {
                                    Text("试说")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(inkPrimary)
                                        .padding(.horizontal, 7.5)
                                        .padding(.vertical, 4)
                                        .background(trayBg.opacity(0.7))
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(woodBorder.opacity(0.75), lineWidth: 1))
                                        .pawInteractive(cornerRadius: 5)
                                }
                                .buttonStyle(.plain)

                                pixelSwitch(isOn: Binding(
                                    get: { quote.isEnabled },
                                    set: { _ in controller.toggleCustomPetQuote(id: quote.id) }
                                ))

                                Button {
                                    controller.deleteCustomPetQuote(id: quote.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(inkSecondary)
                                        .frame(width: 24, height: 24)
                                        .pawInteractive(cornerRadius: 5)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7.5)
                            .background(cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder.opacity(0.7), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func warmInputField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(inkPrimary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(woodBorder.opacity(0.8), lineWidth: 1))
    }

    // MARK: - Pixel UI Components

    private func walnutCard<Content: View>(
        iconId: String,
        title: String,
        tag: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let ico = ShopPixelAssetCache.guardianIconImage(for: iconId) {
                    Image(nsImage: ico)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 16, height: 16)
                }
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFEF3C7))
                Spacer()
                Text(tag)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xFDE68A))
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(Color.black.opacity(0.24))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: 0xD9A05B).opacity(0.45), lineWidth: 0.9))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9.5)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x452A1B), Color(hex: 0x2F1C12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.2)
            }

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(outerBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0x5A3A24), lineWidth: 1.6)
        )
    }

    private func guardianRuleRow(
        title: String,
        detail: String,
        isOn: Binding<Bool>,
        stepperAction: (minus: () -> Void, plus: () -> Void)?
    ) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(inkPrimary)
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(inkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let step = stepperAction {
                HStack(spacing: 3) {
                    miniStepBtn("−", action: step.minus)
                    miniStepBtn("+", action: step.plus)
                }
            }
            pixelSwitch(isOn: isOn)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder.opacity(0.75), lineWidth: 1))
    }

    private func miniStepBtn(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(inkPrimary)
                .frame(width: 20, height: 20)
                .background(trayBg)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(trayBorder, lineWidth: 1))
                .pawInteractive(cornerRadius: 4, hoverOpacity: 0.12)
        }
        .buttonStyle(.plain)
    }

    private func pixelSwitch(isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            ZStack(alignment: isOn.wrappedValue ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isOn.wrappedValue ? Color(hex: 0xF59E0B) : trayBg)
                    .frame(width: 38, height: 20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(isOn.wrappedValue ? Color(hex: 0x92400E) : trayBorder, lineWidth: 1.3)
                    )
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color(hex: 0xFFFDF7))
                    .frame(width: 14, height: 14)
                    .overlay(RoundedRectangle(cornerRadius: 3.5).stroke(Color(hex: 0x2B2026), lineWidth: 1))
                    .padding(3)
            }
            .pawInteractive(cornerRadius: 5, hoverOpacity: 0.08)
        }
        .buttonStyle(.plain)
    }

    private enum PixelBtnStyle { case gold, mint, warm }

    private func pixelButton(_ title: String, style: PixelBtnStyle, action: @escaping () -> Void) -> some View {
        let fg: Color = switch style {
        case .gold: Color(hex: 0x3B2314)
        case .mint: Color(hex: 0x14532D)
        case .warm: inkPrimary
        }
        let bg: AnyShapeStyle = switch style {
        case .gold:
            AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFCD34D), Color(hex: 0xF59E0B)], startPoint: .top, endPoint: .bottom))
        case .mint:
            AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xBBF7D0), Color(hex: 0x86EFAC)], startPoint: .top, endPoint: .bottom))
        case .warm:
            AnyShapeStyle(keyActiveBg)
        }
        let border: Color = switch style {
        case .gold: Color(hex: 0x92400E)
        case .mint: Color(hex: 0x15803D)
        case .warm: woodBorder
        }
        let shadow: Color = switch style {
        case .gold: Color(hex: 0x5A3316)
        case .mint: Color(hex: 0x166534)
        case .warm: keyShadow
        }

        return Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(fg)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .stroke(border, lineWidth: 1.3)
                )
                .background(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(shadow)
                        .offset(y: 2)
                )
                .pawInteractive(cornerRadius: 5.5, hoverOpacity: 0.08)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Cozy Room Home Quick Focus & Live Activity Modal Sheet

struct FocusQuickStartSheet: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme
    let onOpenFullGuardian: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var sheetBg: Color {
        theme.isDark ? Color(hex: 0x241B16) : Color(hex: 0xF7EEDB)
    }

    private var cardBg: Color {
        theme.isDark ? Color(hex: 0x32261F) : Color(hex: 0xFFFDF7)
    }

    private var woodBorder: Color {
        theme.isDark ? Color(hex: 0x6B4A33) : Color(hex: 0xB88B63)
    }

    private var trayBg: Color {
        theme.isDark ? Color(hex: 0x18100B) : Color(hex: 0xDCC6A4)
    }

    private var trayBorder: Color {
        theme.isDark ? Color(hex: 0x5A3A24) : Color(hex: 0x7A4F30)
    }

    private var inkPrimary: Color {
        theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
    }

    private var inkSecondary: Color {
        theme.isDark ? Color(hex: 0xD9C2A8) : Color(hex: 0x5C402B)
    }

    var body: some View {
        let pomo = controller.pomodoro
        let cfg = controller.guardianConfig

        VStack(spacing: 0) {
            // Top Walnut Signboard Header
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0x22120C))
                        .frame(width: 34, height: 34)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0xD9A05B).opacity(0.75), lineWidth: 1.4))
                    if let ico = ShopPixelAssetCache.guardianIconImage(for: "pomodoro") {
                        Image(nsImage: ico)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 20, height: 20)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("快捷专注与守护")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                    Text("\(controller.genome.name) 随时戴上耳机陪你专注，或蜷成团陪你小憩")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color(hex: 0xDFC6AA))
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                        .frame(width: 26, height: 26)
                        .background(Color(hex: 0x4E3120))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x9C6A43), lineWidth: 1.2))
                        .pawInteractive(cornerRadius: 5, hoverOpacity: 0.14)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                LinearGradient(colors: [Color(hex: 0x3D261A), Color(hex: 0x2B1A11)], startPoint: .top, endPoint: .bottom)
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.5)
            }

            // Body
            VStack(spacing: 14) {
                // 1. Pomodoro Quick Control Block
                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pomo.isBreakSleepingActive ? "小憩睡觉中 💤" : pomo.phase.displayName)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(pomo.isBreakSleepingActive ? Color(hex: 0x86EFAC) : Color(hex: 0xFBBF24))
                            Text(pomo.formattedRemaining)
                                .font(.system(size: 28, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(hex: 0xFEF3C7))
                                .monospacedDigit()
                        }

                        Spacer()

                        HStack(spacing: 4) {
                            ForEach([15, 25, 45], id: \.self) { mins in
                                let active = pomo.focusMinutes == mins
                                Button {
                                    controller.selectPomodoroDuration(mins)
                                } label: {
                                    Text("\(mins)分")
                                        .font(.system(size: 10.5, weight: active ? .bold : .semibold, design: .monospaced))
                                        .foregroundStyle(active ? Color(hex: 0x3B2314) : Color(hex: 0xDFC6AA))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(active ? Color(hex: 0xFBBF24) : Color(hex: 0x3F281A))
                                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 4.5).stroke(Color(hex: 0x9C6A43), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(Color(hex: 0x251711))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(pomo.isBreakSleepingActive ? Color(hex: 0x34D399).opacity(0.75) : Color(hex: 0x8A5A36), lineWidth: 1.4))

                    PixelSegmentBar(
                        progress: pomo.progress,
                        segments: 22,
                        activeColor: pomo.phase == .shortBreak ? theme.accentGreen : Color(hex: 0xF59E0B),
                        trackColor: trayBg,
                        height: 6,
                        spacing: 2
                    )

                    HStack(spacing: 8) {
                        quickActionBtn(
                            pomo.isRunning ? "暂停计时" : (pomo.phase == .idle || pomo.phase == .completed ? "开始专注" : "继续计时"),
                            bg: Color(hex: 0xFBBF24),
                            fg: Color(hex: 0x3B2314),
                            border: Color(hex: 0x92400E),
                            shadow: Color(hex: 0x5A3316)
                        ) {
                            controller.togglePomodoroPause()
                        }

                        quickActionBtn(
                            pomo.isBreakSleepingActive ? "小憩睡觉中 💤" : "小憩睡觉（\(pomo.breakMinutes)分）",
                            bg: pomo.isBreakSleepingActive ? Color(hex: 0x86EFAC) : cardBg,
                            fg: pomo.isBreakSleepingActive ? Color(hex: 0x14532D) : inkPrimary,
                            border: pomo.isBreakSleepingActive ? Color(hex: 0x15803D) : woodBorder,
                            shadow: pomo.isBreakSleepingActive ? Color(hex: 0x166534) : trayBorder
                        ) {
                            controller.startPomodoroBreak()
                        }

                        quickActionBtn(
                            "重置",
                            bg: cardBg,
                            fg: inkSecondary,
                            border: woodBorder,
                            shadow: trayBorder
                        ) {
                            controller.resetPomodoro()
                        }
                        Spacer()
                    }
                }
                .padding(12)
                .background(cardBg.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(woodBorder.opacity(0.8), lineWidth: 1.2))

                // 2. Ambient White Noise 5-Mode Selector + Volume
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        if let ico = ShopPixelAssetCache.guardianIconImage(for: "sound") {
                            Image(nsImage: ico)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 14, height: 14)
                        }
                        Text("暖屋白噪音")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(inkPrimary)
                        Spacer()
                        Text("\(Int(round(cfg.ambientVolume * 100)))%")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(inkSecondary)
                    }

                    HStack(spacing: 5) {
                        ForEach(AmbientSoundKind.allCases) { kind in
                            let active = cfg.ambientSound == kind
                            Button {
                                controller.setAmbientSound(kind)
                            } label: {
                                Text(kind.displayName)
                                    .font(.system(size: 10.5, weight: active ? .bold : .semibold))
                                    .foregroundStyle(active ? Color(hex: 0x3B2314) : inkSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(active ? Color(hex: 0xFCD34D) : cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? Color(hex: 0x92400E) : woodBorder.opacity(0.8), lineWidth: active ? 1.3 : 1))
                                    .pawInteractive(cornerRadius: 5, hoverOpacity: 0.08)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Slider(
                        value: Binding(
                            get: { controller.guardianConfig.ambientVolume },
                            set: { controller.setAmbientVolume($0) }
                        ),
                        in: 0.05...1.0
                    )
                    .tint(Color(hex: 0xF59E0B))
                }
                .padding(12)
                .background(cardBg.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(woodBorder.opacity(0.8), lineWidth: 1.2))

                // 3. Desktop Reach Quick Toggles (Floating Pet + Top Live Activity)
                VStack(spacing: 9) {
                    HStack(spacing: 8) {
                        if let ico = ShopPixelAssetCache.guardianIconImage(for: "floating") {
                            Image(nsImage: ico).interpolation(.none).resizable().frame(width: 14, height: 14)
                        }
                        Text("桌面悬浮小宠")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(inkPrimary)
                        Spacer()
                        HStack(spacing: 3) {
                            ForEach(FloatingPetMode.allCases) { mode in
                                let active = cfg.floatingPetMode == mode
                                Button {
                                    controller.setFloatingPetMode(mode)
                                } label: {
                                    Text(mode.displayName)
                                        .font(.system(size: 10, weight: active ? .bold : .medium))
                                        .foregroundStyle(active ? Color(hex: 0x3B2314) : inkSecondary)
                                        .padding(.horizontal, 7.5)
                                        .padding(.vertical, 3.5)
                                        .background(active ? Color(hex: 0xFCD34D) : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2.5)
                        .background(trayBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5.5).stroke(trayBorder, lineWidth: 1))

                        quickSwitch(isOn: Binding(
                            get: { controller.guardianConfig.floatingPetEnabled },
                            set: { controller.setFloatingPetEnabled($0) }
                        ))
                    }

                    Rectangle().fill(woodBorder.opacity(0.4)).frame(height: 1)

                    HStack(spacing: 8) {
                        if let ico = ShopPixelAssetCache.guardianIconImage(for: "notch") {
                            Image(nsImage: ico).interpolation(.none).resizable().frame(width: 14, height: 14)
                        }
                        Text("菜单栏实时活动")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(inkPrimary)
                        Spacer()
                        Text(controller.activeMenuBarLiveActivityTag?.text ?? "紧贴宠物图标显示")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(inkSecondary)

                        quickSwitch(isOn: Binding(
                            get: { controller.guardianConfig.notchCompanionEnabled },
                            set: { controller.setNotchCompanionEnabled($0) }
                        ))
                    }
                }
                .padding(12)
                .background(cardBg.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(woodBorder.opacity(0.8), lineWidth: 1.2))
            }
            .padding(16)

            // Bottom Bar: Link to Full Guardian Settings
            HStack {
                Button {
                    dismiss()
                    onOpenFullGuardian()
                } label: {
                    HStack(spacing: 5) {
                        if let ico = ShopPixelAssetCache.guardianIconImage(for: "shield") {
                            Image(nsImage: ico).interpolation(.none).resizable().frame(width: 13, height: 13)
                        }
                        Text("更多守护告警设置 →")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(inkPrimary)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5.5).stroke(woodBorder, lineWidth: 1.2))
                    .pawInteractive(cornerRadius: 5.5, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Text("回到暖屋")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0x3B2314))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0xFBBF24))
                        .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5.5).stroke(Color(hex: 0x92400E), lineWidth: 1.2))
                        .pawInteractive(cornerRadius: 5.5, hoverOpacity: 0.08)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(theme.isDark ? Color(hex: 0x1E1510) : Color(hex: 0xEDE0C9))
            .overlay(alignment: .top) {
                Rectangle().fill(woodBorder.opacity(0.65)).frame(height: 1)
            }
        }
        .frame(width: 472)
        .background(sheetBg)
        .overlay(Rectangle().stroke(Color(hex: 0x2B2026), lineWidth: 2))
        .preferredColorScheme(controller.effectiveColorScheme)
    }

    private func quickActionBtn(
        _ title: String,
        bg: Color,
        fg: Color,
        border: Color,
        shadow: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(fg)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(border, lineWidth: 1.2))
                .background(RoundedRectangle(cornerRadius: 5).fill(shadow).offset(y: 1.5))
                .pawInteractive(cornerRadius: 5, hoverOpacity: 0.08)
        }
        .buttonStyle(.plain)
    }

    private func quickSwitch(isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            ZStack(alignment: isOn.wrappedValue ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isOn.wrappedValue ? Color(hex: 0xF59E0B) : trayBg)
                    .frame(width: 36, height: 19)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(isOn.wrappedValue ? Color(hex: 0x92400E) : trayBorder, lineWidth: 1.2))
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color(hex: 0xFFFDF7))
                    .frame(width: 13, height: 13)
                    .overlay(RoundedRectangle(cornerRadius: 3.5).stroke(Color(hex: 0x2B2026), lineWidth: 1))
                    .padding(3)
            }
            .pawInteractive(cornerRadius: 5, hoverOpacity: 0.08)
        }
        .buttonStyle(.plain)
    }
}
#endif
