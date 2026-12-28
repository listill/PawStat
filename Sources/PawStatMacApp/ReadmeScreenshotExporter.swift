#if os(macOS) && DEBUG
import SwiftUI
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import PawStatCore
import PawStatPixelScene

/// DEBUG-only offscreen Retina screenshot exporter (`--export-readme-screenshots <dir>`).
/// Renders 100% genuine English-UI PawStat views with clean privacy-safe demo telemetry
/// so README showcase images stay crisp, reproducible, and free of personal desktop data.
@MainActor
enum ReadmeScreenshotExporter {
    private static var hasStarted = false

    static func runIfRequested(controller: AppController) {
        guard !hasStarted else { return }
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--export-readme-screenshots") else { return }
        hasStarted = true

        let outDir = (idx + 1 < args.count) ? args[idx + 1] : "docs/screenshots"
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        // Preserve user's persisted language, theme, and genome so we NEVER alter real app settings
        let savedLang = PawL10n.language
        let savedTheme = controller.themePref
        let savedGenome = controller.genome
        let savedNight = controller.nightMode

        Task { @MainActor in
            defer {
                PawL10n.setLanguage(savedLang)
                controller.appLanguage = savedLang
                controller.themePref = savedTheme
                controller.genome = savedGenome
                controller.nightMode = savedNight
            }

            // Pause live 1Hz host polling and wait for any in-flight first sample to finish
            controller.pauseTelemetryForExport()
            try? await Task.sleep(for: .milliseconds(700))

            // Switch to English Dark Matte mode with Orange Cat preset & clean showcase telemetry
            PawL10n.setLanguage(.en)
            controller.appLanguage = .en
            controller.themePref = .dark
            controller.nightMode = false
            controller.genome = .orangeCat
            controller.activeMusicAppName = "Apple Music"
            controller.petLife.room.vinylSpinning = true
            seedShowcaseTelemetry(into: controller)
            controller.refreshMenuBarStrip()

            // 1. Cozy Room Main Control Window (1240x700 so every floating HUD pill has full breathing room)
            await renderViewToFramedPNG(
                MainControlWindowView(controller: controller, initialTab: .room, forceVisible: true)
                    .frame(width: 1240, height: 700)
                    .preferredColorScheme(.dark),
                size: CGSize(width: 1240, height: 700),
                settleMs: 1000,
                cornerRadius: 14,
                backdropTop: CGColor(red: 0.11, green: 0.09, blue: 0.09, alpha: 1),
                backdropBottom: CGColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 1),
                outPath: "\(outDir)/cozy-room.png"
            )

            // Re-apply clean showcase snapshot right before Menu Bar Cascade capture
            seedShowcaseTelemetry(into: controller)
            controller.refreshMenuBarStrip()

            // 2. 3-Level Cascading Menu Bar Showcase (Level-3 Chart <- Level-2 CPU <- Level-1 Popover)
            let theme = controller.resolvedTheme(systemScheme: .dark)
            let detailController = HoverDetailPanelController()
            let cascadeView = VStack(alignment: .trailing, spacing: 10) {
                // Realistic macOS Menu Bar Strip pill at top-right right above Level-1 Popover
                if let strip = controller.menuBarModel.stripImage {
                    HStack(spacing: 12) {
                        Spacer()
                        HStack(spacing: 8) {
                            Image(nsImage: strip)
                                .interpolation(.none)
                            Text("Mon 9:41 AM")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.62))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                }

                // Exact Top-Aligned 3-Level Cascade (Level-3 <- Level-2 <- Level-1)
                HStack(alignment: .top, spacing: 10) {
                    // Level-3: Expanded Interactive History Chart (396x236)
                    VStack(spacing: 10) {
                        TertiaryHistoryChartPanelView(
                            metric: .cpu,
                            controller: controller,
                            onHoverChange: { _ in }
                        )
                        .frame(width: 396, height: 236)
                        .shadow(color: .black.opacity(0.42), radius: 18, y: 10)

                        // Bonus Level-3 Network / Interface Card below to showcase multi-content Level-3
                        TertiaryCardPreview(controller: controller, theme: theme)
                            .frame(width: 396)
                            .shadow(color: .black.opacity(0.42), radius: 18, y: 10)
                    }

                    // Level-2: Floating CPU Inspector (348x668)
                    HoverDetailInspectorView(
                        module: .cpuHistory,
                        controller: controller,
                        theme: theme,
                        maxPanelHeight: 668,
                        activeTertiaryContent: .historyChart(.cpu)
                    )
                    .frame(width: 348, height: 668)
                    .background(theme.popoverBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(theme.borderDefault, lineWidth: 1))
                    .shadow(color: .black.opacity(0.46), radius: 22, y: 12)

                    // Level-1: Native Menu Bar Popover (352x678)
                    MenuBarPopoverActiveBody(controller: controller, detailPanel: detailController)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(theme.borderDefault, lineWidth: 1))
                        .shadow(color: .black.opacity(0.50), radius: 24, y: 14)
                }
            }
            .padding(32)
            .frame(width: 1180, height: 786)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x111522), Color(hex: 0x090B10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .preferredColorScheme(.dark)

            await renderRawViewToPNG(
                cascadeView,
                size: CGSize(width: 1180, height: 786),
                settleMs: 900,
                outPath: "\(outDir)/menubar-cascade.png"
            )

            // 3. Hardware Details Dashboard (1080x660)
            await renderViewToFramedPNG(
                MainControlWindowView(controller: controller, initialTab: .hardware, forceVisible: true)
                    .frame(width: 1080, height: 660)
                    .preferredColorScheme(.dark),
                size: CGSize(width: 1080, height: 660),
                settleMs: 900,
                cornerRadius: 14,
                backdropTop: CGColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 1),
                backdropBottom: CGColor(red: 0.05, green: 0.05, blue: 0.07, alpha: 1),
                outPath: "\(outDir)/hardware-details.png"
            )

            // 4. Pet Workshop (1080x660)
            await renderViewToFramedPNG(
                MainControlWindowView(controller: controller, initialTab: .petStudio, forceVisible: true)
                    .frame(width: 1080, height: 660)
                    .preferredColorScheme(.dark),
                size: CGSize(width: 1080, height: 660),
                settleMs: 900,
                cornerRadius: 14,
                backdropTop: CGColor(red: 0.12, green: 0.09, blue: 0.08, alpha: 1),
                backdropBottom: CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 1),
                outPath: "\(outDir)/pet-workshop.png"
            )

            print("[SCREENSHOTS] Exported all 4 English README screenshots to \(outDir)")
            exit(0)
        }
    }

    /// Clean synthetic showcase telemetry (zero personal IPs, zero private apps).
    private static func seedShowcaseTelemetry(into controller: AppController) {
        let now = Int64(Date().timeIntervalSince1970)
        let cpuSeries: [Double] = [
            18, 22, 25, 21, 29, 36, 42, 38, 31, 27, 24, 30,
            35, 48, 54, 46, 39, 33, 28, 32, 37, 41, 36, 29,
            26, 31, 38, 44, 39, 34, 28, 25, 29, 33, 31, 27
        ]
        let sysSeries: [Double] = cpuSeries.map { ($0 * 0.28).rounded() }
        let userSeries: [Double] = zip(cpuSeries, sysSeries).map { max(1, $0 - $1) }
        controller.cpuHistory = cpuSeries
        controller.cpuSysHistory = sysSeries
        controller.cpuUserHistory = userSeries

        var cores: [[Double]] = []
        for c in 0..<14 {
            let isE = c < 4
            let arr = (0..<28).map { i -> Double in
                let wave = sin(Double(i) * 0.35 + Double(c) * 0.7) * (isE ? 14.0 : 18.0)
                return min(95, max(4, (isE ? 34.0 : 22.0) + wave))
            }
            cores.append(arr)
        }
        controller.perCoreHistory = cores

        controller.netRxHistory = [
            120, 180, 460, 820, 1240, 960, 520, 310, 240, 680, 1480, 1820,
            1320, 740, 420, 280, 190, 510, 940, 1180, 860, 610, 340, 220,
            490, 880, 1340, 1620, 1120, 680, 440, 320, 580, 910, 740, 480
        ]
        controller.netTxHistory = controller.netRxHistory.map { $0 * 0.24 }

        // Seed TelemetryHistoryStore so Level-2 & Level-3 1M history charts look rich & realistic
        for i in 0..<cpuSeries.count {
            let ts = now - Int64((cpuSeries.count - 1 - i) * 2)
            let sampleSnap = PawStatSnapshot(
                hostId: "demo-m4pro",
                hostName: "MacBook Pro M4",
                chipName: "Apple M4 Pro",
                timestamp: ts,
                uptimeSeconds: 348_900,
                petActivityState: .aiCoding,
                cpu: CPUMetrics(
                    totalPercent: cpuSeries[i],
                    pCorePercent: max(8, cpuSeries[i] - 5),
                    eCorePercent: min(75, cpuSeries[i] + 9),
                    userPercent: userSeries[i],
                    systemPercent: sysSeries[i],
                    idlePercent: max(0, 100 - cpuSeries[i]),
                    perCorePercent: cores.map { $0.last ?? 20 },
                    loadAverage1m: 2.84,
                    loadAverage5m: 2.61,
                    loadAverage15m: 2.42
                ),
                gpu: GPUMetrics(utilizationPercent: 24.0, inUseMemoryBytes: 2_362_232_012),
                memory: MemoryMetrics(
                    totalBytes: 48 * 1_073_741_824,
                    usedBytes: 27_487_790_694,
                    activeBytes: 18_790_481_920,
                    wiredBytes: 4_831_838_208,
                    compressedBytes: 3_865_470_566,
                    swapUsedBytes: 536_870_912,
                    pageIns: 184_220,
                    pageOuts: 1_240,
                    pressure: .normal
                ),
                power: PowerMetrics(totalWatts: 14.2, cpuWatts: 6.4, gpuWatts: 2.1, aneWatts: 0.4, todayKwh: 0.14),
                thermal: ThermalMetrics(socCelsius: 49.0, fanRpm: 1620, thermalState: .nominal),
                network: NetworkMetrics(
                    rxBytesPerSec: UInt64(controller.netRxHistory[i] * 1024),
                    txBytesPerSec: UInt64(controller.netTxHistory[i] * 1024),
                    totalRxBytes: 4_820_000_000,
                    totalTxBytes: 1_160_000_000,
                    activeInterface: "en0",
                    lanIp: "192.168.1.42",
                    tailscaleIp: "100.64.12.8"
                ),
                volumes: [
                    VolumeMetrics(name: "Macintosh HD", mountPoint: "/", isExternal: false, totalBytes: 1_000_000_000_000, freeBytes: 446_000_000_000, readBytesPerSec: 18_400_000, writeBytesPerSec: 6_200_000),
                    VolumeMetrics(name: "Studio SSD", mountPoint: "/Volumes/Studio SSD", isExternal: true, totalBytes: 2_000_000_000_000, freeBytes: 1_280_000_000_000, readBytesPerSec: 0, writeBytesPerSec: 0)
                ],
                battery: BatteryMetrics(
                    chargePercent: 86,
                    isCharging: false,
                    isPluggedIn: true,
                    timeRemainingMinutes: nil,
                    cycleCount: 38,
                    healthPercent: 99,
                    temperatureCelsius: 30.8,
                    wattage: 0.0,
                    adapterWatts: 140
                ),
                bluetoothDevices: [
                    BluetoothBatteryDevice(name: "AirPods Pro", percent: 94, kind: .airPodsPro, modelSubtitle: "AirPods Pro (2nd Gen)", vendorId: 0x004C, productId: 0x2014, leftPercent: 94, rightPercent: 96, casePercent: 88, isCharging: false),
                    BluetoothBatteryDevice(name: "Magic Keyboard", percent: 82, kind: .keyboard, modelSubtitle: "Magic Keyboard", vendorId: 0x004C, productId: 0x029C),
                    BluetoothBatteryDevice(name: "Magic Mouse", percent: 74, kind: .mouse, modelSubtitle: "Magic Mouse", vendorId: 0x004C, productId: 0x0269)
                ],
                sensors: [
                    SensorReading(label: "Apple M4 Pro SoC", category: "temp", value: 49.2, unit: "°C"),
                    SensorReading(label: "Performance Core Cluster", category: "temp", value: 51.4, unit: "°C"),
                    SensorReading(label: "Efficiency Core Cluster", category: "temp", value: 44.8, unit: "°C"),
                    SensorReading(label: "GPU Die", category: "temp", value: 47.6, unit: "°C"),
                    SensorReading(label: "Internal NVMe SSD", category: "temp", value: 38.5, unit: "°C"),
                    SensorReading(label: "Battery Cell", category: "temp", value: 30.8, unit: "°C"),
                    SensorReading(label: "System Power", category: "power", value: 14.2, unit: "W"),
                    SensorReading(label: "CPU Package", category: "power", value: 6.4, unit: "W"),
                    SensorReading(label: "GPU Package", category: "power", value: 2.1, unit: "W"),
                    SensorReading(label: "DC In Voltage", category: "voltage", value: 20.12, unit: "V"),
                    SensorReading(label: "DC In Current", category: "current", value: 0.71, unit: "A")
                ],
                fans: [
                    FanMetrics(id: 0, name: "Left Fan", currentRpm: 1620, minRpm: 0, maxRpm: 5400, targetRpm: nil),
                    FanMetrics(id: 1, name: "Right Fan", currentRpm: 1580, minRpm: 0, maxRpm: 5400, targetRpm: nil)
                ],
                media: MediaActivity(kind: .music, appName: "Apple Music", title: "Lofi Coding Beats", isPlaying: true),
                activeAIApps: [
                    ActiveAIApp(id: "xcode", displayName: "Xcode", category: "coding", cpuPercent: 11.4, memoryBytes: 3_650_000_000, isWorking: true),
                    ActiveAIApp(id: "ollama", displayName: "Ollama", category: "llm", cpuPercent: 4.2, memoryBytes: 4_920_000_000, isWorking: false)
                ],
                topProcesses: [
                    ProcessMetrics(pid: 1024, name: "Xcode", label: "Xcode", cpuPercent: 11.4, memoryBytes: 3_650_000_000),
                    ProcessMetrics(pid: 1088, name: "swift-frontend", label: "Swift Compiler", cpuPercent: 7.8, memoryBytes: 1_920_000_000),
                    ProcessMetrics(pid: 1140, name: "Safari", label: "Safari", cpuPercent: 3.6, memoryBytes: 2_840_000_000),
                    ProcessMetrics(pid: 1205, name: "Docker", label: "Docker", cpuPercent: 2.9, memoryBytes: 2_410_000_000),
                    ProcessMetrics(pid: 1290, name: "WindowServer", label: "WindowServer", cpuPercent: 2.4, memoryBytes: 1_120_000_000),
                    ProcessMetrics(pid: 1350, name: "Music", label: "Apple Music", cpuPercent: 1.6, memoryBytes: 540_000_000),
                    ProcessMetrics(pid: 1410, name: "Terminal", label: "Terminal", cpuPercent: 0.9, memoryBytes: 280_000_000),
                    ProcessMetrics(pid: 1480, name: "Finder", label: "Finder", cpuPercent: 0.5, memoryBytes: 310_000_000)
                ],
                groupedProcesses: [
                    GroupedProcessMetric(id: "xcode", label: "Xcode", executableName: "Xcode", primaryPid: 1024, cpuPercent: 11.4, memoryBytes: 3_650_000_000, processCount: 6),
                    GroupedProcessMetric(id: "swift", label: "Swift Compiler", executableName: "swift-frontend", primaryPid: 1088, cpuPercent: 7.8, memoryBytes: 1_920_000_000, processCount: 4),
                    GroupedProcessMetric(id: "safari", label: "Safari", executableName: "Safari", primaryPid: 1140, cpuPercent: 3.6, memoryBytes: 2_840_000_000, processCount: 14),
                    GroupedProcessMetric(id: "docker", label: "Docker", executableName: "Docker", primaryPid: 1205, cpuPercent: 2.9, memoryBytes: 2_410_000_000, processCount: 5),
                    GroupedProcessMetric(id: "windowserver", label: "WindowServer", executableName: "WindowServer", primaryPid: 1290, cpuPercent: 2.4, memoryBytes: 1_120_000_000, processCount: 1),
                    GroupedProcessMetric(id: "music", label: "Apple Music", executableName: "Music", primaryPid: 1350, cpuPercent: 1.6, memoryBytes: 540_000_000, processCount: 2),
                    GroupedProcessMetric(id: "terminal", label: "Terminal", executableName: "Terminal", primaryPid: 1410, cpuPercent: 0.9, memoryBytes: 280_000_000, processCount: 3),
                    GroupedProcessMetric(id: "finder", label: "Finder", executableName: "Finder", primaryPid: 1480, cpuPercent: 0.5, memoryBytes: 310_000_000, processCount: 1)
                ]
            )
            controller.historyStore.record(snapshot: sampleSnap)
            if i == cpuSeries.count - 1 {
                controller.snapshot = sampleSnap
            }
        }
    }

    private static func renderViewToFramedPNG<V: View>(
        _ view: V,
        size: CGSize,
        settleMs: Int,
        cornerRadius: CGFloat,
        backdropTop: CGColor,
        backdropBottom: CGColor,
        outPath: String
    ) async {
        guard let contentCG = await captureHostingCGImage(view, size: size, settleMs: settleMs) else { return }
        let pad: CGFloat = 34
        let scale: CGFloat = 2.0
        let outW = Int((size.width + pad * 2) * scale)
        let outH = Int((size.height + pad * 2) * scale)

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: outW, height: outH,
            bitsPerComponent: 8, bytesPerRow: outW * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        // Background gradient
        let grad = CGGradient(colorsSpace: cs, colors: [backdropTop, backdropBottom] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(outH)), end: CGPoint(x: CGFloat(outW), y: 0), options: [])

        let cardRect = CGRect(x: pad * scale, y: pad * scale, width: size.width * scale, height: size.height * scale)
        let path = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius * scale, cornerHeight: cornerRadius * scale, transform: nil)

        // Drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 28 * scale, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
        ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1))
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()

        // Clipped Retina content
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.interpolationQuality = .high
        ctx.draw(contentCG, in: cardRect)
        ctx.restoreGState()

        // Crisp 1px window border
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
        ctx.setLineWidth(1.5)
        ctx.addPath(path)
        ctx.strokePath()

        if let finalImg = ctx.makeImage() {
            writePNG(finalImg, to: outPath)
        }
    }

    private static func renderRawViewToPNG<V: View>(
        _ view: V,
        size: CGSize,
        settleMs: Int,
        outPath: String
    ) async {
        guard let cg = await captureHostingCGImage(view, size: size, settleMs: settleMs) else { return }
        writePNG(cg, to: outPath)
    }

    private static func captureHostingCGImage<V: View>(_ view: V, size: CGSize, settleMs: Int) async -> CGImage? {
        let win = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: .darkAqua)

        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        win.contentView = hosting
        win.orderFrontRegardless()

        hosting.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(settleMs))
        hosting.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            win.orderOut(nil)
            return nil
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        win.orderOut(nil)
        return rep.cgImage
    }

    private static func writePNG(_ img: CGImage, to path: String) {
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
            print("[SCREENSHOTS] Wrote \(path) (\(img.width)x\(img.height))")
        }
    }
}

/// Privacy-safe synthetic Network Detail showcase card for the 3-level README diagram
/// (avoids leaking the author's real LAN IP, DNS, or local proxy ports).
private struct TertiaryCardPreview: View {
    let controller: AppController
    let theme: PawTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text("Network & Interface Details")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text("en0 · Wi-Fi")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.accentGreen)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(theme.accentGreen.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            }

            TertiaryCard(title: "Wi-Fi (en0)", trailingBadge: "Up · 1.2 Gbps", trailingColor: theme.accentGreen, theme: theme) {
                VStack(spacing: 4) {
                    previewRow("IPv4", "192.168.1.42", theme.accentBlue)
                    previewRow("Router", "192.168.1.1", theme.textPrimary)
                    previewRow("DNS", "1.1.1.1 · 8.8.8.8", theme.accentBlue)
                    previewRow("Band & Channel", "6 GHz · Ch 69 · 160 MHz", theme.textPrimary)
                    previewRow("RSSI / Noise", "-52 / -94 dBm (SNR 42)", theme.accentGreen)
                    PixelSegmentBar(progress: 0.86, segments: 18, activeColor: theme.accentGreen, trackColor: theme.controlBg, height: 4.5, spacing: 1.5)
                }
            }

            TertiaryCard(title: "Unified Memory & VM", trailingBadge: "Normal 42%", trailingColor: theme.accentGreen, theme: theme) {
                VStack(spacing: 4) {
                    previewRow("App Memory", "17.5 GB", theme.accentBlue)
                    previewRow("Wired / Compressed", "4.5 GB / 3.6 GB (2.4×)", theme.accentAmber)
                    previewRow("File Cache / Swap", "14.2 GB / 512 MB", theme.textSecondary)
                }
            }
        }
        .padding(12)
        .background(theme.popoverBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(theme.borderDefault, lineWidth: 1))
    }

    private func previewRow(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(color)
        }
    }
}
#endif
