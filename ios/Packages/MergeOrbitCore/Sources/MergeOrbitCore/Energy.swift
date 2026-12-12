import Foundation

/** 에너지: 최대 100, 90초마다 +1 */
public struct Energy: Hashable, Codable, Sendable {
    public static let maximum = 100
    public static let regenInterval: TimeInterval = 90

    public private(set) var current: Int
    /** 마지막으로 회복 계산을 맞춘 시각. 가득 차 있으면 의미 없음 */
    public private(set) var lastRegenAt: Date

    public init(current: Int = Energy.maximum, now: Date) {
        self.current = min(max(current, 0), Energy.maximum)
        self.lastRegenAt = now
    }

    public var isFull: Bool { current >= Energy.maximum }

    /** now까지 지난 시간만큼 회복 */
    public mutating func regenerate(now: Date) {
        guard !isFull else {
            lastRegenAt = now
            return
        }
        let elapsed = now.timeIntervalSince(lastRegenAt)
        guard elapsed >= Energy.regenInterval else { return }
        let ticks = Int(elapsed / Energy.regenInterval)
        current = min(current + ticks, Energy.maximum)
        lastRegenAt = isFull ? now : lastRegenAt.addingTimeInterval(TimeInterval(ticks) * Energy.regenInterval)
    }

    /** 다음 1 회복까지 남은 시간. 가득이면 nil */
    public func timeUntilNext(now: Date) -> TimeInterval? {
        guard !isFull else { return nil }
        return max(0, Energy.regenInterval - now.timeIntervalSince(lastRegenAt))
    }

    /** 가득 찰 때까지 남은 시간. 가득이면 0 */
    public func timeUntilFull(now: Date) -> TimeInterval {
        guard let next = timeUntilNext(now: now) else { return 0 }
        return next + TimeInterval(Energy.maximum - current - 1) * Energy.regenInterval
    }

    /** 에너지 사용. 모자라면 false 하고 그대로 */
    public mutating func spend(_ amount: Int, now: Date) -> Bool {
        regenerate(now: now)
        guard current >= amount else { return false }
        if isFull { lastRegenAt = now }
        current -= amount
        return true
    }

    /** 레벨업, 보상 등으로 채움 (최대치까지) */
    public mutating func add(_ amount: Int, now: Date) {
        regenerate(now: now)
        current = min(current + amount, Energy.maximum)
        if isFull { lastRegenAt = now }
    }

    public mutating func refill(now: Date) {
        current = Energy.maximum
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
    public var bonusChance: Double { self == .x1 ? 0.10 : 0.05 }

    public var unlockChapter: Int {
        switch self {
        case .x1: 1
        case .x2: 2
        case .x4: 4
        case .x8: 6
        }
    }

    public static func unlocked(chapter: Int) -> [EnergyMultiplier] {
        allCases.filter { $0.unlockChapter <= chapter }
    }

    /** 해금된 배수끼리 순환 */
    public func next(chapter: Int) -> EnergyMultiplier {
        let available = Self.unlocked(chapter: chapter)
        guard let index = available.firstIndex(of: self) else { return .x1 }
        return available[(index + 1) % available.count]
    }
}
