#if os(macOS)
import Foundation
import Darwin
import SystemConfiguration
import CoreWLAN
import PawStatCore

public struct NetworkInterfaceDetail: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let displayName: String
    public let kind: String // "wifi" | "ethernet" | "vpn" | "bridge" | "other"
    public let isUp: Bool
    public let isRunning: Bool
    public let isPrimary: Bool
    public let ipv4: String?
    public let netmask: String?
    public let ipv6Global: String?
    public let ipv6LinkLocal: String?
    public let macAddress: String?
    public let mtu: Int?
    public let rxBytes: UInt64
    public let txBytes: UInt64
    public let linkSpeedMbps: Int?

    public init(
        name: String,
        displayName: String,
        kind: String,
        isUp: Bool,
        isRunning: Bool,
        isPrimary: Bool,
        ipv4: String? = nil,
        netmask: String? = nil,
        ipv6Global: String? = nil,
        ipv6LinkLocal: String? = nil,
        macAddress: String? = nil,
        mtu: Int? = nil,
        rxBytes: UInt64 = 0,
        txBytes: UInt64 = 0,
        linkSpeedMbps: Int? = nil
    ) {
        self.name = name
        self.displayName = displayName
        self.kind = kind
        self.isUp = isUp
        self.isRunning = isRunning
        self.isPrimary = isPrimary
        self.ipv4 = ipv4
        self.netmask = netmask
        self.ipv6Global = ipv6Global
        self.ipv6LinkLocal = ipv6LinkLocal
        self.macAddress = macAddress
        self.mtu = mtu
        self.rxBytes = rxBytes
        self.txBytes = txBytes
        self.linkSpeedMbps = linkSpeedMbps
    }
}

public struct WiFiRadioDetail: Equatable, Sendable {
    public let interfaceName: String
    public let ssid: String?
    public let bssid: String?
    public let band: String
    public let channelNumber: Int?
    public let channelWidthMHz: Int?
    public let rssiDbm: Int
    public let noiseDbm: Int
    public let txRateMbps: Double
    public let securityLabel: String

    public var snrDb: Int { rssiDbm - noiseDbm }

    public init(
        interfaceName: String,
        ssid: String?,
        bssid: String?,
        band: String,
        channelNumber: Int?,
        channelWidthMHz: Int?,
        rssiDbm: Int,
        noiseDbm: Int,
        txRateMbps: Double,
        securityLabel: String
    ) {
        self.interfaceName = interfaceName
        self.ssid = ssid
        self.bssid = bssid
        self.band = band
        self.channelNumber = channelNumber
        self.channelWidthMHz = channelWidthMHz
        self.rssiDbm = rssiDbm
        self.noiseDbm = noiseDbm
        self.txRateMbps = txRateMbps
        self.securityLabel = securityLabel
    }
}

public struct SystemProxyDetail: Equatable, Sendable {
    public let httpEnabled: Bool
    public let httpEndpoint: String?
    public let httpsEnabled: Bool
    public let httpsEndpoint: String?
    public let socksEnabled: Bool
    public let socksEndpoint: String?
    public let pacEnabled: Bool
    public let pacURL: String?

    public var hasAnyProxy: Bool {
        httpEnabled || httpsEnabled || socksEnabled || pacEnabled
    }

    public init(
        httpEnabled: Bool = false,
        httpEndpoint: String? = nil,
        httpsEnabled: Bool = false,
        httpsEndpoint: String? = nil,
        socksEnabled: Bool = false,
        socksEndpoint: String? = nil,
        pacEnabled: Bool = false,
        pacURL: String? = nil
    ) {
        self.httpEnabled = httpEnabled
        self.httpEndpoint = httpEndpoint
        self.httpsEnabled = httpsEnabled
        self.httpsEndpoint = httpsEndpoint
        self.socksEnabled = socksEnabled
        self.socksEndpoint = socksEndpoint
        self.pacEnabled = pacEnabled
        self.pacURL = pacURL
    }
}

public struct NetworkInspectionSnapshot: Equatable, Sendable {
    public let primaryInterface: String?
    public let routerIp: String?
    public let dnsServers: [String]
    public let searchDomains: [String]
    public let proxies: SystemProxyDetail
    public let wifi: WiFiRadioDetail?
    public let interfaces: [NetworkInterfaceDetail]

    public init(
        primaryInterface: String? = nil,
        routerIp: String? = nil,
        dnsServers: [String] = [],
        searchDomains: [String] = [],
        proxies: SystemProxyDetail = SystemProxyDetail(),
        wifi: WiFiRadioDetail? = nil,
        interfaces: [NetworkInterfaceDetail] = []
    ) {
        self.primaryInterface = primaryInterface
        self.routerIp = routerIp
        self.dnsServers = dnsServers
        self.searchDomains = searchDomains
        self.proxies = proxies
        self.wifi = wifi
        self.interfaces = interfaces
    }
}

/// On-demand, zero-root macOS Network Inspector using BSD `getifaddrs`,
/// `SystemConfiguration` (`SCDynamicStore`), and `CoreWLAN`.
/// Invoked strictly when the user opens the Level-3 Network Inspector (0% idle background overhead).
public enum NetworkDetailInspector {
    public static func capture() -> NetworkInspectionSnapshot {
        let store = SCDynamicStoreCreate(nil, "PawStatNetworkInspector" as CFString, nil, nil)

        var primaryIf: String?
        var routerIp: String?
        if let store,
           let globalIPv4 = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any] {
            primaryIf = globalIPv4["PrimaryInterface"] as? String
            routerIp = globalIPv4["Router"] as? String
        }

        let dnsDict = store.flatMap {
            SCDynamicStoreCopyValue($0, "State:/Network/Global/DNS" as CFString) as? [String: Any]
        } ?? [:]
        let (dnsServers, searchDomains) = parseDNSDictionary(dnsDict)

        let proxyDict = (SCDynamicStoreCopyProxies(store) as? [String: Any]) ?? [:]
        let proxies = parseProxyDictionary(proxyDict)

        let wifi = captureWiFiRadio()
        let scDisplayMap = loadSCInterfaceDisplayNames()
        let interfaces = captureInterfaces(primaryIf: primaryIf, scDisplayMap: scDisplayMap, wifi: wifi)

        return NetworkInspectionSnapshot(
            primaryInterface: primaryIf ?? interfaces.first?.name,
            routerIp: routerIp,
            dnsServers: dnsServers,
            searchDomains: searchDomains,
            proxies: proxies,
            wifi: wifi,
            interfaces: interfaces
        )
    }

    internal static func parseDNSDictionary(_ dict: [String: Any]) -> (servers: [String], domains: [String]) {
        let servers = (dict["ServerAddresses"] as? [String]) ?? []
        let domains = (dict["SearchDomains"] as? [String]) ?? []
        return (servers, domains)
    }

    internal static func parseProxyDictionary(_ dict: [String: Any]) -> SystemProxyDetail {
        func intFlag(_ key: String) -> Bool {
            if let num = dict[key] as? NSNumber { return num.intValue != 0 }
            if let i = dict[key] as? Int { return i != 0 }
            return false
        }
        func endpoint(_ hostKey: String, _ portKey: String) -> String? {
            guard let host = dict[hostKey] as? String, !host.isEmpty else { return nil }
            if let port = (dict[portKey] as? NSNumber)?.intValue, port > 0 {
                return "\(host):\(port)"
            }
            return host
        }
        let httpOn = intFlag("HTTPEnable")
        let httpsOn = intFlag("HTTPSEnable")
        let socksOn = intFlag("SOCKSEnable")
        let pacOn = intFlag("ProxyAutoConfigEnable")
        let pacURL = dict["ProxyAutoConfigURLString"] as? String

        return SystemProxyDetail(
            httpEnabled: httpOn,
            httpEndpoint: httpOn ? endpoint("HTTPProxy", "HTTPPort") : nil,
            httpsEnabled: httpsOn,
            httpsEndpoint: httpsOn ? endpoint("HTTPSProxy", "HTTPSPort") : nil,
            socksEnabled: socksOn,
            socksEndpoint: socksOn ? endpoint("SOCKSProxy", "SOCKSPort") : nil,
            pacEnabled: pacOn,
            pacURL: pacOn ? pacURL : nil
        )
    }

    internal static func formatMACAddress(_ bytes: [UInt8]) -> String? {
        guard bytes.count == 6 else { return nil }
        if bytes.allSatisfy({ $0 == 0 }) { return nil }
        return bytes.map { String(format: "%02x", $0) }.joined(separator: ":")
    }

    private static func loadSCInterfaceDisplayNames() -> [String: (display: String, kind: String)] {
        var result: [String: (String, String)] = [:]
        guard let list = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return result }
        for iface in list {
            guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String? else { continue }
            let localized = (SCNetworkInterfaceGetLocalizedDisplayName(iface) as String?) ?? bsd
            let typeStr = (SCNetworkInterfaceGetInterfaceType(iface) as String?) ?? ""
            let kind: String
            if typeStr == (kSCNetworkInterfaceTypeIEEE80211 as String) {
                kind = "wifi"
            } else if typeStr == (kSCNetworkInterfaceTypeEthernet as String) {
                kind = "ethernet"
            } else if typeStr == "Bridge" || bsd.hasPrefix("bridge") {
                kind = "bridge"
            } else {
                kind = "other"
            }
            result[bsd] = (localized, kind)
        }
        return result
    }

    private static func captureWiFiRadio() -> WiFiRadioDetail? {
        guard let iface = CWWiFiClient.shared().interface(),
              let ifName = iface.interfaceName else {
            return nil
        }
        let rssi = iface.rssiValue()
        let noise = iface.noiseMeasurement()
        let txRate = iface.transmitRate()
        let channel = iface.wlanChannel()
        // If Wi-Fi is completely off or unassociated, rssi == 0 && txRate == 0 && channel == nil
        guard channel != nil || rssi != 0 || txRate > 0 else { return nil }

        let band: String
        let widthMHz: Int?
        let chNum: Int?
        if let ch = channel {
            chNum = ch.channelNumber
            switch ch.channelBand {
            case .band2GHz: band = "2.4 GHz"
            case .band5GHz: band = "5 GHz"
            case .band6GHz: band = "6 GHz"
            default: band = "Wi-Fi"
            }
            switch ch.channelWidth {
            case .width20MHz: widthMHz = 20
            case .width40MHz: widthMHz = 40
            case .width80MHz: widthMHz = 80
            case .width160MHz: widthMHz = 160
            default: widthMHz = nil
            }
        } else {
            band = "Wi-Fi"
            widthMHz = nil
            chNum = nil
        }

        let secLabel: String
        switch iface.security() {
        case .wpa3Personal, .wpa3Transition: secLabel = "WPA3"
        case .wpa3Enterprise: secLabel = "WPA3-Ent"
        case .wpa2Personal: secLabel = "WPA2"
        case .wpa2Enterprise: secLabel = "WPA2-Ent"
        case .wpaPersonal, .wpaPersonalMixed: secLabel = "WPA/WPA2"
        case .none: secLabel = L("开放", "Open")
        default: secLabel = "Protected"
        }

        return WiFiRadioDetail(
            interfaceName: ifName,
            ssid: iface.ssid(),
            bssid: iface.bssid(),
            band: band,
            channelNumber: chNum,
            channelWidthMHz: widthMHz,
            rssiDbm: rssi,
            noiseDbm: noise,
            txRateMbps: txRate,
            securityLabel: secLabel
        )
    }

    private struct MutableIfAcc {
        var name: String
        var isUp: Bool = false
        var isRunning: Bool = false
        var ipv4: String?
        var netmask: String?
        var ipv6Global: String?
        var ipv6LinkLocal: String?
        var macAddress: String?
        var mtu: Int?
        var rxBytes: UInt64 = 0
        var txBytes: UInt64 = 0
        var linkSpeedMbps: Int?
    }

    private static func captureInterfaces(
        primaryIf: String?,
        scDisplayMap: [String: (display: String, kind: String)],
        wifi: WiFiRadioDetail?
    ) -> [NetworkInterfaceDetail] {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return [] }
        defer { freeifaddrs(addrs) }

        var byName: [String: MutableIfAcc] = [:]
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let ifa = current.pointee
            let name = String(cString: ifa.ifa_name)
            let flags = Int32(ifa.ifa_flags)
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0

            if !isLoopback && isRelevantInterface(name) {
                var acc = byName[name] ?? MutableIfAcc(name: name)
                acc.isUp = acc.isUp || isUp
                acc.isRunning = acc.isRunning || isRunning

                if let addr = ifa.ifa_addr {
                    let family = addr.pointee.sa_family
                    if family == UInt8(AF_INET) {
                        if let ip = numericAddress(addr) {
                            acc.ipv4 = ip
                        }
                        if let maskPtr = ifa.ifa_netmask, let mask = numericAddress(maskPtr) {
                            acc.netmask = mask
                        }
                    } else if family == UInt8(AF_INET6) {
                        if let rawIPv6 = numericAddress(addr) {
                            let clean = rawIPv6.split(separator: "%").first.map(String.init) ?? rawIPv6
                            if clean.lowercased().hasPrefix("fe80:") {
                                if acc.ipv6LinkLocal == nil { acc.ipv6LinkLocal = clean }
                            } else {
                                if acc.ipv6Global == nil { acc.ipv6Global = clean }
                            }
                        }
                    } else if family == UInt8(AF_LINK) {
                        if let mac = extractMACAddress(from: addr) {
                            acc.macAddress = mac
                        }
                        if let dataPtr = ifa.ifa_data {
                            let data = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                            if data.ifi_mtu > 0 { acc.mtu = Int(data.ifi_mtu) }
                            acc.rxBytes = UInt64(data.ifi_ibytes)
                            acc.txBytes = UInt64(data.ifi_obytes)
                            if data.ifi_baudrate > 0 {
                                let mbps = Int(data.ifi_baudrate / 1_000_000)
                                if mbps > 0 { acc.linkSpeedMbps = mbps }
                            }
                        }
                    }
                }
                byName[name] = acc
            }
            ptr = ifa.ifa_next
        }

        // Keep interfaces that either have an IPv4/IPv6 global address, are the primary interface,
        // or are active physical en* interfaces with traffic/link.
        var list: [NetworkInterfaceDetail] = []
        for acc in byName.values {
            let isPrimary = (acc.name == primaryIf)
            let hasUsefulIP = (acc.ipv4 != nil || acc.ipv6Global != nil)
            let isActivePhysical = acc.name.hasPrefix("en") && acc.isUp && acc.isRunning && (hasUsefulIP || acc.rxBytes > 0)
            guard isPrimary || hasUsefulIP || isActivePhysical else { continue }

            let scInfo = scDisplayMap[acc.name]
            let isWiFi = (wifi?.interfaceName == acc.name) || (scInfo?.kind == "wifi")
            let kind: String
            let displayName: String
            if isWiFi {
                kind = "wifi"
                displayName = scInfo?.display ?? "Wi-Fi"
            } else if acc.name.hasPrefix("utun") || acc.name.hasPrefix("ppp") || acc.name.hasPrefix("ipsec") {
                kind = "vpn"
                if let ip = acc.ipv4, isTailscaleIP(ip) {
                    displayName = "Tailscale"
                } else {
                    displayName = "VPN / Tunnel"
                }
            } else if let scInfo {
                kind = scInfo.kind
                displayName = scInfo.display
            } else if acc.name.hasPrefix("bridge") {
                kind = "bridge"
                displayName = "Bridge"
            } else {
                kind = "ethernet"
                displayName = acc.name.uppercased()
            }

            let speedMbps: Int? = {
                if isWiFi, let tx = wifi?.txRateMbps, tx > 0 {
                    return Int(round(tx))
                }
                return acc.linkSpeedMbps
            }()

            list.append(NetworkInterfaceDetail(
                name: acc.name,
                displayName: displayName,
                kind: kind,
                isUp: acc.isUp,
                isRunning: acc.isRunning,
                isPrimary: isPrimary,
                ipv4: acc.ipv4,
                netmask: acc.netmask,
                ipv6Global: acc.ipv6Global,
                ipv6LinkLocal: acc.ipv6LinkLocal,
                macAddress: acc.macAddress,
                mtu: acc.mtu,
                rxBytes: acc.rxBytes,
                txBytes: acc.txBytes,
                linkSpeedMbps: speedMbps
            ))
        }

        return list.sorted { lhs, rhs in
            if lhs.isPrimary != rhs.isPrimary { return lhs.isPrimary }
            let lhsHasV4 = lhs.ipv4 != nil
            let rhsHasV4 = rhs.ipv4 != nil
            if lhsHasV4 != rhsHasV4 { return lhsHasV4 }
            if lhs.name.hasPrefix("en") != rhs.name.hasPrefix("en") { return lhs.name.hasPrefix("en") }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func isRelevantInterface(_ name: String) -> Bool {
        if name.hasPrefix("en") || name.hasPrefix("utun") || name.hasPrefix("bridge") || name.hasPrefix("ppp") || name.hasPrefix("ipsec") {
            return true
        }
        return false
    }

    private static func isTailscaleIP(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 100 && parts[1] >= 64 && parts[1] <= 127
    }

    private static func numericAddress(_ addr: UnsafePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let res = getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
        guard res == 0 else { return nil }
        let nul = host.firstIndex(of: 0) ?? host.endIndex
        return String(decoding: host[..<nul].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func extractMACAddress(from addr: UnsafePointer<sockaddr>) -> String? {
        return addr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { sdlPtr in
            let sdl = sdlPtr.pointee
            let nlen = Int(sdl.sdl_nlen)
            let alen = Int(sdl.sdl_alen)
            guard alen == 6 else { return nil }
            return withUnsafePointer(to: sdlPtr.pointee.sdl_data) { dataPtr in
                let raw = UnsafeRawPointer(dataPtr).assumingMemoryBound(to: UInt8.self)
                var bytes: [UInt8] = []
                bytes.reserveCapacity(6)
                for i in 0..<6 {
                    bytes.append(raw[nlen + i])
                }
                return formatMACAddress(bytes)
            }
        }
    }
}
#endif
