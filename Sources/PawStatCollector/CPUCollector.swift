#if os(macOS)
import Foundation
import Darwin
import IOKit
import PawStatCore

/// Zero-root CPU collector using Mach `host_processor_info` with full Apple Silicon
/// Super (S-Core) / Performance (P-Core) / Efficiency (E-Core) topology resolution
/// via `IODeviceTree:/cpus` + `sysctl hw.perflevel*`.
public final class CPUCollector: @unchecked Sendable {
    public struct PerfLevelInfo: Equatable, Sendable {
        public let name: String
        public let logicalCount: Int

        public init(name: String, logicalCount: Int) {
            self.name = name
            self.logicalCount = logicalCount
        }
    }

    private struct CoreTicks {
        let user: UInt64
        let system: UInt64
        let idle: UInt64
        let nice: UInt64
        var total: UInt64 { user + system + idle + nice }
    }

    private var previousTicks: [CoreTicks] = []
    private let resolvedCoreTiers: [CPUCoreTier]
    private let perfLevels: [PerfLevelInfo]
    private let deviceTreeClusters: [Int: String]

    public init() {
        let perfLevels = Self.readPerfLevels()
        let deviceTreeClusters = Self.readDeviceTreeClusterTypes()
        let logicalTotal = Self.sysctlInt("hw.logicalcpu") ?? perfLevels.reduce(0) { $0 + $1.logicalCount }
        self.perfLevels = perfLevels
        self.deviceTreeClusters = deviceTreeClusters
        self.resolvedCoreTiers = Self.resolveCoreTiers(
            deviceTreeClusters: deviceTreeClusters,
            perfLevels: perfLevels,
            totalCores: logicalTotal
        )
        _ = sample() // Prime baseline delta
    }

    public func sample() -> CPUMetrics {
        var numCPUs: natural_t = 0
        var cpuInfoPtr: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let kr = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfoPtr,
            &numCPUInfo
        )
        guard kr == KERN_SUCCESS, let info = cpuInfoPtr else {
            return CPUMetrics(totalPercent: 0, pCorePercent: 0, eCorePercent: 0, userPercent: 0, systemPercent: 0)
        }
        defer {
            let size = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let count = Int(numCPUs)
        let tiers: [CPUCoreTier] = resolvedCoreTiers.count == count
            ? resolvedCoreTiers
            : Self.resolveCoreTiers(deviceTreeClusters: deviceTreeClusters, perfLevels: perfLevels, totalCores: count)

        var current: [CoreTicks] = []
        current.reserveCapacity(count)

        for i in 0..<count {
            let base = i * Int(CPU_STATE_MAX)
            let user = UInt64(info[base + Int(CPU_STATE_USER)])
            let sys = UInt64(info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt64(info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt64(info[base + Int(CPU_STATE_NICE)])
            current.append(CoreTicks(user: user, system: sys, idle: idle, nice: nice))
        }

        guard previousTicks.count == count else {
            previousTicks = current
            return CPUMetrics(
                totalPercent: 0,
                sCorePercent: tiers.contains(.superCore) ? 0 : nil,
                pCorePercent: 0,
                eCorePercent: 0,
                userPercent: 0,
                systemPercent: 0,
                perCoreTiers: tiers
            )
        }

        var sumUser: UInt64 = 0
        var sumSys: UInt64 = 0
        var sumTotal: UInt64 = 0

        var sActive: UInt64 = 0
        var sTotal: UInt64 = 0
        var pActive: UInt64 = 0
        var pTotal: UInt64 = 0
        var eActive: UInt64 = 0
        var eTotal: UInt64 = 0
        var perCore: [Double] = []
        perCore.reserveCapacity(count)

        for i in 0..<count {
            let du = current[i].user &- previousTicks[i].user
            let ds = current[i].system &- previousTicks[i].system
            let dn = current[i].nice &- previousTicks[i].nice
            let dt = current[i].total &- previousTicks[i].total
            let active = du + ds + dn

            let corePct = dt > 0 ? min(100.0, (Double(active) / Double(dt)) * 100.0) : 0
            perCore.append((corePct * 10).rounded() / 10)

            sumUser += du + dn
            sumSys += ds
            sumTotal += dt

            switch tiers[i] {
            case .superCore:
                sActive += active
                sTotal += dt
            case .performance:
                pActive += active
                pTotal += dt
            case .efficiency:
                eActive += active
                eTotal += dt
            }
        }

        previousTicks = current

        let userPct = sumTotal > 0 ? (Double(sumUser) / Double(sumTotal)) * 100.0 : 0
        let sysPct = sumTotal > 0 ? (Double(sumSys) / Double(sumTotal)) * 100.0 : 0
        let totalPct = min(100.0, userPct + sysPct)
        let idlePct = max(0.0, 100.0 - totalPct)
        let hasS = tiers.contains(.superCore)
        let sPct: Double? = hasS ? (sTotal > 0 ? (Double(sActive) / Double(sTotal)) * 100.0 : 0) : nil
        let pPct = pTotal > 0 ? (Double(pActive) / Double(pTotal)) * 100.0 : (sPct ?? totalPct)
        let ePct = eTotal > 0 ? (Double(eActive) / Double(eTotal)) * 100.0 : (pTotal > 0 ? pPct : totalPct)

        var loads = [Double](repeating: 0, count: 3)
        _ = getloadavg(&loads, 3)

        return CPUMetrics(
            totalPercent: (totalPct * 10).rounded() / 10,
            sCorePercent: sPct.map { ($0 * 10).rounded() / 10 },
            pCorePercent: (pPct * 10).rounded() / 10,
            eCorePercent: (ePct * 10).rounded() / 10,
            userPercent: (userPct * 10).rounded() / 10,
            systemPercent: (sysPct * 10).rounded() / 10,
            idlePercent: (idlePct * 10).rounded() / 10,
            perCorePercent: perCore,
            perCoreTiers: tiers,
            loadAverage1m: (loads[0] * 100).rounded() / 100,
            loadAverage5m: (loads[1] * 100).rounded() / 100,
            loadAverage15m: (loads[2] * 100).rounded() / 100
        )
    }

    // MARK: - Apple Silicon Multi-Tier Topology Resolution (S / P / E)

    /// Maps a `sysctl hw.perflevel{i}.name` string to a canonical `CPUCoreTier`.
    public static func tier(forPerfLevelName name: String, levelIndex: Int, totalLevels: Int) -> CPUCoreTier {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.contains("super") { return .superCore }
        if lower.contains("efficien") { return .efficiency }
        if lower.contains("perform") || lower.contains("mid") { return .performance }
        if totalLevels >= 3 {
            if levelIndex == 0 { return .superCore }
            if levelIndex == totalLevels - 1 { return .efficiency }
            return .performance
        }
        return levelIndex == 0 ? .performance : .efficiency
    }

    /// Relative speed rank for raw `IODeviceTree` `cluster-type` codes (`S` > `P` > `M` > `E`).
    private static func clusterRank(for rawCode: String) -> Int {
        switch rawCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "S": return 4
        case "P": return 3
        case "M": return 2
        case "E": return 1
        default: return 0
        }
    }

    private static func fallbackTier(forClusterCode rawCode: String) -> CPUCoreTier {
        switch rawCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "S": return .superCore
        case "E": return .efficiency
        default: return .performance
        }
    }

    /// Resolves the exact `CPUCoreTier` for every logical CPU index `0..<totalCores`.
    /// Combines per-CPU `IODeviceTree:/cpus` `cluster-type` topology (exact core index ordering)
    /// with `sysctl hw.perflevel*` names (`Super`, `Performance`, `Efficiency`) so M1–M4 (E+P),
    /// M5 Pro/Max (S+P), and M6 (S+P / S+P+E) all classify every core accurately regardless of
    /// whether DeviceTree tags mid/super clusters as `S`/`P`/`M`.
    public static func resolveCoreTiers(
        deviceTreeClusters: [Int: String],
        perfLevels: [PerfLevelInfo],
        totalCores: Int
    ) -> [CPUCoreTier] {
        guard totalCores > 0 else { return [] }

        let validPerfLevels = perfLevels.filter { $0.logicalCount > 0 }
        let perfTiers: [(tier: CPUCoreTier, count: Int)] = validPerfLevels.enumerated().map { idx, lvl in
            (tier(forPerfLevelName: lvl.name, levelIndex: idx, totalLevels: validPerfLevels.count), lvl.logicalCount)
        }

        // 1. Prefer IODeviceTree per-core cluster map when all logical indices 0..<totalCores are present.
        if (0..<totalCores).allSatisfy({ deviceTreeClusters[$0] != nil }) {
            let codes = (0..<totalCores).map { deviceTreeClusters[$0]!.uppercased() }
            var countsByCode: [String: Int] = [:]
            for code in codes { countsByCode[code, default: 0] += 1 }
            // Order distinct cluster codes fastest -> slowest (matching perflevel0 -> perflevelN).
            let rankedCodes = countsByCode.keys.sorted { lhs, rhs in
                let rl = clusterRank(for: lhs)
                let rr = clusterRank(for: rhs)
                return rl != rr ? rl > rr : lhs < rhs
            }

            if rankedCodes.count == perfTiers.count,
               zip(rankedCodes, perfTiers).allSatisfy({ countsByCode[$0] == $1.count }) {
                var codeToTier: [String: CPUCoreTier] = [:]
                for (code, perf) in zip(rankedCodes, perfTiers) {
                    codeToTier[code] = perf.tier
                }
                return codes.map { codeToTier[$0] ?? fallbackTier(forClusterCode: $0) }
            }

            return codes.map { fallbackTier(forClusterCode: $0) }
        }

        // 2. Fallback to sysctl hw.perflevel* counts when IODeviceTree is unavailable (e.g. restricted sandbox/VM).
        let perfSum = perfTiers.reduce(0) { $0 + $1.count }
        if !perfTiers.isEmpty && perfSum == totalCores {
            // On Apple Silicon, XNU enumerates lower-power clusters first (E -> P -> S).
            var result: [CPUCoreTier] = []
            result.reserveCapacity(totalCores)
            for item in perfTiers.reversed() {
                result.append(contentsOf: repeatElement(item.tier, count: item.count))
            }
            return result
        }

        return Array(repeating: .performance, count: totalCores)
    }

    private static func readPerfLevels() -> [PerfLevelInfo] {
        let levelCount = max(0, sysctlInt("hw.nperflevels") ?? 0)
        guard levelCount > 0 else {
            var legacy: [PerfLevelInfo] = []
            if let p = sysctlInt("hw.perflevel0.logicalcpu"), p > 0 {
                legacy.append(PerfLevelInfo(name: sysctlString("hw.perflevel0.name") ?? "Performance", logicalCount: p))
            }
            if let e = sysctlInt("hw.perflevel1.logicalcpu"), e > 0 {
                legacy.append(PerfLevelInfo(name: sysctlString("hw.perflevel1.name") ?? "Efficiency", logicalCount: e))
            }
            return legacy
        }
        var levels: [PerfLevelInfo] = []
        levels.reserveCapacity(levelCount)
        for idx in 0..<levelCount {
            let count = sysctlInt("hw.perflevel\(idx).logicalcpu") ?? 0
            let name = sysctlString("hw.perflevel\(idx).name") ?? ""
            if count > 0 {
                levels.append(PerfLevelInfo(name: name, logicalCount: count))
            }
        }
        return levels
    }

    private static func readDeviceTreeClusterTypes() -> [Int: String] {
        let cpusEntry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpusEntry != 0 else { return [:] }
        defer { IOObjectRelease(cpusEntry) }

        var iter: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpusEntry, kIODeviceTreePlane, &iter) == KERN_SUCCESS else {
            return [:]
        }
        defer { IOObjectRelease(iter) }

        var result: [Int: String] = [:]
        var fallbackIndex = 0
        var child = IOIteratorNext(iter)
        while child != 0 {
            defer {
                IOObjectRelease(child)
                child = IOIteratorNext(iter)
            }
            guard let clusterCode = readDeviceTreeStringProperty(entry: child, key: "cluster-type"),
                  !clusterCode.isEmpty else {
                continue
            }
            let cpuIndex = readDeviceTreeIntProperty(entry: child, key: "logical-cpu-id")
                ?? readDeviceTreeIntProperty(entry: child, key: "cpu-id")
                ?? fallbackIndex
            result[cpuIndex] = clusterCode
            fallbackIndex += 1
        }
        return result
    }

    private static func readDeviceTreeStringProperty(entry: io_registry_entry_t, key: String) -> String? {
        guard let cfVal = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        if let str = cfVal as? String {
            return str.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.controlCharacters))
        }
        if let data = cfVal as? Data {
            let trimmed = data.prefix(while: { $0 != 0 })
            return String(decoding: trimmed, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private static func readDeviceTreeIntProperty(entry: io_registry_entry_t, key: String) -> Int? {
        guard let cfVal = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        if let num = cfVal as? NSNumber {
            return num.intValue
        }
        if let data = cfVal as? Data, data.count >= 4 {
            let val = data.withUnsafeBytes { ptr in
                ptr.load(as: UInt32.self)
            }
            return Int(UInt32(littleEndian: val))
        }
        return nil
    }

    public static func chipBrandName() -> String {
        sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
    }

    public static func hostUptimeSeconds() -> Int64 {
        var boottime = timeval()
        var size = MemoryLayout<timeval>.stride
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &boottime, &size, nil, 0) == 0 else { return 0 }
        let now = Date().timeIntervalSince1970
        return max(0, Int64(now) - Int64(boottime.tv_sec))
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.stride
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        let nulIdx = buf.firstIndex(of: 0) ?? buf.endIndex
        let str = String(decoding: buf[..<nulIdx], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return str.isEmpty ? nil : str
    }
}
#endif
