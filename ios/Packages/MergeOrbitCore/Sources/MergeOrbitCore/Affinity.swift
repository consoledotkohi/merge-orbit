import Foundation

/** 손님 종족 14종. rawValue는 앱 그림 이름(<id>-face, resident-<id>-walk1)과 같다 */
public enum GuestSpecies: String, CaseIterable, Codable, Sendable {
    case tinkerbot, porong, pengla, fros, murimuri, kkumul, octo, lumiwhale
    case sparky, lepto, echoling, owlprof, oldlumen, nova

    public var name: String {
        switch self {
        case .tinkerbot: "틴커봇"
        case .porong: "뽀롱이"
        case .pengla: "펭글라"
        case .fros: "프로스"
        case .murimuri: "무리무리"
        case .kkumul: "꾸물 상단"
        case .octo: "옥토 선장"
        case .lumiwhale: "루미웨일"
        case .sparky: "스파키"
        case .lepto: "렙토"
        case .echoling: "에코링"
        case .owlprof: "부엉 교수"
        case .oldlumen: "올드 루멘"
        case .nova: "노바"
        }
    }

    /** 처음 찾아오는 챕터. 입주하면 이 챕터 마을을 돌아다닌다 */
    public var chapter: Int {
        switch self {
        case .tinkerbot, .porong: 1
        case .pengla, .fros: 2
        case .murimuri, .kkumul: 3
        case .octo, .lumiwhale: 4
        case .sparky, .lepto: 5
        case .echoling, .owlprof: 6
        case .oldlumen, .nova: 7
        }
    }

    /** 단계마다 열리는 사연 한 줄 (GuestStories) */
    public var stories: [String] { GuestStories.lines[self] ?? [] }
}

/// A profile portrait is independent of the characters' equipped cosmetics.
public enum ProfilePortrait: Hashable, Sendable {
    case yuri, bibo, guest(GuestSpecies), outfit(CosmeticItem)

    public static let all: [Self] = [.yuri, .bibo] + GuestSpecies.allCases.map(Self.guest) +
        CosmeticCatalog.all.filter { $0.kind == .outfit && !$0.isStarter }.map(Self.outfit)

    public var id: String {
        switch self {
        case .yuri: "yuri"
        case .bibo: "bibo"
        case .guest(let species): species.rawValue
        case .outfit(let item): item.id
        }
    }

    init?(id: String) {
        switch id {
        case "yuri": self = .yuri
        case "bibo": self = .bibo
        default:
            if let species = GuestSpecies(rawValue: id) {
                self = .guest(species)
            } else if let item = CosmeticCatalog.item(id), item.kind == .outfit, !item.isStarter {
                self = .outfit(item)
            } else {
                return nil
            }
        }
    }

    public var name: String {
        switch self {
        case .yuri: "유리"
        case .bibo: "비보"
        case .guest(let species): species.name
        case .outfit(let item): item.name
        }
    }

    /// Progress toward a guest portrait; outfit portraits use wardrobe ownership.
    public func lockedProgress(in affinity: Affinity) -> (current: Int, needed: Int)? {
        switch self {
        case .yuri, .bibo, .guest(.tinkerbot), .guest(.porong), .outfit:
            return nil
        case .guest(let species):
            guard affinity.hearts(species) == 0, let progress = affinity.progress(species) else { return nil }
            return (max(0, progress.current), progress.needed)
        }
    }
}

/** 손님 호감도: 그 종족 주문 하나를 납품할 때마다 +1. 누적 값으로 하트 단계를 정한다 */
public struct Affinity: Codable, Equatable, Sendable {
    /** 하트가 하나씩 차는 누적 납품 수 (기획 확정) */
    public static let thresholds = [3, 8, 15, 25, 40]
    public static var maxHearts: Int { thresholds.count }
    /** 입주한 종족 주문의 금화 보너스 (+10%) */
    public static let residentBonusPercent = 10

    private var points: [String: Int] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        points = try values.decode([String: Int].self, forKey: .points)
        guard points.values.allSatisfy({ $0 >= 0 }) else {
            throw DecodingError.dataCorruptedError(
                forKey: .points, in: values, debugDescription: "Invalid affinity points"
            )
        }
    }

    public func points(_ species: GuestSpecies) -> Int { points[species.rawValue] ?? 0 }

    public func hearts(_ species: GuestSpecies) -> Int {
        Self.hearts(points: points(species))
    }

    public static func hearts(points: Int) -> Int {
        thresholds.filter { points >= $0 }.count
    }

    /** 다음 하트까지 (지금 단계에서 쌓인 수, 필요한 수). 최대면 nil */
    public func progress(_ species: GuestSpecies) -> (current: Int, needed: Int)? {
        let heart = hearts(species)
        guard heart < Self.maxHearts else { return nil }
        let floor = heart == 0 ? 0 : Self.thresholds[heart - 1]
        return (points(species) - floor, Self.thresholds[heart] - floor)
    }

    /** 열린 사연 수 = 하트 수 */
    public func storiesUnlocked(_ species: GuestSpecies) -> Int { hearts(species) }

    public func isMaxed(_ species: GuestSpecies) -> Bool { hearts(species) == Self.maxHearts }

    mutating func add(_ species: GuestSpecies, amount: Int = 1) {
        let current = points(species)
        points[species.rawValue] = current + min(max(amount, 0), Int.max - current)
    }
}

/** 납품으로 바뀐 호감도. 하트가 올랐으면 O6를 띄운다 */
public struct AffinityChange: Equatable, Sendable {
    public let species: GuestSpecies
    public let heartsBefore: Int
    public let heartsAfter: Int
    /** 이번 납품으로 입주했는지 */
    public let movedIn: Bool
    public var heartRaised: Bool { heartsAfter > heartsBefore }
}
