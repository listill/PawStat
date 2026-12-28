#if os(macOS)
import Foundation
import Darwin
import PawStatCore

/// Zero-root Network throughput & IP (LAN + Tailscale) collector via BSD `getifaddrs`.
public final class NetworkCollector: @unchecked Sendable {
    private var prevRx: UInt64 = 0
    private var prevTx: UInt64 = 0
    private var sessionStartRx: UInt64 = 0
    private var sessionStartTx: UInt64 = 0
    private var prevTimestamp: TimeInterval = 0

    public init() {
        _ = sample()
    }

    public func sample() -> NetworkMetrics {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else {
            return NetworkMetrics(rxBytesPerSec: 0, txBytesPerSec: 0, lanIp: "127.0.0.1", tailscaleIp: nil)
        }
        defer { freeifaddrs(addrs) }

        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0
        var activeIf = "en0"
        var lanIp = "127.0.0.1"
        var tailscaleIp: String?

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let ifa = current.pointee
            let name = String(cString: ifa.ifa_name)
            let flags = Int32(ifa.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && !isLoopback, let addr = ifa.ifa_addr {
                let family = addr.pointee.sa_family

                if family == UInt8(AF_LINK), name.hasPrefix("en"), let dataPtr = ifa.ifa_data {
                    let netData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                    totalRx &+= UInt64(netData.ifi_ibytes)
                    totalTx &+= UInt64(netData.ifi_obytes)
                } else if family == UInt8(AF_INET) {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let nulIdx = hostname.firstIndex(of: 0) ?? hostname.endIndex
                        let ip = String(decoding: hostname[..<nulIdx].map { UInt8(bitPattern: $0) }, as: UTF8.self)
                        if name.hasPrefix("en"), lanIp == "127.0.0.1" {
                            lanIp = ip
                            activeIf = name
                        } else if name.hasPrefix("utun"), Self.isTailscaleCGNAT(ip) {
                            tailscaleIp = ip
                        }
                    }
                }
            }
            ptr = ifa.ifa_next
        }

        let now = Date().timeIntervalSince1970
        defer {
            prevRx = totalRx
            prevTx = totalTx
            prevTimestamp = now
        }

        guard prevTimestamp > 0 else {
            sessionStartRx = totalRx
            sessionStartTx = totalTx
            return NetworkMetrics(rxBytesPerSec: 0, txBytesPerSec: 0, totalRxBytes: 0, totalTxBytes: 0, activeInterface: activeIf, lanIp: lanIp, tailscaleIp: tailscaleIp)
        }

        let dt = max(0.1, now - prevTimestamp)
        let rxDelta = totalRx >= prevRx ? (totalRx - prevRx) : 0
        let txDelta = totalTx >= prevTx ? (totalTx - prevTx) : 0
        let cumRx = totalRx >= sessionStartRx ? (totalRx - sessionStartRx) : 0
        let cumTx = totalTx >= sessionStartTx ? (totalTx - sessionStartTx) : 0

        return NetworkMetrics(
            rxBytesPerSec: UInt64(Double(rxDelta) / dt),
            txBytesPerSec: UInt64(Double(txDelta) / dt),
            totalRxBytes: cumRx,
            totalTxBytes: cumTx,
            activeInterface: activeIf,
            lanIp: lanIp,
            tailscaleIp: tailscaleIp
        )
    }

    /// Tailscale uses Carrier-Grade NAT 100.64.0.0/10 (100.64.x.x - 100.127.x.x).
    private static func isTailscaleCGNAT(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 100 && parts[1] >= 64 && parts[1] <= 127
    }
}
#endif
