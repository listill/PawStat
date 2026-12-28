#if os(macOS)
import Foundation
import Darwin
import PawStatCore

// MARK: - PawStat Fan Helper IPC Contract

public enum FanHelperConstants {
    public static let label = "app.pawstat.fanhelper"
    public static let version = "1.0.0"
    public static let installedBinaryPath = "/Library/PrivilegedHelperTools/app.pawstat.fanhelper"
    public static let launchDaemonPlistPath = "/Library/LaunchDaemons/app.pawstat.fanhelper.plist"
    public static let socketPath = "/var/run/app.pawstat.fanhelper.sock"
    public static let watchdogTimeoutSeconds: TimeInterval = 30.0
}

public struct FanHelperRequest: Codable, Sendable, Equatable {
    public let cmd: String
    public let fanIndex: Int?
    public let targetRpm: Int?

    public init(cmd: String, fanIndex: Int? = nil, targetRpm: Int? = nil) {
        self.cmd = cmd
        self.fanIndex = fanIndex
        self.targetRpm = targetRpm
    }

    public static var ping: FanHelperRequest { FanHelperRequest(cmd: "ping") }
    public static var resetAuto: FanHelperRequest { FanHelperRequest(cmd: "resetAuto") }
    public static func setFan(index: Int, targetRpm: Int) -> FanHelperRequest {
        FanHelperRequest(cmd: "setFan", fanIndex: index, targetRpm: targetRpm)
    }
}

public struct FanHelperResponse: Codable, Sendable, Equatable {
    public let ok: Bool
    public let version: String?
    public let fanCount: Int?
    public let appliedRpm: Int?
    public let error: String?

    public init(
        ok: Bool,
        version: String? = nil,
        fanCount: Int? = nil,
        appliedRpm: Int? = nil,
        error: String? = nil
    ) {
        self.ok = ok
        self.version = version
        self.fanCount = fanCount
        self.appliedRpm = appliedRpm
        self.error = error
    }
}

public enum FanHelperInstallOutcome: Equatable, Sendable {
    case installed
    case uninstalled
    case cancelled
    case binaryNotFound(String)
    case failed(String)
}

public enum FanHelperStatus: Equatable, Sendable {
    case notInstalled
    case installedReady(version: String)
    case installing
    case uninstalling
}

// MARK: - FanHelperClient (Unix Domain Socket IPC + Optional macOS Admin Installer)

public final class FanHelperClient: @unchecked Sendable {
    public let socketPath: String
    public let installedBinaryPath: String
    private let probeLock = NSLock()
    private var cachedProbeStatus: FanHelperStatus? = nil
    private var cachedProbeAt: TimeInterval = 0
    private let probeCacheTTL: TimeInterval = 15.0

    public init(
        socketPath: String = FanHelperConstants.socketPath,
        installedBinaryPath: String = FanHelperConstants.installedBinaryPath
    ) {
        self.socketPath = socketPath
        self.installedBinaryPath = installedBinaryPath
    }

    public func invalidateStatusCache() {
        probeLock.lock()
        cachedProbeStatus = nil
        cachedProbeAt = 0
        probeLock.unlock()
    }

    /// Fast cached check whether the optional PawStatFanHelper daemon is installed and responding.
    /// Avoids repeated synchronous Unix socket connect/read roundtrips on `@MainActor` every telemetry tick.
    public func probeStatus(forceRefresh: Bool = false) -> FanHelperStatus {
        let now = ProcessInfo.processInfo.systemUptime
        if !forceRefresh {
            probeLock.lock()
            if let cached = cachedProbeStatus, (now - cachedProbeAt) < probeCacheTTL {
                probeLock.unlock()
                return cached
            }
            probeLock.unlock()
        }

        let resolved: FanHelperStatus
        if !FileManager.default.fileExists(atPath: socketPath) {
            resolved = .notInstalled
        } else if let resp = send(.ping), resp.ok {
            resolved = .installedReady(version: resp.version ?? FanHelperConstants.version)
        } else {
            resolved = .notInstalled
        }

        probeLock.lock()
        cachedProbeStatus = resolved
        cachedProbeAt = now
        probeLock.unlock()
        return resolved
    }

    public func isReady() -> Bool {
        if case .installedReady = probeStatus() { return true }
        return false
    }

    public func setFan(index: Int, targetRpm: Int) -> FanHelperResponse? {
        send(.setFan(index: index, targetRpm: targetRpm))
    }

    public func resetAuto() -> FanHelperResponse? {
        send(.resetAuto)
    }

    /// Sends a single newline-delimited JSON command over the helper's Unix Domain Socket.
    public func send(_ request: FanHelperRequest, timeoutMs: Int32 = 350) -> FanHelperResponse? {
        guard FileManager.default.fileExists(atPath: socketPath) else { return nil }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var tv = timeval(tv_sec: Int(timeoutMs / 1000), tv_usec: __darwin_suseconds_t((timeoutMs % 1000) * 1000))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.stride))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.stride))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
        guard pathBytes.count <= maxLen else { return nil }

        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in pathBytes.enumerated() {
                raw[i] = b
            }
            raw[pathBytes.count] = 0
        }

        let addrLen = socklen_t(MemoryLayout<sa_family_t>.size + 1 + pathBytes.count + 1)
        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, addrLen)
            }
        }
        guard connected == 0 else { return nil }

        guard var payload = try? JSONEncoder().encode(request) else { return nil }
        payload.append(0x0A) // newline delimiter

        let sent: Int = payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return -1 }
            return Darwin.send(fd, base, payload.count, 0)
        }
        guard sent == payload.count else { return nil }

        var buffer = [UInt8](repeating: 0, count: 1024)
        let received = Darwin.recv(fd, &buffer, buffer.count, 0)
        guard received > 0 else { return nil }

        let data = Data(buffer[0..<received])
        return try? JSONDecoder().decode(FanHelperResponse.self, from: data)
    }

    // MARK: - Locate Helper Binary & Optional One-Click macOS Install / Uninstall

    /// Locates the bundled or freshly built `PawStatFanHelper` executable.
    public static func locateHelperBinaryURL() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []

        if let exeDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidates.append(exeDir.appendingPathComponent("PawStatFanHelper"))
            candidates.append(exeDir.appendingPathComponent("app.pawstat.fanhelper"))
        }
        if let bundleURL = Bundle.main.bundleURL as URL? {
            candidates.append(
                bundleURL
                    .appendingPathComponent("Contents/Library/LaunchServices/app.pawstat.fanhelper")
            )
            candidates.append(
                bundleURL
                    .appendingPathComponent("Contents/Helpers/PawStatFanHelper")
            )
        }
        if let arg0 = CommandLine.arguments.first {
            let argDir = URL(fileURLWithPath: arg0).standardizedFileURL.deletingLastPathComponent()
            candidates.append(argDir.appendingPathComponent("PawStatFanHelper"))
        }
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent(".build/debug/PawStatFanHelper"))
        candidates.append(cwd.appendingPathComponent(".build/release/PawStatFanHelper"))

        for url in candidates {
            if fm.isExecutableFile(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    /// Generates the canonical LaunchDaemon plist XML for `app.pawstat.fanhelper`.
    public static func launchDaemonPlistXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(FanHelperConstants.label)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(FanHelperConstants.installedBinaryPath)</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <true/>
            <key>ProcessType</key>
            <string>Interactive</string>
        </dict>
        </plist>
        """
    }

    /// Installs and starts `PawStatFanHelper` as a macOS LaunchDaemon using the native
    /// macOS Administrator Privileges dialog (Touch ID / password). Only called on explicit user action.
    public func installHelper() async -> FanHelperInstallOutcome {
        guard let sourceURL = Self.locateHelperBinaryURL() else {
            return .binaryNotFound(L("未找到 PawStatFanHelper 可执行文件，请先重新编译项目。", "PawStatFanHelper executable not found. Please rebuild the project."))
        }

        let tempPlistURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("app.pawstat.fanhelper-\(UUID().uuidString).plist")
        do {
            try Self.launchDaemonPlistXML().write(to: tempPlistURL, atomically: true, encoding: .utf8)
        } catch {
            return .failed(L("无法准备 Helper 配置文件：\(error.localizedDescription)", "Failed to prepare Helper config: \(error.localizedDescription)"))
        }
        defer { try? FileManager.default.removeItem(at: tempPlistURL) }

        let srcEsc = Self.shellSingleQuoted(sourceURL.path)
        let plistTmpEsc = Self.shellSingleQuoted(tempPlistURL.path)
        let dstBinEsc = Self.shellSingleQuoted(FanHelperConstants.installedBinaryPath)
        let dstPlistEsc = Self.shellSingleQuoted(FanHelperConstants.launchDaemonPlistPath)
        let labelEsc = Self.shellSingleQuoted(FanHelperConstants.label)

        let shellCmd = [
            "mkdir -p /Library/PrivilegedHelperTools /Library/LaunchDaemons",
            "launchctl bootout system/\(labelEsc) >/dev/null 2>&1 || true",
            "cp \(srcEsc) \(dstBinEsc)",
            "chown root:wheel \(dstBinEsc)",
            "chmod 755 \(dstBinEsc)",
            "cp \(plistTmpEsc) \(dstPlistEsc)",
            "chown root:wheel \(dstPlistEsc)",
            "chmod 644 \(dstPlistEsc)",
            "launchctl bootstrap system \(dstPlistEsc)",
            "launchctl kickstart -k system/\(labelEsc) >/dev/null 2>&1 || true"
        ].joined(separator: " && ")

        let result = await runAdminAppleScript(
            shellCommand: shellCmd,
            prompt: L("PawStat 需要安装可选的风扇控制组件 (PawStat Fan Helper)，以写入 AppleSMC 实时调节 Mac 风扇转速。", "PawStat needs to install the optional PawStat Fan Helper to adjust Mac fan speeds via AppleSMC.")
        )
        switch result {
        case .cancelled:
            return .cancelled
        case .failed(let msg):
            return .failed(msg)
        case .success:
            invalidateStatusCache()
            // Poll briefly (up to 1.5s) for LaunchDaemon socket startup
            for _ in 0..<15 {
                if case .installedReady = probeStatus(forceRefresh: true) {
                    return .installed
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return .failed(L("Helper 已安装但服务尚未响应，请稍候重试。", "Helper installed, but the service is not responding yet. Please try again."))
        }
    }

    /// Cleanly resets fans to macOS Auto and uninstalls `PawStatFanHelper`.
    public func uninstallHelper() async -> FanHelperInstallOutcome {
        _ = resetAuto()

        let dstBinEsc = Self.shellSingleQuoted(FanHelperConstants.installedBinaryPath)
        let dstPlistEsc = Self.shellSingleQuoted(FanHelperConstants.launchDaemonPlistPath)
        let sockEsc = Self.shellSingleQuoted(FanHelperConstants.socketPath)
        let labelEsc = Self.shellSingleQuoted(FanHelperConstants.label)

        let shellCmd = [
            "launchctl bootout system/\(labelEsc) >/dev/null 2>&1 || true",
            "rm -f \(dstPlistEsc) \(dstBinEsc) \(sockEsc)"
        ].joined(separator: " && ")

        let result = await runAdminAppleScript(
            shellCommand: shellCmd,
            prompt: L("PawStat 将卸载可选的风扇控制组件 (PawStat Fan Helper) 并恢复系统自动风扇温控。", "PawStat will uninstall the optional PawStat Fan Helper and restore macOS automatic fan control.")
        )
        switch result {
        case .cancelled:
            return .cancelled
        case .failed(let msg):
            return .failed(msg)
        case .success:
            invalidateStatusCache()
            return .uninstalled
        }
    }

    private enum AdminScriptResult {
        case success
        case cancelled
        case failed(String)
    }

    private func runAdminAppleScript(shellCommand: String, prompt: String) async -> AdminScriptResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let escapedShell = shellCommand
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                let escapedPrompt = prompt
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")

                let appleScript = "do shell script \"\(escapedShell)\" with administrator privileges with prompt \"\(escapedPrompt)\""
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = ["-e", appleScript]

                let errPipe = Pipe()
                proc.standardError = errPipe
                proc.standardOutput = Pipe()

                do {
                    try proc.run()
                    proc.waitUntilExit()
                    if proc.terminationStatus == 0 {
                        continuation.resume(returning: .success)
                    } else {
                        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                        let errText = String(data: errData, encoding: .utf8) ?? ""
                        if errText.contains("-128") || errText.localizedCaseInsensitiveContains("cancel") || errText.contains("取消") {
                            continuation.resume(returning: .cancelled)
                        } else {
                            let clean = errText.trimmingCharacters(in: .whitespacesAndNewlines)
                            continuation.resume(returning: .failed(clean.isEmpty ? L("授权未完成（状态码 \(proc.terminationStatus)）", "Authorization incomplete (exit code \(proc.terminationStatus))") : clean))
                        }
                    }
                } catch {
                    continuation.resume(returning: .failed(error.localizedDescription))
                }
            }
        }
    }

    private static func shellSingleQuoted(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
#endif
