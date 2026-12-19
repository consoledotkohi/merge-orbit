import Foundation

/** 시즌 패스 무료 트랙 보상 하나 */
public enum SeasonReward: Equatable, Sendable {
    case credits(Int)
    case energy(Int)
    /** 보너스 캡슐 1~3단계 (작은, 중간, 큰) */
    case capsule(level: Int)
    case darkMatter(Int)
    case cosmetic(id: String)
}

/** 시즌 하나: 4주, 30단계 */
public struct SeasonInfo: Equatable, Sendable {
    public let number: Int
    public let title: String
    /** 무료 트랙 마지막 단계의 꾸미기. 다음 시즌 상품은 기획 확정 후 채운다 */
    public let cosmetic: String?

    public static let length: TimeInterval = 28 * 24 * 3600
    public static let tiers = 30
    public static let pointsPerTier = 350
    public static var maxPoints: Int { tiers * pointsPerTier }

    /** 확정된 출시 개시 시각부터 이 시즌이 시작하기까지 */
    public var startOffset: TimeInterval { TimeInterval(number - 1) * Self.length }

    /// 출시 후 첫 3개 시즌 (기획서 "시즌").
    public static let schedule: [SeasonInfo] = [
        SeasonInfo(number: 1, title: "별빛 소풍", cosmetic: "decor-picnic"),
        SeasonInfo(number: 2, title: "프로스티아 겨울 축제", cosmetic: nil),
        SeasonInfo(number: 3, title: "버던 꽃포자 축제", cosmetic: nil)
    ]

    public static func number(_ number: Int) -> SeasonInfo? { schedule.first { $0.number == number } }

    /// 무료 트랙 30단계. 크레딧, 에너지, 캡슐, 다이아(합계 150)를 고르게 섞고 30단계에 꾸미기 1.
    public var freeTrack: [SeasonReward] {
        var track = Self.freeTemplate
        track[Self.tiers - 1] = cosmetic.map { .cosmetic(id: $0) } ?? .credits(1_500)
        return track
    }

    static let freeTemplate: [SeasonReward] = [
        .credits(200), .energy(30), .capsule(level: 1), .credits(300), .darkMatter(15),
        .energy(40), .credits(400), .capsule(level: 1), .energy(50), .darkMatter(20),
        .credits(500), .capsule(level: 2), .energy(50), .credits(600), .darkMatter(25),
        .energy(60), .credits(700), .capsule(level: 2), .energy(60), .darkMatter(25),
        .credits(800), .capsule(level: 2), .energy(80), .credits(900), .darkMatter(30),
        .energy(80), .credits(1_000), .capsule(level: 3), .darkMatter(35), .credits(1_500)
    ]
}

/** 시즌 패스 진행: 주문 아이템 가치 합만큼 포인트, 350포인트마다 한 단계 */
public struct SeasonPass: Codable, Equatable, Sendable {
    public private(set) var season: Int
    /** 이 시즌의 시작 시각. 기존 저장의 시즌 1은 첫 실행 시각을 사용한다. */
    public private(set) var startedAt: Date
    public private(set) var points: Int
    private var claimed: [Int]

    init(season: Int = 1, startedAt: Date) {
        self.season = season
        self.startedAt = startedAt
        self.points = 0
        self.claimed = []
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        season = try values.decode(Int.self, forKey: .season)
        startedAt = try values.decode(Date.self, forKey: .startedAt)
        points = try values.decode(Int.self, forKey: .points)
        claimed = try values.decode([Int].self, forKey: .claimed)
        guard SeasonInfo.number(season) != nil else {
            throw DecodingError.dataCorruptedError(
                forKey: .season, in: values, debugDescription: "Invalid season number"
            )
        }
        guard (Date.distantPast...Date.distantFuture).contains(startedAt) else {
            throw DecodingError.dataCorruptedError(
                forKey: .startedAt, in: values, debugDescription: "Invalid season start date"
            )
        }
        guard (0...SeasonInfo.maxPoints).contains(points) else {
            throw DecodingError.dataCorruptedError(
                forKey: .points, in: values, debugDescription: "Invalid season points"
            )
        }
        guard claimed.count <= tier, Set(claimed).count == claimed.count,
              claimed.allSatisfy({ $0 >= 1 && $0 <= tier }) else {
            throw DecodingError.dataCorruptedError(
                forKey: .claimed, in: values, debugDescription: "Invalid claimed season tiers"
            )
        }
    }

    public var info: SeasonInfo { SeasonInfo.number(season) ?? SeasonInfo.schedule[0] }
    public var endsAt: Date { startedAt.addingTimeInterval(SeasonInfo.length) }
    public func isActive(at now: Date) -> Bool { now >= startedAt && now < endsAt }
    public func remaining(at now: Date) -> TimeInterval { max(0, endsAt.timeIntervalSince(now)) }

    /** 도달한 단계 (0~30) */
    public var tier: Int { min(SeasonInfo.tiers, points / SeasonInfo.pointsPerTier) }
    /** 다음 단계까지 (쌓인 포인트, 필요한 포인트). 30단계면 nil */
    public var progress: (current: Int, needed: Int)? {
        tier < SeasonInfo.tiers ? (points % SeasonInfo.pointsPerTier, SeasonInfo.pointsPerTier) : nil
    }

    public func isClaimed(_ tier: Int) -> Bool { claimed.contains(tier) }
    public func canClaim(_ tier: Int) -> Bool { tier >= 1 && tier <= self.tier && !isClaimed(tier) }
    public var claimableTiers: [Int] { self.tier > 0 ? (1...self.tier).filter { !isClaimed($0) } : [] }

    /** 시즌 중에만 쌓인다. 실제로 늘어난 포인트를 돌려준다 */
    @discardableResult
    mutating func earn(_ amount: Int, at now: Date) -> Int {
        guard isActive(at: now), amount > 0 else { return 0 }
        let before = points
        points += min(amount, SeasonInfo.maxPoints - points)
        return points - before
    }

    mutating func markClaimed(_ tier: Int) {
        claimed.append(tier)
    }

    func startingAt(_ date: Date) -> SeasonPass {
        var pass = self
        pass.startedAt = date
        return pass
    }
}

/// 확정된 출시 개시 시각과 기존 패스만으로 전환과 다음 개시를 계산한다.
struct SeasonSchedule {
    private let windows: [SeasonPass]

    init(confirmedSeasonStartsAt: Date?) {
        if let launch = confirmedSeasonStartsAt,
           launch >= .distantPast,
           launch + SeasonInfo.length * Double(SeasonInfo.schedule.count) <= .distantFuture {
            windows = SeasonInfo.schedule.map {
                SeasonPass(season: $0.number, startedAt: launch + $0.startOffset)
            }
        } else {
            windows = []
        }
    }

    func activePass(current: SeasonPass?, now: Date) -> SeasonPass? {
        if let current, current.isActive(at: now) { return current }
        guard let window = windows.first(where: { $0.isActive(at: now) }) else { return nil }
        guard let current else { return window }
        guard window.season >= current.season else { return nil }
        if window.season == current.season { return current.startingAt(window.startedAt) }
        return window
    }

    func nextStart(current: SeasonPass?, now: Date) -> Date? {
        let current = activePass(current: current, now: now) ?? current
        for window in windows where window.season > (current?.season ?? 0) {
            var start = window.startedAt
            if let current, current.isActive(at: start) { start = current.endsAt }
            guard start > now, activePass(current: current, now: start)?.season == window.season else {
                continue
            }
            return start
        }
        return nil
    }
}

public enum SeasonClaimResult: Equatable, Sendable {
    case claimed(SeasonReward)
    case notReached
    case alreadyClaimed
}
