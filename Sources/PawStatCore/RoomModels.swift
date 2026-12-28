import Foundation

// MARK: - Cozy Pixel Study Room Themes & Environment Models (Phase 2: 6 Themes + Decor Slots)

public enum RoomTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case nordicWarm = "暖木书房"
    case matchaTea = "抹茶茶室"
    case sunsetLoft = "日落阁楼"
    case midnightDesk = "深夜暖灯"
    case retroStudio = "复古工作室"
    case orbitalDeck = "深空轨道站"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .nordicWarm: return L("暖木书房", "Warm Wood Study")
        case .matchaTea: return L("抹茶茶室", "Matcha Tea Room")
        case .sunsetLoft: return L("日落阁楼", "Sunset Loft")
        case .midnightDesk: return L("深夜暖灯", "Midnight Desk")
        case .retroStudio: return L("复古工作室", "Retro Studio")
        case .orbitalDeck: return L("深空轨道站", "Orbital Deck")
        }
    }

    public var unlockCost: Int {
        switch self {
        case .nordicWarm, .matchaTea, .sunsetLoft, .midnightDesk:
            return 0
        case .retroStudio:
            return 120
        case .orbitalDeck:
            return 220
        }
    }

    public static let freeThemeRawValues: [String] = [
        RoomTheme.nordicWarm.rawValue,
        RoomTheme.matchaTea.rawValue,
        RoomTheme.sunsetLoft.rawValue,
        RoomTheme.midnightDesk.rawValue
    ]
}

public enum RoomSkyMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "自动昼夜"
    case morning = "清晨"
    case afternoon = "午后"
    case sunset = "晚霞"
    case night = "深夜"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .auto: return L("自动昼夜", "Auto")
        case .morning: return L("清晨", "Morning")
        case .afternoon: return L("午后", "Afternoon")
        case .sunset: return L("晚霞", "Sunset")
        case .night: return L("深夜", "Night")
        }
    }

    /// Resolves `.auto` to a concrete sky phase using local wall-clock hour:
    /// 06–10 morning, 11–16 afternoon, 17–19 sunset, 20–05 night.
    public func resolvedSky(at date: Date = Date(), calendar: Calendar = .current) -> RoomSkyMode {
        guard self == .auto else { return self }
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 6...10: return .morning
        case 11...16: return .afternoon
        case 17...19: return .sunset
        default: return .night
        }
    }
}

public enum RoomWeather: String, Codable, CaseIterable, Identifiable, Sendable {
    case clear = "晴朗"
    case rain = "细雨"
    case snow = "飘雪"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .clear: return L("晴朗", "Clear")
        case .rain: return L("细雨", "Rain")
        case .snow: return L("飘雪", "Snow")
        }
    }
}

public enum LampMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case warm = "暖光"
    case daylight = "柔白"
    case sunset = "落日"
    case off = "关灯"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .warm: return L("暖光", "Warm")
        case .daylight: return L("柔白", "Daylight")
        case .sunset: return L("落日", "Sunset")
        case .off: return L("关灯", "Off")
        }
    }

    public func next() -> LampMode {
        switch self {
        case .warm: return .daylight
        case .daylight: return .sunset
        case .sunset: return .off
        case .off: return .warm
        }
    }
}

public enum RoomZone: String, Codable, CaseIterable, Identifiable, Sendable {
    case rug
    case desk
    case perch
    case windowsill
    case coffeeBar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rug: return L("地毯", "Rug")
        case .desk: return L("书桌", "Desk")
        case .perch: return L("猫爬架", "Shelf Perch")
        case .windowsill: return L("窗台", "Windowsill")
        case .coffeeBar: return L("咖啡台", "Coffee Bar")
        }
    }

    /// Canonical `320×180` scene anchor coordinates for each cozy room zone.
    public var anchor: (x: Double, y: Double) {
        switch self {
        case .rug: return (158, 148)
        case .desk: return (152, 104)
        case .perch: return (45, 44)
        case .windowsill: return (165, 76)
        case .coffeeBar: return (244, 146)
        }
    }

    public static func nearestZone(x: Double, y: Double) -> RoomZone {
        var best: RoomZone = .desk
        var bestDist = Double.greatestFiniteMagnitude
        for zone in Self.allCases {
            let d = hypot(zone.anchor.x - x, zone.anchor.y - y)
            if d < bestDist {
                bestDist = d
                best = zone
            }
        }
        return best
    }
}

public enum RoomPropKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case deskLamp
    case coffeeStation
    case window
    case plant
    case vinylPlayer
    case toyBall
    case catPerch
    case deskMac
    case badgeWall

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .deskLamp: return L("黄铜台灯", "Brass Desk Lamp")
        case .coffeeStation: return L("咖啡茶柜", "Coffee & Tea Bar")
        case .window: return L("观景窗", "Picture Window")
        case .plant: return L("治愈盆栽", "Cozy Houseplant")
        case .vinylPlayer: return L("黑胶唱机", "Vinyl Turntable")
        case .toyBall: return L("毛线玩具球", "Yarn Toy Ball")
        case .catPerch: return L("木书架与猫窝", "Bookshelf & Cozy Nest")
        case .deskMac: return L("胡桃木书桌与 Mac", "Walnut Desk & Mac")
        case .badgeWall: return L("像素勋章墙", "Pixel Badge Wall")
        }
    }

    public var hoverHint: String {
        switch self {
        case .deskLamp: return L("黄铜台灯 · 点击切换暖光 / 柔白 / 落日 / 关灯", "Brass Lamp · Click to cycle Warm / Daylight / Sunset / Off")
        case .coffeeStation: return L("手冲咖啡柜 · 点击泡咖啡或抹茶喝一口", "Pour-Over Bar · Click to brew coffee or matcha")
        case .window: return L("观景窗 · 点击开合百叶帘", "Window · Click to open or close blinds")
        case .plant: return L("治愈盆栽 · 点击浇水发芽开花", "Houseplant · Click to water and help it bloom")
        case .vinylPlayer: return L("黑胶唱机 · 点击播放或暂停 Lo-Fi", "Vinyl Turntable · Click to play or pause Lo-Fi")
        case .toyBall: return L("毛线玩具球 · 点击扔球追扑玩耍", "Yarn Ball · Click to toss and play")
        case .catPerch: return L("木书架猫窝 · 点击呼唤跳上小憩", "Shelf Nest · Click to call pet up for a nap")
        case .deskMac: return L("胡桃木书桌 · 点击呼唤宠物上桌陪伴", "Walnut Desk · Click to invite pet onto the desk")
        case .badgeWall: return L("像素勋章墙 · 点击打开勋章墙查看或更换展示勋章", "Badge Wall · Click to view or pin badges")
        }
    }

    /// Dynamic hover hint for the room badge wall listing currently pinned badges.
    public static func badgeWallHoverHint(pinnedIds: [String]) -> String {
        let names = pinnedIds.compactMap { PawBadgeDefinition.badge(id: $0)?.name }
        if names.isEmpty {
            return L("像素勋章墙 · 暂无展示勋章（点击打开勋章墙）", "Badge Wall · No pinned badges yet (Click to open)")
        }
        let joined = names.joined(separator: " · ")
        return L("像素勋章墙 · 展示中：\(joined)（点击打开）", "Badge Wall · Pinned: \(joined) (Click to open)")
    }

    /// Dynamic hover hint reflecting the currently equipped decor item in each slot.
    public func dynamicHoverHint(roomState: RoomInteractiveState, pinnedBadgeIds: [String] = []) -> String {
        switch self {
        case .deskLamp:
            switch roomState.decorItem(for: .leftDesk).id {
            case "decor_pixel_clock":
                return L("翻页像素钟 · 点击报时或开启番茄专注", "Flip Pixel Clock · Click to chime or start Focus")
            case "decor_mini_fan":
                return L("复古小风扇 · 点击切换清凉微风", "Retro Mini Fan · Click to toggle cool breeze")
            default:
                return L("黄铜台灯 · 点击切换暖光 / 柔白 / 落日 / 关灯", "Brass Lamp · Click to cycle Warm / Daylight / Sunset / Off")
            }
        case .vinylPlayer:
            switch roomState.decorItem(for: .shelfMid).id {
            case "decor_studio_monitors":
                return roomState.vinylSpinning
                    ? L("监听音箱 · 正在播放（点击暂停）", "Studio Monitors · Playing (Click to pause)")
                    : L("监听音箱 · 点击播放或联动音乐", "Studio Monitors · Click to play or sync music")
            case "decor_warm_neon_sign":
                return L("暖光灯牌 · 点击切换温暖小爪光效", "Warm Neon Sign · Click to toggle paw glow")
            default:
                return roomState.vinylSpinning
                    ? L("黑胶唱机 · 点击暂停音乐播放", "Vinyl Turntable · Click to pause music")
                    : L("黑胶唱机 · 点击播放或联动音乐", "Vinyl Turntable · Click to play or sync music")
            }
        case .catPerch:
            switch roomState.decorItem(for: .shelfTop).id {
            case "decor_succulent_row":
                return L("多肉小排盆 · 点击呼唤宠物跳上书架闻闻多肉", "Succulent Row · Click to call pet up to sniff")
            default:
                return L("奶油软垫窝 · 点击呼唤宠物跳进窝里睡觉", "Cream Plush Nest · Click to call pet up to nap")
            }
        case .coffeeStation:
            switch roomState.decorItem(for: .rightDesk).id {
            case "decor_pixel_figure":
                return L("像素手办与茶柜 · 点击泡杯热饮小憩", "Pixel Figurine & Tea Bar · Click to brew a hot drink")
            case "decor_gold_trophy":
                return L("金色值班奖杯与茶柜 · 点击庆祝并泡杯热饮", "Golden Duty Trophy & Tea Bar · Click to celebrate with a brew")
            default:
                return L("手冲咖啡柜 · 点击泡咖啡或抹茶喝一口", "Pour-Over Bar · Click to brew coffee or matcha")
            }
        case .deskMac:
            switch roomState.decorItem(for: .deskComputer).id {
            case "decor_mac_studio":
                return L("Mac Studio · 点击呼唤宠物上桌陪伴", "Mac Studio · Click to invite pet onto the desk")
            case "decor_retro_crt":
                return L("复古 CRT 显示器 · 点击呼唤宠物上桌看代码", "Retro CRT Monitor · Click to invite pet to watch you code")
            default:
                return L("银色 Mac mini · 点击呼唤宠物上桌陪伴", "Silver Mac mini · Click to invite pet onto the desk")
            }
        case .badgeWall:
            return Self.badgeWallHoverHint(pinnedIds: pinnedBadgeIds)
        case .window, .plant, .toyBall:
            return hoverHint
        }
    }

    /// Dynamic canonical `320×180` visual highlight frame tightly matching the currently equipped decor item.
    public func dynamicVisualRect(
        roomState: RoomInteractiveState,
        ballX: Double = 212,
        ballY: Double = 154
    ) -> (x: Double, y: Double, w: Double, h: Double) {
        switch self {
        case .deskLamp:
            switch roomState.decorItem(for: .leftDesk).id {
            case "decor_pixel_clock": return (88, 84, 28, 21)
            case "decor_mini_fan": return (90, 76, 24, 29)
            default: return (90, 66, 28, 38)
            }
        case .vinylPlayer:
            switch roomState.decorItem(for: .shelfMid).id {
            case "decor_studio_monitors": return (18, 76, 32, 22)
            case "decor_warm_neon_sign": return (20, 77, 30, 20)
            default: return (20, 80, 30, 18)
            }
        case .catPerch:
            switch roomState.decorItem(for: .shelfTop).id {
            case "decor_succulent_row": return (24, 36, 38, 14)
            default: return (24, 34, 38, 16)
            }
        case .deskMac:
            switch roomState.decorItem(for: .deskComputer).id {
            case "decor_retro_crt": return (184, 72, 42, 34)
            case "decor_mac_studio": return (188, 82, 34, 24)
            default: return visualRect(ballX: ballX, ballY: ballY)
            }
        default:
            return visualRect(ballX: ballX, ballY: ballY)
        }
    }

    /// Canonical `320×180` visual highlight frame for each prop (used for dashed highlight & floating hover tooltip).
    public func visualRect(ballX: Double = 212, ballY: Double = 154) -> (x: Double, y: Double, w: Double, h: Double) {
        switch self {
        case .deskLamp: return (90, 66, 28, 38)
        case .coffeeStation: return (246, 62, 58, 86)
        case .window: return (111, 15, 108, 63)
        case .plant: return (50, 71, 18, 27)
        case .vinylPlayer: return (20, 80, 30, 18)
        case .catPerch: return (18, 34, 54, 16)
        case .deskMac: return (124, 76, 108, 36)
        case .toyBall: return (ballX - 7, ballY - 7, 14, 14)
        case .badgeWall: return (262, 16, 52, 40)
        }
    }

    /// Canonical `320×180` prop hit-testing in priority order covering full furniture & prop silhouettes.
    public static func hitTestProp(x: Double, y: Double, ballX: Double, ballY: Double) -> RoomPropKind? {
        if hypot(x - ballX, y - ballY) <= 18.0 {
            return .toyBall
        }
        if (86.0...122.0).contains(x) && (62.0...106.0).contains(y) {
            return .deskLamp
        }
        if (260.0...316.0).contains(x) && (14.0...58.0).contains(y) {
            return .badgeWall
        }
        if (242.0...308.0).contains(x) && (59.0...150.0).contains(y) {
            return .coffeeStation
        }
        if (18.0...50.0).contains(x) && (72.0...98.0).contains(y) {
            return .vinylPlayer
        }
        if (50.0...72.0).contains(x) && (70.0...99.0).contains(y) {
            return .plant
        }
        if (14.0...76.0).contains(x) && (26.0...146.0).contains(y) {
            return .catPerch
        }
        if (110.0...222.0).contains(x) && (14.0...80.0).contains(y) {
            return .window
        }
        if (86.0...238.0).contains(x) && (66.0...124.0).contains(y) {
            return .deskMac
        }
        return nil
    }
}

// MARK: - Unscripted Cozy Room Random Events

public enum RoomRandomEventKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case butterfly
    case windowBird
    case mysteryParcel
    case sunbeamSpot
    case laserDot

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .butterfly: return L("迷路小蝴蝶", "Stray Butterfly")
        case .windowBird: return L("窗边小肥啾", "Window Bird")
        case .mysteryParcel: return L("神秘快递盒", "Mystery Parcel")
        case .sunbeamSpot: return L("暖阳金光斑", "Warm Sunbeam")
        case .laserDot: return L("神秘小红点", "Mysterious Red Dot")
        }
    }

    public var hoverHint: String {
        switch self {
        case .butterfly: return L("迷路小蝴蝶 · 点击陪宠物一起捕捉！", "Stray Butterfly · Click to chase it together!")
        case .windowBird: return L("窗边小肥啾 · 点击打招呼收下幸运羽毛", "Window Bird · Click to say hi for a lucky feather")
        case .mysteryParcel: return L("神秘快递盒 · 点击拆开给宠物惊喜！", "Mystery Parcel · Click to unbox a surprise!")
        case .sunbeamSpot: return L("暖阳金光斑 · 点击带宠物一起晒太阳", "Warm Sunbeam · Click to bask in the sun together")
        case .laserDot: return L("神秘小红点 · 点击帮宠物一把按住它！", "Red Dot · Click to help your pet catch it!")
        }
    }
}

public struct ActiveRoomEvent: Equatable, Sendable {
    public var kind: RoomRandomEventKind
    public var x: Double
    public var y: Double
    public var vx: Double
    public var vy: Double
    public var ticksRemaining: Int
    public var maxTicks: Int
    public var phase: Double

    public init(
        kind: RoomRandomEventKind,
        x: Double,
        y: Double,
        vx: Double = 0,
        vy: Double = 0,
        ticksRemaining: Int = 360,
        phase: Double = 0
    ) {
        self.kind = kind
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.ticksRemaining = ticksRemaining
        self.maxTicks = ticksRemaining
        self.phase = phase
    }

    public var hitRadius: Double {
        switch kind {
        case .butterfly: return 28.0
        case .windowBird: return 22.0
        case .mysteryParcel: return 22.0
        case .sunbeamSpot: return 24.0
        case .laserDot: return 24.0
        }
    }

    public var visualRect: (x: Double, y: Double, w: Double, h: Double) {
        switch kind {
        case .butterfly: return (x - 7, y - 6, 14, 12)
        case .windowBird: return (x - 8, y - 8, 16, 14)
        case .mysteryParcel: return (x - 10, y - 10, 20, 16)
        case .sunbeamSpot: return (x - 16, y - 8, 32, 16)
        case .laserDot: return (x - 6, y - 6, 12, 12)
        }
    }

    public func hitTest(x px: Double, y py: Double) -> Bool {
        hypot(px - x, py - y) <= hitRadius
    }
}

// MARK: - Interactive Room State (Backward Compatible with v1 JSON)

public struct RoomInteractiveState: Codable, Equatable, Sendable {
    public var theme: RoomTheme
    public var skyMode: RoomSkyMode
    public var weather: RoomWeather
    public var lampMode: LampMode
    public var blindsClosed: Bool
    public var vinylSpinning: Bool
    public var plantStage: Int // 0...3
    public var coffeeBrewingTicks: Int
    public var customWallTintHex: String?
    public var customFloorTintHex: String?
    public var customLampAccentHex: String?
    public var equippedDecor: [String: String]

    public init(
        theme: RoomTheme = .nordicWarm,
        skyMode: RoomSkyMode = .auto,
        weather: RoomWeather = .clear,
        lampMode: LampMode = .warm,
        blindsClosed: Bool = false,
        vinylSpinning: Bool = false,
        plantStage: Int = 1,
        coffeeBrewingTicks: Int = 0,
        customWallTintHex: String? = nil,
        customFloorTintHex: String? = nil,
        customLampAccentHex: String? = nil,
        equippedDecor: [String: String] = RoomDecorItem.defaultEquippedMap
    ) {
        self.theme = theme
        self.skyMode = skyMode
        self.weather = weather
        self.lampMode = lampMode
        self.blindsClosed = blindsClosed
        self.vinylSpinning = vinylSpinning
        self.plantStage = min(3, max(0, plantStage))
        self.coffeeBrewingTicks = max(0, coffeeBrewingTicks)
        self.customWallTintHex = customWallTintHex
        self.customFloorTintHex = customFloorTintHex
        self.customLampAccentHex = customLampAccentHex
        self.equippedDecor = equippedDecor.isEmpty ? RoomDecorItem.defaultEquippedMap : equippedDecor
    }

    private enum CodingKeys: String, CodingKey {
        case theme, skyMode, weather, lampMode, blindsClosed, vinylSpinning, plantStage, coffeeBrewingTicks
        case customWallTintHex, customFloorTintHex, customLampAccentHex, equippedDecor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.theme = try c.decodeIfPresent(RoomTheme.self, forKey: .theme) ?? .nordicWarm
        self.skyMode = try c.decodeIfPresent(RoomSkyMode.self, forKey: .skyMode) ?? .auto
        self.weather = try c.decodeIfPresent(RoomWeather.self, forKey: .weather) ?? .clear
        self.lampMode = try c.decodeIfPresent(LampMode.self, forKey: .lampMode) ?? .warm
        self.blindsClosed = try c.decodeIfPresent(Bool.self, forKey: .blindsClosed) ?? false
        self.vinylSpinning = try c.decodeIfPresent(Bool.self, forKey: .vinylSpinning) ?? false
        self.plantStage = min(3, max(0, try c.decodeIfPresent(Int.self, forKey: .plantStage) ?? 1))
        self.coffeeBrewingTicks = max(0, try c.decodeIfPresent(Int.self, forKey: .coffeeBrewingTicks) ?? 0)
        self.customWallTintHex = try c.decodeIfPresent(String.self, forKey: .customWallTintHex)
        self.customFloorTintHex = try c.decodeIfPresent(String.self, forKey: .customFloorTintHex)
        self.customLampAccentHex = try c.decodeIfPresent(String.self, forKey: .customLampAccentHex)
        let rawDecor = try c.decodeIfPresent([String: String].self, forKey: .equippedDecor)
        self.equippedDecor = (rawDecor?.isEmpty == false) ? rawDecor! : RoomDecorItem.defaultEquippedMap
    }

    /// Returns the equipped `RoomDecorItem` for a given slot, falling back safely to the slot's default item.
    public func decorItem(for slot: RoomDecorSlot) -> RoomDecorItem {
        if let equippedId = equippedDecor[slot.rawValue],
           let found = RoomDecorItem.item(id: equippedId),
           found.slot == slot {
            return found
        }
        return RoomDecorItem.defaultItem(for: slot)
    }
}

// MARK: - Pet Life & Career Progression State (Backward Compatible with pet_life_v1.json)

public struct PetLifeState: Codable, Equatable, Sendable {
    public var level: Int
    public var xp: Int
    public var pawCoins: Int
    public var mood: Double   // 0...100
    public var energy: Double // 0...100
    public var focus: Double  // 0...100
    public var bond: Double   // 0...100
    public var coffeesDrunk: Int
    public var petsCount: Int
    public var ballsChased: Int
    public var plantsWatered: Int
    public var lastActiveTimestamp: Int64
    public var totalCompanionMinutes: Int
    public var aiCodingMinutes: Int
    public var localLLMMinutes: Int
    public var musicMinutes: Int
    public var randomEventsCompleted: Int
    public var peakSocTempSeen: Double
    public var coolDutyStreakMinutes: Int
    public var unlockedBadgeIds: [String]
    public var pinnedBadgeIds: [String]
    public var ownedDecorIds: [String]
    public var unlockedThemeRawValues: [String]
    public var diaryEntries: [DutyLogEntry]
    public var room: RoomInteractiveState

    public static let defaultState = PetLifeState()

    public init(
        level: Int = 1,
        xp: Int = 0,
        pawCoins: Int = 0,
        mood: Double = 82.0,
        energy: Double = 86.0,
        focus: Double = 78.0,
        bond: Double = 35.0,
        coffeesDrunk: Int = 0,
        petsCount: Int = 0,
        ballsChased: Int = 0,
        plantsWatered: Int = 0,
        lastActiveTimestamp: Int64 = Int64(Date().timeIntervalSince1970),
        totalCompanionMinutes: Int = 0,
        aiCodingMinutes: Int = 0,
        localLLMMinutes: Int = 0,
        musicMinutes: Int = 0,
        randomEventsCompleted: Int = 0,
        peakSocTempSeen: Double = 0,
        coolDutyStreakMinutes: Int = 0,
        unlockedBadgeIds: [String] = [],
        pinnedBadgeIds: [String] = [],
        ownedDecorIds: [String] = RoomDecorItem.defaultOwnedIds,
        unlockedThemeRawValues: [String] = RoomTheme.freeThemeRawValues,
        diaryEntries: [DutyLogEntry] = [],
        room: RoomInteractiveState = RoomInteractiveState()
    ) {
        self.level = max(1, level)
        self.xp = max(0, xp)
        self.pawCoins = max(0, pawCoins)
        self.mood = Self.clampStat(mood)
        self.energy = Self.clampStat(energy)
        self.focus = Self.clampStat(focus)
        self.bond = Self.clampStat(bond)
        self.coffeesDrunk = max(0, coffeesDrunk)
        self.petsCount = max(0, petsCount)
        self.ballsChased = max(0, ballsChased)
        self.plantsWatered = max(0, plantsWatered)
        self.lastActiveTimestamp = max(0, lastActiveTimestamp)
        self.totalCompanionMinutes = max(0, totalCompanionMinutes)
        self.aiCodingMinutes = max(0, aiCodingMinutes)
        self.localLLMMinutes = max(0, localLLMMinutes)
        self.musicMinutes = max(0, musicMinutes)
        self.randomEventsCompleted = max(0, randomEventsCompleted)
        self.peakSocTempSeen = max(0, peakSocTempSeen)
        self.coolDutyStreakMinutes = max(0, coolDutyStreakMinutes)
        self.unlockedBadgeIds = unlockedBadgeIds
        self.pinnedBadgeIds = Array(pinnedBadgeIds.prefix(3))
        let mergedOwned = Array(Set(ownedDecorIds).union(RoomDecorItem.defaultOwnedIds)).sorted()
        self.ownedDecorIds = mergedOwned
        let mergedThemes = Array(Set(unlockedThemeRawValues).union(RoomTheme.freeThemeRawValues)).sorted()
        self.unlockedThemeRawValues = mergedThemes
        self.diaryEntries = Array(diaryEntries.prefix(80))
        self.room = room
    }

    private enum CodingKeys: String, CodingKey {
        case level, xp, pawCoins, mood, energy, focus, bond
        case coffeesDrunk, petsCount, ballsChased, plantsWatered
        case lastActiveTimestamp, totalCompanionMinutes, aiCodingMinutes, localLLMMinutes, musicMinutes
        case randomEventsCompleted, peakSocTempSeen, coolDutyStreakMinutes
        case unlockedBadgeIds, pinnedBadgeIds, ownedDecorIds, unlockedThemeRawValues, diaryEntries, room
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let nowEpoch = Int64(Date().timeIntervalSince1970)
        self.init(
            level: try c.decodeIfPresent(Int.self, forKey: .level) ?? 1,
            xp: try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0,
            pawCoins: try c.decodeIfPresent(Int.self, forKey: .pawCoins) ?? 0,
            mood: try c.decodeIfPresent(Double.self, forKey: .mood) ?? 82.0,
            energy: try c.decodeIfPresent(Double.self, forKey: .energy) ?? 86.0,
            focus: try c.decodeIfPresent(Double.self, forKey: .focus) ?? 78.0,
            bond: try c.decodeIfPresent(Double.self, forKey: .bond) ?? 35.0,
            coffeesDrunk: try c.decodeIfPresent(Int.self, forKey: .coffeesDrunk) ?? 0,
            petsCount: try c.decodeIfPresent(Int.self, forKey: .petsCount) ?? 0,
            ballsChased: try c.decodeIfPresent(Int.self, forKey: .ballsChased) ?? 0,
            plantsWatered: try c.decodeIfPresent(Int.self, forKey: .plantsWatered) ?? 0,
            lastActiveTimestamp: try c.decodeIfPresent(Int64.self, forKey: .lastActiveTimestamp) ?? nowEpoch,
            totalCompanionMinutes: try c.decodeIfPresent(Int.self, forKey: .totalCompanionMinutes) ?? 0,
            aiCodingMinutes: try c.decodeIfPresent(Int.self, forKey: .aiCodingMinutes) ?? 0,
            localLLMMinutes: try c.decodeIfPresent(Int.self, forKey: .localLLMMinutes) ?? 0,
            musicMinutes: try c.decodeIfPresent(Int.self, forKey: .musicMinutes) ?? 0,
            randomEventsCompleted: try c.decodeIfPresent(Int.self, forKey: .randomEventsCompleted) ?? 0,
            peakSocTempSeen: try c.decodeIfPresent(Double.self, forKey: .peakSocTempSeen) ?? 0,
            coolDutyStreakMinutes: try c.decodeIfPresent(Int.self, forKey: .coolDutyStreakMinutes) ?? 0,
            unlockedBadgeIds: try c.decodeIfPresent([String].self, forKey: .unlockedBadgeIds) ?? [],
            pinnedBadgeIds: try c.decodeIfPresent([String].self, forKey: .pinnedBadgeIds) ?? [],
            ownedDecorIds: try c.decodeIfPresent([String].self, forKey: .ownedDecorIds) ?? RoomDecorItem.defaultOwnedIds,
            unlockedThemeRawValues: try c.decodeIfPresent([String].self, forKey: .unlockedThemeRawValues) ?? RoomTheme.freeThemeRawValues,
            diaryEntries: try c.decodeIfPresent([DutyLogEntry].self, forKey: .diaryEntries) ?? [],
            room: try c.decodeIfPresent(RoomInteractiveState.self, forKey: .room) ?? RoomInteractiveState()
        )
    }

    public var xpForNextLevel: Int {
        100 + max(0, level - 1) * 60
    }

    public var levelProgress: Double {
        let req = Double(max(1, xpForNextLevel))
        return min(1.0, max(0.0, Double(xp) / req))
    }

    public var careerTitle: String {
        switch level {
        case ...4: return L("见习值班小宠", "Junior Desk Buddy")
        case 5...14: return L("机房运维专员", "Hardware Ops Specialist")
        case 15...29: return L("全栈 AI 架构宠", "Full-Stack AI Architect")
        case 30...49: return L("首席算力值班官", "Chief Compute Officer")
        default: return L("传说暖屋守护神", "Legendary Cozy Guardian")
        }
    }

    /// Awards XP (auto-leveling across multiple levels if needed), PawCoins,
    /// and clamps mood/energy/focus/bond strictly within `0...100`.
    public mutating func gainXP(
        _ amount: Int,
        coins: Int = 0,
        moodDelta: Double = 0,
        energyDelta: Double = 0,
        bondDelta: Double = 0,
        focusDelta: Double = 0
    ) {
        if amount > 0 {
            xp += amount
            while xp >= xpForNextLevel {
                xp -= xpForNextLevel
                level += 1
            }
        }
        pawCoins = max(0, pawCoins + coins)
        mood = Self.clampStat(mood + moodDelta)
        energy = Self.clampStat(energy + energyDelta)
        focus = Self.clampStat(focus + focusDelta)
        bond = Self.clampStat(bond + bondDelta)
    }

    internal static func clampStat(_ value: Double) -> Double {
        min(100.0, max(0.0, value))
    }
}

// MARK: - PetLifeStore (JSON Disk Persistence)

/// Thread-safe persistent store for `PetLifeState` & `RoomInteractiveState`.
/// Defaults to `~/Library/Application Support/PawStat/pet_life_v1.json` and degrades
/// gracefully on sandbox or disk errors without crashing.
public final class PetLifeStore: @unchecked Sendable {
    public static var defaultStorageURL: URL {
        FileManager.pawStatApplicationSupportDirectory
            .appendingPathComponent("pet_life_v1.json", isDirectory: false)
    }

    public let storageURL: URL
    private let lock = NSLock()

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL
    }

    public func load() -> PetLifeState {
        lock.lock()
        defer { lock.unlock() }

        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path) else {
            return .defaultState
        }
        do {
            let data = try Data(contentsOf: storageURL)
            return try JSONDecoder().decode(PetLifeState.self, from: data)
        } catch {
            return .defaultState
        }
    }

    public func save(_ state: PetLifeState) {
        lock.lock()
        defer { lock.unlock() }

        do {
            let fm = FileManager.default
            let parentDir = storageURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: parentDir.path) {
                try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(state)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Gracefully ignore sandbox/filesystem write errors without crashing.
        }
    }
}
