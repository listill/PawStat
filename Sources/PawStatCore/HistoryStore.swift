import Foundation

// MARK: - HistoryRange (Multi-Resolution up to 30 Days)

public enum HistoryRange: String, CaseIterable, Identifiable, Codable, Sendable {
    case oneMinute = "1M"
    case oneHour = "1H"
    case twentyFourHours = "24H"
    case sevenDays = "7D"
    case thirtyDays = "30D"

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .oneMinute: return L("1分", "1M")
        case .oneHour: return L("1时", "1H")
        case .twentyFourHours: return L("24时", "24H")
        case .sevenDays: return L("7天", "7D")
        case .thirtyDays: return L("30天", "30D")
        }
    }

    /// Width of each aggregated time bucket in seconds.
    public var bucketSeconds: TimeInterval {
        switch self {
        case .oneMinute: return 1
        case .oneHour: return 60
        case .twentyFourHours: return 1_800       // 30 minutes
        case .sevenDays: return 10_800            // 3 hours
        case .thirtyDays: return 43_200           // 12 hours
        }
    }

    /// Maximum number of retained buckets for this tier.
    public var maxPoints: Int {
        switch self {
        case .oneMinute: return 60                // 60 * 1s = 1 minute
        case .oneHour: return 60                  // 60 * 1m = 1 hour
        case .twentyFourHours: return 48          // 48 * 30m = 24 hours
        case .sevenDays: return 56                // 56 * 3h = 7 days
        case .thirtyDays: return 60               // 60 * 12h = 30 days
        }
    }

    /// Total time span covered by this range in seconds.
    public var totalSpanSeconds: TimeInterval {
        bucketSeconds * Double(maxPoints)
    }

    internal var bucketWidthInt64: Int64 {
        max(1, Int64(bucketSeconds))
    }
}

// MARK: - HistorySample (Aggregated Bucket Payload)

public struct HistorySample: Codable, Sendable, Equatable, Identifiable {
    public var id: Int64 { timestamp }

    /// Bucket start timestamp in Unix epoch seconds.
    public let timestamp: Int64
    public var cpuPercent: Double
    public var cpuSystemPercent: Double
    public var gpuPercent: Double
    public var memoryPercent: Double
    public var socCelsius: Double
    public var totalWatts: Double
    public var netRxKBps: Double
    public var netTxKBps: Double
    public var batteryPercent: Double
    public var loadAvg1m: Double
    public var sampleCount: Int

    public init(
        timestamp: Int64,
        cpuPercent: Double,
        cpuSystemPercent: Double,
        gpuPercent: Double,
        memoryPercent: Double,
        socCelsius: Double,
        totalWatts: Double,
        netRxKBps: Double,
        netTxKBps: Double,
        batteryPercent: Double,
        loadAvg1m: Double,
        sampleCount: Int = 1
    ) {
        self.timestamp = timestamp
        self.cpuPercent = cpuPercent
        self.cpuSystemPercent = cpuSystemPercent
        self.gpuPercent = gpuPercent
        self.memoryPercent = memoryPercent
        self.socCelsius = socCelsius
        self.totalWatts = totalWatts
        self.netRxKBps = netRxKBps
        self.netTxKBps = netTxKBps
        self.batteryPercent = batteryPercent
        self.loadAvg1m = loadAvg1m
        self.sampleCount = max(1, sampleCount)
    }

    /// Creates a single-sample bucket from a raw `PawStatSnapshot`.
    internal static func from(snapshot: PawStatSnapshot, bucketStart: Int64) -> HistorySample {
        let memPercent: Double = {
            guard snapshot.memory.totalBytes > 0 else { return 0 }
            let raw = (Double(snapshot.memory.usedBytes) / Double(snapshot.memory.totalBytes)) * 100.0
            return min(100.0, max(0.0, raw))
        }()
        let rxKBps = Double(snapshot.network.rxBytesPerSec) / 1024.0
        let txKBps = Double(snapshot.network.txBytesPerSec) / 1024.0
        let batPercent = Double(snapshot.battery?.chargePercent ?? 0)

        return HistorySample(
            timestamp: bucketStart,
            cpuPercent: snapshot.cpu.totalPercent,
            cpuSystemPercent: snapshot.cpu.systemPercent,
            gpuPercent: snapshot.gpu.utilizationPercent,
            memoryPercent: memPercent,
            socCelsius: snapshot.thermal.socCelsius,
            totalWatts: snapshot.power.totalWatts,
            netRxKBps: rxKBps,
            netTxKBps: txKBps,
            batteryPercent: batPercent,
            loadAvg1m: snapshot.cpu.loadAverage1m,
            sampleCount: 1
        )
    }

    /// Merges an incoming observation into this bucket using numerically stable
    /// Welford incremental running averages.
    internal mutating func merge(_ incoming: HistorySample) {
        let nextCount = sampleCount + 1
        let invN = 1.0 / Double(nextCount)

        cpuPercent += (incoming.cpuPercent - cpuPercent) * invN
        cpuSystemPercent += (incoming.cpuSystemPercent - cpuSystemPercent) * invN
        gpuPercent += (incoming.gpuPercent - gpuPercent) * invN
        memoryPercent += (incoming.memoryPercent - memoryPercent) * invN
        socCelsius += (incoming.socCelsius - socCelsius) * invN
        totalWatts += (incoming.totalWatts - totalWatts) * invN
        netRxKBps += (incoming.netRxKBps - netRxKBps) * invN
        netTxKBps += (incoming.netTxKBps - netTxKBps) * invN
        batteryPercent += (incoming.batteryPercent - batteryPercent) * invN
        loadAvg1m += (incoming.loadAvg1m - loadAvg1m) * invN
        sampleCount = nextCount
    }
}

// MARK: - Persistence Envelope

private struct PersistedHistoryEnvelope: Codable {
    let schemaVersion: Int
    let savedAt: Int64
    let ranges: [String: [HistorySample]]
}

// MARK: - TelemetryHistoryStore

internal extension FileManager {
    /// Cross-platform `Application Support/PawStat` directory compatible with macOS 14+ and iOS/iPadOS 16.0+.
    static var pawStatApplicationSupportDirectory: URL {
        let fm = FileManager.default
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return appSupport.appendingPathComponent("PawStat", isDirectory: true)
        }
        #if os(macOS)
        return fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("PawStat", isDirectory: true)
        #else
        return fm.temporaryDirectory.appendingPathComponent("PawStat", isDirectory: true)
        #endif
    }
}

/// Zero-root, thread-safe, persistent multi-resolution hardware telemetry history store.
/// Retains up to 30 full days across 5 downsampled resolutions (`1M`, `1H`, `24H`, `7D`, `30D`)
/// and debounces disk persistence every 20 seconds.
public final class TelemetryHistoryStore: @unchecked Sendable {
    public static let currentSchemaVersion: Int = 1
    public static let defaultPersistenceDebounceSeconds: TimeInterval = 20.0

    public static var defaultStorageURL: URL {
        FileManager.pawStatApplicationSupportDirectory
            .appendingPathComponent("telemetry_history_v1.json", isDirectory: false)
    }

    public let storageURL: URL
    private let persistenceDebounceSeconds: TimeInterval
    private let lock = NSLock()
    private var bucketsByRange: [HistoryRange: [HistorySample]] = [:]
    private var lastSavedWallTime: Date = Date()
    private var isDirty: Bool = false

    public init(
        storageURL: URL? = nil,
        persistenceDebounceSeconds: TimeInterval = TelemetryHistoryStore.defaultPersistenceDebounceSeconds
    ) {
        self.storageURL = storageURL ?? Self.defaultStorageURL
        self.persistenceDebounceSeconds = max(0, persistenceDebounceSeconds)

        for range in HistoryRange.allCases {
            self.bucketsByRange[range] = []
        }

        loadFromDiskIfAvailable()
    }

    /// Records a telemetry snapshot into all 5 multi-resolution buckets, prunes expired
    /// buckets beyond each tier's retention window (up to 30 days), and triggers debounced
    /// disk persistence every 20 seconds.
    public func record(snapshot: PawStatSnapshot) {
        let safeTimestamp = max(0, snapshot.timestamp)
        var payloadToPersist: PersistedHistoryEnvelope?

        lock.lock()
        for range in HistoryRange.allCases {
            let width = range.bucketWidthInt64
            let bucketStart = (safeTimestamp / width) * width
            let incoming = HistorySample.from(snapshot: snapshot, bucketStart: bucketStart)
            upsert(incoming, into: range)
        }
        isDirty = true

        let now = Date()
        if now.timeIntervalSince(lastSavedWallTime) >= persistenceDebounceSeconds {
            payloadToPersist = makeEnvelopeLocked(now: now)
            lastSavedWallTime = now
            isDirty = false
        }
        lock.unlock()

        if let payload = payloadToPersist {
            writeEnvelopeToDisk(payload)
        }
    }

    /// Immediately persists the current history state to disk.
    /// Gracefully ignores filesystem or sandbox errors without crashing.
    public func saveNow() {
        lock.lock()
        let now = Date()
        let payload = makeEnvelopeLocked(now: now)
        lastSavedWallTime = now
        isDirty = false
        lock.unlock()

        writeEnvelopeToDisk(payload)
    }

    /// Returns ordered (oldest to newest) aggregated samples for the given range.
    public func samples(for range: HistoryRange) -> [HistorySample] {
        lock.lock()
        let copy = bucketsByRange[range] ?? []
        lock.unlock()
        return copy
    }

    /// Returns the most recent aggregated bucket for the given range, if any.
    public func latestSample(for range: HistoryRange) -> HistorySample? {
        lock.lock()
        let latest = bucketsByRange[range]?.last
        lock.unlock()
        return latest
    }

    /// Extracts an ordered numeric series for a given metric key path across a range.
    public func values(for range: HistoryRange, metric: KeyPath<HistorySample, Double>) -> [Double] {
        let list = samples(for: range)
        return list.map { $0[keyPath: metric] }
    }

    /// Computes summary statistics `(avg, max, min, count)` for a given metric across a range.
    public func summary(
        for range: HistoryRange,
        metric: KeyPath<HistorySample, Double>
    ) -> (avg: Double, max: Double, min: Double, count: Int) {
        let list = samples(for: range)
        guard !list.isEmpty else {
            return (avg: 0, max: 0, min: 0, count: 0)
        }

        var sum = 0.0
        var maxVal = -Double.greatestFiniteMagnitude
        var minVal = Double.greatestFiniteMagnitude

        for sample in list {
            let value = sample[keyPath: metric]
            sum += value
            if value > maxVal { maxVal = value }
            if value < minVal { minVal = value }
        }

        return (
            avg: sum / Double(list.count),
            max: maxVal,
            min: minVal,
            count: list.count
        )
    }

    /// Clears all in-memory history buckets (optionally persisting the cleared state).
    public func clear(persist: Bool = false) {
        lock.lock()
        for range in HistoryRange.allCases {
            bucketsByRange[range] = []
        }
        isDirty = true
        lock.unlock()

        if persist {
            saveNow()
        }
    }

    // MARK: - Internal Bucket Maintenance (Caller Holds Lock)

    private func upsert(_ incoming: HistorySample, into range: HistoryRange) {
        var list = bucketsByRange[range] ?? []
        let width = range.bucketWidthInt64
        let maxPoints = range.maxPoints

        if let last = list.last {
            if incoming.timestamp == last.timestamp {
                list[list.count - 1].merge(incoming)
            } else if incoming.timestamp > last.timestamp {
                list.append(incoming)
            } else {
                // Out-of-order sample: ignore if older than the current retention horizon.
                let oldestAllowed = last.timestamp - Int64(maxPoints - 1) * width
                guard incoming.timestamp >= oldestAllowed else {
                    return
                }
                if let existingIdx = list.lastIndex(where: { $0.timestamp == incoming.timestamp }) {
                    list[existingIdx].merge(incoming)
                } else {
                    let insertIdx = list.firstIndex(where: { $0.timestamp > incoming.timestamp }) ?? list.endIndex
                    list.insert(incoming, at: insertIdx)
                }
            }
        } else {
            list.append(incoming)
        }

        prune(&list, range: range)
        bucketsByRange[range] = list
    }

    private func prune(_ list: inout [HistorySample], range: HistoryRange) {
        guard let latest = list.last else { return }
        let width = range.bucketWidthInt64
        let maxPoints = range.maxPoints
        let oldestAllowed = latest.timestamp - Int64(maxPoints - 1) * width

        if let firstValidIdx = list.firstIndex(where: { $0.timestamp >= oldestAllowed }), firstValidIdx > 0 {
            list.removeFirst(firstValidIdx)
        }
        if list.count > maxPoints {
            list.removeFirst(list.count - maxPoints)
        }
    }

    // MARK: - Disk I/O (Graceful, Non-Throwing)

    private func makeEnvelopeLocked(now: Date) -> PersistedHistoryEnvelope {
        var encodedRanges: [String: [HistorySample]] = [:]
        encodedRanges.reserveCapacity(HistoryRange.allCases.count)
        for range in HistoryRange.allCases {
            encodedRanges[range.rawValue] = bucketsByRange[range] ?? []
        }
        return PersistedHistoryEnvelope(
            schemaVersion: Self.currentSchemaVersion,
            savedAt: Int64(now.timeIntervalSince1970),
            ranges: encodedRanges
        )
    }

    private func loadFromDiskIfAvailable() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path) else { return }

        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            let envelope = try decoder.decode(PersistedHistoryEnvelope.self, from: data)

            lock.lock()
            for range in HistoryRange.allCases {
                var loaded = envelope.ranges[range.rawValue] ?? []
                loaded.sort { $0.timestamp < $1.timestamp }
                prune(&loaded, range: range)
                bucketsByRange[range] = loaded
            }
            isDirty = false
            lock.unlock()
        } catch {
            // Gracefully recover from corrupt/unreadable/sandbox-blocked files by starting fresh.
        }
    }

    private func writeEnvelopeToDisk(_ envelope: PersistedHistoryEnvelope) {
        do {
            let fm = FileManager.default
            let parentDir = storageURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: parentDir.path) {
                try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(envelope)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Gracefully handle sandbox/read-only disk errors without crashing.
        }
    }
}
