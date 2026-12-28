#if os(macOS)
import Foundation
import AppKit
import Darwin
import PawStatCore

public struct ProcessMemberDetail: Identifiable, Equatable, Sendable {
    public var id: Int32 { pid }
    public let pid: Int32
    public let parentPid: Int32
    public let name: String
    public let executablePath: String?
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let threadCount: Int
    public let architecture: String
    public let cpuTimeSeconds: Double
    public let isMainApp: Bool

    public init(
        pid: Int32,
        parentPid: Int32,
        name: String,
        executablePath: String?,
        cpuPercent: Double,
        memoryBytes: UInt64,
        threadCount: Int,
        architecture: String,
        cpuTimeSeconds: Double,
        isMainApp: Bool
    ) {
        self.pid = pid
        self.parentPid = parentPid
        self.name = name
        self.executablePath = executablePath
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.threadCount = threadCount
        self.architecture = architecture
        self.cpuTimeSeconds = cpuTimeSeconds
        self.isMainApp = isMainApp
    }
}

public struct ProcessInspectionSnapshot: Equatable, Sendable {
    public let groupLabel: String
    public let isGrouped: Bool
    public let primaryPid: Int32
    public let bundlePath: String?
    public let executablePath: String?
    public let architecture: String
    public let totalCpuPercent: Double
    public let totalMemoryBytes: UInt64
    public let totalThreads: Int
    public let members: [ProcessMemberDetail]
    public let canTerminate: Bool

    public init(
        groupLabel: String,
        isGrouped: Bool,
        primaryPid: Int32,
        bundlePath: String?,
        executablePath: String?,
        architecture: String,
        totalCpuPercent: Double,
        totalMemoryBytes: UInt64,
        totalThreads: Int,
        members: [ProcessMemberDetail],
        canTerminate: Bool
    ) {
        self.groupLabel = groupLabel
        self.isGrouped = isGrouped
        self.primaryPid = primaryPid
        self.bundlePath = bundlePath
        self.executablePath = executablePath
        self.architecture = architecture
        self.totalCpuPercent = totalCpuPercent
        self.totalMemoryBytes = totalMemoryBytes
        self.totalThreads = totalThreads
        self.members = members
        self.canTerminate = canTerminate
    }
}

/// On-demand, zero-root Process Inspector for Level-3 floating detail cards.
/// Expands grouped apps (e.g. `Antigravity ×12`, `Google Chrome ×18`) into live child PIDs
/// with thread counts, CPU time, architecture (Apple Silicon vs Rosetta), paths, and safe controls.
public enum ProcessDetailInspector {
    public static func inspect(
        label: String,
        primaryPid: Int32,
        isGrouped: Bool,
        liveProcesses: [ProcessMetrics],
        knownMemberPids: [Int32] = [],
        scanAllSystemPids: Bool = true
    ) -> ProcessInspectionSnapshot {
        let normalizedTarget = ProcessMetrics.normalizedGroupLabel(for: label).lowercased()
        let liveByPid: [Int32: ProcessMetrics] = Dictionary(uniqueKeysWithValues: liveProcesses.map { ($0.pid, $0) })

        var candidatePids: Set<Int32> = []
        if primaryPid > 0 {
            candidatePids.insert(primaryPid)
        }
        for pid in knownMemberPids where pid > 1 {
            candidatePids.insert(pid)
        }

        if isGrouped {
            // Pull matching PIDs from live snapshot first
            for proc in liveProcesses {
                let norm = ProcessMetrics.normalizedGroupLabel(for: proc.label).lowercased()
                if norm == normalizedTarget || proc.label.lowercased() == label.lowercased() {
                    candidatePids.insert(proc.pid)
                }
            }
            // Scan all live PIDs only on initial open (or explicit full refresh) so small
            // helper PIDs beyond top-60 appear without repeating 600+ proc_pidpath syscalls every tick.
            if scanAllSystemPids {
                let allPids = listAllPids()
                for pid in allPids where pid > 1 && !candidatePids.contains(pid) {
                    if let path = readProcessPath(pid: pid) {
                        if let appName = extractAppBundleName(fromPath: path),
                           ProcessMetrics.normalizedGroupLabel(for: appName).lowercased() == normalizedTarget {
                            candidatePids.insert(pid)
                            continue
                        }
                        let base = (path as NSString).lastPathComponent
                        if ProcessMetrics.normalizedGroupLabel(for: base).lowercased() == normalizedTarget {
                            candidatePids.insert(pid)
                        }
                    } else if let name = readProcessName(pid: pid),
                              ProcessMetrics.normalizedGroupLabel(for: name).lowercased() == normalizedTarget {
                        candidatePids.insert(pid)
                    }
                }
            }
        }

        let tb = ProcessCollector.timebaseInfo
        let nanosPerTick = tb.denom > 0 ? (Double(tb.numer) / Double(tb.denom)) : 1.0
        var members: [ProcessMemberDetail] = []
        members.reserveCapacity(candidatePids.count)

        var resolvedBundlePath: String?
        var resolvedExecPath: String?

        for pid in candidatePids {
            var allInfo = proc_taskallinfo()
            let size = proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &allInfo, Int32(MemoryLayout<proc_taskallinfo>.stride))
            guard size == MemoryLayout<proc_taskallinfo>.stride else { continue }

            let execPath = readProcessPath(pid: pid)
            let name: String = {
                if let execPath, !execPath.isEmpty {
                    return (execPath as NSString).lastPathComponent
                }
                if let live = liveByPid[pid] { return live.name }
                return readProcessName(pid: pid) ?? "pid_\(pid)"
            }()

            let bundlePath = execPath.flatMap(extractAppBundlePath(fromPath:))
            if let bp = bundlePath, resolvedBundlePath == nil {
                resolvedBundlePath = bp
            }
            if pid == primaryPid, let execPath {
                resolvedExecPath = execPath
            }

            let physMem = readPhysicalFootprint(pid: pid)
                ?? liveByPid[pid]?.memoryBytes
                ?? allInfo.ptinfo.pti_resident_size
            let cpuPct = liveByPid[pid]?.cpuPercent ?? 0.0
            let threads = Int(allInfo.ptinfo.pti_threadnum)
            let totalTicks = allInfo.ptinfo.pti_total_user &+ allInfo.ptinfo.pti_total_system
            let cpuSeconds = (Double(totalTicks) * nanosPerTick) / 1_000_000_000.0
            let arch = detectArchitecture(pid: pid)
            let isMain = (pid == primaryPid) || (bundlePath != nil && !(execPath?.contains("Helper") ?? false))

            members.append(ProcessMemberDetail(
                pid: pid,
                parentPid: Int32(allInfo.pbsd.pbi_ppid),
                name: name,
                executablePath: execPath,
                cpuPercent: cpuPct,
                memoryBytes: physMem,
                threadCount: max(1, threads),
                architecture: arch,
                cpuTimeSeconds: cpuSeconds,
                isMainApp: isMain
            ))
        }

        members.sort { lhs, rhs in
            if abs(lhs.cpuPercent - rhs.cpuPercent) >= 0.5 {
                return lhs.cpuPercent > rhs.cpuPercent
            }
            if lhs.memoryBytes != rhs.memoryBytes {
                return lhs.memoryBytes > rhs.memoryBytes
            }
            return lhs.pid < rhs.pid
        }

        let totalCPU = (members.reduce(0.0) { $0 + $1.cpuPercent } * 10).rounded() / 10
        let totalMem = members.reduce(UInt64(0)) { $0 &+ $1.memoryBytes }
        let totalThreads = members.reduce(0) { $0 + $1.threadCount }
        let mainMember = members.first(where: { $0.pid == primaryPid }) ?? members.first
        let arch = mainMember?.architecture ?? hostNativeArchLabel()
        let execPath = resolvedExecPath ?? mainMember?.executablePath
        let selfPid = getpid()
        let canTerm = !members.isEmpty && members.allSatisfy { $0.pid > 1 && $0.pid != selfPid }

        return ProcessInspectionSnapshot(
            groupLabel: label,
            isGrouped: isGrouped,
            primaryPid: mainMember?.pid ?? primaryPid,
            bundlePath: resolvedBundlePath,
            executablePath: execPath,
            architecture: arch,
            totalCpuPercent: totalCPU,
            totalMemoryBytes: totalMem,
            totalThreads: totalThreads,
            members: members,
            canTerminate: canTerm
        )
    }

    @MainActor
    public static func revealInFinder(path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Safely terminates one or more user processes (refusing PID <= 1 and PawStat itself).
    @MainActor
    @discardableResult
    public static func terminate(pids: [Int32], force: Bool) -> Bool {
        let selfPid = getpid()
        var acted = false
        for pid in pids where pid > 1 && pid != selfPid {
            if let running = NSRunningApplication(processIdentifier: pid) {
                if force {
                    if running.forceTerminate() { acted = true; continue }
                } else {
                    if running.terminate() { acted = true; continue }
                }
            }
            if kill(pid, force ? SIGKILL : SIGTERM) == 0 {
                acted = true
            }
        }
        return acted
    }

    internal static func extractAppBundlePath(fromPath path: String) -> String? {
        guard let range = path.range(of: ".app/") else {
            return path.hasSuffix(".app") ? path : nil
        }
        return String(path[..<range.upperBound].dropLast())
    }

    internal static func extractAppBundleName(fromPath path: String) -> String? {
        guard let bundlePath = extractAppBundlePath(fromPath: path) else { return nil }
        let last = (bundlePath as NSString).lastPathComponent
        return last.hasSuffix(".app") ? String(last.dropLast(4)) : last
    }

    private static func listAllPids() -> [Int32] {
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard bytes > 0 else { return [] }
        let count = Int(bytes) / MemoryLayout<Int32>.stride + 32
        var buf = [Int32](repeating: 0, count: count)
        let actual = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &buf, Int32(buf.count * MemoryLayout<Int32>.stride))
        let n = max(0, Int(actual) / MemoryLayout<Int32>.stride)
        return Array(buf.prefix(n))
    }

    private static func readProcessPath(pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        guard len > 0 else { return nil }
        return String(decoding: buf.prefix(Int(len)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func readProcessName(pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: 256)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        guard len > 0 else { return nil }
        return String(decoding: buf.prefix(Int(len)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func readPhysicalFootprint(pid: Int32) -> UInt64? {
        var rusage = rusage_info_v4()
        let res = withUnsafeMutablePointer(to: &rusage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rPtr in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rPtr)
            }
        }
        guard res == 0, rusage.ri_phys_footprint > 0 else { return nil }
        return rusage.ri_phys_footprint
    }

    private static func hostNativeArchLabel() -> String {
        #if arch(arm64)
        return "Apple Silicon"
        #else
        return "Intel (x86_64)"
        #endif
    }

    private static func detectArchitecture(pid: Int32) -> String {
        #if arch(arm64)
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var kinfo = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        if sysctl(&mib, UInt32(mib.count), &kinfo, &size, nil, 0) == 0 {
            // P_TRANSLATED (0x00020000) marks Rosetta 2 translated x86_64 processes on Apple Silicon
            let pTranslated: Int32 = 0x00020000
            if (kinfo.kp_proc.p_flag & pTranslated) != 0 {
                return "Rosetta (x86_64)"
            }
        }
        return "Apple Silicon"
        #else
        return "Intel (x86_64)"
        #endif
    }
}
#endif
