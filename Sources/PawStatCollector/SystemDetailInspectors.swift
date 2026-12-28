#if os(macOS)
import Foundation
import AppKit
import Darwin
import IOKit
import PawStatCore

// MARK: - 1. On-Demand Disk & Volume Inspector (Zero-Root BSD statfs + URLResourceValues + IOKit)

public struct DiskDetailSnapshot: Equatable, Sendable {
    public let name: String
    public let mountPoint: String
    public let deviceNode: String
    public let fileSystem: String
    public let isExternal: Bool
    public let isReadOnly: Bool
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let freeBytes: UInt64
    public let purgeableBytes: UInt64
    public let busProtocol: String?
    public let mediaModel: String?
    public let smartStatus: String?
    public let isSolidState: Bool?
    public let lifetimeReadBytes: UInt64
    public let lifetimeWriteBytes: UInt64
    public let canEject: Bool

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100.0, max(0.0, Double(usedBytes) / Double(totalBytes) * 100.0))
    }

    public init(
        name: String,
        mountPoint: String,
        deviceNode: String,
        fileSystem: String,
        isExternal: Bool,
        isReadOnly: Bool,
        totalBytes: UInt64,
        usedBytes: UInt64,
        freeBytes: UInt64,
        purgeableBytes: UInt64,
        busProtocol: String?,
        mediaModel: String?,
        smartStatus: String?,
        isSolidState: Bool?,
        lifetimeReadBytes: UInt64,
        lifetimeWriteBytes: UInt64,
        canEject: Bool
    ) {
        self.name = name
        self.mountPoint = mountPoint
        self.deviceNode = deviceNode
        self.fileSystem = fileSystem
        self.isExternal = isExternal
        self.isReadOnly = isReadOnly
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.freeBytes = freeBytes
        self.purgeableBytes = purgeableBytes
        self.busProtocol = busProtocol
        self.mediaModel = mediaModel
        self.smartStatus = smartStatus
        self.isSolidState = isSolidState
        self.lifetimeReadBytes = lifetimeReadBytes
        self.lifetimeWriteBytes = lifetimeWriteBytes
        self.canEject = canEject
    }
}

public enum DiskDetailInspector {
    public static func inspect(mountPoint: String, fallbackName: String? = nil) -> DiskDetailSnapshot {
        var fs = statfs()
        let ok = statfs(mountPoint, &fs) == 0

        let deviceNode = ok ? cTupleString(fs.f_mntfromname) : ""
        let fsTypeRaw = ok ? cTupleString(fs.f_fstypename) : ""
        let fsType = fsTypeRaw.isEmpty ? "APFS" : fsTypeRaw.uppercased()
        let isReadOnly = ok ? ((UInt32(fs.f_flags) & UInt32(MNT_RDONLY)) != 0) : false
        let blockSize = ok ? UInt64(fs.f_bsize) : 4096
        let statTotal = ok ? UInt64(fs.f_blocks) * blockSize : 0
        let statAvail = ok ? UInt64(fs.f_bavail) * blockSize : 0

        let url = URL(fileURLWithPath: mountPoint)
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsInternalKey,
            .volumeIsEjectableKey,
            .volumeIsRemovableKey
        ]
        let vals = try? url.resourceValues(forKeys: keys)

        let name = vals?.volumeName ?? fallbackName ?? (mountPoint == "/" ? "Macintosh HD" : (mountPoint as NSString).lastPathComponent)
        let totalBytes = UInt64(max(0, vals?.volumeTotalCapacity ?? Int(clamping: statTotal)))
        let strictFree = UInt64(max(0, vals?.volumeAvailableCapacity ?? Int(clamping: statAvail)))
        let importantAvail = UInt64(max(0, vals?.volumeAvailableCapacityForImportantUsage ?? Int64(clamping: strictFree)))
        let purgeableBytes = importantAvail > strictFree ? (importantAvail - strictFree) : 0
        let effectiveFree = max(strictFree, importantAvail)
        let usedBytes = totalBytes > strictFree ? (totalBytes - strictFree) : 0

        let isInternal = vals?.volumeIsInternal ?? (mountPoint == "/")
        let isExternal = !isInternal || mountPoint.hasPrefix("/Volumes/")
        let canEject = mountPoint.hasPrefix("/Volumes/") && ((vals?.volumeIsEjectable ?? false) || (vals?.volumeIsRemovable ?? false) || isExternal)

        let bsdDisk = extractBaseBSDDisk(fromDeviceNode: deviceNode)
        let hwInfo = readIOKitHardwareInfo(bsdDisk: bsdDisk)

        return DiskDetailSnapshot(
            name: name,
            mountPoint: mountPoint,
            deviceNode: deviceNode.isEmpty ? "—" : deviceNode,
            fileSystem: fsType,
            isExternal: isExternal,
            isReadOnly: isReadOnly,
            totalBytes: totalBytes,
            usedBytes: usedBytes,
            freeBytes: effectiveFree,
            purgeableBytes: purgeableBytes,
            busProtocol: hwInfo.busProtocol,
            mediaModel: hwInfo.mediaModel,
            smartStatus: hwInfo.smartStatus,
            isSolidState: hwInfo.isSolidState,
            lifetimeReadBytes: hwInfo.lifetimeReadBytes,
            lifetimeWriteBytes: hwInfo.lifetimeWriteBytes,
            canEject: canEject
        )
    }

    /// Extracts whole-disk BSD name from a partition/snapshot node, e.g. `/dev/disk3s1s1` -> `disk3`.
    internal static func extractBaseBSDDisk(fromDeviceNode node: String) -> String? {
        let trimmed = node.hasPrefix("/dev/") ? String(node.dropFirst(5)) : node
        guard trimmed.hasPrefix("disk") else { return nil }
        var digits = ""
        for ch in trimmed.dropFirst(4) {
            if ch.isNumber {
                digits.append(ch)
            } else {
                break
            }
        }
        guard !digits.isEmpty else { return nil }
        return "disk\(digits)"
    }

    @MainActor
    public static func openInFinder(mountPoint: String) {
        let url = URL(fileURLWithPath: mountPoint)
        guard FileManager.default.fileExists(atPath: mountPoint) else { return }
        NSWorkspace.shared.open(url)
    }

    @MainActor
    public static func openInTerminal(mountPoint: String) {
        let dirURL = URL(fileURLWithPath: mountPoint)
        guard FileManager.default.fileExists(atPath: mountPoint) else { return }
        if let termURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            let cfg = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([dirURL], withApplicationAt: termURL, configuration: cfg, completionHandler: nil)
        }
    }

    @MainActor
    public static func ejectVolume(mountPoint: String) -> String? {
        guard mountPoint.hasPrefix("/Volumes/") else {
            return L("系统启动卷不可推出", "Startup volume cannot be ejected")
        }
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: URL(fileURLWithPath: mountPoint))
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private struct IOKitDiskHardwareInfo {
        var busProtocol: String?
        var mediaModel: String?
        var smartStatus: String?
        var isSolidState: Bool?
        var lifetimeReadBytes: UInt64 = 0
        var lifetimeWriteBytes: UInt64 = 0
    }

    private static func readIOKitHardwareInfo(bsdDisk: String?) -> IOKitDiskHardwareInfo {
        var info = IOKitDiskHardwareInfo()

        // 1. Read protocol, model, SSD & SMART status from IOBlockStorageDevice / IOMedia ancestry
        if let bsdDisk {
            let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdDisk)
            let mediaService = IOServiceGetMatchingService(kIOMainPortDefault, matching)
            if mediaService != 0 {
                defer { IOObjectRelease(mediaService) }
                walkAncestors(from: mediaService, into: &info)
            }
        }

        // 2. Fallback: scan IOBlockStorageDriver for lifetime read/write totals (and SMART if missed on APFS container)
        var iterator: io_iterator_t = 0
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var totalR: UInt64 = 0
            var totalW: UInt64 = 0
            var svc = IOIteratorNext(iterator)
            while svc != 0 {
                defer {
                    IOObjectRelease(svc)
                    svc = IOIteratorNext(iterator)
                }
                var propsRef: Unmanaged<CFMutableDictionary>?
                if IORegistryEntryCreateCFProperties(svc, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                   let dict = propsRef?.takeRetainedValue() as? [String: Any],
                   let stats = dict["Statistics"] as? [String: Any] {
                    if let r = stats["Bytes (Read)"] as? UInt64 { totalR &+= r }
                    if let w = stats["Bytes (Write)"] as? UInt64 { totalW &+= w }
                }
            }
            if info.lifetimeReadBytes == 0 { info.lifetimeReadBytes = totalR }
            if info.lifetimeWriteBytes == 0 { info.lifetimeWriteBytes = totalW }
        }

        // If APFS synthesized container hid the physical NVMe ancestor, probe AppleANS3NVMeController / IOBlockStorageDevice directly for root disk
        if info.mediaModel == nil || info.busProtocol == nil {
            probePrimaryBlockStorageDevice(into: &info)
        }

        return info
    }

    private static func walkAncestors(from start: io_registry_entry_t, into info: inout IOKitDiskHardwareInfo) {
        var current: io_registry_entry_t = start
        IOObjectRetain(current)
        var depth = 0
        while current != 0 && depth < 14 {
            var propsRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(current, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = propsRef?.takeRetainedValue() as? [String: Any] {
                extractHardwareFields(from: dict, into: &info)
            }
            var parent: io_registry_entry_t = 0
            let kr = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            IOObjectRelease(current)
            guard kr == KERN_SUCCESS, parent != 0 else { break }
            current = parent
            depth += 1
        }
        if current != 0 { IOObjectRelease(current) }
    }

    private static func probePrimaryBlockStorageDevice(into info: inout IOKitDiskHardwareInfo) {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDevice"), &iter) == KERN_SUCCESS else {
            return
        }
        defer { IOObjectRelease(iter) }
        var svc = IOIteratorNext(iter)
        while svc != 0 {
            defer {
                IOObjectRelease(svc)
                svc = IOIteratorNext(iter)
            }
            var propsRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(svc, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = propsRef?.takeRetainedValue() as? [String: Any] {
                extractHardwareFields(from: dict, into: &info)
                if info.mediaModel != nil && info.busProtocol != nil {
                    break
                }
            }
        }
    }

    private static func extractHardwareFields(from dict: [String: Any], into info: inout IOKitDiskHardwareInfo) {
        if let proto = dict["Protocol Characteristics"] as? [String: Any],
           let inter = proto["Physical Interconnect"] as? String, !inter.isEmpty,
           info.busProtocol == nil {
            info.busProtocol = inter
        }
        if let dev = dict["Device Characteristics"] as? [String: Any] {
            if let prod = dev["Product Name"] as? String {
                let clean = prod.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty, info.mediaModel == nil {
                    info.mediaModel = clean
                }
            }
            if let medium = dev["Medium Type"] as? String, info.isSolidState == nil {
                info.isSolidState = medium.lowercased().contains("solid state") || medium.lowercased().contains("ssd")
            }
        }
        if let smart = dict["SMART Status"] as? String, !smart.isEmpty, info.smartStatus == nil {
            info.smartStatus = smart
        }
        if let stats = dict["Statistics"] as? [String: Any], info.lifetimeReadBytes == 0 {
            if let r = stats["Bytes (Read)"] as? UInt64 { info.lifetimeReadBytes = r }
            if let w = stats["Bytes (Write)"] as? UInt64 { info.lifetimeWriteBytes = w }
        }
    }

    private static func cTupleString<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }
}

// MARK: - 2. On-Demand Battery & Adapter Deep Inspector (Zero-Root IOKit AppleSmartBattery)

public struct BatteryDetailSnapshot: Equatable, Sendable {
    public let isBatteryPresent: Bool
    public let chargePercent: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let fullyCharged: Bool
    public let isLowPowerMode: Bool
    public let healthPercent: Int
    public let cycleCount: Int
    public let designCapacityMah: Int?
    public let maxCapacityMah: Int?
    public let currentCapacityMah: Int?
    public let voltageMv: Int?
    public let amperageMa: Int?
    public let wattage: Double
    public let temperatureCelsius: Double?
    public let timeRemainingMinutes: Int?
    public let adapterWatts: Int?
    public let adapterVoltageMv: Int?
    public let adapterCurrentMa: Int?
    public let adapterName: String?
    public let conditionHealthy: Bool

    public init(
        isBatteryPresent: Bool,
        chargePercent: Int = 0,
        isCharging: Bool = false,
        isPluggedIn: Bool = true,
        fullyCharged: Bool = false,
        isLowPowerMode: Bool = false,
        healthPercent: Int = 100,
        cycleCount: Int = 0,
        designCapacityMah: Int? = nil,
        maxCapacityMah: Int? = nil,
        currentCapacityMah: Int? = nil,
        voltageMv: Int? = nil,
        amperageMa: Int? = nil,
        wattage: Double = 0,
        temperatureCelsius: Double? = nil,
        timeRemainingMinutes: Int? = nil,
        adapterWatts: Int? = nil,
        adapterVoltageMv: Int? = nil,
        adapterCurrentMa: Int? = nil,
        adapterName: String? = nil,
        conditionHealthy: Bool = true
    ) {
        self.isBatteryPresent = isBatteryPresent
        self.chargePercent = chargePercent
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.fullyCharged = fullyCharged
        self.isLowPowerMode = isLowPowerMode
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
        self.designCapacityMah = designCapacityMah
        self.maxCapacityMah = maxCapacityMah
        self.currentCapacityMah = currentCapacityMah
        self.voltageMv = voltageMv
        self.amperageMa = amperageMa
        self.wattage = wattage
        self.temperatureCelsius = temperatureCelsius
        self.timeRemainingMinutes = timeRemainingMinutes
        self.adapterWatts = adapterWatts
        self.adapterVoltageMv = adapterVoltageMv
        self.adapterCurrentMa = adapterCurrentMa
        self.adapterName = adapterName
        self.conditionHealthy = conditionHealthy
    }
}

public enum BatteryDetailInspector {
    public static func capture() -> BatteryDetailSnapshot {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else {
            return BatteryDetailSnapshot(isBatteryPresent: false, isLowPowerMode: lowPower)
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any],
              !dict.isEmpty else {
            return BatteryDetailSnapshot(isBatteryPresent: false, isLowPowerMode: lowPower)
        }
        return parseSmartBatteryDetail(dict, isLowPowerMode: lowPower)
    }

    internal static func parseSmartBatteryDetail(_ dict: [String: Any], isLowPowerMode: Bool) -> BatteryDetailSnapshot {
        if let installed = dict["BatteryInstalled"] as? Bool, !installed {
            return BatteryDetailSnapshot(isBatteryPresent: false, isLowPowerMode: isLowPowerMode)
        }
        let currentPctRaw = (dict["CurrentCapacity"] as? Int) ?? 0
        let maxPctRaw = max(1, (dict["MaxCapacity"] as? Int) ?? 100)
        let chargePct = min(100, max(0, Int(round(Double(currentPctRaw) / Double(maxPctRaw) * 100.0))))

        let batteryData = dict["BatteryData"] as? [String: Any]
        let maxMah = [
            dict["AppleRawMaxCapacity"] as? Int,
            batteryData?["NominalChargeCapacity"] as? Int,
            batteryData?["FullChargeCapacity"] as? Int
        ].compactMap { $0 }.first(where: { $0 > 0 })

        let designMah = [
            dict["DesignCapacity"] as? Int,
            batteryData?["DesignCapacity"] as? Int
        ].compactMap { $0 }.first(where: { $0 > 0 })

        let currentMah = [
            dict["AppleRawCurrentCapacity"] as? Int,
            batteryData?["Qmax"] as? Int
        ].compactMap { $0 }.first(where: { $0 > 0 })

        let healthPct: Int
        if let rMax = maxMah, let dCap = designMah, dCap > 0 {
            healthPct = min(100, max(1, Int(round(Double(rMax) / Double(dCap) * 100.0))))
        } else {
            healthPct = 100
        }

        let isCharging = (dict["IsCharging"] as? Bool) ?? false
        let isPluggedIn = (dict["ExternalConnected"] as? Bool) ?? false
        let fullyCharged = (dict["FullyCharged"] as? Bool) ?? (chargePct >= 100 && isPluggedIn)
        let cycleCount = (dict["CycleCount"] as? Int) ?? (batteryData?["CycleCount"] as? Int) ?? 0

        let voltageMv = dict["Voltage"] as? Int
        let amperageMa = (dict["InstantAmperage"] as? Int) ?? (dict["Amperage"] as? Int)
        let watts: Double = {
            guard let v = voltageMv, let a = amperageMa else { return 0 }
            return (abs(Double(v) * Double(a) / 1_000_000.0) * 10).rounded() / 10
        }()

        var tempC: Double?
        if let rawTemp = dict["Temperature"] as? Int, rawTemp > 2000 {
            let c = rawTemp > 20000 ? (Double(rawTemp) / 100.0 - 273.15) : (Double(rawTemp) / 100.0)
            if c > 0 && c < 95 { tempC = (c * 10).rounded() / 10 }
        }

        var timeRem: Int?
        if let mins = dict["TimeRemaining"] as? Int, mins > 0 && mins < 6000 {
            timeRem = mins
        }

        let adapter = dict["AdapterDetails"] as? [String: Any]
        let adapterWatts = adapter?["Watts"] as? Int
        let adapterVoltage = adapter?["AdapterVoltage"] as? Int
        let adapterCurrent = adapter?["Current"] as? Int
        let adapterName = (adapter?["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        let permFail = (dict["PermanentFailureStatus"] as? Int) ?? 0
        let healthy = (permFail == 0) && (healthPct >= 80)

        return BatteryDetailSnapshot(
            isBatteryPresent: true,
            chargePercent: chargePct,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            fullyCharged: fullyCharged,
            isLowPowerMode: isLowPowerMode,
            healthPercent: healthPct,
            cycleCount: cycleCount,
            designCapacityMah: designMah,
            maxCapacityMah: maxMah,
            currentCapacityMah: currentMah,
            voltageMv: voltageMv,
            amperageMa: amperageMa,
            wattage: watts,
            temperatureCelsius: tempC,
            timeRemainingMinutes: timeRem,
            adapterWatts: adapterWatts,
            adapterVoltageMv: adapterVoltage,
            adapterCurrentMa: adapterCurrent,
            adapterName: (adapterName?.isEmpty == false) ? adapterName : nil,
            conditionHealthy: healthy
        )
    }
}

// MARK: - 3. On-Demand Unified Memory VM Breakdown Inspector (Zero-Root Mach host_statistics64 + vm.swapusage)

public struct MemoryDetailSnapshot: Equatable, Sendable {
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let appBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    public let uncompressedInCompressorBytes: UInt64
    public let fileCacheBytes: UInt64
    public let purgeableBytes: UInt64
    public let freeBytes: UInt64
    public let availableBytes: UInt64
    public let swapTotalBytes: UInt64
    public let swapUsedBytes: UInt64
    public let swapFreeBytes: UInt64
    public let swapEncrypted: Bool
    public let pageIns: UInt64
    public let pageOuts: UInt64
    public let pageFaults: UInt64
    public let compressions: UInt64
    public let decompressions: UInt64
    public let pressure: MemoryPressureLevel
    public let pressurePercent: Int

    public var compressionRatio: Double? {
        guard compressedBytes > 0, uncompressedInCompressorBytes > compressedBytes else { return nil }
        return (Double(uncompressedInCompressorBytes) / Double(compressedBytes) * 10).rounded() / 10
    }

    public init(
        totalBytes: UInt64,
        usedBytes: UInt64,
        appBytes: UInt64,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        uncompressedInCompressorBytes: UInt64,
        fileCacheBytes: UInt64,
        purgeableBytes: UInt64,
        freeBytes: UInt64,
        availableBytes: UInt64,
        swapTotalBytes: UInt64,
        swapUsedBytes: UInt64,
        swapFreeBytes: UInt64,
        swapEncrypted: Bool,
        pageIns: UInt64,
        pageOuts: UInt64,
        pageFaults: UInt64,
        compressions: UInt64,
        decompressions: UInt64,
        pressure: MemoryPressureLevel,
        pressurePercent: Int
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.uncompressedInCompressorBytes = uncompressedInCompressorBytes
        self.fileCacheBytes = fileCacheBytes
        self.purgeableBytes = purgeableBytes
        self.freeBytes = freeBytes
        self.availableBytes = availableBytes
        self.swapTotalBytes = swapTotalBytes
        self.swapUsedBytes = swapUsedBytes
        self.swapFreeBytes = swapFreeBytes
        self.swapEncrypted = swapEncrypted
        self.pageIns = pageIns
        self.pageOuts = pageOuts
        self.pageFaults = pageFaults
        self.compressions = compressions
        self.decompressions = decompressions
        self.pressure = pressure
        self.pressurePercent = pressurePercent
    }
}

public enum MemoryDetailInspector {
    public static func capture() -> MemoryDetailSnapshot {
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

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.stride
        let hasSwap = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0

        guard kr == KERN_SUCCESS else {
            return MemoryDetailSnapshot(
                totalBytes: totalBytes,
                usedBytes: 0,
                appBytes: 0,
                wiredBytes: 0,
                compressedBytes: 0,
                uncompressedInCompressorBytes: 0,
                fileCacheBytes: 0,
                purgeableBytes: 0,
                freeBytes: totalBytes,
                availableBytes: totalBytes,
                swapTotalBytes: hasSwap ? swap.xsu_total : 0,
                swapUsedBytes: hasSwap ? swap.xsu_used : 0,
                swapFreeBytes: hasSwap ? swap.xsu_avail : 0,
                swapEncrypted: hasSwap ? (swap.xsu_encrypted != 0) : false,
                pageIns: 0,
                pageOuts: 0,
                pageFaults: 0,
                compressions: 0,
                decompressions: 0,
                pressure: .normal,
                pressurePercent: 0
            )
        }

        let internalPages = UInt64(vmStats.internal_page_count)
        let purgeablePages = UInt64(vmStats.purgeable_count)
        let externalPages = UInt64(vmStats.external_page_count)
        let appBytes = (internalPages > purgeablePages ? (internalPages - purgeablePages) : internalPages) * ps
        let wiredBytes = UInt64(vmStats.wire_count) * ps
        let compressedBytes = UInt64(vmStats.compressor_page_count) * ps
        let uncompressedBytes = UInt64(vmStats.total_uncompressed_pages_in_compressor) * ps
        let purgeableBytes = purgeablePages * ps
        let fileCacheBytes = (externalPages &+ purgeablePages) * ps
        let rawFreePages = UInt64(vmStats.free_count)
        let specPages = UInt64(vmStats.speculative_count)
        let freeBytes = (rawFreePages > specPages ? (rawFreePages - specPages) : rawFreePages) * ps

        let usedBytes = min(totalBytes, appBytes &+ wiredBytes &+ compressedBytes)
        let availableBytes = totalBytes > usedBytes ? (totalBytes - usedBytes) : 0

        var level: Int32 = 0
        var levelSize = MemoryLayout<Int32>.stride
        let hasLevel = sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0) == 0
        let pressure: MemoryPressureLevel
        if hasLevel && level >= 4 {
            pressure = .critical
        } else if hasLevel && level >= 2 {
            pressure = .warn
        } else {
            let ratio = totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
            pressure = ratio >= 0.90 ? .critical : (ratio >= 0.78 ? .warn : .normal)
        }

        // Approximate Activity Monitor memory pressure percentage
        let pressurePct: Int = {
            guard totalBytes > 0 else { return 0 }
            let wiredPlusComp = Double(wiredBytes &+ compressedBytes) / Double(totalBytes)
            let appWeight = Double(appBytes) / Double(totalBytes) * 0.55
            return min(100, max(1, Int(round((wiredPlusComp + appWeight) * 100.0))))
        }()

        return MemoryDetailSnapshot(
            totalBytes: totalBytes,
            usedBytes: usedBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            uncompressedInCompressorBytes: uncompressedBytes,
            fileCacheBytes: fileCacheBytes,
            purgeableBytes: purgeableBytes,
            freeBytes: freeBytes,
            availableBytes: availableBytes,
            swapTotalBytes: hasSwap ? swap.xsu_total : 0,
            swapUsedBytes: hasSwap ? swap.xsu_used : 0,
            swapFreeBytes: hasSwap ? swap.xsu_avail : 0,
            swapEncrypted: hasSwap ? (swap.xsu_encrypted != 0) : false,
            pageIns: UInt64(vmStats.pageins),
            pageOuts: UInt64(vmStats.pageouts),
            pageFaults: UInt64(vmStats.faults),
            compressions: UInt64(vmStats.compressions),
            decompressions: UInt64(vmStats.decompressions),
            pressure: pressure,
            pressurePercent: pressurePct
        )
    }
}
#endif
