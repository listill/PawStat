#if os(macOS)
import Foundation
import CoreAudio
import AppKit
import Darwin
import IOKit
import IOKit.pwr_mgt
import PawStatCore

/// Zero-root Video & Music activity detector combining macOS 14.2+ CoreAudio per-process
/// audio output inspection (`kAudioHardwarePropertyProcessObjectList` + `kAudioProcessPropertyIsRunningOutput`),
/// IOKit Power Management Assertions (`IOPMCopyAssertionsByProcess`), and active process fallback.
public struct MediaCollector: Sendable {
    private struct MusicAppRule: Sendable {
        let bundleHints: [String]
        let displayNameZh: String
        let displayNameEn: String
        let processKeywords: [String]

        var displayName: String {
            L(displayNameZh, displayNameEn)
        }
    }

    private struct VideoAppRule {
        let keywords: [String]
        let displayName: String
    }

    private static let musicRules: [MusicAppRule] = [
        MusicAppRule(bundleHints: ["com.apple.music"], displayNameZh: "Apple Music", displayNameEn: "Apple Music", processKeywords: ["apple music", "/music.app"]),
        MusicAppRule(bundleHints: ["com.spotify.client", "spotify"], displayNameZh: "Spotify", displayNameEn: "Spotify", processKeywords: ["spotify"]),
        MusicAppRule(bundleHints: ["com.netease.163music", "163music"], displayNameZh: "网易云音乐", displayNameEn: "NetEase Music", processKeywords: ["neteasemusic", "163music", "网易云"]),
        MusicAppRule(bundleHints: ["com.tencent.qqmusicmac", "qqmusic"], displayNameZh: "QQ 音乐", displayNameEn: "QQ Music", processKeywords: ["qqmusic", "qq 音乐"]),
        MusicAppRule(bundleHints: ["kugou"], displayNameZh: "酷狗音乐", displayNameEn: "KuGou Music", processKeywords: ["kugou", "酷狗"]),
        MusicAppRule(bundleHints: ["kuwo"], displayNameZh: "酷我音乐", displayNameEn: "KuWo Music", processKeywords: ["kuwo", "酷我"]),
        MusicAppRule(bundleHints: ["yesplaymusic"], displayNameZh: "YesPlayMusic", displayNameEn: "YesPlayMusic", processKeywords: ["yesplaymusic"]),
        MusicAppRule(bundleHints: ["lx-music", "lxmusic"], displayNameZh: "洛雪音乐", displayNameEn: "LX Music", processKeywords: ["lx-music", "lxmusic", "洛雪"]),
        MusicAppRule(bundleHints: ["cider"], displayNameZh: "Cider", displayNameEn: "Cider", processKeywords: ["/cider.app", "cider"]),
        MusicAppRule(bundleHints: ["tidal"], displayNameZh: "TIDAL", displayNameEn: "TIDAL", processKeywords: ["tidal"]),
        MusicAppRule(bundleHints: ["splayer"], displayNameZh: "SPlayer", displayNameEn: "SPlayer", processKeywords: ["splayer"]),
        MusicAppRule(bundleHints: ["audirvana"], displayNameZh: "Audirvana", displayNameEn: "Audirvana", processKeywords: ["audirvana"]),
        MusicAppRule(bundleHints: ["foobar"], displayNameZh: "foobar2000", displayNameEn: "foobar2000", processKeywords: ["foobar2000", "foobar"])
    ]

    private static let videoAppRules: [VideoAppRule] = [
        VideoAppRule(keywords: ["google chrome", "chrome"], displayName: "Chrome"),
        VideoAppRule(keywords: ["safari", "com.apple.webkit"], displayName: "Safari"),
        VideoAppRule(keywords: ["iina"], displayName: "IINA"),
        VideoAppRule(keywords: ["infuse"], displayName: "Infuse"),
        VideoAppRule(keywords: ["vlc"], displayName: "VLC"),
        VideoAppRule(keywords: ["firefox"], displayName: "Firefox"),
        VideoAppRule(keywords: ["microsoft edge", "edge"], displayName: "Edge"),
        VideoAppRule(keywords: ["brave"], displayName: "Brave"),
        VideoAppRule(keywords: ["arc.app", "company.thebrowser"], displayName: "Arc"),
        VideoAppRule(keywords: ["quicktime"], displayName: "QuickTime"),
        VideoAppRule(keywords: ["bilibili"], displayName: "Bilibili"),
        VideoAppRule(keywords: ["mpv"], displayName: "mpv")
    ]

    private static let videoAssertionTypes: Set<String> = [
        "PreventUserIdleDisplaySleep",
        "NoDisplaySleepAssertion"
    ]

    private static let audioAssertionTypes: Set<String> = [
        "PreventUserIdleSystemSleep",
        "NoIdleSleepAssertion",
        "PreventSystemSleep"
    ]

    private static let videoAssertionNameKeywords: [String] = [
        "video", "media", "webrtc", "playback", "movie", "stream", "player",
        "chrome", "safari", "iina", "vlc", "firefox", "arc", "edge", "infuse",
        "youtube", "bilibili"
    ]

    private struct CachedAudioProcessMeta: Sendable {
        let bundleId: String
        let matchedRule: MusicAppRule?
    }

    private final class CoreAudioProcessCache: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [AudioObjectID: CachedAudioProcessMeta] = [:]

        func lookup(_ id: AudioObjectID) -> CachedAudioProcessMeta? {
            lock.lock()
            defer { lock.unlock() }
            return entries[id]
        }

        func store(_ meta: CachedAudioProcessMeta, for id: AudioObjectID) {
            lock.lock()
            entries[id] = meta
            lock.unlock()
        }

        func prune(keeping activeObjects: [AudioObjectID]) {
            lock.lock()
            defer { lock.unlock() }
            guard !entries.isEmpty else { return }
            if entries.count <= 8 {
                var stale: [AudioObjectID] = []
                for key in entries.keys where !activeObjects.contains(key) {
                    stale.append(key)
                }
                for key in stale {
                    entries.removeValue(forKey: key)
                }
            } else {
                let activeSet = Set(activeObjects)
                var stale: [AudioObjectID] = []
                for key in entries.keys where !activeSet.contains(key) {
                    stale.append(key)
                }
                for key in stale {
                    entries.removeValue(forKey: key)
                }
            }
        }
    }

    private static let audioProcessCache = CoreAudioProcessCache()

    private static let activeMusicCPUThreshold: Double = 2.5

    public init() {}

    /// Pure rule matcher mapping a process bundle identifier and/or executable path to a known Music App display name.
    public static func matchMusicAppName(bundleId: String?, path: String = "") -> String? {
        matchMusicAppRule(bundleId: bundleId, path: path)?.displayName
    }

    private static func matchMusicAppRule(bundleId: String?, path: String = "") -> MusicAppRule? {
        let lowerBundle = (bundleId ?? "").lowercased()
        let lowerPath = path.lowercased()
        guard !lowerBundle.isEmpty || !lowerPath.isEmpty else { return nil }

        if !lowerBundle.isEmpty {
            for rule in musicRules {
                if rule.bundleHints.contains(where: { lowerBundle.contains($0) }) {
                    return rule
                }
            }
        }
        if !lowerPath.isEmpty {
            for rule in musicRules {
                if rule.processKeywords.contains(where: { lowerPath.contains($0) }) {
                    return rule
                }
            }
        }
        return nil
    }

    public func sample(gpuUtilization: Double) -> MediaActivity {
        sample(gpuUtilization: gpuUtilization, processes: [])
    }

    public func sample(gpuUtilization: Double, processes: [ProcessMetrics]) -> MediaActivity {
        sampleCombined(gpuUtilization: gpuUtilization, processes: processes).media
    }

    /// Unified single-pass media & independent Music App playback sampler.
    /// Avoids duplicate CoreAudio XPC IPC and IOKit assertion queries across background & UI callers.
    public func sampleCombined(
        gpuUtilization: Double,
        processes: [ProcessMetrics]
    ) -> (media: MediaActivity, activeMusicAppName: String?) {
        let assertionsByPid = Self.copyPowerAssertionsByPid()

        // Fast scalar CoreAudio check FIRST: when the Mac is completely silent, skip the
        // per-process CoreAudio XPC enumeration completely (~95% CoreAudio IPC savings).
        let audioRunning = Self.isAnyOutputAudioRunning()

        // Authoritative music app detection (independent of video wake locks for vinyl/headphones sync)
        let activeMusicApp: String?
        if audioRunning {
            switch Self.queryCoreAudioActiveMusicApp() {
            case .available(let appName):
                activeMusicApp = appName
            case .unavailable:
                activeMusicApp = Self.detectActiveMusicAppFallback(
                    assertionsByPid: assertionsByPid,
                    processes: processes
                )
            }
        } else {
            activeMusicApp = nil
        }

        // 1. Highest-precision video detection: exact PID holding an IOKit video display wake lock.
        if let videoApp = Self.detectVideoWakeLockApp(from: assertionsByPid) {
            return (
                MediaActivity(kind: .video, appName: videoApp, title: L("视频播放中", "Playing Video"), isPlaying: true),
                activeMusicApp
            )
        }

        // 2. Authoritative music detection
        if let musicApp = activeMusicApp {
            return (
                MediaActivity(kind: .music, appName: musicApp, title: L("正在播放音乐", "Playing Music"), isPlaying: true),
                musicApp
            )
        }

        // 3. Conservative browser/player video fallback when CoreAudio is active and a video app
        //    is actively decoding (CPU >= 3% + GPU >= 12%), choosing the highest-CPU video app.
        if gpuUtilization >= 12.0 && audioRunning {
            let grouped = ProcessMetrics.aggregatedByApp(processes, sortBy: .cpu)
            for proc in grouped where proc.cpuPercent >= 3.0 {
                let haystack = "\(proc.label) \(proc.executableName)".lowercased()
                if let rule = Self.videoAppRules.first(where: { r in r.keywords.contains(where: { haystack.contains($0) }) }) {
                    return (
                        MediaActivity(kind: .video, appName: rule.displayName, title: L("音视频播放中", "Playing Media"), isPlaying: true),
                        nil
                    )
                }
            }
        }

        return (.none, nil)
    }

    /// Independent real-time Music App playback check (unaffected by background browser video wake locks)
    /// so pausing/resuming QQ 音乐 / Apple Music / Spotify / 网易云音乐 / etc. always syncs the room vinyl & headphones.
    public func sampleActiveMusicApp(processes: [ProcessMetrics]) -> String? {
        switch Self.queryCoreAudioActiveMusicApp() {
        case .available(let appName):
            // Authoritative macOS 14.2+ CoreAudio per-process output state:
            // never fall back to noisy CPU/Assertion guesses when CoreAudio returned a valid process list!
            return appName
        case .unavailable:
            guard Self.isAnyOutputAudioRunning() else {
                return nil
            }
            let assertionsByPid = Self.copyPowerAssertionsByPid()
            return Self.detectActiveMusicAppFallback(assertionsByPid: assertionsByPid, processes: processes)
        }
    }

    // MARK: - Signal #0: Zero-Root CoreAudio Per-Process Output Inspection (macOS 14.2+)

    private enum CoreAudioProcessQueryResult {
        case available(activeMusicApp: String?)
        case unavailable
    }

    private static func queryCoreAudioActiveMusicApp() -> CoreAudioProcessQueryResult {
        guard #available(macOS 14.2, *) else {
            return .unavailable
        }

        var listAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &listAddr,
            0,
            nil,
            &dataSize
        )
        let stride = MemoryLayout<AudioObjectID>.stride
        guard sizeStatus == noErr, dataSize >= UInt32(stride) else {
            return .unavailable
        }

        let count = Int(dataSize) / stride
        guard count > 0 else {
            return .unavailable
        }

        var processObjects = [AudioObjectID](repeating: 0, count: count)
        let fetchStatus = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &listAddr,
            0,
            nil,
            &dataSize,
            &processObjects
        )
        guard fetchStatus == noErr else {
            return .unavailable
        }

        defer {
            audioProcessCache.prune(keeping: processObjects)
        }

        var runningAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var bundleAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pidAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        for obj in processObjects where obj != kAudioObjectUnknown {
            // Cheap 4-byte check first; skip idle audio objects without touching BundleID/PID IPC.
            var isRunningOut: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.stride)
            guard AudioObjectGetPropertyData(obj, &runningAddr, 0, nil, &runSize, &isRunningOut) == noErr,
                  isRunningOut != 0 else {
                continue
            }

            // Fast path: reuse cached (bundleId, matchedRule) for known AudioObjectIDs.
            if let cached = audioProcessCache.lookup(obj) {
                if let matched = cached.matchedRule {
                    return .available(activeMusicApp: matched.displayName)
                }
                continue
            }

            // Cache miss (brand-new outputting AudioObjectID): resolve BundleID once.
            var bundleRef: Unmanaged<CFString>?
            var bundleSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.stride)
            let bundleId: String?
            if AudioObjectGetPropertyData(obj, &bundleAddr, 0, nil, &bundleSize, &bundleRef) == noErr,
               let cfStr = bundleRef?.takeRetainedValue() {
                bundleId = cfStr as String
            } else {
                bundleId = nil
            }

            // Match by bundleId first to avoid PID + proc_pidpath IPC when bundleId already identifies a music player.
            var matched = matchMusicAppRule(bundleId: bundleId, path: "")
            if matched == nil {
                var pid: pid_t = 0
                var pidSize = UInt32(MemoryLayout<pid_t>.stride)
                if AudioObjectGetPropertyData(obj, &pidAddr, 0, nil, &pidSize, &pid) == noErr, pid > 0 {
                    let path = ProcessCollector.readProcessPath(pid: pid)
                    matched = matchMusicAppRule(bundleId: bundleId, path: path)
                }
            }

            audioProcessCache.store(
                CachedAudioProcessMeta(bundleId: bundleId ?? "", matchedRule: matched),
                for: obj
            )

            if let matched {
                return .available(activeMusicApp: matched.displayName)
            }
        }

        // Valid CoreAudio process list inspected and zero Music Apps are outputting audio right now.
        return .available(activeMusicApp: nil)
    }

    // MARK: - Power Management Assertions (Zero-Root IOKit)

    internal struct AssertionInfo: Sendable {
        let type: String
        let name: String
        let processName: String
    }

    private static func copyPowerAssertionsByPid() -> [Int32: [AssertionInfo]] {
        var assertionsRef: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&assertionsRef) == kIOReturnSuccess,
              let nsDict = assertionsRef?.takeRetainedValue() as? NSDictionary else {
            return [:]
        }

        var result: [Int32: [AssertionInfo]] = [:]
        for (rawKey, rawValue) in nsDict {
            guard let pidNum = rawKey as? NSNumber,
                  let entries = rawValue as? [[String: Any]] else {
                continue
            }
            let pid = pidNum.int32Value
            guard pid > 0 else { continue }

            let parsed: [AssertionInfo] = entries.compactMap { entry in
                let type = (entry["AssertType"] as? String) ?? ""
                let name = (entry["AssertName"] as? String) ?? ""
                let procName = (entry["Process Name"] as? String) ?? ""
                guard !type.isEmpty || !name.isEmpty else { return nil }
                return AssertionInfo(type: type, name: name, processName: procName)
            }
            if !parsed.isEmpty {
                result[pid] = parsed
            }
        }
        return result
    }

    private static func detectVideoWakeLockApp(from assertionsByPid: [Int32: [AssertionInfo]]) -> String? {
        for (pid, assertions) in assertionsByPid {
            let displayAssertions = assertions.filter { videoAssertionTypes.contains($0.type) }
            guard !displayAssertions.isEmpty else { continue }

            let path = ProcessCollector.readProcessPath(pid: pid)
            let bundleApp = ProcessCollector.extractAppBundleName(from: path)
            let procFallback = displayAssertions.first?.processName ?? ""
            let lowerIdentity = "\(path) \(bundleApp ?? "") \(procFallback)".lowercased()

            let hasVideoAssertionName = displayAssertions.contains { info in
                let lowerName = info.name.lowercased()
                return videoAssertionNameKeywords.contains(where: { lowerName.contains($0) })
            }

            let matchedVideoRule = videoAppRules.first { rule in
                rule.keywords.contains(where: { lowerIdentity.contains($0) })
            }

            // Require either a known video/browser app holding a display sleep lock
            // OR an explicit video/media/WebRTC assertion name (ignoring generic caffeinate/powerd locks).
            if let rule = matchedVideoRule {
                if hasVideoAssertionName || !lowerIdentity.contains("caffeinate") {
                    return rule.displayName
                }
            } else if hasVideoAssertionName {
                // Skip non-player system daemons unless explicitly matched above
                if !lowerIdentity.contains("powerd") && !lowerIdentity.contains("windowserver") && !lowerIdentity.contains("caffeinate") {
                    if let app = bundleApp, !app.isEmpty {
                        return app
                    }
                    if !procFallback.isEmpty {
                        return procFallback
                    }
                }
            }
        }
        return nil
    }

    private static func detectActiveMusicAppFallback(
        assertionsByPid: [Int32: [AssertionInfo]],
        processes: [ProcessMetrics]
    ) -> String? {
        let runningApps = NSWorkspace.shared.runningApplications

        // Collect all PIDs holding audio/system-sleep assertions and resolve their identity strings once
        var assertionIdentities: [String] = []
        for (pid, assertions) in assertionsByPid {
            let hasAudioOrSystemAssertion = assertions.contains { info in
                audioAssertionTypes.contains(info.type)
                    || info.name.lowercased().contains("audio")
                    || info.name.lowercased().contains("music")
            }
            guard hasAudioOrSystemAssertion else { continue }
            let path = ProcessCollector.readProcessPath(pid: pid)
            let procName = assertions.first?.processName ?? ""
            assertionIdentities.append("\(path) \(procName)".lowercased())
        }

        for rule in musicRules {
            let matchingRunning = runningApps.filter { app in
                guard let bid = app.bundleIdentifier?.lowercased() else { return false }
                return rule.bundleHints.contains(where: { bid.contains($0) })
            }
            guard !matchingRunning.isEmpty else { continue }

            // Signal 1: Music app PID (or helper PID) holds an active power/audio assertion
            let pids = Set(matchingRunning.map(\.processIdentifier))
            let hasDirectPidAssertion = pids.contains { pid in
                guard let list = assertionsByPid[pid] else { return false }
                return list.contains { info in
                    audioAssertionTypes.contains(info.type)
                        || info.name.lowercased().contains("audio")
                        || info.name.lowercased().contains("music")
                }
            }
            let hasHelperAssertion = assertionIdentities.contains { identity in
                rule.processKeywords.contains(where: { identity.contains($0) })
            }

            // Signal 2: Summed CPU% across the music app's processes >= threshold
            let summedCPU = processes.reduce(0.0) { acc, proc in
                let hay = "\(proc.label) \(proc.name)".lowercased()
                let matches = pids.contains(proc.pid)
                    || rule.processKeywords.contains(where: { hay.contains($0) })
                    || hay.contains(rule.displayNameZh.lowercased())
                    || hay.contains(rule.displayNameEn.lowercased())
                return matches ? (acc + proc.cpuPercent) : acc
            }

            if hasDirectPidAssertion || hasHelperAssertion || summedCPU >= activeMusicCPUThreshold {
                return rule.displayName
            }
        }

        return nil
    }

    // MARK: - CoreAudio Output Stream Active Check

    private static func isAnyOutputAudioRunning() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return false
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.stride
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return false
        }

        for deviceID in deviceIDs {
            var outStreamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(deviceID, &outStreamAddr, 0, nil, &streamSize) == noErr,
                  streamSize > 0 else {
                continue
            }

            var runningAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var isRunning: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.stride)
            if AudioObjectGetPropertyData(deviceID, &runningAddr, 0, nil, &runSize, &isRunning) == noErr,
               isRunning != 0 {
                return true
            }
        }
        return false
    }
}
#endif
