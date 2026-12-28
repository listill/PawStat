#if os(macOS)
import SwiftUI
import AppKit
import PawStatCore
import PawStatPixelScene

enum CareerSubTab: String, CaseIterable, Identifiable {
    case shopAndTheme = "shopAndTheme"
    case badgeWall = "badgeWall"
    case dutyDiary = "dutyDiary"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .shopAndTheme: return L("暖屋像素杂货铺", "Cozy Pixel Shop")
        case .badgeWall: return L("像素勋章墙", "Badge Wall")
        case .dutyDiary: return L("值班回忆日记", "Duty Diary")
        }
    }

    var symbol: String {
        switch self {
        case .shopAndTheme: return "storefront"
        case .badgeWall: return "rosette"
        case .dutyDiary: return "book.closed"
        }
    }
}

private enum PendingShopPurchase: Identifiable {
    case decor(RoomDecorItem)
    case theme(RoomTheme)

    var id: String {
        switch self {
        case .decor(let item): return "decor-\(item.id)"
        case .theme(let roomTheme): return "theme-\(roomTheme.rawValue)"
        }
    }

    var name: String {
        switch self {
        case .decor(let item): return item.name
        case .theme(let roomTheme): return roomTheme.displayName
        }
    }

    var categoryBadge: String {
        switch self {
        case .decor(let item): return item.slot.displayName
        case .theme: return L("空间主题", "Room Theme")
        }
    }

    var descriptionText: String {
        switch self {
        case .decor(let item): return item.description
        case .theme(let roomTheme):
            switch roomTheme {
            case .nordicWarm: return L("蜂蜜橡木地板与暖奶油墙面的阳光书房", "Sunlit study with honey oak floors & warm cream walls")
            case .matchaTea: return L("清新抹茶墙面与日式纸障的治愈茶室", "Soothing tea room with matcha walls & shoji screens")
            case .sunsetLoft: return L("橘红暮色与落日暖影交织的阁楼空间", "Loft bathed in tangerine twilight & golden sunset shadows")
            case .midnightDesk: return L("深邃静谧的深夜台灯专注工作台", "Quiet late-night focus desk under a warm lamp")
            case .retroStudio: return L("90 年代暖红砖墙与复古柚木创意工作室", "90s creative studio with warm red brick & vintage teak")
            case .orbitalDeck: return L("弧形全景星空舷窗与环星球的深空轨道站", "Deep-space orbital deck with panoramic starfield viewport")
            }
        }
    }

    var cost: Int {
        switch self {
        case .decor(let item): return item.cost
        case .theme(let roomTheme): return roomTheme.unlockCost
        }
    }
}

@MainActor
enum ShopPixelAssetCache {
    private static var decorCache: [String: NSImage] = [:]
    private static var themeCache: [RoomTheme: NSImage] = [:]
    private static var navIconCache: [String: NSImage] = [:]
    private static var diaryIconCache: [DutyLogCategory: NSImage] = [:]
    private static var guardianIconCache: [String: NSImage] = [:]
    private static var awningCached: NSImage?
    private static var fishCoinCached: NSImage?
    private static var dutyBadgeCache: [String: NSImage] = [:]
    private static var roundedBadgeCache: [String: NSImage] = [:]
    private static var studioStageCache: [String: NSImage] = [:]

    private static func genomeFingerprint(_ genome: PetGenome) -> String {
        let p = genome.palette
        let m = genome.markings
        let a = genome.accessories
        return "\(genome.petId)|\(genome.species.rawValue)|\(genome.bodyType.rawValue)|\(genome.eyeStyle.rawValue)|\(genome.earStyle.rawValue)|\(p.primaryFur)|\(p.secondaryFur)|\(p.bellyFur)|\(p.earInner)|\(p.eyes)|\(p.secondaryEye)|\(p.nose)|\(p.collar)|\(m.whitePaws ? 1 : 0)\(m.whiteTailTip ? 1 : 0)\(m.foreheadM ? 1 : 0)\(m.eyePatch.rawValue)\(m.blush ? 1 : 0)\(m.whiskers ? 1 : 0)\(m.whiteScarf ? 1 : 0)\(m.backStripes ? 1 : 0)|\(a.collarBell ? 1 : 0)\(a.cyberVisorColor)\(a.headwear.rawValue)\(a.eyewear.rawValue)\(a.neckwear.rawValue)\(a.handProp.rawValue)"
    }

    static func dutyBadgeImage(genome: PetGenome, state: PetActivityState, displaySize: CGFloat) -> NSImage? {
        let key = "\(genomeFingerprint(genome))|\(state.rawValue)|\(Int(displaySize))"
        if let hit = dutyBadgeCache[key] { return hit }
        if dutyBadgeCache.count > 24 { dutyBadgeCache.removeAll(keepingCapacity: true) }
        guard let cg = DutyBadgeRenderer.renderCGImage(genome: genome, state: state) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: displaySize, height: displaySize))
        dutyBadgeCache[key] = img
        return img
    }

    static func roundedDutyBadgeImage(
        genome: PetGenome,
        state: PetActivityState,
        pixelSize: Int,
        cornerRadiusRatio: Double,
        displaySize: CGFloat
    ) -> NSImage? {
        let key = "\(genomeFingerprint(genome))|\(state.rawValue)|\(pixelSize)|\(Int(cornerRadiusRatio * 100))|\(Int(displaySize))"
        if let hit = roundedBadgeCache[key] { return hit }
        if roundedBadgeCache.count > 36 { roundedBadgeCache.removeAll(keepingCapacity: true) }
        guard let cg = DutyBadgeRenderer.renderRoundedCGImage(
            genome: genome,
            state: state,
            pixelSize: pixelSize,
            cornerRadiusRatio: cornerRadiusRatio
        ) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: displaySize, height: displaySize))
        roundedBadgeCache[key] = img
        return img
    }

    static func studioStageImage(genome: PetGenome, state: PetActivityState) -> NSImage? {
        let key = "\(genomeFingerprint(genome))|\(state.rawValue)"
        if let hit = studioStageCache[key] { return hit }
        if studioStageCache.count > 16 { studioStageCache.removeAll(keepingCapacity: true) }
        guard let cg = ShopPixelRenderer.renderStudioStageCGImage(genome: genome, state: state) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        studioStageCache[key] = img
        return img
    }

    static func navIconImage(for id: String) -> NSImage? {
        if let hit = navIconCache[id] { return hit }
        guard let cg = ShopPixelRenderer.renderNavIconCGImage(id: id) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        navIconCache[id] = img
        return img
    }

    static func guardianIconImage(for id: String) -> NSImage? {
        if let hit = guardianIconCache[id] { return hit }
        guard let cg = ShopPixelRenderer.renderGuardianIconCGImage(id: id) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        guardianIconCache[id] = img
        return img
    }

    static func diaryIconImage(for category: DutyLogCategory) -> NSImage? {
        if let hit = diaryIconCache[category] { return hit }
        guard let cg = ShopPixelRenderer.renderDiaryIconCGImage(category: category) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        diaryIconCache[category] = img
        return img
    }

    static func decorImage(itemId: String) -> NSImage? {
        if let hit = decorCache[itemId] { return hit }
        guard let cg = ShopPixelRenderer.renderDecorPreviewCGImage(itemId: itemId) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        decorCache[itemId] = img
        return img
    }

    static func themeImage(theme: RoomTheme) -> NSImage? {
        if let hit = themeCache[theme] { return hit }
        guard let cg = ShopPixelRenderer.renderThemePreviewCGImage(theme: theme) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        themeCache[theme] = img
        return img
    }

    static func awningImage() -> NSImage? {
        if let hit = awningCached { return hit }
        guard let cg = ShopPixelRenderer.renderAwningStripCGImage(width: 320, height: 20) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        awningCached = img
        return img
    }

    static func fishCoinImage() -> NSImage? {
        if let hit = fishCoinCached { return hit }
        guard let cg = ShopPixelRenderer.renderFishCoinCGImage() else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        fishCoinCached = img
        return img
    }
}

@MainActor
private enum BadgePixelAssetCache {
    private static var cache: [String: NSImage] = [:]

    static func badgeImage(badge: PawBadgeDefinition, unlocked: Bool) -> NSImage? {
        let key = "\(badge.id)-\(unlocked ? "1" : "0")"
        if let hit = cache[key] { return hit }
        guard let cg = BadgePixelRenderer.renderBadgeCGImage(badge: badge, unlocked: unlocked) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache[key] = img
        return img
    }
}

private enum DiaryFilterKind: String, CaseIterable, Identifiable {
    case all = "all"
    case badge = "badge"
    case interaction = "interaction"
    case shop = "shop"
    case welcome = "welcome"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return L("全部", "All")
        case .badge: return L("勋章", "Badges")
        case .interaction: return L("互动", "Play")
        case .shop: return L("桌搭", "Decor")
        case .welcome: return L("重逢", "Reunion")
        }
    }

    func matches(_ entry: DutyLogEntry) -> Bool {
        switch self {
        case .all: return true
        case .badge: return entry.category == .badge || entry.category == .milestone
        case .interaction: return entry.category == .interaction || entry.category == .duty
        case .shop: return entry.category == .shop
        case .welcome: return entry.category == .welcome
        }
    }
}

private enum ShopkeeperMessage {
    case welcome
    case purchased(PendingShopPurchase)
    case cancelled
    case switchedTheme(RoomTheme)
    case hoverThemeCurrent(RoomTheme)
    case hoverThemeOwned(RoomTheme)
    case hoverThemeLocked(RoomTheme)
    case equippedDecor(RoomDecorItem)
    case hoverDecorEquipped(RoomDecorItem)
    case hoverDecorOwned(RoomDecorItem)
    case hoverDecorLocked(RoomDecorItem)

    var text: String {
        switch self {
        case .welcome:
            return L("欢迎光临暖屋杂货铺！挑件喜欢的摆件带回家吧～", "Welcome to the Cozy Pixel Shop! Pick a favorite item to bring home~")
        case .purchased(let target):
            return L("谢谢惠顾！已消费 \(target.cost) 鱼干换回「\(target.name)」，马上帮你摆进暖屋啦～", "Thank you! Spent \(target.cost) Fish Coins for \"\(target.name)\" — placing it in your cozy room now~")
        case .cancelled:
            return L("慢慢挑不着急，多陪伴和互动就能攒够小鱼干随时再来逛～", "No rush! Hang out and play to earn more Fish Coins anytime~")
        case .switchedTheme(let rt):
            return L("已经切换到「\(rt.displayName)」啦，快回温馨小屋看看新装潢！", "Switched to \"\(rt.displayName)\"! Head back to your Cozy Room to admire the new look!")
        case .hoverThemeCurrent(let rt):
            return L("当前正是「\(rt.displayName)」主题，随时可以搭配不同桌搭摆件哦！", "\"\(rt.displayName)\" is currently active — mix and match with any desk decor!")
        case .hoverThemeOwned(let rt):
            return L("「\(rt.displayName)」已拥有，点击就能一键换装！", "You already own \"\(rt.displayName)\" — click to apply it right away!")
        case .hoverThemeLocked(let rt):
            return L("「\(rt.displayName)」超有氛围感！点击看看确认账单吧～", "\"\(rt.displayName)\" has such great vibes! Click to preview the checkout receipt~")
        case .equippedDecor(let item):
            return L("已经把「\(item.name)」摆放到\(item.slot.displayName)啦，超搭！", "Placed \"\(item.name)\" on \(item.slot.displayName) — looks amazing!")
        case .hoverDecorEquipped(let item):
            return L("「\(item.name)」正摆在你的\(item.slot.displayName)上呢～", "\"\(item.name)\" is currently displayed on your \(item.slot.displayName)~")
        case .hoverDecorOwned(let item):
            return L("这件「\(item.name)」已经买过啦，点一下就能摆上桌面！", "You already own \"\(item.name)\" — click to place it in your room!")
        case .hoverDecorLocked(let item):
            return L("「\(item.name)」摆在\(item.slot.displayName)一定超好看，要带它回家吗？", "\"\(item.name)\" would look adorable on \(item.slot.displayName) — want to bring it home?")
        }
    }
}

struct PetCareerHubView: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme
    @Binding var selectedSubTab: CareerSubTab
    @Binding var showWeeklyReportSheet: Bool
    @Binding var showMonthlyReportSheet: Bool

    @State private var diaryFilter: DiaryFilterKind = .all
    @State private var pendingPurchase: PendingShopPurchase? = nil
    @State private var shopkeeperMessage: ShopkeeperMessage = .welcome

    private static let diaryTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd HH:mm"
        return f
    }()

    var body: some View {
        let _ = controller.appLanguage
        let life = controller.petLife

        ScrollView {
            VStack(spacing: 16) {
                careerHeroCard(life)

                // 3-Segment Warm Wood Pixel Sub-Tab Tray
                let subTrayBg = theme.isDark ? Color(hex: 0x1A110C) : Color(hex: 0xDFCCA8)
                let subTrayBorder = theme.isDark ? Color(hex: 0x5A3A24) : Color(hex: 0xA67C52)
                let subActiveBg = theme.isDark ? Color(hex: 0x4A3121) : Color(hex: 0xFFFDF7)
                let subActiveBorder = theme.isDark ? Color(hex: 0xD9A05B) : Color(hex: 0x2B2026)
                let subActiveShadow = theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x6F482D)
                let subActiveText = theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
                let subInactiveText = theme.isDark ? Color(hex: 0xC9B093) : Color(hex: 0x5C402B)

                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        ForEach(CareerSubTab.allCases) { tab in
                            let active = selectedSubTab == tab
                            let badgeCountSuffix = tab == .badgeWall ? " (\(life.unlockedBadgeIds.count)/\(PawBadgeDefinition.allBadges.count))" : ""
                            Button {
                                selectedSubTab = tab
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: tab.symbol)
                                        .font(.system(size: 11.5, weight: active ? .bold : .semibold))
                                        .foregroundStyle(active ? Color(hex: 0xD97706) : subInactiveText)
                                    Text("\(tab.displayName)\(badgeCountSuffix)")
                                        .font(.system(size: 12, weight: active ? .bold : .semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(active ? subActiveText : subInactiveText)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6.5)
                                .background(active ? subActiveBg : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(alignment: .top) {
                                    if active {
                                        Rectangle()
                                            .fill(theme.isDark ? Color(hex: 0xFBBF24) : Color(hex: 0xF59E0B))
                                            .frame(height: 2)
                                            .padding(.horizontal, 4)
                                    }
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(active ? subActiveBorder : Color.clear, lineWidth: 1.2)
                                )
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(active ? subActiveShadow : Color.clear)
                                        .offset(y: 1.5)
                                )
                                .pawInteractive(cornerRadius: 5, hoverOpacity: active ? 0.04 : 0.10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 3.5)
                    .padding(.bottom, 5)
                    .background(subTrayBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(subTrayBorder, lineWidth: 1.2))

                    Spacer()

                    HStack(spacing: 6) {
                        if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                            Image(nsImage: coinImg)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 15, height: 15)
                        } else {
                            Image(systemName: "fish.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.accentAmber)
                        }
                        Text(L("鱼干余额 \(life.pawCoins)", "\(life.pawCoins) Fish Coins"))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(subActiveText)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(subActiveBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(subTrayBorder, lineWidth: 1.2))
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(subActiveShadow)
                            .offset(y: 1.5)
                    )
                }

                switch selectedSubTab {
                case .shopAndTheme:
                    shopAndThemeSection(life)
                case .badgeWall:
                    badgeWallSection(life)
                case .dutyDiary:
                    dutyDiarySection(life)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(24)
            .pawThinOverlayScroll()
        }
        .scrollIndicators(.automatic)
        .background(theme.isDark ? Color(hex: 0x1B1410) : Color(hex: 0xF2E6D2))
        .sheet(item: $pendingPurchase) { target in
            ShopPurchaseConfirmSheet(
                target: target,
                controller: controller,
                theme: theme,
                onConfirmed: { purchasedTarget in
                    shopkeeperMessage = .purchased(purchasedTarget)
                },
                onCancelled: {
                    shopkeeperMessage = .cancelled
                }
            )
        }
    }

    // MARK: - Top Career Hero Card (Warm Walnut × Parchment Pixel RPG Card)

    private func careerHeroCard(_ life: PetLifeState) -> some View {
        let totalInteractions = life.petsCount + life.coffeesDrunk + life.ballsChased + life.plantsWatered + life.randomEventsCompleted
        let heroTextPrimary = theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
        let heroTextSecondary = theme.isDark ? Color(hex: 0xDFC6AA) : Color(hex: 0x5C402B)
        let heroTrackBg = theme.isDark ? Color(hex: 0x1A110C) : Color(hex: 0xDFCCA8)
        let heroShadow = theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x7A4F30).opacity(0.45)

        return VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                // Carved Walnut Pixel Portrait Frame
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(theme.isDark ? Color(hex: 0x1E140E) : Color(hex: 0xFFFDF7))
                        .frame(width: 90, height: 90)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(theme.isDark ? Color(hex: 0x9C6A43) : Color(hex: 0x5A3A24), lineWidth: 2.5)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x4E2F19))
                                .offset(y: 2.5)
                        )
                    if let img = ShopPixelAssetCache.dutyBadgeImage(genome: controller.genome, state: controller.snapshot.petActivityState, displaySize: 82) {
                        Image(nsImage: img)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 82, height: 82)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(controller.genome.name)
                            .font(.system(size: 17.5, weight: .bold))
                            .foregroundStyle(heroTextPrimary)
                        Text("Lv.\(life.level)")
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x3B2314))
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 2.5)
                            .background(Color(hex: 0xFBBF24))
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .stroke(Color(hex: 0x92400E), lineWidth: 1.2)
                            )
                        Text(life.careerTitle)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(heroTextSecondary)
                        Text("· \(controller.genome.species.displayName)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(heroTextSecondary.opacity(0.8))
                    }

                    // Compute XP Bar
                    HStack(spacing: 10) {
                        Text(L("算力经验", "Compute XP"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(heroTextSecondary)
                        PixelSegmentBar(
                            progress: life.levelProgress,
                            segments: 24,
                            activeColor: Color(hex: 0xF59E0B),
                            trackColor: heroTrackBg,
                            height: 7,
                            spacing: 2
                        )
                        Text("\(life.xp) / \(life.xpForNextLevel) XP")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(heroTextPrimary)
                            .monospacedDigit()
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    // Summary KPI Chips
                    HStack(spacing: 10) {
                        miniStatChip(L("陪伴", "Together"), L("\(life.totalCompanionMinutes) 分钟", "\(life.totalCompanionMinutes)m"))
                        miniStatChip(L("AI 编程", "AI Coding"), L("\(life.aiCodingMinutes) 分钟", "\(life.aiCodingMinutes)m"))
                        miniStatChip(L("互动", "Play"), L("\(totalInteractions) 次", "\(totalInteractions)"))
                        miniStatChip(L("勋章", "Badges"), "\(life.unlockedBadgeIds.count) / \(PawBadgeDefinition.allBadges.count)")
                    }
                }

                Spacer(minLength: 10)

                // Primary CTAs: Weekly Duty Report + 30-Day Monthly Battle Report Long Poster
                VStack(alignment: .trailing, spacing: 8) {
                    Button {
                        showWeeklyReportSheet = true
                    } label: {
                        HStack(spacing: 7) {
                            if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                                Image(nsImage: coinImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 15, height: 15)
                            } else {
                                Image(systemName: "doc.richtext")
                                    .font(.system(size: 12.5, weight: .bold))
                            }
                            Text(L("生成像素每周值班报", "Weekly Pixel Report"))
                                .font(.system(size: 12.5, weight: .bold))
                        }
                        .foregroundStyle(Color(hex: 0x3B2314))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8.5)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: 0xFCD34D), Color(hex: 0xF59E0B)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(hex: 0x92400E), lineWidth: 1.5)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(hex: 0x5A3316))
                                .offset(y: 2.5)
                        )
                        .pawInteractive(cornerRadius: 6, hoverOpacity: 0.08)
                    }
                    .buttonStyle(.plain)

                    Button {
                        showMonthlyReportSheet = true
                    } label: {
                        HStack(spacing: 6.5) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFCD34D))
                            Text(L("30 天月度战绩长图", "30-Day Monthly Poster"))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFEF3C7))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7.5)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: 0x5A3A24), Color(hex: 0x3D2518)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(hex: 0xD9A05B).opacity(0.85), lineWidth: 1.4)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(hex: 0x1D110A))
                                .offset(y: 2)
                        )
                        .pawInteractive(cornerRadius: 6, hoverOpacity: 0.12)
                    }
                    .buttonStyle(.plain)
                }
            }

            Rectangle()
                .fill(shopWoodBorder.opacity(0.45))
                .frame(height: 1)

            // 4-Stat Anti-Anxiety Status Bars (Zero Circular Rings!)
            HStack(spacing: 12) {
                fourStatTile(label: L("心情", "Mood"), value: life.mood, color: theme.accentGreen)
                fourStatTile(label: L("精力", "Energy"), value: life.energy, color: theme.accentAmber)
                fourStatTile(label: L("专注", "Focus"), value: life.focus, color: theme.accentBlue)
                fourStatTile(label: L("亲密度", "Bond"), value: life.bond, color: Color(hex: 0xEC4899))
            }
        }
        .padding(18)
        .background(shopOuterBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(shopWoodBorder, lineWidth: 1.6))
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(heroShadow)
                .offset(y: 2.5)
        )
    }

    private func miniStatChip(_ title: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(theme.isDark ? Color(hex: 0xC9B093) : Color(hex: 0x7A5536))
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12))
                .monospacedDigit()
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(shopCardBg)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(shopWoodBorder.opacity(0.75), lineWidth: 1))
    }

    private func fourStatTile(label: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.isDark ? Color(hex: 0xDFC6AA) : Color(hex: 0x5C402B))
                Spacer()
                Text(String(format: "%.0f%%", value))
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12))
                    .monospacedDigit()
            }
            PixelSegmentBar(
                progress: value / 100.0,
                segments: 14,
                activeColor: color,
                trackColor: theme.isDark ? Color(hex: 0x1A110C) : Color(hex: 0xDFCCA8),
                height: 6,
                spacing: 2
            )
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .frame(maxWidth: .infinity)
        .background(shopCardBg)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(shopWoodBorder.opacity(0.8), lineWidth: 1.1))
    }

    // MARK: - Sub-Tab 1: 暖屋像素杂货铺 · PAW SHOP (Pixel Storefront, 1F Theme Showcase, 2F Wooden Decor Shelves & Custom Tints)

    private var shopOuterBg: Color {
        theme.isDark ? Color(hex: 0x231B16) : Color(hex: 0xFAF3E6)
    }

    private var shopCardBg: Color {
        theme.isDark ? Color(hex: 0x2C211B) : Color(hex: 0xFFFDF8)
    }

    private var shopWoodBorder: Color {
        theme.isDark ? Color(hex: 0x5E412D) : Color(hex: 0xB88B63)
    }

    private var shopWoodPlankTop: Color {
        theme.isDark ? Color(hex: 0x6F4A30) : Color(hex: 0xC69668)
    }

    private var shopWoodPlankBottom: Color {
        theme.isDark ? Color(hex: 0x472E1E) : Color(hex: 0x8F623D)
    }

    private var shopSignboardBg: Color {
        theme.isDark ? Color(hex: 0x3A2619) : Color(hex: 0x5A3A24)
    }

    private func shopAndThemeSection(_ life: PetLifeState) -> some View {
        let room = life.room

        return VStack(spacing: 16) {
            // PIXEL STOREFRONT SHELL
            VStack(spacing: 0) {
                // 0. Full-Width Scalloped Pixel Striped Awning
                if let awning = ShopPixelAssetCache.awningImage() {
                    Image(nsImage: awning)
                        .interpolation(.none)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .clipped()
                }

                VStack(spacing: 18) {
                    // Storefront Wooden Signboard & Pet Shopkeeper Counter
                    HStack(spacing: 14) {
                        // Left: Wooden Signboard
                        HStack(spacing: 7) {
                            Text(L("暖屋像素杂货铺", "Cozy Pixel Shop"))
                                .font(.system(size: 15.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFEF3C7))
                            Text("PAW SHOP")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0x3B2314))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: 0xFBBF24))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(shopSignboardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color(hex: 0xD9A979).opacity(0.65), lineWidth: 1.5)
                        )

                        // Center: Live Pet Shopkeeper + Dynamic Speech Bubble
                        HStack(spacing: 10) {
                            ZStack(alignment: .bottom) {
                                if let img = ShopPixelAssetCache.roundedDutyBadgeImage(genome: controller.genome, state: .idle, pixelSize: 96, cornerRadiusRatio: 0.20, displaySize: 48) {
                                    Image(nsImage: img)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: 48, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(shopWoodBorder, lineWidth: 1.5))
                                }
                                Text(L("值班店长", "Shopkeep"))
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(Color(hex: 0xFEF3C7))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color(hex: 0x5A3A24))
                                    .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                    .offset(y: 4)
                            }
                            .padding(.bottom, 3)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("\(controller.genome.name) 店长说：", "Shopkeep \(controller.genome.name):"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.isDark ? Color(hex: 0xE7C8A6) : Color(hex: 0x8A5A36))
                                Text(shopkeeperMessage.text)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(shopCardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(shopWoodBorder, lineWidth: 1.2))
                        }

                        // Right: Golden Pixel Fish Coin Purse Plaque
                        HStack(spacing: 7) {
                            if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                                Image(nsImage: coinImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 22, height: 22)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L("我的小鱼干", "Fish Coins"))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(Color(hex: 0xE7D5C0))
                                Text(L("\(life.pawCoins) 鱼干", "\(life.pawCoins) Coins"))
                                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: 0xFDE047))
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(shopSignboardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0xF59E0B).opacity(0.6), lineWidth: 1.5))
                    }

                    // 1F: 空间装潢橱窗 (6 Room Themes with 76x44 Pixel Diorama Thumbnails)
                    VStack(alignment: .leading, spacing: 10) {
                        shopFloorHeader(
                            floorTag: "1F",
                            title: L("空间装潢", "Room Themes"),
                            trailing: L("已解锁 \(life.unlockedThemeRawValues.count) / \(RoomTheme.allCases.count)", "Unlocked \(life.unlockedThemeRawValues.count) / \(RoomTheme.allCases.count)")
                        )

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)
                            ],
                            spacing: 12
                        ) {
                            ForEach(RoomTheme.allCases) { rt in
                                let isCurrent = room.theme == rt
                                let isUnlocked = life.unlockedThemeRawValues.contains(rt.rawValue) || rt.unlockCost == 0
                                let canAfford = life.pawCoins >= rt.unlockCost

                                Button {
                                    if isUnlocked {
                                        controller.selectOrPurchaseTheme(rt)
                                        shopkeeperMessage = .switchedTheme(rt)
                                    } else {
                                        pendingPurchase = .theme(rt)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ZStack(alignment: .topTrailing) {
                                            if let preview = ShopPixelAssetCache.themeImage(theme: rt) {
                                                Image(nsImage: preview)
                                                    .interpolation(.none)
                                                    .resizable()
                                                    .aspectRatio(76.0 / 44.0, contentMode: .fit)
                                                    .frame(maxWidth: .infinity)
                                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 6)
                                                            .stroke(isCurrent ? theme.accentAmber : shopWoodBorder, lineWidth: isCurrent ? 2 : 1.2)
                                                    )
                                            }
                                            if isCurrent {
                                                Text(L("使用中", "Active"))
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(Color(hex: 0x111214))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color(hex: 0xFBBF24))
                                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                                    .padding(5)
                                            } else if !isUnlocked {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(Color(hex: 0xFEF3C7))
                                                    .padding(4.5)
                                                    .background(Color(hex: 0x2B2026).opacity(0.78))
                                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                                    .padding(5)
                                            }
                                        }

                                        HStack(spacing: 6) {
                                            Text(rt.displayName)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(theme.textPrimary)
                                                .lineLimit(1)
                                            Spacer(minLength: 4)
                                            themeShopPriceTag(
                                                isCurrent: isCurrent,
                                                isUnlocked: isUnlocked,
                                                cost: rt.unlockCost,
                                                canAfford: canAfford
                                            )
                                        }
                                    }
                                    .padding(9)
                                    .background(shopCardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9)
                                            .stroke(isCurrent ? theme.accentAmber : shopWoodBorder, lineWidth: isCurrent ? 1.8 : 1.2)
                                    )
                                    .pawInteractive(cornerRadius: 9, hoverOpacity: 0.06)
                                }
                                .buttonStyle(.plain)
                                .onHover { hovering in
                                    if hovering {
                                        if isCurrent {
                                            shopkeeperMessage = .hoverThemeCurrent(rt)
                                        } else if isUnlocked {
                                            shopkeeperMessage = .hoverThemeOwned(rt)
                                        } else {
                                            shopkeeperMessage = .hoverThemeLocked(rt)
                                        }
                                    }
                                }
                            }
                        }

                        woodenShelfPlank
                    }

                    // 2F: 桌搭摆件木货架 (6 Slots · 16 Pixel Showcase Items)
                    VStack(alignment: .leading, spacing: 14) {
                        shopFloorHeader(
                            floorTag: "2F",
                            title: L("桌搭摆件", "Desk Decor"),
                            trailing: L("已收藏 \(life.ownedDecorIds.count) / \(RoomDecorItem.allItems.count) 件", "Collected \(life.ownedDecorIds.count) / \(RoomDecorItem.allItems.count)")
                        )

                        ForEach(RoomDecorSlot.allCases) { slot in
                            let slotItems = RoomDecorItem.items(for: slot)
                            let equipped = room.decorItem(for: slot)

                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Text(slot.displayName)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(Color(hex: 0xFEF3C7))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(shopSignboardBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    Text(L("当前摆放：\(equipped.name)", "Equipped: \(equipped.name)"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(theme.isDark ? Color(hex: 0xE7C8A6) : Color(hex: 0x784E2D))
                                    Spacer()
                                }

                                HStack(alignment: .top, spacing: 12) {
                                    ForEach(slotItems) { item in
                                        let isEquipped = equipped.id == item.id
                                        let isOwned = life.ownedDecorIds.contains(item.id) || item.cost == 0
                                        let canAfford = life.pawCoins >= item.cost

                                        Button {
                                            if isOwned {
                                                controller.purchaseOrEquipDecor(item.id)
                                                shopkeeperMessage = .equippedDecor(item)
                                            } else {
                                                pendingPurchase = .decor(item)
                                            }
                                        } label: {
                                            VStack(spacing: 8) {
                                                // Crisp 44×44 → 80×80 Nearest-Neighbor Pixel Preview
                                                if let img = ShopPixelAssetCache.decorImage(itemId: item.id) {
                                                    Image(nsImage: img)
                                                        .interpolation(.none)
                                                        .resizable()
                                                        .frame(width: 80, height: 80)
                                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                }

                                                VStack(spacing: 3) {
                                                    Text(item.name)
                                                        .font(.system(size: 12, weight: .bold))
                                                        .foregroundStyle(theme.textPrimary)
                                                        .lineLimit(1)
                                                    Text(item.description)
                                                        .font(.system(size: 10.5))
                                                        .foregroundStyle(theme.textMuted)
                                                        .multilineTextAlignment(.center)
                                                        .lineLimit(2)
                                                        .frame(minHeight: 28, alignment: .top)
                                                }

                                                decorShopPriceButton(
                                                    isEquipped: isEquipped,
                                                    isOwned: isOwned,
                                                    cost: item.cost,
                                                    canAfford: canAfford
                                                )
                                            }
                                            .padding(10)
                                            .frame(maxWidth: .infinity)
                                            .background(shopCardBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 9)
                                                    .stroke(isEquipped ? theme.accentGreen : shopWoodBorder, lineWidth: isEquipped ? 1.8 : 1.2)
                                            )
                                            .pawInteractive(cornerRadius: 9, hoverOpacity: 0.06)
                                        }
                                        .buttonStyle(.plain)
                                        .onHover { hovering in
                                            if hovering {
                                                if isEquipped {
                                                    shopkeeperMessage = .hoverDecorEquipped(item)
                                                } else if isOwned {
                                                    shopkeeperMessage = .hoverDecorOwned(item)
                                                } else {
                                                    shopkeeperMessage = .hoverDecorLocked(item)
                                                }
                                            }
                                        }
                                    }
                                }

                                woodenShelfPlank
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(shopOuterBg)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(shopWoodBorder, lineWidth: 2)
            )

            // 3. Warm Wood Custom Room Color Tint Palette Card (Preserved right beneath the Shop!)
            cardBox(L("自定义房间色温微调", "Custom Room Tint"), trailing: hasCustomTint(room) ? L("已自定义", "Custom") : L("默认主题色", "Theme Default")) {
                HStack(spacing: 10) {
                    optionalHexColorRow(
                        title: L("墙面色调", "Wall Tint"),
                        currentHex: room.customWallTintHex,
                        fallbackHex: defaultWallHex(for: room.theme)
                    ) { newHex in
                        controller.setCustomRoomTint(
                            wall: newHex,
                            floor: room.customFloorTintHex,
                            lamp: room.customLampAccentHex
                        )
                    }

                    optionalHexColorRow(
                        title: L("木地板色调", "Floor Tint"),
                        currentHex: room.customFloorTintHex,
                        fallbackHex: defaultFloorHex(for: room.theme)
                    ) { newHex in
                        controller.setCustomRoomTint(
                            wall: room.customWallTintHex,
                            floor: newHex,
                            lamp: room.customLampAccentHex
                        )
                    }

                    optionalHexColorRow(
                        title: L("台灯与氛围光", "Lamp Glow"),
                        currentHex: room.customLampAccentHex,
                        fallbackHex: "#FDE68A"
                    ) { newHex in
                        controller.setCustomRoomTint(
                            wall: room.customWallTintHex,
                            floor: room.customFloorTintHex,
                            lamp: newHex
                        )
                    }

                    Button {
                        controller.resetCustomRoomTints()
                    } label: {
                        Text(L("恢复默认", "Reset"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(theme.controlBg)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.borderDefault, lineWidth: 1))
                            .pawInteractive(cornerRadius: 7, hoverOpacity: 0.12)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasCustomTint(room))
                    .opacity(hasCustomTint(room) ? 1.0 : 0.45)
                }
            }
        }
    }

    private func shopFloorHeader(floorTag: String, title: String, trailing: String) -> some View {
        HStack(spacing: 8) {
            Text(floorTag)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(hex: 0x3B2314))
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(Color(hex: 0xFBBF24))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(theme.textPrimary)
            Spacer()
            Text(trailing)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.isDark ? Color(hex: 0xE7C8A6) : Color(hex: 0x8A5A36))
        }
    }

    private var woodenShelfPlank: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(shopWoodPlankTop)
                .frame(height: 3)
            Rectangle()
                .fill(shopWoodPlankBottom)
                .frame(height: 3)
            Rectangle()
                .fill(Color.black.opacity(theme.isDark ? 0.35 : 0.12))
                .frame(height: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
    }

    @ViewBuilder
    private func themeShopPriceTag(isCurrent: Bool, isUnlocked: Bool, cost: Int, canAfford: Bool) -> some View {
        if isCurrent {
            Text(L("当前主题", "Active"))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(theme.accentGreen)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(theme.accentGreen.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else if isUnlocked {
            Text(L("点击切换", "Apply"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(theme.controlBg)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            HStack(spacing: 3.5) {
                if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                    Image(nsImage: coinImg)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 12, height: 12)
                }
                Text(L("\(cost) 鱼干", "\(cost)"))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(canAfford ? Color(hex: 0x3B2314) : theme.textMuted)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(canAfford ? Color(hex: 0xFBBF24) : theme.controlBg)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }

    @ViewBuilder
    private func decorShopPriceButton(isEquipped: Bool, isOwned: Bool, cost: Int, canAfford: Bool) -> some View {
        if isEquipped {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 10))
                Text(L("已摆放", "Equipped"))
                    .font(.system(size: 10.5, weight: .bold))
            }
            .foregroundStyle(theme.accentGreen)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(theme.accentGreen.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.accentGreen.opacity(0.45), lineWidth: 1))
        } else if isOwned {
            Text(L("摆上桌面", "Place"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(theme.controlBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(shopWoodBorder.opacity(0.6), lineWidth: 1))
        } else {
            HStack(spacing: 4) {
                if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                    Image(nsImage: coinImg)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 13, height: 13)
                }
                Text(L("\(cost) 鱼干", "\(cost) Coins"))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(canAfford ? Color(hex: 0x3B2314) : theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(canAfford ? Color(hex: 0xFBBF24) : theme.controlBg)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(canAfford ? Color(hex: 0xD97706) : shopWoodBorder.opacity(0.55), lineWidth: 1)
            )
        }
    }

    // MARK: - Sub-Tab 2: 20 Pixel Badge Wall (Walnut & Velvet Honor Showcase)

    private func badgeWallSection(_ life: PetLifeState) -> some View {
        let unlockedSet = Set(life.unlockedBadgeIds)
        let pinnedSet = Set(life.pinnedBadgeIds)
        let pinnedBadges: [PawBadgeDefinition] = life.pinnedBadgeIds.prefix(3).compactMap {
            PawBadgeDefinition.badge(id: $0)
        }

        return VStack(spacing: 16) {
            // MARK: Top — 暖屋墙面实景展示架（3 槽位）
            VStack(spacing: 14) {
                // Warm Brass Header Plaque
                HStack(spacing: 10) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(Color(hex: 0xF59E0B))
                            .frame(width: 5.5, height: 5.5)
                        Text(L("暖屋墙面实景展示架", "Cozy Room Wall Shelf"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFEF3C7))
                        Text(L("· 同步挂在小屋右侧墙面", "· Synced to your room's right wall"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(hex: 0xE7C8A6))
                        Circle()
                            .fill(Color(hex: 0xF59E0B))
                            .frame(width: 5.5, height: 5.5)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0x6A4326), Color(hex: 0x4E2F19)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color(hex: 0xD9A05B).opacity(0.68), lineWidth: 1)
                    )

                    Spacer()

                    Text(L("展示槽位 \(pinnedBadges.count) / 3", "Slots \(pinnedBadges.count) / 3"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: 0xFDE68A))
                        .monospacedDigit()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.28))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(hex: 0xD9A05B).opacity(0.45), lineWidth: 1)
                        )
                }

                // 3 Horizontal Velvet Pedestals
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { slotIndex in
                        if slotIndex < pinnedBadges.count {
                            let badge = pinnedBadges[slotIndex]
                            let accentColor = colorFromHex(badge.accentHex)
                            Button {
                                controller.togglePinBadge(badge.id)
                            } label: {
                                VStack(spacing: 8) {
                                    HStack {
                                        Text(L("展位 #\(slotIndex + 1)", "Slot #\(slotIndex + 1)"))
                                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(Color(hex: 0xE7C8A6).opacity(0.85))
                                        Spacer()
                                        Text(badge.tier.displayName)
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(tierColor(badge.tier))
                                            .padding(.horizontal, 5.5)
                                            .padding(.vertical, 1.5)
                                            .background(tierColor(badge.tier).opacity(0.18))
                                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    }

                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(accentColor.opacity(0.14))
                                            .frame(width: 68, height: 68)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .stroke(Color(hex: 0xEAB308).opacity(0.55), lineWidth: 1.2)
                                            )
                                        if let img = BadgePixelAssetCache.badgeImage(badge: badge, unlocked: true) {
                                            Image(nsImage: img)
                                                .interpolation(.none)
                                                .resizable()
                                                .frame(width: 56, height: 56)
                                        } else {
                                            Image(systemName: badge.symbol)
                                                .font(.system(size: 24, weight: .semibold))
                                                .foregroundStyle(accentColor)
                                        }
                                    }

                                    VStack(spacing: 2) {
                                        Text(badge.name)
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundStyle(Color(hex: 0xFEF3C7))
                                            .lineLimit(1)
                                        Text(L("点击取下展示", "Click to unpin"))
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(Color(hex: 0xE7C8A6).opacity(0.82))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .frame(maxWidth: .infinity)
                                .background(
                                    LinearGradient(
                                        colors: [Color(hex: 0x2F141A), Color(hex: 0x210D12)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color(hex: 0xD9A05B).opacity(0.62), lineWidth: 1.3)
                                )
                                .pawInteractive(cornerRadius: 10, hoverOpacity: 0.10)
                            }
                            .buttonStyle(.plain)
                        } else {
                            // Recessed Velvet Empty Slot with Dashed Gold Border + Brass Hook
                            VStack(spacing: 8) {
                                HStack {
                                    Text(L("展位 #\(slotIndex + 1)", "Slot #\(slotIndex + 1)"))
                                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Color(hex: 0xC9A882).opacity(0.65))
                                    Spacer()
                                    Text(L("空展位", "Empty"))
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(Color(hex: 0xC9A882).opacity(0.65))
                                }

                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.black.opacity(0.24))
                                        .frame(width: 68, height: 68)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(
                                                    Color(hex: 0xD9A05B).opacity(0.38),
                                                    style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
                                                )
                                        )
                                    VStack(spacing: 4) {
                                        Circle()
                                            .fill(Color(hex: 0xD9A05B).opacity(0.75))
                                            .frame(width: 6, height: 6)
                                        Image(systemName: "pin")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundStyle(Color(hex: 0xD9A05B).opacity(0.48))
                                    }
                                }

                                Text(L("空展位 · 点击下方已解锁勋章挂上墙", "Empty · Click an unlocked badge below to pin"))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Color(hex: 0xC9A882).opacity(0.72))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .frame(minHeight: 28)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity)
                            .background(Color(hex: 0x220E13).opacity(0.86))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        Color(hex: 0xD9A05B).opacity(0.34),
                                        style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                                    )
                            )
                        }
                    }
                }
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x3D1D24), Color(hex: 0x2A1419)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color(hex: 0x7A4F30), lineWidth: 3)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color(hex: 0x3F2616), lineWidth: 1)
            )

            // MARK: Bottom — 20 枚像素勋章荣誉墙
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        Image(systemName: "rosette")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.accentAmber)
                        Text(L("20 枚像素勋章荣誉墙", "20 Pixel Honor Badges"))
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                    }
                    Spacer()
                    Text(L("已解锁 \(life.unlockedBadgeIds.count) / \(PawBadgeDefinition.allBadges.count) 枚 · 墙面已展示 \(life.pinnedBadgeIds.count) / 3 枚", "Unlocked \(life.unlockedBadgeIds.count)/\(PawBadgeDefinition.allBadges.count) · Pinned \(life.pinnedBadgeIds.count)/3"))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                        .monospacedDigit()
                }

                Text(L("每枚勋章均为 28×28 手绘像素徽章，实时追踪解锁进度；点击已解锁勋章即可一键「挂上暖屋墙面 / 取消展示」。", "Each badge is a 28×28 hand-drawn pixel emblem tracking live progress. Click any unlocked badge to pin or unpin it on your room wall."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible(), spacing: 11)], spacing: 11) {
                    ForEach(PawBadgeDefinition.allBadges) { badge in
                        let unlocked = unlockedSet.contains(badge.id)
                        let pinned = pinnedSet.contains(badge.id)
                        let accentColor = colorFromHex(badge.accentHex)
                        let prog = badge.progress(for: life)

                        Button {
                            if unlocked {
                                controller.togglePinBadge(badge.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                // 48×48 Hand-Drawn Pixel Badge in Velvet Display Cushion
                                ZStack {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(unlocked ? Color(hex: 0x2F171D) : theme.controlBg)
                                        .frame(width: 56, height: 56)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .stroke(
                                                    unlocked ? accentColor.opacity(0.65) : shopWoodBorder.opacity(0.6),
                                                    lineWidth: unlocked ? 1.4 : 1
                                                )
                                        )
                                    if let badgeImg = BadgePixelAssetCache.badgeImage(badge: badge, unlocked: unlocked) {
                                        Image(nsImage: badgeImg)
                                            .interpolation(.none)
                                            .resizable()
                                            .frame(width: 48, height: 48)
                                    } else {
                                        Image(systemName: unlocked ? badge.symbol : "lock.fill")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(unlocked ? accentColor : theme.textMuted)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 5) {
                                        Text(badge.name)
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundStyle(unlocked ? theme.textPrimary : theme.textSecondary)
                                            .lineLimit(1)
                                        Text(badge.tier.displayName)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(tierColor(badge.tier))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(tierColor(badge.tier).opacity(0.15))
                                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        HStack(spacing: 2.5) {
                                            if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                                                Image(nsImage: coinImg)
                                                    .interpolation(.none)
                                                    .resizable()
                                                    .frame(width: 11, height: 11)
                                            }
                                            Text(L("+\(badge.rewardCoins) 鱼干", "+\(badge.rewardCoins)"))
                                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(theme.accentAmber)
                                        }
                                        .fixedSize(horizontal: true, vertical: false)
                                    }

                                    Text(badge.description)
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.textSecondary)
                                        .lineLimit(1)

                                    // Real-Time Pixel Progress Bar + Exact Ratio or Unlocked Check
                                    HStack(spacing: 8) {
                                        PixelSegmentBar(
                                            progress: unlocked ? 1.0 : prog.ratio,
                                            segments: 12,
                                            activeColor: unlocked ? theme.accentGreen : accentColor,
                                            trackColor: theme.controlBg,
                                            height: 5,
                                            spacing: 1.5
                                        )
                                        if unlocked {
                                            Text(L("已达成 ✓", "Unlocked ✓"))
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(theme.accentGreen)
                                                .fixedSize(horizontal: true, vertical: false)
                                        } else {
                                            Text(prog.formattedText)
                                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                                .foregroundStyle(theme.textMuted)
                                                .monospacedDigit()
                                                .fixedSize(horizontal: true, vertical: false)
                                        }
                                    }
                                }

                                Spacer(minLength: 4)

                                if unlocked {
                                    Text(pinned ? L("已挂上墙面", "Pinned") : L("挂上暖屋墙面", "Pin to Wall"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(pinned ? Color(hex: 0x3B2314) : theme.textPrimary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5.5)
                                        .background(pinned ? Color(hex: 0xFBBF24) : theme.controlBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .stroke(pinned ? Color(hex: 0xD97706) : shopWoodBorder, lineWidth: 1)
                                        )
                                        .fixedSize(horizontal: true, vertical: false)
                                } else {
                                    Text(L("未解锁", "Locked"))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(theme.textMuted)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(theme.controlBg.opacity(0.65))
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }
                            .padding(11)
                            .background(shopCardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        pinned ? Color(hex: 0xF59E0B).opacity(0.85) : shopWoodBorder,
                                        lineWidth: pinned ? 1.6 : 1
                                    )
                            )
                            .opacity(unlocked ? 1.0 : 0.78)
                            .pawInteractive(cornerRadius: 10, hoverOpacity: unlocked ? 0.07 : 0.0)
                        }
                        .buttonStyle(.plain)
                        .disabled(!unlocked)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(shopOuterBg)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(shopWoodBorder, lineWidth: 1.5))
        }
    }

    // MARK: - Sub-Tab 3: Walnut Leather-Bound × Warm Parchment Pixel Duty Diary

    private func dutyDiarySection(_ life: PetLifeState) -> some View {
        let filtered = life.diaryEntries.filter { diaryFilter.matches($0) }
        let diaryTrayBg = theme.isDark ? Color(hex: 0x1A110C) : Color(hex: 0xDFCCA8)
        let diaryTrayBorder = theme.isDark ? Color(hex: 0x5A3A24) : Color(hex: 0xA67C52)
        let bookmarkActiveBg = theme.isDark ? Color(hex: 0x4A3121) : Color(hex: 0xFFFDF7)
        let bookmarkActiveBorder = theme.isDark ? Color(hex: 0xD9A05B) : Color(hex: 0x2B2026)
        let bookmarkShadow = theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x6F482D)
        let inkPrimary = theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x2B1C12)
        let inkSecondary = theme.isDark ? Color(hex: 0xD9C2A8) : Color(hex: 0x5C402B)
        let stitchColor = theme.isDark ? Color(hex: 0x7A4F30) : Color(hex: 0xC49A6C)

        return VStack(spacing: 0) {
            // Top Leather-Bound Walnut Journal Header
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0x22120C))
                        .frame(width: 34, height: 34)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(hex: 0xD9A05B).opacity(0.75), lineWidth: 1.4)
                        )
                    if let bookImg = ShopPixelAssetCache.diaryIconImage(for: .duty) {
                        Image(nsImage: bookImg)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "book.closed")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFBBF24))
                    }
                }

                HStack(spacing: 8) {
                    Text(L("暖屋值班手账", "Cozy Duty Diary"))
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                    Text("DUTY DIARY")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: 0xFDE68A))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(hex: 0x5A3A24))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(Color(hex: 0xD9A05B).opacity(0.6), lineWidth: 1)
                        )
                }

                Spacer()

                Text(L("共 \(filtered.count) 页回忆", "\(filtered.count) Memories"))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xFDE68A))
                    .monospacedDigit()
                    .padding(.horizontal, 9.5)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.28))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color(hex: 0xD9A05B).opacity(0.45), lineWidth: 1)
                    )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x452A1B), Color(hex: 0x2E1B11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Rectangle().fill(Color(hex: 0x9C6A43)).frame(height: 1.5)
                    Rectangle().fill(Color(hex: 0x1E120C)).frame(height: 1.5)
                }
            }

            // Warm Cream Parchment Journal Body
            VStack(alignment: .leading, spacing: 14) {
                // Pixel Bookmark Category Filter Bar
                HStack(spacing: 4) {
                    ForEach(DiaryFilterKind.allCases) { f in
                        let active = diaryFilter == f
                        Button {
                            diaryFilter = f
                        } label: {
                            HStack(spacing: 5) {
                                if active {
                                    Circle()
                                        .fill(Color(hex: 0xF59E0B))
                                        .frame(width: 5, height: 5)
                                }
                                Text(f.displayName)
                                    .font(.system(size: 11.5, weight: active ? .bold : .semibold))
                            }
                            .foregroundStyle(active ? inkPrimary : inkSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5.5)
                            .background(active ? bookmarkActiveBg : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                            .overlay(alignment: .top) {
                                if active {
                                    Rectangle()
                                        .fill(Color(hex: 0xF59E0B))
                                        .frame(height: 2)
                                        .padding(.horizontal, 3.5)
                                }
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .stroke(active ? bookmarkActiveBorder : Color.clear, lineWidth: 1.2)
                            )
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(active ? bookmarkShadow : Color.clear)
                                    .offset(y: 1.5)
                            )
                            .pawInteractive(cornerRadius: 4.5, hoverOpacity: active ? 0.04 : 0.10)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)
                .padding(.top, 3.5)
                .padding(.bottom, 5)
                .background(diaryTrayBg)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(diaryTrayBorder, lineWidth: 1.2))

                if filtered.isEmpty {
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            if let bookImg = ShopPixelAssetCache.diaryIconImage(for: .duty) {
                                Image(nsImage: bookImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 32, height: 32)
                            }
                            Text(L("暖屋手账这一页还是空的，去和 \(controller.genome.name) 泡杯热茶或玩会儿毛线球吧～", "This diary page is still blank — brew some tea or toss a yarn ball with \(controller.genome.name)~"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(inkSecondary)
                        }
                        .padding(.vertical, 30)
                        Spacer()
                    }
                    .background(shopCardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(shopWoodBorder.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    )
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, entry in
                            let catColor = diaryCategoryColor(entry.category)
                            HStack(alignment: .top, spacing: 12) {
                                // Left Stitched Timeline Spine
                                VStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                        .fill(catColor)
                                        .frame(width: 8, height: 8)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                                .stroke(Color(hex: 0x2B2026), lineWidth: 1)
                                        )
                                        .padding(.top, 14)

                                    if idx < filtered.count - 1 {
                                        Rectangle()
                                            .fill(Color.clear)
                                            .frame(width: 2)
                                            .frame(maxHeight: .infinity)
                                            .overlay(
                                                VStack(spacing: 3) {
                                                    ForEach(0..<4, id: \.self) { _ in
                                                        Rectangle()
                                                            .fill(stitchColor)
                                                            .frame(width: 2, height: 4)
                                                    }
                                                }
                                            )
                                    }
                                }
                                .frame(width: 12)

                                // Parchment Entry Card with 16×16 Hand-Crafted Pixel Icon
                                HStack(alignment: .top, spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(theme.isDark ? Color(hex: 0x201611) : Color(hex: 0xF4E6CE))
                                            .frame(width: 38, height: 38)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .stroke(catColor.opacity(0.65), lineWidth: 1.3)
                                            )
                                        if let iconImg = ShopPixelAssetCache.diaryIconImage(for: entry.category) {
                                            Image(nsImage: iconImg)
                                                .interpolation(.none)
                                                .resizable()
                                                .frame(width: 24, height: 24)
                                        } else {
                                            Image(systemName: entry.symbol)
                                                .font(.system(size: 13))
                                                .foregroundStyle(catColor)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 7) {
                                            Text(entry.title)
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundStyle(inkPrimary)
                                            Text(entry.category.displayName)
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundStyle(catColor)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(catColor.opacity(0.14))
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                        .stroke(catColor.opacity(0.35), lineWidth: 0.8)
                                                )
                                            Spacer()
                                            Text(Self.diaryTimeFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(entry.timestamp))))
                                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(inkSecondary)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2.5)
                                                .background(diaryTrayBg.opacity(0.75))
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                        .stroke(diaryTrayBorder.opacity(0.65), lineWidth: 0.8)
                                                )
                                        }
                                        Text(entry.detail)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(inkSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(shopCardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(shopWoodBorder.opacity(0.85), lineWidth: 1.2)
                                )
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(theme.isDark ? Color(hex: 0x120B07) : Color(hex: 0x8A5A36).opacity(0.28))
                                        .offset(y: 1.5)
                                )
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(shopOuterBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0x5A3A24), lineWidth: 2)
        )
    }

    // MARK: - Helpers

    private func cardBox<Content: View>(_ title: String, trailing: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                Text(trailing)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.borderDefault, lineWidth: 1))
    }

    private func hasCustomTint(_ room: RoomInteractiveState) -> Bool {
        room.customWallTintHex != nil || room.customFloorTintHex != nil || room.customLampAccentHex != nil
    }

    private func defaultWallHex(for theme: RoomTheme) -> String {
        switch theme {
        case .nordicWarm: return "#F5EFE6"
        case .matchaTea: return "#E8EFE4"
        case .sunsetLoft: return "#F4DEC8"
        case .midnightDesk: return "#242938"
        case .retroStudio: return "#EBE2D1"
        case .orbitalDeck: return "#1B2434"
        }
    }

    private func defaultFloorHex(for theme: RoomTheme) -> String {
        switch theme {
        case .nordicWarm: return "#C99A6B"
        case .matchaTea: return "#9CB089"
        case .sunsetLoft: return "#BA7A52"
        case .midnightDesk: return "#3A312C"
        case .retroStudio: return "#A77D55"
        case .orbitalDeck: return "#263246"
        }
    }

    private func themePreviewSwatch(_ rt: RoomTheme) -> Color {
        switch rt {
        case .nordicWarm: return Color(hex: 0xE5BA8C)
        case .matchaTea: return Color(hex: 0x8DB580)
        case .sunsetLoft: return Color(hex: 0xE68A5C)
        case .midnightDesk: return Color(hex: 0x2F364B)
        case .retroStudio: return Color(hex: 0xC69A6B)
        case .orbitalDeck: return Color(hex: 0x38BDF8)
        }
    }

    private func tierColor(_ tier: PawBadgeTier) -> Color {
        switch tier {
        case .bronze: return Color(hex: 0xD97706)
        case .silver: return Color(hex: 0x94A3B8)
        case .gold: return Color(hex: 0xF59E0B)
        case .legend: return Color(hex: 0xA855F7)
        }
    }

    private func diaryCategoryColor(_ category: DutyLogCategory) -> Color {
        switch category {
        case .badge, .milestone: return theme.accentAmber
        case .interaction, .duty: return theme.accentGreen
        case .shop: return theme.accentBlue
        case .welcome: return Color(hex: 0xEC4899)
        }
    }

    private func colorFromHex(_ hex: String) -> Color {
        let (r, g, b) = PixelBuffer.parseHex(hex)
        return Color(.sRGB, red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0)
    }

    private func optionalHexColorRow(
        title: String,
        currentHex: String?,
        fallbackHex: String,
        onChange: @escaping (String?) -> Void
    ) -> some View {
        let activeHex = currentHex ?? fallbackHex
        let binding = Binding<Color>(
            get: { colorFromHex(activeHex) },
            set: { newColor in
                if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                    let hex = String(
                        format: "#%02X%02X%02X",
                        Int(round(ns.redComponent * 255)),
                        Int(round(ns.greenComponent * 255)),
                        Int(round(ns.blueComponent * 255))
                    )
                    onChange(hex)
                }
            }
        )
        return HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Text(currentHex ?? L("默认", "Default"))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(theme.textMuted)
            ColorPicker("", selection: binding, supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.rowBg)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderSubtle, lineWidth: 1))
    }
}

// MARK: - Weekly Duty Report PNG Preview & Export Sheet (Warm Walnut Pixel Game Modal)

struct WeeklyDutyReportSheet: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme
    @Environment(\.dismiss) private var dismiss

    @State private var previewImage: NSImage? = nil
    @State private var copiedFeedback: Bool = false
    @State private var copiedResetTask: Task<Void, Never>? = nil

    private var footerBg: Color {
        theme.isDark ? Color(hex: 0x2B2019) : Color(hex: 0xF4E8D4)
    }

    private var secondaryBtnBg: Color {
        theme.isDark ? Color(hex: 0x3D2D23) : Color(hex: 0xFFFBF2)
    }

    private var secondaryBtnText: Color {
        theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x3B2314)
    }

    private var headerBadgeImage: NSImage? {
        if let firstId = controller.petLife.pinnedBadgeIds.first,
           let badge = PawBadgeDefinition.badge(id: firstId),
           let img = BadgePixelAssetCache.badgeImage(badge: badge, unlocked: true) {
            return img
        }
        return ShopPixelAssetCache.fishCoinImage()
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(spacing: 0) {
            // 1. Top Scalloped Pixel Awning Strip
            if let awning = ShopPixelAssetCache.awningImage() {
                Image(nsImage: awning)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .clipped()
            }

            // 2. Dark Walnut Pixel Signboard Header
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0x22120C))
                        .frame(width: 38, height: 38)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(hex: 0xD9A05B).opacity(0.75), lineWidth: 1.5)
                        )
                    if let iconImg = headerBadgeImage {
                        Image(nsImage: iconImg)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "rosette")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFBBF24))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(L("PawStat 每周值班报", "PawStat Weekly Report"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFEF3C7))
                        Text("PIXEL DUTY LOG")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0xFDE68A))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0x5A3A24))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(Color(hex: 0xD9A05B).opacity(0.65), lineWidth: 1)
                            )
                    }
                    Text("\(controller.genome.name) · Lv.\(controller.petLife.level) \(controller.petLife.careerTitle)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(hex: 0xDFC6AA))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                // Warm Walnut Pixel Close Button
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                        .frame(width: 28, height: 28)
                        .background(Color(hex: 0x4E3120))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(Color(hex: 0x9C6A43), lineWidth: 1.2)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(hex: 0x1A0F0A))
                                .offset(y: 2)
                        )
                        .pawInteractive(cornerRadius: 5, hoverOpacity: 0.14)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x3D261A), Color(hex: 0x2B1A11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.5)
                    Rectangle().fill(Color(hex: 0x1E120C)).frame(height: 1.5)
                }
            }

            // 3. Center Dark Walnut & Deep Velvet Postcard Showcase Stage
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x371B22), Color(hex: 0x231016)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Inner brass trim + 4 corner pixel rivets
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color(hex: 0xD9A05B).opacity(0.32), lineWidth: 1)
                    .padding(8)

                VStack {
                    HStack {
                        brassRivet
                        Spacer()
                        brassRivet
                    }
                    Spacer()
                    HStack {
                        brassRivet
                        Spacer()
                        brassRivet
                    }
                }
                .padding(14)

                if let img = previewImage {
                    Image(nsImage: img)
                        .interpolation(.high)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .overlay(
                            Rectangle()
                                .stroke(Color(hex: 0x2B2026), lineWidth: 2)
                        )
                        .shadow(color: Color.black.opacity(0.48), radius: 0, x: 0, y: 4)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 16)
                } else {
                    VStack(spacing: 8) {
                        if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                            Image(nsImage: coinImg)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 24, height: 24)
                        }
                        Text(L("正在绘制像素风每周值班报…", "Rendering weekly pixel duty report…"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xE7C8A6))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(
                Rectangle()
                    .stroke(Color(hex: 0x6F482D), lineWidth: 3)
            )

            // 4. Bottom Warm Cream-Wood Plank Footer with Pixel Hard-Shadow Buttons
            HStack(spacing: 12) {
                Button {
                    controller.copyWeeklyReportImage()
                    copiedFeedback = true
                    copiedResetTask?.cancel()
                    copiedResetTask = Task {
                        try? await Task.sleep(for: .milliseconds(2200))
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            copiedFeedback = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                        Text(copiedFeedback ? L("已复制到剪贴板 ✓", "Copied to Clipboard ✓") : L("复制像素周报", "Copy Report"))
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(copiedFeedback ? Color(hex: 0x14532D) : secondaryBtnText)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .background(copiedFeedback ? Color(hex: 0xBBF7D0) : secondaryBtnBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(copiedFeedback ? Color(hex: 0x15803D) : Color(hex: 0x7A4F30), lineWidth: 1.5)
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(copiedFeedback ? Color(hex: 0x166534) : Color(hex: 0x3E2617))
                            .offset(y: 2.5)
                    )
                    .pawInteractive(cornerRadius: 6, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    controller.exportWeeklyReportPNG()
                } label: {
                    HStack(spacing: 7) {
                        if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                            Image(nsImage: coinImg)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 15, height: 15)
                        } else {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Text(L("保存高清 PNG 分享图", "Save HD PNG Poster"))
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(Color(hex: 0x3B2314))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0xFCD34D), Color(hex: 0xF59E0B)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color(hex: 0x92400E), lineWidth: 1.5)
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0x5A3316))
                            .offset(y: 2.5)
                    )
                    .pawInteractive(cornerRadius: 6, hoverOpacity: 0.08)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 13)
            .padding(.bottom, 15)
            .background(footerBg)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0xC49B6E))
                    .frame(height: 1.5)
            }
        }
        .frame(width: 550, height: 676)
        .background(footerBg)
        .overlay(
            Rectangle()
                .stroke(Color(hex: 0x2B2026), lineWidth: 2)
        )
        .preferredColorScheme(controller.effectiveColorScheme)
        .onAppear {
            if let cg = controller.renderWeeklyReportImage() {
                previewImage = NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
            }
        }
        .onChange(of: controller.appLanguage) { _, _ in
            if let cg = controller.renderWeeklyReportImage() {
                previewImage = NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
            }
        }
        .onDisappear {
            copiedResetTask?.cancel()
        }
    }

    private var brassRivet: some View {
        Circle()
            .fill(Color(hex: 0xD9A05B))
            .frame(width: 5, height: 5)
            .overlay(Circle().stroke(Color(hex: 0x4E2F19), lineWidth: 1))
    }
}

// MARK: - 30-Day Monthly Battle Report PNG Preview & Export Sheet (Warm Walnut Pixel Game Modal)

struct MonthlyBattleReportSheet: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme
    @Environment(\.dismiss) private var dismiss

    @State private var previewImage: NSImage? = nil
    @State private var copiedFeedback: Bool = false
    @State private var copiedResetTask: Task<Void, Never>? = nil

    private var footerBg: Color {
        theme.isDark ? Color(hex: 0x2B2019) : Color(hex: 0xF4E8D4)
    }

    private var secondaryBtnBg: Color {
        theme.isDark ? Color(hex: 0x3D2D23) : Color(hex: 0xFFFBF2)
    }

    private var secondaryBtnText: Color {
        theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x3B2314)
    }

    private var headerBadgeImage: NSImage? {
        if let firstId = controller.petLife.pinnedBadgeIds.first,
           let badge = PawBadgeDefinition.badge(id: firstId),
           let img = BadgePixelAssetCache.badgeImage(badge: badge, unlocked: true) {
            return img
        }
        return ShopPixelAssetCache.fishCoinImage()
    }

    var body: some View {
        let _ = controller.appLanguage
        VStack(spacing: 0) {
            if let awning = ShopPixelAssetCache.awningImage() {
                Image(nsImage: awning)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .clipped()
            }

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0x22120C))
                        .frame(width: 38, height: 38)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(hex: 0xD9A05B).opacity(0.75), lineWidth: 1.5)
                        )
                    if let iconImg = headerBadgeImage {
                        Image(nsImage: iconImg)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFBBF24))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(L("PawStat 30 天月度战绩长图", "PawStat 30-Day Monthly Report"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFEF3C7))
                        Text("30-DAY REPORT")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0xFDE68A))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0x5A3A24))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(Color(hex: 0xD9A05B).opacity(0.65), lineWidth: 1)
                            )
                    }
                    Text(L("\(controller.genome.name) · Lv.\(controller.petLife.level) \(controller.petLife.careerTitle) · 960×1320 高清像素海报", "\(controller.genome.name) · Lv.\(controller.petLife.level) \(controller.petLife.careerTitle) · 960×1320 HD Pixel Poster"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(hex: 0xDFC6AA))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFEF3C7))
                        .frame(width: 28, height: 28)
                        .background(Color(hex: 0x4E3120))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(Color(hex: 0x9C6A43), lineWidth: 1.2)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(hex: 0x1A0F0A))
                                .offset(y: 2)
                        )
                        .pawInteractive(cornerRadius: 5, hoverOpacity: 0.14)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x3D261A), Color(hex: 0x2B1A11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.5)
                    Rectangle().fill(Color(hex: 0x1E120C)).frame(height: 1.5)
                }
            }

            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x371B22), Color(hex: 0x231016)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color(hex: 0xD9A05B).opacity(0.32), lineWidth: 1)
                    .padding(8)

                if let img = previewImage {
                    Image(nsImage: img)
                        .interpolation(.high)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .overlay(
                            Rectangle()
                                .stroke(Color(hex: 0x2B2026), lineWidth: 2)
                        )
                        .shadow(color: Color.black.opacity(0.48), radius: 0, x: 0, y: 4)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xFBBF24))
                        Text(L("正在绘制 30 天像素月度战绩长图…", "Rendering 30-day pixel monthly poster…"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xE7C8A6))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(
                Rectangle()
                    .stroke(Color(hex: 0x6F482D), lineWidth: 3)
            )

            HStack(spacing: 12) {
                Button {
                    controller.copyMonthlyReportImage()
                    copiedFeedback = true
                    copiedResetTask?.cancel()
                    copiedResetTask = Task {
                        try? await Task.sleep(for: .milliseconds(2200))
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            copiedFeedback = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                        Text(copiedFeedback ? L("已复制到剪贴板 ✓", "Copied to Clipboard ✓") : L("复制高清卡片", "Copy HD Poster"))
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(copiedFeedback ? Color(hex: 0x14532D) : secondaryBtnText)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .background(copiedFeedback ? Color(hex: 0xBBF7D0) : secondaryBtnBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(copiedFeedback ? Color(hex: 0x15803D) : Color(hex: 0x7A4F30), lineWidth: 1.5)
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(copiedFeedback ? Color(hex: 0x166534) : Color(hex: 0x3E2617))
                            .offset(y: 2.5)
                    )
                    .pawInteractive(cornerRadius: 6, hoverOpacity: 0.10)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    controller.exportMonthlyReportPNG()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 12, weight: .bold))
                        Text(L("导出 PNG", "Export PNG"))
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(Color(hex: 0x3B2314))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0xFCD34D), Color(hex: 0xF59E0B)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color(hex: 0x92400E), lineWidth: 1.5)
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0x5A3316))
                            .offset(y: 2.5)
                    )
                    .pawInteractive(cornerRadius: 6, hoverOpacity: 0.08)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 13)
            .padding(.bottom, 15)
            .background(footerBg)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0xC49B6E))
                    .frame(height: 1.5)
            }
        }
        .frame(width: 550, height: 710)
        .background(footerBg)
        .overlay(
            Rectangle()
                .stroke(Color(hex: 0x2B2026), lineWidth: 2)
        )
        .preferredColorScheme(controller.effectiveColorScheme)
        .onAppear {
            if let cg = controller.renderMonthlyReportImage() {
                previewImage = NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
            }
        }
        .onChange(of: controller.appLanguage) { _, _ in
            if let cg = controller.renderMonthlyReportImage() {
                previewImage = NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
            }
        }
        .onDisappear {
            copiedResetTask?.cancel()
        }
    }
}

// MARK: - Pixel Purchase Confirmation Sheet (Mandatory Confirm Before Spending Fish Coins!)

private struct ShopPurchaseConfirmSheet: View {
    let target: PendingShopPurchase
    @ObservedObject var controller: AppController
    let theme: PawTheme
    let onConfirmed: (PendingShopPurchase) -> Void
    let onCancelled: () -> Void

    @Environment(\.dismiss) private var dismiss

    private var woodBorder: Color {
        theme.isDark ? Color(hex: 0x6B4A33) : Color(hex: 0xB88B63)
    }

    private var sheetBg: Color {
        theme.isDark ? Color(hex: 0x241C17) : Color(hex: 0xFAF3E6)
    }

    private var ledgerBg: Color {
        theme.isDark ? Color(hex: 0x2E231D) : Color(hex: 0xFFFDF8)
    }

    var body: some View {
        let _ = controller.appLanguage
        let balance = controller.petLife.pawCoins
        let cost = target.cost
        let canAfford = balance >= cost
        let remaining = balance - cost
        let deficit = max(0, cost - balance)

        VStack(spacing: 0) {
            // Pixel Striped Awning Top
            if let awning = ShopPixelAssetCache.awningImage() {
                Image(nsImage: awning)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .clipped()
            }

            VStack(spacing: 14) {
                // Header
                HStack {
                    HStack(spacing: 6) {
                        Text(L("暖屋杂货铺 · 结账确认", "Cozy Shop · Checkout"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                        Text(target.categoryBadge)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xFEF3C7))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0x5A3A24))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    Spacer()
                    Button {
                        onCancelled()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(theme.controlBg)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .pawInteractive(cornerRadius: 6, hoverOpacity: 0.14)
                    }
                    .buttonStyle(.plain)
                }

                // Enlarged Nearest-Neighbor Pixel Preview
                VStack(spacing: 10) {
                    switch target {
                    case .decor(let item):
                        if let img = ShopPixelAssetCache.decorImage(itemId: item.id) {
                            Image(nsImage: img)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 112, height: 112)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder, lineWidth: 2))
                        }
                    case .theme(let roomTheme):
                        if let img = ShopPixelAssetCache.themeImage(theme: roomTheme) {
                            Image(nsImage: img)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 190, height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder, lineWidth: 2))
                        }
                    }

                    VStack(spacing: 4) {
                        Text(L("确定消费 \(cost) 鱼干购买「\(target.name)」吗？", "Spend \(cost) Fish Coins to buy \"\(target.name)\"?"))
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                            .multilineTextAlignment(.center)
                        Text(target.descriptionText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }

                // Pixel Ledger Breakdown Card
                VStack(spacing: 7) {
                    ledgerRow(L("当前鱼干余额", "Current Balance"), value: L("\(balance) 鱼干", "\(balance) Coins"), color: theme.textPrimary)
                    ledgerRow(L("本次消费", "Cost"), value: L("-\(cost) 鱼干", "-\(cost) Coins"), color: theme.accentAmber)
                    Divider().opacity(0.35)
                    if canAfford {
                        ledgerRow(L("购买后剩余", "Remaining"), value: L("\(remaining) 鱼干", "\(remaining) Coins"), color: theme.accentGreen)
                    } else {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.accentRed)
                            Text(L("余额不足，还差 \(deficit) 鱼干（多陪伴和互动就能赚取哦～）", "Not enough coins — need \(deficit) more Fish Coins (hang out & play to earn more~)"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(theme.accentRed)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(12)
                .background(ledgerBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(woodBorder, lineWidth: 1.2))

                // Action Buttons
                HStack(spacing: 10) {
                    Button {
                        onCancelled()
                        dismiss()
                    } label: {
                        Text(L("再看看", "Maybe Later"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8.5)
                            .background(theme.controlBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderDefault, lineWidth: 1))
                            .pawInteractive(cornerRadius: 8, hoverOpacity: 0.12)
                    }
                    .buttonStyle(.plain)

                    Button {
                        guard canAfford else { return }
                        switch target {
                        case .decor(let item):
                            controller.purchaseOrEquipDecor(item.id)
                        case .theme(let roomTheme):
                            controller.selectOrPurchaseTheme(roomTheme)
                        }
                        onConfirmed(target)
                        dismiss()
                    } label: {
                        HStack(spacing: 5) {
                            if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                                Image(nsImage: coinImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 14, height: 14)
                            }
                            Text(L("确定消费 \(cost) 鱼干购买", "Buy for \(cost) Coins"))
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(canAfford ? Color(hex: 0x3B2314) : theme.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background(canAfford ? Color(hex: 0xFBBF24) : theme.controlBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(canAfford ? Color(hex: 0xD97706) : theme.borderSubtle, lineWidth: 1.2)
                        )
                        .pawInteractive(cornerRadius: 8, hoverOpacity: canAfford ? 0.08 : 0.0)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAfford)
                    .opacity(canAfford ? 1.0 : 0.55)
                }
            }
            .padding(18)
        }
        .frame(width: 410)
        .background(sheetBg)
        .preferredColorScheme(controller.effectiveColorScheme)
    }

    private func ledgerRow(_ label: String, value: String, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
            Spacer()
            HStack(spacing: 4) {
                if let coinImg = ShopPixelAssetCache.fishCoinImage() {
                    Image(nsImage: coinImg)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 12, height: 12)
                }
                Text(value)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(color)
                    .monospacedDigit()
            }
        }
    }
}
#endif
