import Foundation

/** 드래그 결과 */
public enum DragResult: Equatable, Sendable {
    /** 합쳐짐. clearedScrap = 같이 치워진 고철 더미 칸 */
    case merged(into: Cell, at: BoardPosition, clearedScrap: [BoardPosition])
    case moved
    case swapped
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

    public private(set) var board: Board
    public private(set) var energy: Energy
    public private(set) var multiplier: EnergyMultiplier
    public private(set) var storage: [Item]
    public private(set) var storageCapacity: Int
    public private(set) var chapter: Int
    public private(set) var station: StationProgress
    private var tutorialDropsRemaining: Int?
    /** 처음 만들어 본 아이템 (도감) */
    public private(set) var discovered: Set<Item>

    public init(
        board: Board = .chapterOneStart(),
        energy: Energy,
        chapter: Int = 1,
        storageCapacity: Int = MergeGame.defaultStorageCapacity
    ) {
        self.board = board
        self.energy = energy
        self.multiplier = .x1
        self.storage = []
        self.storageCapacity = storageCapacity
        self.chapter = chapter
        self.station = StationProgress(board: board, chapter: chapter, now: energy.lastRegenAt)
        self.discovered = []
    }

    public static func newGame(now: Date) -> MergeGame {
        var game = MergeGame(energy: Energy(now: now))
        game.tutorialDropsRemaining = 4
        return game
    }

    // MARK: 드래그

    /** from 칸을 to 칸에 놓기: 같으면 합치기, 다르면 자리 바꾸기, 빈칸이면 이동 */
    @discardableResult
    public mutating func drag(from: BoardPosition, to: BoardPosition) -> DragResult {
        guard from != to else { return .none }
        let source = board[from]
        let target = board[to]
        guard source.isMovable else { return .none }

        if let merged = Self.merge(source, target) {
            board[from] = .empty
            board[to] = merged
            if case .item(let item) = merged { discovered.insert(item) }
            let cleared = Board.neighbors(of: to).filter { board[$0] == .scrap }
            for position in cleared { board[position] = .empty }
            return .merged(into: merged, at: to, clearedScrap: cleared)
        }

        switch target {
        case .empty:
            board[to] = source
            board[from] = .empty
            return .moved
        case .item, .generator:
            board[to] = source
            board[from] = target
            return .swapped
        case .scrap:
            return .none
        }
    }

    /** 두 칸을 합친 결과. 합칠 수 없으면 nil */
    public static func merge(_ a: Cell, _ b: Cell) -> Cell? {
        switch (a, b) {
        case (.item(let x), .item(let y)) where x == y:
            x.merged.map(Cell.item)
        case (.generator(let x), .generator(let y)) where x == y:
            x.merged.map(Cell.generator)
        default:
            nil
        }
    }

    // MARK: 생성기

    public var availableMultipliers: [EnergyMultiplier] {
        var options = [EnergyMultiplier.x1]
        if station.projects.completed(Building.boilerRoom) { options.append(.x2) }
        if station.projects.completed(Building.turbine) { options.append(.x4) }
        if station.projects.completed(Building.resonanceTower) { options.append(.x8) }
        return options
    }

    public mutating func cycleMultiplier() {
        let options = availableMultipliers
        let index = options.firstIndex(of: multiplier) ?? -1
        multiplier = options[(index + 1) % options.count]
    }

    /** 기본 생성기 탭: 에너지를 쓰고 가장 가까운 빈칸에 아이템 생산 */
    public mutating func tapGenerator<R: RandomNumberGenerator>(
        at position: BoardPosition,
        now: Date,
        using rng: inout R
    ) -> ProduceResult {
        guard case .generator(let generator) = board[position] else { return .notAGenerator }
        guard let target = board.nearestEmpty(to: position) else { return .boardFull }
        guard energy.spend(multiplier.energyCost, now: now) else { return .notEnoughEnergy }

        var level = multiplier.baseLevel
        let chance = multiplier == .x1 ? Double(generator.level + 1) / 20 : multiplier.bonusChance
        if let remaining = tutorialDropsRemaining, remaining > 0 {
            tutorialDropsRemaining = remaining - 1
        } else if Double.random(in: 0..<1, using: &rng) < chance {
            level += 1
        }
        let item = Item(chain: generator.chain, level: min(level, ItemChain.maxLevel))
        board[target] = .item(item)
        discovered.insert(item)
        return .produced(item, at: target)
    }

    public mutating func tapGenerator(at position: BoardPosition, now: Date) -> ProduceResult {
        var rng = SystemRandomNumberGenerator()
        return tapGenerator(at: position, now: now, using: &rng)
    }

    public mutating func regenerateEnergy(now: Date) {
        energy.regenerate(now: now)
    }

    // MARK: 보관함

    public static let maximumStorageCapacity = 10
    public var storageExpansionPrice: StoragePrice? { .next(after: storageCapacity) }
    public var storageExpansionCost: Int? { storageExpansionPrice?.amount }
    public var canExpandStorage: Bool { storageExpansionPrice.map(station.canPay) ?? false }

    public mutating func expandStorage() -> Bool {
        guard let price = storageExpansionPrice, station.pay(price) else { return false }
        storageCapacity += 1
        return true
    }

    /** 보드의 아이템을 보관함에 넣기 (생성기는 넣을 수 없음) */
    public mutating func store(from position: BoardPosition) -> StorageResult {
        guard case .item(let item) = board[position] else { return .notStorable }
        guard storage.count < storageCapacity else { return .storageFull }
        storage.append(item)
        board[position] = .empty
        return .success
    }

    /** 보관함 아이템을 보드로 꺼내기. to가 없으면 가장 위쪽 빈칸 */
    public mutating func retrieve(slot: Int, to position: BoardPosition? = nil) -> StorageResult {
        guard storage.indices.contains(slot) else { return .invalidSlot }
        let destination: BoardPosition
        if let position {
            guard board[position] == .empty else { return .boardFull }
            destination = position
        } else {
            guard let empty = board.nearestEmpty(to: BoardPosition(column: 0, row: 0)) else { return .boardFull }
            destination = empty
        }
        board[destination] = .item(storage.remove(at: slot))
        return .success
    }

    // MARK: 정리

    /**
     정리 버튼: 생성기와 고철 더미는 그대로 두고,
     나머지 칸에 아이템을 체인 → 단계 높은 순으로 모아서 위에서부터 채운다.
     */
    public mutating func sortBoard() {
        let freePositions = BoardLayout.allPositions.filter {
            switch board[$0] {
            case .empty, .item: true
            case .scrap, .generator: false
            }
        }
        let items = freePositions
            .compactMap { position -> Item? in
                if case .item(let item) = board[position] { return item }
                return nil
            }
            .sorted { lhs, rhs in
                let l = ItemChain.allCases.firstIndex(of: lhs.chain)!
                let r = ItemChain.allCases.firstIndex(of: rhs.chain)!
                if l != r { return l < r }
                return lhs.level > rhs.level
            }
        for (index, position) in freePositions.enumerated() {
            board[position] = index < items.count ? .item(items[index]) : .empty
        }
    }
}

extension MergeGame {
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        board = try values.decode(Board.self, forKey: .board)
        energy = try values.decode(Energy.self, forKey: .energy)
        multiplier = try values.decode(EnergyMultiplier.self, forKey: .multiplier)
        storage = try values.decode([Item].self, forKey: .storage)
        storageCapacity = try values.decode(Int.self, forKey: .storageCapacity)
        chapter = try values.decode(Int.self, forKey: .chapter)
        discovered = try values.decode(Set<Item>.self, forKey: .discovered)
        tutorialDropsRemaining = try values.decodeIfPresent(Int.self, forKey: .tutorialDropsRemaining)
        // 주문이 없던 버전도 보드, 창고, 도감을 유지한다.
        station = try values.decodeIfPresent(StationProgress.self, forKey: .station)
            ?? StationProgress(board: board, chapter: chapter, now: .now)
    }

    public var buildings: [Building] { station.projects.buildings(chapter: chapter) }

    /// 이전 단계의 요청을 재전송해도 코어가 두 번 빠지지 않도록 현재 견적과 비교한다.
    public mutating func build(_ building: Building, now: Date) -> Bool {
        guard buildings.contains(building) else { return false }
        var placement: (BoardPosition, Generator)?
        if let chain = building.generatorUnlock, !board.generatorChains.contains(chain) {
            guard let free = board.nearestEmpty(to: BoardPosition(column: 3, row: 7)) else { return false }
            placement = (free, Generator(chain: chain))
        }
        guard station.build(building) else { return false }
        if let (position, generator) = placement { board[position] = .generator(generator) }
        if building.id == Building.branchOffice && building.finishes {
            storageCapacity = min(storageCapacity + 1, Self.maximumStorageCapacity)
        }
        if building.finishes && buildings.allSatisfy(\.isComplete) {
            station.completeChapter()
            if chapter < 7 { chapter += 1 }
        }
        refreshDay(now: now)
        return true
    }

    public mutating func refreshDay(now: Date) {
        station.refreshOrders(board: board, chapter: chapter, now: now)
    }

    public mutating func deliver(orderID: Int, now: Date) -> Delivery? {
        refreshDay(now: now)
        let delivery = station.fulfill(id: orderID, board: &board, chapter: chapter, now: now)
        if delivery?.leveledUp == true { energy.refill(now: now) }
        return delivery
    }

    /// 유료 교체는 사용자가 확인한 상한을 전달한 경우에만 허용한다.
    public mutating func replaceOrder(id: Int, now: Date, maxCost: Int = 0) -> Bool {
        refreshDay(now: now)
        return station.replace(id: id, board: board, chapter: chapter, now: now, maxCost: maxCost)
    }
}
