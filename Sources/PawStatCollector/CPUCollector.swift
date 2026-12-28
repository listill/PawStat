#if os(macOS)
import Foundation
import Darwin
import PawStatCore

/// Zero-root CPU collector using Mach `host_processor_info` with Apple Silicon P-Core / E-Core split.
public final class CPUCollector: @unchecked Sendable {
    private struct CoreTicks {
        let user: UInt64
        let system: UInt64
        let idle: UInt64
        let nice: UInt64
        var total: UInt64 { user + system + idle + nice }
    }

    private var previousTicks: [CoreTicks] = []
    private let pCoreCount: Int
    private let eCoreCount: Int

    public init() {
        let p = Self.sysctlInt("hw.perflevel0.logicalcpu") ?? 0
        let e = Self.sysctlInt("hw.perflevel1.logicalcpu") ?? 0
        self.pCoreCount = p
        self.eCoreCount = e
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
            return CPUMetrics(totalPercent: 0, pCorePercent: 0, eCorePercent: 0, userPercent: 0, systemPercent: 0)
        }

        var sumUser: UInt64 = 0
        var sumSys: UInt64 = 0
        var sumTotal: UInt64 = 0

        var pActive: UInt64 = 0
        var pTotal: UInt64 = 0
        var eActive: UInt64 = 0
        var eTotal: UInt64 = 0
        var perCore: [Double] = []
        perCore.reserveCapacity(count)

        let hasSplit = eCoreCount > 0 && pCoreCount > 0 && (eCoreCount + pCoreCount) == count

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

            if hasSplit {
                if i < eCoreCount {
                    eActive += active
                    eTotal += dt
                } else {
                    pActive += active
                    pTotal += dt
                }
            }
        }

        previousTicks = current

        let userPct = sumTotal > 0 ? (Double(sumUser) / Double(sumTotal)) * 100.0 : 0
        let sysPct = sumTotal > 0 ? (Double(sumSys) / Double(sumTotal)) * 100.0 : 0
        let totalPct = min(100.0, userPct + sysPct)
        let idlePct = max(0.0, 100.0 - totalPct)
        let pPct = hasSplit && pTotal > 0 ? (Double(pActive) / Double(pTotal)) * 100.0 : totalPct
        let ePct = hasSplit && eTotal > 0 ? (Double(eActive) / Double(eTotal)) * 100.0 : totalPct

        var loads = [Double](repeating: 0, count: 3)
        _ = getloadavg(&loads, 3)

        return CPUMetrics(
            totalPercent: (totalPct * 10).rounded() / 10,
            pCorePercent: (pPct * 10).rounded() / 10,
            eCorePercent: (ePct * 10).rounded() / 10,
            userPercent: (userPct * 10).rounded() / 10,
            systemPercent: (sysPct * 10).rounded() / 10,
            idlePercent: (idlePct * 10).rounded() / 10,
            perCorePercent: perCore,
            loadAverage1m: (loads[0] * 100).rounded() / 100,
            loadAverage5m: (loads[1] * 100).rounded() / 100,
            loadAverage15m: (loads[2] * 100).rounded() / 100
        )
    }

    public static func chipBrandName() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Apple Silicon" }
        var buf = [UInt8](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        let nulIdx = buf.firstIndex(of: 0) ?? buf.endIndex
        return String(decoding: buf[..<nulIdx], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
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
}
#endif
