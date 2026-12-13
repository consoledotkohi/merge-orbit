import Foundation

/** 상점 꾸미기 탭의 네 갈래 */
public enum CosmeticKind: String, CaseIterable, Codable, Sendable {
    case outfit, paint, board, decor

    /** 하나만 골라 쓰는 갈래. 마을 장식은 산 것을 모두 둔다 */
    public var isEquippable: Bool { self != .decor }
}

/** 꾸미기 상품 하나. 가격이 없으면 상점에서 살 수 없다 (기본 보유, 다음 시즌, 시즌 패스 보상) */
public struct CosmeticItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: CosmeticKind
    public let name: String
    public let price: StoragePrice?
    /** 처음부터 보유하고 착용 중인 기본 상품 */
    public let isStarter: Bool
    /** 판매가 시작되는 시즌 (다음 시즌 상품 표시용) */
    public let season: Int?
    /** 시즌 패스 무료 트랙에서만 받는 상품 */
    public let isSeasonReward: Bool

    init(_ id: String, _ kind: CosmeticKind, _ name: String, price: StoragePrice? = nil,
         starter: Bool = false, season: Int? = nil, seasonReward: Bool = false) {
        self.id = id
        self.kind = kind
        self.name = name
        self.price = price
        self.isStarter = starter
        self.season = season
        self.isSeasonReward = seasonReward
    }
}

extension StoragePrice {
    public static func credits(_ amount: Int) -> StoragePrice { StoragePrice(currency: .credits, amount: amount) }
    public static func darkMatter(_ amount: Int) -> StoragePrice { StoragePrice(currency: .darkMatter, amount: amount) }
}

/** 꾸미기 상품 목록. 가격은 상점 화면에 있던 값을 옮겼다 */
public enum CosmeticCatalog {
    public static let all: [CosmeticItem] = [
        CosmeticItem("outfit-basic", .outfit, "기본 정비복", starter: true),
        CosmeticItem("outfit-picnic", .outfit, "별빛 소풍", price: .darkMatter(300)),
        CosmeticItem("outfit-winter", .outfit, "겨울 축제", season: 2),
        CosmeticItem("outfit-blossom", .outfit, "꽃포자 축제", season: 3),
        CosmeticItem("paint-basic", .paint, "기본 민트", starter: true),
        CosmeticItem("paint-picnic", .paint, "별빛 소풍", price: .darkMatter(150)),
        CosmeticItem("paint-winter", .paint, "겨울 축제", season: 2),
        CosmeticItem("paint-blossom", .paint, "꽃포자 축제", season: 3),
        CosmeticItem("board-basic", .board, "기본", starter: true),
        CosmeticItem("board-ice", .board, "얼음", price: .darkMatter(150)),
        CosmeticItem("board-mushroom", .board, "버섯 숲", price: .darkMatter(150)),
        CosmeticItem("decor-lantern", .decor, "별 등불", price: .credits(1_500)),
        CosmeticItem("decor-pot", .decor, "꽃 화분", price: .credits(500)),
        CosmeticItem("decor-flag", .decor, "별 깃발", price: .darkMatter(30)),
        CosmeticItem("decor-picnic", .decor, "별빛 소풍 피크닉 매트", season: 1, seasonReward: true)
    ]

    public static func item(_ id: String) -> CosmeticItem? { all.first { $0.id == id } }

    static func starter(_ kind: CosmeticKind) -> CosmeticItem? { all.first { $0.kind == kind && $0.isStarter } }
}

/** 보유한 꾸미기와 갈래별 착용 중인 상품. 이전 저장에는 없고, 없으면 기본 상품만 보유한다 */
public struct Wardrobe: Codable, Equatable, Sendable {
    private var owned: Set<String> = []
    private var equipped: [String: String] = [:]

    public init() {}

    public func owns(_ id: String) -> Bool {
        owned.contains(id) || CosmeticCatalog.item(id)?.isStarter == true
    }

    public var ownedItems: [CosmeticItem] { CosmeticCatalog.all.filter { owns($0.id) } }

    /** 착용 중인 상품. 고른 적 없으면 기본 상품 */
    public func equipped(_ kind: CosmeticKind) -> CosmeticItem? {
        if let id = equipped[kind.rawValue], let item = CosmeticCatalog.item(id), owns(id) { return item }
        return kind.isEquippable ? CosmeticCatalog.starter(kind) : nil
    }

    public func isEquipped(_ id: String) -> Bool {
        guard let item = CosmeticCatalog.item(id) else { return false }
        return equipped(item.kind)?.id == id
    }

    mutating func add(_ id: String) {
        guard CosmeticCatalog.item(id) != nil else { return }
        owned.insert(id)
    }

    mutating func equip(_ id: String) -> Bool {
        guard let item = CosmeticCatalog.item(id), item.kind.isEquippable, owns(id) else { return false }
        equipped[item.kind.rawValue] = id
        return true
    }
}

public enum CosmeticPurchaseResult: Equatable, Sendable {
    case purchased
    case alreadyOwned
    case notForSale
    case notEnough
    /** 확인창에서 본 가격과 다르다 */
    case priceChanged
}
