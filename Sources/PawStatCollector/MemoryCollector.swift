#if os(macOS)
import Foundation
import Darwin
import PawStatCore

/// Zero-root Unified Memory collector using Mach `host_statistics64` and `vm.swapusage`.
public struct MemoryCollector: Sendable {
    public init() {}

    public func sample() -> MemoryMetrics {
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let ps = UInt64(pageSize > 0 ? pageSize : 16384)

        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)

        let kr = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard kr == KERN_SUCCESS else {
            return MemoryMetrics(
                totalBytes: totalBytes,
                usedBytes: 0,
                activeBytes: 0,
                wiredBytes: 0,
                compressedBytes: 0,
                swapUsedBytes: 0,
                pressure: .normal
            )
        }

        // macOS Activity Monitor exact unified memory breakdown:
        // App Memory = (internal_page_count - purgeable_count) * pageSize
        // Used Memory = App Memory + Wired + Compressed
        let internalPages = UInt64(vmStats.internal_page_count)
        let purgeablePages = UInt64(vmStats.purgeable_count)
        let appBytes = (internalPages > purgeablePages ? (internalPages - purgeablePages) : internalPages) * ps
        let activeBytes = appBytes
        let wiredBytes = UInt64(vmStats.wire_count) * ps
        let compressedBytes = UInt64(vmStats.compressor_page_count) * ps
        let usedBytes = min(totalBytes, activeBytes + wiredBytes + compressedBytes)

        let swapUsed = Self.readSwapUsedBytes()
        let pressure = Self.readPressureLevel(usedBytes: usedBytes, totalBytes: totalBytes)

        return MemoryMetrics(
            totalBytes: totalBytes,
            usedBytes: usedBytes,
            activeBytes: activeBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            swapUsedBytes: swapUsed,
            pageIns: UInt64(vmStats.pageins),
            pageOuts: UInt64(vmStats.pageouts),
            pressure: pressure
        )
    }

    private static func readSwapUsedBytes() -> UInt64 {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return 0 }
        return swap.xsu_used
    }

    private static func readPressureLevel(usedBytes: UInt64, totalBytes: UInt64) -> MemoryPressureLevel {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.stride
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            if level >= 4 { return .critical }
            if level >= 2 { return .warn }
        }
        let ratio = totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
        if ratio >= 0.90 { return .critical }
        if ratio >= 0.78 { return .warn }
        return .normal
    }
}
#endif
