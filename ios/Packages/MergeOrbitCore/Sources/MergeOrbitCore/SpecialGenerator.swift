import Foundation

public struct SpecialGenerator: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case crate, capsule, starlightLens }
    public let kind: Kind
    public let level: Int
    public private(set) var cooldownUntil: Date?
    private var used = 0

    public init(kind: Kind, level: Int) {
        precondition((1...3).contains(level))
        self.kind = kind
        self.level = level
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        kind = try values.decode(Kind.self, forKey: .kind)
        level = try values.decode(Int.self, forKey: .level)
        cooldownUntil = try values.decodeIfPresent(Date.self, forKey: .cooldownUntil)
        used = try values.decode(Int.self, forKey: .used)
        guard (1...3).contains(level) else {
            throw DecodingError.dataCorruptedError(
                forKey: .level, in: values, debugDescription: "Invalid special generator level"
            )
        }
        let maximumUsed = kind == .crate ? capacity - 1 : capacity
        guard (0...maximumUsed).contains(used) else {
            throw DecodingError.dataCorruptedError(
                forKey: .used, in: values, debugDescription: "Invalid special generator use count"
            )
        }
        // The board interface displays the time difference as an integer number of seconds.
        if let cooldownUntil, !(Date.distantPast...Date.distantFuture).contains(cooldownUntil) {
            throw DecodingError.dataCorruptedError(
                forKey: .cooldownUntil, in: values, debugDescription: "Invalid special generator cooldown date"
            )
        }
    }

    public var assetName: String {
        switch kind {
        case .crate: "supply-crate-lv\(level)"
        case .capsule: "bonus-capsule-" + ["s", "m", "l"][level - 1]
        case .starlightLens: "starlight-lens"
        }
    }

    public var name: String {
        switch kind {
        case .crate: "보급 상자"
        case .capsule: ["작은", "중간", "큰"][level - 1] + " 보너스 캡슐"
        case .starlightLens: "별빛 렌즈"
        }
    }

    var capacity: Int {
        switch kind {
        case .crate: 6 + level * 2
        case .capsule: [6, 10, 16][level - 1]
        case .starlightLens: 0
        }
    }

    /// 지금 추가 대기 없이 쓸 수 있는 횟수. 대기 중에는 0이다.
    public func remaining(at now: Date) -> Int {
        guard skipCost(at: now) == nil else { return 0 }
        switch kind {
        case .crate: return capacity - used
        case .capsule: return min(3 - used % 3, capacity - used)
        case .starlightLens: return 0
        }
    }

    public func skipCost(at now: Date) -> Int? {
        guard let until = activeCooldownEnd(at: now) else { return nil }
        return Int(min(15, max(5, ceil(until.timeIntervalSince(now) / 120))))
    }

    func activeCooldownEnd(at now: Date) -> Date? {
        guard kind != .starlightLens, let until = cooldownUntil, until > now else { return nil }
        return until
    }

    mutating func skip() { cooldownUntil = nil }

    var isEmpty: Bool { kind == .capsule && used == capacity }
    mutating func use(now: Date) {
        guard kind != .starlightLens else { return }
        cooldownUntil = nil
        used += 1
        if kind == .crate && used == capacity {
            used = 0
            cooldownUntil = now.addingTimeInterval(1200)
        } else if kind == .capsule && !isEmpty && used.isMultiple(of: 3) {
            cooldownUntil = now.addingTimeInterval(600)
        }
    }

    /// 상자 단계 상승. 이미 쓴 횟수와 진행 중인 대기를 그대로 이어 받는다.
    func upgraded(toLevel newLevel: Int) -> Self {
        var next = Self(kind: kind, level: newLevel)
        next.used = min(used, next.capacity - 1)
        next.cooldownUntil = cooldownUntil
        return next
    }

    func merged(with other: Self) -> Self? {
        guard kind == .capsule, other.kind == .capsule, level == other.level, level < 3 else { return nil }
        var upgraded = Self(kind: .capsule, level: level + 1)
        upgraded.cooldownUntil = [cooldownUntil, other.cooldownUntil].compactMap { $0 }.max()
        return upgraded
    }

    func drop<R: RandomNumberGenerator>(chains: Set<ItemChain>, orders: [SupplyOrder], using rng: inout R) -> Item {
        let requested = Set(orders.flatMap { $0.items.map(\.chain) })
        let pool = ItemChain.allCases.filter { chains.contains($0) }
        let weighted = pool + pool.filter { requested.contains($0) }
        let chain = weighted.randomElement(using: &rng) ?? .miner
        let roll = Int.random(in: 0..<100, using: &rng)
        return Item(chain: chain, level: level + (roll < 50 ? 1 : roll < 85 ? 2 : 3))
    }
}

public enum CapsuleReward: Equatable, Sendable {
    case credits(Int), energy(Int), darkMatter(Int)
}

public enum SpecialResult: Equatable, Sendable {
    case produced(Item, at: BoardPosition)
    case reward(CapsuleReward)
    case cooldown, boardFull, notSpecial
}
