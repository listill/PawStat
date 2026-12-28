#if os(macOS)
import SwiftUI
import AppKit
import Combine
import PawStatCore
import PawStatCollector

// MARK: - 5. Level-3 Disk / Volume / S.M.A.R.T. Inspector

struct TertiaryDiskDetailView: View {
    let mountPoint: String
    let volumeName: String
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var detail: DiskDetailSnapshot? = nil
    @State private var copiedKey: String? = nil
    @State private var ejectMessage: String? = nil
    @State private var ejectSucceeded: Bool = false

    private var liveVolume: VolumeMetrics? {
        controller.snapshot.volumes.first(where: { $0.mountPoint == mountPoint })
    }

    private func refreshAsync() async {
        let mp = mountPoint
        let name = volumeName
        let captured = await Task.detached(priority: .utility) {
            DiskDetailInspector.inspect(mountPoint: mp, fallbackName: name)
        }.value
        guard !Task.isCancelled else { return }
        detail = captured
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(alignment: .leading, spacing: 10) {
            if let detail {
                headerBar(detail)
                capacityCard(detail)
                hardwareCard(detail)
                ioCard(detail)
                actionsBar(detail)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取磁盘信息…", "Inspecting volume…"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.vertical, 12)
            }
        }
        .task {
            while !Task.isCancelled {
                if !ejectSucceeded {
                    await refreshAsync()
                }
                try? await Task.sleep(for: .seconds(3.5))
            }
        }
    }

    private func headerBar(_ detail: DiskDetailSnapshot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: detail.isExternal ? "externaldrive.fill" : "internaldrive.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(detail.isExternal ? theme.accentAmber : theme.accentBlue)
            Text(detail.name)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(detail.fileSystem)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.accentBlue)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(theme.accentBlue.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            Text(detail.isExternal ? L("外接", "External") : L("内置", "Internal"))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(theme.rowBg)
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
        }
    }

    private func capacityCard(_ detail: DiskDetailSnapshot) -> some View {
        let usedFrac = detail.totalBytes > 0 ? Double(detail.usedBytes) / Double(detail.totalBytes) : 0
        let barColor: Color = usedFrac >= 0.90 ? theme.accentRed : (usedFrac >= 0.80 ? theme.accentAmber : theme.accentBlue)

        return TertiaryCard(
            title: L("存储空间分布", "Storage Capacity"),
            trailingBadge: String(format: "%.0f%% %@", detail.usedPercent, L("已用", "Used")),
            trailingColor: barColor,
            theme: theme
        ) {
            PixelSegmentBar(progress: usedFrac, segments: 20, activeColor: barColor, trackColor: theme.controlBg, height: 6, spacing: 1.5)

            VStack(spacing: 3) {
                plainRow(L("总容量", "Total"), ByteFormatter.formatBytes(detail.totalBytes))
                plainRow(L("已使用", "Used"), ByteFormatter.formatBytes(detail.usedBytes), color: barColor)
                plainRow(L("可用空间", "Available"), ByteFormatter.formatBytes(detail.freeBytes), color: theme.accentGreen)
                if detail.purgeableBytes > 10_000_000 {
                    plainRow(L("可清除缓存 (Purgeable)", "Purgeable"), ByteFormatter.formatBytes(detail.purgeableBytes), color: theme.accentAmber)
                }
            }
        }
    }

    private func hardwareCard(_ detail: DiskDetailSnapshot) -> some View {
        let smartOk = detail.smartStatus?.lowercased().contains("verified") == true
        let smartText: String = {
            guard let s = detail.smartStatus else { return L("正常", "Verified") }
            if s.lowercased().contains("verified") { return L("良好 (Verified)", "Verified") }
            return s
        }()

        return TertiaryCard(
            title: L("磁盘硬件与 S.M.A.R.T.", "Drive Hardware & S.M.A.R.T."),
            trailingBadge: smartText,
            trailingColor: smartOk || detail.smartStatus == nil ? theme.accentGreen : theme.accentRed,
            theme: theme
        ) {
            VStack(spacing: 2) {
                TertiaryCopyableRow(label: L("挂载路径", "Mount Point"), value: detail.mountPoint, theme: theme, copiedKey: $copiedKey)
                TertiaryCopyableRow(label: L("设备节点", "Device Node"), value: detail.deviceNode, valueColor: theme.textSecondary, theme: theme, copiedKey: $copiedKey)
                if let model = detail.mediaModel {
                    plainRow(L("介质型号", "Model"), model)
                }
                if let bus = detail.busProtocol {
                    let mediumSuffix = detail.isSolidState == true ? " · SSD" : ""
                    plainRow(L("总线协议", "Bus / Protocol"), bus + mediumSuffix, color: theme.accentBlue)
                }
                if detail.isReadOnly {
                    plainRow(L("访问权限", "Access"), L("只读", "Read-Only"), color: theme.accentAmber)
                }
            }
        }
    }

    private func ioCard(_ detail: DiskDetailSnapshot) -> some View {
        let readRate = liveVolume?.readBytesPerSec ?? 0
        let writeRate = liveVolume?.writeBytesPerSec ?? 0

        return TertiaryCard(title: L("实时与累计读写 I/O", "Live & Lifetime Disk I/O"), theme: theme) {
            HStack(spacing: 6) {
                ioTile(
                    title: L("实时读取", "Read /s"),
                    value: ByteFormatter.formatSpeed(readRate),
                    sub: L("累计 \(ByteFormatter.formatBytes(detail.lifetimeReadBytes))", "Total \(ByteFormatter.formatBytes(detail.lifetimeReadBytes))"),
                    color: theme.accentBlue
                )
                ioTile(
                    title: L("实时写入", "Write /s"),
                    value: ByteFormatter.formatSpeed(writeRate),
                    sub: L("累计 \(ByteFormatter.formatBytes(detail.lifetimeWriteBytes))", "Total \(ByteFormatter.formatBytes(detail.lifetimeWriteBytes))"),
                    color: theme.accentGreen
                )
            }
        }
    }

    private func actionsBar(_ detail: DiskDetailSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    DiskDetailInspector.openInFinder(mountPoint: detail.mountPoint)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.system(size: 10))
                        Text(L("访达打开", "Finder"))
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(theme.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6.5).stroke(theme.borderDefault, lineWidth: 1))
                    .pawInteractive(cornerRadius: 6.5, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)

                Button {
                    DiskDetailInspector.openInTerminal(mountPoint: detail.mountPoint)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "terminal")
                            .font(.system(size: 10))
                        Text(L("终端打开", "Terminal"))
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(theme.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6.5).stroke(theme.borderDefault, lineWidth: 1))
                    .pawInteractive(cornerRadius: 6.5, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)

                if detail.canEject {
                    Button {
                        if let err = DiskDetailInspector.ejectVolume(mountPoint: detail.mountPoint) {
                            ejectMessage = err
                            ejectSucceeded = false
                        } else {
                            ejectSucceeded = true
                            ejectMessage = L("已安全推出 \(detail.name)", "Safely ejected \(detail.name)")
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "eject.fill")
                                .font(.system(size: 9.5))
                            Text(L("安全推出", "Eject"))
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(theme.accentAmber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.accentAmber.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6.5).stroke(theme.accentAmber.opacity(0.35), lineWidth: 1))
                        .pawInteractive(cornerRadius: 6.5, hoverOpacity: 0.10)
                    }
                    .buttonStyle(.plain)
                    .disabled(ejectSucceeded)
                }
            }

            if let ejectMessage {
                Text(ejectMessage)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(ejectSucceeded ? theme.accentGreen : theme.accentRed)
            }
        }
    }

    private func ioTile(title: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(theme.textMuted)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
                .monospacedDigit()
            Text(sub)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .padding(7.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
    }

    private func plainRow(_ label: String, _ value: String, color: Color? = nil) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(color ?? theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
    }
}

// MARK: - 6. Level-3 Battery & Power Adapter Deep Health Inspector

struct TertiaryBatteryDetailView: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var detail: BatteryDetailSnapshot? = nil

    private func formatMinutes(_ mins: Int) -> String {
        let h = mins / 60
        let m = mins % 60
        if h > 0 { return L("\(h)时 \(m)分", "\(h)h \(m)m") }
        return L("\(m) 分钟", "\(m) min")
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L("电池深度体检与电源", "Battery Health & Power"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 4)
                if let detail {
                    if detail.isLowPowerMode {
                        Text(L("低电量模式", "Low Power"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.accentAmber)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(theme.accentAmber.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    } else {
                        Text(detail.isPluggedIn ? L("外接供电", "AC Power") : L("电池供电", "On Battery"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(detail.isPluggedIn ? theme.accentGreen : theme.accentBlue)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background((detail.isPluggedIn ? theme.accentGreen : theme.accentBlue).opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    }
                }
            }

            if let detail {
                if detail.isBatteryPresent {
                    batteryBody(detail)
                } else {
                    desktopACBody
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取电池与电源信息…", "Reading battery & power status…"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.vertical, 12)
            }

            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.batteryblock")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("打开系统电池与节能设置", "Open Battery Settings"))
                        .font(.system(size: 10.5, weight: .medium))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6.5)
                .background(theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderDefault, lineWidth: 1))
                .pawInteractive(cornerRadius: 7, hoverOpacity: 0.10)
            }
            .buttonStyle(.plain)
        }
        .task {
            while !Task.isCancelled {
                let captured = await Task.detached(priority: .utility) {
                    BatteryDetailInspector.capture()
                }.value
                guard !Task.isCancelled else { break }
                detail = captured
                try? await Task.sleep(for: .seconds(3.0))
            }
        }
    }

    @ViewBuilder
    private func batteryBody(_ detail: BatteryDetailSnapshot) -> some View {
        let chargeColor: Color = detail.chargePercent <= 20 ? theme.accentRed : (detail.isCharging ? theme.accentGreen : theme.accentBlue)

        HStack(spacing: 6) {
            kpiTile(L("当前电量", "Charge"), "\(detail.chargePercent)%", chargeColor)
            kpiTile(L("最大容量", "Health"), "\(detail.healthPercent)%", detail.conditionHealthy ? theme.accentGreen : theme.accentAmber)
            kpiTile(L("循环次数", "Cycles"), "\(detail.cycleCount)", theme.textPrimary)
            if let temp = detail.temperatureCelsius {
                kpiTile(L("电芯温度", "Temp"), String(format: "%.1f°", temp), temp >= 38 ? theme.accentAmber : theme.textSecondary)
            }
        }

        TertiaryCard(
            title: L("电芯容量与实时电气", "Cell Capacity & Electrical"),
            trailingBadge: detail.conditionHealthy ? L("状态正常", "Normal") : L("建议维修", "Service"),
            trailingColor: detail.conditionHealthy ? theme.accentGreen : theme.accentAmber,
            theme: theme
        ) {
            PixelSegmentBar(progress: Double(detail.chargePercent) / 100.0, segments: 20, activeColor: chargeColor, trackColor: theme.controlBg, height: 5.5, spacing: 1.5)

            VStack(spacing: 3) {
                let statusText: String = {
                    if detail.isCharging { return L("充电中", "Charging") }
                    if detail.fullyCharged { return L("已充满（电源直供）", "Fully Charged (AC)") }
                    if detail.isPluggedIn { return L("已插电（暂停充电）", "Plugged In (Not Charging)") }
                    return L("放电中", "Discharging")
                }()
                infoRow(L("电源状态", "State"), statusText, color: chargeColor)
                if let mins = detail.timeRemainingMinutes {
                    infoRow(detail.isCharging ? L("预计充满", "Time to Full") : L("预计续航", "Time Remaining"), formatMinutes(mins))
                }
                if let maxM = detail.maxCapacityMah, let desM = detail.designCapacityMah {
                    infoRow(L("满充 / 设计容量", "Full / Design"), "\(maxM) / \(desM) mAh")
                }
                if let curM = detail.currentCapacityMah {
                    infoRow(L("当前剩余容量", "Current Capacity"), "\(curM) mAh", color: theme.textSecondary)
                }
                if let v = detail.voltageMv {
                    infoRow(L("电芯电压", "Voltage"), String(format: "%.2f V (%d mV)", Double(v) / 1000.0, v))
                }
                if let a = detail.amperageMa {
                    let sign = a > 0 ? "+" : ""
                    infoRow(L("实时电流", "Amperage"), "\(sign)\(a) mA", color: a >= 0 ? theme.accentGreen : theme.accentAmber)
                }
                infoRow(L("充放电功率", "Battery Power"), String(format: "%.1f W", detail.wattage), color: theme.accentBlue)
            }
        }

        if detail.isPluggedIn || detail.adapterWatts != nil {
            TertiaryCard(
                title: L("外接电源适配器 (USB-C / MagSafe)", "Power Adapter"),
                trailingBadge: detail.adapterWatts.map { "\($0) W" },
                trailingColor: theme.accentGreen,
                theme: theme
            ) {
                VStack(spacing: 3) {
                    if let name = detail.adapterName {
                        infoRow(L("适配器型号", "Adapter"), name)
                    }
                    if let w = detail.adapterWatts {
                        infoRow(L("额定输出功率", "Rated Output"), "\(w) W", color: theme.accentGreen)
                    }
                    if let av = detail.adapterVoltageMv, let ac = detail.adapterCurrentMa, av > 0, ac > 0 {
                        infoRow(L("协商档位", "PD Negotiation"), String(format: "%.1f V · %.2f A", Double(av) / 1000.0, Double(ac) / 1000.0))
                    }
                }
            }
        }
    }

    private var desktopACBody: some View {
        let snap = controller.snapshot
        return TertiaryCard(title: L("桌面主机供电状态", "Desktop AC Power"), theme: theme) {
            VStack(spacing: 3) {
                infoRow(L("供电模式", "Power Source"), L("交流电源常亮供电", "Wall AC Power"), color: theme.accentGreen)
                infoRow(L("整机实时功耗", "System Power"), String(format: "%.1f W", snap.power.totalWatts), color: theme.accentAmber)
                infoRow("CPU / GPU / ANE", String(format: "%.1fW / %.1fW / %.1fW", snap.power.cpuWatts, snap.power.gpuWatts, snap.power.aneWatts))
                infoRow(L("今日预估电费", "Est. Cost Today"), controller.todayCostFormatted, color: theme.accentBlue)
            }
        }
    }

    private func kpiTile(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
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

    private func infoRow(_ label: String, _ value: String, color: Color? = nil) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(color ?? theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

// MARK: - 7. Level-3 Bluetooth Peripheral Detail Inspector (AirPods L/R/Case + HID)

struct TertiaryBluetoothDetailView: View {
    let deviceName: String
    @ObservedObject var controller: AppController
    let theme: PawTheme

    private var device: BluetoothBatteryDevice? {
        controller.snapshot.bluetoothDevices.first(where: { $0.name == deviceName })
    }

    private func symbolName(for kind: BluetoothDeviceKind) -> String {
        switch kind {
        case .airPodsPro: return "airpodspro"
        case .airPodsGen3Or4: return "airpods.gen3"
        case .airPods: return "airpods"
        case .airPodsMax: return "airpodsmax"
        case .beatsEarbuds: return "beats.earphones"
        case .beatsHeadphones, .headphones: return "headphones"
        case .keyboard: return "keyboard"
        case .mouse: return "magicmouse"
        case .trackpad: return "trackpad"
        case .gamepad: return "gamecontroller.fill"
        case .speaker: return "hifispeaker.fill"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }

    private func kindTitle(_ kind: BluetoothDeviceKind) -> String {
        switch kind {
        case .airPodsPro: return "AirPods Pro"
        case .airPodsGen3Or4: return "AirPods"
        case .airPods: return "AirPods"
        case .airPodsMax: return "AirPods Max"
        case .beatsEarbuds: return L("Beats 耳机", "Beats Earbuds")
        case .beatsHeadphones: return L("Beats 头戴耳机", "Beats Headphones")
        case .headphones: return L("蓝牙耳机", "Headphones")
        case .keyboard: return L("无线键盘", "Wireless Keyboard")
        case .mouse: return L("无线鼠标", "Wireless Mouse")
        case .trackpad: return L("触控板", "Trackpad")
        case .gamepad: return L("游戏手柄", "Game Controller")
        case .speaker: return L("蓝牙音箱", "Bluetooth Speaker")
        case .other: return L("蓝牙外设", "Bluetooth Device")
        }
    }

    private func batteryColor(_ pct: Int) -> Color {
        if pct <= 15 { return theme.accentRed }
        if pct <= 30 { return theme.accentAmber }
        return theme.accentGreen
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(alignment: .leading, spacing: 10) {
            if let dev = device {
                HStack(spacing: 9) {
                    Image(systemName: symbolName(for: dev.kind))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(theme.accentBlue)
                        .frame(width: 32, height: 32)
                        .background(theme.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderDefault, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(dev.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text(dev.modelSubtitle ?? kindTitle(dev.kind))
                            .font(.system(size: 10))
                            .foregroundStyle(theme.textMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if dev.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.accentGreen)
                    }
                    Text("\(dev.percent)%")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(batteryColor(dev.percent))
                }

                // Multi-part AirPods L / R / Case breakdown if available
                if dev.leftPercent != nil || dev.rightPercent != nil || dev.casePercent != nil {
                    TertiaryCard(title: L("分体电量详情", "Component Battery Levels"), theme: theme) {
                        HStack(spacing: 6) {
                            if let l = dev.leftPercent {
                                componentTile(L("左耳 L", "Left"), l)
                            }
                            if let r = dev.rightPercent {
                                componentTile(L("右耳 R", "Right"), r)
                            }
                            if let c = dev.casePercent {
                                componentTile(L("充电盒", "Case"), c)
                            }
                        }
                    }
                } else {
                    TertiaryCard(title: L("电量状态", "Battery Level"), theme: theme) {
                        PixelSegmentBar(progress: Double(dev.percent) / 100.0, segments: 18, activeColor: batteryColor(dev.percent), trackColor: theme.controlBg, height: 6, spacing: 1.5)
                        HStack {
                            Text(dev.isCharging ? L("正在充电", "Charging") : L("已连接", "Connected"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text("\(dev.percent)%")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(batteryColor(dev.percent))
                        }
                    }
                }

                TertiaryCard(title: L("外设识别信息", "Device Metadata"), theme: theme) {
                    VStack(spacing: 3) {
                        metaRow(L("设备类型", "Category"), kindTitle(dev.kind))
                        if let vid = dev.vendorId {
                            let vendorLabel = (vid == 0x004C || vid == 0x05AC) ? String(format: "0x%04X (Apple)", vid) : String(format: "0x%04X", vid)
                            metaRow("Vendor ID", vendorLabel)
                        }
                        if let pid = dev.productId {
                            metaRow("Product ID", String(format: "0x%04X", pid))
                        }
                        metaRow(L("连接状态", "Status"), L("已连接", "Connected"), color: theme.accentGreen)
                    }
                }
            } else {
                Text(L("该蓝牙设备当前已断开连接", "This Bluetooth device is currently disconnected"))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textMuted)
            }

            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("打开系统蓝牙设置", "Open Bluetooth Settings"))
                        .font(.system(size: 10.5, weight: .medium))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderDefault, lineWidth: 1))
                .pawInteractive(cornerRadius: 7, hoverOpacity: 0.10)
            }
            .buttonStyle(.plain)
        }
    }

    private func componentTile(_ label: String, _ pct: Int) -> some View {
        let col = batteryColor(pct)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(theme.textMuted)
            Text("\(pct)%")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(col)
                .monospacedDigit()
            PixelSegmentBar(progress: Double(pct) / 100.0, segments: 8, activeColor: col, trackColor: theme.controlBg, height: 4, spacing: 1.5)
        }
        .padding(7.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
    }

    private func metaRow(_ label: String, _ value: String, color: Color? = nil) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(color ?? theme.textPrimary)
        }
    }
}

// MARK: - 8. Level-3 Unified Memory VM Breakdown Inspector

struct TertiaryMemoryVMDetailView: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var detail: MemoryDetailSnapshot? = nil

    private func pressureBadge(for detail: MemoryDetailSnapshot) -> (String, Color) {
        switch detail.pressure {
        case .normal: return (L("正常 \(detail.pressurePercent)%", "Normal \(detail.pressurePercent)%"), theme.accentGreen)
        case .warn: return (L("偏高 \(detail.pressurePercent)%", "Warn \(detail.pressurePercent)%"), theme.accentAmber)
        case .critical: return (L("紧张 \(detail.pressurePercent)%", "Critical \(detail.pressurePercent)%"), theme.accentRed)
        }
    }

    var body: some View {
        let _ = controller.appLanguage

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L("统一内存与 VM 详情", "Unified Memory & VM"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 4)
                if let detail {
                    let pBadge = pressureBadge(for: detail)
                    Text(pBadge.0)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(pBadge.1)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(pBadge.1.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                }
            }

            if let detail {
                stackedBreakdownCard(detail)
                swapCard(detail)
                vmActivityCard(detail)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取内存分页信息…", "Inspecting virtual memory…"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.vertical, 12)
            }
        }
        .task {
            while !Task.isCancelled {
                let captured = await Task.detached(priority: .utility) {
                    MemoryDetailInspector.capture()
                }.value
                guard !Task.isCancelled else { break }
                detail = captured
                try? await Task.sleep(for: .seconds(2.5))
            }
        }
    }

    private func stackedBreakdownCard(_ detail: MemoryDetailSnapshot) -> some View {
        let total = max(1.0, Double(detail.totalBytes))
        let appFrac = Double(detail.appBytes) / total
        let wiredFrac = Double(detail.wiredBytes) / total
        let compFrac = Double(detail.compressedBytes) / total
        let cacheFrac = min(max(0, 1.0 - appFrac - wiredFrac - compFrac), Double(detail.fileCacheBytes) / total)
        let purple = Color(hex: 0xA855F7)

        return TertiaryCard(
            title: L("物理内存拆解", "Physical Memory Breakdown"),
            trailingBadge: "\(ByteFormatter.formatBytes(detail.usedBytes)) / \(ByteFormatter.formatBytes(detail.totalBytes))",
            theme: theme
        ) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                HStack(spacing: 1) {
                    Rectangle().fill(theme.accentBlue).frame(width: max(0, w * appFrac))
                    Rectangle().fill(theme.accentAmber).frame(width: max(0, w * wiredFrac))
                    Rectangle().fill(purple).frame(width: max(0, w * compFrac))
                    Rectangle().fill(theme.accentGreen.opacity(0.65)).frame(width: max(0, w * cacheFrac))
                    Rectangle().fill(theme.controlBg)
                }
                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
            }
            .frame(height: 8)

            VStack(spacing: 3.5) {
                vmColorRow(theme.accentBlue, L("App 内存", "App Memory"), ByteFormatter.formatBytes(detail.appBytes))
                vmColorRow(theme.accentAmber, L("联动内存 (Wired)", "Wired Memory"), ByteFormatter.formatBytes(detail.wiredBytes))
                let compExtra: String = {
                    if let ratio = detail.compressionRatio {
                        return "\(ByteFormatter.formatBytes(detail.compressedBytes)) (\(String(format: "%.1f×", ratio)))"
                    }
                    return ByteFormatter.formatBytes(detail.compressedBytes)
                }()
                vmColorRow(purple, L("已压缩 (Compressed)", "Compressed"), compExtra)
                vmColorRow(theme.accentGreen.opacity(0.8), L("文件缓存 (Cached)", "File Cache"), ByteFormatter.formatBytes(detail.fileCacheBytes))
                vmColorRow(theme.textMuted, L("可清除 (Purgeable)", "Purgeable"), ByteFormatter.formatBytes(detail.purgeableBytes))
                Divider().opacity(0.3)
                vmColorRow(theme.textSecondary, L("可用内存", "Available"), ByteFormatter.formatBytes(detail.availableBytes))
                vmColorRow(theme.textMuted.opacity(0.6), L("完全空闲 (Free)", "Free"), ByteFormatter.formatBytes(detail.freeBytes))
            }
        }
    }

    private func swapCard(_ detail: MemoryDetailSnapshot) -> some View {
        let cap = max(UInt64(1), detail.swapTotalBytes)
        let frac = detail.swapTotalBytes > 0 ? min(1.0, Double(detail.swapUsedBytes) / Double(cap)) : 0

        return TertiaryCard(
            title: L("交换区 (Swap)", "Swap Memory"),
            trailingBadge: detail.swapEncrypted ? L("已加密", "Encrypted") : nil,
            trailingColor: theme.accentGreen,
            theme: theme
        ) {
            PixelSegmentBar(progress: frac, segments: 18, activeColor: frac >= 0.75 ? theme.accentAmber : theme.accentBlue, trackColor: theme.controlBg, height: 5, spacing: 1.5)
            HStack {
                Text(L("已用 / 总分配", "Used / Total"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Text("\(ByteFormatter.formatBytes(detail.swapUsedBytes)) / \(ByteFormatter.formatBytes(detail.swapTotalBytes))")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.accentBlue)
            }
        }
    }

    private func vmActivityCard(_ detail: MemoryDetailSnapshot) -> some View {
        TertiaryCard(title: L("虚拟内存分页与压缩计数", "VM Paging & Compressor"), theme: theme) {
            VStack(spacing: 3) {
                countRow(L("读取分页 (Page-in)", "Page-ins"), formatCompactCount(detail.pageIns))
                countRow(L("写入分页 (Page-out)", "Page-outs"), formatCompactCount(detail.pageOuts))
                countRow(L("缺页中断 (Page Faults)", "Page Faults"), formatCompactCount(detail.pageFaults))
                countRow(L("压缩 / 解压次数", "Compress / Decompress"), "\(formatCompactCount(detail.compressions)) / \(formatCompactCount(detail.decompressions))")
            }
        }
    }

    private func formatCompactCount(_ v: UInt64) -> String {
        if v >= 1_000_000_000 { return String(format: "%.2fB", Double(v) / 1_000_000_000.0) }
        if v >= 1_000_000 { return String(format: "%.2fM", Double(v) / 1_000_000.0) }
        if v >= 1_000 { return String(format: "%.1fK", Double(v) / 1_000.0) }
        return "\(v)"
    }

    private func vmColorRow(_ dotColor: Color, _ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(dotColor)
                .frame(width: 6.5, height: 6.5)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    private func countRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .monospacedDigit()
        }
    }
}
#endif
