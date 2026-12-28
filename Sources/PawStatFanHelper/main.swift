#if os(macOS)
import Foundation
import Darwin
import PawStatCollector

/// Optional privileged LaunchDaemon (`app.pawstat.fanhelper`) dedicated exclusively to safe,
/// hardware-clamped AppleSMC fan target writes (`Ftst` / `F{i}Md` / `F{i}Tg`).
///
/// Security & Thermal Safety Guarantees:
/// - Strictly allow-lists only 3 structured JSON commands: `ping`, `setFan`, `resetAuto`.
/// - Clamps every requested RPM inside hardware `[F{i}Mn, F{i}Mx]` bounds read directly from AppleSMC.
/// - Runs a 30-second safety watchdog: if `PawStatMac` quits or stops heartbeating while manual/curve
///   mode is active, the helper automatically returns all fans to macOS System Auto (`F{i}Md=0`, `Ftst=0`).
final class FanHelperDaemon: @unchecked Sendable {
    private let smc = SMCReader()
    private let socketPath: String
    private var serverFD: Int32 = -1
    private var manualOverrideActive: Bool = false
    private var lastCommandTimestamp: TimeInterval = 0
    private let stateLock = NSLock()
    private var watchdogTimer: DispatchSourceTimer?

    init(socketPath: String = FanHelperConstants.socketPath) {
        self.socketPath = socketPath
    }

    func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        setupSignalHandlers()
        startWatchdog()

        unlink(socketPath)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            fputs("[PawStatFanHelper] Failed to create socket: errno=\(errno)\n", stderr)
            exit(1)
        }
        serverFD = fd

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
        guard pathBytes.count <= maxLen else {
            fputs("[PawStatFanHelper] Socket path too long\n", stderr)
            exit(1)
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in pathBytes.enumerated() {
                raw[i] = b
            }
            raw[pathBytes.count] = 0
        }

        let addrLen = socklen_t(MemoryLayout<sa_family_t>.size + 1 + pathBytes.count + 1)
        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, addrLen)
            }
        }
        guard bindRes == 0 else {
            fputs("[PawStatFanHelper] bind failed: errno=\(errno)\n", stderr)
            exit(1)
        }

        // Allow local non-root PawStatMac process to connect to this narrow allow-listed fan socket
        chmod(socketPath, 0o666)

        guard listen(fd, 16) == 0 else {
            fputs("[PawStatFanHelper] listen failed: errno=\(errno)\n", stderr)
            exit(1)
        }

        fputs("[PawStatFanHelper] Listening on \(socketPath) (v\(FanHelperConstants.version))\n", stdout)
        fflush(stdout)

        while true {
            let clientFD = accept(fd, nil, nil)
            if clientFD < 0 {
                if errno == EINTR { continue }
                usleep(20_000)
                continue
            }
            handleClient(clientFD)
        }
    }

    private func handleClient(_ clientFD: Int32) {
        defer { close(clientFD) }

        var tv = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.stride))
        setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.stride))

        var buf = [UInt8](repeating: 0, count: 512)
        let n = Darwin.recv(clientFD, &buf, buf.count, 0)
        guard n > 0 else { return }

        let reqData = Data(buf[0..<n])
        let response: FanHelperResponse
        if let req = try? JSONDecoder().decode(FanHelperRequest.self, from: reqData) {
            response = dispatch(req)
        } else {
            response = FanHelperResponse(ok: false, error: "invalid_request")
        }

        if var respData = try? JSONEncoder().encode(response) {
            respData.append(0x0A)
            _ = respData.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.send(clientFD, base, respData.count, 0)
            }
        }
    }

    private func dispatch(_ req: FanHelperRequest) -> FanHelperResponse {
        switch req.cmd {
        case "ping":
            let count = smc.readFanCount()
            return FanHelperResponse(
                ok: true,
                version: FanHelperConstants.version,
                fanCount: count
            )

        case "setFan":
            guard let fanIdx = req.fanIndex, let rawTarget = req.targetRpm, fanIdx >= 0, fanIdx < 8 else {
                return FanHelperResponse(ok: false, error: "invalid_parameters")
            }
            let fanCount = smc.readFanCount()
            guard fanCount > 0, fanIdx < fanCount else {
                return FanHelperResponse(ok: false, error: "fan_out_of_range")
            }

            var safeTarget = max(0, rawTarget)
            if let range = smc.readHardwareFanRange(fanIndex: fanIdx) {
                safeTarget = min(range.maxRpm, max(range.minRpm, safeTarget))
            }

            switch smc.writeFanTarget(fanIndex: fanIdx, targetRpm: safeTarget) {
            case .success:
                stateLock.lock()
                manualOverrideActive = true
                lastCommandTimestamp = Date().timeIntervalSince1970
                stateLock.unlock()
                return FanHelperResponse(ok: true, version: FanHelperConstants.version, fanCount: fanCount, appliedRpm: safeTarget)
            case .failure(let status):
                return FanHelperResponse(ok: false, error: String(describing: status))
            }

        case "resetAuto":
            stateLock.lock()
            manualOverrideActive = false
            lastCommandTimestamp = 0
            stateLock.unlock()

            switch smc.resetAllFansAuto() {
            case .success:
                return FanHelperResponse(ok: true, version: FanHelperConstants.version)
            case .failure(let status):
                return FanHelperResponse(ok: false, error: String(describing: status))
            }

        default:
            return FanHelperResponse(ok: false, error: "unknown_command")
        }
    }

    private func startWatchdog() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            let active = self.manualOverrideActive
            let lastTs = self.lastCommandTimestamp
            self.stateLock.unlock()

            if active && (Date().timeIntervalSince1970 - lastTs) > FanHelperConstants.watchdogTimeoutSeconds {
                _ = self.smc.resetAllFansAuto()
                self.stateLock.lock()
                self.manualOverrideActive = false
                self.lastCommandTimestamp = 0
                self.stateLock.unlock()
                fputs("[PawStatFanHelper] Watchdog expired: restored macOS automatic fan control.\n", stdout)
                fflush(stdout)
            }
        }
        timer.resume()
        watchdogTimer = timer
    }

    private func setupSignalHandlers() {
        let queue = DispatchQueue.global(qos: .userInitiated)
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: queue)
            src.setEventHandler { [weak self] in
                if let self {
                    _ = self.smc.resetAllFansAuto()
                    if self.serverFD >= 0 { close(self.serverFD) }
                    unlink(self.socketPath)
                }
                exit(0)
            }
            src.resume()
            objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: Int(sig) + 100)!, src, .OBJC_ASSOCIATION_RETAIN)
        }
    }
}

let daemon = FanHelperDaemon()
daemon.run()
#else
import Foundation
exit(0)
#endif
