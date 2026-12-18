/** 기본 생성기 체인 7종과 별빛 렌즈 전용 체인 */
public enum ItemChain: String, CaseIterable, Codable, Sendable {
    case miner
    case hydrofarm
    case cometTank = "comet-tank"
    case sporeFarm = "spore-farm"
    case cargoDock = "cargo-dock"
    case plasma
    case relic
    case starlight

    /// The seven producer chains. Starlight is produced by fusion.
    public static let allCases: [Self] = [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock, .plasma, .relic]

    public static let catalogChains = allCases + [.starlight]

    /** 체인별 최고 단계. 카탈로그 이름 수가 기준이며, 한 번만 계산해 반복 배열 생성을 피한다. */
    public var maximumLevel: Int { Self.levelCounts[self] ?? 0 }

    /** 일반 생성기 계열 중 가장 높은 최고 단계 (기존 공개 API 호환) */
    public static let maxLevel = allCases.map { levelCounts[$0] ?? 0 }.max() ?? 0

    /// `itemNames`는 `maximumLevel`을 참조하지 않으므로 초기화 재귀가 없다.
    private static let levelCounts: [ItemChain: Int] =
        Dictionary(uniqueKeysWithValues: catalogChains.map { ($0, $0.itemNames.count) })

    /** 이 체인의 생성기가 처음 등장하는 챕터 */
    public var unlockChapter: Int {
        switch self {
        case .miner, .hydrofarm: 1
        case .cometTank: 2
        case .sporeFarm: 3
        case .cargoDock: 4
        case .plasma: 5
        case .relic: 6
        case .starlight: 7
        }
    }
}

/** 보드 위 아이템 (체인 + 단계 1~8) */
public struct Item: Hashable, Codable, Sendable {
    public let chain: ItemChain
    public let level: Int

    public static let lighthouseEmber = Self(chain: .starlight, level: 5)

    public init(chain: ItemChain, level: Int) {
        precondition((1...chain.maximumLevel).contains(level), "아이템 단계는 1~\(chain.maximumLevel)")
        self.chain = chain
        self.level = level
    }

    private enum CodingKeys: String, CodingKey { case chain, level }

    /// 저장 데이터는 `init` 전제 조건을 거치지 않으므로 범위를 직접 검증한다. 범위 밖이면 거부한다.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let chain = try values.decode(ItemChain.self, forKey: .chain)
        let level = try values.decode(Int.self, forKey: .level)
        guard (1...chain.maximumLevel).contains(level) else {
            throw DecodingError.dataCorruptedError(
                forKey: .level, in: values, debugDescription: "아이템 단계는 1~\(chain.maximumLevel)")
        }
        self.chain = chain
        self.level = level
    }

    public var isMaxLevel: Bool { level == chain.maximumLevel }

    /** 합치면 나오는 아이템. 최고 단계면 nil */
    public var merged: Item? {
        isMaxLevel ? nil : Item(chain: chain, level: level + 1)
    }
}

/** 기본 생성기. 같은 생성기 2개를 합치면 레벨업 */
public struct Generator: Hashable, Codable, Sendable {
    public static let maxLevel = 5

    public let chain: ItemChain
    public let level: Int

    public init(chain: ItemChain, level: Int = 1) {
        precondition((1...Generator.maxLevel).contains(level), "생성기 레벨은 1~\(Generator.maxLevel)")
        self.chain = chain
        self.level = level
    }

    private enum CodingKeys: String, CodingKey { case chain, level }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let chain = try values.decode(ItemChain.self, forKey: .chain)
        let level = try values.decode(Int.self, forKey: .level)
        guard (1...Generator.maxLevel).contains(level) else {
            throw DecodingError.dataCorruptedError(
                forKey: .level, in: values, debugDescription: "생성기 레벨은 1~\(Generator.maxLevel)")
        }
        self.chain = chain
        self.level = level
    }

    public var merged: Generator? {
        level >= Generator.maxLevel ? nil : Generator(chain: chain, level: level + 1)
    }
}
