#if os(macOS)
import Foundation
import IOKit
import PawStatCore

// MARK: - SMC Write Status

public enum SMCWriteStatus: Error, Sendable, Equatable {
    case applied
    case requiresPrivilege
    case unsupported
}

// MARK: - Raw SMC + SmartBattery Snapshot

public struct SMCTelemetrySnapshot: Sendable {
    public let hasHardwareSMC: Bool
    public let cpuPCoreTemp: Double?
    public let cpuECoreTemp: Double?
    public let gpuTemp: Double?
    public let aneTemp: Double?
    public let ssdTemp: Double?
    public let palmTemp: Double?
    public let pmuTemp: Double?
    public let batteryTemp: Double?
    public let fans: [FanMetrics]
    public let systemTotalWatts: Double?
    public let dcInVoltage: Double?
    public let dcInCurrent: Double?
    public let busVoltage: Double?
    public let batteryVoltage: Double?
    public let batteryCurrent: Double?
    public let adapterVoltage: Double?

    /// Best-available SoC die temperature derived from hardware die sensors.
    public var socCelsius: Double? {
        let dieTemps = [cpuPCoreTemp, cpuECoreTemp, gpuTemp].compactMap { $0 }
        guard !dieTemps.isEmpty else { return nil }
        let avg = dieTemps.reduce(0, +) / Double(dieTemps.count)
        return (avg * 10).rounded() / 10
    }
}

// MARK: - Zero-Root AppleSMC + SmartBattery Reader

/// Zero-root `AppleSMC` IOKit client using an ABI-exact 80-byte `SMCKeyData_t` buffer
/// (`IOConnectCallStructMethod` selector `2`) plus `AppleSmartBattery` electrical readings.
/// Never invokes `sudo`; gracefully degrades when sandboxed or on fanless Macs.
public final class SMCReader: @unchecked Sendable {
    private struct KeyInfo {
        let dataSize: UInt32
        let dataType: UInt32
    }

    private enum CachedKeyInfo {
        case found(KeyInfo)
        case missing
    }

    private enum CachedWinningKey {
        case key(String)
        case unavailable
    }

    private struct CachedFanStaticMeta {
        let id: Int
        let minRpm: Int
        let maxRpm: Int
        let actualKey: String
        let targetKey: String
        let modeKey: String
    }

    private struct CachedSecondarySMC {
        var cpuECoreTemp: Double?
        var aneTemp: Double?
        var ssdTemp: Double?
        var palmTemp: Double?
        var pmuTemp: Double?
        var batteryTemp: Double?
        var dcInVoltage: Double?
        var dcInCurrent: Double?
        var busVoltage: Double?
    }

    // Standard AppleSMC constants
    private static let selectorHandleYPCEvent: UInt32 = 2
    private static let cmdReadKey: UInt8 = 5
    private static let cmdWriteKey: UInt8 = 6
    private static let cmdGetKeyInfo: UInt8 = 9
    private static let smcStructSize: Int = 80

    // Exact byte offsets of C struct SMCKeyData_t on macOS (arm64 & x86_64)
    private static let offsetKey = 0            // UInt32 (4 bytes)
    private static let offsetDataSize = 28      // UInt32 (4 bytes)
    private static let offsetDataType = 32      // UInt32 (4 bytes)
    private static let offsetResult = 40        // UInt8
    private static let offsetData8 = 42         // UInt8
    private static let offsetBytes = 48         // 32 bytes

    private let lock = NSLock()
    private var connection: io_connect_t = 0
    private var attemptedOpen: Bool = false
    private var keyInfoCache: [UInt32: CachedKeyInfo] = [:]
    private var winningTempKeyCache: [String: CachedWinningKey] = [:]
    private var cachedFanMeta: [CachedFanStaticMeta]? = nil
    private var cachedFanDynamicState: [Int: (mode: FanControlMode, targetRpm: Int?)] = [:]
    private var cachedSmartBattery = SmartBatteryElectrical(voltageV: nil, currentA: nil, adapterVoltageV: nil, tempC: nil)
    private var cachedSecondary = CachedSecondarySMC()

    public init() {}

    deinit {
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
    }

    /// Reads real SMC temperatures, fans, power/voltage/current keys, and SmartBattery
    /// electrical telemetry without root privileges.
    /// - Parameter detailed: When `true` (default), queries all temperature domains, electrical rails,
    ///   SmartBattery IORegistry properties, and fan mode/target keys. When `false`, performs a fast
    ///   ~4-trap pass reading only `cpuP`, `gpu`, `PSTR`, and dynamic fan RPM while reusing cached
    ///   secondary sensors from the most recent detailed pass.
    public func sampleAll(detailed: Bool = true) -> SMCTelemetrySnapshot {
        let smartBat: SmartBatteryElectrical
        if detailed {
            smartBat = Self.readSmartBatteryElectrical()
        } else {
            lock.lock()
            smartBat = cachedSmartBattery
            lock.unlock()
        }

        lock.lock()
        defer { lock.unlock() }

        if detailed {
            cachedSmartBattery = smartBat
        }

        let smcOpen = ensureConnectionLocked()
        guard smcOpen else {
            return SMCTelemetrySnapshot(
                hasHardwareSMC: false,
                cpuPCoreTemp: nil,
                cpuECoreTemp: nil,
                gpuTemp: nil,
                aneTemp: nil,
                ssdTemp: nil,
                palmTemp: nil,
                pmuTemp: nil,
                batteryTemp: smartBat.tempC,
                fans: [],
                systemTotalWatts: nil,
                dcInVoltage: nil,
                dcInCurrent: nil,
                busVoltage: nil,
                batteryVoltage: smartBat.voltageV,
                batteryCurrent: smartBat.currentA,
                adapterVoltage: smartBat.adapterVoltageV
            )
        }

        let cpuP = readFirstValidTempLocked(group: "cpuP", keys: ["Tp01", "Tp05", "Tp09", "Tp0T", "TC0P", "TC0D"])
        let gpu = readFirstValidTempLocked(group: "gpu", keys: ["Tg05", "Tg0f", "Tg0D", "TG0P", "TG0D"])
        let fans = readFansLocked(detailed: detailed)
        let sysWatts = readKeyValueLocked("PSTR").flatMap { ($0 > 0.5 && $0 < 400.0) ? Self.round1($0) : nil }

        let cpuE: Double?
        let ane: Double?
        let ssd: Double?
        let palm: Double?
        let pmu: Double?
        let batTemp: Double?
        let vd0r: Double?
        let id0r: Double?
        let vp0r: Double?

        if detailed {
            cpuE = readFirstValidTempLocked(group: "cpuE", keys: ["Te05", "Tp0D", "Te04", "TC1C"])
            ane = readFirstValidTempLocked(group: "ane", keys: ["Tn0D", "Tp0b", "Tm0P"])
            ssd = readFirstValidTempLocked(group: "ssd", keys: ["TH0x", "TN0D", "TH0a", "TH0b", "TH0A"])
            palm = readFirstValidTempLocked(group: "palm", keys: ["Ts0P", "Ts1P", "Ts0S", "TA0P"])
            pmu = readFirstValidTempLocked(group: "pmu", keys: ["Tp0P", "Tp1P", "Tp2P"])
            batTemp = readFirstValidTempLocked(group: "bat", keys: ["TB0T", "TB1T", "TB2T"]) ?? smartBat.tempC
            vd0r = readKeyValueLocked("VD0R").flatMap { ($0 > 1.0 && $0 < 48.0) ? Self.round2($0) : nil }
            id0r = readKeyValueLocked("ID0R").flatMap { ($0 >= 0.0 && $0 < 30.0) ? Self.round2($0) : nil }
            vp0r = readKeyValueLocked("VP0R").flatMap { ($0 > 1.0 && $0 < 48.0) ? Self.round2($0) : nil }

            cachedSecondary = CachedSecondarySMC(
                cpuECoreTemp: cpuE,
                aneTemp: ane,
                ssdTemp: ssd,
                palmTemp: palm,
                pmuTemp: pmu,
                batteryTemp: batTemp,
                dcInVoltage: vd0r,
                dcInCurrent: id0r,
                busVoltage: vp0r
            )
        } else {
            cpuE = cachedSecondary.cpuECoreTemp
            ane = cachedSecondary.aneTemp
            ssd = cachedSecondary.ssdTemp
            palm = cachedSecondary.palmTemp
            pmu = cachedSecondary.pmuTemp
            batTemp = cachedSecondary.batteryTemp ?? smartBat.tempC
            vd0r = cachedSecondary.dcInVoltage
            id0r = cachedSecondary.dcInCurrent
            vp0r = cachedSecondary.busVoltage
        }

        return SMCTelemetrySnapshot(
            hasHardwareSMC: true,
            cpuPCoreTemp: cpuP,
            cpuECoreTemp: cpuE,
            gpuTemp: gpu,
            aneTemp: ane,
            ssdTemp: ssd,
            palmTemp: palm,
            pmuTemp: pmu,
            batteryTemp: batTemp,
            fans: fans,
            systemTotalWatts: sysWatts,
            dcInVoltage: vd0r,
            dcInCurrent: id0r,
            busVoltage: vp0r,
            batteryVoltage: smartBat.voltageV,
            batteryCurrent: smartBat.currentA,
            adapterVoltage: smartBat.adapterVoltageV
        )
    }

    /// Reads a single SMC key decoded to `Double`, or `nil` if unavailable.
    public func readKey(_ key: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        guard ensureConnectionLocked() else { return nil }
        return readKeyValueLocked(key)
    }

    /// Reads the number of physical fans reported by AppleSMC (`FNum`).
    public func readFanCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard ensureConnectionLocked(), let raw = readKeyValueLocked("FNum") else { return 0 }
        return min(8, max(0, Int(round(raw))))
    }

    /// Reads the safe hardware `[minRpm, maxRpm]` bounds for a specific fan directly from AppleSMC.
    public func readHardwareFanRange(fanIndex: Int) -> (minRpm: Int, maxRpm: Int)? {
        guard fanIndex >= 0, fanIndex < 8 else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard ensureConnectionLocked() else { return nil }
        guard let minVal = readKeyValueLocked("F\(fanIndex)Mn"),
              let maxVal = readKeyValueLocked("F\(fanIndex)Mx") else {
            return nil
        }
        let minRpm = max(0, Int(round(minVal)))
        let maxRpm = max(minRpm + 200, Int(round(maxVal)))
        return (minRpm, maxRpm)
    }

    /// Attempts to write a manual target RPM for a specific fan via AppleSMC.
    /// Supports both Apple Silicon (`Ftst` unlock + `F{i}Md = 1` + `F{i}Tg`) and Intel (`FS! ` + `F{i}Tg`).
    /// Never calls `sudo`; cleanly returns `.failure(.requiresPrivilege)` if kernel denies write access.
    public func writeFanTarget(fanIndex: Int, targetRpm: Int) -> Result<Void, SMCWriteStatus> {
        guard fanIndex >= 0, fanIndex < 8 else { return .failure(.unsupported) }

        lock.lock()
        defer { lock.unlock() }

        guard ensureConnectionLocked() else {
            return .failure(.unsupported)
        }

        // 0. Apple Silicon (M1/M2/M3/M4): unlock thermalmonitord fan test/manual override (`Ftst` = 1) when key exists
        if let ftstInfo = getKeyInfoLocked("Ftst") {
            let currentFtst = Int(round(readKeyValueLocked("Ftst") ?? 0))
            if currentFtst != 1 {
                let unlockStatus = writeScalarLocked(key: "Ftst", info: ftstInfo, value: 1.0)
                if case .failure(let err) = unlockStatus {
                    return .failure(err)
                }
            }
        }

        // 1. Switch fan mode to manual (`F{i}Md` = 1 on Apple Silicon, fallback to `FS! ` bitmask on Intel)
        let modeKey = "F\(fanIndex)Md"
        if let modeInfo = getKeyInfoLocked(modeKey) {
            let modeStatus = writeScalarLocked(key: modeKey, info: modeInfo, value: 1.0)
            if case .failure(let err) = modeStatus {
                return .failure(err)
            }
        } else if let forceInfo = getKeyInfoLocked("FS! ") {
            let currentMask = Int(readKeyValueLocked("FS! ") ?? 0)
            let newMask = currentMask | (1 << fanIndex)
            let forceStatus = writeScalarLocked(key: "FS! ", info: forceInfo, value: Double(newMask))
            if case .failure(let err) = forceStatus {
                return .failure(err)
            }
        }

        // 2. Write target RPM (`F{i}Tg`), safely clamped to hardware bounds when readable
        var safeTarget = max(0, targetRpm)
        if let minVal = readKeyValueLocked("F\(fanIndex)Mn"),
           let maxVal = readKeyValueLocked("F\(fanIndex)Mx") {
            let lo = max(0, Int(round(minVal)))
            let hi = max(lo + 200, Int(round(maxVal)))
            safeTarget = min(hi, max(lo, safeTarget))
        }

        let targetKey = "F\(fanIndex)Tg"
        guard let targetInfo = getKeyInfoLocked(targetKey) else {
            return .failure(.unsupported)
        }
        return writeScalarLocked(key: targetKey, info: targetInfo, value: Double(safeTarget))
    }

    /// Attempts to return a specific fan to macOS automatic thermal control.
    /// Never calls `sudo`; cleanly reports `.requiresPrivilege` when denied.
    public func resetFanAuto(fanIndex: Int) -> Result<Void, SMCWriteStatus> {
        guard fanIndex >= 0, fanIndex < 8 else { return .failure(.unsupported) }

        lock.lock()
        defer { lock.unlock() }

        guard ensureConnectionLocked() else {
            return .failure(.unsupported)
        }

        var result: Result<Void, SMCWriteStatus> = .failure(.unsupported)
        let modeKey = "F\(fanIndex)Md"
        if let modeInfo = getKeyInfoLocked(modeKey) {
            result = writeScalarLocked(key: modeKey, info: modeInfo, value: 0.0)
        } else if let forceInfo = getKeyInfoLocked("FS! ") {
            let currentMask = Int(readKeyValueLocked("FS! ") ?? 0)
            let newMask = currentMask & ~(1 << fanIndex)
            result = writeScalarLocked(key: "FS! ", info: forceInfo, value: Double(newMask))
        }
        return result
    }

    /// Returns all detected fans to macOS automatic thermal control and clears Apple Silicon `Ftst` unlock.
    public func resetAllFansAuto() -> Result<Void, SMCWriteStatus> {
        lock.lock()
        defer { lock.unlock() }

        guard ensureConnectionLocked() else {
            return .failure(.unsupported)
        }

        let count = min(8, max(1, Int(round(readKeyValueLocked("FNum") ?? 1))))
        var lastError: SMCWriteStatus?

        for i in 0..<count {
            let modeKey = "F\(i)Md"
            if let modeInfo = getKeyInfoLocked(modeKey) {
                if case .failure(let err) = writeScalarLocked(key: modeKey, info: modeInfo, value: 0.0) {
                    lastError = err
                }
            }
        }
        if let forceInfo = getKeyInfoLocked("FS! ") {
            if case .failure(let err) = writeScalarLocked(key: "FS! ", info: forceInfo, value: 0.0) {
                lastError = err
            }
        }
        if let ftstInfo = getKeyInfoLocked("Ftst") {
            if case .failure(let err) = writeScalarLocked(key: "Ftst", info: ftstInfo, value: 0.0) {
                lastError = err
            }
        }

        if let lastError {
            return .failure(lastError)
        }
        return .success(())
    }

    // MARK: - Internal SMC Connection & Read/Write (Caller Holds Lock)

    private func ensureConnectionLocked() -> Bool {
        if connection != 0 { return true }
        if attemptedOpen { return false }
        attemptedOpen = true

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard kr == KERN_SUCCESS, conn != 0 else { return false }

        connection = conn
        return true
    }

    private func ensureFanMetaLocked() -> [CachedFanStaticMeta] {
        if let cached = cachedFanMeta {
            return cached
        }
        guard let rawCount = readKeyValueLocked("FNum") else {
            cachedFanMeta = []
            return []
        }
        let fanCount = min(4, max(0, Int(round(rawCount))))
        guard fanCount > 0 else {
            cachedFanMeta = []
            return []
        }

        var meta: [CachedFanStaticMeta] = []
        meta.reserveCapacity(fanCount)
        for i in 0..<fanCount {
            let minRpm = max(0, Int(round(readKeyValueLocked("F\(i)Mn") ?? 1000)))
            let maxRpmRaw = Int(round(readKeyValueLocked("F\(i)Mx") ?? 5200))
            let maxRpm = max(minRpm + 500, maxRpmRaw)
            meta.append(CachedFanStaticMeta(
                id: i,
                minRpm: minRpm,
                maxRpm: maxRpm,
                actualKey: "F\(i)Ac",
                targetKey: "F\(i)Tg",
                modeKey: "F\(i)Md"
            ))
        }
        cachedFanMeta = meta
        return meta
    }

    private func readFansLocked(detailed: Bool) -> [FanMetrics] {
        let metaList = ensureFanMetaLocked()
        guard !metaList.isEmpty else { return [] }

        var results: [FanMetrics] = []
        results.reserveCapacity(metaList.count)
        let fanCount = metaList.count

        for meta in metaList {
            let current = max(0, Int(round(readKeyValueLocked(meta.actualKey) ?? 0)))
            let mode: FanControlMode
            let targetRpm: Int?

            if detailed {
                let modeVal = Int(round(readKeyValueLocked(meta.modeKey) ?? 0))
                mode = modeVal == 1 ? .manual : .auto
                targetRpm = mode == .manual
                    ? readKeyValueLocked(meta.targetKey).map { max(0, Int(round($0))) }
                    : nil
                cachedFanDynamicState[meta.id] = (mode: mode, targetRpm: targetRpm)
            } else if let prev = cachedFanDynamicState[meta.id] {
                mode = prev.mode
                targetRpm = prev.targetRpm
            } else {
                mode = .auto
                targetRpm = nil
            }

            let name: String = switch fanCount {
            case 1: L("机身风扇", "System Fan")
            case 2: meta.id == 0 ? L("左风扇", "Left Fan") : L("右风扇", "Right Fan")
            default: L("风扇 \(meta.id + 1)", "Fan \(meta.id + 1)")
            }

            results.append(FanMetrics(
                id: meta.id,
                name: name,
                currentRpm: current,
                minRpm: meta.minRpm,
                maxRpm: meta.maxRpm,
                targetRpm: targetRpm,
                mode: mode
            ))
        }
        return results
    }

    private func readFirstValidTempLocked(group: String, keys: [String]) -> Double? {
        if let cached = winningTempKeyCache[group] {
            switch cached {
            case .unavailable:
                return nil
            case .key(let winner):
                if let value = readKeyValueLocked(winner), value > 5.0, value < 125.0 {
                    return Self.round1(value)
                }
                return nil
            }
        }
        for key in keys {
            if let value = readKeyValueLocked(key), value > 5.0, value < 125.0 {
                winningTempKeyCache[group] = .key(key)
                return Self.round1(value)
            }
        }
        winningTempKeyCache[group] = .unavailable
        return nil
    }

    private func readKeyValueLocked(_ keyName: String) -> Double? {
        guard let info = getKeyInfoLocked(keyName), info.dataSize > 0, info.dataSize <= 32 else {
            return nil
        }

        let keyCode = Self.fourCC(keyName)
        var input = [UInt8](repeating: 0, count: Self.smcStructSize)
        var output = [UInt8](repeating: 0, count: Self.smcStructSize)

        Self.writeUInt32(&input, offset: Self.offsetKey, value: keyCode)
        Self.writeUInt32(&input, offset: Self.offsetDataSize, value: info.dataSize)
        input[Self.offsetData8] = Self.cmdReadKey

        var outputSize = Self.smcStructSize
        let kr = IOConnectCallStructMethod(
            connection,
            Self.selectorHandleYPCEvent,
            &input,
            Self.smcStructSize,
            &output,
            &outputSize
        )
        guard kr == KERN_SUCCESS, output[Self.offsetResult] == 0 else {
            return nil
        }

        let payload = Array(output[Self.offsetBytes..<(Self.offsetBytes + Int(info.dataSize))])
        return Self.decodeValue(bytes: payload, dataType: info.dataType)
    }

    private func getKeyInfoLocked(_ keyName: String) -> KeyInfo? {
        let keyCode = Self.fourCC(keyName)
        if let cached = keyInfoCache[keyCode] {
            switch cached {
            case .found(let info): return info
            case .missing: return nil
            }
        }

        var input = [UInt8](repeating: 0, count: Self.smcStructSize)
        var output = [UInt8](repeating: 0, count: Self.smcStructSize)

        Self.writeUInt32(&input, offset: Self.offsetKey, value: keyCode)
        input[Self.offsetData8] = Self.cmdGetKeyInfo

        var outputSize = Self.smcStructSize
        let kr = IOConnectCallStructMethod(
            connection,
            Self.selectorHandleYPCEvent,
            &input,
            Self.smcStructSize,
            &output,
            &outputSize
        )

        guard kr == KERN_SUCCESS, output[Self.offsetResult] == 0 else {
            keyInfoCache[keyCode] = .missing
            return nil
        }

        let dataSize = Self.readUInt32(output, offset: Self.offsetDataSize)
        let dataType = Self.readUInt32(output, offset: Self.offsetDataType)
        guard dataSize > 0, dataSize <= 32 else {
            keyInfoCache[keyCode] = .missing
            return nil
        }

        let info = KeyInfo(dataSize: dataSize, dataType: dataType)
        keyInfoCache[keyCode] = .found(info)
        return info
    }

    private func writeScalarLocked(key: String, info: KeyInfo, value: Double) -> Result<Void, SMCWriteStatus> {
        guard let encoded = Self.encodeValue(value, dataType: info.dataType, expectedSize: Int(info.dataSize)) else {
            return .failure(.unsupported)
        }

        var input = [UInt8](repeating: 0, count: Self.smcStructSize)
        var output = [UInt8](repeating: 0, count: Self.smcStructSize)

        Self.writeUInt32(&input, offset: Self.offsetKey, value: Self.fourCC(key))
        Self.writeUInt32(&input, offset: Self.offsetDataSize, value: info.dataSize)
        input[Self.offsetData8] = Self.cmdWriteKey

        for i in 0..<min(encoded.count, 32) {
            input[Self.offsetBytes + i] = encoded[i]
        }

        var outputSize = Self.smcStructSize
        let kr = IOConnectCallStructMethod(
            connection,
            Self.selectorHandleYPCEvent,
            &input,
            Self.smcStructSize,
            &output,
            &outputSize
        )

        if kr == kIOReturnNotPrivileged || kr == kIOReturnNotPermitted {
            return .failure(.requiresPrivilege)
        }
        guard kr == KERN_SUCCESS else {
            return .failure(.unsupported)
        }

        let smcResult = output[Self.offsetResult]
        if smcResult == 0 {
            return .success(())
        }
        // AppleSMC commonly returns 0x84 / 0x85 / 0x81 when write requires elevated privileges
        if smcResult == 0x81 || smcResult == 0x84 || smcResult == 0x85 {
            return .failure(.requiresPrivilege)
        }
        return .failure(.unsupported)
    }

    // MARK: - SmartBattery Electrical Reader (Zero-Root IOKit)

    private struct SmartBatteryElectrical {
        let voltageV: Double?
        let currentA: Double?
        let adapterVoltageV: Double?
        let tempC: Double?
    }

    private static func readSmartBatteryElectrical() -> SmartBatteryElectrical {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else {
            return SmartBatteryElectrical(voltageV: nil, currentA: nil, adapterVoltageV: nil, tempC: nil)
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any],
              !dict.isEmpty else {
            return SmartBatteryElectrical(voltageV: nil, currentA: nil, adapterVoltageV: nil, tempC: nil)
        }

        var voltageV: Double?
        if let mv = dict["Voltage"] as? Int, mv > 2000, mv < 30_000 {
            voltageV = round2(Double(mv) / 1000.0)
        }

        var currentA: Double?
        if let ma = (dict["InstantAmperage"] as? Int) ?? (dict["Amperage"] as? Int) {
            let signedMa = Int(Int64(bitPattern: UInt64(bitPattern: Int64(ma))))
            let amps = Double(signedMa) / 1000.0
            if abs(amps) < 30.0 {
                currentA = round2(amps)
            }
        }

        var adapterVoltageV: Double?
        if let adapter = dict["AdapterDetails"] as? [String: Any],
           let adapterMv = adapter["AdapterVoltage"] as? Int,
           adapterMv > 3000, adapterMv < 50_000 {
            adapterVoltageV = round2(Double(adapterMv) / 1000.0)
        }

        var tempC: Double?
        if let rawTemp = dict["Temperature"] as? Int, rawTemp > 2000 {
            let c = rawTemp > 20_000 ? (Double(rawTemp) / 100.0 - 273.15) : (Double(rawTemp) / 100.0)
            if c > 0 && c < 95 {
                tempC = round1(c)
            }
        }

        return SmartBatteryElectrical(
            voltageV: voltageV,
            currentA: currentA,
            adapterVoltageV: adapterVoltageV,
            tempC: tempC
        )
    }

    // MARK: - Data Type Encoding & Decoding

    private static let typeSP78 = fourCC("sp78")
    private static let typeSP87 = fourCC("sp87")
    private static let typeFLT  = fourCC("flt ")
    private static let typeFPE2 = fourCC("fpe2")
    private static let typeUI8  = fourCC("ui8 ")
    private static let typeUI16 = fourCC("ui16")
    private static let typeUI32 = fourCC("ui32")
    private static let typeSI16 = fourCC("si16")
    private static let typeFLAG = fourCC("flag")

    internal static func decodeValue(bytes: [UInt8], dataType: UInt32) -> Double? {
        switch dataType {
        case typeSP78:
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(raw) / 256.0

        case typeSP87:
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(raw) / 128.0

        case typeFLT:
            guard bytes.count >= 4 else { return nil }
            // Apple Silicon SMC stores IEEE-754 float in little-endian order
            let leBits = UInt32(bytes[0])
                | (UInt32(bytes[1]) << 8)
                | (UInt32(bytes[2]) << 16)
                | (UInt32(bytes[3]) << 24)
            let leVal = Double(Float(bitPattern: leBits))
            if leVal.isFinite && abs(leVal) < 100_000 {
                return leVal
            }
            let beBits = (UInt32(bytes[0]) << 24)
                | (UInt32(bytes[1]) << 16)
                | (UInt32(bytes[2]) << 8)
                | UInt32(bytes[3])
            let beVal = Double(Float(bitPattern: beBits))
            return beVal.isFinite ? beVal : nil

        case typeFPE2:
            guard bytes.count >= 2 else { return nil }
            let raw = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            return Double(raw) / 4.0

        case typeUI8, typeFLAG:
            guard !bytes.isEmpty else { return nil }
            return Double(bytes[0])

        case typeUI16:
            guard bytes.count >= 2 else { return nil }
            return Double((UInt16(bytes[0]) << 8) | UInt16(bytes[1]))

        case typeSI16:
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(raw)

        case typeUI32:
            guard bytes.count >= 4 else { return nil }
            let raw = (UInt32(bytes[0]) << 24)
                | (UInt32(bytes[1]) << 16)
                | (UInt32(bytes[2]) << 8)
                | UInt32(bytes[3])
            return Double(raw)

        default:
            return nil
        }
    }

    internal static func encodeValue(_ value: Double, dataType: UInt32, expectedSize: Int) -> [UInt8]? {
        switch dataType {
        case typeFLT:
            guard expectedSize == 4 else { return nil }
            let bits = Float(value).bitPattern
            return [
                UInt8(bits & 0xFF),
                UInt8((bits >> 8) & 0xFF),
                UInt8((bits >> 16) & 0xFF),
                UInt8((bits >> 24) & 0xFF)
            ]

        case typeFPE2:
            guard expectedSize == 2 else { return nil }
            let scaled = UInt16(min(Double(UInt16.max), max(0, round(value * 4.0))))
            return [UInt8(scaled >> 8), UInt8(scaled & 0xFF)]

        case typeUI8, typeFLAG:
            guard expectedSize == 1 else { return nil }
            return [UInt8(min(255, max(0, Int(round(value)))))]

        case typeUI16:
            guard expectedSize == 2 else { return nil }
            let raw = UInt16(min(Double(UInt16.max), max(0, round(value))))
            return [UInt8(raw >> 8), UInt8(raw & 0xFF)]

        default:
            return nil
        }
    }

    // MARK: - Byte Helpers

    internal static func fourCC(_ s: String) -> UInt32 {
        var result: UInt32 = 0
        for byte in s.utf8.prefix(4) {
            result = (result << 8) | UInt32(byte)
        }
        return result
    }

    private static func writeUInt32(_ buffer: inout [UInt8], offset: Int, value: UInt32) {
        var v = value
        withUnsafeBytes(of: &v) { src in
            for i in 0..<4 {
                buffer[offset + i] = src[i]
            }
        }
    }

    private static func readUInt32(_ buffer: [UInt8], offset: Int) -> UInt32 {
        var v: UInt32 = 0
        withUnsafeMutableBytes(of: &v) { dst in
            for i in 0..<4 {
                dst[i] = buffer[offset + i]
            }
        }
        return v
    }

    private static func round1(_ value: Double) -> Double {
        (value * 10.0).rounded() / 10.0
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100.0).rounded() / 100.0
    }
}
#endif
