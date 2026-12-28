import Foundation

// MARK: - Room Decor Slots & Shop Catalog

public enum RoomDecorSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case leftDesk
    case deskComputer
    case rightDesk
    case shelfTop
    case shelfMid
    case wallFrame

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .leftDesk: return "书桌左角"
        case .deskComputer: return "桌面主机"
        case .rightDesk: return "书桌右角"
        case .shelfTop: return "书架顶层"
        case .shelfMid: return "书架中层"
        case .wallFrame: return "墙面装饰"
        }
    }
}

public struct RoomDecorItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let slot: RoomDecorSlot
    public let name: String
    public let cost: Int
    public let description: String
    public let symbol: String

    public init(
        id: String,
        slot: RoomDecorSlot,
        name: String,
        cost: Int,
        description: String,
        symbol: String
    ) {
        self.id = id
        self.slot = slot
        self.name = name
        self.cost = max(0, cost)
        self.description = description
        self.symbol = symbol
    }

    public static let allItems: [RoomDecorItem] = [
        // leftDesk
        RoomDecorItem(id: "decor_brass_lamp", slot: .leftDesk, name: "黄铜台灯", cost: 0, description: "经典暖光黄铜护眼台灯", symbol: "lamp.desk"),
        RoomDecorItem(id: "decor_pixel_clock", slot: .leftDesk, name: "翻页像素钟", cost: 50, description: "复古机械翻页数字像素桌钟", symbol: "clock.fill"),
        RoomDecorItem(id: "decor_mini_fan", slot: .leftDesk, name: "复古小风扇", cost: 65, description: "夏日解暑的薄荷绿桌面小风扇", symbol: "fan.desk.fill"),

        // deskComputer
        RoomDecorItem(id: "decor_mac_mini", slot: .deskComputer, name: "银色 Mac mini", cost: 0, description: "低功耗常亮静音桌搭主机", symbol: "macmini"),
        RoomDecorItem(id: "decor_mac_studio", slot: .deskComputer, name: "Mac Studio", cost: 90, description: "高算力本地大模型桌搭巨兽", symbol: "macstudio"),
        RoomDecorItem(id: "decor_retro_crt", slot: .deskComputer, name: "复古 CRT 显示器", cost: 110, description: "带暖色荧光扫描线的经典一体机", symbol: "desktopcomputer"),

        // rightDesk
        RoomDecorItem(id: "decor_hand_pour", slot: .rightDesk, name: "手冲咖啡壶", cost: 0, description: "现磨热美式与抹茶手冲茶具", symbol: "cup.and.saucer.fill"),
        RoomDecorItem(id: "decor_pixel_figure", slot: .rightDesk, name: "像素手办", cost: 60, description: "摆在桌角的萌系像素宇航员手办", symbol: "figure.stand"),
        RoomDecorItem(id: "decor_gold_trophy", slot: .rightDesk, name: "金色值班奖杯", cost: 140, description: "颁给满勤守护神宠的纯金奖杯", symbol: "trophy.fill"),

        // shelfTop
        RoomDecorItem(id: "decor_plush_perch", slot: .shelfTop, name: "奶油软垫窝", cost: 0, description: "软乎乎的书架顶层观景猫窝", symbol: "bed.double.fill"),
        RoomDecorItem(id: "decor_succulent_row", slot: .shelfTop, name: "多肉小排盆", cost: 55, description: "一排胖嘟嘟的治愈系多肉盆栽", symbol: "leaf.fill"),

        // shelfMid
        RoomDecorItem(id: "decor_vinyl_classic", slot: .shelfMid, name: "黑胶唱机", cost: 0, description: "联动音乐 App 旋转的复古唱机", symbol: "opticaldisc.fill"),
        RoomDecorItem(id: "decor_studio_monitors", slot: .shelfMid, name: "监听音箱", cost: 85, description: "木纹 Hi-Fi 桌面近场监听音箱", symbol: "hifispeaker.2.fill"),
        RoomDecorItem(id: "decor_warm_neon_sign", slot: .shelfMid, name: "暖光灯牌", cost: 120, description: "散发琥珀柔光的像素小爪灯牌", symbol: "sparkles"),

        // wallFrame
        RoomDecorItem(id: "decor_badge_board", slot: .wallFrame, name: "暖木勋章框", cost: 0, description: "展示已钉选 3 枚像素勋章的墙框", symbol: "rosette"),
        RoomDecorItem(id: "decor_botanical_frame", slot: .wallFrame, name: "植物挂画", cost: 70, description: "清新北欧风龟背竹像素挂画", symbol: "photo.artframe")
    ]

    public static var defaultEquippedMap: [String: String] {
        var map: [String: String] = [:]
        for slot in RoomDecorSlot.allCases {
            map[slot.rawValue] = defaultItem(for: slot).id
        }
        return map
    }

    public static var defaultOwnedIds: [String] {
        allItems.filter { $0.cost == 0 }.map(\.id)
    }

    public static func defaultItem(for slot: RoomDecorSlot) -> RoomDecorItem {
        allItems.first(where: { $0.slot == slot && $0.cost == 0 })
            ?? allItems.first(where: { $0.slot == slot })!
    }

    public static func items(for slot: RoomDecorSlot) -> [RoomDecorItem] {
        allItems.filter { $0.slot == slot }
    }

    public static func item(id: String) -> RoomDecorItem? {
        allItems.first(where: { $0.id == id })
    }
}

// MARK: - Duty Diary Log Models

public enum DutyLogCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case milestone
    case badge
    case interaction
    case shop
    case welcome
    case duty

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .milestone: return "成长里程碑"
        case .badge: return "勋章解锁"
        case .interaction: return "暖屋互动"
        case .shop: return "桌搭采购"
        case .welcome: return "重逢问候"
        case .duty: return "值班记录"
        }
    }
}

public struct DutyLogEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let timestamp: Int64
    public let category: DutyLogCategory
    public let title: String
    public let detail: String
    public let symbol: String

    public init(
        id: String = UUID().uuidString,
        timestamp: Int64 = Int64(Date().timeIntervalSince1970),
        category: DutyLogCategory,
        title: String,
        detail: String,
        symbol: String = "sparkles"
    ) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.title = title
        self.detail = detail
        self.symbol = symbol
    }
}

// MARK: - 20 Pixel Badges Catalog

public enum PawBadgeTier: String, Codable, CaseIterable, Sendable {
    case bronze
    case silver
    case gold
    case legend

    public var displayName: String {
        switch self {
        case .bronze: return "铜星"
        case .silver: return "银星"
        case .gold: return "金星"
        case .legend: return "传说"
        }
    }
}

public struct PawBadgeProgress: Equatable, Sendable {
    public let current: Int
    public let target: Int
    public let unit: String

    public init(current: Int, target: Int, unit: String) {
        self.current = max(0, current)
        self.target = max(1, target)
        self.unit = unit
    }

    public var ratio: Double {
        min(1.0, max(0.0, Double(current) / Double(max(1, target))))
    }

    public var formattedText: String {
        "\(min(current, target)) / \(target) \(unit)"
    }
}

public struct PawBadgeDefinition: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let symbol: String
    public let accentHex: String
    public let rewardCoins: Int
    public let tier: PawBadgeTier

    public init(
        id: String,
        name: String,
        description: String,
        symbol: String,
        accentHex: String,
        rewardCoins: Int,
        tier: PawBadgeTier
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.symbol = symbol
        self.accentHex = accentHex
        self.rewardCoins = rewardCoins
        self.tier = tier
    }

    public static let allBadges: [PawBadgeDefinition] = [
        PawBadgeDefinition(id: "first_pet", name: "初次摸头", description: "第一次轻拍安抚你的像素搭子", symbol: "hand.wave.fill", accentHex: "#F59E0B", rewardCoins: 10, tier: .bronze),
        PawBadgeDefinition(id: "pet_lover_20", name: "揉毛大师", description: "累计摸头互动达到 20 次", symbol: "heart.fill", accentHex: "#EC4899", rewardCoins: 30, tier: .silver),
        PawBadgeDefinition(id: "first_coffee", name: "第一杯手冲", description: "在咖啡茶柜冲泡第一杯热饮", symbol: "cup.and.saucer.fill", accentHex: "#D97706", rewardCoins: 10, tier: .bronze),
        PawBadgeDefinition(id: "caffeine_10", name: "咖啡星人", description: "累计品尝 10 杯手冲咖啡或抹茶", symbol: "mug.fill", accentHex: "#B45309", rewardCoins: 35, tier: .silver),
        PawBadgeDefinition(id: "ball_hunter_5", name: "捕球好手", description: "累计在地毯追扑毛线球 5 次", symbol: "sportscourt.fill", accentHex: "#F97316", rewardCoins: 20, tier: .bronze),
        PawBadgeDefinition(id: "ball_master_25", name: "毛线球传说", description: "累计追扑毛线球达到 25 次", symbol: "flame.fill", accentHex: "#EF4444", rewardCoins: 50, tier: .gold),
        PawBadgeDefinition(id: "green_thumb_3", name: "绿植园丁", description: "累计为治愈盆栽浇水 3 次", symbol: "drop.fill", accentHex: "#10B981", rewardCoins: 20, tier: .bronze),
        PawBadgeDefinition(id: "botanist_12", name: "暖屋花匠", description: "累计浇水照料盆栽达到 12 次", symbol: "leaf.fill", accentHex: "#059669", rewardCoins: 45, tier: .silver),
        PawBadgeDefinition(id: "random_encounter_3", name: "奇遇探险家", description: "完成 3 次暖屋随机奇遇互动", symbol: "sparkles", accentHex: "#8B5CF6", rewardCoins: 25, tier: .bronze),
        PawBadgeDefinition(id: "random_encounter_15", name: "幸运星体质", description: "累计完成 15 次房间奇遇事件", symbol: "star.fill", accentHex: "#A855F7", rewardCoins: 60, tier: .gold),
        PawBadgeDefinition(id: "companion_1h", name: "陪伴满一小时", description: "与宠物共同在线值班满 60 分钟", symbol: "clock.fill", accentHex: "#3B82F6", rewardCoins: 25, tier: .bronze),
        PawBadgeDefinition(id: "companion_10h", name: "长期搭子", description: "累计在线陪伴值班达到 10 小时", symbol: "hourglass", accentHex: "#2563EB", rewardCoins: 60, tier: .gold),
        PawBadgeDefinition(id: "ai_coder_1h", name: "AI 编程搭档", description: "在 AI Coding 状态下并肩工作 60 分钟", symbol: "chevron.left.forwardslash.chevron.right", accentHex: "#38BDF8", rewardCoins: 35, tier: .silver),
        PawBadgeDefinition(id: "ai_coder_10h", name: "全栈夜航员", description: "累计 AI Coding 陪伴时长达 10 小时", symbol: "terminal.fill", accentHex: "#0284C7", rewardCoins: 80, tier: .gold),
        PawBadgeDefinition(id: "llm_whisperer", name: "算力驯兽师", description: "陪伴本地大模型推理满 30 分钟", symbol: "cpu.fill", accentHex: "#F59E0B", rewardCoins: 45, tier: .silver),
        PawBadgeDefinition(id: "lofi_dj", name: "黑胶旋律家", description: "伴随音乐与黑胶唱机律动满 30 分钟", symbol: "music.note", accentHex: "#10B981", rewardCoins: 30, tier: .silver),
        PawBadgeDefinition(id: "cool_guardian", name: "冷静散热官", description: "保持机身清爽温控连续值班 60 分钟", symbol: "snowflake", accentHex: "#06B6D4", rewardCoins: 35, tier: .silver),
        PawBadgeDefinition(id: "thermal_survivor", name: "高温逆行者", description: "见证过一次 ≥ 78°C 的高负载烧机时刻", symbol: "thermometer.high", accentHex: "#EF4444", rewardCoins: 40, tier: .silver),
        PawBadgeDefinition(id: "decor_collector", name: "桌搭收藏家", description: "累计拥有 8 件及以上暖屋桌搭摆件", symbol: "shippingbox.fill", accentHex: "#D97706", rewardCoins: 45, tier: .gold),
        PawBadgeDefinition(id: "level_15_architect", name: "资深架构宠", description: "宠物等级晋升至 Lv.15 全栈 AI 架构宠", symbol: "crown.fill", accentHex: "#FACC15", rewardCoins: 100, tier: .legend)
    ]

    public static func badge(id: String) -> PawBadgeDefinition? {
        allBadges.first(where: { $0.id == id })
    }

    public func progress(for life: PetLifeState) -> PawBadgeProgress {
        switch id {
        case "first_pet": return PawBadgeProgress(current: life.petsCount, target: 1, unit: "次")
        case "pet_lover_20": return PawBadgeProgress(current: life.petsCount, target: 20, unit: "次")
        case "first_coffee": return PawBadgeProgress(current: life.coffeesDrunk, target: 1, unit: "杯")
        case "caffeine_10": return PawBadgeProgress(current: life.coffeesDrunk, target: 10, unit: "杯")
        case "ball_hunter_5": return PawBadgeProgress(current: life.ballsChased, target: 5, unit: "次")
        case "ball_master_25": return PawBadgeProgress(current: life.ballsChased, target: 25, unit: "次")
        case "green_thumb_3": return PawBadgeProgress(current: life.plantsWatered, target: 3, unit: "次")
        case "botanist_12": return PawBadgeProgress(current: life.plantsWatered, target: 12, unit: "次")
        case "random_encounter_3": return PawBadgeProgress(current: life.randomEventsCompleted, target: 3, unit: "次")
        case "random_encounter_15": return PawBadgeProgress(current: life.randomEventsCompleted, target: 15, unit: "次")
        case "companion_1h": return PawBadgeProgress(current: life.totalCompanionMinutes, target: 60, unit: "分钟")
        case "companion_10h": return PawBadgeProgress(current: life.totalCompanionMinutes, target: 600, unit: "分钟")
        case "ai_coder_1h": return PawBadgeProgress(current: life.aiCodingMinutes, target: 60, unit: "分钟")
        case "ai_coder_10h": return PawBadgeProgress(current: life.aiCodingMinutes, target: 600, unit: "分钟")
        case "llm_whisperer": return PawBadgeProgress(current: life.localLLMMinutes, target: 30, unit: "分钟")
        case "lofi_dj": return PawBadgeProgress(current: life.musicMinutes, target: 30, unit: "分钟")
        case "cool_guardian": return PawBadgeProgress(current: life.coolDutyStreakMinutes, target: 60, unit: "分钟")
        case "thermal_survivor": return PawBadgeProgress(current: Int(life.peakSocTempSeen.rounded(.down)), target: 78, unit: "°C")
        case "decor_collector": return PawBadgeProgress(current: life.ownedDecorIds.count, target: 8, unit: "件")
        case "level_15_architect": return PawBadgeProgress(current: life.level, target: 15, unit: "级")
        default: return PawBadgeProgress(current: 0, target: 1, unit: "次")
        }
    }

    public func isSatisfied(by life: PetLifeState) -> Bool {
        switch id {
        case "first_pet": return life.petsCount >= 1
        case "pet_lover_20": return life.petsCount >= 20
        case "first_coffee": return life.coffeesDrunk >= 1
        case "caffeine_10": return life.coffeesDrunk >= 10
        case "ball_hunter_5": return life.ballsChased >= 5
        case "ball_master_25": return life.ballsChased >= 25
        case "green_thumb_3": return life.plantsWatered >= 3
        case "botanist_12": return life.plantsWatered >= 12
        case "random_encounter_3": return life.randomEventsCompleted >= 3
        case "random_encounter_15": return life.randomEventsCompleted >= 15
        case "companion_1h": return life.totalCompanionMinutes >= 60
        case "companion_10h": return life.totalCompanionMinutes >= 600
        case "ai_coder_1h": return life.aiCodingMinutes >= 60
        case "ai_coder_10h": return life.aiCodingMinutes >= 600
        case "llm_whisperer": return life.localLLMMinutes >= 30
        case "lofi_dj": return life.musicMinutes >= 30
        case "cool_guardian": return life.coolDutyStreakMinutes >= 60
        case "thermal_survivor": return life.peakSocTempSeen >= 78.0
        case "decor_collector": return life.ownedDecorIds.count >= 8
        case "level_15_architect": return life.level >= 15
        default: return false
        }
    }
}

// MARK: - PetLifeState Career, Shop, Badge & Diary Actions

public extension PetLifeState {
    /// Prepends a new diary entry (newest first) and trims history to the most recent 80 entries.
    mutating func appendDiary(
        category: DutyLogCategory,
        title: String,
        detail: String,
        symbol: String = "sparkles",
        timestamp: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        let entry = DutyLogEntry(
            timestamp: timestamp,
            category: category,
            title: title,
            detail: detail,
            symbol: symbol
        )
        diaryEntries.insert(entry, at: 0)
        if diaryEntries.count > 80 {
            diaryEntries.removeLast(diaryEntries.count - 80)
        }
    }

    /// Evaluates all 20 badges, unlocking any newly satisfied ones, granting their PawCoin rewards,
    /// recording diary memories, and auto-pinning up to 3 badges on the warm wall frame.
    @discardableResult
    mutating func evaluateBadges(
        petName: String,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [PawBadgeDefinition] {
        var newlyUnlocked: [PawBadgeDefinition] = []
        var unlockedSet = Set(unlockedBadgeIds)

        for badge in PawBadgeDefinition.allBadges {
            guard !unlockedSet.contains(badge.id), badge.isSatisfied(by: self) else { continue }
            unlockedSet.insert(badge.id)
            unlockedBadgeIds.append(badge.id)
            pawCoins += badge.rewardCoins
            if pinnedBadgeIds.count < 3 && !pinnedBadgeIds.contains(badge.id) {
                pinnedBadgeIds.append(badge.id)
            }
            appendDiary(
                category: .badge,
                title: "解锁勋章 · \(badge.name)",
                detail: "\(petName)达成了「\(badge.description)」，获赠 \(badge.rewardCoins) 枚小鱼干币！",
                symbol: badge.symbol,
                timestamp: now
            )
            newlyUnlocked.append(badge)
        }
        return newlyUnlocked
    }

    /// Pins or unpins an unlocked badge for display on the room wall frame (strict max of 3).
    mutating func togglePinBadge(_ badgeId: String) {
        guard unlockedBadgeIds.contains(badgeId) else { return }
        if let existingIndex = pinnedBadgeIds.firstIndex(of: badgeId) {
            pinnedBadgeIds.remove(at: existingIndex)
        } else if pinnedBadgeIds.count < 3 {
            pinnedBadgeIds.append(badgeId)
        }
    }

    /// Purchases (if not yet owned) and optionally equips a room decor item using `pawCoins`.
    @discardableResult
    mutating func purchaseDecor(_ itemId: String, equip: Bool = true) -> Bool {
        guard let item = RoomDecorItem.item(id: itemId) else { return false }

        if ownedDecorIds.contains(item.id) || item.cost == 0 {
            if !ownedDecorIds.contains(item.id) {
                ownedDecorIds.append(item.id)
            }
            if equip {
                room.equippedDecor[item.slot.rawValue] = item.id
            }
            return true
        }

        guard pawCoins >= item.cost else { return false }
        pawCoins -= item.cost
        ownedDecorIds.append(item.id)
        if equip {
            room.equippedDecor[item.slot.rawValue] = item.id
        }
        appendDiary(
            category: .shop,
            title: "添置摆件 · \(item.name)",
            detail: "花费 \(item.cost) 枚小鱼干币解锁了「\(item.name)」（\(item.slot.displayName)）。",
            symbol: item.symbol
        )
        return true
    }

    /// Purchases (if locked) and switches to a `RoomTheme` using `pawCoins`.
    @discardableResult
    mutating func purchaseTheme(_ theme: RoomTheme) -> Bool {
        if unlockedThemeRawValues.contains(theme.rawValue) || theme.unlockCost == 0 {
            if !unlockedThemeRawValues.contains(theme.rawValue) {
                unlockedThemeRawValues.append(theme.rawValue)
            }
            room.theme = theme
            return true
        }

        guard pawCoins >= theme.unlockCost else { return false }
        pawCoins -= theme.unlockCost
        unlockedThemeRawValues.append(theme.rawValue)
        room.theme = theme
        appendDiary(
            category: .shop,
            title: "解锁房间主题 · \(theme.displayName)",
            detail: "花费 \(theme.unlockCost) 枚小鱼干币焕新了「\(theme.displayName)」主题空间。",
            symbol: "paintpalette.fill"
        )
        return true
    }

    /// Non-punitive welcome-back check: if away for ≥ 4 hours, returns a warm greeting,
    /// gently restores mood/energy/bond (ZERO decay or penalties), and logs a welcome memory.
    @discardableResult
    mutating func checkWelcomeBack(
        petName: String,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        defer { lastActiveTimestamp = max(lastActiveTimestamp, now) }
        guard lastActiveTimestamp > 0 else { return nil }
        let elapsed = now - lastActiveTimestamp
        let fourHours: Int64 = 4 * 3600
        guard elapsed >= fourHours else { return nil }

        let hoursAway = max(4, Int(elapsed / 3600))
        mood = Self.clampStat(mood + 6.0)
        energy = Self.clampStat(energy + 12.0)
        bond = Self.clampStat(bond + 3.0)

        let greeting = "欢迎回来！\(petName)在暖屋等你 \(hoursAway) 小时啦，已经把精力补满继续陪你值班～"
        appendDiary(
            category: .welcome,
            title: "重逢问候",
            detail: greeting,
            symbol: "sun.max.fill",
            timestamp: now
        )
        return greeting
    }
}

// MARK: - Weekly Duty Report (Shareable PNG Data Model)

public struct WeeklyDutyReport: Codable, Equatable, Sendable {
    public let generatedAt: Int64
    public let petName: String
    public let speciesName: String
    public let careerTitle: String
    public let level: Int
    public let hostName: String
    public let chipName: String
    public let companionMinutes: Int
    public let aiCodingMinutes: Int
    public let avgCpuPercent: Double
    public let peakCpuPercent: Double
    public let peakSocCelsius: Double
    public let avgWatts: Double
    public let estimatedKwh: Double
    public let estimatedCostCNY: Double
    public let topAppName: String
    public let totalInteractions: Int
    public let unlockedBadgeCount: Int
    public let totalBadgeCount: Int
    public let weeklyTitle: String
    public let signature: String

    public init(
        generatedAt: Int64,
        petName: String,
        speciesName: String,
        careerTitle: String,
        level: Int,
        hostName: String,
        chipName: String,
        companionMinutes: Int,
        aiCodingMinutes: Int,
        avgCpuPercent: Double,
        peakCpuPercent: Double,
        peakSocCelsius: Double,
        avgWatts: Double,
        estimatedKwh: Double,
        estimatedCostCNY: Double,
        topAppName: String,
        totalInteractions: Int,
        unlockedBadgeCount: Int,
        totalBadgeCount: Int,
        weeklyTitle: String,
        signature: String = "pawstat.app"
    ) {
        self.generatedAt = generatedAt
        self.petName = petName
        self.speciesName = speciesName
        self.careerTitle = careerTitle
        self.level = level
        self.hostName = hostName
        self.chipName = chipName
        self.companionMinutes = companionMinutes
        self.aiCodingMinutes = aiCodingMinutes
        self.avgCpuPercent = avgCpuPercent
        self.peakCpuPercent = peakCpuPercent
        self.peakSocCelsius = peakSocCelsius
        self.avgWatts = avgWatts
        self.estimatedKwh = estimatedKwh
        self.estimatedCostCNY = estimatedCostCNY
        self.topAppName = topAppName
        self.totalInteractions = totalInteractions
        self.unlockedBadgeCount = unlockedBadgeCount
        self.totalBadgeCount = totalBadgeCount
        self.weeklyTitle = weeklyTitle
        self.signature = signature
    }

    public static func build(
        from historyStore: TelemetryHistoryStore,
        life: PetLifeState,
        genome: PetGenome,
        snapshot: PawStatSnapshot,
        electricityPrice: Double = 0.62
    ) -> WeeklyDutyReport {
        // Prefer 7D multi-day buckets; fall back gracefully to shorter tiers if freshly installed
        let chosenRange: HistoryRange = {
            if !historyStore.samples(for: .sevenDays).isEmpty { return .sevenDays }
            if !historyStore.samples(for: .twentyFourHours).isEmpty { return .twentyFourHours }
            if !historyStore.samples(for: .oneHour).isEmpty { return .oneHour }
            return .oneMinute
        }()

        let cpuStats = historyStore.summary(for: chosenRange, metric: \.cpuPercent)
        let tempStats = historyStore.summary(for: chosenRange, metric: \.socCelsius)
        let wattStats = historyStore.summary(for: chosenRange, metric: \.totalWatts)
        let thirtyDayTemp = historyStore.summary(for: .thirtyDays, metric: \.socCelsius)

        let avgCpu = cpuStats.count > 0 ? cpuStats.avg : snapshot.cpu.totalPercent
        let peakCpu = max(cpuStats.count > 0 ? cpuStats.max : 0, snapshot.cpu.totalPercent)
        let peakTemp = max(
            tempStats.count > 0 ? tempStats.max : 0,
            thirtyDayTemp.count > 0 ? thirtyDayTemp.max : 0,
            life.peakSocTempSeen,
            snapshot.thermal.socCelsius
        )
        let avgWatts = wattStats.count > 0 ? wattStats.avg : snapshot.power.totalWatts

        let trackedHours: Double = {
            if life.totalCompanionMinutes > 0 {
                return Double(life.totalCompanionMinutes) / 60.0
            }
            let buckets = historyStore.samples(for: chosenRange).count
            if buckets > 0 {
                return max(0.25, Double(buckets) * chosenRange.bucketSeconds / 3600.0)
            }
            return max(0.25, Double(snapshot.uptimeSeconds) / 3600.0)
        }()

        let estKwh = max(snapshot.power.todayKwh, (avgWatts / 1000.0) * trackedHours)
        let roundedKwh = (estKwh * 100.0).rounded() / 100.0
        let estCost = ((roundedKwh * max(0.01, electricityPrice)) * 100.0).rounded() / 100.0

        let topApp = snapshot.groupedProcesses.first?.label
            ?? snapshot.topProcesses.first?.label
            ?? "PawStat"

        let interactions = life.petsCount
            + life.coffeesDrunk
            + life.ballsChased
            + life.plantsWatered
            + life.randomEventsCompleted

        let weeklyTitle: String = {
            if life.aiCodingMinutes >= 180 { return "本周全栈夜航王牌" }
            if peakTemp >= 78.0 { return "高算力冷静守望者" }
            if interactions >= 25 { return "暖屋满分人气搭子" }
            if life.coffeesDrunk >= 5 { return "手冲续命灵魂咖啡师" }
            return "稳如磐石的桌面守护宠"
        }()

        return WeeklyDutyReport(
            generatedAt: Int64(Date().timeIntervalSince1970),
            petName: genome.name,
            speciesName: genome.species.displayName,
            careerTitle: life.careerTitle,
            level: life.level,
            hostName: snapshot.hostName,
            chipName: snapshot.chipName,
            companionMinutes: life.totalCompanionMinutes,
            aiCodingMinutes: life.aiCodingMinutes,
            avgCpuPercent: (avgCpu * 10.0).rounded() / 10.0,
            peakCpuPercent: (peakCpu * 10.0).rounded() / 10.0,
            peakSocCelsius: (peakTemp * 10.0).rounded() / 10.0,
            avgWatts: (avgWatts * 10.0).rounded() / 10.0,
            estimatedKwh: roundedKwh,
            estimatedCostCNY: estCost,
            topAppName: topApp,
            totalInteractions: interactions,
            unlockedBadgeCount: life.unlockedBadgeIds.count,
            totalBadgeCount: PawBadgeDefinition.allBadges.count,
            weeklyTitle: weeklyTitle,
            signature: "pawstat.app"
        )
    }
}
