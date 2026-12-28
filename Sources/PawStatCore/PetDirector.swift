import Foundation

// MARK: - Smooth Multi-Waypoint Pet Locomotion, True Gravity Hops & Interactive Ball-Play Director

public enum PetTransitionPhase: Sendable, Equatable {
    case notice
    case moving
    case settle
    case active
}

public struct PetBehavior: Sendable, Equatable {
    public let id: String
    public let minFrames: Int
    public let maxFrames: Int
    public let weight: Int
    public let catNarrative: String
    public let dogNarrative: String
    public let speciesFilter: PetSpecies?

    public init(
        id: String,
        minFrames: Int,
        maxFrames: Int,
        weight: Int,
        cat: String,
        dog: String,
        speciesFilter: PetSpecies? = nil
    ) {
        self.id = id
        self.minFrames = minFrames
        self.maxFrames = maxFrames
        self.weight = weight
        self.catNarrative = cat
        self.dogNarrative = dog
        self.speciesFilter = speciesFilter
    }
}

public struct SceneBlendState: Sendable, Equatable {
    public var coding: Double = 0
    public var llm: Double = 0
    public var build: Double = 0
    public var alert: Double = 0
    public var network: Double = 0
    public var video: Double = 0
    public var music: Double = 0
    public var offline: Double = 0
    public var night: Double = 0
    public var visorDrop: Double = 0
    public var hatDrop: Double = 0
    public var headphonesDrop: Double = 0
    public var hologramWobble: Double = 0
    public var screenTapFlicker: Double = 0
}

public struct PetDirector: Sendable {
    public static let deskY: Double = 104
    public static let floorY: Double = 148
    public static let macMiniX: Double = 198
    public static let macMiniY: Double = 93
    public static let keyboardX: Double = 112
    public static let petCenterX: Double = 146

    // Canonical surface jump-edge coordinates (320×180 room geometry)
    public static let deskLeftJumpX: Double = 98
    public static let deskRightJumpX: Double = 220
    public static let floorLeftLandX: Double = 98
    public static let floorRightLandX: Double = 224

    public static let ballFloorY: Double = 154
    public static let ballMinX: Double = 84
    public static let ballMaxX: Double = 242

    private enum MotionLegKind: Sendable, Equatable {
        case walk
        case hop
    }

    private struct MotionLeg: Sendable, Equatable {
        let kind: MotionLegKind
        let targetX: Double
        let targetY: Double
        let zone: RoomZone
    }

    private enum SurfaceTier: Sendable, Equatable {
        case perch
        case windowsill
        case desk
        case floor

        static func classify(y: Double) -> SurfaceTier {
            if y < 60 { return .perch }
            if y < 90 { return .windowsill }
            if y < 126 { return .desk }
            return .floor
        }
    }

    public private(set) var currentState: PetActivityState
    public private(set) var targetState: PetActivityState
    public private(set) var species: PetSpecies

    public private(set) var x: Double
    public private(set) var y: Double
    private var fromX: Double
    private var fromY: Double
    private var toX: Double
    private var toY: Double
    public private(set) var facing: Int = 1 // 1 right, -1 left

    public private(set) var phase: PetTransitionPhase = .active
    public private(set) var phaseTick: Int = 0
    public private(set) var phaseDuration: Int = 1
    public private(set) var jumpArcHeight: Double = 0

    // MARK: - Multi-Waypoint & Physics State

    public private(set) var currentZone: RoomZone = .desk
    public private(set) var squashX: Double = 1.0
    public private(set) var squashY: Double = 1.0
    public private(set) var walkCycle: Double = 0
    public private(set) var isAirborne: Bool = false
    public private(set) var isRunningOnSurface: Bool = false
    public private(set) var isPickedUp: Bool = false
    public private(set) var verticalVelocity: Double = 0

    public private(set) var lookTargetX: Double? = nil
    public private(set) var lookTargetY: Double? = nil
    private var userCursorX: Double? = nil
    private var userCursorY: Double? = nil

    public private(set) var activeDrinkTimer: Int = 0
    public private(set) var activeDrinkIsTea: Bool = false

    // MARK: - Interactive Toy Ball Play State

    public private(set) var ballX: Double = 212
    public private(set) var ballY: Double = 154
    public private(set) var ballVX: Double = 0
    public private(set) var ballVY: Double = 0
    public private(set) var ballActive: Bool = false
    public private(set) var ballPlayTimer: Int = 0
    public private(set) var ballPounceTimer: Int = 0
    public private(set) var ballBatEventCounter: Int = 0

    private var ballBatsRemaining: Int = 0
    private var ballBatCooldown: Int = 0
    private var ballHappyRestTimer: Int = 0

    // Multi-segment locomotion queue (walk -> hop -> walk)
    private var waypointQueue: [MotionLeg] = []
    private var activeLeg: MotionLeg? = nil
    private var hopGravity: Double = 0.72
    private var hopInitVY: Double = 0

    private var pendingZoneTarget: RoomZone? = nil
    private var userPinnedZone: RoomZone? = nil
    private var pendingDrinkAfterMove: Bool = false
    /// Counts down only while in `.active` phase so user-triggered interactions (walk + stay,
    /// coffee break, ball play, drag-and-drop) are NEVER interrupted mid-walk or snapped back
    /// immediately to keyboard typing by live telemetry ticks.
    public private(set) var userInteractionLockTicks: Int = 0

    /// True while the pet is actively honoring a user-directed stay at a chosen zone (perch,
    /// windowsill, rug, desk companion, coffee bar) and should NOT display typing/work props.
    public var isUserRelaxing: Bool {
        userInteractionLockTicks > 0
            && userPinnedZone != nil
            && currentState != .overheatOrMemAlert
            && currentState != .offline
            && ballPlayTimer == 0
            && activeDrinkTimer == 0
            && (speciesShowcaseTimer == 0 || speciesShowcaseBehavior?.id == "sleep_perch_curl")
    }

    /// True while showcasing a species-specific habit animation (e.g., cat kneading / box dive /
    /// dog zoomies / bone chewing) triggered autonomously or via "换动作" / random events.
    public var isShowcasingSpeciesBehavior: Bool {
        speciesShowcaseTimer > 0
            && speciesShowcaseBehavior != nil
            && currentState != .overheatOrMemAlert
            && currentState != .offline
            && ballPlayTimer == 0
            && activeDrinkTimer == 0
    }

    /// True while any user interaction (drag, ball play, coffee break, species showcase, force sleep, or zone visit) is active.
    public var isUserInteractionProtected: Bool {
        isPickedUp
            || isForceSleeping
            || userInteractionLockTicks > 0
            || speciesShowcaseTimer > 0
            || pendingDrinkAfterMove
            || activeDrinkTimer > 0
            || ballPlayTimer > 0
            || ballHappyRestTimer > 0
    }

    /// True during Pomodoro short-break sleep mode: pet takes off headphones, curls up in a cozy
    /// sleeping pose (`sleep_side_nap` / `sleep_perch_curl`), and stays asleep until woken.
    public private(set) var isForceSleeping: Bool = false
    private var wakeUpNarrativeTimer: Int = 0

    /// Currently active unscripted cozy room random event (butterfly, windowBird, mysteryParcel, sunbeamSpot, laserDot).
    public private(set) var activeEvent: ActiveRoomEvent? = nil
    private var nextAutoEventCooldown: Int = 540
    private var lastEventKind: RoomRandomEventKind? = nil
    private var lowLoadQuietTicks: Int = 0
    private var autonomousLowLoadBreak: Bool = false
    private var hasReactedToCurrentEvent: Bool = false

    /// Species-specific habit showcase override (allows rich cat/dog habits & cozy naps even during quiet low-load periods).
    public private(set) var speciesShowcaseBehavior: PetBehavior? = nil
    public private(set) var speciesShowcaseTimer: Int = 0
    private var recentBehaviorIds: [String] = []

    /// Active behavior ID currently being rendered (accounts for species showcase overrides).
    public var effectiveBehaviorId: String {
        if isShowcasingSpeciesBehavior, let sb = speciesShowcaseBehavior {
            return sb.id
        }
        return behavior.id
    }

    public private(set) var behavior: PetBehavior
    public private(set) var behaviorTick: Int = 0
    public private(set) var behaviorDuration: Int = 110

    public private(set) var blend = SceneBlendState()
    public private(set) var accentRGB: (Double, Double, Double) = (52, 199, 89)

    private struct BehaviorCatalog: Sendable {
        let catExclusive: [PetBehavior]
        let dogExclusive: [PetBehavior]
        let capybaraExclusive: [PetBehavior]
        let cozySleep: [PetBehavior]
        let pools: [PetActivityState: [PetBehavior]]
        let byId: [String: PetBehavior]
    }

    private static let behaviorCatalogCache = LanguageVersionedCache<BehaviorCatalog>()

    private static var behaviorCatalog: BehaviorCatalog {
        behaviorCatalogCache.value {
            let catExclusive: [PetBehavior] = [
                PetBehavior(
                    id: "cat_knead", minFrames: 120, maxFrames: 165, weight: 3,
                    cat: L("眯着眼在温暖软垫上双爪交替踩奶，呼噜呼噜", "Purring softly while kneading the warm cushion with both paws"),
                    dog: "", speciesFilter: .cat
                ),
                PetBehavior(
                    id: "cat_box_dive", minFrames: 130, maxFrames: 175, weight: 3,
                    cat: L("一头钻进快递纸箱里只露出一对耳朵偷看你", "Dived headfirst into a cardboard box, peeking out with perked ears"),
                    dog: "", speciesFilter: .cat
                ),
                PetBehavior(
                    id: "cat_chase_tail", minFrames: 95, maxFrames: 130, weight: 2,
                    cat: L("突然犯傻原地转圈追咬自己晃来晃去的尾巴", "Suddenly spinning in circles chasing its own swishing tail"),
                    dog: "", speciesFilter: .cat
                ),
                PetBehavior(
                    id: "cat_knock_cup", minFrames: 105, maxFrames: 145, weight: 3,
                    cat: L("盯住桌边小木块伸爪试探轻推，然后无辜回头看你", "Gently nudging a desk block with one paw, then looking back innocently"),
                    dog: "", speciesFilter: .cat
                ),
                PetBehavior(
                    id: "cat_sunbeam_belly", minFrames: 125, maxFrames: 170, weight: 3,
                    cat: L("四脚朝天翻出软软肚皮晒暖阳，小爪子一抽一抽", "Belly-up in a warm sunbeam with twitching paws"),
                    dog: "", speciesFilter: .cat
                )
            ]

            let dogExclusive: [PetBehavior] = [
                PetBehavior(
                    id: "dog_zoomies", minFrames: 110, maxFrames: 150, weight: 3,
                    cat: "",
                    dog: L("快乐能量满格！压低前身在地毯上来回疯跑冲刺", "Full happy energy! Sprinting back and forth across the rug with zoomies"),
                    speciesFilter: .dog
                ),
                PetBehavior(
                    id: "dog_dig_rug", minFrames: 105, maxFrames: 145, weight: 3,
                    cat: "",
                    dog: L("两只前爪卖力刨地毯，偷偷藏起一根心爱小骨头", "Digging eagerly at the rug to stash a favorite little bone"),
                    speciesFilter: .dog
                ),
                PetBehavior(
                    id: "dog_spin_beg", minFrames: 100, maxFrames: 135, weight: 3,
                    cat: "",
                    dog: L("后腿直立双爪合十拜拜讨零食，尾巴摇成小风扇", "Standing up with paws together begging for treats, tail wagging like a fan"),
                    speciesFilter: .dog
                ),
                PetBehavior(
                    id: "dog_sniff_patrol", minFrames: 115, maxFrames: 155, weight: 2,
                    cat: "",
                    dog: L("压低鼻尖绕着房间四处嗅探巡逻，一脸认真", "Nose down on a serious sniff patrol around the room"),
                    speciesFilter: .dog
                ),
                PetBehavior(
                    id: "dog_bone_chew", minFrames: 125, maxFrames: 165, weight: 3,
                    cat: "",
                    dog: L("两只前爪抱紧超大号像素骨头，眯眼啃得津津有味", "Hugging a jumbo pixel bone between both paws, happily chewing away"),
                    speciesFilter: .dog
                )
            ]

            let cozySleep: [PetBehavior] = [
                PetBehavior(
                    id: "sleep_side_nap",
                    minFrames: 170,
                    maxFrames: 240,
                    weight: 4,
                    cat: L("电脑闲着没事干，干脆趴在温暖地毯上舒展侧躺呼呼大睡", "Mac is cruising quiet — stretched out on the warm rug for a deep nap"),
                    dog: L("系统清闲，四脚摊平趴在地毯上发出满足的小呼噜", "System is nice and quiet — sprawled out on the rug snoring softly")
                ),
                PetBehavior(
                    id: "sleep_perch_curl",
                    minFrames: 170,
                    maxFrames: 240,
                    weight: 3,
                    cat: L("趁电脑负载超低，轻巧跳上书架猫窝蜷成圆团安心补觉", "Low system load — hopped up to the shelf nest and curled into a cozy ball"),
                    dog: L("屋里安安静静，蜷在阳光地毯边眯眼打了个香甜的盹", "Everything's peaceful — curled up by the sunny rug for a sweet snooze")
                )
            ]

            let capybaraExclusive: [PetBehavior] = [
                catExclusive[4], // sunbeam belly chill
                catExclusive[0], // cushion knead
                cozySleep[0],    // deep zen nap
                dogExclusive[3], // calm sniff patrol
                dogExclusive[2]  // gentle beg for snacks
            ]

            let pools: [PetActivityState: [PetBehavior]] = [
                .idle: [
                    PetBehavior(id: "nap_loaf", minFrames: 110, maxFrames: 170, weight: 3, cat: L("蜷在暖呼呼的书桌 Mac 旁打盹", "Loafing and dozing beside your warm Mac"), dog: L("趴在木书桌旁乖乖摇尾巴小憩", "Resting by the walnut desk with a gentle tail wag")),
                    PetBehavior(id: "sip_tea_break", minFrames: 95, maxFrames: 135, weight: 2, cat: L("走到咖啡茶台端起热茶吹热气啜饮", "Strolled over to the tea bar to blow on a steaming cup"), dog: L("凑到暖屋茶台旁满足地喝一口热饮", "Taking a cozy sip of a hot drink at the tea bar")),
                    PetBehavior(id: "perch_lounge", minFrames: 105, maxFrames: 150, weight: 2, cat: L("轻巧跳上书架顶层猫窝窝成一团打盹", "Hopped lightly onto the top shelf nest for a nap"), dog: L("窝在温暖地毯上仰头看木书架发呆", "Lounging on the warm rug, gazing up at the bookshelf")),
                    PetBehavior(id: "window_gaze", minFrames: 90, maxFrames: 130, weight: 2, cat: L("跳上观景窗台，托腮看窗外云卷云舒", "Perched on the windowsill watching clouds drift by"), dog: L("趴在观景窗下摇尾巴看窗外风景", "Watching the view under the window with a happy wag")),
                    PetBehavior(id: "stretch_yawn", minFrames: 62, maxFrames: 84, weight: 2, cat: L("伸了个大懒腰并打大哈欠", "Doing a big stretch and a sleepy yawn"), dog: L("前爪伸直大力伸懒腰", "Front paws out for a big satisfying stretch")),
                    PetBehavior(id: "groom_paw", minFrames: 75, maxFrames: 105, weight: 2, cat: L("抬起爪子认真洗脸理毛", "Lifting a paw to wash up neatly"), dog: L("抬后腿挠挠耳朵", "Giving an ear a quick scratch")),
                    PetBehavior(id: "dream_bubble", minFrames: 85, maxFrames: 120, weight: 2, cat: L("睡梦中蹬腿，梦到金色小鱼干", "Kicking in its sleep, dreaming of golden fish snacks"), dog: L("迷糊打盹，梦到一根大骨头", "Dozing off and dreaming of a giant bone")),
                    PetBehavior(id: "curious_patrol", minFrames: 100, maxFrames: 130, weight: 2, cat: L("踱步巡视胡桃木书桌，顺便看一眼窗外", "Pacing the walnut desk on patrol with a glance outside"), dog: L("绕着桌面台灯与盆栽好奇闻来闻去", "Curiously sniffing around the desk lamp and houseplant"))
                ] + cozySleep + catExclusive + dogExclusive,
                .aiCoding: [
                    PetBehavior(id: "turbo_bongo", minFrames: 95, maxFrames: 140, weight: 3, cat: L("戴极客墨镜双爪残影狂敲键盘", "Shades on, paws blurring across the keyboard at warp speed"), dog: L("前爪狂刨机械键盘，耳朵跟节奏抖", "Pounding the mechanical keyboard with ears bouncing to the beat")),
                    PetBehavior(id: "sip_coffee", minFrames: 75, maxFrames: 95, weight: 2, cat: L("单爪举起手冲热美式抿一口提神", "Lifting a pour-over coffee for a quick focus boost"), dog: L("端起暖屋热咖啡杯喝一口继续肝", "Taking a sip of hot coffee to power through the sprint")),
                    PetBehavior(id: "thinking_chin", minFrames: 70, maxFrames: 95, weight: 2, cat: L("托腮盯屏幕思考，灵光一现敲回车", "Chin on paw pondering the screen — aha! Hits Enter"), dog: L("歪头盯代码波形，突然想到解法", "Tilting its head at the code until a bright idea strikes")),
                    PetBehavior(id: "headbang_flow", minFrames: 80, maxFrames: 110, weight: 2, cat: L("进入心流状态，跟着节奏点头写码", "Locked into flow state, bobbing along while shipping code"), dog: L("进入心流模式，快乐晃头输出", "In total flow mode, happily bobbing along with every commit")),
                    PetBehavior(id: "bug_rage_mash", minFrames: 72, maxFrames: 92, weight: 2, cat: L("遇到棘手 Bug 双爪重拍，随后绿灯通过", "Slammed both paws on a tough bug — tests are green!"), dog: L("急得猛敲键盘，修完 Bug 得意吐舌", "Frantically smashing keys — bug squashed, proud blep!"))
                ],
                .localLLM: [
                    PetBehavior(id: "meditate_gaze", minFrames: 95, maxFrames: 135, weight: 3, cat: L("双眼微光紧盯悬浮全息数据毛线球", "Eyes glowing as it gazes into a floating holographic yarn orb"), dog: L("戴护目镜紧盯充能光球能量槽", "Goggles on, monitoring the charging energy orb")),
                    PetBehavior(id: "bat_hologram", minFrames: 70, maxFrames: 95, weight: 2, cat: L("忍不住伸爪拍了一下全息毛线球", "Couldn't resist batting the floating holographic yarn orb"), dog: L("凑近轻轻敲了敲悬浮光环", "Leaned in to gently tap the glowing holographic ring")),
                    PetBehavior(id: "levitate_float", minFrames: 75, maxFrames: 100, weight: 2, cat: L("算力满载，短暂进入低空悬浮冥想", "Compute maxed out — briefly levitating in deep meditation"), dog: L("能量场拉满，激动得原地浮空抖耳", "Energy field at 100% — floating excitedly with flapping ears")),
                    PetBehavior(id: "head_tilt", minFrames: 65, maxFrames: 88, weight: 2, cat: L("好奇歪头观察飘过的 Token 粒子", "Tilting its head curiously at drifting token particles"), dog: L("歪着脑袋听散热风扇高速呼啸", "Head tilted, listening to the cooling fans spin up"))
                ],
                .heavyBuild: [
                    PetBehavior(id: "haul_crates", minFrames: 110, maxFrames: 150, weight: 3, cat: L("戴小黄帽嫌弃地推容器小车搬砖", "Hard hat on, grumpily pushing a cart of build containers"), dog: L("戴小黄帽叼着数据包来回冲刺", "Hard hat on, sprinting back and forth hauling build crates")),
                    PetBehavior(id: "wipe_sweat", minFrames: 65, maxFrames: 85, weight: 2, cat: L("停下推车抬爪擦汗，叹了口气", "Pausing the cart to wipe its brow with a sigh"), dog: L("停下喘口气擦擦汗，干劲十足", "Catching its breath and wiping sweat, still fired up")),
                    PetBehavior(id: "crate_wobble", minFrames: 85, maxFrames: 110, weight: 2, cat: L("堆得太高的数据箱晃了晃，稳住扶好", "Tall stack of data crates wobbled — steadied just in time"), dog: L("一次叼起超大编译包晃晃悠悠狂奔", "Carrying an oversized build bundle at a wobbly sprint")),
                    PetBehavior(id: "inspect_rack", minFrames: 75, maxFrames: 100, weight: 2, cat: L("凑到木书架与窗台边巡检任务进度", "Checking build progress by the shelf and windowsill"), dog: L("跑到木书架和窗台边认真巡视状态", "Trotting over to the shelf to inspect task status"))
                ],
                .overheatOrMemAlert: [
                    PetBehavior(id: "bristle_panic", minFrames: 85, maxFrames: 120, weight: 3, cat: L("炸毛弓背吐舌哈气，警灯闪烁", "Fur puffed up and panting under flashing warning lights"), dog: L("对着警灯汪汪示警，拍拍桌面提醒降温", "Barking at the warning light and tapping the desk to cool down")),
                    PetBehavior(id: "hug_fan", minFrames: 80, maxFrames: 110, weight: 2, cat: L("凑到小风扇前猛吹，耳朵被风吹翻", "Huddled right in front of the desk fan, ears blown back"), dog: L("趴在小风扇前吐舌头迎风续命", "Plopped in front of the fan, soaking up the cool breeze")),
                    PetBehavior(id: "ice_pack", minFrames: 75, maxFrames: 100, weight: 2, cat: L("头顶一块像素冰袋物理降温", "Balancing a pixel ice pack on its head to chill out"), dog: L("叼来像素冰袋按在烫手的 Mac 旁", "Fetched a pixel ice pack to press beside the hot Mac")),
                    PetBehavior(id: "alarm_pace", minFrames: 80, maxFrames: 105, weight: 2, cat: L("在书桌边焦急来回踱步提醒降温", "Pacing anxiously along the desk — time to cool things down"), dog: L("在书桌边焦急转圈提醒释放内存", "Circling the desk anxiously — time to free some memory"))
                ],
                .networkBurst: [
                    PetBehavior(id: "leap_catch", minFrames: 95, maxFrames: 130, weight: 3, cat: L("纵身跃起扑抓窗边闪过的金色小鱼干", "Leaping to catch golden fish snacks zipping past the window"), dog: L("在地毯上狂奔追逐金色数据飞盘", "Dashing across the rug after a golden data frisbee")),
                    PetBehavior(id: "caught_trophy", minFrames: 75, maxFrames: 95, weight: 2, cat: L("一把扑住！得意叼着发光金色小鱼干", "Snagged it! Proudly holding a glowing golden fish snack"), dog: L("精准叼住金色飞盘，骄傲原地转圈", "Clean catch! Spinning proudly with the golden frisbee")),
                    PetBehavior(id: "zoomies_dash", minFrames: 80, maxFrames: 105, weight: 2, cat: L("跑酷模式开启，带出残影满屋冲刺", "Parkour mode engaged — leaving motion trails across the room"), dog: L("开启疯跑模式，在温暖地毯上带风冲刺", "Full zoomies engaged, tearing across the cozy rug")),
                    PetBehavior(id: "watch_conduit", minFrames: 68, maxFrames: 92, weight: 2, cat: L("仰头紧盯飘过的金色高速数据流", "Looking up in awe at the golden high-speed data stream"), dog: L("仰头左右追视头顶飞驰的数据包", "Tracking zipping data packets overhead left and right"))
                ],
                .watchingVideo: [
                    PetBehavior(id: "popcorn_chill", minFrames: 95, maxFrames: 135, weight: 3, cat: L("捧着红白条爆米花桶，边吃边追剧", "Clutching a striped popcorn bucket, munching through the show"), dog: L("抱着爆米花桶紧盯桌面小影院", "Hugging a popcorn tub, glued to the desk mini-theater")),
                    PetBehavior(id: "giggle_watch", minFrames: 72, maxFrames: 96, weight: 2, cat: L("看到精彩处眯眼偷笑，尾巴跟着晃", "Giggling at the best part with a swaying tail"), dog: L("看得开心吐舌摇尾巴，耳朵一抖一抖", "Enjoying the show with a happy tongue-out wag")),
                    PetBehavior(id: "sip_soda", minFrames: 75, maxFrames: 100, weight: 2, cat: L("咬着像素吸管猛吸一口冰可乐", "Slurping an iced cola through a pixel straw"), dog: L("端着影院汽水杯边喝边看片", "Sipping a movie soda while watching")),
                    PetBehavior(id: "sleepy_binge", minFrames: 75, maxFrames: 100, weight: 2, cat: L("刷剧刷到小鸡啄米，点头又惊醒", "Nodding off mid-episode, then jolting back awake"), dog: L("看视频犯困眯眼，听见音效立刻支棱", "Getting drowsy watching, then perking up at a sound cue"))
                ],
                .musicPlaying: [
                    PetBehavior(id: "vibe_headbob", minFrames: 95, maxFrames: 135, weight: 3, cat: L("戴上复古头戴耳机，跟着鼓点摇头晃脑", "Retro headphones on, bobbing its head to the beat"), dog: L("戴着头戴耳机踩节拍摇摆，音符乱飞", "Grooving in headphones while musical notes float by")),
                    PetBehavior(id: "dj_scratch", minFrames: 85, maxFrames: 115, weight: 2, cat: L("凑到书架黑胶唱机旁，单爪客串 DJ 搓碟", "Spinning guest DJ tracks on the bookshelf vinyl turntable"), dog: L("兴奋拍打黑胶唱盘，带节奏全场打碟", "Dropping beats on the vinyl deck with excited paws")),
                    PetBehavior(id: "paw_tap_beat", minFrames: 75, maxFrames: 105, weight: 2, cat: L("双爪敲木桌面打节拍，陶醉在 Lofi 律动里", "Tapping out a Lo-Fi rhythm on the walnut desk"), dog: L("前爪轮流踩节拍，尾巴甩成节拍器", "Stepping to the beat with its tail as a metronome")),
                    PetBehavior(id: "sing_along", minFrames: 72, maxFrames: 96, weight: 2, cat: L("闭眼陶醉跟着副歌哼唱，飘出音符串", "Eyes closed, humming along to the chorus"), dog: L("仰头闭眼深情跟唱，尾巴欢快摆动", "Head tilted up, singing along soulfully to the track"))
                ],
                .offline: [
                    PetBehavior(id: "huddle_wait", minFrames: 95, maxFrames: 140, weight: 3, cat: L("缩在地毯角落冒问号，等待主机心跳", "Huddled on the rug with a question mark, waiting for a signal"), dog: L("委屈趴在书房地毯边等主人回来", "Waiting patiently by the study rug for the host to return")),
                    PetBehavior(id: "paw_screen", minFrames: 75, maxFrames: 100, weight: 2, cat: L("走去轻轻拍了两下待机显示器", "Walked over to gently tap the sleeping monitor"), dog: L("凑近屏幕闻了闻又拍拍书桌", "Sniffed the quiet screen and nudged the desk")),
                    PetBehavior(id: "sigh_sleep", minFrames: 85, maxFrames: 120, weight: 2, cat: L("叹了口小气，蜷成一团耐心等待", "Let out a tiny sigh and curled up to wait"), dog: L("耳朵耷拉下来轻轻叹气继续守候", "Ears drooping slightly, sighing softly while keeping watch"))
                ]
            ]

            var byId: [String: PetBehavior] = [:]
            byId.reserveCapacity(64)
            for list in pools.values {
                for b in list { byId[b.id] = b }
            }
            for b in cozySleep { byId[b.id] = b }
            for b in catExclusive { byId[b.id] = b }
            for b in dogExclusive { byId[b.id] = b }

            return BehaviorCatalog(
                catExclusive: catExclusive,
                dogExclusive: dogExclusive,
                capybaraExclusive: capybaraExclusive,
                cozySleep: cozySleep,
                pools: pools,
                byId: byId
            )
        }
    }

    /// 5 Cat-exclusive and 5 Dog-exclusive habit animations for authentic, non-repetitive personality!
    public static var catExclusiveBehaviors: [PetBehavior] {
        behaviorCatalog.catExclusive
    }

    public static var dogExclusiveBehaviors: [PetBehavior] {
        behaviorCatalog.dogExclusive
    }

    public static func speciesExclusiveBehaviors(for species: PetSpecies) -> [PetBehavior] {
        switch species {
        case .cat, .redPanda:
            return behaviorCatalog.catExclusive
        case .dog:
            return behaviorCatalog.dogExclusive
        case .capybara:
            return behaviorCatalog.capybaraExclusive
        }
    }

    /// Deep cozy lying-down sleep behaviors triggered during low system load or idle periods.
    public static var cozySleepBehaviors: [PetBehavior] {
        behaviorCatalog.cozySleep
    }

    public static var behaviorPools: [PetActivityState: [PetBehavior]] {
        behaviorCatalog.pools
    }

    public init(initialState: PetActivityState = .idle, species: PetSpecies = .cat) {
        self.currentState = initialState
        self.targetState = initialState
        self.species = species
        let anchor = Self.anchor(for: initialState, species: species)
        self.x = anchor.0
        self.y = anchor.1
        self.fromX = anchor.0
        self.fromY = anchor.1
        self.toX = anchor.0
        self.toY = anchor.1
        self.currentZone = RoomZone.nearestZone(x: anchor.0, y: anchor.1)
        self.behavior = Self.behaviorPools[initialState]?.first
            ?? PetBehavior(id: "nap_loaf", minFrames: 110, maxFrames: 160, weight: 1, cat: L("打盹中", "Napping"), dog: L("守候中", "Standing by"))
    }

    public static func anchor(for state: PetActivityState, species: PetSpecies) -> (Double, Double) {
        let isDog = species == .dog
        switch state {
        case .idle:
            return isDog ? (petCenterX + 10, deskY) : (macMiniX + 8, deskY)
        case .aiCoding:
            return (keyboardX + 23, deskY)
        case .localLLM:
            return (petCenterX - 6, deskY)
        case .heavyBuild:
            return (petCenterX, floorY)
        case .overheatOrMemAlert:
            return (petCenterX + 8, deskY)
        case .networkBurst:
            return (petCenterX, floorY)
        case .watchingVideo:
            return (petCenterX - 8, deskY)
        case .musicPlaying:
            return (petCenterX + 2, deskY)
        case .offline:
            return (98, floorY)
        }
    }

    public mutating func setTarget(state: PetActivityState, species: PetSpecies) {
        self.species = species
        guard state != targetState else { return }
        targetState = state

        let isEmergency = (state == .overheatOrMemAlert || state == .offline)

        // Alert & offline states interrupt user interactions immediately for safety
        if isEmergency {
            ballPlayTimer = 0
            ballBatsRemaining = 0
            ballHappyRestTimer = 0
            ballPounceTimer = 0
            activeDrinkTimer = 0
            pendingDrinkAfterMove = false
            userInteractionLockTicks = 0
            userPinnedZone = nil
            speciesShowcaseBehavior = nil
            speciesShowcaseTimer = 0
            activeEvent = nil
        }

        // Protect active user interactions (walking to a prop, staying on perch/desk/rug/windowsill,
        // sipping coffee, playing with yarn ball, or being dragged) from non-emergency telemetry flickers!
        if !isEmergency && isUserInteractionProtected {
            if !isPickedUp && ballPlayTimer > 0 {
                currentState = state
                pickNextBehavior(forceDifferent: false)
            }
            return
        }

        userPinnedZone = nil
        pendingDrinkAfterMove = false
        guard !isPickedUp else { return }

        let dest = Self.anchor(for: state, species: species)
        let destZone = RoomZone.nearestZone(x: dest.0, y: dest.1)
        navigate(to: (dest.0, dest.1), zone: destZone, initialNoticeFrames: 6)
    }

    public mutating func triggerRandomBehavior() {
        guard !isPickedUp else { return }
        guard currentState != .overheatOrMemAlert && currentState != .offline else { return }
        ballPlayTimer = 0
        ballBatsRemaining = 0
        ballHappyRestTimer = 0
        activeDrinkTimer = 0
        pendingDrinkAfterMove = false

        // Pick a fresh, non-repeating species-specific habit animation so "换动作" always feels varied
        // and alive even while the Mac is actively in .aiCoding!
        let speciesPool = Self.speciesExclusiveBehaviors(for: species)
        let freshSpecies = speciesPool.filter { !recentBehaviorIds.contains($0.id) }
        let chosenPool = freshSpecies.isEmpty ? speciesPool : freshSpecies
        if let chosen = weightedRandom(from: chosenPool) {
            startSpeciesShowcase(chosen)
        } else {
            userPinnedZone = nil
            userInteractionLockTicks = 0
            pickNextBehavior(forceDifferent: true)
        }
    }

    /// Triggers a specific species habit or cozy sleep animation (e.g. `cat_box_dive`, `dog_bone_chew`, `sleep_side_nap`).
    public mutating func triggerSpeciesBehavior(id: String, duration: Int? = nil) {
        guard !isPickedUp else { return }
        guard currentState != .overheatOrMemAlert && currentState != .offline else { return }
        let all = Self.catExclusiveBehaviors + Self.dogExclusiveBehaviors + Self.cozySleepBehaviors
        guard let matched = all.first(where: { $0.id == id }) else { return }
        startSpeciesShowcase(matched, overrideDuration: duration, isAutonomous: false)
    }

    private mutating func startSpeciesShowcase(_ chosen: PetBehavior, overrideDuration: Int? = nil, isAutonomous: Bool = false) {
        ballPlayTimer = 0
        ballBatsRemaining = 0
        ballHappyRestTimer = 0
        activeDrinkTimer = 0
        pendingDrinkAfterMove = false
        autonomousLowLoadBreak = isAutonomous
        recordBehaviorHistory(chosen.id)

        speciesShowcaseBehavior = chosen
        let dur = overrideDuration ?? Int.random(in: chosen.minFrames...chosen.maxFrames)
        speciesShowcaseTimer = max(90, dur)
        behaviorTick = 0
        userInteractionLockTicks = max(userInteractionLockTicks, speciesShowcaseTimer + 30)

        let zone = Self.preferredZone(forBehaviorId: chosen.id, species: species)
        userPinnedZone = zone
        if hypot(x - zone.anchor.x, y - zone.anchor.y) > 14.0 || abs(y - zone.anchor.y) > 8.0 {
            navigate(to: zone.anchor, zone: zone, initialNoticeFrames: 4)
        } else {
            waypointQueue.removeAll()
            activeLeg = nil
            phase = .active
            phaseTick = 0
            currentZone = zone
        }
    }

    private static func preferredZone(forBehaviorId id: String, species: PetSpecies) -> RoomZone {
        switch id {
        case "sleep_side_nap", "cat_box_dive", "cat_sunbeam_belly", "dog_zoomies", "dog_dig_rug", "dog_bone_chew", "dog_sniff_patrol":
            return .rug
        case "sleep_perch_curl":
            return (species == .cat || species == .redPanda) ? .perch : .rug
        case "cat_knock_cup", "cat_knead", "cat_chase_tail", "dog_spin_beg":
            return .desk
        default:
            return .desk
        }
    }

    // MARK: - Unscripted Cozy Room Random Events

    /// Spawns a delightful unscripted room micro-event (butterfly, windowBird, mysteryParcel, sunbeamSpot, laserDot).
    @discardableResult
    public mutating func triggerRandomEvent(kind: RoomRandomEventKind? = nil) -> RoomRandomEventKind {
        let chosenKind: RoomRandomEventKind
        if let kind {
            chosenKind = kind
        } else {
            let candidates = RoomRandomEventKind.allCases.filter { $0 != lastEventKind }
            chosenKind = candidates.randomElement() ?? .butterfly
        }
        lastEventKind = chosenKind
        hasReactedToCurrentEvent = false
        nextAutoEventCooldown = Int.random(in: 840...1320) // 28–44s until next surprise

        switch chosenKind {
        case .butterfly:
            activeEvent = ActiveRoomEvent(kind: .butterfly, x: 162, y: 80, vx: 0.2, vy: 0.1, ticksRemaining: 540)
        case .windowBird:
            activeEvent = ActiveRoomEvent(kind: .windowBird, x: 146, y: 69, vx: 0.25, vy: 0, ticksRemaining: 460)
        case .mysteryParcel:
            activeEvent = ActiveRoomEvent(kind: .mysteryParcel, x: 122, y: 148, vx: 0, vy: 0, ticksRemaining: 480)
        case .sunbeamSpot:
            activeEvent = ActiveRoomEvent(kind: .sunbeamSpot, x: 168, y: 148, vx: 0, vy: 0, ticksRemaining: 450)
        case .laserDot:
            activeEvent = ActiveRoomEvent(kind: .laserDot, x: 178, y: 108, vx: 0.6, vy: 0.25, ticksRemaining: 450)
        }
        return chosenKind
    }

    /// Resolves clicking the currently active random event and plays a matching species-distinct celebration!
    @discardableResult
    public mutating func interactWithActiveEvent() -> RoomRandomEventKind? {
        guard let ev = activeEvent else { return nil }
        activeEvent = nil
        nextAutoEventCooldown = Int.random(in: 780...1260)

        guard !isPickedUp && currentState != .overheatOrMemAlert && currentState != .offline else {
            return ev.kind
        }

        switch ev.kind {
        case .mysteryParcel:
            triggerSpeciesBehavior(id: species == .cat ? "cat_box_dive" : "dog_bone_chew", duration: 165)
        case .sunbeamSpot:
            triggerSpeciesBehavior(id: species == .cat ? "cat_sunbeam_belly" : "dog_spin_beg", duration: 155)
        case .butterfly:
            triggerSpeciesBehavior(id: species == .cat ? "cat_chase_tail" : "dog_zoomies", duration: 135)
        case .windowBird:
            jumpToZone(.windowsill)
        case .laserDot:
            triggerSpeciesBehavior(id: species == .cat ? "cat_chase_tail" : "dog_zoomies", duration: 130)
        }
        return ev.kind
    }

    /// Brief cozy pause when petted so live telemetry won't immediately pull the pet away.
    public mutating func triggerPokePause() {
        guard currentState != .overheatOrMemAlert && currentState != .offline else { return }
        if userPinnedZone == nil {
            userPinnedZone = currentZone
        }
        userInteractionLockTicks = max(userInteractionLockTicks, 90)
    }

    /// Enters or exits sustained short-break sleep mode (used during Pomodoro `.shortBreak`).
    /// While active, the pet removes headphones, curls up into `sleep_side_nap` or `sleep_perch_curl`,
    /// and ignores ordinary 1Hz telemetry state transitions until woken.
    public mutating func setForceSleep(_ sleeping: Bool) {
        if sleeping {
            wakeUpNarrativeTimer = 0
            let alreadySleepingPose = speciesShowcaseBehavior?.id == "sleep_side_nap"
                || speciesShowcaseBehavior?.id == "sleep_perch_curl"
            if isForceSleeping && alreadySleepingPose {
                speciesShowcaseTimer = max(speciesShowcaseTimer, 300)
                userInteractionLockTicks = max(userInteractionLockTicks, 300)
                return
            }
            isForceSleeping = true
            guard !isPickedUp && currentState != .overheatOrMemAlert && currentState != .offline else {
                return
            }
            let preferredId = (species == .cat || species == .redPanda) ? "sleep_perch_curl" : "sleep_side_nap"
            let sleepBehavior = Self.cozySleepBehaviors.first(where: { $0.id == preferredId })
                ?? Self.cozySleepBehaviors.first!
            startSpeciesShowcase(sleepBehavior, overrideDuration: 360, isAutonomous: false)
        } else {
            guard isForceSleeping else { return }
            isForceSleeping = false
            speciesShowcaseBehavior = nil
            speciesShowcaseTimer = 0
            autonomousLowLoadBreak = false
            userPinnedZone = nil
            userInteractionLockTicks = 0
            wakeUpNarrativeTimer = 90
            if currentState != targetState {
                currentState = targetState
                pickNextBehavior(forceDifferent: false)
            } else if let stretch = Self.behaviorPools[.idle]?.first(where: { $0.id == "stretch_yawn" }), currentState == .idle {
                behavior = stretch
                behaviorTick = 0
                behaviorDuration = stretch.minFrames
            }
        }
    }

    // MARK: - Direct Interactive Commands

    /// Routes the pet along real room surfaces (`walk -> hop -> walk`) to the coffee/tea bar
    /// and starts sipping a steaming mug upon arrival.
    public mutating func triggerCoffeeOrTeaBreak(isTea: Bool) {
        activeDrinkIsTea = isTea
        pendingDrinkAfterMove = true
        ballPlayTimer = 0
        ballBatsRemaining = 0
        ballHappyRestTimer = 0
        speciesShowcaseBehavior = nil
        speciesShowcaseTimer = 0
        userPinnedZone = .coffeeBar
        userInteractionLockTicks = 240
        guard !isPickedUp else { return }

        let dest = RoomZone.coffeeBar.anchor
        if hypot(x - dest.x, y - dest.y) < 10.0 && phase == .active {
            currentZone = .coffeeBar
            activeDrinkTimer = 180
            pendingDrinkAfterMove = false
            facing = 1
            return
        }
        navigate(to: dest, zone: .coffeeBar, initialNoticeFrames: 4)
    }

    /// Launches the yarn toy ball across the rug with parabolic bounce physics and starts an
    /// energetic multi-pounce ball play session (taking priority over coding/music/idle).
    public mutating func kickToyBall() {
        let dir: Double = ballX > 165 ? -1.0 : 1.0
        ballVX = dir * 3.6
        ballVY = -5.4
        ballActive = true
        ballPlayTimer = 270
        ballBatsRemaining = 4
        ballBatCooldown = 0
        ballHappyRestTimer = 0
        ballPounceTimer = 0
        activeDrinkTimer = 0
        pendingDrinkAfterMove = false
        speciesShowcaseBehavior = nil
        speciesShowcaseTimer = 0
        userPinnedZone = .rug
        userInteractionLockTicks = 300

        guard !isPickedUp else { return }
        guard currentState != .overheatOrMemAlert && currentState != .offline else { return }

        facing = ballX >= x ? 1 : -1
        if abs(y - RoomZone.rug.anchor.y) > 10.0 {
            let landingX = Self.clamp(ballX, Self.ballMinX + 8, Self.ballMaxX - 8)
            navigate(to: (landingX, RoomZone.rug.anchor.y), zone: .rug, initialNoticeFrames: 4)
        } else {
            // Already on floor plane: cancel any non-floor motion and start sprinting immediately
            waypointQueue.removeAll()
            activeLeg = nil
            phase = .active
            phaseTick = 0
            isAirborne = false
            currentZone = .rug
        }
    }

    /// Routes the pet to the requested room zone using physical multi-segment walk/hop locomotion
    /// and holds the pet happily at that zone for ~12 seconds even if live telemetry is `.aiCoding`.
    public mutating func jumpToZone(_ zone: RoomZone) {
        isPickedUp = false
        activeDrinkTimer = 0
        pendingDrinkAfterMove = false
        ballPlayTimer = 0
        ballBatsRemaining = 0
        ballHappyRestTimer = 0
        speciesShowcaseBehavior = nil
        speciesShowcaseTimer = 0
        userPinnedZone = zone
        userInteractionLockTicks = 360
        navigate(to: zone.anchor, zone: zone, initialNoticeFrames: 4)
    }

    /// Updates pointer coordinates in canonical `320×180` space for natural eye tracking.
    public mutating func updateCursor(x: Double?, y: Double?) {
        userCursorX = x
        userCursorY = y
        if let cx = x, let cy = y {
            lookTargetX = cx
            lookTargetY = cy
            if phase == .active, !isPickedUp, ballPlayTimer == 0, (currentState != .aiCoding || isUserRelaxing), abs(cx - self.x) > 14 {
                facing = cx >= self.x ? 1 : -1
            }
        } else if ballPlayTimer == 0 {
            lookTargetX = nil
            lookTargetY = nil
        }
    }

    /// Picks up the pet under the user's cursor (dangling stretch pose with gentle kicking paws).
    public mutating func beginDrag(at x: Double, y: Double) {
        isPickedUp = true
        isAirborne = true
        isRunningOnSurface = false
        verticalVelocity = 0
        waypointQueue.removeAll()
        activeLeg = nil
        activeDrinkTimer = 0
        pendingDrinkAfterMove = false
        pendingZoneTarget = nil
        ballPlayTimer = 0
        ballBatsRemaining = 0
        ballHappyRestTimer = 0
        speciesShowcaseBehavior = nil
        speciesShowcaseTimer = 0
        self.x = Self.clamp(x, 24, 296)
        self.y = Self.clamp(y, 24, 164)
        squashX = 0.88
        squashY = 1.16
    }

    /// Moves the picked-up pet smoothly with the pointer.
    public mutating func updateDrag(to x: Double, y: Double) {
        guard isPickedUp else { return }
        let clampedX = Self.clamp(x, 24, 296)
        let clampedY = Self.clamp(y, 24, 164)
        if abs(clampedX - self.x) > 1.2 {
            facing = clampedX >= self.x ? 1 : -1
        }
        self.x = clampedX
        self.y = clampedY
        walkCycle += 0.35
        squashX = 0.88
        squashY = 1.16
    }

    /// Releases the pet so it falls smoothly with gravity to the nearest `RoomZone` with landing squash.
    public mutating func endDrag(at x: Double, y: Double) {
        isPickedUp = false
        let dropX = Self.clamp(x, 24, 296)
        let dropY = Self.clamp(y, 24, 164)
        self.x = dropX
        self.y = dropY

        let targetZone = RoomZone.nearestZone(x: dropX, y: dropY)
        userPinnedZone = targetZone
        userInteractionLockTicks = 360
        pendingZoneTarget = targetZone
        waypointQueue = []
        let fallLeg = MotionLeg(kind: .hop, targetX: targetZone.anchor.x, targetY: targetZone.anchor.y, zone: targetZone)
        beginHopLeg(fallLeg, skipNotice: true)
    }

    public var narrative: String {
        if isPickedUp {
            return species == .dog
                ? L("被主人轻轻抱起，四爪悬空开心晃悠", "Lifted gently in the air, happily dangling all four paws")
                : L("被主人拎在半空，四只小爪轻轻蹬空气", "Scooped up mid-air, gently paddling tiny paws")
        }
        if activeDrinkTimer > 0 {
            if activeDrinkIsTea {
                return species == .dog
                    ? L("捧着温热抹茶杯小口啜饮，尾巴悠闲轻摆", "Sipping warm matcha with a relaxed wagging tail")
                    : L("双手捧起热抹茶杯轻轻吹热气，眯眼啜饮", "Holding a warm matcha bowl, gently blowing steam and sipping")
            } else {
                return species == .dog
                    ? L("捧着刚泡好的手冲咖啡提神，精神满满", "Sipping freshly brewed pour-over coffee, full of energy")
                    : L("捧起暖屋手冲咖啡吹着热气小口品尝", "Enjoying a freshly brewed cup of pour-over coffee")
            }
        }
        if ballPounceTimer > 0 {
            return species == .dog
                ? L("猛地前扑一爪把毛线球拍飞！", "Pounced forward and sent the yarn ball flying!")
                : L("压低身子一爪拍飞毛线球，满眼星光！", "Crouched and swatted the yarn ball with starry eyes!")
        }
        if ballPlayTimer > 0 {
            return species == .dog
                ? L("撒欢追着弹跳毛线球满地毯扑抓！", "Zooming across the rug chasing the bouncing yarn ball!")
                : L("瞳孔放大，在地毯上全力追扑弹跳毛线球！", "Eyes wide, going all-out chasing the bouncing yarn ball!")
        }
        if ballHappyRestTimer > 0 {
            return species == .dog
                ? L("玩球玩得超开心，吐舌喘气摇尾巴", "Had a blast playing ball, panting happily with a wagging tail")
                : L("玩够毛线球啦，趴在球旁眯眼满足喘气", "Tuckered out from yarn play, resting happily beside the ball")
        }
        if isForceSleeping && currentState != .overheatOrMemAlert && currentState != .offline {
            return L("小憩时间到～蜷成团陪你眯一会儿 Zzz", "Break time — curled up for a cozy catnap with you Zzz")
        }
        if wakeUpNarrativeTimer > 0 && currentState != .overheatOrMemAlert && currentState != .offline {
            return L("小憩结束！伸个懒腰继续陪你～", "Break's over! Big stretch, ready to keep you company")
        }
        if phase == .notice || phase == .moving {
            if let zone = pendingZoneTarget {
                return L("轻巧前往\(zone.displayName)…", "Heading over to the \(zone.displayName)…")
            }
            return L("切换至 \(targetState.displayName)…", "Switching to \(targetState.displayName)…")
        }
        if isShowcasingSpeciesBehavior, let sb = speciesShowcaseBehavior {
            return narrativeText(for: sb)
        }
        if isUserRelaxing, let zone = userPinnedZone {
            switch zone {
            case .desk:
                return species == .dog
                    ? L("乖巧坐在胡桃木书桌旁陪着你，开心摇尾巴", "Sitting right by the walnut desk keeping you company")
                    : L("乖巧趴在书桌 Mac 旁陪着你，轻轻摇尾巴", "Cozying up beside your Mac on the desk, tail swaying gently")
            case .perch:
                return (species == .dog || species == .capybara)
                    ? L("窝在书架旁的软垫上惬意小憩", "Lounging on the soft cushion by the bookshelf")
                    : L("蜷在木书架顶层软垫猫窝里眯眼打盹", "Curled up in the top shelf plush nest for a cozy snooze")
            case .windowsill:
                return species == .dog
                    ? L("趴在观景飘窗边吹风看云，时不时回头看你", "Enjoying the window breeze and clouds, glancing back at you")
                    : L("坐在暖阳飘窗台上看风景，尾巴悠闲晃荡", "Watching the view from the sunny windowsill with a swaying tail")
            case .rug:
                return species == .dog
                    ? L("在温暖编织地毯上撒欢打滚等你摸摸", "Rolling around on the woven rug waiting for pets")
                    : L("趴在编织地毯上舒展伸懒腰，满眼都是你", "Stretching out on the woven rug, eyes locked on you")
            case .coffeeBar:
                return species == .dog
                    ? L("守在暖屋手冲咖啡台旁闻着香气摇尾巴", "Waiting by the pour-over bar, sniffing the fresh aroma")
                    : L("坐在咖啡茶台边享受阵阵现磨咖啡香", "Relaxing by the coffee bar enjoying the fresh roast aroma")
            }
        }
        return narrativeText(for: behavior)
    }

    private func narrativeText(for item: PetBehavior) -> String {
        let fresh = latestBehavior(for: item)
        if species == .dog {
            return fresh.dogNarrative.isEmpty ? fresh.catNarrative : fresh.dogNarrative
        }
        return fresh.catNarrative.isEmpty ? fresh.dogNarrative : fresh.catNarrative
    }

    private func latestBehavior(for item: PetBehavior) -> PetBehavior {
        Self.behaviorCatalog.byId[item.id] ?? item
    }

    // MARK: - Main Per-Frame Simulation Step

    public mutating func step(nightMode: Bool, musicActive: Bool = false, lowSystemLoad: Bool = false) {
        // 1. Update 2D Toy Ball Physics, Unscripted Room Random Events & Low-Load Cozy Autonomy
        stepBallPhysics()
        stepActiveEvent(lowSystemLoad: lowSystemLoad)
        stepLowLoadAutonomy(lowSystemLoad: lowSystemLoad)

        // 2. Smooth atmosphere & prop crossfade blends
        let activeBlendState = (phase == .notice) ? currentState : targetState
        let speed = 0.085
        blend.coding = Self.lerp(blend.coding, activeBlendState == .aiCoding ? 1 : 0, speed)
        blend.llm = Self.lerp(blend.llm, activeBlendState == .localLLM ? 1 : 0, speed)
        blend.build = Self.lerp(blend.build, activeBlendState == .heavyBuild ? 1 : 0, speed)
        blend.alert = Self.lerp(blend.alert, activeBlendState == .overheatOrMemAlert ? 1 : 0, 0.11)
        blend.network = Self.lerp(blend.network, activeBlendState == .networkBurst ? 1 : 0, speed)
        blend.video = Self.lerp(blend.video, activeBlendState == .watchingVideo ? 1 : 0, speed)
        blend.music = Self.lerp(blend.music, activeBlendState == .musicPlaying ? 1 : 0, speed)
        blend.offline = Self.lerp(blend.offline, activeBlendState == .offline ? 1 : 0, 0.09)
        blend.night = Self.lerp(blend.night, nightMode ? 1 : 0, 0.07)

        let suppressingWorkProps = ballPlayTimer > 0 || ballHappyRestTimer > 0 || activeDrinkTimer > 0 || isUserRelaxing || isShowcasingSpeciesBehavior || isForceSleeping
        let canWearHeadphones = currentState != .heavyBuild
            && currentState != .overheatOrMemAlert
            && currentState != .offline
            && !isPickedUp
            && !isForceSleeping
        let wantsHeadphones = (musicActive || currentState == .musicPlaying) && canWearHeadphones
        // Keep pet's cute eyes uncovered during AI Coding (eyewear is only shown if explicitly equipped in Workshop)
        blend.visorDrop = Self.lerp(blend.visorDrop, 0, 0.16)
        blend.hatDrop = Self.lerp(blend.hatDrop, (currentState == .heavyBuild && phase == .active && !suppressingWorkProps) ? 1 : 0, 0.16)
        blend.headphonesDrop = Self.lerp(blend.headphonesDrop, wantsHeadphones ? 1 : 0, 0.16)

        if wakeUpNarrativeTimer > 0 { wakeUpNarrativeTimer -= 1 }
        if isForceSleeping && currentState != .overheatOrMemAlert && currentState != .offline {
            if speciesShowcaseBehavior == nil || (speciesShowcaseBehavior?.id != "sleep_side_nap" && speciesShowcaseBehavior?.id != "sleep_perch_curl") {
                let preferredId = (species == .cat || species == .redPanda) ? "sleep_perch_curl" : "sleep_side_nap"
                speciesShowcaseBehavior = Self.cozySleepBehaviors.first(where: { $0.id == preferredId }) ?? Self.cozySleepBehaviors.first
            }
            speciesShowcaseTimer = max(speciesShowcaseTimer, 180)
            userInteractionLockTicks = max(userInteractionLockTicks, 180)
        }

        blend.hologramWobble *= 0.9
        blend.screenTapFlicker *= 0.88

        let targetRGB = Self.accentTarget(for: activeBlendState)
        accentRGB = (
            Self.lerp(accentRGB.0, targetRGB.0, 0.08),
            Self.lerp(accentRGB.1, targetRGB.1, 0.08),
            Self.lerp(accentRGB.2, targetRGB.2, 0.08)
        )

        // 3. Picked-up override: hover under cursor with gentle kicking paws
        if isPickedUp {
            isAirborne = true
            isRunningOnSurface = false
            walkCycle += 0.28
            squashX = Self.lerp(squashX, 0.88, 0.25)
            squashY = Self.lerp(squashY, 1.16, 0.25)
            return
        }

        if activeDrinkTimer > 0 { activeDrinkTimer -= 1 }
        if ballPounceTimer > 0 { ballPounceTimer -= 1 }
        if ballBatCooldown > 0 { ballBatCooldown -= 1 }

        // Keep gaze locked on ball or active room random event when user cursor isn't hovering
        if ballPlayTimer > 0 {
            if userCursorX == nil {
                lookTargetX = ballX
                lookTargetY = ballY
            }
        } else if let ev = activeEvent, userCursorX == nil {
            lookTargetX = ev.x
            lookTargetY = ev.y
        } else if userCursorX == nil {
            lookTargetX = nil
            lookTargetY = nil
        }

        // 4. Multi-waypoint locomotion & active behavior state machine
        switch phase {
        case .notice:
            phaseTick += 1
            isAirborne = false
            isRunningOnSurface = false
            verticalVelocity = 0

            let isHopUpcoming = activeLeg?.kind == .hop
            if isHopUpcoming {
                let crouchT = min(1.0, Double(phaseTick) / Double(max(1, phaseDuration)))
                squashX = Self.lerp(1.0, 1.22, crouchT)
                squashY = Self.lerp(1.0, 0.78, crouchT)
            } else {
                squashX = Self.lerp(squashX, 1.0, 0.25)
                squashY = Self.lerp(squashY, 1.0, 0.25)
            }

            if phaseTick >= phaseDuration {
                if let leg = activeLeg {
                    if leg.kind == .hop {
                        beginHopFlight(for: leg)
                    } else {
                        beginWalkFlight(for: leg)
                    }
                } else {
                    phase = .active
                    phaseTick = 0
                }
            }

        case .moving:
            guard let leg = activeLeg else {
                phase = .active
                isAirborne = false
                isRunningOnSurface = false
                break
            }

            switch leg.kind {
            case .walk:
                // Constant-speed surface walk/run — NEVER floats!
                isAirborne = false
                isRunningOnSurface = true
                jumpArcHeight = 0
                verticalVelocity = 0

                let walkSpeed = ballPlayTimer > 0 ? 2.6 : 2.4
                let dx = leg.targetX - x
                let dy = leg.targetY - y
                let dist = hypot(dx, dy)

                if abs(dx) > 0.4 {
                    facing = dx >= 0 ? 1 : -1
                }

                if dist <= walkSpeed {
                    x = leg.targetX
                    y = leg.targetY
                    currentZone = leg.zone
                    walkCycle += 0.34
                    completeCurrentLeg(wasHop: false)
                } else {
                    x += (dx / dist) * walkSpeed
                    y += (dy / dist) * walkSpeed
                    walkCycle += 0.34
                    let strideBob = sin(walkCycle * 1.4) * 0.03
                    squashX = 1.0 + strideBob
                    squashY = 1.0 - strideBob
                }

            case .hop:
                // True gravity parabola hop between elevations
                phaseTick += 1
                let t = Double(phaseTick)
                let T = Double(max(1, phaseDuration))
                let rawT = min(1.0, t / T)

                x = Self.lerp(fromX, toX, rawT)
                y = fromY + hopInitVY * t + 0.5 * hopGravity * t * t
                verticalVelocity = hopInitVY + hopGravity * t
                isAirborne = rawT < 0.98
                isRunningOnSurface = false

                if rawT < 0.25 {
                    squashX = Self.lerp(squashX, 0.82, 0.45)
                    squashY = Self.lerp(squashY, 1.24, 0.45)
                } else if rawT < 0.88 {
                    squashX = Self.lerp(squashX, 0.94, 0.28)
                    squashY = Self.lerp(squashY, 1.08, 0.28)
                } else {
                    squashX = Self.lerp(squashX, 1.05, 0.35)
                    squashY = Self.lerp(squashY, 0.95, 0.35)
                }

                if phaseTick >= phaseDuration {
                    x = toX
                    y = toY
                    isAirborne = false
                    verticalVelocity = 0
                    currentZone = leg.zone
                    completeCurrentLeg(wasHop: true)
                }
            }

        case .settle:
            phaseTick += 1
            isAirborne = false
            isRunningOnSurface = false
            verticalVelocity = 0

            let t = min(1.0, Double(phaseTick) / Double(max(1, phaseDuration)))
            let overshoot = sin(t * .pi) * 0.04
            squashX = Self.lerp(1.20, 1.0, Self.easeOutCubic(t)) - overshoot
            squashY = Self.lerp(0.80, 1.0, Self.easeOutCubic(t)) + overshoot

            if phaseTick >= phaseDuration {
                squashX = 1.0
                squashY = 1.0
                if !waypointQueue.isEmpty {
                    startNextQueuedLeg(initialNoticeFrames: 4)
                } else {
                    finishNavigationToActive()
                }
            }

        case .active:
            isAirborne = false
            verticalVelocity = 0
            squashX = Self.lerp(squashX, 1.0, 0.24)
            squashY = Self.lerp(squashY, 1.0, 0.24)

            // PRIORITY 1 (non-alert): Active multi-pounce toy ball play on the rug
            if ballPlayTimer > 0 && currentState != .overheatOrMemAlert && currentState != .offline {
                stepActiveBallPlay()
                return
            }

            // Happy panting rest beside the ball before returning to workstation
            if ballHappyRestTimer > 0 {
                ballHappyRestTimer -= 1
                isRunningOnSurface = false
                if ballHappyRestTimer == 0 {
                    userPinnedZone = nil
                    userInteractionLockTicks = 0
                }
                return
            }

            // PRIORITY 2: Active sipping at coffee/tea bar
            if activeDrinkTimer > 0 {
                isRunningOnSurface = false
                let dest = RoomZone.coffeeBar.anchor
                if abs(dest.y - y) > 8.0 {
                    navigate(to: dest, zone: .coffeeBar, initialNoticeFrames: 4)
                    return
                }
                moveHorizontallyOnSurface(toward: dest.x, surfaceY: dest.y, speed: 2.0)
                currentZone = .coffeeBar
                if activeDrinkTimer == 1 {
                    userInteractionLockTicks = min(userInteractionLockTicks, 45)
                }
                return
            }

            // PRIORITY 2B: Active Species-Specific Habit or Low-Load Cozy Sleep Showcase
            if isShowcasingSpeciesBehavior, let sb = speciesShowcaseBehavior {
                behaviorTick += 1
                let zone = userPinnedZone ?? Self.preferredZone(forBehaviorId: sb.id, species: species)
                let dest = zone.anchor
                if abs(dest.y - y) > 8.0 {
                    navigate(to: dest, zone: zone, initialNoticeFrames: 4)
                    return
                }
                stepSpeciesBehaviorMotion(behaviorId: sb.id, baseAnchor: dest)
                currentZone = zone
                speciesShowcaseTimer -= 1
                if userInteractionLockTicks > 0 {
                    userInteractionLockTicks = max(0, userInteractionLockTicks - 1)
                }
                if speciesShowcaseTimer <= 0 {
                    speciesShowcaseBehavior = nil
                    speciesShowcaseTimer = 0
                    autonomousLowLoadBreak = false
                    userPinnedZone = nil
                    userInteractionLockTicks = 0
                    if currentState != targetState {
                        currentState = targetState
                        pickNextBehavior(forceDifferent: false)
                    }
                }
                return
            }

            // PRIORITY 3: User-directed stay at a chosen zone (perch, windowsill, desk companion, rug, coffeeBar)
            // Honored across ALL non-emergency states (including `.aiCoding`) so user interactions NEVER snap back!
            if let pinned = userPinnedZone,
               userInteractionLockTicks > 0,
               currentState != .overheatOrMemAlert,
               currentState != .offline {
                let dest = pinned.anchor
                if abs(dest.y - y) > 8.0 {
                    navigate(to: dest, zone: pinned, initialNoticeFrames: 4)
                    return
                }
                moveHorizontallyOnSurface(toward: dest.x, surfaceY: dest.y, speed: 1.95)
                currentZone = pinned
                // Only decrement lock once arrived on-surface so walking never eats into companion stay time!
                if !isRunningOnSurface {
                    userInteractionLockTicks -= 1
                }
                if userInteractionLockTicks <= 0 {
                    userPinnedZone = nil
                    if currentState != targetState {
                        currentState = targetState
                        pickNextBehavior(forceDifferent: false)
                    }
                }
                return
            }

            behaviorTick += 1
            let anchor = Self.anchor(for: currentState, species: species)
            var goalX = anchor.0
            var goalY = anchor.1
            var goalZone = RoomZone.nearestZone(x: goalX, y: goalY)
            var surfaceSpeed = 1.95

            if currentState == .idle {
                switch behavior.id {
                case "curious_patrol":
                    let p = sin((Double(behaviorTick) / Double(max(1, behaviorDuration))) * .pi * 2)
                    goalX = Self.petCenterX + p * 38
                    goalY = Self.deskY
                    goalZone = .desk
                case "perch_lounge":
                    let dest = species == .cat ? RoomZone.perch.anchor : RoomZone.rug.anchor
                    goalX = dest.x
                    goalY = dest.y
                    goalZone = species == .cat ? .perch : .rug
                case "window_gaze":
                    let dest = RoomZone.windowsill.anchor
                    goalX = dest.x
                    goalY = dest.y
                    goalZone = .windowsill
                case "sip_tea_break":
                    let dest = RoomZone.coffeeBar.anchor
                    goalX = dest.x
                    goalY = dest.y
                    goalZone = .coffeeBar
                    if activeDrinkTimer == 0 && abs(y - dest.y) <= 8.0 && abs(x - dest.x) < 8.0 && behaviorTick == 18 {
                        activeDrinkIsTea = true
                        activeDrinkTimer = 64
                    }
                case "sleep_side_nap", "cat_box_dive", "cat_sunbeam_belly", "dog_dig_rug", "dog_bone_chew":
                    let dest = RoomZone.rug.anchor
                    goalX = dest.x
                    goalY = dest.y
                    goalZone = .rug
                case "sleep_perch_curl":
                    let dest = species == .cat ? RoomZone.perch.anchor : RoomZone.rug.anchor
                    goalX = dest.x
                    goalY = dest.y
                    goalZone = species == .cat ? .perch : .rug
                case "dog_zoomies":
                    let phaseVal = (Double(behaviorTick) * 3.1).truncatingRemainder(dividingBy: 140)
                    let dir = phaseVal < 70 ? 1 : -1
                    goalX = Self.petCenterX + (dir == 1 ? (phaseVal - 35) : (105 - phaseVal - 35))
                    goalY = Self.floorY
                    goalZone = .rug
                    surfaceSpeed = 3.1
                case "dog_sniff_patrol":
                    let p = sin((Double(behaviorTick) / Double(max(1, behaviorDuration))) * .pi * 2)
                    goalX = Self.petCenterX + p * 52
                    goalY = Self.floorY
                    goalZone = .rug
                    surfaceSpeed = 1.65
                case "cat_knead", "cat_knock_cup", "cat_chase_tail", "dog_spin_beg":
                    goalX = RoomZone.desk.anchor.x
                    goalY = Self.deskY
                    goalZone = .desk
                default:
                    goalZone = .desk
                }
            } else if currentState == .overheatOrMemAlert && behavior.id == "hug_fan" {
                goalX = 218
                goalY = Self.deskY
                goalZone = .desk
                facing = 1
            } else if currentState == .overheatOrMemAlert && behavior.id == "alarm_pace" {
                let p = sin(Double(behaviorTick) * 0.14)
                goalX = Self.petCenterX + p * 34
                goalY = Self.deskY
                goalZone = .desk
                surfaceSpeed = 2.3
            } else if currentState == .heavyBuild && (behavior.id == "haul_crates" || behavior.id == "crate_wobble") {
                let cycle = (Double(behaviorTick) * 1.45).truncatingRemainder(dividingBy: 120)
                let dir = cycle < 60 ? 1 : -1
                goalX = Self.petCenterX + (dir == 1 ? (cycle - 30) : (90 - cycle - 30))
                goalY = Self.floorY
                goalZone = .rug
                surfaceSpeed = 2.2
            } else if currentState == .networkBurst && (behavior.id == "leap_catch" || behavior.id == "zoomies_dash") {
                let spd = behavior.id == "zoomies_dash" ? 2.9 : 2.1
                let phaseVal = (Double(behaviorTick) * spd).truncatingRemainder(dividingBy: 140)
                let dir = phaseVal < 70 ? 1 : -1
                goalX = Self.petCenterX + (dir == 1 ? (phaseVal - 35) : (105 - phaseVal - 35))
                goalY = Self.floorY
                goalZone = .rug
                surfaceSpeed = spd
            }

            if currentState == .localLLM && behavior.id == "bat_hologram" && (behaviorTick == 24 || behaviorTick == 50) {
                blend.hologramWobble = 1.0
            }
            if currentState == .offline && behavior.id == "paw_screen" && (behaviorTick == 28 || behaviorTick == 46) {
                blend.screenTapFlicker = 1.0
            }

            // NEVER cross-elevation lerp in `.active`! Always route via real walk -> hop -> walk!
            if abs(goalY - y) > 8.0 {
                navigate(to: (goalX, goalY), zone: goalZone, initialNoticeFrames: 4)
                return
            }

            moveHorizontallyOnSurface(toward: goalX, surfaceY: goalY, speed: surfaceSpeed)
            currentZone = goalZone

            if behaviorTick >= behaviorDuration {
                pickNextBehavior(forceDifferent: true)
            }
        }
    }

    // MARK: - Active Ball-Chasing & Multi-Pounce Sub-Step

    private mutating func stepActiveBallPlay() {
        ballPlayTimer -= 1

        // If somehow not on the floor yet, route physically down to the rug first!
        let floorY = RoomZone.rug.anchor.y
        if abs(y - floorY) > 10.0 {
            let landingX = Self.clamp(ballX, Self.ballMinX + 8, Self.ballMaxX - 8)
            navigate(to: (landingX, floorY), zone: .rug, initialNoticeFrames: 4)
            return
        }

        currentZone = .rug
        let chaseX = Self.clamp(ballX, Self.ballMinX + 4, Self.ballMaxX - 4)
        let dx = chaseX - x
        let runSpeed = 2.6

        if abs(dx) > 1.2 {
            facing = dx >= 0 ? 1 : -1
        }

        if abs(dx) > 4.0 {
            let stepX = dx > 0 ? min(runSpeed, dx) : max(-runSpeed, dx)
            x += stepX
            y = floorY
            isRunningOnSurface = true
            walkCycle += 0.42
            let strideBob = sin(walkCycle * 1.5) * 0.035
            squashX = 1.0 + strideBob
            squashY = 1.0 - strideBob
        } else {
            x = chaseX
            y = floorY
            isRunningOnSurface = false
        }

        // Check pounce / bat range (< 16px)
        let distToBall = abs(x - ballX)
        let ballLowEnough = abs(ballY - Self.ballFloorY) < 28.0
        if distToBall < 16.0 && ballLowEnough && ballBatCooldown == 0 && ballBatsRemaining > 0 {
            ballPounceTimer = 14
            ballBatCooldown = 26
            ballBatEventCounter += 1
            ballBatsRemaining -= 1

            // Bat ball briskly toward the opposite half of the rug
            let batDir: Double
            if ballX > 195 {
                batDir = -1.0
            } else if ballX < 130 {
                batDir = 1.0
            } else {
                batDir = (ballBatEventCounter % 2 == 1) ? 1.0 : -1.0
            }

            let speedTable: [Double] = [3.8, 3.2, 4.1, 3.0]
            let liftTable: [Double] = [-4.6, -3.8, -4.8, -3.5]
            let idx = (ballBatEventCounter - 1) % speedTable.count
            ballVX = batDir * speedTable[idx]
            ballVY = liftTable[idx]
            ballActive = true

            facing = batDir >= 0 ? 1 : -1
            squashX = 0.86
            squashY = 1.16
            isRunningOnSurface = false
        }

        // End play session cleanly after completing all bats or timer expiration
        if ballBatsRemaining <= 0 || ballPlayTimer <= 0 {
            ballPlayTimer = 0
            ballBatsRemaining = 0
            ballHappyRestTimer = 24
            isRunningOnSurface = false
        }
    }

    // MARK: - Multi-Segment Surface Path Builder (Walk -> Hop -> Walk)

    private mutating func navigate(
        to dest: (x: Double, y: Double),
        zone destZone: RoomZone,
        initialNoticeFrames: Int = 4
    ) {
        pendingZoneTarget = destZone
        let legs = buildPath(fromX: x, fromY: y, fromZone: currentZone, toX: dest.x, toY: dest.y, toZone: destZone)
        guard !legs.isEmpty else {
            currentZone = destZone
            finishNavigationToActive()
            return
        }
        waypointQueue = legs
        startNextQueuedLeg(initialNoticeFrames: initialNoticeFrames)
    }

    private func buildPath(
        fromX: Double,
        fromY: Double,
        fromZone: RoomZone,
        toX: Double,
        toY: Double,
        toZone: RoomZone
    ) -> [MotionLeg] {
        let startTier = SurfaceTier.classify(y: fromY)
        let endTier = SurfaceTier.classify(y: toY)

        // Same elevation & same surface tier: pure walk (NEVER hop or float!)
        if abs(toY - fromY) <= 8.0 && startTier == endTier {
            if hypot(toX - fromX, toY - fromY) < 1.5 {
                return []
            }
            return [MotionLeg(kind: .walk, targetX: toX, targetY: toY, zone: toZone)]
        }

        var legs: [MotionLeg] = []
        var curX = fromX
        var curY = fromY
        var curTier = startTier

        func appendWalk(to tx: Double, _ ty: Double, zone: RoomZone) {
            if hypot(tx - curX, ty - curY) >= 2.0 {
                legs.append(MotionLeg(kind: .walk, targetX: tx, targetY: ty, zone: zone))
                curX = tx
                curY = ty
            }
        }

        func appendHop(to tx: Double, _ ty: Double, zone: RoomZone, newTier: SurfaceTier) {
            legs.append(MotionLeg(kind: .hop, targetX: tx, targetY: ty, zone: zone))
            curX = tx
            curY = ty
            curTier = newTier
        }

        func bestDeskEdge(towardX: Double) -> (deskX: Double, floorX: Double) {
            let leftCost = abs(curX - Self.deskLeftJumpX) + abs(towardX - Self.floorLeftLandX)
            let rightCost = abs(curX - Self.deskRightJumpX) + abs(towardX - Self.floorRightLandX)
            return rightCost <= leftCost
                ? (Self.deskRightJumpX, Self.floorRightLandX)
                : (Self.deskLeftJumpX, Self.floorLeftLandX)
        }

        // Step A: Descend from elevated perch or windowsill onto the desk hub first
        if curTier == .perch && endTier != .perch {
            appendHop(to: Self.deskLeftJumpX, Self.deskY, zone: .desk, newTier: .desk)
        } else if curTier == .windowsill && endTier != .windowsill {
            appendHop(to: RoomZone.windowsill.anchor.x, Self.deskY, zone: .desk, newTier: .desk)
        }

        // Step B: Move between floor and desk via nearest jump edge
        if curTier == .floor && endTier != .floor {
            let edgeTargetX: Double = switch endTier {
            case .perch: Self.deskLeftJumpX
            case .windowsill: RoomZone.windowsill.anchor.x
            default: toX
            }
            let edge = bestDeskEdge(towardX: edgeTargetX)
            appendWalk(to: edge.floorX, Self.floorY, zone: .rug)
            appendHop(to: edge.deskX, Self.deskY, zone: .desk, newTier: .desk)
        } else if curTier == .desk && endTier == .floor {
            let edge = bestDeskEdge(towardX: toX)
            appendWalk(to: edge.deskX, Self.deskY, zone: .desk)
            appendHop(to: edge.floorX, Self.floorY, zone: .rug, newTier: .floor)
        }

        // Step C: Ascend from desk hub to perch or windowsill
        if curTier == .desk && endTier == .perch {
            appendWalk(to: Self.deskLeftJumpX, Self.deskY, zone: .desk)
            appendHop(to: toX, toY, zone: .perch, newTier: .perch)
            return legs
        } else if curTier == .desk && endTier == .windowsill {
            appendWalk(to: RoomZone.windowsill.anchor.x, Self.deskY, zone: .desk)
            appendHop(to: toX, toY, zone: .windowsill, newTier: .windowsill)
            return legs
        }

        // Step D: Final surface walk to exact destination point
        appendWalk(to: toX, toY, zone: toZone)
        return legs
    }

    private mutating func startNextQueuedLeg(initialNoticeFrames: Int) {
        guard !waypointQueue.isEmpty else {
            finishNavigationToActive()
            return
        }
        let next = waypointQueue.removeFirst()
        activeLeg = next
        fromX = x
        fromY = y
        toX = next.targetX
        toY = next.targetY
        if abs(toX - fromX) > 0.5 {
            facing = toX >= fromX ? 1 : -1
        }

        if next.kind == .hop {
            beginHopLeg(next, skipNotice: false, crouchFrames: 4)
        } else if initialNoticeFrames > 0 {
            phase = .notice
            phaseTick = 0
            phaseDuration = initialNoticeFrames
            jumpArcHeight = 0
            isAirborne = false
            isRunningOnSurface = false
        } else {
            beginWalkFlight(for: next)
        }
    }

    private mutating func beginWalkFlight(for leg: MotionLeg) {
        activeLeg = leg
        fromX = x
        fromY = y
        toX = leg.targetX
        toY = leg.targetY
        jumpArcHeight = 0
        isAirborne = false
        isRunningOnSurface = true
        phase = .moving
        phaseTick = 0
        let dist = hypot(toX - fromX, toY - fromY)
        phaseDuration = max(1, Int(ceil(dist / 2.15)))
    }

    private mutating func beginHopLeg(_ leg: MotionLeg, skipNotice: Bool, crouchFrames: Int = 4) {
        activeLeg = leg
        fromX = x
        fromY = y
        toX = leg.targetX
        toY = leg.targetY
        if abs(toX - fromX) > 0.5 {
            facing = toX >= fromX ? 1 : -1
        }

        if skipNotice {
            beginHopFlight(for: leg)
        } else {
            phase = .notice
            phaseTick = 0
            phaseDuration = max(3, crouchFrames)
            isAirborne = false
            isRunningOnSurface = false
            squashX = 1.12
            squashY = 0.88
        }
    }

    private mutating func beginHopFlight(for leg: MotionLeg) {
        activeLeg = leg
        fromX = x
        fromY = y
        toX = leg.targetX
        toY = leg.targetY
        let dy = toY - fromY
        let dist = hypot(toX - fromX, dy)

        // Crisp 12–15 frame real gravity parabola
        let duration = max(12, min(15, Int(round(11.0 + dist * 0.04))))
        let T = Double(duration)
        let g = max(0.68, min(0.86, 0.72 + abs(dy) * 0.002))
        let vy0 = (dy - 0.5 * g * T * T) / T

        hopGravity = g
        hopInitVY = vy0
        verticalVelocity = vy0
        jumpArcHeight = max(8.0, (vy0 * vy0) / (2.0 * g))

        phase = .moving
        phaseTick = 0
        phaseDuration = duration
        isAirborne = true
        isRunningOnSurface = false
        squashX = 0.82
        squashY = 1.24
    }

    private mutating func completeCurrentLeg(wasHop: Bool) {
        activeLeg = nil
        jumpArcHeight = 0
        isAirborne = false
        isRunningOnSurface = false

        if wasHop {
            // 6-frame landing squash cushion after every physical hop
            phase = .settle
            phaseTick = 0
            phaseDuration = 6
            squashX = 1.20
            squashY = 0.80
        } else if !waypointQueue.isEmpty {
            // Seamless handoff from walk -> next leg (crouch if hop, continuous if walk)
            startNextQueuedLeg(initialNoticeFrames: 0)
        } else {
            // Brief settle at destination
            phase = .settle
            phaseTick = 0
            phaseDuration = 5
            squashX = 1.06
            squashY = 0.94
        }
    }

    private mutating func finishNavigationToActive() {
        activeLeg = nil
        pendingZoneTarget = nil
        isAirborne = false
        isRunningOnSurface = false
        verticalVelocity = 0

        if pendingDrinkAfterMove {
            activeDrinkTimer = 180
            pendingDrinkAfterMove = false
            currentZone = .coffeeBar
            facing = 1
        }
        // When arriving at the cat perch nest via click or drag-drop, curl up cozily inside the nest to sleep!
        if currentZone == .perch,
           userPinnedZone == .perch,
           !isForceSleeping,
           speciesShowcaseBehavior == nil,
           currentState != .overheatOrMemAlert,
           currentState != .offline,
           let curlSleep = Self.cozySleepBehaviors.first(where: { $0.id == "sleep_perch_curl" }) {
            speciesShowcaseBehavior = curlSleep
            speciesShowcaseTimer = max(userInteractionLockTicks, 320)
            behaviorTick = 0
        }
        if currentState != targetState && !isUserInteractionProtected {
            currentState = targetState
            pickNextBehavior(forceDifferent: false)
        }
        phase = .active
        phaseTick = 0
    }

    private mutating func moveHorizontallyOnSurface(toward goalX: Double, surfaceY: Double, speed: Double) {
        let dx = goalX - x
        if abs(dx) > 1.2 {
            facing = dx >= 0 ? 1 : -1
            let stepX = dx > 0 ? min(speed, dx) : max(-speed, dx)
            x += stepX
            y = Self.lerp(y, surfaceY, 0.35)
            isRunningOnSurface = true
            walkCycle += min(0.45, abs(stepX) * 0.17)
        } else {
            x = goalX
            y = surfaceY
            isRunningOnSurface = false
        }
    }

    // MARK: - 2D Bouncing Toy Ball Physics

    private mutating func stepBallPhysics() {
        guard ballActive else { return }

        ballVY += 0.36 // gravity
        ballX += ballVX
        ballY += ballVY

        // Left / Right bounds bounce (x: 84...242)
        if ballX < Self.ballMinX {
            ballX = Self.ballMinX
            ballVX = abs(ballVX) * 0.78
        } else if ballX > Self.ballMaxX {
            ballX = Self.ballMaxX
            ballVX = -abs(ballVX) * 0.78
        }

        // Floor collision & damping (y = 154)
        if ballY >= Self.ballFloorY {
            ballY = Self.ballFloorY
            if abs(ballVY) > 0.7 {
                ballVY = -abs(ballVY) * 0.62
            } else {
                ballVY = 0
            }
            ballVX *= 0.94
        }

        if ballY >= Self.ballFloorY - 0.05 && abs(ballVY) < 0.12 && abs(ballVX) < 0.08 {
            ballY = Self.ballFloorY
            ballVX = 0
            ballVY = 0
            ballActive = false
        }
    }

    private mutating func stepSpeciesBehaviorMotion(behaviorId: String, baseAnchor: (x: Double, y: Double)) {
        switch behaviorId {
        case "dog_zoomies":
            let phaseVal = (Double(behaviorTick) * 3.1).truncatingRemainder(dividingBy: 140)
            let dir = phaseVal < 70 ? 1 : -1
            let goalX = Self.petCenterX + (dir == 1 ? (phaseVal - 35) : (105 - phaseVal - 35))
            moveHorizontallyOnSurface(toward: goalX, surfaceY: Self.floorY, speed: 3.1)
        case "dog_sniff_patrol":
            let p = sin(Double(behaviorTick) * 0.055)
            let goalX = Self.petCenterX + p * 54
            moveHorizontallyOnSurface(toward: goalX, surfaceY: Self.floorY, speed: 1.65)
        case "cat_chase_tail":
            if behaviorTick % 10 == 0 {
                facing = -facing
            }
            moveHorizontallyOnSurface(toward: baseAnchor.x, surfaceY: baseAnchor.y, speed: 1.8)
            isRunningOnSurface = false
        default:
            moveHorizontallyOnSurface(toward: baseAnchor.x, surfaceY: baseAnchor.y, speed: 1.95)
        }
    }

    // MARK: - Unscripted Room Random Event Simulation & Low-Load Cozy Autonomy

    private mutating func stepActiveEvent(lowSystemLoad: Bool) {
        // Emergency states clear random events cleanly
        if currentState == .overheatOrMemAlert || currentState == .offline {
            activeEvent = nil
            return
        }

        if var ev = activeEvent {
            ev.ticksRemaining -= 1
            ev.phase += 0.09
            switch ev.kind {
            case .butterfly:
                // Slow, dreamy garden-butterfly drift with gentle pauses at turning points (easy to click!)
                let t = ev.phase * 0.24
                ev.x = 160 + sin(t) * 44
                ev.y = 84 + sin(t * 1.35) * 14 + cos(t * 0.55) * 4
            case .windowBird:
                // Plump little bird perched on outer windowsill with playful micro-hops
                ev.x += ev.vx
                if ev.x < 126 { ev.x = 126; ev.vx = abs(ev.vx) }
                if ev.x > 194 { ev.x = 194; ev.vx = -abs(ev.vx) }
                let hop = (Int(ev.phase * 12) % 24 < 6) ? abs(sin(ev.phase * 6)) * 3.0 : 0.0
                ev.y = 69.0 - hop
            case .mysteryParcel:
                ev.x = 122
                ev.y = 148
            case .sunbeamSpot:
                ev.x = 168 + sin(ev.phase * 0.15) * 4
                ev.y = 148
            case .laserDot:
                // Playful clickable red dot wandering smoothly across desk & rug
                if ev.ticksRemaining % 52 == 0 {
                    let targetOnRug = (ev.ticksRemaining / 52) % 2 == 0
                    ev.vx = Double.random(in: -0.85...0.85)
                    ev.vy = targetOnRug ? Double.random(in: 0.2...0.55) : Double.random(in: -0.55...(-0.2))
                }
                ev.x = Self.clamp(ev.x + ev.vx, 96, 232)
                ev.y = Self.clamp(ev.y + ev.vy, 98, 152)
                if ev.x <= 96 || ev.x >= 232 { ev.vx = -ev.vx }
                if ev.y <= 98 || ev.y >= 152 { ev.vy = -ev.vy }
            }

            // During low-load / idle calm periods, pet spontaneously walks over to enjoy or investigate the event!
            let elapsed = ev.maxTicks - ev.ticksRemaining
            if (lowSystemLoad || currentState == .idle)
                && !hasReactedToCurrentEvent
                && elapsed >= 36
                && phase == .active
                && !isUserInteractionProtected {
                hasReactedToCurrentEvent = true
                switch ev.kind {
                case .sunbeamSpot:
                    let targetId = species == .cat ? "cat_sunbeam_belly" : "sleep_side_nap"
                    if let matched = (Self.catExclusiveBehaviors + Self.cozySleepBehaviors).first(where: { $0.id == targetId }) {
                        startSpeciesShowcase(matched, overrideDuration: 190, isAutonomous: true)
                    }
                case .windowBird:
                    autonomousLowLoadBreak = true
                    userPinnedZone = .windowsill
                    userInteractionLockTicks = 210
                    navigate(to: RoomZone.windowsill.anchor, zone: .windowsill, initialNoticeFrames: 4)
                case .mysteryParcel:
                    let targetId = species == .cat ? "cat_box_dive" : "dog_sniff_patrol"
                    if let matched = (Self.catExclusiveBehaviors + Self.dogExclusiveBehaviors).first(where: { $0.id == targetId }) {
                        startSpeciesShowcase(matched, overrideDuration: 170, isAutonomous: true)
                    }
                case .butterfly, .laserDot:
                    break // Gaze tracks butterfly/laser naturally while waiting for user to click!
                }
            }

            if ev.ticksRemaining <= 0 {
                activeEvent = nil
                hasReactedToCurrentEvent = false
            } else {
                activeEvent = ev
            }
            return
        }

        // Naturally spawn occasional unscripted events (nearly 2x livelier when system is calm/idle!)
        if !isPickedUp && ballPlayTimer == 0 && activeDrinkTimer == 0 {
            nextAutoEventCooldown -= (lowSystemLoad || currentState == .idle) ? 2 : 1
            if nextAutoEventCooldown <= 0 {
                _ = triggerRandomEvent()
            }
        }
    }

    /// When the computer is at very low load doing almost nothing, let the pet naturally go lie down
    /// to sleep, perform a species habit, or trigger a cozy room surprise — and wake promptly if real load returns!
    private mutating func stepLowLoadAutonomy(lowSystemLoad: Bool) {
        let isBusyWork = currentState == .overheatOrMemAlert
            || currentState == .offline
            || currentState == .heavyBuild
            || currentState == .localLLM
            || currentState == .watchingVideo

        if !lowSystemLoad || isBusyWork {
            lowLoadQuietTicks = 0
            // If real workload just spiked while pet was on an autonomous low-load nap, wake smoothly!
            if autonomousLowLoadBreak && !lowSystemLoad {
                autonomousLowLoadBreak = false
                speciesShowcaseBehavior = nil
                speciesShowcaseTimer = 0
                userPinnedZone = nil
                userInteractionLockTicks = 0
            }
            return
        }

        guard phase == .active, !isUserInteractionProtected else {
            return
        }

        lowLoadQuietTicks += 1
        // After ~10s of quiet low load, autonomously nap, spawn a random event, or do a cozy habit!
        if lowLoadQuietTicks >= 300 {
            lowLoadQuietTicks = 0
            let roll = Int.random(in: 0..<100)
            if roll < 45 {
                let sleepPool = Self.cozySleepBehaviors
                if let nap = weightedRandom(from: sleepPool) {
                    startSpeciesShowcase(nap, isAutonomous: true)
                }
            } else if roll < 75 && activeEvent == nil {
                _ = triggerRandomEvent()
            } else {
                let speciesPool = Self.speciesExclusiveBehaviors(for: species)
                let fresh = speciesPool.filter { !recentBehaviorIds.contains($0.id) }
                if let habit = weightedRandom(from: fresh.isEmpty ? speciesPool : fresh) {
                    startSpeciesShowcase(habit, isAutonomous: true)
                }
            }
        }
    }

    private mutating func recordBehaviorHistory(_ id: String) {
        recentBehaviorIds.removeAll { $0 == id }
        recentBehaviorIds.append(id)
        if recentBehaviorIds.count > 4 {
            recentBehaviorIds.removeFirst()
        }
    }

    private func weightedRandom(from candidates: [PetBehavior]) -> PetBehavior? {
        guard !candidates.isEmpty else { return nil }
        let totalWeight = candidates.reduce(0) { $0 + $1.weight }
        var roll = Int.random(in: 0..<max(1, totalWeight))
        for item in candidates {
            roll -= item.weight
            if roll < 0 {
                return item
            }
        }
        return candidates[0]
    }

    private mutating func pickNextBehavior(forceDifferent: Bool) {
        let rawPool = Self.behaviorPools[currentState] ?? Self.behaviorPools[.idle]!
        // Filter by species so each species performs its own matching or shared habits!
        let speciesPool = rawPool.filter { item in
            guard let filter = item.speciesFilter else { return true }
            if filter == species { return true }
            if species == .redPanda && filter == .cat { return true }
            if species == .capybara && (item.id == "cat_sunbeam_belly" || item.id == "dog_sniff_patrol") { return true }
            return false
        }
        let pool = speciesPool.isEmpty ? rawPool : speciesPool

        var candidates = pool
        if forceDifferent && pool.count > 1 {
            let notRecent = pool.filter { !recentBehaviorIds.contains($0.id) && $0.id != behavior.id }
            if !notRecent.isEmpty {
                candidates = notRecent
            } else {
                candidates = pool.filter { $0.id != behavior.id }
            }
        }
        let chosen = weightedRandom(from: candidates) ?? candidates[0]
        recordBehaviorHistory(chosen.id)
        behavior = chosen
        behaviorTick = 0
        behaviorDuration = Int.random(in: chosen.minFrames...chosen.maxFrames)
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, v))
    }

    private static func easeOutCubic(_ t: Double) -> Double {
        1 - pow(1 - t, 3)
    }

    private static func accentTarget(for state: PetActivityState) -> (Double, Double, Double) {
        switch state {
        case .idle: return (52, 199, 89)
        case .aiCoding: return (96, 165, 250)
        case .localLLM: return (229, 160, 13)
        case .heavyBuild: return (245, 158, 11)
        case .overheatOrMemAlert: return (239, 68, 68)
        case .networkBurst: return (251, 191, 36)
        case .watchingVideo: return (59, 130, 246)
        case .musicPlaying: return (16, 185, 129)
        case .offline: return (82, 82, 91)
        }
    }
}
