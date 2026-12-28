import Foundation

// MARK: - Feature 1: Custom Process Rules & Custom Pet Bubble Quotes

public typealias HistoryStore = TelemetryHistoryStore

public enum AIAppCategory: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case coding
    case agent
    case llm
    case build
    case container
    case creative
    case media
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .coding: return L("写码开发", "Coding")
        case .agent: return L("AI 代理", "AI Agent")
        case .llm: return L("本地模型", "Local LLM")
        case .build: return L("编译构建", "Build")
        case .container: return L("容器运维", "Containers")
        case .creative: return L("创意设计", "Creative")
        case .media: return L("影音渲染", "Media Render")
        case .custom: return L("自定义", "Custom")
        }
    }
}

public struct CustomProcessRule: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var keyword: String
    public var displayName: String
    public var category: AIAppCategory
    public var targetState: PetActivityState
    public var customBubbleText: String?
    public var minCPUPercent: Double
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        keyword: String,
        displayName: String,
        category: AIAppCategory = .custom,
        targetState: PetActivityState = .aiCoding,
        customBubbleText: String? = nil,
        minCPUPercent: Double = 5.0,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.keyword = keyword
        self.displayName = displayName
        self.category = category
        self.targetState = targetState
        self.customBubbleText = customBubbleText
        self.minCPUPercent = max(0.0, minCPUPercent)
        self.isEnabled = isEnabled
    }
}

public struct CustomPetQuote: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    /// `nil` means random idle / any state wildcard quote.
    public var triggerState: PetActivityState?
    public var text: String
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        triggerState: PetActivityState? = nil,
        text: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.triggerState = triggerState
        self.text = text
        self.isEnabled = isEnabled
    }
}

public struct CustomAutomationConfig: Codable, Sendable, Equatable {
    public var processRules: [CustomProcessRule]
    public var petQuotes: [CustomPetQuote]

    public init(
        processRules: [CustomProcessRule] = [],
        petQuotes: [CustomPetQuote] = []
    ) {
        self.processRules = processRules
        self.petQuotes = petQuotes
    }

    private enum CodingKeys: String, CodingKey {
        case processRules, petQuotes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.processRules = try c.decodeIfPresent([CustomProcessRule].self, forKey: .processRules) ?? []
        self.petQuotes = try c.decodeIfPresent([CustomPetQuote].self, forKey: .petQuotes) ?? []
    }

    public static let defaultConfig = CustomAutomationConfig()

    /// Ready-to-add inspiration presets users can enable with one click in the Guardian tab.
    public static var sampleProcessRulePresets: [CustomProcessRule] {
        [
            CustomProcessRule(
                id: "preset_blender",
                keyword: "blender",
                displayName: "Blender 3D",
                category: .creative,
                targetState: .heavyBuild,
                customBubbleText: L("Blender 正在全力渲染，我去帮你盯着温度！", "Blender is rendering at full throttle — I'll watch the temps for you!"),
                minCPUPercent: 8.0
            ),
            CustomProcessRule(
                id: "preset_finalcut",
                keyword: "final cut",
                displayName: "Final Cut Pro",
                category: .media,
                targetState: .heavyBuild,
                customBubbleText: L("剪辑导出中，喝口热茶等片子出炉～", "Exporting your edit — grab some hot tea while it renders!"),
                minCPUPercent: 8.0
            ),
            CustomProcessRule(
                id: "preset_python",
                keyword: "python",
                displayName: L("Python 训练脚本", "Python Training"),
                category: .llm,
                targetState: .localLLM,
                customBubbleText: L("Python 正在跑任务，芯片火力全开中！", "Python job running — Apple Silicon is firing on all cylinders!"),
                minCPUPercent: 15.0
            )
        ]
    }

    /// Resolves the highest-priority custom bubble text for the current active apps & pet state:
    /// 1) Enabled `CustomProcessRule` matched by a working `ActiveAIApp` with non-empty `customBubbleText`
    /// 2) Enabled `CustomPetQuote` matching `triggerState == state`
    /// 3) Enabled wildcard `CustomPetQuote` (`triggerState == nil`)
    public func matchingBubble(
        for activeApps: [ActiveAIApp],
        state: PetActivityState,
        seed: Int = 0
    ) -> String? {
        for rule in processRules where rule.isEnabled {
            guard let bubble = rule.customBubbleText?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !bubble.isEmpty else { continue }
            let kw = rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let ruleAppId = "custom_\(rule.id)"
            let matched = activeApps.contains { app in
                guard app.isWorking else { return false }
                if app.id == ruleAppId { return true }
                if app.displayName.caseInsensitiveCompare(rule.displayName) == .orderedSame { return true }
                if !kw.isEmpty && (app.id.lowercased().contains(kw) || app.displayName.lowercased().contains(kw)) {
                    return true
                }
                return false
            }
            if matched {
                return bubble
            }
        }

        let exactQuotes = petQuotes.filter { quote in
            quote.isEnabled
                && quote.triggerState == state
                && !quote.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !exactQuotes.isEmpty {
            let idx = abs(seed) % exactQuotes.count
            return exactQuotes[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let wildcardQuotes = petQuotes.filter { quote in
            quote.isEnabled
                && quote.triggerState == nil
                && !quote.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !wildcardQuotes.isEmpty {
            let idx = abs(seed) % wildcardQuotes.count
            return wildcardQuotes[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return nil
    }

    /// Returns the custom `PetActivityState` override when a custom process rule matches an actively working app.
    public func preferredActivityState(for activeApps: [ActiveAIApp]) -> PetActivityState? {
        for rule in processRules where rule.isEnabled {
            let ruleAppId = "custom_\(rule.id)"
            if activeApps.contains(where: { $0.isWorking && $0.id == ruleAppId }) {
                return rule.targetState
            }
        }
        return nil
    }
}

/// Thread-safe JSON persistence for `CustomAutomationConfig`.
public final class CustomAutomationStore: @unchecked Sendable {
    public static var defaultStorageURL: URL {
        FileManager.pawStatApplicationSupportDirectory
            .appendingPathComponent("custom_automation_v1.json", isDirectory: false)
    }

    public let storageURL: URL
    private let lock = NSLock()

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL
    }

    public func load() -> CustomAutomationConfig {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode(CustomAutomationConfig.self, from: data) else {
            return .defaultConfig
        }
        return decoded
    }

    public func save(_ config: CustomAutomationConfig) {
        lock.lock()
        defer { lock.unlock() }
        do {
            try FileManager.default.createDirectory(
                at: storageURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(config)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Degrade gracefully without crashing in restricted sandboxes
        }
    }
}

// MARK: - Feature 2: 30-Day Monthly Battle Report Data Model

public struct DailyActivityBucket: Codable, Sendable, Equatable, Identifiable {
    public var id: String { dateLabel }
    public let dateLabel: String
    public let hours: Double
    public let kwh: Double
    public let peakWatts: Double

    public init(dateLabel: String, hours: Double, kwh: Double, peakWatts: Double) {
        self.dateLabel = dateLabel
        self.hours = hours
        self.kwh = kwh
        self.peakWatts = peakWatts
    }
}

public struct MonthlyBattleReport: Codable, Sendable, Equatable {
    public let petName: String
    public let hostName: String
    public let chipName: String
    public let periodLabel: String
    public let activeDays: Int
    public let totalCompanionHours: Double
    public let aiCodingHours: Double
    public let totalKwh: Double
    public let estimatedCostCNY: Double
    public let peakWatts: Double
    public let averageWatts: Double
    public let peakSocCelsius: Double
    public let topAppName: String
    public let petLevel: Int
    public let petRankTitle: String
    public let dailyBuckets: [DailyActivityBucket]
    public let highlights: [String]
    public let generatedAt: Date

    public init(
        petName: String,
        hostName: String,
        chipName: String,
        periodLabel: String,
        activeDays: Int,
        totalCompanionHours: Double,
        aiCodingHours: Double,
        totalKwh: Double,
        estimatedCostCNY: Double,
        peakWatts: Double,
        averageWatts: Double,
        peakSocCelsius: Double,
        topAppName: String,
        petLevel: Int,
        petRankTitle: String,
        dailyBuckets: [DailyActivityBucket],
        highlights: [String],
        generatedAt: Date = Date()
    ) {
        self.petName = petName
        self.hostName = hostName
        self.chipName = chipName
        self.periodLabel = periodLabel
        self.activeDays = activeDays
        self.totalCompanionHours = totalCompanionHours
        self.aiCodingHours = aiCodingHours
        self.totalKwh = totalKwh
        self.estimatedCostCNY = estimatedCostCNY
        self.peakWatts = peakWatts
        self.averageWatts = averageWatts
        self.peakSocCelsius = peakSocCelsius
        self.topAppName = topAppName
        self.petLevel = petLevel
        self.petRankTitle = petRankTitle
        self.dailyBuckets = dailyBuckets
        self.highlights = highlights
        self.generatedAt = generatedAt
    }

    public static func build(
        from store: HistoryStore,
        life: PetLifeState,
        genome: PetGenome,
        snapshot: PawStatSnapshot,
        electricityPrice: Double = 0.62,
        now: Date = Date()
    ) -> MonthlyBattleReport {
        let calendar = Calendar.current
        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "MM/dd"

        // Prefer 30D multi-resolution samples; fall back cleanly to 7D -> 24H -> 1H -> 1M
        let chosenRange: HistoryRange = {
            if !store.samples(for: .thirtyDays).isEmpty { return .thirtyDays }
            if !store.samples(for: .sevenDays).isEmpty { return .sevenDays }
            if !store.samples(for: .twentyFourHours).isEmpty { return .twentyFourHours }
            if !store.samples(for: .oneHour).isEmpty { return .oneHour }
            return .oneMinute
        }()

        let rawSamples = store.samples(for: chosenRange)
        let bucketHours = max(1.0 / 3600.0, chosenRange.bucketSeconds / 3600.0)

        struct DayAccumulator {
            var dayStart: Date
            var hours: Double = 0
            var kwh: Double = 0
            var peakWatts: Double = 0
            var wattSum: Double = 0
            var wattCount: Int = 0
            var peakTemp: Double = 0
        }

        var byDay: [Date: DayAccumulator] = [:]
        for sample in rawSamples {
            let date = Date(timeIntervalSince1970: TimeInterval(sample.timestamp))
            let dayStart = calendar.startOfDay(for: date)
            var acc = byDay[dayStart] ?? DayAccumulator(dayStart: dayStart)
            let clampedHours = min(24.0 - acc.hours, bucketHours)
            if clampedHours > 0 {
                acc.hours += clampedHours
                acc.kwh += (max(0, sample.totalWatts) / 1000.0) * clampedHours
            }
            acc.peakWatts = max(acc.peakWatts, sample.totalWatts)
            acc.wattSum += max(0, sample.totalWatts)
            acc.wattCount += 1
            acc.peakTemp = max(acc.peakTemp, sample.socCelsius)
            byDay[dayStart] = acc
        }

        // Guarantee at least today's live bucket on freshly installed Macs
        if byDay.isEmpty {
            let todayStart = calendar.startOfDay(for: now)
            let liveHours = max(0.25, Double(life.totalCompanionMinutes) / 60.0)
            let liveKwh = max(snapshot.power.todayKwh, (snapshot.power.totalWatts / 1000.0) * liveHours)
            byDay[todayStart] = DayAccumulator(
                dayStart: todayStart,
                hours: min(24.0, liveHours),
                kwh: liveKwh,
                peakWatts: snapshot.power.totalWatts,
                wattSum: snapshot.power.totalWatts,
                wattCount: 1,
                peakTemp: snapshot.thermal.socCelsius
            )
        }

        let sortedDays = byDay.values.sorted { $0.dayStart < $1.dayStart }.suffix(30)
        let dailyBuckets: [DailyActivityBucket] = sortedDays.map { acc in
            DailyActivityBucket(
                dateLabel: dayFormatter.string(from: acc.dayStart),
                hours: round1(acc.hours),
                kwh: round3(acc.kwh),
                peakWatts: round1(acc.peakWatts)
            )
        }

        let activeDays = dailyBuckets.count
        let sumHours = dailyBuckets.reduce(0.0) { $0 + $1.hours }
        let lifeHours = Double(life.totalCompanionMinutes) / 60.0
        let totalCompanionHours = round1(max(sumHours, lifeHours))
        let aiCodingHours = round1(Double(life.aiCodingMinutes) / 60.0)

        let rawKwh = dailyBuckets.reduce(0.0) { $0 + $1.kwh }
        let totalKwh = round2(max(rawKwh, snapshot.power.todayKwh))
        let safePrice = max(0.01, electricityPrice)
        let estimatedCostCNY = round2(totalKwh * safePrice)

        let wattSamples = sortedDays.reduce(0.0) { $0 + $1.wattSum }
        let wattCount = sortedDays.reduce(0) { $0 + $1.wattCount }
        let averageWatts = round1(wattCount > 0 ? (wattSamples / Double(wattCount)) : snapshot.power.totalWatts)
        let peakWatts = round1(max(dailyBuckets.map(\.peakWatts).max() ?? 0, snapshot.power.totalWatts))
        let peakSocCelsius = round1(max(
            sortedDays.map(\.peakTemp).max() ?? 0,
            life.peakSocTempSeen,
            snapshot.thermal.socCelsius
        ))

        let topAppName = snapshot.groupedProcesses.first?.label
            ?? snapshot.topProcesses.first?.label
            ?? "PawStat"

        let periodLabel: String = {
            if let first = dailyBuckets.first?.dateLabel, let last = dailyBuckets.last?.dateLabel, first != last {
                return L("\(first) – \(last)（近 \(activeDays) 天）", "\(first) – \(last) (Last \(activeDays)d)")
            }
            return L("近 30 天值班月报", "Last 30-Day Duty Recap")
        }()

        let hoursStr = String(format: "%.1f", totalCompanionHours)
        let aiHoursStr = String(format: "%.1f", aiCodingHours)
        let peakWattsStr = String(format: "%.1f", peakWatts)
        let peakTempStr = String(format: "%.1f", peakSocCelsius)
        let totalKwhStr = String(format: "%.2f", totalKwh)
        let costStr = String(format: "%.2f", estimatedCostCNY)

        var highlights: [String] = []
        highlights.append(L(
            "累计并肩值班 \(activeDays) 天，共陪伴 \(hoursStr) 小时",
            "On duty together for \(activeDays) days, logging \(hoursStr) hours"
        ))
        if aiCodingHours >= 0.5 {
            highlights.append(L(
                "专注写码与 AI 协作累计 \(aiHoursStr) 小时",
                "Focused coding & AI pair sessions: \(aiHoursStr) hours"
            ))
        }
        highlights.append(L(
            "区间峰值功耗 \(peakWattsStr)W，峰值温度 \(peakTempStr)°C",
            "Peak power \(peakWattsStr)W, peak SoC temp \(peakTempStr)°C"
        ))
        highlights.append(L(
            "累计耗电 \(totalKwhStr) kWh（约 ¥\(costStr)），最常驻应用为 \(topAppName)",
            "Total energy \(totalKwhStr) kWh (~¥\(costStr)); top app: \(topAppName)"
        ))

        return MonthlyBattleReport(
            petName: genome.name,
            hostName: snapshot.hostName,
            chipName: snapshot.chipName,
            periodLabel: periodLabel,
            activeDays: activeDays,
            totalCompanionHours: totalCompanionHours,
            aiCodingHours: aiCodingHours,
            totalKwh: totalKwh,
            estimatedCostCNY: estimatedCostCNY,
            peakWatts: peakWatts,
            averageWatts: averageWatts,
            peakSocCelsius: peakSocCelsius,
            topAppName: topAppName,
            petLevel: life.level,
            petRankTitle: life.careerTitle,
            dailyBuckets: dailyBuckets,
            highlights: highlights,
            generatedAt: now
        )
    }

    private static func round1(_ value: Double) -> Double { (value * 10.0).rounded() / 10.0 }
    private static func round2(_ value: Double) -> Double { (value * 100.0).rounded() / 100.0 }
    private static func round3(_ value: Double) -> Double { (value * 1000.0).rounded() / 1000.0 }
}
