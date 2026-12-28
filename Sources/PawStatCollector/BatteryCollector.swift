#if os(macOS)
import Foundation
import IOKit
import IOKit.ps
import PawStatCore

/// Zero-root Battery, AC Adapter & Multi-Source Bluetooth Peripheral Battery collector
/// combining IOKit (`AppleSmartBattery` + `AppleDeviceManagementHIDEventService`),
/// throttled `pmset -g accps` (20s), and background `system_profiler SPBluetoothDataType -json` (60s).
public final class BatteryCollector: @unchecked Sendable {
    internal struct ParsedBluetoothRecord: Sendable, Equatable {
        var name: String
        var percent: Int?
        var leftPercent: Int?
        var rightPercent: Int?
        var casePercent: Int?
        var minorType: String?
        var vendorId: Int?
        var productId: Int?
        var isCharging: Bool

        init(
            name: String,
            percent: Int? = nil,
            leftPercent: Int? = nil,
            rightPercent: Int? = nil,
            casePercent: Int? = nil,
            minorType: String? = nil,
            vendorId: Int? = nil,
            productId: Int? = nil,
            isCharging: Bool = false
        ) {
            self.name = name
            self.percent = percent
            self.leftPercent = leftPercent
            self.rightPercent = rightPercent
            self.casePercent = casePercent
            self.minorType = minorType
            self.vendorId = vendorId
            self.productId = productId
            self.isCharging = isCharging
        }
    }

    private let lock = NSLock()
    private var lastPmsetTime: TimeInterval = 0
    private var cachedPmsetRecords: [ParsedBluetoothRecord] = []
    private var lastPmsetSignature: String = ""

    private var lastProfilerTime: TimeInterval = 0
    private var cachedProfilerRecords: [ParsedBluetoothRecord] = []
    private var isRefreshingProfiler: Bool = false

    private static let pmsetIntervalSeconds: TimeInterval = 45.0
    private static let profilerIntervalSeconds: TimeInterval = 180.0

    public init() {}

    public func sample() -> (battery: BatteryMetrics?, bluetooth: [BluetoothBatteryDevice]) {
        let battery = sampleInternalBattery()
        let bt = sampleBluetoothBatteries()
        return (battery, bt)
    }

    private func sampleInternalBattery() -> BatteryMetrics? {
        if let smart = readAppleSmartBattery() {
            return smart
        }
        return readIOPSPowerSourceFallback()
    }

    private func readAppleSmartBattery() -> BatteryMetrics? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any],
              !dict.isEmpty else {
            return nil
        }

        return Self.parseSmartBatteryDictionary(dict)
    }

    /// Parses an `AppleSmartBattery` IORegistry dictionary, including Apple Silicon nested
    /// `BatteryData` mAh capacities (`NominalChargeCapacity` / `FullChargeCapacity` / `DesignCapacity`).
    internal static func parseSmartBatteryDictionary(_ dict: [String: Any]) -> BatteryMetrics? {
        if let installed = dict["BatteryInstalled"] as? Bool, !installed {
            return nil
        }
        guard let currentCap = dict["CurrentCapacity"] as? Int,
              let maxCapRaw = dict["MaxCapacity"] as? Int, maxCapRaw > 0 else {
            return nil
        }

        let maxCap = max(1, maxCapRaw)
        let pct = min(100, max(0, Int(round(Double(currentCap) / Double(maxCap) * 100.0))))

        let batteryData = dict["BatteryData"] as? [String: Any]
        let rawMax = [
            dict["AppleRawMaxCapacity"] as? Int,
            batteryData?["NominalChargeCapacity"] as? Int,
            batteryData?["FullChargeCapacity"] as? Int
        ].compactMap { $0 }.first(where: { $0 > 0 })

        let designCap = [
            dict["DesignCapacity"] as? Int,
            batteryData?["DesignCapacity"] as? Int
        ].compactMap { $0 }.first(where: { $0 > 0 })

        let healthPct: Int
        if let rMax = rawMax, let dCap = designCap, rMax > 0, dCap > 0 {
            healthPct = min(100, max(1, Int(round(Double(rMax) / Double(dCap) * 100.0))))
        } else {
            healthPct = 100
        }

        let isCharging = (dict["IsCharging"] as? Bool) ?? false
        let isPluggedIn = (dict["ExternalConnected"] as? Bool) ?? false
        let cycleCount = (dict["CycleCount"] as? Int)
            ?? (batteryData?["CycleCount"] as? Int)
            ?? 0

        let voltageMv = (dict["Voltage"] as? Int) ?? 0
        let amperageMa = (dict["InstantAmperage"] as? Int) ?? (dict["Amperage"] as? Int) ?? 0
        let watts = (abs(Double(voltageMv) * Double(amperageMa) / 1_000_000.0) * 10).rounded() / 10

        var tempC: Double?
        if let rawTemp = dict["Temperature"] as? Int, rawTemp > 2000 {
            let c = rawTemp > 20000 ? (Double(rawTemp) / 100.0 - 273.15) : (Double(rawTemp) / 100.0)
            if c > 0 && c < 95 { tempC = (c * 10).rounded() / 10 }
        }

        var timeRem: Int?
        if let mins = dict["TimeRemaining"] as? Int, mins > 0 && mins < 6000 {
            timeRem = mins
        }

        var adapterW: Int?
        if let adapter = dict["AdapterDetails"] as? [String: Any], let w = adapter["Watts"] as? Int {
            adapterW = w
        }

        return BatteryMetrics(
            chargePercent: pct,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            timeRemainingMinutes: timeRem,
            cycleCount: cycleCount,
            healthPercent: healthPct,
            temperatureCelsius: tempC,
            wattage: watts,
            adapterWatts: adapterW
        )
    }

    private func readIOPSPowerSourceFallback() -> BatteryMetrics? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else {
                continue
            }
            let current = (desc[kIOPSCurrentCapacityKey] as? Int) ?? 0
            let maxCap = max(1, (desc[kIOPSMaxCapacityKey] as? Int) ?? 100)
            let pct = min(100, max(0, Int(round(Double(current) / Double(maxCap) * 100.0))))
            let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let isPluggedIn = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let emptyMins = desc[kIOPSTimeToEmptyKey] as? Int
            let fullMins = desc[kIOPSTimeToFullChargeKey] as? Int
            let rawMins = isCharging ? fullMins : emptyMins
            let timeRem = (rawMins != nil && rawMins! > 0 && rawMins! < 6000) ? rawMins : nil
            return BatteryMetrics(
                chargePercent: pct,
                isCharging: isCharging,
                isPluggedIn: isPluggedIn,
                timeRemainingMinutes: timeRem,
                cycleCount: 0,
                healthPercent: 100,
                temperatureCelsius: nil,
                wattage: 0,
                adapterWatts: nil
            )
        }
        return nil
    }

    private func sampleBluetoothBatteries() -> [BluetoothBatteryDevice] {
        let now = Date().timeIntervalSince1970
        let iokitRecords = sampleIOKitHIDBluetoothRecords()

        var pmsetRecords: [ParsedBluetoothRecord] = []
        var needPmsetRefresh = false
        var prevSignature = ""

        lock.lock()
        pmsetRecords = cachedPmsetRecords
        prevSignature = lastPmsetSignature
        if lastPmsetTime == 0 || (now - lastPmsetTime) >= Self.pmsetIntervalSeconds {
            needPmsetRefresh = true
        }
        lock.unlock()

        var deviceListChanged = false
        if needPmsetRefresh {
            let freshPmset = Self.runPmsetAccps()
            let freshSig = freshPmset.map { Self.normalizeDeviceKey($0.name) }.sorted().joined(separator: "|")
            lock.lock()
            cachedPmsetRecords = freshPmset
            lastPmsetTime = now
            deviceListChanged = !prevSignature.isEmpty && freshSig != prevSignature
            lastPmsetSignature = freshSig
            lock.unlock()
            pmsetRecords = freshPmset
        }

        var profilerRecords: [ParsedBluetoothRecord] = []
        var shouldLaunchProfiler = false
        lock.lock()
        profilerRecords = cachedProfilerRecords
        if !isRefreshingProfiler && (lastProfilerTime == 0 || deviceListChanged || (now - lastProfilerTime) >= Self.profilerIntervalSeconds) {
            isRefreshingProfiler = true
            shouldLaunchProfiler = true
        }
        lock.unlock()

        if shouldLaunchProfiler {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let freshProfiler = Self.runSPBluetoothProfiler()
                guard let self else { return }
                let completedAt = Date().timeIntervalSince1970
                self.lock.lock()
                if !freshProfiler.isEmpty || self.cachedProfilerRecords.isEmpty {
                    self.cachedProfilerRecords = freshProfiler
                }
                self.lastProfilerTime = completedAt
                self.isRefreshingProfiler = false
                self.lock.unlock()
            }
        }

        return Self.mergeBluetoothRecords(
            iokit: iokitRecords,
            pmset: pmsetRecords,
            profiler: profilerRecords
        )
    }

    private func sampleIOKitHIDBluetoothRecords() -> [ParsedBluetoothRecord] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("AppleDeviceManagementHIDEventService"),
            &iterator
        ) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var results: [ParsedBluetoothRecord] = []
        var seen: Set<String> = []

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            var propsRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = propsRef?.takeRetainedValue() as? [String: Any],
               let pct = dict["BatteryPercent"] as? Int, pct >= 0 && pct <= 100 {
                let name = ((dict["Product"] as? String) ?? L("蓝牙外设", "Bluetooth Device")).trimmingCharacters(in: .whitespacesAndNewlines)
                let key = Self.normalizeDeviceKey(name)
                if !key.isEmpty && !seen.contains(key) {
                    seen.insert(key)
                    let vendorId = Self.parseHexOrInt(dict["VendorID"])
                    let productId = Self.parseHexOrInt(dict["ProductID"])
                    results.append(ParsedBluetoothRecord(
                        name: name,
                        percent: pct,
                        vendorId: vendorId,
                        productId: productId
                    ))
                }
            }
        }
        return results
    }

    // MARK: - Subprocess Runners (Zero-Root, Throttled)

    private static func runCommandOutput(executablePath: String, arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, !data.isEmpty else { return nil }
        return data
    }

    private static func runPmsetAccps() -> [ParsedBluetoothRecord] {
        guard let data = runCommandOutput(executablePath: "/usr/bin/pmset", arguments: ["-g", "accps"]),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }
        return parsePmsetAccps(text)
    }

    private static func runSPBluetoothProfiler() -> [ParsedBluetoothRecord] {
        guard let data = runCommandOutput(
            executablePath: "/usr/sbin/system_profiler",
            arguments: ["SPBluetoothDataType", "-json"]
        ) else {
            return []
        }
        return parseSPBluetoothJSON(data)
    }

    // MARK: - Pure Static Parsers & 3-Source Merger (Unit-Tested)

    /// Parses `pmset -g accps` output into normalized accessory battery records (skipping `InternalBattery`).
    internal static func parsePmsetAccps(_ output: String) -> [ParsedBluetoothRecord] {
        var byKey: [String: ParsedBluetoothRecord] = [:]
        var orderedKeys: [String] = []

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("-") else { continue }
            let withoutDash = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
            guard !withoutDash.isEmpty else { continue }

            // Skip built-in MacBook battery rows
            let lowerLine = withoutDash.lowercased()
            if lowerLine.hasPrefix("internalbattery") { continue }
            if lowerLine.contains("present: false") { continue }

            // Split left header (`Name (id=...)`) from right status (`52%; discharging; ...`)
            let headerPart: String
            let statusPart: String
            if let tabIdx = withoutDash.firstIndex(of: "\t") {
                headerPart = String(withoutDash[..<tabIdx])
                statusPart = String(withoutDash[withoutDash.index(after: tabIdx)...])
            } else if let idRange = withoutDash.range(of: "(id=", options: .backwards),
                      let closeParen = withoutDash[idRange.upperBound...].firstIndex(of: ")") {
                headerPart = String(withoutDash[..<idRange.lowerBound])
                statusPart = String(withoutDash[withoutDash.index(after: closeParen)...])
            } else {
                continue
            }

            // Strip trailing `(id=...)` from header while preserving parentheses inside device names like `AirPods Pro 3 (Still)`
            var rawName = headerPart.trimmingCharacters(in: .whitespaces)
            if let idRange = rawName.range(of: "(id=", options: .backwards) {
                rawName = String(rawName[..<idRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            guard !rawName.isEmpty else { continue }

            // Extract percentage (`NN%`)
            guard let pct = extractPercent(from: statusPart) else { continue }

            let lowerStatus = statusPart.lowercased()
            let isCharging = lowerStatus.contains("charging")
                && !lowerStatus.contains("discharging")
                && !lowerStatus.contains("not charging")

            // Detect optional AirPods split accessory suffixes (`- Left`, `- Right`, `- Case`)
            let (baseName, slot) = splitAccessorySlot(rawName)
            let key = normalizeDeviceKey(baseName)
            guard !key.isEmpty else { continue }

            var record = byKey[key] ?? ParsedBluetoothRecord(name: baseName)
            switch slot {
            case .left:
                record.leftPercent = pct
            case .right:
                record.rightPercent = pct
            case .chargingCase:
                record.casePercent = pct
            case .main:
                record.percent = pct
            }
            if isCharging {
                record.isCharging = true
            }

            if byKey[key] == nil {
                orderedKeys.append(key)
            }
            byKey[key] = record
        }

        return orderedKeys.compactMap { byKey[$0] }
    }

    /// Parses `system_profiler SPBluetoothDataType -json` connected Bluetooth device entries.
    /// Includes connected devices even when battery keys are absent so their `minorType`, `vendorId`,
    /// and `productId` enrich records coming from `pmset -g accps` or IOKit HID.
    internal static func parseSPBluetoothJSON(_ data: Data) -> [ParsedBluetoothRecord] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let btEntries = root["SPBluetoothDataType"] as? [[String: Any]] else {
            return []
        }

        var results: [ParsedBluetoothRecord] = []
        var seen: Set<String> = []

        func ingestDevice(name: String, props: [String: Any]) {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = normalizeDeviceKey(trimmedName)
            guard !key.isEmpty, !seen.contains(key) else { return }
            seen.insert(key)

            let mainPct = parsePercentValue(props["device_batteryLevelMain"])
                ?? parsePercentValue(props["device_batteryPercent"])
                ?? parsePercentValue(props["device_batteryLevel"])
            let leftPct = parsePercentValue(props["device_batteryLevelLeft"])
            let rightPct = parsePercentValue(props["device_batteryLevelRight"])
            let casePct = parsePercentValue(props["device_batteryLevelCase"])
            let minorType = props["device_minorType"] as? String
            let vendorId = parseHexOrInt(props["device_vendorID"])
            let productId = parseHexOrInt(props["device_productID"])

            results.append(ParsedBluetoothRecord(
                name: trimmedName,
                percent: mainPct,
                leftPercent: leftPct,
                rightPercent: rightPct,
                casePercent: casePct,
                minorType: minorType,
                vendorId: vendorId,
                productId: productId,
                isCharging: false
            ))
        }

        for entry in btEntries {
            if let connectedList = entry["device_connected"] as? [[String: Any]] {
                for deviceWrapper in connectedList {
                    for (devName, rawProps) in deviceWrapper {
                        if let props = rawProps as? [String: Any] {
                            ingestDevice(name: devName, props: props)
                        }
                    }
                }
            } else if let connectedDict = entry["device_connected"] as? [String: Any] {
                for (devName, rawProps) in connectedDict {
                    if let props = rawProps as? [String: Any] {
                        ingestDevice(name: devName, props: props)
                    }
                }
            }
        }

        return results
    }

    /// Merges IOKit HID, `pmset -g accps`, and `SPBluetoothDataType` records by normalized name,
    /// computes primary & split earbud battery levels, classifies device kind/model, and sorts
    /// audio headphones/earbuds ahead of keyboards, mice, and other peripherals.
    internal static func mergeBluetoothRecords(
        iokit: [ParsedBluetoothRecord],
        pmset: [ParsedBluetoothRecord],
        profiler: [ParsedBluetoothRecord]
    ) -> [BluetoothBatteryDevice] {
        var mergedByKey: [String: ParsedBluetoothRecord] = [:]

        func absorb(_ rec: ParsedBluetoothRecord, preferName: Bool, preferPercent: Bool, preferMetadata: Bool) {
            let key = normalizeDeviceKey(rec.name)
            guard !key.isEmpty else { return }
            guard var existing = mergedByKey[key] else {
                mergedByKey[key] = rec
                return
            }

            if preferName && !rec.name.isEmpty {
                existing.name = rec.name
            }
            if let p = rec.percent, (preferPercent || existing.percent == nil) {
                existing.percent = p
            }
            if let l = rec.leftPercent, (preferMetadata || existing.leftPercent == nil) {
                existing.leftPercent = l
            }
            if let r = rec.rightPercent, (preferMetadata || existing.rightPercent == nil) {
                existing.rightPercent = r
            }
            if let c = rec.casePercent, (preferMetadata || existing.casePercent == nil) {
                existing.casePercent = c
            }
            if let minor = rec.minorType, !minor.isEmpty, (preferMetadata || existing.minorType == nil) {
                existing.minorType = minor
            }
            if let vid = rec.vendorId, (preferMetadata || existing.vendorId == nil) {
                existing.vendorId = vid
            }
            if let pid = rec.productId, (preferMetadata || existing.productId == nil) {
                existing.productId = pid
            }
            if rec.isCharging {
                existing.isCharging = true
            }
            mergedByKey[key] = existing
        }

        // Ingest profiler first for rich metadata & split earbud batteries,
        // then pmset (20s fresh BLE levels), then IOKit HID (instant Magic peripheral levels).
        for rec in profiler {
            absorb(rec, preferName: true, preferPercent: true, preferMetadata: true)
        }
        for rec in pmset {
            absorb(rec, preferName: false, preferPercent: true, preferMetadata: false)
        }
        for rec in iokit {
            absorb(rec, preferName: false, preferPercent: true, preferMetadata: false)
        }

        var devices: [BluetoothBatteryDevice] = []
        devices.reserveCapacity(mergedByKey.count)

        for rec in mergedByKey.values {
            let primaryPercent: Int
            if let left = rec.leftPercent, let right = rec.rightPercent {
                primaryPercent = min(left, right)
            } else if let singleBud = rec.leftPercent ?? rec.rightPercent {
                primaryPercent = singleBud
            } else if let main = rec.percent {
                primaryPercent = main
            } else if let casePct = rec.casePercent {
                primaryPercent = casePct
            } else {
                // Connected Bluetooth device with no battery reporting from any source — skip.
                continue
            }

            let clampedMain = min(100, max(0, primaryPercent))
            let (kind, subtitle) = BluetoothBatteryDevice.classify(
                name: rec.name,
                minorType: rec.minorType,
                vendorId: rec.vendorId,
                productId: rec.productId
            )

            devices.append(BluetoothBatteryDevice(
                name: rec.name,
                percent: clampedMain,
                kind: kind,
                modelSubtitle: subtitle,
                vendorId: rec.vendorId,
                productId: rec.productId,
                leftPercent: rec.leftPercent.map { min(100, max(0, $0)) },
                rightPercent: rec.rightPercent.map { min(100, max(0, $0)) },
                casePercent: rec.casePercent.map { min(100, max(0, $0)) },
                isCharging: rec.isCharging
            ))
        }

        return devices.sorted { lhs, rhs in
            if lhs.kind.displaySortOrder != rhs.kind.displaySortOrder {
                return lhs.kind.displaySortOrder < rhs.kind.displaySortOrder
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: - Normalization & Field Parsing Helpers

    private enum AccessorySlot {
        case main, left, right, chargingCase
    }

    private static func splitAccessorySlot(_ rawName: String) -> (baseName: String, slot: AccessorySlot) {
        let suffixRules: [(suffix: String, slot: AccessorySlot)] = [
            (" - left", .left),
            (" (left)", .left),
            (" - right", .right),
            (" (right)", .right),
            (" - case", .chargingCase),
            (" (case)", .chargingCase),
            (" - charging case", .chargingCase),
            (" charging case", .chargingCase),
            (" 充电盒", .chargingCase)
        ]
        let lower = rawName.lowercased()
        for rule in suffixRules {
            if lower.hasSuffix(rule.suffix) && rawName.count > rule.suffix.count {
                let endIdx = rawName.index(rawName.endIndex, offsetBy: -rule.suffix.count)
                let base = String(rawName[..<endIdx]).trimmingCharacters(in: .whitespaces)
                if !base.isEmpty {
                    return (base, rule.slot)
                }
            }
        }
        return (rawName, .main)
    }

    internal static func normalizeDeviceKey(_ name: String) -> String {
        let normalized = name
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return normalized.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func extractPercent(from text: String) -> Int? {
        guard let pctIdx = text.firstIndex(of: "%") else { return nil }
        var start = pctIdx
        while start > text.startIndex {
            let prev = text.index(before: start)
            if text[prev].isNumber {
                start = prev
            } else {
                break
            }
        }
        guard start < pctIdx, let val = Int(text[start..<pctIdx]), val >= 0 && val <= 100 else {
            return nil
        }
        return val
    }

    private static func parsePercentValue(_ raw: Any?) -> Int? {
        if let intVal = raw as? Int {
            return (0...100).contains(intVal) ? intVal : nil
        }
        if let num = raw as? NSNumber {
            let val = num.intValue
            return (0...100).contains(val) ? val : nil
        }
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if let extracted = extractPercent(from: trimmed) {
                return extracted
            }
            if let val = Int(trimmed), (0...100).contains(val) {
                return val
            }
        }
        return nil
    }

    private static func parseHexOrInt(_ raw: Any?) -> Int? {
        if let intVal = raw as? Int {
            return intVal
        }
        if let num = raw as? NSNumber {
            return num.intValue
        }
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.hasPrefix("0x") {
                return Int(trimmed.dropFirst(2), radix: 16)
            }
            return Int(trimmed)
        }
        return nil
    }
}
#endif
