import Foundation

public struct OrderReward: Equatable, Sendable {
    public let credits: Int
    public let experience: Int
    public let darkMatter: Int
}

public struct SupplyOrder: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    // 이전 저장 파일은 첫 아이템만 가진다. 나머지 항목은 수량만큼 반복한다.
    private let legacyItem: Item?
    private let productionItem: KitchenBoardItem?
    // 기존 호출자의 체인 조회용. 실제 납품 요구는 items와 requiredCells로만 판정한다.
    public var item: Item {
        legacyItem ?? Item(chain: productionChain,
                           level: min(productionItem?.production?.level ?? 1, productionChain.maximumLevel))
    }
    private var additionalItems: [Item]?
    public private(set) var processedItem: ProcessedItem?
    /// 일반 주문에 함께 요구하는 주방 조합 결과 ID. 이전 저장에는 없다.
    /// 기존 `processedItem`·추가 품목·특수 주문과 함께 쓸 수 없다.
    public private(set) var kitchenOutputID: String?
    fileprivate var processingStarted: Bool?
    public let isDaily: Bool
    public let freeReplacementAt: Date
    public let expressUntil: Date?
    private let preferencesUnlocked: Bool?
    /** 체인과 무관하게 찾아온 손님 (챕터 7의 올드 루멘, 노바). 이전 저장에는 없다 */
    private var visitor: GuestSpecies?
    private var finale: Bool?
    fileprivate var keepsLegacyDailyRequest: Bool?
    private(set) var libraryStory: Bool?
    fileprivate var workshopPair: Bool?
    public var isFinale: Bool { finale == true }

    init(id: Int, item: Item, additionalItems: [Item] = [], isDaily: Bool,
         freeReplacementAt: Date, expressUntil: Date? = nil, preferencesUnlocked: Bool = false,
         visitor: GuestSpecies? = nil, isFinale: Bool = false, processedItem: ProcessedItem? = nil,
         kitchenOutputID: String? = nil, libraryStory: Bool = false) {
        self.processedItem = processedItem
        self.kitchenOutputID = kitchenOutputID
        self.finale = isFinale ? true : nil
        self.libraryStory = libraryStory ? true : nil
        self.visitor = visitor
        self.id = id
        legacyItem = item
        productionItem = nil
        self.additionalItems = additionalItems
        self.isDaily = isDaily
        self.freeReplacementAt = freeReplacementAt
        self.expressUntil = expressUntil
        self.preferencesUnlocked = preferencesUnlocked ? true : nil
        limitRequirements()
    }

    private enum CodingKeys: String, CodingKey {
        case id, legacyItem = "item", productionItem, additionalItems, processedItem, kitchenOutputID
        case processingStarted, isDaily, freeReplacementAt, expressUntil, preferencesUnlocked
        case visitor, finale, keepsLegacyDailyRequest, libraryStory, workshopPair
    }

    fileprivate init(id: Int, productionItem: KitchenBoardItem, isDaily: Bool, freeReplacementAt: Date,
                     expressUntil: Date?, preferencesUnlocked: Bool, visitor: GuestSpecies?) {
        self.id = id
        legacyItem = nil
        self.productionItem = productionItem
        self.isDaily = isDaily
        self.freeReplacementAt = freeReplacementAt
        self.expressUntil = expressUntil
        self.preferencesUnlocked = preferencesUnlocked ? true : nil
        self.visitor = visitor
    }

    fileprivate static func acceptsProduction(_ item: KitchenBoardItem) -> Bool {
        switch item.production?.line {
        case .iceCream, .dumpling, .dough, .noodle: true
        case .fruit: item.id == "fruit-1" || item.id == "fruit-2"
        default: false
        }
    }

    /// 별가루 제분소 생산품(반죽·생면). 신규 발급은 정원 완공 뒤에만 허용하고, 저장된 주문은 복원한다.
    fileprivate static func isMillProduction(_ item: KitchenBoardItem) -> Bool {
        item.production?.line == .dough || item.production?.line == .noodle
    }

    /// 신규 발급 전용. 앞당겨 열린 2장 포자·만두와 3장 화물 주문만 그 장에 이미 등장한 손님이 기존 순번(짝수·홀수)으로 대신 찾아온다.
    /// 다른 계열과 기존 저장 주문, 음료 주문, 이미 방문자인 주문은 바꾸지 않는다.
    fileprivate func withEarlyVisitor(chapter: Int) -> Self {
        let early: Set<GuestSpecies>
        switch chapter {
        case 2: early = [.murimuri, .kkumul]
        case 3: early = [.octo, .lumiwhale]
        default: return self
        }
        guard visitor == nil, kitchenOutputID == nil, early.contains(guest) else { return self }
        let present = GuestSpecies.allCases.filter { $0.chapter == chapter }
        guard present.count == 2 else { return self }
        var order = self
        order.visitor = present[id.isMultiple(of: 2) ? 0 : 1]
        return order
    }

    /// 호환용 `item`과 손님 배정에만 쓰는 대체 체인. 실제 품목은 `productionItem`이다.
    /// 반죽·생면은 3장 이후에도 `.sporeFarm`으로 보아 기존 짝수·홀수 순으로 무리무리·꾸물 상단이 맡는다.
    private var productionChain: ItemChain {
        switch productionItem?.production?.line {
        case .fruit: .hydrofarm
        case .dumpling, .dough, .noodle: .sporeFarm
        default: .cometTank
        }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        legacyItem = try values.decodeIfPresent(Item.self, forKey: .legacyItem)
        productionItem = try values.decodeIfPresent(KitchenBoardItem.self, forKey: .productionItem)
        additionalItems = try values.decodeIfPresent([Item].self, forKey: .additionalItems)
        processedItem = try values.decodeIfPresent(ProcessedItem.self, forKey: .processedItem)
        kitchenOutputID = try values.decodeIfPresent(String.self, forKey: .kitchenOutputID)
        processingStarted = try values.decodeIfPresent(Bool.self, forKey: .processingStarted)
        isDaily = try values.decode(Bool.self, forKey: .isDaily)
        freeReplacementAt = try values.decode(Date.self, forKey: .freeReplacementAt)
        expressUntil = try values.decodeIfPresent(Date.self, forKey: .expressUntil)
        preferencesUnlocked = try values.decodeIfPresent(Bool.self, forKey: .preferencesUnlocked)
        visitor = try values.decodeIfPresent(GuestSpecies.self, forKey: .visitor)
        finale = try values.decodeIfPresent(Bool.self, forKey: .finale)
        keepsLegacyDailyRequest = try values.decodeIfPresent(Bool.self, forKey: .keepsLegacyDailyRequest)
        libraryStory = try values.decodeIfPresent(Bool.self, forKey: .libraryStory)
        workshopPair = try values.decodeIfPresent(Bool.self, forKey: .workshopPair)
        if let productionItem {
            guard Self.acceptsProduction(productionItem), legacyItem == nil, processedItem == nil,
                  kitchenOutputID == nil, (additionalItems?.isEmpty ?? true), !isFinale else {
                throw DecodingError.dataCorruptedError(
                    forKey: .productionItem, in: values, debugDescription: "주문의 생산품 요구가 올바르지 않음")
            }
        } else if legacyItem == nil {
            throw DecodingError.keyNotFound(CodingKeys.legacyItem, .init(
                codingPath: values.codingPath, debugDescription: "주문에 기본 요구가 없음"))
        }
        if kitchenOutputID != nil {
            let valid = Self.acceptsKitchenOutput(kitchenOutputID ?? "")
                && processedItem == nil && (additionalItems?.isEmpty ?? true)
                && !isFinale && visitor == nil && !isDaily && expressUntil == nil
            guard valid else {
                throw DecodingError.dataCorruptedError(
                    forKey: .kitchenOutputID, in: values, debugDescription: "주문의 주방 조합 요구가 올바르지 않음")
            }
        }
        if !isFinale, processedItem == nil, (additionalItems?.count ?? 0) >= 3 {
            keepsLegacyDailyRequest = true
        }
        limitRequirements()
    }

    private static func acceptsKitchenOutput(_ id: String) -> Bool {
        id != RecipePlanner.mixerSoupID && KitchenInputs.requiredCells(for: id) != nil
    }

    private mutating func limitRequirements() {
        // 음료 요구는 일반 주문에서 단독 요구로만 유지한다. 맞지 않으면 버린다.
        if kitchenOutputID != nil, isFinale || visitor != nil || processedItem != nil || isDaily || expressUntil != nil
            || !(additionalItems?.isEmpty ?? true)
            || !Self.acceptsKitchenOutput(kitchenOutputID ?? "") {
            kitchenOutputID = nil
        }
        if isFinale {
            processedItem = nil
            additionalItems = item == .lighthouseEmber ? nil : [.lighthouseEmber]
        } else if processedItem != nil {
            additionalItems = nil
        } else {
            additionalItems = additionalItems?.first.map { [$0] }
        }
    }

    func withDailyStatus(_ isDaily: Bool) -> Self {
        if kitchenOutputID != nil { return self } // 음료 주문은 일일 주문이 될 수 없다.
        if let productionItem {
            return Self(id: id, productionItem: productionItem, isDaily: isDaily,
                        freeReplacementAt: freeReplacementAt, expressUntil: expressUntil,
                        preferencesUnlocked: preferencesUnlocked == true, visitor: visitor)
        }
        var updated = Self(id: id, item: item, additionalItems: additionalItems ?? [], isDaily: isDaily,
                           freeReplacementAt: freeReplacementAt, expressUntil: expressUntil,
                           preferencesUnlocked: preferencesUnlocked == true, visitor: visitor, isFinale: isFinale,
                           processedItem: processedItem, kitchenOutputID: kitchenOutputID)
        updated.processingStarted = processingStarted
        updated.keepsLegacyDailyRequest = keepsLegacyDailyRequest
        return updated
    }

    public var items: [Item] { legacyItem.map { [$0] + (additionalItems ?? []) } ?? [] }
    public var requiredCells: [Cell] {
        if let productionItem { return [.kitchen(productionItem)] }
        return items.map(Cell.item) + (processedItem.map { [.processed($0)] } ?? []) + (kitchenCell.map { [$0] } ?? [])
    }

    /// 요구하는 주방 조합 결과가 놓이는 보드 칸. 요구가 없으면 nil.
    public var kitchenCell: Cell? { kitchenOutputID.flatMap { Cell(ingredientID: $0) } }

    public var processingMachine: ProcessingMachine? {
        processedItem?.machine ?? kitchenOutputID.flatMap { ProcessingMachine.kitchenMachine(for: $0) }
    }

    public var isMixed: Bool { processedItem != nil || kitchenOutputID != nil || additionalItems?.contains { $0.chain != item.chain } == true }

    /// 요구 순서대로 각 칸을 한 번씩만 배정한다. 창고 물건은 납품하지 않는다.
    public func positions(on board: Board) -> [BoardPosition]? {
        var selected: [BoardPosition] = []
        for requirement in requiredCells {
            guard let position = BoardLayout.allPositions.first(where: {
                board[$0] == requirement && !selected.contains($0)
            }) else { return nil }
            selected.append(position)
        }
        return selected
    }

    public func isReady(on board: Board) -> Bool { positions(on: board) != nil }

    static func canFill(_ items: [Item], on board: Board) -> Bool {
        items.allSatisfy { item in board.count(of: item) >= items.filter { $0 == item }.count }
    }
    public func isExpress(at now: Date) -> Bool { expressUntil.map { now < $0 } ?? false }

    /** 주문을 낸 손님 종족. 호감도는 이 종족에 쌓인다 */
    public var guest: GuestSpecies {
        if let visitor { return visitor }
        switch item.chain {
        case .miner: return .tinkerbot
        case .hydrofarm: return .porong
        case .cometTank: return id.isMultiple(of: 2) ? .pengla : .fros
        case .sporeFarm: return id.isMultiple(of: 2) ? .murimuri : .kkumul
        case .cargoDock: return id.isMultiple(of: 2) ? .octo : .lumiwhale
        case .plasma: return id.isMultiple(of: 2) ? .sparky : .lepto
        case .relic: return id.isMultiple(of: 2) ? .echoling : .owlprof
        case .starlight: return .nova
        }
    }
    public var guestID: String { guest.rawValue }
    public var guestName: String { guest.name }
    public var hasPreferenceBonus: Bool {
        guard preferencesUnlocked == true else { return false }
        // 제분소 재고 주문은 대체 체인이 선호 목록에 겹쳐도 선호 보너스를 받지 않는다.
        if let productionItem, Self.isMillProduction(productionItem) { return false }
        let preferred: Set<ItemChain>
        switch guest {
        case .pengla: preferred = [.cometTank, .hydrofarm]
        case .murimuri: preferred = [.sporeFarm, .hydrofarm]
        case .kkumul: preferred = [.sporeFarm, .miner]
        case .octo: preferred = [.cargoDock, .miner]
        case .lumiwhale: preferred = [.cargoDock, .cometTank]
        case .lepto: preferred = [.plasma, .miner]
        case .owlprof: preferred = [.relic, .cargoDock]
        case .oldlumen: preferred = Set(ItemChain.allCases)
        default: preferred = [item.chain]
        }
        return productionItem == nil ? items.allSatisfy { preferred.contains($0.chain) } : preferred.contains(productionChain)
    }

    /** 주문 아이템 가치 합. 가치 = 2^(단계-1) */
    public var value: Int {
        if let productionItem { return RecipePlanner.catalogBaseValues[productionItem.id] ?? 0 }
        return Self.value(of: items) + (processedItem?.value ?? 0) + kitchenValue
    }

    /// 주방 조합 요구의 값. `RecipePlanner.catalogUnitValue`(원재료 환산, 변환 에너지 제외) 기준이다.
    private var kitchenValue: Int { kitchenOutputID.flatMap { try? RecipePlanner.catalogUnitValue(of: $0) } ?? 0 }

    static func value(of items: [Item]) -> Int {
        items.reduce(0) { $0 + (1 << ($1.level - 1)) }
    }

    /// resident: 손님 종족이 마을에 입주했으면 금화 +10%. 선호 보너스 +20%와 곱해서 적용한다.
    public func reward(at now: Date, resident: Bool = false) -> OrderReward {
        let value = value
        let factor = (isMixed || isExpress(at: now) ? 3 : 2) * (isDaily ? 2 : 1)
        let credits = value * 3 * factor / 2
        let preference = hasPreferenceBonus ? 6 : 5
        let residency = resident ? 100 + Affinity.residentBonusPercent : 100
        return OrderReward(credits: credits * preference * residency / 500,
                           experience: value * factor / 2,
                           darkMatter: isDaily ? 1 : 0)
    }

    public var credits: Int { reward(at: .now).credits }
    public var experience: Int { reward(at: .now).experience }
    public var darkMatter: Int { isDaily ? 1 : 0 }
    public static let paidReplacementCost = 50
    /// 무료 교체는 언제나 가능하고 발급 후 짧은 대기만 있다. 시계를 되돌려 대기가 길어지면 바로 무료다.
    public func replacementCost(at now: Date) -> Int {
        let waiting = now < freeReplacementAt && now >= freeReplacementAt.addingTimeInterval(-StationProgress.freeWait)
        return waiting ? Self.paidReplacementCost : 0
    }
}

public struct OrderBatchProgress: Equatable, Sendable {
    public let number: Int
    public let total: Int
    public let completed: Int
    /// 납품 시점의 주문 금화 합계. 레벨업 보상과 묶음 보너스는 제외한다.
    public let earnedCredits: Int
}

public struct OrderBatchCompletion: Codable, Equatable, Sendable {
    public let number: Int
    public let total: Int
    public let earnedCredits: Int
    public let bonusCredits: Int
}

public struct Delivery: Equatable, Sendable {
    public let positions: [BoardPosition]
    public var position: BoardPosition { positions[0] }
    public let order: SupplyOrder
    public let reward: OrderReward
    public let newLevel: Int?
    /// 주문, 레벨업, 묶음 완료로 지급한 금화 합계.
    public let credits: Int
    public let darkMatter: Int
    /** 손님 라운지를 고친 뒤 납품하면 그 종족 호감도 변화 */
    public let affinity: AffinityChange?
    /// 이 납품으로 묶음이 끝났을 때만 완료 정보를 돌려준다.
    public let completedOrderBatch: OrderBatchCompletion?
    public var leveledUp: Bool { newLevel != nil }
}

/// 주문 ID와 보상도 보드와 같은 세이브에 기록한다.
public struct StationProgress: Codable, Equatable, Sendable {
    private var construction: Construction?
    private var deliveredFinale: Bool?
    public var finaleDelivered: Bool { deliveredFinale == true || projects.completed(Building.lighthouseStairs) }
    public var cooldownAdSkipsRemaining: Int { max(0, 3 - (cooldownAdSkips ?? 0)) }
    private var cooldownAdSkips: Int?
    var projects: Construction { construction ?? Construction() }
    /** 이전 저장에는 없다 (기본 정비복, 기본 민트, 기본 보드만 보유) */
    private var wardrobeState: Wardrobe?
    public var wardrobe: Wardrobe { wardrobeState ?? Wardrobe() }
    /** 이전 저장에는 없다 (모든 종족 0) */
    private var guestAffinity: Affinity?
    public var affinity: Affinity { guestAffinity ?? Affinity() }
    private var profilePortraitID: String?
    public var profilePortrait: ProfilePortrait {
        guard let profilePortraitID, let portrait = ProfilePortrait(id: profilePortraitID),
              canSelectProfilePortrait(portrait) else { return .yuri }
        return portrait
    }

    public func canSelectProfilePortrait(_ portrait: ProfilePortrait) -> Bool {
        // Read ownership directly so purchases, rewards and existing saves share one unlock rule.
        if case .outfit(let item) = portrait {
            return item.kind == .outfit && !item.isStarter && wardrobe.owns(item.id)
        }
        return portrait.lockedProgress(in: affinity) == nil
    }

    mutating func selectProfilePortrait(_ portrait: ProfilePortrait) -> Bool {
        guard canSelectProfilePortrait(portrait), portrait != profilePortrait else { return false }
        profilePortraitID = portrait == .yuri ? nil : portrait.id
        return true
    }

    /** 손님 라운지를 다 고치면 호감도가 쌓이기 시작한다 */
    public var affinityUnlocked: Bool { projects.completed(Building.lounge) }
    /** 나무 위 숙소를 다 고치면 하트 5개 종족이 입주한다 */
    public var residencyUnlocked: Bool { projects.completed(Building.treehouse) }
    public func isResident(_ species: GuestSpecies) -> Bool {
        residencyUnlocked && affinity.isMaxed(species)
    }
    public var residents: [GuestSpecies] { GuestSpecies.allCases.filter(isResident) }
    /** 입주 보너스를 반영한 보상. 화면과 납품이 같은 값을 쓴다 */
    public func reward(for order: SupplyOrder, at now: Date) -> OrderReward {
        order.reward(at: now, resident: isResident(order.guest))
    }
    public var dailyLimit: Int {
        guard projects.completed(Building.controlRoom) else { return 0 }
        return projects.completed(Building.lightningRail) ? 4 : 3
    }
    public static let freeWait: TimeInterval = 60
    public static let expressWindow: TimeInterval = 15 * 60

    private struct Batch: Codable, Equatable, Sendable {
        /// 현재 주문 배열과 같은 순서의 발급 슬롯. 납품 뒤에도 남은 슬롯의 규칙은 유지된다.
        var slots: [Int] = []
        var completed = 0
        var earnedCredits = 0
    }

    private static let openingRequirements: [[Item]] = [
        [Item(chain: .miner, level: 2)],
        [Item(chain: .miner, level: 3)],
        [Item(chain: .hydrofarm, level: 2), Item(chain: .miner, level: 2)],
        [Item(chain: .hydrofarm, level: 4)],
        [Item(chain: .miner, level: 3), Item(chain: .hydrofarm, level: 3)]
    ]

    private var recentOrdinaryItems: [ItemChain: [Item]]?
    private var issuedChapterOneProcessedOrder: Bool?
    private var issuedWorkshopPair: Bool?
    private var issuedLibraryStory: Bool?
    private var batch: Batch?
    public private(set) var lastCompletedOrderBatch: OrderBatchCompletion?
    public var orderBatch: OrderBatchProgress {
        let completed = batch?.completed ?? 0
        return OrderBatchProgress(number: (lastCompletedOrderBatch?.number ?? 0) + 1,
                                  total: orders.count + completed, completed: completed,
                                  earnedCredits: batch?.earnedCredits ?? 0)
    }

    public private(set) var orders: [SupplyOrder] = []
    // 첫 슬롯의 쉬운 주문과 세 번째 슬롯의 일일 주문 규칙은 유지하고, 표시 순서만 저장한다.
    private var displaySlots: [Int]?
    public var displayOrders: [SupplyOrder] {
        guard let slots = displaySlots, slots.count == orders.count,
              Set(slots) == Set(orders.indices) else { return orders }
        return slots.map { orders[$0] }
    }
    public private(set) var credits = 0
    private var goldBalanceMigrated = true
    public private(set) var darkMatter = 0
    public private(set) var experience = 0
    public private(set) var dailyCompleted = 0
    // 이전 저장과 호환되도록 횟수는 모두 옵셔널로 둔다 (없으면 0회 사용)
    private var paidEnergyRefills: Int?
    private var energyBoxesPurchased: Int?
    private var nextEnergyPurchaseReset: Date?
    private var adEnergyRefills: Int?
    private var supplyEnergyRefills: Int?
    /** 이미 지급한 광고 보상 토큰 (최근 몇 개만) */
    private var claimedAdRewards: [String]?
    /** nil이면 자정 갱신을 쓰던 이전 저장 */
    private var resetSchedule: Int?
    public static let energyRefillCost = EnergyRefillSource.darkMatter.darkMatterCost
    public static let dailyEnergyRefillLimit = EnergyRefillSource.darkMatter.dailyLimit
    /** 충전 횟수와 일일 주문을 갱신하는 기기 현지 시각 */
    public static let resetHour = 5
    private static let currentResetSchedule = 1
    private static let claimedAdRewardMemory = 16
    public var energyRefillsRemaining: Int { energyRefillsRemaining(.darkMatter) }
    public func energyRefillsRemaining(_ source: EnergyRefillSource) -> Int {
        let used: Int?
        switch source {
        case .darkMatter: return .max
        case .ad: used = adEnergyRefills
        case .supply: used = supplyEnergyRefills
        }
        return max(0, source.dailyLimit - max(used ?? 0, 0))
    }
    func hasClaimedAdReward(_ token: String) -> Bool { claimedAdRewards?.contains(token) == true }
    public private(set) var nextReset: Date
    public private(set) var deliveries = 0
    private var nextID = 0

    private static let maximumDecodedLevel = 1_000_000
    private var attainedLevel: Int?
    public var level: Int { attainedLevel ?? 1 }
    public var experiencePerLevel: Int { Int((50 * pow(Double(level), 1.3)).rounded(.up)) }

    init(board: Board, chapter: Int, now: Date) {
        nextReset = Self.nextReset(after: now)
        resetSchedule = Self.currentResetSchedule
        prepareOrderBatch(board: board, chapter: chapter, now: now)
    }

    private enum LegacyCurrencyKey: String, CodingKey { case cores }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        orders = try values.decode([SupplyOrder].self, forKey: .orders)
        credits = try values.decode(Int.self, forKey: .credits)
        darkMatter = try values.decode(Int.self, forKey: .darkMatter)
        experience = try values.decode(Int.self, forKey: .experience)
        dailyCompleted = try values.decode(Int.self, forKey: .dailyCompleted)
        nextReset = try values.decode(Date.self, forKey: .nextReset)
        deliveries = try values.decode(Int.self, forKey: .deliveries)
        nextID = try values.decode(Int.self, forKey: .nextID)
        construction = try values.decodeIfPresent(Construction.self, forKey: .construction)
        deliveredFinale = try values.decodeIfPresent(Bool.self, forKey: .deliveredFinale)
        cooldownAdSkips = try values.decodeIfPresent(Int.self, forKey: .cooldownAdSkips)
        wardrobeState = try values.decodeIfPresent(Wardrobe.self, forKey: .wardrobeState)
        guestAffinity = try values.decodeIfPresent(Affinity.self, forKey: .guestAffinity)
        profilePortraitID = try? values.decodeIfPresent(String.self, forKey: .profilePortraitID)
        // Discard invalid selections on load so a later unlock never changes the face.
        if profilePortrait == .yuri { profilePortraitID = nil }
        displaySlots = try values.decodeIfPresent([Int].self, forKey: .displaySlots)
        recentOrdinaryItems = try values.decodeIfPresent([ItemChain: [Item]].self, forKey: .recentOrdinaryItems)
        issuedChapterOneProcessedOrder = try values.decodeIfPresent(Bool.self, forKey: .issuedChapterOneProcessedOrder)
        issuedWorkshopPair = try values.decodeIfPresent(Bool.self, forKey: .issuedWorkshopPair)
        issuedLibraryStory = try values.decodeIfPresent(Bool.self, forKey: .issuedLibraryStory)
        batch = try values.decodeIfPresent(Batch.self, forKey: .batch)
        lastCompletedOrderBatch = try values.decodeIfPresent(OrderBatchCompletion.self, forKey: .lastCompletedOrderBatch)
        paidEnergyRefills = try values.decodeIfPresent(Int.self, forKey: .paidEnergyRefills)
        energyBoxesPurchased = try values.decodeIfPresent(Int.self, forKey: .energyBoxesPurchased)
        nextEnergyPurchaseReset = try values.decodeIfPresent(Date.self, forKey: .nextEnergyPurchaseReset)
        adEnergyRefills = try values.decodeIfPresent(Int.self, forKey: .adEnergyRefills)
        supplyEnergyRefills = try values.decodeIfPresent(Int.self, forKey: .supplyEnergyRefills)
        claimedAdRewards = try values.decodeIfPresent([String].self, forKey: .claimedAdRewards)
        resetSchedule = try values.decodeIfPresent(Int.self, forKey: .resetSchedule)
        // 손상된 단계는 경험치 계산(거듭제곱)을 깨뜨리므로 정상 도달 불가능한 범위 밖은 맞춘다
        attainedLevel = try values.decodeIfPresent(Int.self, forKey: .attainedLevel).map { min(max($0, 1), Self.maximumDecodedLevel) }

        restoreWorkshopPairMarkers()

        if try values.decodeIfPresent(Bool.self, forKey: .goldBalanceMigrated) != true {
            let legacy = try decoder.container(keyedBy: LegacyCurrencyKey.self)
            let cores = try legacy.decodeIfPresent(Int.self, forKey: .cores) ?? 0
            let (amount, overflow) = max(0, cores).multipliedReportingOverflow(by: legacyCoreGoldRate)
            grantCredits(overflow ? .max : amount)
        }
    }

    private mutating func grantCredits(_ amount: Int) {
        let (balance, overflow) = credits.addingReportingOverflow(amount)
        credits = overflow ? .max : balance
    }

    /** date보다 뒤에 오는 첫 기기 현지 05:00 */
    public static func nextReset(after date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.date(bySettingHour: resetHour, minute: 0, second: 0, of: date)
            ?? calendar.startOfDay(for: date).addingTimeInterval(TimeInterval(resetHour) * 3600)
        if today > date { return today }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date.addingTimeInterval(86_400)
        return calendar.date(bySettingHour: resetHour, minute: 0, second: 0, of: tomorrow)
            ?? tomorrow.addingTimeInterval(TimeInterval(resetHour) * 3600)
    }

    /// 자정 갱신을 쓰던 저장을 처음 갱신할 때 한 번만 05시 기준으로 옮긴다.
    /// 저장 시각은 기록되어 있지 않으므로 추정하지 않는다. 확실한 근거는 둘뿐이다.
    /// - 저장된 다음 자정(midnight): 마지막 횟수 사용은 그보다 앞선다.
    /// - 첫 실행 시각(now): 저장은 그보다 앞선다.
    /// 둘 중 이른 시각 이후의 첫 05:00에 갱신하면 이미 쓴 횟수가 두 번 갱신되지 않는다.
    /// 예: 자정 직후 저장 뒤 04:59 첫 실행이면 그날 05:00, 자정 직후 저장 뒤 09:00 첫 실행이면
    /// 저장이 05시 이후였을 가능성을 배제할 수 없어 다음 날 05:00.
    mutating func migrateResetSchedule(now: Date) {
        guard resetSchedule == nil else { return }
        nextReset = Self.nextReset(after: min(now, nextReset))
        resetSchedule = Self.currentResetSchedule
    }

    private func orderLevels(chapter: Int) -> ClosedRange<Int> {
        switch chapter {
        case 1: 2...4
        case 2, 3: 3...5
        case 4: 4...6
        case 5: 4...7
        case 6: 5...7
        default: 6...8
        }
    }

    /// 급행은 단일 체인으로 발급해 만료 시 일반 주문이 된다.
    private func requirements(first: Item, slot: Int, board: Board, chapter: Int,
                              chains: [ItemChain], express: Bool, easy: Bool) -> [Item] {
        guard chapter > 1, chapter != 2 || slot != 0 else { return [] }
        if projects.completed(Building.workshop) && slot == 3 { return [first] }
        let levels = easy ? first.level...first.level : orderLevels(chapter: chapter)
        var pool = chains.filter { $0 != first.chain }
        if express { pool = [first.chain] }
        if pool.isEmpty { pool = chains }
        let options = pool.flatMap { chain in
            levels.map { Item(chain: chain, level: $0) }.filter { $0 != first }
        }
        let onBoard = options.filter { board.count(of: $0) > 0 }
        let choices = onBoard.isEmpty ? options : onBoard
        return [choices.isEmpty ? first : choices[(nextID + 1) % choices.count]]
    }

    private mutating func issue(slot: Int, replacing index: Int? = nil, board: Board,
                                chapter: Int, now: Date, isDaily: Bool = false,
                                freeWithFullStorage: Bool = false, easierTail: Bool = false,
                                adaptive: Bool = false, opening: Bool = false,
                                workshopItems: [Item]? = nil) {
        let orderLevels = orderLevels(chapter: chapter)
        let lowest = orderLevels.lowerBound
        let isStuck = board.isStuck
        let easy = easierTail || slot == 0 || (chapter >= 3 && (slot == 3 || slot == 5))
        let easyLevel = chapter >= 7 && !isStuck ? 5 : lowest
        let levels = easy ? easyLevel...easyLevel : (lowest + 1)...orderLevels.upperBound
        let active = board.generatorChains
        let chains = ItemChain.allCases.filter { active.contains($0) }
        // 빈 보드로 초기화하는 호출도 기본 체인을 사용한다.
        let producers = chains.isEmpty ? [.miner, .hydrofarm] : chains
        let candidates = levels.flatMap { level in producers.map { Item(chain: $0, level: level) } }
        let available = candidates.filter { candidate in !orders.contains { $0.items.first == candidate } }
        let ready = available.filter { board.count(of: $0) > 0 }
        let fallback = (min(easyLevel, lowest)...orderLevels.upperBound).flatMap { level in
            producers.map { Item(chain: $0, level: level) }
        }.filter { candidate in !orders.contains { $0.items.first == candidate } }
        let options: [Item]
        if !ready.isEmpty {
            options = ready
        } else if !available.isEmpty {
            options = available
        } else if !easierTail && !fallback.isEmpty {
            let closestLevel = fallback[0].level
            options = easy ? fallback.filter { $0.level == closestLevel } : fallback
        } else {
            options = candidates
        }
        // 새 보드에서는 철광석, 금속판, 우주 상추 순으로 시작한다.
        let item = options[nextID < 3 ? 0 : nextID % options.count]
        let express = slot == 1 && projects.completed(Building.merchantGuild)
        let visitor: GuestSpecies? = chapter >= 7 ? [.oldlumen, .nova, nil][nextID % 3] : nil
        var requested = [item] + requirements(first: item, slot: slot, board: board, chapter: chapter,
                                              chains: producers, express: express, easy: easy)
        let bulk = slot == 3 && projects.completed(Building.workshop)
        let ordinary = !isDaily && !express && !bulk && visitor == nil && !isStuck && workshopItems == nil
        if let workshopItems {
            requested = workshopItems
        } else if opening {
            requested = Self.openingRequirements[slot]
        } else if adaptive && ordinary {
            // The introductory batches have extra short slots. Later batches keep
            // the chapter's longer requirements alongside the two adaptive slots.
            let adaptiveSlots = chapter == 1 && orderBatch.number <= 3 ? 4 : 2
            if slot < adaptiveSlots {
                requested = adaptiveRequirements(slot: slot, board: board, chapter: chapter,
                                                 chains: Array(producers.prefix(3)), easy: easy,
                                                 levels: min(easyLevel, lowest)...orderLevels.upperBound) ?? requested
            }
        }
        if ordinary && (chapter == 1 && adaptive || (2...6).contains(chapter)) {
            let committed = orders.indices.filter { $0 != index }.flatMap { orders[$0].items }
            if chapter == 1 && adaptive {
                if slot == 3 {
                    let openingChains = chains.filter { $0.unlockChapter == 1 }
                    requested = introductoryPair(chains: openingChains, board: board, committed: committed,
                                                 previous: requested) ?? requested
                } else if slot == 4 && committed.contains(requested[0]),
                          let distinct = (available + fallback).first(where: { !committed.contains($0) }) {
                    requested = [distinct]
                }
                if slot == 4, orderBatch.number <= 3, requested[0].level == 4,
                   projects.buildings(chapter: chapter).contains(where: { $0.id == Building.dockingGate && $0.stage > 0 }) {
                    // 첫 수리 이후에는 같은 가치의 두 중간품으로 마지막 합치기를 줄인다.
                    let component = Item(chain: requested[0].chain, level: 3)
                    let pair = [component, component]
                    let inventory = OrderCandidateInventory(board: board, committed: committed)
                    let singleCost = inventory.cost(of: requested)
                    let pairCost = inventory.cost(of: pair)
                    if pairCost.production <= singleCost.production, pairCost.merges < singleCost.merges {
                        requested = pair
                    }
                }
            } else {
                // 슬롯 4는 일일·급행·스토리·대량 주문과 쉬운 슬롯을 건드리지 않는다.
                let unlocked = chains.filter { $0.unlockChapter <= chapter }
                let featured = index == nil && slot == 4 && unlocked.count >= 2
                if featured || (chapter <= 3 && requested.count == 2) {
                    requested = ordinaryPair(board: board, committed: committed,
                                             chains: unlocked.isEmpty ? producers : unlocked,
                                             chapter: chapter, easy: easy, featured: featured,
                                             replacing: index) ?? requested
                }
            }
        }
        var production: KitchenBoardItem?
        if isStuck {
            let otherReady = orders.indices.contains { $0 != index && orders[$0].isReady(on: board) }
            if freeWithFullStorage {
                if !otherReady && !hasCapsule(on: board) {
                    let item = rescueItem(on: board, levels: orderLevels)
                    production = rescueProduction(on: board, replacing: index, levels: orderLevels, against: item)
                    if let item { requested = [item] }
                }
            } else if !SupplyOrder.canFill(requested, on: board),
                      !otherReady {
                let onBoard = stuckRequirements(count: requested.count, board: board, levels: orderLevels)
                production = rescueProduction(on: board, replacing: index, levels: orderLevels, against: onBoard?.first)
                if let onBoard { requested = onBoard }
            }
        } else if ordinary && chapter == 1 && adaptive && chains.contains(.hydrofarm),
                  let fruit = farmOrder(slot: slot, board: board) {
            production = fruit
        } else if ordinary && !opening,
                  let stock = stockedProduction(on: board, replacing: index, levels: levels, changingRequest: true) {
            // 보유품은 추가 생산이 필요 없다. 단계가 맞는 재고를 우선하고,
            // 기존 요청도 즉시 납품할 수 없을 때는 범위 밖 보유품까지 사용한다.
            if stock.production.map({ levels.contains($0.level) }) == true
                || !SupplyOrder.canFill(requested, on: board) { production = stock }
        }
        if workshopItems == nil, visitor == .nova, projects.completed(Building.lensWorkshop), !isStuck,
           let piece = (1...4).map({ Item(chain: .starlight, level: $0) }).first(where: { candidate in
               board.count(of: candidate) > orders.filter { $0.items.contains(candidate) }.count
           }) {
            requested[requested.count - 1] = piece
        }
        if adaptive && ordinary && production == nil {
            var history = recentOrdinaryItems ?? [:]
            for item in requested {
                history[item.chain] = Array(((history[item.chain] ?? []) + [item]).suffix(2))
            }
            recentOrdinaryItems = history
        }
        nextID += 1
        let freeAt = now.addingTimeInterval(Self.freeWait)
        let expressUntil = express ? now.addingTimeInterval(Self.expressWindow) : nil
        let preferences = projects.completed(Building.caravanCamp)
        var order: SupplyOrder
        if let production {
            // 제분소 반죽·생면은 7장 방문자 순번과 무관하게 기존 짝수·홀수 손님(무리무리·꾸물)이 맡는다.
            order = SupplyOrder(id: nextID, productionItem: production, isDaily: isDaily, freeReplacementAt: freeAt,
                                expressUntil: expressUntil, preferencesUnlocked: preferences,
                                visitor: SupplyOrder.isMillProduction(production) ? nil : visitor)
        } else {
            order = SupplyOrder(id: nextID, item: requested[0], additionalItems: Array(requested.dropFirst()),
                                isDaily: isDaily, freeReplacementAt: freeAt, expressUntil: expressUntil,
                                preferencesUnlocked: preferences, visitor: visitor)
        }
        if workshopItems != nil { order.workshopPair = true }
        order = order.withEarlyVisitor(chapter: chapter)
        if let index {
            orders[index] = order
        } else {
            displaySlots?.append(orders.count)
            orders.append(order)
            batch?.slots.append(slot)
        }
    }

    private func introductoryPair(chains: [ItemChain], board: Board, committed: [Item],
                                  previous: [Item]) -> [Item]? {
        guard chains.count == 2 else { return nil }
        let inventory = OrderCandidateInventory(board: board, committed: committed)
        let budget = inventory.cost(of: previous).production
        let pairs = [(2, 2), (2, 3), (3, 2)]
        let rotation = orderBatch.number - 2
        let ordered = (0..<pairs.count).map { pairs[($0 + rotation) % pairs.count] }
        return ordered.map { first, second in
            [Item(chain: chains[0], level: first), Item(chain: chains[1], level: second)]
        }.min { lhs, rhs in
            func rank(_ items: [Item]) -> (Int, Int, Int) {
                let cost = inventory.cost(of: items).production
                let reservedStock = items.filter { committed.contains($0) && board.count(of: $0) > 0 }.count
                return (max(0, cost - budget), reservedStock, cost == 0 ? 0 : 1)
            }
            return rank(lhs) < rank(rhs)
        }
    }

    private func ordinaryPair(board: Board, committed: [Item], chains: [ItemChain],
                              chapter: Int, easy: Bool, featured: Bool, replacing index: Int?) -> [Item]? {
        let inventory = OrderCandidateInventory(board: board, committed: committed)
        let low = orderLevels(chapter: chapter).lowerBound
        let levels = easy ? low...low : low...(chapter <= 3 ? 5 : low + 1)
        let leads = featured ? Array(chains.suffix(1)) : chains
        let partners = featured ? Array(chains.dropLast()) : chains
        let rotation = featured ? (orderBatch.number - 1) % partners.count : nextID % partners.count
        let rotatedPartners = Array(partners[rotation...]) + Array(partners[..<rotation])
        let existingPairs = orders.filter { $0.items.count == 2 }.map { Set($0.items) }
        let otherPrimaries = Set(orders.indices.filter { $0 != index }.compactMap { orders[$0].items.first })
        let levelPairs = levels.flatMap { first in levels.map { (first, $0) } }
        var best: [Item]?
        var bestRank: (Int, Int, Int, Int, Int, Int)?
        for (partnerIndex, partner) in rotatedPartners.enumerated() {
            for lead in leads where lead != partner || chains.count == 1 {
                for (firstLevel, secondLevel) in levelPairs {
                    let first = Item(chain: lead, level: firstLevel)
                    let second = Item(chain: partner, level: secondLevel)
                    let items = [first, second]
                    let cost = inventory.cost(of: items)
                    if chapter <= 3 {
                        let high = items.filter { $0.level == 5 }
                        // 5단계는 앞 주문이 쓰고 남은 완제품만 사용한다.
                        guard cost.production <= 12, high.count <= 1,
                              SupplyOrder.value(of: items.filter { $0.level < 5 }) <= 12,
                              inventory.cost(of: high) == .init() else { continue }
                    }
                    let duplicate = existingPairs.contains(Set(items))
                    let primaryConflict = index != nil && otherPrimaries.contains(first)
                    let overlap = items.filter { committed.contains($0) }.count
                    let rank = (primaryConflict ? 1 : 0, duplicate ? 1 : 0, cost.production, cost.merges,
                                featured ? partnerIndex : overlap, featured ? overlap : partnerIndex)
                    if bestRank.map({ rank < $0 }) ?? true {
                        best = items
                        bestRank = rank
                    }
                }
            }
        }
        return best
    }

    private func adaptiveRequirements(slot: Int, board: Board, chapter: Int,
                                      chains: [ItemChain], easy: Bool, levels: ClosedRange<Int>) -> [Item]? {
        let committed = orders.flatMap(\.items)
        let inventory = OrderCandidateInventory(board: board, committed: committed)
        let ranked = levels.flatMap { level in
            chains.map { chain in
                let first = Item(chain: chain, level: level)
                let items = [first] + requirements(first: first, slot: slot, board: board, chapter: chapter,
                                                   chains: chains, express: false, easy: easy)
                let value = SupplyOrder.value(of: items)
                return (items: items, value: value, cost: inventory.cost(of: items))
            }
        }
        let affordable = ranked.filter { option in
            guard option.cost.production <= 4 else { return false }
            // Extra low-tier stock still earns a short order. On an empty board,
            // keep production-only low-tier work on the chain introduced first.
            let first = option.items[0]
            let usesStock = option.cost.production < option.value
            return chapter != 1 || slot < 2 || usesStock
                || first.level > levels.lowerBound || first.chain == orders.first?.items.first?.chain
        }
        let ready = affordable.filter { $0.cost.merges == 0 && $0.cost.production == 0 }
        let shortRoutes = affordable.filter { $0.cost.merges == 1 }
        let cascadeRoutes = affordable.filter { $0.cost.consecutiveMerges >= 2 }
        let preferred = slot == 0 ? (ready.isEmpty ? shortRoutes : ready)
            : slot == 1 ? cascadeRoutes : affordable
        if slot == 1 && preferred.isEmpty && chapter == 1,
           affordable.allSatisfy({ $0.cost.production > 0 }), let first = orders.first?.items.first,
           first.level == 2, chains.contains(first.chain) {
            // With no carry-over route, keep the first two goals on a shared chain.
            return [Item(chain: first.chain, level: 3)]
        }
        let pool = preferred.isEmpty ? affordable : preferred
        let distinct = pool.filter { option in option.items.allSatisfy { !committed.contains($0) } }
        let fresh = distinct.filter { option in
            option.items.allSatisfy { !(recentOrdinaryItems?[$0.chain]?.contains($0) ?? false) }
        }
        let choices = fresh.isEmpty ? (distinct.isEmpty ? pool : distinct) : fresh
        if chapter == 1 {
            return choices.min {
                $0.cost.hasBetterYield(value: $0.value, than: $1.cost, value: $1.value)
            }?.items
        }
        return choices.min {
            ($0.cost.production, $0.cost.merges, -$0.items[0].level)
                < ($1.cost.production, $1.cost.merges, -$1.items[0].level)
        }?.items
    }

    /// 보드와 창고가 모두 찼어도 기존 납품이나 캡슐 소진으로 자리를 낼 수 있으면 일반 주문을 유지한다.
    private func rescueItem(on board: Board, levels: ClosedRange<Int>) -> Item? {
        guard !orders.contains(where: { $0.isReady(on: board) }) else { return nil }
        var candidates: [Item] = []
        for position in BoardLayout.allPositions {
            let cell = board[position]
            if case .item(let item) = cell, item != .lighthouseEmber { candidates.append(item) }
        }
        let ordinary = candidates.filter { $0.chain != .relic }
        let pool = ordinary.isEmpty ? candidates : ordinary
        let preferred = pool.filter { levels.contains($0.level) }
        return (preferred.isEmpty ? pool : preferred).min { $0.level < $1.level }
    }

    private func hasCapsule(on board: Board) -> Bool {
        BoardLayout.allPositions.contains {
            if case .special(let source) = board[$0] { return source.kind == .capsule }
            return false
        }
    }

    private func rescueProduction(on board: Board, replacing index: Int?, levels: ClosedRange<Int>,
                                  against item: Item?) -> KitchenBoardItem? {
        guard let stock = stockedProduction(on: board, replacing: index, levels: levels),
              let level = stock.production?.level else { return nil }
        if let item, stockRank(level: item.level, preferred: levels) <= stockRank(level: level, preferred: levels) {
            return nil
        }
        return stock
    }

    // 첫 묶음은 채소만 생산한다. 이후에는 한 묶음에 품종별 한 장까지,
    // 두 종류가 모두 있으면 각각 주문하고 없으면 딸기와 복숭아를 번갈아 소개한다.
    private func farmOrder(slot: Int, board: Board) -> KitchenBoardItem? {
        guard orderBatch.number > 1, slot == 0 || slot == 2 else { return nil }
        let ids = orderBatch.number.isMultiple(of: 2) ? ["fruit-1", "fruit-2"] : ["fruit-2", "fruit-1"]
        let choices = ids.compactMap { KitchenBoardItem(id: $0) }.filter { fruit in
            !orders.contains { $0.requiredCells.contains(.kitchen(fruit)) }
        }
        let stocked = choices.filter { board.count(of: $0) > 0 }
        if slot == 0 { return stocked.count == 2 ? stocked.first : nil }
        return stocked.first ?? choices.first
    }

    private func stockedProduction(on board: Board, replacing index: Int?, levels: ClosedRange<Int>,
                                   changingRequest: Bool = false) -> KitchenBoardItem? {
        let reserved = orders.indices.filter { $0 != index }.flatMap { orders[$0].requiredCells }
        let previous = changingRequest ? index.map { orders[$0].requiredCells } ?? [] : []
        let millOpen = projects.completed(MillProduction.unlockBuildingID)
        var counts = Dictionary(reserved.map { ($0, 1) }, uniquingKeysWith: +)
        let stock = BoardLayout.allPositions.compactMap { position -> (KitchenBoardItem, Int)? in
            let cell = board[position]
            guard case .kitchen(let item) = cell, SupplyOrder.acceptsProduction(item),
                  item.production?.line != .fruit || (!changingRequest && !reserved.contains(cell)),
                  millOpen || !SupplyOrder.isMillProduction(item),
                  let level = item.production?.level, !previous.contains(cell) else { return nil }
            if let count = counts[cell], count > 0 {
                counts[cell] = count - 1
                return nil
            }
            return (item, level)
        }
        return stock.min {
            stockRank(level: $0.1, preferred: levels) < stockRank(level: $1.1, preferred: levels)
        }?.0
    }

    private func stockRank(level: Int, preferred: ClosedRange<Int>) -> (Int, Int) {
        (preferred.contains(level) ? 0 : level >= preferred.lowerBound ? 1 : 2, level)
    }

    /// 막힌 보드(빈칸도 합칠 짝도 없음)에서는 지금 보드에 있는 물건만으로 주문을 만든다.
    /// 챕터 단계 안의 물건을 먼저, 그다음 낮은 단계부터 고르고 보드에 있는 수만큼만 요구한다.
    private func stuckRequirements(count: Int, board: Board, levels: ClosedRange<Int>) -> [Item]? {
        let items = BoardLayout.allPositions.compactMap { position -> Item? in
            if case .item(let item) = board[position], item != .lighthouseEmber { return item }
            return nil
        }
        let ranked = items.sorted { lhs, rhs in
            stockRank(level: lhs.level, preferred: levels) < stockRank(level: rhs.level, preferred: levels)
        }
        // 서로 다른 물건을 먼저 담고, 모자라면 같은 물건을 수량으로 더한다.
        var distinct: [Item] = []
        for item in ranked where !distinct.contains(item) { distinct.append(item) }
        var picked = Array(distinct.prefix(count))
        for item in ranked where picked.count < count {
            if picked.filter({ $0 == item }).count < items.filter({ $0 == item }).count { picked.append(item) }
        }
        return picked.isEmpty ? nil : picked
    }

    /** 05시가 지났으면 일일 횟수를 갱신하고 true */
    @discardableResult
    mutating func resetDailyCountersIfNeeded(now: Date) -> Bool {
        refreshEnergyPurchases(now: now)
        guard now >= nextReset else { return false }
        nextReset = Self.nextReset(after: now)
        dailyCompleted = 0
        adEnergyRefills = nil
        supplyEnergyRefills = nil
        cooldownAdSkips = nil
        return true
    }

    /// 이전 저장의 미납 주문을 첫 묶음에 편입하고 빈 자리만 채운다.
    mutating func prepareOrderBatch(board: Board, chapter: Int, now: Date, kitchen: KitchenOrderContext? = nil) {
        guard batch == nil else { return }
        let opening = chapter == 1 && nextID == 0 && orders.isEmpty && board == .chapterOneStart()
        let adaptive = lastCompletedOrderBatch != nil && orders.isEmpty
        let newBatch = orders.isEmpty
        batch = Batch(slots: Array(orders.indices))
        let count = switch chapter {
        case ...1: 5
        case 2...3: 6
        case 4...5: 7
        default: 8
        }
        var workshopChain: ItemChain?
        // 이전 저장의 남은 카드에 빈 슬롯을 채울 때는 이 기회를 소비하지 않는다.
        if orders.isEmpty, chapter >= 5, projects.completed(Building.workshop), issuedWorkshopPair != true {
            workshopChain = workshopPairChain(board: board, chapter: chapter)
            issuedWorkshopPair = true
        }
        while orders.count < count {
            let slot = orders.count
            // 일일·공방·최신 생산기·가공 슬롯은 그대로 둔다.
            if newBatch && chapter >= 6 && slot == 5,
               issueLibraryStory(slot: slot, board: board, chapter: chapter, now: now) { continue }
            // 마지막 슬롯은 특수 주문과 2~6장의 최신 생산기 슬롯(4) 뒤에 있다.
            if adaptive && orderBatch.number > 3 && slot == count - 1 {
                if let drink = Self.kitchenDrink(forBatch: orderBatch.number, chapter: chapter),
                   issueKitchenOrder(drink, slot: slot, board: board, chapter: chapter, now: now) {
                    continue
                }
                if let kitchen, let (output, companion) = kitchenCandidate(board: board, chapter: chapter, context: kitchen),
                   appendKitchenOrder(output, companion: companion, slot: slot, now: now) { continue }
                if chapter <= 6 && issueProcessedOrder(slot: slot, board: board, chapter: chapter, now: now) { continue }
            }
            // 기존 대량 슬롯과 가공·주방 카드 앞 슬롯을 함께 발급한다.
            let workshopItems: [Item]?
            if let workshopChain, slot == 3 || slot == count - 2 {
                let item = Item(chain: workshopChain, level: slot == 3 ? 4 : 5)
                workshopItems = slot == 3 ? [item, item] : [item]
            } else {
                workshopItems = nil
            }
            issue(slot: slot, board: board, chapter: chapter, now: now,
                  isDaily: slot == 2 && dailyCompleted < dailyLimit,
                  adaptive: adaptive, opening: opening, workshopItems: workshopItems)
        }
    }

    private mutating func issueLibraryStory(slot: Int, board: Board, chapter: Int, now: Date) -> Bool {
        guard issuedLibraryStory != true, projects.completed(Building.library), !board.isStuck,
              Building.generatorUnlocks.contains(where: { id, chain in
                  chain == .relic && projects.completed(id)
              }) else { return false }
        let installed = board.generatorChains
        guard installed.contains(.relic) else { return false }
        let level = orderLevels(chapter: chapter).lowerBound
        let relic = Item(chain: .relic, level: level)
        let inventory = OrderCandidateInventory(board: board, committed: orders.flatMap(\.items))
        let choices = ItemChain.allCases.filter { $0 != .relic && installed.contains($0) && $0.unlockChapter <= chapter }
            .map { Item(chain: $0, level: level) }
            .filter { item in
                guard let stage = HydroFarmStages.entry(of: .item(item)) else { return true }
                return HydroFarmStages.isOpen(stage, availableArtKeys: HydroFarmStages.bundledArtKeys)
            }
        guard let companion = choices.min(by: { left, right in
            let a = inventory.cost(of: [left])
            let b = inventory.cost(of: [right])
            return (a.production, a.merges) < (b.production, b.merges)
        }) else { return false }

        nextID += 1
        displaySlots?.append(orders.count)
        orders.append(SupplyOrder(id: nextID, item: relic, additionalItems: [companion],
                                  isDaily: false, freeReplacementAt: now.addingTimeInterval(Self.freeWait),
                                  preferencesUnlocked: projects.completed(Building.caravanCamp),
                                  visitor: .owlprof, libraryStory: true))
        batch?.slots.append(slot)
        issuedLibraryStory = true
        return true
    }

    private func workshopPairChain(board: Board, chapter: Int) -> ItemChain? {
        guard !board.isStuck else { return nil }
        let installed = board.generatorChains
        if installed.contains(.plasma),
           Building.generatorUnlocks.contains(where: { id, chain in
               chain == .plasma && projects.completed(id)
           }) { return .plasma }

        // ×4 생산과 합치기로 4단계 둘과 5단계를 모두 조달한 계열만 사용한다.
        let inventory = OrderCandidateInventory(board: board, committed: [])
        return [ItemChain.miner, .cargoDock].filter {
            installed.contains($0) && $0.unlockChapter <= chapter
        }.min { left, right in
            let leftItem = Item(chain: left, level: 4)
            let rightItem = Item(chain: right, level: 4)
            let leftCost = inventory.cost(of: [leftItem, leftItem])
            let rightCost = inventory.cost(of: [rightItem, rightItem])
            return (leftCost.production, leftCost.merges) < (rightCost.production, rightCost.merges)
        }
    }

    /// 4~6장의 가공 슬롯 순환은 기존 8종 뒤에 ABC 주스, ABC 스무디를 덧붙인 10칸이다.
    /// ABC 차례는 신규 후보를 보기 전에 평가한다.
    private static let kitchenDrinkCycle = ["dish-mixer-021", "dish-mixer-022"]

    private static func kitchenDrink(forBatch number: Int, chapter: Int) -> String? {
        guard (4...6).contains(chapter) else { return nil }
        let position = (number - 4) % (ProcessedItem.allCases.count + kitchenDrinkCycle.count)
        let index = position - ProcessedItem.allCases.count
        return kitchenDrinkCycle.indices.contains(index) ? kitchenDrinkCycle[index] : nil
    }

    /// 실제로 만들 수 있을 때만 true: 수경 농장 설치, 믹서 해금, 번들 원화 기준 사과(과일 3)·당근(채소 7) 도달.
    /// 스무디는 혜성 탱크 설치도 필요하다. 하나라도 모자라면 호출자가 기존 가공 주문으로 대체한다.
    private func canIssueKitchenDrink(_ outputID: String, board: Board) -> Bool {
        let chains = board.generatorChains
        let keys = HydroFarmStages.bundledArtKeys
        guard Self.kitchenDrinkCycle.contains(outputID),
              chains.contains(.hydrofarm),
              board.processingMachinePosition(for: .mixer) != nil,
              HydroFarmStages.openCount(line: .fruit, availableArtKeys: keys) >= 3,
              HydroFarmStages.openCount(line: .vegetable, availableArtKeys: keys) >= 7 else { return false }
        return outputID == "dish-mixer-021" || chains.contains(.cometTank)
    }

    /// ABC 음료 주문은 기존 가공 슬롯 한 칸만 쓴다. 한 묶음에는 가공성 주문이 이미 있으면 더하지 않는다.
    private mutating func issueKitchenOrder(_ outputID: String, slot: Int, board: Board,
                                            chapter: Int, now: Date) -> Bool {
        guard !board.isStuck, canIssueKitchenDrink(outputID, board: board),
              !orders.contains(where: { $0.processedItem != nil || $0.kitchenOutputID != nil }) else { return false }
        let chains = board.generatorChains
        let level = orderLevels(chapter: chapter).lowerBound
        let committed = orders.flatMap(\.items)
        let items = ItemChain.allCases.filter { chains.contains($0) && $0.unlockChapter <= chapter }
            .map { Item(chain: $0, level: level) }
        guard let item = items.first(where: { !committed.contains($0) }) ?? items.first else { return false }
        return appendKitchenOrder(outputID, companion: item, slot: slot, now: now)
    }

    private func kitchenCandidate(board: Board, chapter: Int, context: KitchenOrderContext) -> (String, Item)? {
        guard chapter >= 2, !board.isStuck else { return nil }
        // Keep the original processed-item rotation in alternating blocks and the ABC slots in both.
        let span = ProcessedItem.allCases.count + ((4...6).contains(chapter) ? Self.kitchenDrinkCycle.count : 0)
        let batchIndex = orderBatch.number - 4
        let block = batchIndex / span
        let firstABCWrap = (4...6).contains(chapter) && batchIndex == span
        guard chapter == 7 || (!block.isMultiple(of: 2) && !firstABCWrap) else { return nil }
        let outputs = KitchenOrderCandidates.outputIDs
        guard !outputs.isEmpty else { return nil }
        let chains = board.generatorChains
        let level = chapter == 7 ? 5 : orderLevels(chapter: chapter).lowerBound
        let committed = Set(orders.flatMap(\.items))
        let items = ItemChain.allCases.filter { chains.contains($0) && $0.unlockChapter <= chapter }
            .map { Item(chain: $0, level: level) }
        let companions = items.filter { !committed.contains($0) } + items.filter { committed.contains($0) }
        guard !companions.isEmpty else { return nil }
        let inventory = KitchenOrderCandidates(board: board, orders: orders, projects: projects,
                                               chapter: chapter, context: context)
        let ordinal = chapter == 7 ? batchIndex : (block / 2) * span + batchIndex % span
        let start = ordinal % outputs.count
        for offset in outputs.indices {
            let output = outputs[(start + offset) % outputs.count]
            if let companion = companions.first(where: { inventory.canIssue(output, companion: $0) }) {
                return (output, companion)
            }
        }
        return nil
    }

    private mutating func appendKitchenOrder(_ outputID: String, companion: Item, slot: Int, now: Date) -> Bool {
        let order = SupplyOrder(id: nextID + 1, item: companion, isDaily: false, freeReplacementAt: now,
                                preferencesUnlocked: projects.completed(Building.caravanCamp),
                                kitchenOutputID: outputID)
        guard order.kitchenOutputID == outputID else { return false }
        nextID += 1
        displaySlots?.append(orders.count)
        orders.append(order)
        batch?.slots.append(slot)
        return true
    }

    private mutating func issueProcessedOrder(slot: Int, board: Board, chapter: Int, now: Date) -> Bool {
        guard !board.isStuck else { return false }
        let chains = board.generatorChains
        let introductory = chapter == 1 && issuedChapterOneProcessedOrder != true
        let recipes = introductory ? [.sproutSmoothie] : ProcessedItem.allCases
        let companions = chapter == 1 ? [.miner] : ItemChain.allCases
        let inventory = OrderCandidateInventory(board: board, committed: orders.flatMap(\.items))
        let budget = chapter == 1 ? 8 : 12
        // 4~6장은 10칸 순환(기존 8종 + ABC 2종)의 앞 8칸을 쓴다. ABC 차례에 못 만들면 기존 방식으로 대체한다.
        let cycle = (orderBatch.number - 4) % (recipes.count + Self.kitchenDrinkCycle.count)
        let start = (4...6).contains(chapter) && cycle < recipes.count ? cycle : (orderBatch.number - 4) % recipes.count
        for offset in recipes.indices {
            let output = recipes[(start + offset) % recipes.count]
            guard board.processingMachinePosition(for: output.machine) != nil,
                  output.requiredBuildingIDs.allSatisfy({ projects.completed($0) }),
                  output.ingredients.allSatisfy({ chains.contains($0.chain) }) else { continue }
            for chain in companions where chains.contains(chain) && chain.unlockChapter <= chapter {
                let item = Item(chain: chain, level: orderLevels(chapter: chapter).lowerBound)
                let requirements = output.ingredients + [item]
                if chapter <= 3 && SupplyOrder.value(of: requirements) > budget {
                    let stock = board.count(of: output) > 0 ? [item] : requirements
                    guard inventory.cost(of: stock).production == 0 else { continue }
                }
                nextID += 1
                displaySlots?.append(orders.count)
                orders.append(SupplyOrder(id: nextID, item: item, isDaily: false, freeReplacementAt: now,
                                          preferencesUnlocked: projects.completed(Building.caravanCamp),
                                          processedItem: output).withEarlyVisitor(chapter: chapter))
                batch?.slots.append(slot)
                if chapter == 1 { issuedChapterOneProcessedOrder = true }
                return true
            }
        }
        return false
    }

    private mutating func restoreWorkshopPairMarkers() {
        if orders.contains(where: { $0.workshopPair == true }) {
            issuedWorkshopPair = true
            return
        }
        // 이전 저장에는 카드별 표식이 없다. 같은 묶음에서 함께 발급된 두 요구가 남아 있을 때만 복원한다.
        guard projects.completed(Building.workshop), let batch, batch.slots.count == orders.count,
              (7 - orders.count...8 - orders.count).contains(batch.completed),
              let bulkIndex = batch.slots.firstIndex(of: 3) else { return }
        let upperSlot = orders.count + batch.completed - 2
        guard let upperIndex = batch.slots.firstIndex(of: upperSlot) else { return }
        let bulk = orders[bulkIndex]
        let upper = orders[upperIndex]
        let chain = bulk.item.chain
        let levelFour = Item(chain: chain, level: 4)
        let distance = upperSlot - 3
        guard [.plasma, .miner, .cargoDock].contains(chain),
              upper.id > distance, bulk.id == upper.id - distance,
              bulk.freeReplacementAt == upper.freeReplacementAt,
              bulk.requiredCells == [.item(levelFour), .item(levelFour)],
              upper.requiredCells == [.item(Item(chain: chain, level: 5))] else { return }
        issuedWorkshopPair = true
        orders[bulkIndex].workshopPair = true
        orders[upperIndex].workshopPair = true
    }

    private var dailyOrderIndex: Int? {
        let regular = orders.indices.filter {
            !orders[$0].isFinale && orders[$0].libraryStory != true && orders[$0].workshopPair != true
                && orders[$0].processedItem == nil && orders[$0].kitchenOutputID == nil
        }
        if let daily = regular.first(where: { orders[$0].isDaily }) { return daily }
        guard let slots = batch?.slots, slots.count == orders.count else { return regular.first }
        return regular.first { slots[$0] == 2 } ?? regular.first { slots[$0] > 2 } ?? regular.first
    }

    private mutating func updateDailyOrder(board: Board, chapter: Int, now: Date, newDay: Bool = false) {
        guard let index = dailyOrderIndex else { return }
        let eligible = dailyCompleted < dailyLimit
        // 마지막 카드와 이전 저장에서 보호하던 주문은 갱신 시에도 요청을 유지한다.
        if newDay && eligible && orders.count > 2 && orders[index].keepsLegacyDailyRequest != true {
            issue(slot: batch?.slots[index] ?? index, replacing: index, board: board,
                  chapter: chapter, now: now, isDaily: true)
        } else if orders[index].isDaily != eligible {
            orders[index] = orders[index].withDailyStatus(eligible)
        }
    }

    mutating func refreshOrders(board: Board, chapter: Int, now: Date, kitchen: KitchenOrderContext? = nil) {
        let newDay = resetDailyCountersIfNeeded(now: now)
        prepareOrderBatch(board: board, chapter: chapter, now: now, kitchen: kitchen)
        updateDailyOrder(board: board, chapter: chapter, now: now, newDay: newDay)
        issueFinaleIfNeeded(board: board, chapter: chapter, now: now)
        rescueLoneFinaleIfStuck(board: board, chapter: chapter, now: now)
    }

    /// Keep a replaceable route for clearing a stuck board if only the finale remains.
    mutating func rescueLoneFinaleIfStuck(board: Board, chapter: Int, now: Date) {
        if orders.count == 1, let finale = orders.first, finale.isFinale,
           board.isStuck, !finale.isReady(on: board) {
            issue(slot: 0, board: board, chapter: chapter, now: now, freeWithFullStorage: true)
        }
    }

    mutating func issueFinaleIfNeeded(board: Board, chapter: Int, now: Date) {
        guard chapter == 7, !finaleDelivered, !orders.contains(where: \.isFinale),
              let stairs = projects.buildings(chapter: chapter).first(where: { $0.id == Building.lighthouseStairs }),
              stairs.isUnlocked, stairs.finishes,
              let index = orders.lastIndex(where: { !$0.isDaily && $0.libraryStory != true && $0.kitchenOutputID == nil })
                ?? orders.lastIndex(where: { !$0.isDaily && $0.libraryStory != true })
                ?? orders.lastIndex(where: { $0.libraryStory != true }) else { return }
        let active = board.generatorChains
        let chains = ItemChain.allCases.filter { active.contains($0) }
        let producers = chains.count >= 3 ? chains : ItemChain.allCases
        let chain = producers[nextID % producers.count]
        let first = (6...8).map { Item(chain: chain, level: $0) }.first { board.count(of: $0) > 0 }
            ?? Item(chain: chain, level: 6)
        nextID += 1
        orders[index] = SupplyOrder(id: nextID, item: first, additionalItems: [.lighthouseEmber],
                                    isDaily: false, freeReplacementAt: now, visitor: .oldlumen, isFinale: true)
    }

    mutating func recordCooldownAd(_ outcome: AdRewardOutcome, now: Date) -> Bool {
        guard case .rewarded(let token) = outcome, !token.isEmpty, !hasClaimedAdReward(token) else { return false }
        resetDailyCountersIfNeeded(now: now)
        guard cooldownAdSkipsRemaining > 0 else { return false }
        cooldownAdSkips = (cooldownAdSkips ?? 0) + 1
        rememberAdToken(token)
        return true
    }

    mutating func completeChapter() {
        darkMatter += 30
    }

    public func isEnergyPurchaseResetDue(now: Date) -> Bool {
        now >= (nextEnergyPurchaseReset ?? nextReset)
    }

    mutating func refreshEnergyPurchases(now: Date) {
        migrateResetSchedule(now: now)
        guard isEnergyPurchaseResetDue(now: now) else { return }
        paidEnergyRefills = nil
        energyBoxesPurchased = nil
        nextEnergyPurchaseReset = Self.nextReset(after: now)
    }

    func energyPurchaseQuote(
        _ product: EnergyPurchaseQuote.Product, block: EnergyRefillBlock?
    ) -> EnergyPurchaseQuote {
        let count = max((product == .refill ? paidEnergyRefills : energyBoxesPurchased) ?? 0, 0)
        let cost = 10 << min(count, 3)
        return EnergyPurchaseQuote(
            product: product, cost: cost, usedToday: count, nextReset: nextEnergyPurchaseReset ?? nextReset,
            block: block ?? purchaseBalanceBlock(cost: cost, count: count)
        )
    }

    private func purchaseBalanceBlock(cost: Int, count: Int) -> EnergyRefillBlock? {
        if count == .max { return .limitReached }
        return darkMatter < cost ? .notEnoughDarkMatter : nil
    }

    mutating func recordEnergyPurchase(_ quote: EnergyPurchaseQuote) {
        let count = quote.usedToday + 1
        darkMatter -= quote.cost
        switch quote.product {
        case .refill: paidEnergyRefills = count
        case .box: energyBoxesPurchased = count
        }
    }

    /** 검증을 마친 무료 충전의 횟수만 기록한다 */
    mutating func recordFreeEnergyRefill(_ source: EnergyRefillSource, adToken: String? = nil) {
        switch source {
        case .darkMatter: return
        case .ad: adEnergyRefills = (adEnergyRefills ?? 0) + 1
        case .supply: supplyEnergyRefills = (supplyEnergyRefills ?? 0) + 1
        }
        if let adToken { rememberAdToken(adToken) }
    }

    private mutating func rememberAdToken(_ token: String) {
        var claimed = claimedAdRewards ?? []
        claimed.append(token)
        claimedAdRewards = Array(claimed.suffix(Self.claimedAdRewardMemory))
    }

    mutating func build(_ building: Building, finishTutorialGate: Bool = false) -> Bool {
        guard building.isUnlocked, let cost = building.cost, spendCredits(cost) else { return false }
        var progress = projects
        progress.advance(building, finishTutorialGate: finishTutorialGate)
        construction = progress
        return true
    }

    func canPay(_ price: StoragePrice) -> Bool {
        (price.currency == .credits ? credits : darkMatter) >= price.amount
    }

    mutating func pay(_ price: StoragePrice) -> Bool {
        guard canPay(price) else { return false }
        switch price.currency {
        case .credits: credits -= price.amount
        case .darkMatter: darkMatter -= price.amount
        }
        return true
    }

    /** 잔액이 모자라거나 살 수 없는 상품이면 false (버튼을 회색으로) */
    public func canBuy(_ item: CosmeticItem) -> Bool {
        guard let price = item.price, !wardrobe.owns(item.id) else { return false }
        return canPay(price)
    }

    /// 확인창에서 보여 준 가격(quoted)으로만 산다. 실패하면 재화를 그대로 둔다.
    mutating func buyCosmetic(_ id: String, quoted: StoragePrice) -> CosmeticPurchaseResult {
        guard let item = CosmeticCatalog.item(id), let price = item.price else { return .notForSale }
        guard !wardrobe.owns(id) else { return .alreadyOwned }
        guard price == quoted else { return .priceChanged }
        guard pay(price) else { return .notEnough }
        grantCosmetic(id)
        return .purchased
    }

    mutating func grantCosmetic(_ id: String) {
        var updated = wardrobe
        updated.add(id)
        wardrobeState = updated
    }

    mutating func equipCosmetic(_ id: String) -> Bool {
        var updated = wardrobe
        guard updated.equip(id) else { return false }
        wardrobeState = updated
        return true
    }

    private mutating func spendCredits(_ amount: Int) -> Bool {
        guard amount >= 0, credits >= amount else { return false }
        credits -= amount
        return true
    }

    mutating func markProcessingStarted(for output: ProcessedItem) {
        for index in orders.indices where orders[index].processedItem == output {
            orders[index].processingStarted = true
        }
    }

    mutating func markProcessingStarted(forKitchen outputID: String) {
        for index in orders.indices where orders[index].kitchenOutputID == outputID {
            orders[index].processingStarted = true
        }
    }

    func replacementCost(id: Int, board: Board, now: Date, processingInUse: Bool) -> Int? {
        guard let order = orders.first(where: { $0.id == id }), !order.isFinale else { return nil }
        // 음료 주문도 기존 가공 주문처럼 마지막 한 건·미시작·동일 작업 없음·완제품 없음일 때만 무료 교체한다.
        if let drink = order.kitchenOutputID, let cell = order.kitchenCell {
            guard orders.count == 1, order.processingStarted != true, !processingInUse,
                  !BoardLayout.allPositions.contains(where: { board[$0] == cell }),
                  KitchenInputs.supportedOutputIDs.contains(drink) else { return nil }
            return 0
        }
        guard let output = order.processedItem else { return order.replacementCost(at: now) }
        guard orders.count == 1, order.processingStarted != true, !processingInUse,
              board.count(of: output) == 0 else { return nil }
        return 0
    }

    mutating func replace(
        id: Int, board: Board, storageFull: Bool, chapter: Int, now: Date, maxCost: Int, processingInUse: Bool = false
    ) -> Bool {
        guard let slot = orders.firstIndex(where: { $0.id == id }),
              let price = replacementCost(id: id, board: board, now: now, processingInUse: processingInUse),
              price <= maxCost, spendCredits(price) else { return false }
        // 후반 묶음에서 쉬운 주문이 모두 끝났으면 남은 카드도 무료 교체로 낮출 수 있다.
        let easyLevel = chapter >= 7 ? 5 : orderLevels(chapter: chapter).lowerBound
        let easyValue = 1 << easyLevel // 쉬운 주문 두 품목의 1단계 생산량
        let easierTail = price == 0 && chapter >= 6 && orders.count <= 2 && !board.isStuck
            && orders.indices.allSatisfy {
                !orders[$0].isReady(on: board) && ($0 == slot || orders[$0].value > easyValue)
            }
        issue(slot: batch?.slots[slot] ?? slot, replacing: slot, board: board,
              chapter: chapter, now: now, isDaily: orders[slot].isDaily,
              freeWithFullStorage: price == 0 && storageFull,
              easierTail: easierTail || orders[slot].processedItem != nil
                  || orders[slot].kitchenOutputID != nil)
        return true
    }

    mutating func fulfill(id: Int, board: inout Board, chapter: Int, now: Date, kitchen: KitchenOrderContext? = nil) -> Delivery? {
        guard let slot = orders.firstIndex(where: { $0.id == id }) else { return nil }
        let order = orders[slot]
        guard let positions = order.positions(on: board) else { return nil }
        let reward = self.reward(for: order, at: now)
        for position in positions { board[position] = .empty }
        var change: AffinityChange?
        if affinityUnlocked {
            let species = order.guest
            var updated = affinity
            let before = updated.hearts(species)
            let wasResident = isResident(species)
            updated.add(species)
            guestAffinity = updated
            change = AffinityChange(species: species, heartsBefore: before, heartsAfter: updated.hearts(species),
                                    movedIn: !wasResident && isResident(species))
        }
        if order.isFinale { deliveredFinale = true }
        if order.isDaily { dailyCompleted += 1 }
        deliveries += 1
        experience += reward.experience
        var earnedCredits = reward.credits
        var earnedMatter = reward.darkMatter
        let originalLevel = level
        while experience >= experiencePerLevel {
            experience -= experiencePerLevel
            attainedLevel = level + 1
            earnedCredits += level * 50
            earnedMatter += 5
        }
        batch?.completed += 1
        batch?.earnedCredits += reward.credits
        orders.remove(at: slot)
        batch?.slots.remove(at: slot)
        displaySlots = displaySlots?.filter { $0 != slot }.map { $0 > slot ? $0 - 1 : $0 }

        var completion: OrderBatchCompletion?
        if orders.isEmpty {
            let progress = orderBatch
            let bonus = max(1, progress.earnedCredits / 10)
            let result = OrderBatchCompletion(number: progress.number, total: progress.total,
                                              earnedCredits: progress.earnedCredits, bonusCredits: bonus)
            lastCompletedOrderBatch = result
            completion = result
            earnedCredits += bonus
            batch = nil
            displaySlots = nil
            prepareOrderBatch(board: board, chapter: chapter, now: now, kitchen: kitchen)
        }
        updateDailyOrder(board: board, chapter: chapter, now: now)
        grantCredits(earnedCredits)
        darkMatter += earnedMatter
        return Delivery(positions: positions, order: order, reward: reward,
                        newLevel: level == originalLevel ? nil : level,
                        credits: earnedCredits, darkMatter: earnedMatter, affinity: change,
                        completedOrderBatch: completion)
    }
}

extension StationProgress {
    mutating func credit(_ reward: CapsuleReward) {
        switch reward {
        case .credits(let amount): grantCredits(amount)
        case .darkMatter(let amount): darkMatter += amount
        case .energy: break // 에너지는 MergeGame이 관리한다.
        }
    }
}
