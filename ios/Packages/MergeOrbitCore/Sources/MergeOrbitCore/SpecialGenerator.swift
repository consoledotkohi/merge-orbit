import Foundation

public struct SpecialGenerator: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case crate, capsule, starlightLens }
    public let kind: Kind
    public let level: Int
    private var used = 0

    public init(kind: Kind, level: Int) {
        precondition((1...3).contains(level))
        self.kind = kind
        self.level = level
    }

    private enum CodingKeys: String, CodingKey { case kind, level, used }
    private enum LegacyKey: String, CodingKey { case cooldownUntil }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        kind = try values.decode(Kind.self, forKey: .kind)
        level = try values.decode(Int.self, forKey: .level)
        let legacy = try decoder.container(keyedBy: LegacyKey.self)
        let cooldownUntil = try legacy.decodeIfPresent(Date.self, forKey: .cooldownUntil)
        used = try values.decode(Int.self, forKey: .used)
        guard (1...3).contains(level) else {
            throw DecodingError.dataCorruptedError(
                forKey: .level, in: values, debugDescription: "Invalid special generator level"
            )
        }
        guard (0...capacity).contains(used) else {
            throw DecodingError.dataCorruptedError(
                forKey: .used, in: values, debugDescription: "Invalid special generator use count"
            )
        }
        // Validate the legacy field before discarding it.
        if let cooldownUntil, !(Date.distantPast...Date.distantFuture).contains(cooldownUntil) {
            throw DecodingError.dataCorruptedError(
                forKey: .cooldownUntil, in: legacy, debugDescription: "Invalid special generator cooldown date"
            )
        }
        // 이전 상자는 마지막 지급 후 사용 횟수를 초기화하고 재충전 시각을 저장했다.
        if kind == .crate && cooldownUntil != nil {
            used = capacity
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

    /// 중간 대기 이후에 받을 보상까지 포함한 잔량. 렌즈는 소모 횟수가 없다.
    public var totalRemaining: Int { capacity - used }

    var isEmpty: Bool { kind != .starlightLens && totalRemaining == 0 }

    mutating func use() {
        guard totalRemaining > 0 else { return }
        used += 1
    }

    /// 상자 단계 상승. 이미 쓴 횟수를 이어 받는다.
    func upgraded(toLevel newLevel: Int) -> Self {
        var next = Self(kind: kind, level: newLevel)
        next.used = min(used, next.capacity - 1)
        return next
    }

    func merged(with other: Self) -> Self? {
        guard kind == .capsule, other.kind == .capsule, level == other.level, level < 3 else { return nil }
        return Self(kind: .capsule, level: level + 1)
    }

    private static let crateDropThresholds = [50, 85]
    private static let crateFallbackChain = ItemChain.miner

    private static func crateChains(installed chains: Set<ItemChain>) -> [ItemChain] {
        ItemChain.allCases.filter { chains.contains($0) }
    }

    /// Whether this supply crate can drop the exact legacy item, regardless of cooldown.
    public func canDrop(_ item: Item, chains: Set<ItemChain>) -> Bool {
        let maximumOffset = Self.crateDropThresholds.count + 1
        guard kind == .crate, (1...maximumOffset).contains(item.level - level) else { return false }
        let pool = Self.crateChains(installed: chains)
        return pool.isEmpty ? item.chain == Self.crateFallbackChain : pool.contains(item.chain)
    }

    func drop<R: RandomNumberGenerator>(chains: Set<ItemChain>, orders: [SupplyOrder], using rng: inout R) -> Item {
        let requested = Set(orders.flatMap { $0.items.map(\.chain) })
        let pool = Self.crateChains(installed: chains)
        let weighted = pool + pool.filter { requested.contains($0) }
        let chain = weighted.randomElement(using: &rng) ?? Self.crateFallbackChain
        let roll = Int.random(in: 0..<100, using: &rng)
        let thresholds = Self.crateDropThresholds
        let offset = (thresholds.firstIndex { roll < $0 } ?? thresholds.count) + 1
        return Item(chain: chain, level: level + offset)
    }
}

public enum CapsuleReward: Equatable, Sendable {
    case credits(Int), energy(Int), darkMatter(Int)
}

public enum SpecialResult: Equatable, Sendable {
    public struct Placement: Equatable, Sendable {
        public let item: Item
        public let position: BoardPosition
    }

    case crate(placed: [Placement], queued: Int)
    case capsule([CapsuleReward])
    case notSpecial
}
