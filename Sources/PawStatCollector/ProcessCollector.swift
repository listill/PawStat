#if os(macOS)
import Foundation
import Darwin
import PawStatCore

/// Zero-root Process & AI Tool detector via Darwin `proc_listpids`, `proc_pidinfo`,
/// `proc_pid_rusage` (`ri_phys_footprint`), and `mach_timebase_info`.
public final class ProcessCollector: @unchecked Sendable {
    private struct Rule {
        let id: String
        let displayName: String
        let category: String
        let keywordBytes: [[UInt8]]
        let workingCpuThreshold: Double

        init(id: String, displayName: String, category: String, keywords: [String], workingCpuThreshold: Double) {
            self.id = id
            self.displayName = displayName
            self.category = category
            self.keywordBytes = keywords.map { Array($0.utf8) }
            self.workingCpuThreshold = workingCpuThreshold
        }
    }

    private struct CachedPidMeta {
        let procName: String
        let label: String
        let matchedRuleIndex: Int?
    }

    private static let rules: [Rule] = [
        Rule(id: "openclaw", displayName: "OpenClaw", category: "agent", keywords: ["openclaw"], workingCpuThreshold: 3.5),
        Rule(id: "claude", displayName: "Claude Code", category: "coding", keywords: ["claude"], workingCpuThreshold: 3.5),
        Rule(id: "codex", displayName: "Codex", category: "coding", keywords: ["codex"], workingCpuThreshold: 3.5),
        Rule(id: "cursor", displayName: "Cursor", category: "coding", keywords: ["cursor"], workingCpuThreshold: 18.0),
        Rule(id: "antigravity", displayName: "Antigravity", category: "coding", keywords: ["antigravity"], workingCpuThreshold: 18.0),
        Rule(id: "ollama", displayName: "Ollama", category: "llm", keywords: ["ollama"], workingCpuThreshold: 5.0),
        Rule(id: "mlx", displayName: "MLX LM", category: "llm", keywords: ["mlx_lm", "mlx.lm", "mlx-lm"], workingCpuThreshold: 5.0),
        Rule(id: "llama", displayName: "llama-server", category: "llm", keywords: ["llama-server", "llama.cpp"], workingCpuThreshold: 5.0),
        Rule(id: "xcodebuild", displayName: "xcodebuild", category: "build", keywords: ["xcodebuild", "swift-frontend"], workingCpuThreshold: 6.0),
        Rule(id: "cargo", displayName: "Cargo / rustc", category: "build", keywords: ["cargo", "rustc"], workingCpuThreshold: 6.0),
        Rule(id: "docker", displayName: "Docker / OrbStack", category: "container", keywords: ["orbstack", "com.docker", "dockerd"], workingCpuThreshold: 8.0),
        Rule(id: "ffmpeg", displayName: "FFmpeg", category: "build", keywords: ["ffmpeg"], workingCpuThreshold: 10.0)
    ]

    /// Mach absolute timebase ratio (`numer / denom` nanoseconds per Mach tick).
    /// On Apple Silicon (24 MHz clock), this is `125 / 3 ≈ 41.6667 ns/tick`.
    internal static let timebaseInfo: (numer: UInt32, denom: UInt32) = {
        var tb = mach_timebase_info_data_t()
        if mach_timebase_info(&tb) == KERN_SUCCESS, tb.denom > 0 {
            return (tb.numer, tb.denom)
        }
        return (1, 1)
    }()

    /// Converts a delta of Mach absolute CPU time ticks (`pti_total_user + pti_total_system`)
    /// into Activity Monitor–accurate CPU percentage.
    internal static func cpuPercentFromMachTicks(
        deltaTicks: UInt64,
        elapsedSeconds: TimeInterval,
        numer: UInt32 = ProcessCollector.timebaseInfo.numer,
        denom: UInt32 = ProcessCollector.timebaseInfo.denom,
        coreCount: Int = ProcessInfo.processInfo.activeProcessorCount
    ) -> Double {
        guard elapsedSeconds > 0, denom > 0 else { return 0 }
        let deltaNanos = Double(deltaTicks) * (Double(numer) / Double(denom))
        let deltaSec = deltaNanos / 1_000_000_000.0
        let maxPercent = 100.0 * Double(max(1, coreCount))
        return min(maxPercent, max(0.0, (deltaSec / elapsedSeconds) * 100.0))
    }

    private static let genericHelperBinaryBytes: [[UInt8]] = [
        "node", "esbuild", "rg", "electron", "tsserver",
        "crashpad_handler", "chrome_crashpad_handler", "language_server"
    ].map { Array($0.utf8) }

    private var prevCpuTicks: [Int32: UInt64] = [:]
    private var prevSampleTime: TimeInterval = 0
    private var pidMetaCache: [Int32: CachedPidMeta] = [:]
    private var pathScratch = [CChar](repeating: 0, count: 4096) // PROC_PIDPATHINFO_MAXSIZE
    private var nameScratch = [CChar](repeating: 0, count: 256)
    private var pidsScratch: [Int32] = []
    private var activeRules: [Rule] = ProcessCollector.rules

    public init() {
        _ = sample()
    }

    /// Updates user-defined custom process rules. Enabled rules are prepended ahead of built-in
    /// rules so user overrides win immediately, and `pidMetaCache` is cleared for instant re-matching.
    public func updateCustomRules(_ customRules: [CustomProcessRule]) {
        let compiled: [Rule] = customRules.compactMap { rule in
            guard rule.isEnabled else { return nil }
            let kw = rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !kw.isEmpty else { return nil }
            let name = rule.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            return Rule(
                id: "custom_\(rule.id)",
                displayName: name.isEmpty ? rule.keyword : name,
                category: rule.category.rawValue,
                keywords: [kw],
                workingCpuThreshold: rule.minCPUPercent
            )
        }
        activeRules = compiled + Self.rules
        pidMetaCache.removeAll(keepingCapacity: true)
    }

    /// Pure testable matcher applying enabled `CustomProcessRule`s against a list of `ProcessMetrics`.
    internal static func matchCustomRules(
        _ customRules: [CustomProcessRule],
        against processes: [ProcessMetrics]
    ) -> [ActiveAIApp] {
        var results: [ActiveAIApp] = []
        for rule in customRules where rule.isEnabled {
            let kw = rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !kw.isEmpty else { continue }
            var cpuSum = 0.0
            var memSum: UInt64 = 0
            var matchedAny = false
            for proc in processes {
                let hay = "\(proc.name) \(proc.label)".lowercased()
                if hay.contains(kw) {
                    matchedAny = true
                    cpuSum += proc.cpuPercent
                    memSum &+= proc.memoryBytes
                }
            }
            if matchedAny {
                let name = rule.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                results.append(ActiveAIApp(
                    id: "custom_\(rule.id)",
                    displayName: name.isEmpty ? rule.keyword : name,
                    category: rule.category.rawValue,
                    cpuPercent: (cpuSum * 10).rounded() / 10,
                    memoryBytes: memSum,
                    isWorking: cpuSum >= rule.minCPUPercent
                ))
            }
        }
        return results
    }

    public func sample() -> (activeAIApps: [ActiveAIApp], topProcesses: [ProcessMetrics], groupedProcesses: [GroupedProcessMetric]) {
        let bufferBytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard bufferBytes > 0 else { return ([], [], []) }

        let neededCount = max(Int(bufferBytes) / MemoryLayout<Int32>.stride + 64, 256)
        if pidsScratch.count < neededCount {
            pidsScratch = [Int32](repeating: 0, count: neededCount)
        }
        let bytesReturned = proc_listpids(
            UInt32(PROC_ALL_PIDS),
            0,
            &pidsScratch,
            Int32(pidsScratch.count * MemoryLayout<Int32>.stride)
        )
        let pidCount = Int(bytesReturned) / MemoryLayout<Int32>.stride
        guard pidCount > 0 else { return ([], [], []) }

        let now = Date().timeIntervalSince1970
        let dt = prevSampleTime > 0 ? max(0.2, now - prevSampleTime) : 1.0
        let coreCount = ProcessInfo.processInfo.activeProcessorCount
        let tb = Self.timebaseInfo

        var nextCpuTicks: [Int32: UInt64] = [:]
        nextCpuTicks.reserveCapacity(pidCount)

        var collected: [ProcessMetrics] = []
        collected.reserveCapacity(256)

        let rulesSnapshot = activeRules
        let ruleCount = rulesSnapshot.count
        var ruleCpu = [Double](repeating: 0, count: ruleCount)
        var ruleMem = [UInt64](repeating: 0, count: ruleCount)
        var ruleMatched = [Bool](repeating: false, count: ruleCount)

        var ancestorAppCache: [Int32: String?]? = nil

        for i in 0..<pidCount {
            let pid = pidsScratch[i]
            guard pid > 0 else { continue }

            var taskInfo = proc_taskinfo()
            let infoSize = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, Int32(MemoryLayout<proc_taskinfo>.stride))
            guard infoSize == MemoryLayout<proc_taskinfo>.stride else { continue }

            let totalTicks = taskInfo.pti_total_user &+ taskInfo.pti_total_system
            nextCpuTicks[pid] = totalTicks

            let prevTicks = prevCpuTicks[pid]
            let sameProcess: Bool
            var cpuPct = 0.0
            if let prev = prevTicks, totalTicks >= prev {
                sameProcess = true
                if prevSampleTime > 0 {
                    cpuPct = Self.cpuPercentFromMachTicks(
                        deltaTicks: totalTicks - prev,
                        elapsedSeconds: dt,
                        numer: tb.numer,
                        denom: tb.denom,
                        coreCount: coreCount
                    )
                }
            } else {
                sameProcess = false
                if prevTicks != nil {
                    // PID was reused by a newer process with lower accumulated ticks.
                    pidMetaCache.removeValue(forKey: pid)
                }
            }

            // Use Activity Monitor's real `ri_phys_footprint` (includes compressed footprint);
            // fall back to `pti_resident_size` only when rusage is unavailable.
            let memBytes = Self.readPhysicalFootprint(pid: pid) ?? taskInfo.pti_resident_size
            guard memBytes >= 1_000_000 || cpuPct >= 0.1 else { continue }

            let meta: CachedPidMeta
            if sameProcess, let cached = pidMetaCache[pid] {
                meta = cached
            } else {
                let resolved = resolvePidMeta(pid: pid, ancestorAppCache: &ancestorAppCache)
                pidMetaCache[pid] = resolved
                meta = resolved
            }

            if let ruleIdx = meta.matchedRuleIndex {
                ruleMatched[ruleIdx] = true
                ruleCpu[ruleIdx] += cpuPct
                ruleMem[ruleIdx] &+= memBytes
            }

            collected.append(ProcessMetrics(
                pid: pid,
                name: meta.procName,
                label: meta.label,
                cpuPercent: (cpuPct * 10).rounded() / 10,
                memoryBytes: memBytes
            ))
        }

        // Prune exited PIDs from persistent metadata cache.
        if !pidMetaCache.isEmpty {
            var stalePids: [Int32] = []
            for cachedPid in pidMetaCache.keys where nextCpuTicks[cachedPid] == nil {
                stalePids.append(cachedPid)
            }
            for stalePid in stalePids {
                pidMetaCache.removeValue(forKey: stalePid)
            }
        }

        prevCpuTicks = nextCpuTicks
        prevSampleTime = now

        var aiApps: [ActiveAIApp] = []
        for idx in 0..<ruleCount where ruleMatched[idx] {
            let rule = rulesSnapshot[idx]
            let cpu = ruleCpu[idx]
            aiApps.append(ActiveAIApp(
                id: rule.id,
                displayName: rule.displayName,
                category: rule.category,
                cpuPercent: (cpu * 10).rounded() / 10,
                memoryBytes: ruleMem[idx],
                isWorking: cpu >= rule.workingCpuThreshold
            ))
        }
        aiApps.sort { lhs, rhs in
            if lhs.isWorking != rhs.isWorking { return lhs.isWorking }
            return lhs.memoryBytes > rhs.memoryBytes
        }

        let topProcesses = Self.selectTopProcesses(from: collected, maxCount: 60)
        let groupedProcesses = Self.selectTopGroupedProcesses(from: collected, maxCount: 30)

        return (aiApps, topProcesses, groupedProcesses)
    }

    private func resolvePidMeta(
        pid: Int32,
        ancestorAppCache: inout [Int32: String?]?
    ) -> CachedPidMeta {
        let pathLen = readProcessPathIntoScratch(pid: pid)
        if pathLen > 0 {
            let parsed: (procName: String, bundleName: String?, matchedRuleIndex: Int?, isGenericHelper: Bool) =
                pathScratch.withUnsafeBufferPointer { buf in
                    guard let base = buf.baseAddress else {
                        return ("pid_\(pid)", nil, nil, false)
                    }
                    return base.withMemoryRebound(to: UInt8.self, capacity: pathLen) { u8 in
                        let pathBytes = UnsafeBufferPointer(start: u8, count: pathLen)
                        let nameRange = Self.lastPathComponentRange(inUTF8: pathBytes)
                        let nameSlice = UnsafeBufferPointer(start: u8 + nameRange.start, count: nameRange.count)
                        let procName = nameRange.count > 0
                            ? String(decoding: nameSlice, as: UTF8.self)
                            : "pid_\(pid)"
                        let bundleName = Self.extractAppBundleName(fromUTF8: pathBytes)
                        let ruleIdx = Self.matchRuleIndex(inUTF8: pathBytes, rules: activeRules)
                        let genericHelper = (ruleIdx == nil && bundleName == nil)
                            && Self.isGenericHelperBinary(bytes: nameSlice)
                        return (procName, bundleName, ruleIdx, genericHelper)
                    }
                }

            var label: String
            if let ruleIdx = parsed.matchedRuleIndex {
                label = activeRules[ruleIdx].displayName
            } else if let bundleName = parsed.bundleName {
                label = bundleName
            } else {
                label = parsed.procName
                if parsed.isGenericHelper {
                    if ancestorAppCache == nil { ancestorAppCache = [:] }
                    if let ancestorApp = resolveAncestorAppName(pid: pid, cache: &ancestorAppCache!) {
                        label = ancestorApp
                    }
                }
            }
            return CachedPidMeta(
                procName: parsed.procName,
                label: label,
                matchedRuleIndex: parsed.matchedRuleIndex
            )
        }

        let nameLen = readProcessNameIntoScratch(pid: pid)
        if nameLen > 0 {
            let parsed: (procName: String, matchedRuleIndex: Int?, isGenericHelper: Bool) =
                nameScratch.withUnsafeBufferPointer { buf in
                    guard let base = buf.baseAddress else {
                        return ("pid_\(pid)", nil, false)
                    }
                    return base.withMemoryRebound(to: UInt8.self, capacity: nameLen) { u8 in
                        let nameBytes = UnsafeBufferPointer(start: u8, count: nameLen)
                        let procName = String(decoding: nameBytes, as: UTF8.self)
                        let ruleIdx = Self.matchRuleIndex(inUTF8: nameBytes, rules: activeRules)
                        let genericHelper = (ruleIdx == nil) && Self.isGenericHelperBinary(bytes: nameBytes)
                        return (procName, ruleIdx, genericHelper)
                    }
                }

            var label: String
            if let ruleIdx = parsed.matchedRuleIndex {
                label = activeRules[ruleIdx].displayName
            } else {
                label = parsed.procName
                if parsed.isGenericHelper {
                    if ancestorAppCache == nil { ancestorAppCache = [:] }
                    if let ancestorApp = resolveAncestorAppName(pid: pid, cache: &ancestorAppCache!) {
                        label = ancestorApp
                    }
                }
            }
            return CachedPidMeta(
                procName: parsed.procName,
                label: label,
                matchedRuleIndex: parsed.matchedRuleIndex
            )
        }

        let fallback = "pid_\(pid)"
        return CachedPidMeta(procName: fallback, label: fallback, matchedRuleIndex: nil)
    }

    /// Aggregates 100% of collected PIDs by application BEFORE any truncation so multi-helper
    /// apps with dozens of smaller processes (e.g. Cursor, Chrome, Antigravity, LarkSuite)
    /// report accurate full-app RAM & CPU totals matching Activity Monitor.
    internal static func selectTopGroupedProcesses(
        from collected: [ProcessMetrics],
        maxCount: Int = 30
    ) -> [GroupedProcessMetric] {
        guard !collected.isEmpty, maxCount > 0 else { return [] }
        let allGroupedByMem = ProcessMetrics.aggregatedByApp(collected, sortBy: .memory)
        if allGroupedByMem.count <= maxCount {
            return allGroupedByMem
        }

        var selectedById: [String: GroupedProcessMetric] = [:]
        selectedById.reserveCapacity(maxCount)

        // Guarantee top active CPU apps (up to 8) are retained alongside top memory apps
        let byCPU = GroupedProcessMetric.sorted(allGroupedByMem, by: .cpu)
        for grp in byCPU where grp.cpuPercent >= 1.0 && selectedById.count < min(8, maxCount) {
            selectedById[grp.id] = grp
        }
        for grp in allGroupedByMem where selectedById.count < maxCount {
            if selectedById[grp.id] == nil {
                selectedById[grp.id] = grp
            }
        }
        return GroupedProcessMetric.sorted(Array(selectedById.values), by: .memory)
    }

    private static func readParentPid(pid: Int32) -> Int32 {
        var bsdInfo = proc_bsdinfo()
        let size = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, Int32(MemoryLayout<proc_bsdinfo>.stride))
        guard size == MemoryLayout<proc_bsdinfo>.stride else { return 0 }
        return Int32(bsdInfo.pbi_ppid)
    }

    private func resolveAncestorAppName(pid: Int32, cache: inout [Int32: String?]) -> String? {
        var current = Self.readParentPid(pid: pid)
        var hops = 0
        var visited: [Int32] = []
        while current > 1 && hops < 6 {
            if let cached = cache[current] {
                for v in visited { cache[v] = cached }
                return cached
            }
            visited.append(current)
            let pathLen = readProcessPathIntoScratch(pid: current)
            if pathLen > 0 {
                let resolvedName: String? = pathScratch.withUnsafeBufferPointer { buf in
                    guard let base = buf.baseAddress else { return nil }
                    return base.withMemoryRebound(to: UInt8.self, capacity: pathLen) { u8 in
                        let pathBytes = UnsafeBufferPointer(start: u8, count: pathLen)
                        if let appName = Self.extractAppBundleName(fromUTF8: pathBytes) {
                            return ProcessMetrics.normalizedGroupLabel(for: appName)
                        }
                        if let ruleIdx = Self.matchRuleIndex(inUTF8: pathBytes, rules: activeRules) {
                            return activeRules[ruleIdx].displayName
                        }
                        return nil
                    }
                }
                if let resolvedName {
                    for v in visited { cache[v] = resolvedName }
                    return resolvedName
                }
            }
            let next = Self.readParentPid(pid: current)
            if next <= 1 || next == current { break }
            current = next
            hops += 1
        }
        for v in visited { cache[v] = nil }
        return nil
    }

    /// Selects up to `maxCount` (default 60) raw processes so multi-process apps (Cursor, Chrome,
    /// Antigravity, LarkSuite) keep all significant helper PIDs (`>= 24 MB` or `>= 0.5% CPU`)
    /// for accurate `aggregatedByApp` summing, while guaranteeing active high-CPU spikes are preserved.
    internal static func selectTopProcesses(from collected: [ProcessMetrics], maxCount: Int = 60) -> [ProcessMetrics] {
        guard !collected.isEmpty, maxCount > 0 else { return [] }

        let significant = collected.filter { $0.memoryBytes >= 24_000_000 || $0.cpuPercent >= 0.5 }
        let pool = significant.count >= min(maxCount, collected.count) ? significant : collected

        let topByCPU = ProcessMetrics.sorted(pool, by: .cpu).prefix(min(20, maxCount))
        let topByMem = ProcessMetrics.sorted(pool, by: .memory).prefix(maxCount)

        var selectedByPid: [Int32: ProcessMetrics] = [:]
        selectedByPid.reserveCapacity(maxCount)

        // 1. Guarantee slots for genuine high-CPU spikes first (up to 15) so low-RAM spikes are never dropped
        let highCPUSpikes = topByCPU.filter { $0.cpuPercent >= 0.5 }.prefix(min(15, maxCount))
        for proc in highCPUSpikes {
            selectedByPid[proc.pid] = proc
        }

        // 2. Fill with top memory consumers (preserving multi-helper footprints for app grouping)
        for proc in topByMem where selectedByPid.count < maxCount {
            if selectedByPid[proc.pid] == nil {
                selectedByPid[proc.pid] = proc
            }
        }

        // 3. Fill any remaining slots from top CPU processes
        for proc in topByCPU where selectedByPid.count < maxCount {
            if selectedByPid[proc.pid] == nil {
                selectedByPid[proc.pid] = proc
            }
        }

        // 4. Top up from full collected list if needed
        if selectedByPid.count < maxCount && selectedByPid.count < collected.count {
            for proc in ProcessMetrics.sorted(collected, by: .memory) where selectedByPid.count < maxCount {
                if selectedByPid[proc.pid] == nil {
                    selectedByPid[proc.pid] = proc
                }
            }
        }

        return ProcessMetrics.sorted(Array(selectedByPid.values), by: .memory)
    }

    private static func readPhysicalFootprint(pid: Int32) -> UInt64? {
        var rusage = rusage_info_v4()
        let result: Int32 = withUnsafeMutablePointer(to: &rusage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rusagePtr in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rusagePtr)
            }
        }
        guard result == 0, rusage.ri_phys_footprint > 0 else { return nil }
        return rusage.ri_phys_footprint
    }

    /// Zero-root executable path lookup via Darwin `proc_pidpath` (used by UI "Reveal in Finder").
    public static func executablePath(forPid pid: Int32) -> String? {
        guard pid > 0 else { return nil }
        let path = readProcessPath(pid: pid)
        return path.isEmpty ? nil : path
    }

    private func readProcessPathIntoScratch(pid: Int32) -> Int {
        let cap = pathScratch.count
        let rawLen = proc_pidpath(pid, &pathScratch, UInt32(cap))
        guard rawLen > 0 else { return 0 }
        let limit = min(Int(rawLen), cap - 1)
        var actualLen = 0
        while actualLen < limit && pathScratch[actualLen] != 0 {
            actualLen &+= 1
        }
        pathScratch[actualLen] = 0
        return actualLen
    }

    private func readProcessNameIntoScratch(pid: Int32) -> Int {
        let cap = nameScratch.count
        let rawLen = proc_name(pid, &nameScratch, UInt32(cap))
        guard rawLen > 0 else { return 0 }
        let limit = min(Int(rawLen), cap - 1)
        var actualLen = 0
        while actualLen < limit && nameScratch[actualLen] != 0 {
            actualLen &+= 1
        }
        nameScratch[actualLen] = 0
        return actualLen
    }

    internal static func readProcessPath(pid: Int32) -> String {
        var pathBuf = [CChar](repeating: 0, count: 4096) // PROC_PIDPATHINFO_MAXSIZE
        let pathLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
        guard pathLen > 0 else { return "" }
        let limit = min(Int(pathLen), pathBuf.count - 1)
        return pathBuf.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return "" }
            return base.withMemoryRebound(to: UInt8.self, capacity: limit) { u8 in
                var actualLen = 0
                while actualLen < limit && u8[actualLen] != 0 {
                    actualLen &+= 1
                }
                return String(decoding: UnsafeBufferPointer(start: u8, count: actualLen), as: UTF8.self)
            }
        }
    }

    // MARK: - Zero-Allocation ASCII / UTF-8 Path & Rule Matching Helpers

    @inline(__always)
    private static func asciiLower(_ byte: UInt8) -> UInt8 {
        (byte >= 65 && byte <= 90) ? (byte &+ 32) : byte
    }

    private static func containsASCIICaseInsensitive(
        haystack: UnsafeBufferPointer<UInt8>,
        needle: [UInt8]
    ) -> Bool {
        let nCount = needle.count
        let hCount = haystack.count
        guard nCount > 0, hCount >= nCount else { return false }
        let first = needle[0]
        let limit = hCount - nCount
        var i = 0
        while i <= limit {
            if asciiLower(haystack[i]) == first {
                var j = 1
                while j < nCount && asciiLower(haystack[i &+ j]) == needle[j] {
                    j &+= 1
                }
                if j == nCount {
                    return true
                }
            }
            i &+= 1
        }
        return false
    }

    private static func matchRuleIndex(inUTF8 haystack: UnsafeBufferPointer<UInt8>, rules: [Rule]) -> Int? {
        let ruleCount = rules.count
        var rIdx = 0
        while rIdx < ruleCount {
            let keywords = rules[rIdx].keywordBytes
            let kwCount = keywords.count
            var kIdx = 0
            while kIdx < kwCount {
                if containsASCIICaseInsensitive(haystack: haystack, needle: keywords[kIdx]) {
                    return rIdx
                }
                kIdx &+= 1
            }
            rIdx &+= 1
        }
        return nil
    }

    private static func isGenericHelperBinary(bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        let len = bytes.count
        guard len > 0 else { return false }
        for target in genericHelperBinaryBytes where target.count == len {
            var i = 0
            var matched = true
            while i < len {
                if asciiLower(bytes[i]) != target[i] {
                    matched = false
                    break
                }
                i &+= 1
            }
            if matched { return true }
        }
        return false
    }

    private static func lastPathComponentRange(inUTF8 buf: UnsafeBufferPointer<UInt8>) -> (start: Int, count: Int) {
        var end = buf.count
        while end > 0 && buf[end &- 1] == 0x2F { // '/'
            end &-= 1
        }
        if end == 0 {
            return (0, buf.count > 0 ? 1 : 0)
        }
        var start = end
        while start > 0 && buf[start &- 1] != 0x2F {
            start &-= 1
        }
        return (start, end - start)
    }

    private static func extractAppBundleName(fromUTF8 buf: UnsafeBufferPointer<UInt8>) -> String? {
        let count = buf.count
        guard count > 4, let base = buf.baseAddress else { return nil }
        var segStart = 0
        var i = 0
        while i <= count {
            if i == count || buf[i] == 0x2F { // '/'
                let segLen = i - segStart
                if segLen > 4 &&
                    buf[i &- 4] == 0x2E && // '.'
                    buf[i &- 3] == 0x61 && // 'a'
                    buf[i &- 2] == 0x70 && // 'p'
                    buf[i &- 1] == 0x70 {  // 'p'
                    return String(
                        decoding: UnsafeBufferPointer(start: base + segStart, count: segLen - 4),
                        as: UTF8.self
                    )
                }
                segStart = i &+ 1
            }
            i &+= 1
        }
        return nil
    }

    /// Extracts the top-level `.app` bundle name from a process executable path (e.g.
    /// `/Applications/Cursor.app/Contents/Frameworks/Cursor Helper.app/...` -> `"Cursor"`,
    /// `/Applications/Google Chrome.app/...` -> `"Google Chrome"`).
    internal static func extractAppBundleName(from fullPath: String) -> String? {
        guard !fullPath.isEmpty else { return nil }
        if let result = fullPath.utf8.withContiguousStorageIfAvailable({ buf in
            extractAppBundleName(fromUTF8: buf)
        }) {
            return result
        }
        for component in fullPath.split(separator: "/") {
            if component.hasSuffix(".app"), component.count > 4 {
                return String(component.dropLast(4))
            }
        }
        return nil
    }
}
#endif
