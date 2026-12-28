import Foundation

// MARK: - PetGenome v2.0 (Backward Compatible with v1.0 JSON)

public enum PetSpecies: String, Codable, Sendable, CaseIterable, Identifiable {
    case cat = "cat"
    case dog = "dog"
    case redPanda = "red_panda"
    case capybara = "capybara"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cat: return L("猫猫", "Cat")
        case .dog: return L("狗狗", "Dog")
        case .redPanda: return L("小熊猫", "Red Panda")
        case .capybara: return L("水豚", "Capybara")
        }
    }

    public var shortLabel: String {
        switch self {
        case .cat: return L("猫", "Cat")
        case .dog: return L("狗", "Dog")
        case .redPanda: return L("小熊猫", "Red Panda")
        case .capybara: return L("水豚", "Capybara")
        }
    }
}

public enum PetBodyType: String, Codable, CaseIterable, Identifiable, Sendable {
    case slim
    case standard
    case chubby

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .slim: return L("修长", "Slim")
        case .standard: return L("标准", "Standard")
        case .chubby: return L("圆润", "Chubby")
        }
    }
}

public enum PetEyeStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case round
    case dot
    case cool
    case heterochromia

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .round: return L("亮圆眼", "Bright Round")
        case .dot: return L("豆豆眼", "Button Dot")
        case .cool: return L("半眯酷眼", "Cool Half-Lid")
        case .heterochromia: return L("异瞳", "Odd-Eyed")
        }
    }
}

public enum PetEarStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case pointed
    case folded
    case bigEars = "big_ears"
    case floppy
    case airplane

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pointed: return L("立耳", "Pointed")
        case .folded: return L("折耳", "Folded")
        case .bigEars: return L("大耳", "Big Ears")
        case .floppy: return L("垂耳", "Floppy")
        case .airplane: return L("飞机耳", "Airplane")
        }
    }
}

public enum PetEyePatch: String, Codable, Sendable, CaseIterable, Identifiable {
    case none
    case left
    case right

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L("无", "None")
        case .left: return L("左眼斑", "Left Patch")
        case .right: return L("右眼斑", "Right Patch")
        }
    }
}

public enum PetHeadwear: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case headphones
    case beanie
    case beret
    case sprout
    case crown

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L("无", "None")
        case .headphones: return L("降噪耳机", "Headphones")
        case .beanie: return L("毛线帽", "Beanie")
        case .beret: return L("贝雷帽", "Beret")
        case .sprout: return L("发芽小草", "Sprout")
        case .crown: return L("像素皇冠", "Pixel Crown")
        }
    }
}

public enum PetEyewear: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case cyberVisor = "cyber_visor"
    case roundGlasses = "round_glasses"
    case goggles

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L("无", "None")
        case .cyberVisor: return L("赛博墨镜", "Cyber Visor")
        case .roundGlasses: return L("圆框眼镜", "Round Glasses")
        case .goggles: return L("护目镜", "Goggles")
        }
    }
}

public enum PetNeckwear: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case bellCollar = "bell_collar"
    case plaidScarf = "plaid_scarf"
    case bowtie
    case dutyBadge = "duty_badge"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L("无", "None")
        case .bellCollar: return L("铃铛项圈", "Bell Collar")
        case .plaidScarf: return L("格子围巾", "Plaid Scarf")
        case .bowtie: return L("小领结", "Bowtie")
        case .dutyBadge: return L("值班工牌", "Duty Badge")
        }
    }
}

public enum PetHandProp: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case coffeeCup = "coffee_cup"
    case matchaBowl = "matcha_bowl"
    case driedFish = "dried_fish"
    case miniDriver = "mini_driver"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return L("无", "None")
        case .coffeeCup: return L("热咖啡杯", "Hot Coffee")
        case .matchaBowl: return L("抹茶碗", "Matcha Bowl")
        case .driedFish: return L("像素小鱼干", "Pixel Fish Snack")
        case .miniDriver: return L("迷你螺丝刀", "Mini Driver")
        }
    }
}

public struct PetPalette: Codable, Sendable, Equatable {
    public var primaryFur: String
    public var secondaryFur: String
    public var bellyFur: String
    public var earInner: String
    public var eyes: String
    public var secondaryEye: String
    public var nose: String
    public var collar: String

    public init(
        primaryFur: String,
        secondaryFur: String,
        bellyFur: String,
        earInner: String,
        eyes: String,
        secondaryEye: String = "#F59E0B",
        nose: String,
        collar: String
    ) {
        self.primaryFur = primaryFur
        self.secondaryFur = secondaryFur
        self.bellyFur = bellyFur
        self.earInner = earInner
        self.eyes = eyes
        self.secondaryEye = secondaryEye
        self.nose = nose
        self.collar = collar
    }

    private enum CodingKeys: String, CodingKey {
        case primaryFur, secondaryFur, bellyFur, earInner, eyes, secondaryEye, nose, collar
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.primaryFur = try c.decode(String.self, forKey: .primaryFur)
        self.secondaryFur = try c.decode(String.self, forKey: .secondaryFur)
        self.bellyFur = try c.decode(String.self, forKey: .bellyFur)
        self.earInner = try c.decode(String.self, forKey: .earInner)
        self.eyes = try c.decode(String.self, forKey: .eyes)
        self.secondaryEye = try c.decodeIfPresent(String.self, forKey: .secondaryEye) ?? "#F59E0B"
        self.nose = try c.decode(String.self, forKey: .nose)
        self.collar = try c.decode(String.self, forKey: .collar)
    }
}

public struct PetMarkings: Codable, Sendable, Equatable {
    public var whitePaws: Bool
    public var whiteTailTip: Bool
    public var foreheadM: Bool
    public var eyePatch: PetEyePatch
    public var blush: Bool
    public var whiskers: Bool
    public var whiteScarf: Bool
    public var backStripes: Bool

    public init(
        whitePaws: Bool,
        whiteTailTip: Bool,
        foreheadM: Bool,
        eyePatch: PetEyePatch,
        blush: Bool = true,
        whiskers: Bool = true,
        whiteScarf: Bool = false,
        backStripes: Bool = false
    ) {
        self.whitePaws = whitePaws
        self.whiteTailTip = whiteTailTip
        self.foreheadM = foreheadM
        self.eyePatch = eyePatch
        self.blush = blush
        self.whiskers = whiskers
        self.whiteScarf = whiteScarf
        self.backStripes = backStripes
    }

    private enum CodingKeys: String, CodingKey {
        case whitePaws, whiteTailTip, foreheadM, eyePatch, blush, whiskers, whiteScarf, backStripes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.whitePaws = try c.decodeIfPresent(Bool.self, forKey: .whitePaws) ?? false
        self.whiteTailTip = try c.decodeIfPresent(Bool.self, forKey: .whiteTailTip) ?? false
        self.foreheadM = try c.decodeIfPresent(Bool.self, forKey: .foreheadM) ?? false
        self.eyePatch = try c.decodeIfPresent(PetEyePatch.self, forKey: .eyePatch) ?? .none
        self.blush = try c.decodeIfPresent(Bool.self, forKey: .blush) ?? true
        self.whiskers = try c.decodeIfPresent(Bool.self, forKey: .whiskers) ?? true
        self.whiteScarf = try c.decodeIfPresent(Bool.self, forKey: .whiteScarf) ?? false
        self.backStripes = try c.decodeIfPresent(Bool.self, forKey: .backStripes) ?? false
    }
}

public struct PetAccessories: Codable, Sendable, Equatable {
    public var collarBell: Bool
    public var cyberVisorColor: String
    public var headwear: PetHeadwear
    public var eyewear: PetEyewear
    public var neckwear: PetNeckwear
    public var handProp: PetHandProp

    public init(
        collarBell: Bool,
        cyberVisorColor: String,
        headwear: PetHeadwear = .none,
        eyewear: PetEyewear = .none,
        neckwear: PetNeckwear = .bellCollar,
        handProp: PetHandProp = .none
    ) {
        self.collarBell = collarBell
        self.cyberVisorColor = cyberVisorColor
        self.headwear = headwear
        self.eyewear = eyewear
        self.neckwear = neckwear
        self.handProp = handProp
    }

    private enum CodingKeys: String, CodingKey {
        case collarBell, cyberVisorColor, headwear, eyewear, neckwear, handProp
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let bell = try c.decodeIfPresent(Bool.self, forKey: .collarBell) ?? true
        self.collarBell = bell
        self.cyberVisorColor = try c.decodeIfPresent(String.self, forKey: .cyberVisorColor) ?? "#38BDF8"
        self.headwear = try c.decodeIfPresent(PetHeadwear.self, forKey: .headwear) ?? .none
        self.eyewear = try c.decodeIfPresent(PetEyewear.self, forKey: .eyewear) ?? .none
        self.neckwear = try c.decodeIfPresent(PetNeckwear.self, forKey: .neckwear) ?? (bell ? .bellCollar : .none)
        self.handProp = try c.decodeIfPresent(PetHandProp.self, forKey: .handProp) ?? .none
    }
}

public struct PetGenome: Codable, Sendable, Equatable, Identifiable {
    public var id: String { petId }
    public let schemaVersion: Int
    public var petId: String
    public var name: String
    public var species: PetSpecies
    public var bodyTemplate: String
    public var bodyType: PetBodyType
    public var earStyle: PetEarStyle
    public var eyeStyle: PetEyeStyle
    public var pattern: String
    public var palette: PetPalette
    public var markings: PetMarkings
    public var accessories: PetAccessories

    public init(
        schemaVersion: Int = 2,
        petId: String,
        name: String,
        species: PetSpecies,
        bodyTemplate: String,
        bodyType: PetBodyType = .standard,
        earStyle: PetEarStyle,
        eyeStyle: PetEyeStyle = .round,
        pattern: String,
        palette: PetPalette,
        markings: PetMarkings,
        accessories: PetAccessories
    ) {
        self.schemaVersion = schemaVersion
        self.petId = petId
        self.name = name
        self.species = species
        self.bodyTemplate = bodyTemplate
        self.bodyType = bodyType
        self.earStyle = earStyle
        self.eyeStyle = eyeStyle
        self.pattern = pattern
        self.palette = palette
        self.markings = markings
        self.accessories = accessories
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, petId, name, species, bodyTemplate, bodyType, earStyle, eyeStyle, pattern, palette, markings, accessories
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.petId = try c.decode(String.self, forKey: .petId)
        self.name = try c.decode(String.self, forKey: .name)
        self.species = try c.decode(PetSpecies.self, forKey: .species)
        let template = try c.decode(String.self, forKey: .bodyTemplate)
        self.bodyTemplate = template
        if let explicitBody = try c.decodeIfPresent(PetBodyType.self, forKey: .bodyType) {
            self.bodyType = explicitBody
        } else if template.contains("chubby") {
            self.bodyType = .chubby
        } else if template.contains("sleek") {
            self.bodyType = .slim
        } else {
            self.bodyType = .standard
        }
        self.earStyle = try c.decode(PetEarStyle.self, forKey: .earStyle)
        self.eyeStyle = try c.decodeIfPresent(PetEyeStyle.self, forKey: .eyeStyle) ?? .round
        self.pattern = try c.decode(String.self, forKey: .pattern)
        self.palette = try c.decode(PetPalette.self, forKey: .palette)
        self.markings = try c.decode(PetMarkings.self, forKey: .markings)
        self.accessories = try c.decode(PetAccessories.self, forKey: .accessories)
    }

    // MARK: - 14 Kawaii Chibi Presets (6 original IDs preserved + 8 Phase 2 presets)

    public static var orangeCat: PetGenome {
        PetGenome(
            petId: "pet_01_daju",
            name: L("大橘", "Marmalade"),
            species: .cat,
            bodyTemplate: "cat_chubby",
            bodyType: .chubby,
            earStyle: .pointed,
            eyeStyle: .round,
            pattern: "tabby_bicolor",
            palette: PetPalette(
                primaryFur: "#F0A554",
                secondaryFur: "#C5712E",
                bellyFur: "#FFF5E8",
                earInner: "#F7B2B7",
                eyes: "#4CD97B",
                secondaryEye: "#F59E0B",
                nose: "#E88290",
                collar: "#E04848"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: true, foreheadM: true, eyePatch: .none, blush: true, whiskers: true, whiteScarf: false, backStripes: true),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#38BDF8", neckwear: .bellCollar)
        )
    }

    public static var shibaDog: PetGenome {
        PetGenome(
            petId: "pet_02_achai",
            name: L("阿柴", "Shiba"),
            species: .dog,
            bodyTemplate: "dog_shiba",
            bodyType: .standard,
            earStyle: .pointed,
            eyeStyle: .round,
            pattern: "bicolor",
            palette: PetPalette(
                primaryFur: "#E89B4C",
                secondaryFur: "#B86B2B",
                bellyFur: "#FFF6EA",
                earInner: "#F2B2AC",
                eyes: "#2B201A",
                secondaryEye: "#F59E0B",
                nose: "#2A1F1C",
                collar: "#22C55E"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: true, foreheadM: false, eyePatch: .none, blush: true, whiskers: false, whiteScarf: true, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#F59E0B", neckwear: .bellCollar)
        )
    }

    public static var cyberBlackCat: PetGenome {
        PetGenome(
            petId: "pet_03_heihei",
            name: L("煤球", "Sooty"),
            species: .cat,
            bodyTemplate: "cat_sleek",
            bodyType: .slim,
            earStyle: .pointed,
            eyeStyle: .round,
            pattern: "solid",
            palette: PetPalette(
                primaryFur: "#383C4D",
                secondaryFur: "#222532",
                bellyFur: "#4D5368",
                earInner: "#DA8FA2",
                eyes: "#FACC15",
                secondaryEye: "#38BDF8",
                nose: "#E695A6",
                collar: "#38BDF8"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: false, foreheadM: false, eyePatch: .none, blush: true, whiskers: true, whiteScarf: false, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#F43F5E", neckwear: .bellCollar)
        )
    }

    public static var calicoFoldCat: PetGenome {
        PetGenome(
            petId: "pet_04_sanhua",
            name: L("团子", "Mochi"),
            species: .cat,
            bodyTemplate: "cat_chubby",
            bodyType: .chubby,
            earStyle: .folded,
            eyeStyle: .round,
            pattern: "calico",
            palette: PetPalette(
                primaryFur: "#FAF4EB",
                secondaryFur: "#EE9446",
                bellyFur: "#FFFFFF",
                earInner: "#F7B2B7",
                eyes: "#38BDF8",
                secondaryEye: "#F59E0B",
                nose: "#F094A2",
                collar: "#EC4899"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: false, foreheadM: false, eyePatch: .right, blush: true, whiskers: true, whiteScarf: false, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#22D3EE", neckwear: .bellCollar)
        )
    }

    public static var corgiDog: PetGenome {
        PetGenome(
            petId: "pet_05_keji",
            name: L("土豆", "Tater"),
            species: .dog,
            bodyTemplate: "dog_corgi",
            bodyType: .chubby,
            earStyle: .bigEars,
            eyeStyle: .round,
            pattern: "bicolor",
            palette: PetPalette(
                primaryFur: "#EEA856",
                secondaryFur: "#C27834",
                bellyFur: "#FFFBF2",
                earInner: "#F6B3B3",
                eyes: "#342218",
                secondaryEye: "#F59E0B",
                nose: "#2A1F1B",
                collar: "#F59E0B"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: true, foreheadM: false, eyePatch: .none, blush: true, whiskers: false, whiteScarf: true, backStripes: false),
            accessories: PetAccessories(collarBell: false, cyberVisorColor: "#38BDF8", neckwear: .none)
        )
    }

    public static var goldenDog: PetGenome {
        PetGenome(
            petId: "pet_06_jinmao",
            name: L("布丁", "Pudding"),
            species: .dog,
            bodyTemplate: "dog_golden",
            bodyType: .standard,
            earStyle: .floppy,
            eyeStyle: .round,
            pattern: "solid",
            palette: PetPalette(
                primaryFur: "#F3CC7E",
                secondaryFur: "#CFA04E",
                bellyFur: "#FFF6E3",
                earInner: "#E6B28B",
                eyes: "#382516",
                secondaryEye: "#F59E0B",
                nose: "#2E211D",
                collar: "#EF4444"
            ),
            markings: PetMarkings(whitePaws: false, whiteTailTip: false, foreheadM: false, eyePatch: .none, blush: true, whiskers: false, whiteScarf: false, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#34D399", neckwear: .plaidScarf)
        )
    }

    public static var americanShorthairCat: PetGenome {
        PetGenome(
            petId: "pet_07_meiduan",
            name: L("美短", "Silver"),
            species: .cat,
            bodyTemplate: "cat_standard",
            bodyType: .standard,
            earStyle: .pointed,
            eyeStyle: .round,
            pattern: "silver_tabby",
            palette: PetPalette(
                primaryFur: "#D4DAE2",
                secondaryFur: "#778191",
                bellyFur: "#F9FAFB",
                earInner: "#F2B4BE",
                eyes: "#34D399",
                secondaryEye: "#F59E0B",
                nose: "#E3909C",
                collar: "#3B82F6"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: false, foreheadM: true, eyePatch: .none, blush: true, whiskers: true, whiteScarf: true, backStripes: true),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#38BDF8", neckwear: .bowtie)
        )
    }

    public static var siameseCat: PetGenome {
        PetGenome(
            petId: "pet_08_xianluo",
            name: L("暹罗", "Siamese"),
            species: .cat,
            bodyTemplate: "cat_sleek",
            bodyType: .slim,
            earStyle: .pointed,
            eyeStyle: .round,
            pattern: "seal_point",
            palette: PetPalette(
                primaryFur: "#F5EBDC",
                secondaryFur: "#5A4033",
                bellyFur: "#FDF8F0",
                earInner: "#9E7866",
                eyes: "#38BDF8",
                secondaryEye: "#60A5FA",
                nose: "#4A3429",
                collar: "#8B5CF6"
            ),
            markings: PetMarkings(whitePaws: false, whiteTailTip: false, foreheadM: false, eyePatch: .none, blush: true, whiskers: true, whiteScarf: false, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#60A5FA", headwear: .none, neckwear: .bellCollar)
        )
    }

    public static var tuxedoCat: PetGenome {
        PetGenome(
            petId: "pet_09_nainiu",
            name: L("奶牛", "Tuxedo"),
            species: .cat,
            bodyTemplate: "cat_standard",
            bodyType: .standard,
            earStyle: .airplane,
            eyeStyle: .round,
            pattern: "tuxedo",
            palette: PetPalette(
                primaryFur: "#FAF9F7",
                secondaryFur: "#2D313D",
                bellyFur: "#FFFFFF",
                earInner: "#F6B4BC",
                eyes: "#F59E0B",
                secondaryEye: "#38BDF8",
                nose: "#EE94A2",
                collar: "#EF4444"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: true, foreheadM: false, eyePatch: .left, blush: true, whiskers: true, whiteScarf: true, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#F59E0B", neckwear: .bowtie)
        )
    }

    public static var britishBlueCat: PetGenome {
        PetGenome(
            petId: "pet_10_lanmao",
            name: L("蓝猫", "Blue"),
            species: .cat,
            bodyTemplate: "cat_chubby",
            bodyType: .chubby,
            earStyle: .folded,
            eyeStyle: .round,
            pattern: "solid_blue",
            palette: PetPalette(
                primaryFur: "#8896A8",
                secondaryFur: "#627084",
                bellyFur: "#C4CDD8",
                earInner: "#E3B0BC",
                eyes: "#F59E0B",
                secondaryEye: "#FBBF24",
                nose: "#5D6878",
                collar: "#D97706"
            ),
            markings: PetMarkings(whitePaws: false, whiteTailTip: false, foreheadM: false, eyePatch: .none, blush: true, whiskers: true, whiteScarf: false, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#F59E0B", eyewear: .none, neckwear: .bellCollar)
        )
    }

    public static var borderCollieDog: PetGenome {
        PetGenome(
            petId: "pet_11_bianmu",
            name: L("边牧", "Collie"),
            species: .dog,
            bodyTemplate: "dog_sleek",
            bodyType: .slim,
            earStyle: .pointed,
            eyeStyle: .heterochromia,
            pattern: "collie_bicolor",
            palette: PetPalette(
                primaryFur: "#353B48",
                secondaryFur: "#20242E",
                bellyFur: "#F9FBFD",
                earInner: "#DFA6AC",
                eyes: "#5C402F",
                secondaryEye: "#38BDF8",
                nose: "#22252F",
                collar: "#10B981"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: true, foreheadM: false, eyePatch: .none, blush: true, whiskers: false, whiteScarf: true, backStripes: false),
            accessories: PetAccessories(collarBell: false, cyberVisorColor: "#38BDF8", neckwear: .dutyBadge)
        )
    }

    public static var samoyedDog: PetGenome {
        PetGenome(
            petId: "pet_12_samoye",
            name: L("萨摩耶", "Samoyed"),
            species: .dog,
            bodyTemplate: "dog_chubby",
            bodyType: .chubby,
            earStyle: .pointed,
            eyeStyle: .dot,
            pattern: "fluffy_white",
            palette: PetPalette(
                primaryFur: "#FFFDF9",
                secondaryFur: "#ECE6D8",
                bellyFur: "#FFFFFF",
                earInner: "#F7BEC2",
                eyes: "#261E1B",
                secondaryEye: "#261E1B",
                nose: "#2E2522",
                collar: "#38BDF8"
            ),
            markings: PetMarkings(whitePaws: true, whiteTailTip: true, foreheadM: false, eyePatch: .none, blush: true, whiskers: false, whiteScarf: true, backStripes: false),
            accessories: PetAccessories(collarBell: true, cyberVisorColor: "#38BDF8", neckwear: .plaidScarf)
        )
    }

    public static var redPanda: PetGenome {
        PetGenome(
            petId: "pet_13_redpanda",
            name: L("小熊猫", "Red Panda"),
            species: .redPanda,
            bodyTemplate: "red_panda_chubby",
            bodyType: .chubby,
            earStyle: .pointed,
            eyeStyle: .round,
            pattern: "ring_tail",
            palette: PetPalette(
                primaryFur: "#DF6F38",
                secondaryFur: "#5D2A1A",
                bellyFur: "#4A251B",
                earInner: "#FAF4EA",
                eyes: "#231915",
                secondaryEye: "#F59E0B",
                nose: "#1F1715",
                collar: "#16A34A"
            ),
            markings: PetMarkings(whitePaws: false, whiteTailTip: true, foreheadM: false, eyePatch: .none, blush: true, whiskers: true, whiteScarf: true, backStripes: true),
            accessories: PetAccessories(collarBell: false, cyberVisorColor: "#34D399", headwear: .none, neckwear: .none)
        )
    }

    public static var capybara: PetGenome {
        PetGenome(
            petId: "pet_14_capybara",
            name: L("卡皮巴拉", "Capybara"),
            species: .capybara,
            bodyTemplate: "capybara_chubby",
            bodyType: .chubby,
            earStyle: .folded,
            eyeStyle: .dot,
            pattern: "zen_cocoa",
            palette: PetPalette(
                primaryFur: "#C89D70",
                secondaryFur: "#8D5F3D",
                bellyFur: "#EFE0C9",
                earInner: "#E8B09A",
                eyes: "#2A1E1A",
                secondaryEye: "#2A1E1A",
                nose: "#5A3A28",
                collar: "#F97316"
            ),
            markings: PetMarkings(whitePaws: false, whiteTailTip: false, foreheadM: false, eyePatch: .none, blush: true, whiskers: false, whiteScarf: false, backStripes: false),
            accessories: PetAccessories(collarBell: false, cyberVisorColor: "#F59E0B", headwear: .none, neckwear: .none)
        )
    }

    private static let allPresetsCache = LanguageVersionedCache<[PetGenome]>()

    public static var allPresets: [PetGenome] {
        allPresetsCache.value {
            [
                .orangeCat,
                .shibaDog,
                .cyberBlackCat,
                .calicoFoldCat,
                .corgiDog,
                .goldenDog,
                .americanShorthairCat,
                .siameseCat,
                .tuxedoCat,
                .britishBlueCat,
                .borderCollieDog,
                .samoyedDog,
                .redPanda,
                .capybara
            ]
        }
    }
}

// MARK: - PetGenomeStore (Persistent JSON Genome Store)

/// Thread-safe persistent store for customized `PetGenome v2`.
/// Defaults to `~/Library/Application Support/PawStat/pet_genome_v2.json` and degrades
/// gracefully on sandbox or disk errors without crashing.
public final class PetGenomeStore: @unchecked Sendable {
    public static var defaultStorageURL: URL {
        FileManager.pawStatApplicationSupportDirectory
            .appendingPathComponent("pet_genome_v2.json", isDirectory: false)
    }

    public let storageURL: URL
    private let lock = NSLock()

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL
    }

    public func load() -> PetGenome {
        lock.lock()
        defer { lock.unlock() }

        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path) else {
            return .orangeCat
        }
        do {
            let data = try Data(contentsOf: storageURL)
            return try JSONDecoder().decode(PetGenome.self, from: data)
        } catch {
            return .orangeCat
        }
    }

    public func save(_ genome: PetGenome) {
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
            let data = try encoder.encode(genome)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Gracefully ignore sandbox/filesystem write errors without crashing.
        }
    }
}
