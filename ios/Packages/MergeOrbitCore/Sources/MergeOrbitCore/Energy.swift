import Foundation

/** 에너지: 자연 회복은 100까지 90초마다 +1, 총 보유량은 999까지 */
public struct Energy: Hashable, Codable, Sendable {
    /** 자연 회복 상한. 이 이상이면 회복 시간을 쌓지 않는다 */
    public static let maximum = 100
    /** 총 보유 상한. 충전과 자동 지급 모두 이 값을 넘지 않는다 */
    public static let capacity = 999
    public static let regenInterval: TimeInterval = 90

    public private(set) var current: Int
    /** 마지막으로 회복 계산을 맞춘 시각. 100 이상이면 의미 없음 */
    public private(set) var lastRegenAt: Date

    public init(current: Int = Energy.maximum, now: Date) {
        self.current = min(max(current, 0), Energy.capacity)
        self.lastRegenAt = now
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let saved = try values.decode(Int.self, forKey: .current)
        current = min(max(saved, 0), Energy.capacity)
        lastRegenAt = try values.decode(Date.self, forKey: .lastRegenAt)
    }

    /** 자연 회복 상한(100) 이상 */
    public var isFull: Bool { current >= Energy.maximum }
    /** 총 보유 상한(999) */
    public var isAtCapacity: Bool { current >= Energy.capacity }

    /** now까지 지난 시간만큼 회복. 100 이상이면 회복 시간을 쌓지 않는다 */
    public mutating func regenerate(now: Date) {
        guard !isFull else {
            lastRegenAt = now
            return
        }
        let elapsed = now.timeIntervalSince(lastRegenAt)
        // 시계를 뒤로 돌린 경우 기준 시각만 맞추고 회복하지 않는다
        guard elapsed >= 0 else {
            lastRegenAt = now
            return
        }
        guard elapsed >= Energy.regenInterval else { return }
        let ticks = Int(elapsed / Energy.regenInterval)
        current = min(current + ticks, Energy.maximum)
        lastRegenAt = isFull ? now : lastRegenAt.addingTimeInterval(TimeInterval(ticks) * Energy.regenInterval)
    }

    /** 회복을 반영한 결과만 미리 본다 */
    public func regenerated(now: Date) -> Energy {
        var copy = self
        copy.regenerate(now: now)
        return copy
    }

    /** 다음 1 회복까지 남은 시간. 100 이상이면 nil */
    public func timeUntilNext(now: Date) -> TimeInterval? {
        guard !isFull else { return nil }
        return min(Energy.regenInterval, max(0, Energy.regenInterval - now.timeIntervalSince(lastRegenAt)))
    }

    /** 100에 닿을 때까지 남은 시간. 100 이상이면 0 */
    public func timeUntilFull(now: Date) -> TimeInterval {
        guard let next = timeUntilNext(now: now) else { return 0 }
        return next + TimeInterval(Energy.maximum - current - 1) * Energy.regenInterval
    }

    /** 에너지 사용. 모자라면 false 하고 그대로 */
    public mutating func spend(_ amount: Int, now: Date) -> Bool {
        regenerate(now: now)
        guard amount >= 0, current >= amount else { return false }
        // 100 이상에서 쓰기 시작하면 100 아래로 내려간 순간부터 회복을 센다
        if isFull { lastRegenAt = now }
        current -= amount
        return true
    }

    /** 자동 지급(캡슐 등). 999까지 쌓고 초과분은 버린다. 실제로 늘어난 양을 돌려준다 */
    @discardableResult
    public mutating func add(_ amount: Int, now: Date) -> Int {
        regenerate(now: now)
        let before = current
        current = min(current + max(amount, 0), Energy.capacity)
        if isFull { lastRegenAt = now }
        return current - before
    }

    /** 충전 수단 지급. 999를 넘으면 지급하지 않고 false */
    mutating func grantExactly(_ amount: Int, now: Date) -> Bool {
        regenerate(now: now)
        guard amount > 0, current + amount <= Energy.capacity else { return false }
        current += amount
        if isFull { lastRegenAt = now }
        return true
    }

    /** 레벨업: 100 미만이면 100으로 채우고, 100 이상이면 현재량을 유지한다 */
    public mutating func refill(now: Date) {
        regenerate(now: now)
        current = max(current, Energy.maximum)
        lastRegenAt = now
    }
}

/** 기본 생성기 에너지 배수 */
public enum EnergyMultiplier: Int, CaseIterable, Codable, Sendable {
    case x1 = 1
    case x2 = 2
    case x4 = 4
    case x8 = 8

    public var energyCost: Int { rawValue }

    /** 기본으로 나오는 아이템 단계 */
    public var baseLevel: Int {
        switch self {
        case .x1: 1
        case .x2: 2
        case .x4: 3
        case .x8: 4
        }
    }

    /** 한 단계 위 아이템이 나올 확률 */
    public var bonusChance: Double { bonusChance(generatorLevel: 1) }

    func bonusChance(generatorLevel: Int) -> Double {
        let bonusSteps = generatorLevel + (self == .x1 ? 1 : 0)
        return Double(bonusSteps) / 20
    }

    var requiredBuildingID: Int? {
        switch self {
        case .x1: nil
        case .x2: Building.boilerRoom
        case .x4: Building.turbine
        case .x8: Building.resonanceTower
        }
    }

    static func unlocked(in projects: Construction) -> [EnergyMultiplier] {
        allCases.filter { $0.requiredBuildingID.map(projects.completed) ?? true }
    }

    /** 해금 건물이 있는 챕터. 진행 상태를 조회할 때는 MergeGame.availableMultipliers를 사용한다. */
    public var unlockChapter: Int { requiredBuildingID.map { $0 / 10 } ?? 1 }

    /** 이전 호출 호환용 챕터별 배수 목록 */
    public static func unlocked(chapter: Int) -> [EnergyMultiplier] {
        allCases.filter { $0.unlockChapter <= chapter }
    }

    /** 이전 호출 호환용 챕터별 순환 */
    public func next(chapter: Int) -> EnergyMultiplier {
        next(in: Self.unlocked(chapter: chapter))
    }

    func next(in available: [EnergyMultiplier]) -> EnergyMultiplier {
        guard let index = available.firstIndex(of: self) else { return .x1 }
        return available[(index + 1) % available.count]
    }
}
