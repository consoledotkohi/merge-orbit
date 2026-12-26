import Foundation

/** 드래그 결과 */
public enum DragResult: Equatable, Sendable {
    /** 합쳐짐. clearedScrap = 잠금이 풀린 결과 칸 또는 기존 고철이 치워진 칸 */
    case merged(into: Cell, at: BoardPosition, clearedScrap: [BoardPosition])
    case moved
    case swapped
    case stagedForProcessing
    /** 아무 일도 없음 (같은 칸, 빈칸/고철을 잡음, 고철 위에 놓음) */
    case none
}

/** 생성기 탭 결과 */
public enum ProduceResult: Equatable, Sendable {
    case produced(Item, at: BoardPosition)
    case notEnoughEnergy
    case boardFull
    case notAGenerator
}

/** 셀 반환 생성기 탭 결과. 신규 생산품도 담을 수 있다 */
public enum CellProduceResult: Equatable, Sendable {
    case produced(Cell, at: BoardPosition)
    case notEnoughEnergy
    case boardFull
    case notAGenerator
}

public struct GeneratorPurchaseQuote: Equatable, Sendable {
    public let generator: Generator
    public let price: StoragePrice
    public var targetLevel: Int { generator.level + 1 }
}

public enum GeneratorPurchaseFailure: Error, Equatable, Sendable {
    case marketLocked
    case chainNotOwned
    case observatoryLocked
    case maximumLevel
    case mergePartnerAlreadyOwned
    case boardFull
    case insufficientCredits(required: Int)
    case quoteChanged
}

/** 보관함 결과 */
public enum StorageResult: Equatable, Sendable {
    case success
    case storageFull
    case notStorable
    case boardFull
    case invalidSlot
}

/** 머지 화면의 게임 상태와 규칙 */
public struct MergeGame: Codable, Sendable {
    public static let defaultStorageCapacity = 4

    // Unmarked saves predate the reader floor. Never silently normalize a newer format.
    public static let readerVersion = 2
    private var minimumReaderVersion = Self.readerVersion

    // Piece IDs belong to a running board. Never encode or accept an undo from a save.
    private enum CodingKeys: String, CodingKey {
        case minimumReaderVersion, board, energy, multiplier, storage, storageOrigins, storageCapacity, chapter, station
        case tutorialDropsRemaining, guidedStart, lastRevealedMaterial, lockHistory, pendingItemRewards, lastItemRewardID
        case pendingSpecials, discovered, starlightSlots, upgrades, processing, preparedProcessing
        case processingMachines, catalogRewardClaims, catalogDiscoveryState, seasonPassState, previousSeasonPasses
    }

    public struct SaleReceipt: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public let position: BoardPosition
        public let pieceID: Int
        public let cell: Cell
        public let price: Int
        fileprivate let balance: Int
    }

    public private(set) var lastSale: SaleReceipt?

    public private(set) var board: Board {
        didSet { if lastSale != nil && board != oldValue { lastSale = nil } }
    }
    public private(set) var energy: Energy {
        didSet { if lastSale != nil && energy.current != oldValue.current { lastSale = nil } }
    }
    public private(set) var multiplier: EnergyMultiplier
    public private(set) var storage: [Item] {
        didSet { if lastSale != nil && storage != oldValue { lastSale = nil } }
    }
    private var storageOrigins: [BoardPosition?]?
    public private(set) var storageCapacity: Int
    public private(set) var chapter: Int
    public private(set) var station: StationProgress {
        didSet { if lastSale != nil && station != oldValue { lastSale = nil } }
    }
    private var tutorialDropsRemaining: Int?
    private var guidedStart: Bool?
    var lastRevealedMaterial: Cell?
    var lockHistory: LockHistory?
    public var guidesGate: Bool {
        guidedStart == true && chapter == 1 && buildings.first?.stage == 0
    }
    public var guidesGreenhouse: Bool {
        guidedStart == true && chapter == 1 && station.projects.completed(Building.dockingGate)
            && buildings.contains { $0.id == 12 && $0.stage == 0 }
    }
    public private(set) var pendingItemRewards: [PendingItemReward] = [] {
        didSet { if lastSale != nil && pendingItemRewards != oldValue { lastSale = nil } }
    }
    private var lastItemRewardID = 0
    /// 별빛 렌즈 대기열. 상자와 캡슐은 아이템 카드에서 수령한다.
    public private(set) var pendingSpecials: [SpecialGenerator] = [] {
        didSet { if lastSale != nil && pendingSpecials != oldValue { lastSale = nil } }
    }
    /** 처음 만들어 본 아이템 (도감) */
    public private(set) var discovered: Set<Item>
    public static let starlightSlotCount = 3
    public private(set) var starlightSlots: [StarlightFusion?] = Array(repeating: nil, count: starlightSlotCount) {
        didSet { if lastSale != nil && starlightSlots != oldValue { lastSale = nil } }
    }
    private var upgrades = GameUpgrades()
    private var processing = Processing() {
        didSet { if lastSale != nil && processing != oldValue { lastSale = nil } }
    }
    private var preparedProcessing: [String: [Cell]] = [:] {
        didSet { if lastSale != nil && preparedProcessing != oldValue { lastSale = nil } }
    }
    private var processingMachines: [String: Processing] = [:] {
        didSet { if lastSale != nil && processingMachines != oldValue { lastSale = nil } }
    }
    private var catalogRewardClaims = CatalogRewardClaims()
    private var catalogDiscoveryState = CatalogDiscoveryState()
    /** 이전 저장에는 없다. 처음 불러온 시각을 시즌 1 시작으로 둔다 */
    private(set) var seasonPassState: SeasonPass?
    public var recordedSeasonPass: SeasonPass? { seasonPassState }
    public private(set) var previousSeasonPasses: [SeasonPass] = []
    /** 시즌 패스. 시작 전이면 지금 시작한 것으로 본다 (포인트 0) */
    public var seasonPass: SeasonPass { seasonPassState ?? SeasonPass(startedAt: energy.lastRegenAt) }

    public init(
        board: Board = .chapterOneStart(),
        energy: Energy,
        chapter: Int = 1,
        storageCapacity: Int = MergeGame.defaultStorageCapacity,
        confirmedSeasonStartsAt: Date? = nil
    ) {
        self.board = board
        self.energy = energy
        self.multiplier = .x1
        self.storage = []
        self.storageCapacity = storageCapacity
        self.chapter = chapter
        self.station = StationProgress(board: board, chapter: chapter, now: energy.lastRegenAt)
        self.discovered = []
        startSeasonIfNeeded(now: energy.lastRegenAt, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
    }

    public static func newGame(now: Date, guided: Bool = false, confirmedSeasonStartsAt: Date? = nil) -> MergeGame {
        var game = MergeGame(energy: Energy(now: now), confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        if guided {
            game.guidedStart = true
            game.board = .guidedStart()
        }
        game.tutorialDropsRemaining = 4
        return game
    }

    // MARK: 드래그

    mutating func revealLocks(from: BoardPosition, to: BoardPosition, merged: Cell,
                              usable: (Cell) -> Bool = { _ in true }) -> Bool {
        guard BoardLayout.contains(from), BoardLayout.contains(to), board[to].lockRequirement != nil,
              Self.merge(board[from], board[to]) == merged else { return false }
        var draft = self
        draft.refreshLockHistory(revealing: true, usable: usable)
        draft.board[from] = .empty
        draft.board[to] = merged
        for position in Board.neighbors(of: to) where draft.board[position] == .sealed {
            guard let material = draft.newLock(at: position, avoiding: draft.lastRevealedMaterial, usable: usable)
            else { return false }
            draft.board[position] = material
            draft.lastRevealedMaterial = material
            draft.lockHistory?.record(material)
        }
        self = draft
        return true
    }

    /** from 칸을 to 칸에 놓기: 같으면 합치기, 다르면 자리 바꾸기, 빈칸이면 이동 */
    @discardableResult
    public mutating func drag(from: BoardPosition, to: BoardPosition) -> DragResult {
        guard from != to, BoardLayout.contains(from), BoardLayout.contains(to) else { return .none }
        let source = board[from]
        let target = board[to]
        guard source.isMovable else { return .none }

        if case .processingMachine(let machine) = target {
            switch source {
            case .item, .processed, .converted, .kitchen:
                return loadProcessingIngredient(from: from, expected: source, on: machine) ? .stagedForProcessing : .none
            default: break
            }
        }

        if let merged = Self.merge(source, target) {
            var cleared: [BoardPosition] = []
            if target.lockRequirement != nil {
                // Resolve the entire reveal before committing. A save with no usable producer
                // must not lose a source or leave an unreachable seal behind.
                guard revealLocks(from: from, to: to, merged: merged) else { return .none }
                cleared.append(to)
            } else {
                board[from] = .empty
                board[to] = merged
            }
            recordCatalogDiscovery(merged)
            defer { placePendingProducers() }
            if !cleared.isEmpty {
                return .merged(into: merged, at: to, clearedScrap: cleared)
            } else if case .energyPiece = merged {
                // 기존 저장의 에너지 조각은 고철을 치우지 않는다.
            } else {
                cleared = Board.neighbors(of: to).filter { board[$0] == .scrap }
                for position in cleared { board[position] = .empty }
            }
            return .merged(into: merged, at: to, clearedScrap: cleared)
        }

        switch target {
        case .empty:
            board[to] = source
            board[from] = .empty
            return .moved
        case .item, .processed, .processingMachine, .generator, .ranch, .mill, .special, .energyBox, .energyPiece, .converted, .kitchen:
            board[to] = source
            board[from] = target
            return .swapped
        case .scrap, .sealed, .locked, .lockedKitchen:
            return .none
        }
    }

    /**
     더블터치 변환: 유효한 칸의 현재 내용이 `expected`와 같을 때만 제자리에서 가공 재료로 바꾼다.
     에너지는 성공 1회에 1만 쓰고(배수 무관), 실패하면 보드와 에너지는 그대로다.
     에너지 부족 판정에서만 기존 자연 회복 계산이 반영된다.
     */
    public mutating func doubleTouch(
        at position: BoardPosition, expected: Cell, now: Date
    ) -> DoubleTouchConversionResult {
        guard BoardLayout.contains(position) else { return .invalidPosition }
        let current = board[position]
        guard current == expected else { return .staleInput }
        if case .converted = current { return .alreadyConverted }
        guard let result = current.doubleTouchResult else { return .notConvertible }
        guard energy.spend(DoubleTouchConversion.energyCost, now: now) else { return .notEnoughEnergy }
        board[position] = .converted(result)
        recordCatalogDiscovery(.converted(result))
        return .converted(from: current, to: result, at: position)
    }

    /** 두 칸을 합친 결과. 합칠 수 없으면 nil */
    public static func merge(_ a: Cell, _ b: Cell) -> Cell? {
        if let material = b.lockRequirement {
            guard a == material else { return nil }
            if case .kitchen(let item) = material, !item.isLockMaterial { return nil }
            return merge(a, material)
        }
        // 수경 농장 채소·과일은 열린 단계 규칙이 먼저 판정한다. 막힌 칸은 기존 합치기로 우회하지 않는다.
        switch HydroFarmStages.mergeOutcome(a, b, availableArtKeys: HydroFarmStages.bundledArtKeys) {
        case .merged(let cell):
            return cell
        case .blocked:
            return nil
        case .notApplicable:
            break
        }
        return switch (a, b) {
        case (.energyPiece(let x), .energyPiece(let y)) where x == y:
            x.merged.map(Cell.energyPiece)
        case (.item(let x), .item(let y))
            where x == y && x.isMaxLevel
                && (x.chain == .cometTank || x.chain == .sporeFarm || x.chain == .cargoDock
                    || x.chain == .plasma || x.chain == .relic):
            // 음료·버섯·물류·전력·유물의 마지막 기존 Item에서 카탈로그의 다음 생산품으로 이어진다.
            ProductionCatalog.id(forLegacy: x)
                .flatMap { BoardIngredient(key: $0)?.mergedResult }
                .flatMap(Cell.init(ingredient:))
        case (.item(let x), .item(let y)) where x == y:
            x.merged.map(Cell.item)
        case (.converted(let x), .converted(let y)):
            IngredientConversion.merge(x, y).map(Cell.converted)
        case (.kitchen(let x), .kitchen(let y)) where x == y:
            x.mergedCell
        case (.special(let x), .special(let y)):
            x.merged(with: y).map(Cell.special)
        case (.generator(let x), .generator(let y)) where x == y:
            x.merged.map(Cell.generator)
        default:
            nil
        }
    }

    // MARK: 생성기

    /// 보드에서 해당 체인의 최고 레벨 생성기와 합칠 짝을 견적 낸다.
    public func generatorPurchaseQuote(for chain: ItemChain) -> Result<GeneratorPurchaseQuote, GeneratorPurchaseFailure> {
        generatorPurchaseOffer(for: chain).map { $0.quote }
    }

    /// 현재 보드와 견적을 다시 확인하고 합칠 짝을 보드에 배치한다.
    public mutating func buyGenerator(quoted: GeneratorPurchaseQuote) -> Result<BoardPosition, GeneratorPurchaseFailure> {
        switch generatorPurchaseOffer(for: quoted.generator.chain) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let offer):
            guard offer.quote == quoted else { return .failure(.quoteChanged) }
            guard station.pay(offer.quote.price) else {
                return .failure(.insufficientCredits(required: offer.quote.price.amount))
            }
            board[offer.destination] = .generator(offer.quote.generator)
            return .success(offer.destination)
        }
    }

    private func generatorPurchaseOffer(
        for chain: ItemChain, requiresPayment: Bool = true
    ) -> Result<(quote: GeneratorPurchaseQuote, source: BoardPosition, destination: BoardPosition), GeneratorPurchaseFailure> {
        guard station.projects.completed(Building.penguinMarket) else { return .failure(.marketLocked) }
        let owned = BoardLayout.allPositions.compactMap { position -> (generator: Generator, position: BoardPosition)? in
            guard case .generator(let generator) = board[position], generator.chain == chain else { return nil }
            return (generator, position)
        }
        guard let highest = owned.max(by: { $0.generator.level < $1.generator.level }) else {
            return .failure(.chainNotOwned)
        }
        let credits: Int
        switch highest.generator.level {
        case 1: credits = 800
        case 2: credits = 2_000
        case 3: credits = 5_000
        case 4:
            guard station.projects.completed(Building.stormObservatory) else { return .failure(.observatoryLocked) }
            credits = 12_000
        default:
            return .failure(.maximumLevel)
        }
        guard !owned.contains(where: { $0.position != highest.position && $0.generator == highest.generator }) else {
            return .failure(.mergePartnerAlreadyOwned)
        }
        guard let destination = board.nearestEmpty(to: highest.position) else { return .failure(.boardFull) }
        let price = StoragePrice.credits(credits)
        guard !requiresPayment || station.canPay(price) else { return .failure(.insufficientCredits(required: credits)) }
        return .success((GeneratorPurchaseQuote(generator: highest.generator, price: price), highest.position, destination))
    }

    public var freeGeneratorTarget: ItemChain? { upgrades.target?.chain }
    public var freeGeneratorCompletedOrders: Int {
        guard let target = upgrades.target, highestGeneratorLevel(for: target.chain) == target.level else { return 0 }
        return target.completedOrders
    }

    @discardableResult
    public mutating func selectFreeGeneratorTarget(_ chain: ItemChain) -> Bool {
        guard ItemChain.allCases.contains(chain), station.projects.completed(Building.penguinMarket),
              let level = highestGeneratorLevel(for: chain),
              GameUpgrades.partnerRequirement(for: level) != nil,
              level != 4 || station.projects.completed(Building.stormObservatory),
              !upgrades.partnerClaimed(chain, level: level) else { return false }
        if upgrades.target?.chain != chain || upgrades.target?.level != level {
            upgrades.target = .init(chain: chain, level: level)
        }
        return true
    }

    public func freeGeneratorPartnerQuote() -> FreeGeneratorPartnerQuote? {
        guard let target = upgrades.target,
              !upgrades.partnerClaimed(target.chain, level: target.level),
              let requirement = GameUpgrades.partnerRequirement(for: target.level),
              target.completedOrders == requirement,
              case .success(let offer) = generatorPurchaseOffer(for: target.chain, requiresPayment: false),
              offer.quote.generator.level == target.level else { return nil }
        return .init(generator: offer.quote.generator, source: offer.source, destination: offer.destination)
    }

    public mutating func claimFreeGeneratorPartner(_ quote: FreeGeneratorPartnerQuote) -> BoardPosition? {
        guard freeGeneratorPartnerQuote() == quote else { return nil }
        board[quote.destination] = .generator(quote.generator)
        upgrades.claimPartner(quote.generator)
        return quote.destination
    }

    private func highestGeneratorLevel(for chain: ItemChain) -> Int? {
        BoardLayout.allPositions.compactMap { position -> Int? in
            guard case .generator(let generator) = board[position], generator.chain == chain else { return nil }
            return generator.level
        }.max()
    }

    private mutating func recordGeneratorOrder(_ order: SupplyOrder) {
        guard order.countsTowardFreeGeneratorPartner,
              let chain = upgrades.target?.chain, selectFreeGeneratorTarget(chain),
              let target = upgrades.target,
              let requirement = GameUpgrades.partnerRequirement(for: target.level),
              target.completedOrders < requirement else { return }
        upgrades.target?.completedOrders += 1
    }

    public var availableMultipliers: [EnergyMultiplier] {
        EnergyMultiplier.unlocked(in: station.projects)
    }

    public mutating func cycleMultiplier() {
        multiplier = multiplier.next(in: availableMultipliers)
    }

    /** 기본 생성기 탭: 같은 아이템 옆의 빈칸에 우선 생산. 기존 `Item` 결과와 난수 순서를 그대로 유지한다 */
    public mutating func tapGenerator<R: RandomNumberGenerator>(
        at position: BoardPosition,
        now: Date,
        using rng: inout R
    ) -> ProduceResult {
        switch produce(at: position, now: now, usesNewProductionLines: false, using: &rng) {
        case .produced(.item(let item), let target): .produced(item, at: target)
        // 기존 API는 Item 생산만 지원한다.
        case .produced: .notAGenerator
        case .notEnoughEnergy: .notEnoughEnergy
        case .boardFull: .boardFull
        case .notAGenerator: .notAGenerator
        }
    }

    /**
     수경 농장은 첫 주문 묶음 이후부터 채소·과일을, 별빛 목장은 매번 조류·육류를 고른다.
     얼음 혜성 탱크는 해금 장부터 생산할 때마다 음료·아이스크림을 고른다.
     포자 농장은 해금 장부터 생산할 때마다 버섯·만두를 고른다.
     보드가 가득 찼거나 에너지가 부족하면 생산 비용이나 난수를 소비하지 않는다.
     */
    public mutating func tapGeneratorCell<R: RandomNumberGenerator>(
        at position: BoardPosition,
        now: Date,
        using rng: inout R
    ) -> CellProduceResult {
        produce(at: position, now: now, usesNewProductionLines: true, using: &rng)
    }

    public mutating func tapGeneratorCell(at position: BoardPosition, now: Date) -> CellProduceResult {
        var rng = SystemRandomNumberGenerator()
        return tapGeneratorCell(at: position, now: now, using: &rng)
    }

    /** 수경 농장 첫 주문 묶음 여부. 묶음 번호와 장 진행을 함께 대조한다 */
    private var isFirstOrderBatch: Bool {
        chapter == 1 && station.orderBatch.number == 1
    }

    /// 추가 단계 판정 뒤, 여러 계열을 생산하는 경우에만 계열을 고른다.
    private mutating func produce<R: RandomNumberGenerator>(
        at position: BoardPosition,
        now: Date,
        usesNewProductionLines: Bool,
        using rng: inout R
    ) -> CellProduceResult {
        guard BoardLayout.contains(position) else { return .notAGenerator }
        let generator: Generator?
        var isMill = false
        switch board[position] {
        case .generator(let source):
            generator = source
        case .ranch where usesNewProductionLines:
            generator = nil
        case .mill where usesNewProductionLines && isMillUnlocked:
            // 정원 완공 전에는 목장과 달리 에너지·난수를 쓰지 않고 생산기가 아닌 칸으로 본다.
            generator = nil
            isMill = true
        default:
            return .notAGenerator
        }
        guard let fallback = board.nearestEmpty(to: position) else { return .boardFull }
        var updatedEnergy = energy
        guard updatedEnergy.spend(multiplier.energyCost, now: now) else {
            // 기존 생성기는 에너지 부족 판정 때 자연 회복을 반영한다.
            if generator != nil { energy = updatedEnergy }
            return .notEnoughEnergy
        }

        var level = multiplier.baseLevel
        let generatorLevel = generator?.level ?? 1
        let chance = multiplier.bonusChance(generatorLevel: generatorLevel)
        let tutorialRemaining = tutorialDropsRemaining ?? 0
        if tutorialRemaining <= 0, Double.random(in: 0..<1, using: &rng) < chance {
            level += 1
        }

        let cell: Cell
        if let generator {
            let item = Item(chain: generator.chain, level: min(level, generator.chain.maximumLevel))
            if usesNewProductionLines, generator.chain == .hydrofarm, !isFirstOrderBatch,
               let result = HydroFarmProduction.produce(
                   stage: min(level, ProductionLine.maximumLevel), isFirstBatch: false, using: &rng) {
                cell = result.cell
            } else if usesNewProductionLines, generator.chain == .cometTank,
                      chapter >= generator.chain.unlockChapter {
                let line = CometTankProduction.chooseLine(using: &rng)
                guard let output = Cell(ingredientID: "\(line.rawValue)-\(item.level)") else {
                    return .notAGenerator
                }
                cell = output
            } else if usesNewProductionLines, generator.chain == .sporeFarm,
                      chapter >= generator.chain.unlockChapter {
                let line = SporeFarmProduction.chooseLine(chapter: chapter, using: &rng)
                guard let output = Cell(ingredientID: "\(line.rawValue)-\(item.level)") else {
                    return .notAGenerator
                }
                cell = output
            } else {
                cell = .item(item)
            }
        } else {
            let line: ProductionLine
            if isMill {
                guard let chosen = MillProduction.chooseLine(for: self, using: &rng) else { return .notAGenerator }
                line = chosen
            } else {
                line = (rng.next() & 1) == 0 ? .poultry : .meat
            }
            let stage = min(level, ProductionLine.maximumLevel)
            guard let output = Cell(ingredientID: "\(line.rawValue)-\(stage)") else {
                return .notAGenerator
            }
            cell = output
        }
        energy = updatedEnergy
        if tutorialRemaining > 0 { tutorialDropsRemaining = tutorialRemaining - 1 }
        let target = board.nearestEmpty(adjacentTo: cell, toward: position) ?? fallback
        board[target] = cell
        recordCatalogDiscovery(cell)
        return .produced(cell, at: target)
    }

    public mutating func tapGenerator(at position: BoardPosition, now: Date) -> ProduceResult {
        var rng = SystemRandomNumberGenerator()
        return tapGenerator(at: position, now: now, using: &rng)
    }

    public mutating func regenerateEnergy(now: Date) {
        energy.regenerate(now: now)
    }

    // MARK: O1 에너지 충전

    /** 지금 상태 그대로 다이아 충전이 가능한지 (이전 API 호환) */
    public var canRefillEnergy: Bool {
        immediateEnergyQuote.isAvailable
    }

    /** now 시점의 회복과 05시 갱신을 반영했다고 보고 수단별 상태를 계산한다. 상태는 바꾸지 않는다 */
    public func energyRefillStatus(
        _ source: EnergyRefillSource, now: Date, adsAvailable: Bool, supplyVerified: Bool
    ) -> EnergyRefillStatus {
        var preview = self
        preview.energy.regenerate(now: now)
        if source == .darkMatter {
            preview.station.refreshEnergyPurchases(now: now)
        } else {
            preview.station.resetDailyCountersIfNeeded(now: now)
        }
        let block = preview.refillBlock(source, adsAvailable: adsAvailable, supplyVerified: supplyVerified)
        let quote = source == .darkMatter ? preview.immediateEnergyQuote : nil
        return EnergyRefillStatus(
            source: source,
            amount: source.amount,
            cost: quote?.cost ?? 0,
            remaining: preview.station.energyRefillsRemaining(source),
            quote: quote,
            block: quote?.block ?? block
        )
    }

    private var immediateEnergyQuote: EnergyPurchaseQuote {
        let block = refillBlock(.darkMatter, adsAvailable: false, supplyVerified: false)
        return station.energyPurchaseQuote(.refill, block: block)
    }

    private func refillBlock(_ source: EnergyRefillSource, adsAvailable: Bool, supplyVerified: Bool) -> EnergyRefillBlock? {
        if source == .ad && !adsAvailable { return .adUnavailable }
        if source == .supply && !supplyVerified { return .notEligible }
        if station.energyRefillsRemaining(source) <= 0 { return .limitReached }
        if source.amount > Int.max - energy.current { return .energyTooHigh }
        return nil
    }

    /// 자연 회복과 날짜 갱신을 반영한 상태에서 검증하고, 충전에 성공할 때 함께 기록한다.
    public mutating func refillEnergy(
        _ source: EnergyRefillSource, now: Date, authorization: EnergyRefillAuthorization
    ) -> Result<EnergyRefillResult, EnergyRefillBlock> {
        var updated = self
        let result = updated.applyEnergyRefill(source, now: now, authorization: authorization)
        if case .success = result { self = updated }
        return result
    }

    private mutating func applyEnergyRefill(
        _ source: EnergyRefillSource, now: Date, authorization: EnergyRefillAuthorization
    ) -> Result<EnergyRefillResult, EnergyRefillBlock> {
        if source == .darkMatter {
            station.refreshEnergyPurchases(now: now)
        } else {
            refreshDay(now: now)
        }
        energy.regenerate(now: now)
        var paidQuote: EnergyPurchaseQuote?
        var adToken: String?
        switch (source, authorization) {
        case (.darkMatter, .darkMatter(let maxCost)):
            let current = immediateEnergyQuote
            if let block = current.block { return .failure(block) }
            guard current.cost <= maxCost else { return .failure(.costChanged) }
            paidQuote = current
        case (.darkMatter, .darkMatterQuote(let quoted)):
            let current = immediateEnergyQuote
            guard quoted.matches(current) else { return .failure(.costChanged) }
            if let block = current.block { return .failure(block) }
            paidQuote = current
        case (.ad, .adReward(let token)):
            guard !token.isEmpty else { return .failure(.adUnavailable) }
            guard !station.hasClaimedAdReward(token) else { return .failure(.duplicateReward) }
            if let block = refillBlock(source, adsAvailable: true, supplyVerified: false) { return .failure(block) }
            adToken = token
        case (.supply, .supply(let verified)):
            if let block = refillBlock(source, adsAvailable: false, supplyVerified: verified) { return .failure(block) }
        case (.ad, _):
            return .failure(.adUnavailable)
        case (.supply, _):
            return .failure(.notEligible)
        case (.darkMatter, _):
            return .failure(.costChanged)
        }
        let before = energy.current
        guard energy.grantExactly(source.amount, now: now) else { return .failure(.energyTooHigh) }
        if let paidQuote {
            station.recordEnergyPurchase(paidQuote)
        } else {
            station.recordFreeEnergyRefill(source, adToken: adToken)
        }
        return .success(EnergyRefillResult(
            source: source,
            amount: source.amount,
            energyBefore: before,
            energyAfter: energy.current,
            darkMatterSpent: paidQuote?.cost ?? 0,
            remaining: station.energyRefillsRemaining(source)
        ))
    }

    /** 현재 가격과 빈칸 여부를 확인한다. 상태는 바꾸지 않는다. */
    public func energyBoxPurchaseQuote(now: Date) -> EnergyPurchaseQuote {
        var preview = station
        preview.refreshEnergyPurchases(now: now)
        return preview.energyPurchaseQuote(.box, block: board.emptyCount == 0 ? .boardFull : nil)
    }

    public mutating func buyEnergyBox(
        quoted: EnergyPurchaseQuote, now: Date
    ) -> Result<BoardPosition, EnergyRefillBlock> {
        let current = energyBoxPurchaseQuote(now: now)
        guard quoted.matches(current) else { return .failure(.costChanged) }
        if let block = current.block { return .failure(block) }
        guard let position = BoardLayout.allPositions.first(where: { board[$0] == .empty }) else {
            return .failure(.boardFull)
        }
        station.refreshEnergyPurchases(now: now)
        station.recordEnergyPurchase(current)
        board[position] = .energyBox(EnergyBox())
        return .success(position)
    }

    public mutating func tapEnergyBox(at position: BoardPosition) -> EnergyBoxTapResult {
        guard BoardLayout.contains(position), case .energyBox(var box) = board[position] else {
            return .notAnEnergyBox
        }
        let target: BoardPosition
        if box.remainingDrops == 1 {
            target = position
        } else {
            guard let empty = board.nearestEmpty(to: position) else { return .boardFull }
            target = empty
        }
        let piece = box.takePiece()
        if target != position { board[position] = .energyBox(box) }
        board[target] = .energyPiece(piece)
        return .produced(piece, at: target)
    }

    public mutating func collectEnergyPiece(
        at position: BoardPosition, now: Date
    ) -> EnergyPieceCollectionResult {
        guard BoardLayout.contains(position), case .energyPiece(let piece) = board[position] else {
            return .notAnEnergyPiece
        }
        var updated = energy
        guard updated.grantExactly(piece.amount, now: now) else { return .capacityExceeded }
        energy = updated
        board[position] = .empty
        placePendingProducers()
        return .collected(piece.amount)
    }

    /** 광고 SDK 결과를 받아 지급한다. 취소나 미확인이면 아무것도 바꾸지 않는다 */
    public mutating func claimAdRefill(_ outcome: AdRewardOutcome, now: Date) -> Result<EnergyRefillResult, EnergyRefillBlock> {
        switch outcome {
        case .rewarded(let token): refillEnergy(.ad, now: now, authorization: .adReward(token: token))
        case .cancelled: .failure(.cancelled)
        case .unavailable: .failure(.adUnavailable)
        }
    }

    /** 앱 재개: 자리를 비운 동안의 회복(100까지)과 05시 갱신을 반영한다 */
    public mutating func resume(now: Date, confirmedSeasonStartsAt: Date? = nil) {
        energy.regenerate(now: now)
        starlightSlots = starlightSlots.map { $0?.normalized(at: now) }
        processing.update(at: now)
        for machine in Array(processingMachines.keys) {
            processingMachines[machine]?.update(at: now)
        }
        refreshDay(now: now)
        startSeasonIfNeeded(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
    }

    // MARK: 시즌 패스

    public func activeSeasonPass(now: Date, confirmedSeasonStartsAt: Date? = nil) -> SeasonPass? {
        SeasonSchedule(confirmedSeasonStartsAt: confirmedSeasonStartsAt)
            .activePass(current: seasonPassState, now: now)
    }

    /** 기존 저장을 이행하거나 시즌 진행 상태가 전환되면 true를 돌려준다 */
    @discardableResult
    public mutating func startSeasonIfNeeded(now: Date, confirmedSeasonStartsAt: Date? = nil) -> Bool {
        let next: SeasonPass?
        if confirmedSeasonStartsAt == nil, seasonPassState == nil {
            next = SeasonPass(startedAt: now)
        } else {
            next = activeSeasonPass(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        }
        guard let next, next != seasonPassState else { return false }
        if let current = seasonPassState, current.season != next.season {
            previousSeasonPasses.append(current)
        }
        seasonPassState = next
        return true
    }

    /** 무료 트랙 tier단계 보상 받기. 캡슐은 빈칸이 없으면 대기했다가 놓인다 */
    public mutating func claimSeasonReward(
        tier: Int, now: Date, season: Int? = nil, confirmedSeasonStartsAt: Date? = nil
    ) -> SeasonClaimResult {
        let requestedSeason = season ?? seasonPassState?.season
        startSeasonIfNeeded(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        let previousIndex = previousSeasonPasses.firstIndex { $0.season == requestedSeason }
        let target = previousIndex.map { previousSeasonPasses[$0] } ?? seasonPassState
        guard var pass = target, requestedSeason == nil || pass.season == requestedSeason else { return .notReached }
        guard !pass.isClaimed(tier) else { return .alreadyClaimed }
        guard pass.canClaim(tier), pass.info.freeTrack.indices.contains(tier - 1) else { return .notReached }
        let reward = pass.info.freeTrack[tier - 1]
        switch reward {
        case .credits(let amount): station.credit(.credits(amount))
        case .darkMatter(let amount): station.credit(.darkMatter(amount))
        case .energy(let amount): energy.add(amount, now: now)
        case .capsule(let level): grant(SpecialGenerator(kind: .capsule, level: level))
        case .cosmetic(let id): station.grantCosmetic(id)
        }
        pass.markClaimed(tier)
        if let previousIndex {
            previousSeasonPasses[previousIndex] = pass
        } else {
            seasonPassState = pass
        }
        return .claimed(reward)
    }


    /** 이전 API 호환: 다이아 +100 충전 */
    public mutating func refillEnergy(now: Date, maxCost: Int) -> Bool {
        if case .success = refillEnergy(.darkMatter, now: now, authorization: .darkMatter(maxCost: maxCost)) { return true }
        return false
    }

    // MARK: 꾸미기

    public mutating func buyCosmetic(id: String, quoted: StoragePrice) -> CosmeticPurchaseResult {
        station.buyCosmetic(id, quoted: quoted)
    }

    /** 보유한 의상, 페인트, 보드 테마로 갈아입는다 */
    public mutating func equipCosmetic(id: String) -> Bool {
        station.equipCosmetic(id)
    }

    public mutating func selectProfilePortrait(_ portrait: ProfilePortrait) -> Bool {
        station.selectProfilePortrait(portrait)
    }

    // MARK: 판매

    public static func salePrice(for cell: Cell) -> Int? {
        switch cell {
        case .item(let item) where item != .lighthouseEmber: return item.level
        case .kitchen(let item): return item.production?.level ?? 1
        case .converted(let ingredient):
            switch ingredient {
            case .freshCream, .beet: return 2
            case .cheese: return 3
            case .butter: return 4
            case .whippedCream, .beetSprout, .groundBeef, .cornKernels, .appleSlices: return 1
            }
        case .processed: return 1
        case .item, .empty, .scrap, .sealed, .locked, .lockedKitchen, .processingMachine, .generator, .ranch, .mill, .special, .energyBox, .energyPiece: return nil
        }
    }

    /// Each order is delivered independently. Count only matching, unlocked cells on the board.
    public func saleNeedsWarning(for cell: Cell) -> Bool {
        let available = BoardLayout.allPositions.filter { board[$0] == cell }.count
        return station.orders.contains { order in
            let required = order.requiredCells.filter { $0 == cell }.count
            guard required > 0, required >= available else { return false }
            if hasMachine(for: order) { return true }
            guard let machine = order.processingMachine,
                  processingMachinePosition(for: machine) == nil else { return false }
            return pendingItemRewards.contains { $0.reward == .processingMachine(machine) }
        }
    }

    @discardableResult
    public mutating func sell(at position: BoardPosition, expected: Cell, pieceID: Int? = nil) -> Bool {
        guard BoardLayout.contains(position), board[position] == expected,
              let price = Self.salePrice(for: expected),
              !station.credits.addingReportingOverflow(price).overflow else { return false }
        station.credit(.credits(price))
        board[position] = .empty
        let soldBoard = board
        placePendingProducers()
        if let pieceID, board == soldBoard {
            lastSale = SaleReceipt(position: position, pieceID: pieceID, cell: expected,
                                   price: price, balance: station.credits)
        }
        return true
    }

    public mutating func undoSale(_ receipt: SaleReceipt) -> Bool {
        guard lastSale == receipt, board[receipt.position] == .empty,
              station.credits == receipt.balance,
              station.pay(StoragePrice(currency: .credits, amount: receipt.price)) else { return false }
        board[receipt.position] = receipt.cell
        return true
    }

    // MARK: 보관함

    public static let maximumStorageCapacity = 20
    public var storageExpansionPrice: StoragePrice? { .next(after: storageCapacity) }
    public var storageExpansionCost: Int? { storageExpansionPrice?.amount }
    public var canExpandStorage: Bool { storageExpansionPrice.map(station.canPay) ?? false }

    public mutating func expandStorage(quotedCapacity: Int) -> Bool {
        guard quotedCapacity == storageCapacity,
              let price = storageExpansionPrice, station.pay(price) else { return false }
        storageCapacity += 1
        return true
    }

    /** 보드의 아이템을 보관함에 넣기 (생성기는 넣을 수 없음) */
    public mutating func store(from position: BoardPosition) -> StorageResult {
        guard BoardLayout.contains(position), case .item(let item) = board[position] else { return .notStorable }
        guard storage.count < storageCapacity else { return .storageFull }
        var origins = storageOrigins ?? []
        origins += Array(repeating: nil, count: storage.count - origins.count)
        origins.append(position)
        storageOrigins = origins
        storage.append(item)
        board[position] = .empty
        placePendingProducers()
        return .success
    }

    public func retrievalPosition(slot: Int) -> BoardPosition? {
        guard storage.indices.contains(slot) else { return nil }
        if let origins = storageOrigins, origins.indices.contains(slot),
           let origin = origins[slot], BoardLayout.contains(origin), board[origin] == .empty {
            return origin
        }
        return BoardLayout.allPositions.first { board[$0] == .empty }
    }

    private mutating func removeStorageItem(at slot: Int) -> Item {
        if storageOrigins?.indices.contains(slot) == true { storageOrigins?.remove(at: slot) }
        return storage.remove(at: slot)
    }

    public mutating func retrieve(slot: Int, to position: BoardPosition? = nil) -> StorageResult {
        guard storage.indices.contains(slot) else { return .invalidSlot }
        let destination: BoardPosition
        if let position {
            guard BoardLayout.contains(position), board[position] == .empty else { return .boardFull }
            destination = position
        } else {
            guard let empty = retrievalPosition(slot: slot) else { return .boardFull }
            destination = empty
        }
        board[destination] = .item(removeStorageItem(at: slot))
        return .success
    }

    // MARK: 가공

    public func processingMachinePosition(for machine: ProcessingMachine) -> BoardPosition? {
        board.processingMachinePosition(for: machine)
    }

    public var displayOrders: [SupplyOrder] {
        station.displayOrders.filter { hasMachine(for: $0) }
    }

    /// Board markers follow visible tickets. Sale warnings also protect hidden tickets.
    public var requestedBoardMaterials: Set<Cell> {
        Set(displayOrders.flatMap(\.requiredCells))
    }

    private func hasMachine(for order: SupplyOrder) -> Bool {
        if let item = order.processedItem { return isProcessingUnlocked(item) }
        if let outputID = order.kitchenOutputID { return isKitchenProcessingUnlocked(outputID) }
        return true
    }

    public var processingDuration: TimeInterval { processingDuration(for: .mixer) }

    public var isProcessingUnlocked: Bool { isProcessingUnlocked(.tomatoBerryJuice) }

    public func isProcessingUnlocked(_ item: ProcessedItem) -> Bool {
        processingMachinePosition(for: item.machine) != nil
            && item.requiredBuildingIDs.allSatisfy { station.projects.completed($0) }
    }

    private subscript(processing machine: ProcessingMachine) -> Processing {
        get { machine == .mixer ? processing : processingMachines[machine.rawValue] ?? Processing() }
        set {
            if machine == .mixer {
                processing = newValue
            } else {
                processingMachines[machine.rawValue] = newValue.phase == .idle ? nil : newValue
            }
        }
    }

    public func processingItem(for machine: ProcessingMachine) -> ProcessedItem? {
        self[processing: machine].item
    }

    /// 해당 제작법의 작업이 진행 중이거나 수령 대기 중이면 실제 투입 재료를 돌려준다.
    public func committedProcessingIngredients(for item: ProcessedItem) -> [Item]? {
        let slot = self[processing: item.machine]
        guard slot.item == item else { return nil }
        return slot.committedIngredients
    }

    public func processingDuration(for machine: ProcessingMachine) -> TimeInterval {
        self[processing: machine].nextDuration(for: machine, standardDuration: standardProcessingDuration(for: machine))
    }

    public func processingMachineLevel(_ machine: ProcessingMachine) -> Int {
        upgrades.machineLevel(machine)
    }

    public func processingSuccessfulClaims(_ machine: ProcessingMachine) -> Int {
        upgrades.machineClaims[machine.rawValue, default: 0]
    }

    private func standardProcessingDuration(for machine: ProcessingMachine) -> TimeInterval {
        Processing.standardDuration - 5 * TimeInterval(processingMachineLevel(machine) - 1)
    }

    public func processingUpgradeQuote(for machine: ProcessingMachine) -> ProcessingUpgradeQuote? {
        let level = processingMachineLevel(machine)
        guard let position = processingMachinePosition(for: machine),
              station.projects.completed(machine.unlockBuildingID),
              self[processing: machine].isIdle,
              preparedProcessingIngredients(for: machine).isEmpty,
              let requirement = GameUpgrades.machineRequirement(for: level),
              upgrades.machineClaims[machine.rawValue, default: 0] >= requirement else { return nil }
        return .init(machine: machine, position: position, level: level)
    }

    public mutating func upgradeProcessingMachine(_ quote: ProcessingUpgradeQuote) -> Bool {
        guard processingUpgradeQuote(for: quote.machine) == quote else { return false }
        upgrades.machineLevels[quote.machine.rawValue] = quote.level + 1
        return true
    }

    /// 남은 시간을 갱신한다. 완성품은 보드로 수령할 때까지 슬롯에 남는다.
    public mutating func processingPhase(now: Date) -> Processing.Phase {
        processingPhase(for: .mixer, now: now)
    }

    public mutating func processingPhase(for machine: ProcessingMachine, now: Date) -> Processing.Phase {
        var slot = self[processing: machine]
        slot.update(at: now)
        self[processing: machine] = slot
        return slot.phase
    }

    @discardableResult
    public mutating func startProcessing(
        _ first: BoardPosition, _ second: BoardPosition, now: Date
    ) -> Bool {
        guard let output = ProcessedItem.recipe(at: first, and: second, on: board),
              isProcessingUnlocked(output), preparedProcessingIngredients(for: output.machine).isEmpty else { return false }
        var slot = self[processing: output.machine]
        guard slot.start(output, first, second, board: &board, at: now,
                         standardDuration: standardProcessingDuration(for: output.machine)) else { return false }
        self[processing: output.machine] = slot
        station.markProcessingStarted(for: output)
        placePendingProducers()
        return true
    }

    // MARK: 가공 · 주방 조합

    /// Lv.1 주방 조합 작업 길이(초).
    public static let kitchenProcessingDuration: TimeInterval = Processing.kitchenDuration

    /// 주방 조합의 기기 해금을 확인한다.
    public func isKitchenProcessingUnlocked(_ outputID: String) -> Bool {
        guard KitchenInputs.supports(outputID),
              let machine = ProcessingMachine.kitchenMachine(for: outputID) else { return false }
        return processingMachinePosition(for: machine) != nil
            && station.projects.completed(machine.unlockBuildingID)
    }

    /// 실행 중이거나 완성된 주방 조합의 결과 ID. 기존 8종 작업이나 빈 슬롯이면 nil.
    public func kitchenProcessingOutputID(for machine: ProcessingMachine = .mixer) -> String? {
        self[processing: machine].kitchenOutputID
    }

    /// 남은 시간과 결과 ID를 갱신해 돌려준다. 주방 조합 작업이 아니면 nil.
    public mutating func kitchenProcessingPhase(
        for machine: ProcessingMachine = .mixer, now: Date
    ) -> Processing.KitchenPhase? {
        var slot = self[processing: machine]
        slot.update(at: now)
        self[processing: machine] = slot
        return slot.kitchenPhase
    }

    public func kitchenProcessingDuration(for machine: ProcessingMachine) -> TimeInterval {
        standardProcessingDuration(for: machine)
    }

    /// 해금된 기기의 빈 슬롯에서 조합에 필요한 칸을 한꺼번에 소비해 가공을 시작한다.
    /// 잘못된 ID·재료·위치·시각, 다른 기기, 진행 중인 작업이 있으면 아무것도 바꾸지 않고 false.
    @discardableResult
    public mutating func startKitchenProcessing(
        _ outputID: String, at positions: [BoardPosition], on machine: ProcessingMachine = .mixer, now: Date
    ) -> Bool {
        guard ProcessingMachine.kitchenMachine(for: outputID) == machine, isKitchenProcessingUnlocked(outputID),
              preparedProcessingIngredients(for: machine).isEmpty else { return false }
        var slot = self[processing: machine]
        guard slot.startKitchen(outputID, at: positions, board: &board, at: now,
                                duration: standardProcessingDuration(for: machine)) else { return false }
        self[processing: machine] = slot
        station.markProcessingStarted(forKitchen: outputID)
        placePendingProducers()
        return true
    }

    private struct ProcessingRecipe {
        let id: String
        let ingredients: [Cell]
        let counts: [Cell: Int]

        init(id: String, ingredients: [Cell]) {
            self.id = id
            self.ingredients = ingredients
            self.counts = KitchenInputs.counts(ingredients)
        }
    }

    private static let processingRecipes: [ProcessingMachine: [ProcessingRecipe]] = {
        let recipes = KitchenCatalog.recipes.compactMap { recipe -> (ProcessingMachine, ProcessingRecipe)? in
            guard let machine = ProcessingMachine(rawValue: recipe.machine.rawValue) else { return nil }
            let ingredients = ProcessedItem(rawValue: recipe.outputID)?.ingredients.map(Cell.item)
                ?? KitchenInputs.requiredCells(for: recipe.outputID)
            guard let ingredients else { return nil }
            return (machine, ProcessingRecipe(id: recipe.outputID, ingredients: ingredients))
        }
        return Dictionary(grouping: recipes, by: { $0.0 }).mapValues { $0.map { $0.1 } }
    }()

    public func preparedProcessingIngredients(for machine: ProcessingMachine) -> [Cell] {
        preparedProcessing[machine.rawValue] ?? []
    }

    public func processingIngredients(for outputID: String) -> [Cell]? {
        guard let machine = ProcessingMachine.kitchenMachine(for: outputID) else { return nil }
        return unlockedProcessingRecipes(for: machine).first { $0.id == outputID }?.ingredients
    }

    public func processingRecipeCandidates(for machine: ProcessingMachine) -> [String] {
        matchingProcessingRecipes(for: machine, ingredients: preparedProcessingIngredients(for: machine)).map(\.id)
    }

    private func unlockedProcessingRecipes(for machine: ProcessingMachine) -> [ProcessingRecipe] {
        guard processingMachinePosition(for: machine) != nil,
              station.projects.completed(machine.unlockBuildingID) else { return [] }
        return (Self.processingRecipes[machine] ?? []).filter { recipe in
            guard let item = ProcessedItem(rawValue: recipe.id) else { return true }
            return item.requiredBuildingIDs.allSatisfy { station.projects.completed($0) }
        }
    }

    private func matchingProcessingRecipes(for machine: ProcessingMachine, ingredients: [Cell]) -> [ProcessingRecipe] {
        let counts = KitchenInputs.counts(ingredients)
        return unlockedProcessingRecipes(for: machine).filter { recipe in
            let required = recipe.counts
            return counts.allSatisfy { required[$0.key, default: 0] >= $0.value }
        }
    }

    public func canLoadProcessingIngredient(_ cell: Cell, on machine: ProcessingMachine) -> Bool {
        self[processing: machine].isIdle
            && !matchingProcessingRecipes(for: machine, ingredients: preparedProcessingIngredients(for: machine) + [cell]).isEmpty
    }

    @discardableResult
    public mutating func loadProcessingIngredient(
        from position: BoardPosition, expected: Cell, on machine: ProcessingMachine
    ) -> Bool {
        guard BoardLayout.contains(position), board[position] == expected,
              canLoadProcessingIngredient(expected, on: machine) else { return false }
        board[position] = .empty
        preparedProcessing[machine.rawValue, default: []].append(expected)
        placePendingProducers()
        return true
    }

    @discardableResult
    public mutating func returnProcessingIngredient(at index: Int, expected: Cell, from machine: ProcessingMachine) -> Bool {
        let ingredients = preparedProcessingIngredients(for: machine)
        guard let machinePosition = processingMachinePosition(for: machine),
              ingredients.indices.contains(index), ingredients[index] == expected,
              let spot = board.nearestEmpty(to: machinePosition) else { return false }
        board[spot] = expected
        preparedProcessing[machine.rawValue]?.remove(at: index)
        if preparedProcessing[machine.rawValue]?.isEmpty == true { preparedProcessing[machine.rawValue] = nil }
        return true
    }

    public func canStartPreparedProcessing(_ outputID: String, on machine: ProcessingMachine) -> Bool {
        let inputs = preparedProcessingIngredients(for: machine)
        guard self[processing: machine].isIdle, !inputs.isEmpty,
              ProcessingMachine.kitchenMachine(for: outputID) == machine,
              let required = processingIngredients(for: outputID) else { return false }
        return KitchenInputs.counts(inputs) == KitchenInputs.counts(required)
    }

    @discardableResult
    public mutating func startPreparedProcessing(_ outputID: String, on machine: ProcessingMachine, now: Date) -> Bool {
        guard canStartPreparedProcessing(outputID, on: machine) else { return false }
        var slot = self[processing: machine]
        if let item = ProcessedItem(rawValue: outputID) {
            guard slot.startPrepared(item, at: now, standardDuration: standardProcessingDuration(for: machine)) else { return false }
            station.markProcessingStarted(for: item)
        } else {
            guard let inputs = KitchenInputs(outputID: outputID, cells: preparedProcessingIngredients(for: machine)),
                  slot.startPrepared(inputs, at: now, duration: standardProcessingDuration(for: machine)) else { return false }
            station.markProcessingStarted(forKitchen: outputID)
        }
        self[processing: machine] = slot
        preparedProcessing[machine.rawValue] = nil
        return true
    }

    @discardableResult
    public mutating func cancelProcessing(now: Date) -> Bool {
        cancelProcessing(for: .mixer, now: now)
    }

    @discardableResult
    public mutating func cancelProcessing(for machine: ProcessingMachine, now: Date) -> Bool {
        let freeStorageSlots = max(0, storageCapacity) - storage.count
        var slot = self[processing: machine]
        var returned = storage
        let cancelled = slot.cancel(board: &board, storage: &returned, freeStorageSlots: freeStorageSlots, at: now)
        storage = returned
        self[processing: machine] = slot
        return cancelled
    }

    @discardableResult
    public mutating func claimProcessing(now: Date) -> ProcessingClaimResult {
        claimProcessing(for: .mixer, now: now)
    }

    @discardableResult
    public mutating func claimProcessing(for machine: ProcessingMachine, now: Date) -> ProcessingClaimResult {
        guard processingMachinePosition(for: machine) != nil else { return .notReady }
        var slot = self[processing: machine]
        let result = slot.claim(board: &board, at: now)
        self[processing: machine] = slot
        if case .claimed(let position) = result {
            recordCatalogDiscovery(board[position])
            let count = upgrades.machineClaims[machine.rawValue, default: 0]
            upgrades.machineClaims[machine.rawValue] = min(count + 1, 20)
        }
        return result
    }

    // MARK: 정리

    /**
     정리 버튼: 생성기와 고철 더미는 그대로 두고,
     나머지 칸에 아이템을 체인 → 단계 높은 순으로 모으고, 가공품과 에너지 물품을 기존 순서대로 뒤에 놓는다.
     */
    public mutating func sortBoard() {
        let freePositions = BoardLayout.allPositions.filter {
            switch board[$0] {
            case .empty, .item, .processed, .energyBox, .energyPiece, .converted, .kitchen: true
            case .scrap, .sealed, .locked, .lockedKitchen, .processingMachine, .generator, .ranch, .mill, .special: false
            }
        }
        let items = freePositions
            .compactMap { position -> Item? in
                if case .item(let item) = board[position] { return item }
                return nil
            }
            .sorted { lhs, rhs in
                let l = ItemChain.allCases.firstIndex(of: lhs.chain) ?? ItemChain.allCases.count
                let r = ItemChain.allCases.firstIndex(of: rhs.chain) ?? ItemChain.allCases.count
                if l != r { return l < r }
                return lhs.level > rhs.level
            }
        let otherCells = freePositions.map { board[$0] }.filter {
            switch $0 {
            case .processed, .energyBox, .energyPiece, .converted, .kitchen: true
            default: false
            }
        }
        let sorted = items.map(Cell.item) + otherCells
        for (index, position) in freePositions.enumerated() {
            board[position] = index < sorted.count ? sorted[index] : .empty
        }
    }
}

extension MergeGame {
    public var catalogCollection: CatalogCollection {
        CatalogCollection(discovered: discovered, claims: catalogRewardClaims, state: catalogDiscoveryState)
    }

    private mutating func recordCatalogDiscovery(_ cell: Cell) {
        switch cell {
        case .item(let item):
            if discovered.insert(item).inserted {
                catalogDiscoveryState.record(id: CatalogDiscovery.id(for: item))
            }
        case .kitchen(let item):
            catalogDiscoveryState.record(id: item.id)
        case .processed(let item):
            catalogDiscoveryState.record(id: item.rawValue)
        case .converted(let item):
            catalogDiscoveryState.record(id: item.rawValue)
        default:
            break
        }
    }

    @discardableResult
    public mutating func claimCatalogReward(_ offer: CatalogRewardOffer, now: Date) -> CatalogIndividualClaimResult {
        guard catalogCollection.offers[offer.id] == offer else { return .unavailable }
        let amount = offer.amount
        var updatedEnergy = energy
        if amount.energy > 0, !updatedEnergy.grantExactly(amount.energy, now: now) {
            return .wouldExceedEnergyCapacity
        }
        guard !station.credits.addingReportingOverflow(amount.gold).overflow else { return .wouldExceedGoldCapacity }
        energy = updatedEnergy
        if amount.gold > 0 { station.credit(.credits(amount.gold)) }
        catalogDiscoveryState.apply(offer, to: &catalogRewardClaims)
        return .claimed(amount)
    }

    public func catalogRewards(now: Date) -> CatalogRewards {
        CatalogRewards(
            discovered: discovered,
            claims: catalogRewardClaims,
            remainingCapacity: Int.max - energy.regenerated(now: now).current
        )
    }

    @discardableResult
    public mutating func claimAllCatalogRewards(now: Date) -> CatalogRewardClaimResult {
        let rewards = catalogRewards(now: now)
        guard rewards.pendingTotal > 0 else { return .nothingToClaim }
        var updatedEnergy = energy
        guard updatedEnergy.grantExactly(rewards.pendingTotal, now: now) else {
            return .wouldExceedCapacity
        }
        energy = updatedEnergy
        catalogRewardClaims = rewards.claimsAfterCollecting
        return .claimed(rewards.pendingTotal)
    }
}

extension MergeGame {
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if values.contains(.minimumReaderVersion) {
            let required = try values.decode(Int.self, forKey: .minimumReaderVersion)
            guard (1...Self.readerVersion).contains(required) else {
                throw DecodingError.dataCorruptedError(forKey: .minimumReaderVersion, in: values,
                                                       debugDescription: "Unsupported save version")
            }
        }
        board = try values.decode(Board.self, forKey: .board)
        energy = try values.decode(Energy.self, forKey: .energy)
        multiplier = try values.decode(EnergyMultiplier.self, forKey: .multiplier)
        lockHistory = try values.decodeIfPresent(LockHistory.self, forKey: .lockHistory)
        lastRevealedMaterial = try values.decodeIfPresent(Cell.self, forKey: .lastRevealedMaterial)
        storage = try values.decode([Item].self, forKey: .storage)
        if let origins = try values.decodeIfPresent([BoardPosition?].self, forKey: .storageOrigins),
           origins.count <= storage.count { storageOrigins = origins }
        storageCapacity = try values.decode(Int.self, forKey: .storageCapacity)
        // 손상된 값이 챕터 분기와 건물 조회를 벗어나지 않게 1~7로 맞춘다 (정상 저장은 이 범위 안)
        chapter = min(max(try values.decode(Int.self, forKey: .chapter), 1), 7)
        discovered = try values.decode(Set<Item>.self, forKey: .discovered)
        starlightSlots = try values.decodeIfPresent([StarlightFusion?].self, forKey: .starlightSlots)
            ?? Array(repeating: nil, count: Self.starlightSlotCount)
        guard starlightSlots.count == Self.starlightSlotCount,
              starlightSlots.compactMap({ $0 }).allSatisfy({
                  $0.output.chain == .starlight && (1...ItemChain.starlight.maximumLevel).contains($0.output.level)
              }) else {
            throw DecodingError.dataCorruptedError(forKey: .starlightSlots, in: values, debugDescription: "Invalid starlight fusion slots")
        }
        catalogRewardClaims = try values.decodeIfPresent(CatalogRewardClaims.self, forKey: .catalogRewardClaims)
            ?? CatalogRewardClaims()
        catalogDiscoveryState = try values.decodeIfPresent(CatalogDiscoveryState.self, forKey: .catalogDiscoveryState)
            ?? .migrated(discovered: discovered, claims: catalogRewardClaims)
        pendingSpecials = try values.decodeIfPresent([SpecialGenerator].self, forKey: .pendingSpecials) ?? []
        guidedStart = try values.decodeIfPresent(Bool.self, forKey: .guidedStart)
        tutorialDropsRemaining = try values.decodeIfPresent(Int.self, forKey: .tutorialDropsRemaining)
        seasonPassState = try values.decodeIfPresent(SeasonPass.self, forKey: .seasonPassState)
        previousSeasonPasses = try values.decodeIfPresent([SeasonPass].self, forKey: .previousSeasonPasses) ?? []
        let previousNumbers = previousSeasonPasses.map(\.season)
        let currentNumber = seasonPassState?.season ?? 0
        guard previousNumbers == Array(Set(previousNumbers)).sorted(),
              previousNumbers.allSatisfy({ $0 < currentNumber }) else {
            throw DecodingError.dataCorruptedError(
                forKey: .previousSeasonPasses, in: values, debugDescription: "Invalid previous seasons"
            )
        }
        // 주문이 없던 버전도 보드, 창고, 도감을 유지한다.
        station = try values.decodeIfPresent(StationProgress.self, forKey: .station)
            ?? StationProgress(board: board, chapter: chapter, now: energy.lastRegenAt)
        if !availableMultipliers.contains(multiplier) { multiplier = .x1 }
        try restoreItemCard(from: values)
        upgrades = try values.decodeIfPresent(GameUpgrades.self, forKey: .upgrades) ?? GameUpgrades()
        guard upgrades.isValid, upgrades.trackedMachines.allSatisfy({
            processingMachinePosition(for: $0) != nil && station.projects.completed($0.unlockBuildingID)
        }) else {
            throw DecodingError.dataCorruptedError(forKey: .upgrades, in: values, debugDescription: "Invalid upgrade progress")
        }
        if values.contains(.processing) {
            processing = try values.decode(Processing.self, forKey: .processing)
            guard processing.belongs(to: .mixer),
                  station.projects.completed(ProcessingMachine.mixer.unlockBuildingID)
                    || processing == Processing() else {
                throw DecodingError.dataCorruptedError(
                    forKey: .processing, in: values, debugDescription: "Invalid mixer state"
                )
            }
        }
        if values.contains(.processingMachines) {
            processingMachines = try values.decode([String: Processing].self, forKey: .processingMachines)
            for (id, slot) in processingMachines {
                let unlocked = slot.kitchenOutputID.map { output in
                    guard let machine = ProcessingMachine.kitchenMachine(for: output) else { return false }
                    // 이전 조리대 작업은 온실 완공만으로 시작할 수 있었다.
                    return station.projects.completed(machine == .counter ? 12 : machine.unlockBuildingID)
                        || station.projects.completed(machine.unlockBuildingID)
                } ?? slot.item.map { item in
                    item.requiredBuildingIDs.allSatisfy { station.projects.completed($0) }
                } ?? false
                guard let machine = ProcessingMachine(rawValue: id), machine != .mixer,
                      slot.belongs(to: machine), unlocked else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .processingMachines, in: values, debugDescription: "Invalid processing slot: \(id)"
                    )
                }
            }
        }
        preparedProcessing = try values.decodeIfPresent([String: [Cell]].self, forKey: .preparedProcessing) ?? [:]
        for (key, ingredients) in preparedProcessing {
            guard let machine = ProcessingMachine(rawValue: key), !ingredients.isEmpty,
                  self[processing: machine].isIdle,
                  !matchingProcessingRecipes(for: machine, ingredients: ingredients).isEmpty else {
                throw DecodingError.dataCorruptedError(
                    forKey: .preparedProcessing, in: values, debugDescription: "Invalid prepared processing ingredients"
                )
            }
        }
        for position in BoardLayout.allPositions {
            let cell = board[position]
            switch cell {
            case .special(let source) where source.isEmpty:
                board[position] = .empty
            case .processed, .converted:
                recordCatalogDiscovery(cell)
            case .kitchen(let item) where item.recipe != nil:
                recordCatalogDiscovery(cell)
            case .item(let item) where ProductionCatalog.id(forLegacy: item) == "mushroom-6":
                // 버섯 수프는 합치기와 가공에서 같은 보드 칸을 사용한다.
                recordCatalogDiscovery(cell)
            default:
                break
            }
        }
        placePendingProducers()
        station.prepareOrderBatch(board: board, chapter: chapter, now: energy.lastRegenAt,
                                  kitchen: kitchenOrderContext(now: energy.lastRegenAt))
        station.issueFinaleIfNeeded(board: board, chapter: chapter, now: energy.lastRegenAt)
        // 자정 갱신을 쓰던 저장은 첫 갱신 때 실행 시각을 함께 보고 05시 기준으로 옮긴다 (StationProgress.migrateResetSchedule)
        if station.projects.completed(Building.lensWorkshop) { grantStarlightLens() }
    }

    public var buildings: [Building] { station.projects.buildings(chapter: chapter) }

    /// 별빛 목장은 보드 안에서만 이동하므로 저장된 칸으로 지급 여부를 확인한다.
    public var ranchPosition: BoardPosition? {
        BoardLayout.allPositions.first { board[$0] == .ranch }
    }

    public var isRanchPending: Bool {
        station.projects.completed(Building.icePier) && ranchPosition == nil
    }

    /// 별가루 제분소도 보드 안에서만 이동하므로 저장된 칸으로 지급 여부를 확인한다.
    public var millPosition: BoardPosition? {
        BoardLayout.allPositions.first { board[$0] == .mill }
    }

    public var isMillUnlocked: Bool { MillProduction.isUnlocked(self) }

    public var isMillPending: Bool {
        isMillUnlocked && millPosition == nil
    }

    /// 완공한 이전 저장에서 지급을 기다리는 생성기 계열을 건물 순서로 반환한다.
    public var pendingGeneratorChains: [ItemChain] {
        let completed = [Building.auroraSprings, Building.mushroomLanding].filter {
            station.projects.completed($0)
        }
        guard !completed.isEmpty else { return [] }
        let owned = board.generatorChains
        return completed.compactMap { id in
            guard let chain = Building.generatorUnlocks[id], !owned.contains(chain) else { return nil }
            return chain
        }
    }

    private mutating func placePendingProducers() {
        defer { refreshLockHistory() }
        guard board.emptyCount > 0 else { return }
        let anchor = BoardPosition(column: 3, row: 7)
        for chain in pendingGeneratorChains {
            guard let spot = board.nearestEmpty(to: anchor) else { return }
            board[spot] = .generator(Generator(chain: chain))
        }
        if isRanchPending, let spot = board.nearestEmpty(to: anchor) {
            board[spot] = .ranch
        }
        if isMillPending, let spot = board.nearestEmpty(to: anchor) {
            board[spot] = .mill
        }
    }

    public var finaleDelivered: Bool { station.finaleDelivered }
    public var isLighthouseLit: Bool { station.projects.completed(Building.lighthouseTop) }
    public var hasLighthouseEmber: Bool {
        board.count(of: .lighthouseEmber) > 0 || storage.contains(.lighthouseEmber)
    }

    /// Counts current building quotes using the balance shown during delivery, if supplied.
    public func buildableBuildingCount(displayedCredits: Int? = nil) -> Int {
        let credits = displayedCredits ?? station.credits
        return buildings.count { meetsConstructionRequirements($0, credits: credits) }
    }

    public func canBuild(_ building: Building) -> Bool {
        buildings.contains(building) && meetsConstructionRequirements(building, credits: station.credits)
    }

    private func meetsConstructionRequirements(_ building: Building, credits: Int) -> Bool {
        guard building.isUnlocked,
              !building.requiresFinaleDelivery || finaleDelivered,
              !building.requiresLighthouseEmber || hasLighthouseEmber,
              let cost = building.cost, credits >= cost else { return false }
        if let chain = building.generatorUnlock, !board.generatorChains.contains(chain) {
            return board.emptyCount > 0
        }
        return true
    }

    public var canRevisitPlanets: Bool { station.projects.completed(Building.lightningRail) }

    public func revisitBuildings(in targetChapter: Int) -> [Building]? {
        guard canRevisitPlanets, targetChapter < chapter else { return nil }
        let buildings = station.projects.buildings(chapter: targetChapter)
        guard !buildings.isEmpty, buildings.allSatisfy(\.isComplete) else { return nil }
        return buildings
    }

    /// 이전 단계의 요청을 재전송해도 금화가 두 번 빠지지 않도록 현재 견적과 비교한다.
    public mutating func build(_ building: Building, now: Date) -> Bool {
        guard canBuild(building) else { return false }
        var placement: (BoardPosition, Generator)?
        if let chain = building.generatorUnlock, !board.generatorChains.contains(chain) {
            guard let free = board.nearestEmpty(to: BoardPosition(column: 3, row: 7)) else { return false }
            placement = (free, Generator(chain: chain))
        }
        let tutorialGate = building.id == Building.dockingGate && guidesGate
        let cardRewards = rewards(for: building)
        guard station.build(building, finishTutorialGate: tutorialGate) else { return false }
        if building.requiresLighthouseEmber {
            if let position = BoardLayout.allPositions.first(where: { board[$0] == .item(.lighthouseEmber) }) {
                board[position] = .empty
            } else if let slot = storage.firstIndex(of: .lighthouseEmber) {
                _ = removeStorageItem(at: slot)
            }
        }
        if let (position, generator) = placement { board[position] = .generator(generator) }
        if building.id == Building.branchOffice && building.finishes {
            storageCapacity = min(storageCapacity + 1, Self.maximumStorageCapacity)
        }
        for reward in cardRewards { enqueue(reward) }
        if building.id == Building.lensWorkshop && building.finishes { grantStarlightLens() }
        if building.finishes && buildings.allSatisfy(\.isComplete) {
            station.completeChapter()
            if chapter < 7 { chapter += 1 }
        }
        placePendingProducers()
        placePendingSpecials()
        // 공방과 도서관 완공 시 현재 카드를 유지한다.
        if !building.finishes || (building.id != Building.workshop && building.id != Building.library) {
            refreshDay(now: now)
        }
        return true
    }

    private func kitchenOrderContext(now: Date) -> KitchenOrderContext? {
        guard (tutorialDropsRemaining ?? 0) == 0 else { return nil }
        let outputs = ProcessingMachine.allCases.compactMap { machine -> String? in
            if let output = kitchenProcessingOutputID(for: machine), isKitchenProcessingUnlocked(output) {
                return output
            }
            if let item = processingItem(for: machine), isProcessingUnlocked(item) { return item.rawValue }
            return nil
        }
        return KitchenOrderContext(energy: energy.regenerated(now: now).current, storage: storage,
                                   pendingOutputs: outputs)
    }

    public mutating func refreshDay(now: Date) {
        station.refreshOrders(board: board, chapter: chapter, now: now, kitchen: kitchenOrderContext(now: now))
    }

    public mutating func deliver(orderID: Int, now: Date, confirmedSeasonStartsAt: Date? = nil) -> Delivery? {
        var rng = SystemRandomNumberGenerator()
        return deliver(orderID: orderID, now: now, using: &rng, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
    }

    public mutating func deliver<R: RandomNumberGenerator>(
        orderID: Int, now: Date, using rng: inout R, confirmedSeasonStartsAt: Date? = nil
    ) -> Delivery? {
        refreshDay(now: now)
        guard let order = station.orders.first(where: { $0.id == orderID }), hasMachine(for: order) else { return nil }
        let oldLevel = station.level
        let kitchen = kitchenOrderContext(now: now)
        var deliveredBoard = board
        guard let delivery = station.fulfill(id: orderID, board: &deliveredBoard, chapter: chapter, now: now, kitchen: kitchen)
        else { return nil }
        board = deliveredBoard
        recordGeneratorOrder(order)
        placePendingProducers()
        // 시즌 패스 포인트 = 주문 아이템 가치 합 (2^(단계-1))
        startSeasonIfNeeded(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        seasonPassState?.earn(delivery.order.value, at: now)
        if delivery.leveledUp {
            energy.refill(now: now)
            for _ in oldLevel..<station.level { grant(SpecialGenerator(kind: .capsule, level: 1)) }
        }
        if Double.random(in: 0..<1, using: &rng) < 0.05 {
            grant(SpecialGenerator(kind: .capsule, level: 1))
        }
        return delivery
    }


}

extension MergeGame {
    /// 보상 공간이 없으면 대기열에 저장한다.
    private mutating func grant(_ source: SpecialGenerator) {
        if source.kind == .starlightLens {
            pendingSpecials.append(source)
        } else {
            enqueue(.special(source))
        }
    }

    private mutating func enqueue(_ reward: ItemCardReward) {
        lastItemRewardID += 1
        pendingItemRewards.append(PendingItemReward(id: lastItemRewardID, reward: reward))
    }

    /// 건물 최종 단계에 표시하는 아이템 카드 보상과 실제 지급의 공통 정의.
    public func rewards(for building: Building) -> [ItemCardReward] {
        guard building.finishes, buildings.contains(building) else { return [] }
        var rewards: [ItemCardReward] = []
        if building.id == 13 {
            rewards.append(.special(SpecialGenerator(kind: .crate, level: 1)))
        }
        if let machine = ProcessingMachine.allCases.first(where: { $0.unlockBuildingID == building.id }) {
            rewards.append(.processingMachine(machine))
        }
        if buildings.allSatisfy({ $0.id == building.id || $0.isComplete }) {
            if chapter == 3 || chapter == 5 {
                rewards.append(.special(SpecialGenerator(kind: .crate, level: chapter == 3 ? 2 : 3)))
            }
            rewards.append(.special(SpecialGenerator(kind: .capsule, level: 3)))
        }
        return rewards
    }

    @discardableResult
    public mutating func claimItemReward(expectedID: Int? = nil, now: Date? = nil) -> ItemCardClaimResult {
        guard let entry = pendingItemRewards.first else { return .empty }
        guard expectedID == nil || entry.id == expectedID else { return .stale }
        guard let spot = board.nearestEmpty(to: BoardPosition(column: 3, row: 6)) else { return .boardFull }
        switch entry.reward {
        case .item(let item):
            board[spot] = .item(item)
            recordCatalogDiscovery(.item(item))
        case .special(let source): board[spot] = .special(source)
        case .processingMachine(let machine): board[spot] = .processingMachine(machine)
        }
        pendingItemRewards.removeFirst()
        station.rescueLoneFinaleIfStuck(board: board, chapter: chapter, now: now ?? energy.lastRegenAt)
        return .placed(at: spot)
    }

    private mutating func restoreItemCard(from values: KeyedDecodingContainer<CodingKeys>) throws {
        pendingItemRewards = try values.decodeIfPresent([PendingItemReward].self, forKey: .pendingItemRewards) ?? []
        lastItemRewardID = try values.decodeIfPresent(Int.self, forKey: .lastItemRewardID) ?? 0
        var seen: Set<ProcessingMachine> = []
        for position in BoardLayout.allPositions {
            guard case .processingMachine(let machine) = board[position] else { continue }
            guard station.projects.completed(machine.unlockBuildingID), seen.insert(machine).inserted else {
                throw DecodingError.dataCorruptedError(
                    forKey: .board, in: values, debugDescription: "Invalid processing machine on board"
                )
            }
        }
        guard (0..<(Int.max / 2)).contains(lastItemRewardID) else {
            throw DecodingError.dataCorruptedError(
                forKey: .lastItemRewardID, in: values, debugDescription: "Invalid item card reward serial"
            )
        }
        var previousID = 0
        for entry in pendingItemRewards {
            guard entry.id > previousID, entry.id <= lastItemRewardID else {
                throw DecodingError.dataCorruptedError(
                    forKey: .pendingItemRewards, in: values, debugDescription: "Invalid item card reward identifier"
                )
            }
            previousID = entry.id
            switch entry.reward {
            case .item: break
            case .processingMachine(let machine):
                guard station.projects.completed(machine.unlockBuildingID), seen.insert(machine).inserted else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .pendingItemRewards, in: values, debugDescription: "Invalid queued processing machine"
                    )
                }
            case .special(let source):
                guard source.kind != .starlightLens, !source.isEmpty else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .pendingItemRewards, in: values, debugDescription: "Invalid queued special generator"
                    )
                }
            }
        }
        // A loaded queue can safely refresh its UI identifiers before issuing more rewards.
        if lastItemRewardID > Int.max / 4 {
            pendingItemRewards = pendingItemRewards.enumerated().map { index, entry in
                PendingItemReward(id: index + 1, reward: entry.reward)
            }
            lastItemRewardID = pendingItemRewards.count
        }
        for source in pendingSpecials where source.kind != .starlightLens && !source.isEmpty {
            enqueue(.special(source))
        }
        pendingSpecials.removeAll { $0.kind != .starlightLens }

        // 대기열 키는 특수 생성기와 함께 도입됐다. 도입 전 창고 보상만 소급 지급한다.
        if !values.contains(.pendingItemRewards), !values.contains(.pendingSpecials), station.projects.completed(13),
           !BoardLayout.allPositions.contains(where: { position in
               guard case .special(let source) = board[position] else { return false }
               return source.kind == .crate
           }) {
            let level = station.projects.completed(56) ? 3 : station.projects.completed(36) ? 2 : 1
            enqueue(.special(SpecialGenerator(kind: .crate, level: level)))
        }

        // 기존 완공 저장의 가공기는 설치하지 않고 건설 순서로 카드에 편입한다.
        for machine in ProcessingMachine.unlockOrder where station.projects.completed(machine.unlockBuildingID) && !seen.contains(machine) {
            enqueue(.processingMachine(machine))
        }
    }

    /// 이전 호출 경로는 별빛 렌즈만 배치한다.
    @discardableResult
    public mutating func placePendingSpecials(allowStarlightLens: Bool = false, now: Date? = nil) -> [BoardPosition] {
        guard allowStarlightLens,
              let source = pendingSpecials.first,
              let spot = board.nearestEmpty(to: BoardPosition(column: 3, row: 6)) else { return [] }
        board[spot] = .special(source)
        pendingSpecials.removeFirst()
        if let now { station.rescueLoneFinaleIfStuck(board: board, chapter: chapter, now: now) }
        return [spot]
    }

    private mutating func grantStarlightLens() {
        guard !pendingSpecials.contains(where: { $0.kind == .starlightLens }),
              !BoardLayout.allPositions.contains(where: { position in
                  guard case .special(let source) = board[position] else { return false }
                  return source.kind == .starlightLens
              }) else { return }
        grant(SpecialGenerator(kind: .starlightLens, level: 1))
    }

    public mutating func openSpecial(at position: BoardPosition, now: Date) -> SpecialResult {
        var rng = SystemRandomNumberGenerator()
        return openSpecial(at: position, now: now, using: &rng)
    }

    public mutating func openSpecial<R: RandomNumberGenerator>(
        at position: BoardPosition, now: Date, using rng: inout R
    ) -> SpecialResult {
        guard BoardLayout.contains(position), case .special(var source) = board[position],
              !source.isEmpty, source.kind != .starlightLens else { return .notSpecial }
        if source.kind == .capsule {
            // Roll before consumption. Even a damaged near-Int.max balance cannot lose a capsule.
            var updatedEnergy = energy.regenerated(now: now)
            var rewards: [CapsuleReward] = []
            while !source.isEmpty {
                source.use()
                let reward: CapsuleReward
                if source.isEmpty && source.level == 3 {
                    reward = .darkMatter(3)
                } else {
                    switch Int.random(in: 0..<100, using: &rng) {
                    case 0..<50: reward = .credits(10 * source.level)
                    case 50..<75: reward = .energy(5)
                    case 75..<98: reward = .credits(legacyCoreGoldRate * source.level)
                    default: reward = .darkMatter(1)
                    }
                }
                if case .energy(let amount) = reward, !updatedEnergy.grantExactly(amount, now: now) {
                    return .notSpecial
                }
                rewards.append(reward)
            }
            board[position] = .empty
            energy = updatedEnergy
            for reward in rewards { station.credit(reward) }
            placePendingProducers()
            return .capsule(rewards)
        }
        board[position] = .empty
        defer { placePendingProducers() }

        switch source.kind {
        case .crate:
            var placed: [SpecialResult.Placement] = []
            var queued = 0
            let chains = board.generatorChains
            for _ in 0..<source.totalRemaining {
                let item = source.drop(chains: chains, orders: station.orders, using: &rng)
                if let target = board.nearestEmpty(to: position) {
                    board[target] = .item(item)
                    recordCatalogDiscovery(.item(item))
                    placed.append(.init(item: item, position: target))
                } else {
                    enqueue(.item(item))
                    queued += 1
                }
            }
            return .crate(placed: placed, queued: queued)
        case .capsule, .starlightLens:
            return .notSpecial
        }
    }
}

extension MergeGame {
    private func hasStarlightLens(at position: BoardPosition) -> Bool {
        guard BoardLayout.contains(position), case .special(let generator) = board[position] else { return false }
        return generator.kind == .starlightLens
    }

    public func starlightFusionQuote(
        lens: BoardPosition, first: BoardPosition, second: BoardPosition
    ) -> StarlightFusionQuote? {
        guard hasStarlightLens(at: lens), first != second,
              BoardLayout.contains(first), BoardLayout.contains(second),
              case .item(let a) = board[first], case .item(let b) = board[second],
              a.chain != b.chain, a.chain != .starlight, b.chain != .starlight,
              a.level == b.level, (3...7).contains(a.level) else { return nil }
        return StarlightFusionQuote(
            lens: lens, first: first, second: second, inputs: [a, b],
            output: Item(chain: .starlight, level: a.level - 2),
            duration: StarlightFusion.durations[a.level - 3]
        )
    }

    @discardableResult
    public mutating func startStarlightFusion(_ quote: StarlightFusionQuote, slot: Int, now: Date) -> Bool {
        guard starlightSlots.indices.contains(slot), starlightSlots[slot] == nil,
              quote == starlightFusionQuote(lens: quote.lens, first: quote.first, second: quote.second) else { return false }
        board[quote.first] = .empty
        board[quote.second] = .empty
        starlightSlots[slot] = StarlightFusion(output: quote.output, readyAt: now.addingTimeInterval(quote.duration))
        placePendingProducers()
        return true
    }

    public mutating func claimStarlightFusion(slot: Int, lens: BoardPosition, now: Date) -> StarlightClaimResult {
        guard hasStarlightLens(at: lens), starlightSlots.indices.contains(slot),
              let fusion = starlightSlots[slot] else { return .unavailable }
        guard fusion.remaining(at: now) == 0 else { return .waiting }
        let result: StarlightClaimResult
        if let position = board.nearestEmpty(to: lens) {
            board[position] = .item(fusion.output)
            result = .board(fusion.output, position)
        } else if storage.count < storageCapacity {
            storage.append(fusion.output)
            result = .storage(fusion.output)
        } else {
            return .full
        }
        recordCatalogDiscovery(.item(fusion.output))
        starlightSlots[slot] = nil
        return result
    }

    @discardableResult
    public mutating func skipStarlightFusion(
        slot: Int, lens: BoardPosition, now: Date, maxCost: Int
    ) -> Bool {
        guard hasStarlightLens(at: lens), starlightSlots.indices.contains(slot),
              let fusion = starlightSlots[slot], let cost = fusion.skipCost(at: now),
              cost <= maxCost, station.pay(StoragePrice(currency: .darkMatter, amount: cost)) else { return false }
        starlightSlots[slot] = fusion.withReadyAt(.distantPast)
        return true
    }
}

extension MergeGame {
    @discardableResult
    public mutating func claimStarlightCooldownAd(
        _ outcome: AdRewardOutcome, slot: Int, lens: BoardPosition, now: Date
    ) -> Bool {
        guard hasStarlightLens(at: lens), starlightSlots.indices.contains(slot),
              let fusion = starlightSlots[slot], fusion.skipCost(at: now) != nil,
              station.recordCooldownAd(outcome, now: now) else { return false }
        starlightSlots[slot] = fusion.withReadyAt(.distantPast)
        return true
    }
}
