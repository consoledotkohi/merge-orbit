/** 보드 한 칸의 상태 */
public enum Cell: Hashable, Codable, Sendable {
    case empty
    /** 우주 고철 더미. 바로 옆에서 합치기가 일어나면 치워진다 */
    case scrap
    /// 자물쇠만 보이는 칸. 인접 잠금 재료에 합쳐야 재료가 드러난다.
    case sealed
    /// 같은 재료를 이 칸으로 끌어와 합쳐야만 열린다. 재고나 이동 대상으로 세지 않는다.
    case locked(Item)
    case lockedKitchen(KitchenBoardItem)

    /// The unlocked counterpart is used only for matching and artwork, never as stock.
    public var lockRequirement: Cell? {
        switch self {
        case .locked(let item): .item(item)
        case .lockedKitchen(let item): .kitchen(item)
        default: nil
        }
    }
    case item(Item)
    case processed(ProcessedItem)
    case processingMachine(ProcessingMachine)
    case generator(Generator)
    /** 상단 캠프 완공 보상인 별빛 목장 생산기 */
    case ranch
    /** 3장 빛버섯 정원 완공 보상인 별가루 제분소 생산기 */
    case mill
    case special(SpecialGenerator)
    case energyBox(EnergyBox)
    case energyPiece(EnergyPiece)
    /** 더블 터치·같은 재료 합치기로 얻는 가공 재료 */
    case converted(ConvertedIngredient)
    /** 12단계 개편의 신규 생산품·조합 결과. 기존 셀과 같은 품목을 중복 표현하지 않는다 */
    case kitchen(KitchenBoardItem)

    private enum SavedCase: String, CodingKey {
        case empty, scrap, sealed, locked, lockedKitchen, item, processed, processingMachine, generator, ranch, mill, special, energyBox, energyPiece, converted, kitchen
    }

    private enum SavedPayload: String, CodingKey { case _0 }

    /// 기존 enum 저장 형식을 읽고, 예전에 주방 칸으로 저장된 음료는 같은 단계의 아이템으로 복원한다.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: SavedCase.self)
        guard values.allKeys.count == 1, let savedCase = values.allKeys.first else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "올바르지 않은 보드 칸"))
        }
        let payload = try values.nestedContainer(keyedBy: SavedPayload.self, forKey: savedCase)
        switch savedCase {
        case .empty: self = .empty
        case .scrap: self = .scrap
        case .sealed: self = .sealed
        case .locked: self = .locked(try payload.decode(Item.self, forKey: ._0))
        case .lockedKitchen:
            let item = try payload.decode(KitchenBoardItem.self, forKey: ._0)
            guard item.isLockMaterial else {
                throw DecodingError.dataCorruptedError(forKey: ._0, in: payload, debugDescription: "잘못된 잠금 재료")
            }
            self = .lockedKitchen(item)
        case .item: self = .item(try payload.decode(Item.self, forKey: ._0))
        case .processed: self = .processed(try payload.decode(ProcessedItem.self, forKey: ._0))
        case .processingMachine: self = .processingMachine(try payload.decode(ProcessingMachine.self, forKey: ._0))
        case .generator: self = .generator(try payload.decode(Generator.self, forKey: ._0))
        case .ranch: self = .ranch
        case .mill: self = .mill
        case .special: self = .special(try payload.decode(SpecialGenerator.self, forKey: ._0))
        case .energyBox: self = .energyBox(try payload.decode(EnergyBox.self, forKey: ._0))
        case .energyPiece: self = .energyPiece(try payload.decode(EnergyPiece.self, forKey: ._0))
        case .converted: self = .converted(try payload.decode(ConvertedIngredient.self, forKey: ._0))
        case .kitchen:
            let id = try payload.decode(String.self, forKey: ._0)
            switch id {
            case "drink-3", "drink-6", "drink-7", "drink-8":
                if let item = ProductionCatalog.legacyItem(forID: id) {
                    self = .item(item)
                    return
                }
            default: break
            }
            self = .kitchen(try payload.decode(KitchenBoardItem.self, forKey: ._0))
        }
    }

    /** 드래그로 옮길 수 있는 칸인지 */
    public var isMovable: Bool {
        switch self {
        case .item, .processed, .processingMachine, .generator, .ranch, .mill, .special, .energyBox, .energyPiece, .converted, .kitchen: true
        case .empty, .scrap, .sealed, .locked, .lockedKitchen: false
        }
    }
}

/** 7×9 보드 */
public struct Board: Hashable, Codable, Sendable {
    private var cells: [Cell]

    func processingMachinePosition(for machine: ProcessingMachine) -> BoardPosition? {
        BoardLayout.allPositions.first { self[$0] == .processingMachine(machine) }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        cells = try values.decode([Cell].self, forKey: .cells)
        guard cells.count == BoardLayout.columns * BoardLayout.rows else {
            throw DecodingError.dataCorruptedError(
                forKey: .cells, in: values, debugDescription: "Invalid board cell count"
            )
        }
    }

    public init() {
        cells = Array(repeating: .empty, count: BoardLayout.columns * BoardLayout.rows)
    }

    public subscript(position: BoardPosition) -> Cell {
        get { cells[Self.index(of: position)] }
        set { cells[Self.index(of: position)] = newValue }
    }

    /** 위아래좌우로 붙어 있는 칸 */
    public static func neighbors(of position: BoardPosition) -> [BoardPosition] {
        [(0, -1), (-1, 0), (1, 0), (0, 1)]
            .map { BoardPosition(column: position.column + $0.0, row: position.row + $0.1) }
            .filter(BoardLayout.contains)
    }

    /** origin에서 가장 가까운 빈칸 (맨해튼 거리, 같으면 위쪽 행 → 왼쪽 열 우선) */
    public func nearestEmpty(to origin: BoardPosition) -> BoardPosition? {
        nearestEmpty(to: origin, among: BoardLayout.allPositions)
    }

    /** 같은 아이템과 변을 공유하는 빈칸 중 생산원에서 가장 가까운 칸. */
    public func nearestEmpty(adjacentTo item: Item, toward origin: BoardPosition) -> BoardPosition? {
        nearestEmpty(adjacentTo: Cell.item(item), toward: origin)
    }

    /** 같은 칸(Cell)과 변을 공유하는 빈칸 중 생산원에서 가장 가까운 칸. */
    public func nearestEmpty(adjacentTo cell: Cell, toward origin: BoardPosition) -> BoardPosition? {
        let neighbors = BoardLayout.allPositions
            .filter { self[$0] == cell }
            .flatMap(Self.neighbors)
        return nearestEmpty(to: origin, among: neighbors)
    }

    private func nearestEmpty(to origin: BoardPosition, among positions: [BoardPosition]) -> BoardPosition? {
        positions
            .filter { self[$0] == .empty }
            .min { lhs, rhs in
                let l = Self.distance(lhs, origin)
                let r = Self.distance(rhs, origin)
                if l != r { return l < r }
                if lhs.row != rhs.row { return lhs.row < rhs.row }
                return lhs.column < rhs.column
            }
    }

    public var generatorChains: Set<ItemChain> {
        Set(cells.compactMap { cell in
            if case .generator(let generator) = cell { return generator.chain }
            return nil
        })
    }

    public var emptyCount: Int { cells.filter { $0 == .empty }.count }

    /** 빈칸도 없고 합칠 짝도 없어 보드 조작만으로는 자리를 만들 수 없는 상태 */
    public var isStuck: Bool {
        guard emptyCount == 0 else { return false }
        let movable = cells.filter(\.isMovable)
        let targets = cells.filter { $0.lockRequirement != nil }
        if movable.contains(where: { source in targets.contains { MergeGame.merge(source, $0) != nil } }) {
            return false
        }
        for (index, cell) in movable.enumerated() {
            for other in movable[(index + 1)...] where MergeGame.merge(cell, other) != nil { return false }
        }
        return true
    }
    public var scrapCount: Int { cells.filter { $0 == .scrap }.count }

    /** 보드 위 아이템 개수 (생성기 제외) */
    public func count(of item: Item) -> Int {
        cells.filter { $0 == .item(item) }.count
    }

    public func count(of item: ProcessedItem) -> Int {
        cells.filter { $0 == .processed(item) }.count
    }

    public func count(of item: ConvertedIngredient) -> Int {
        cells.filter { $0 == .converted(item) }.count
    }

    public func count(of item: KitchenBoardItem) -> Int {
        cells.filter { $0 == .kitchen(item) }.count
    }

    private static func index(of position: BoardPosition) -> Int {
        precondition(BoardLayout.contains(position), "보드 밖 좌표: \(position)")
        return position.row * BoardLayout.columns + position.column
    }

    private static func distance(_ a: BoardPosition, _ b: BoardPosition) -> Int {
        abs(a.column - b.column) + abs(a.row - b.row)
    }
}

// MARK: - 시작 보드

extension Board {
    private static let guidedOpenColumns = 1...5
    private static let guidedOpenRows = 5...7

    /// 두 생산기 주변 5×3칸에서 시작한다. 나머지는 한 겹씩만 드러난다.
    static func guidedStart() -> Board {
        var board = chapterOneStart()
        for position in BoardLayout.allPositions {
            switch guidedDepth(at: position) {
            case 0: break
            case 1: board[position] = lockedMaterial(at: position)
            default: board[position] = .sealed
            }
        }
        return board
    }

    /// 시작 영역의 가장 가까운 칸까지 상하좌우로 이동하는 횟수.
    private static func guidedDepth(at position: BoardPosition) -> Int {
        let columns = max(0, guidedOpenColumns.lowerBound - position.column, position.column - guidedOpenColumns.upperBound)
        let rows = max(0, guidedOpenRows.lowerBound - position.row, position.row - guidedOpenRows.upperBound)
        return columns + rows
    }

    static func lockedMaterial(at position: BoardPosition) -> Cell {
        let chain: ItemChain = (position.row + position.column).isMultiple(of: 2) ? .miner : .hydrofarm
        let level = (position.row * 2 + position.column).isMultiple(of: 3) ? 2 : 1
        return .locked(Item(chain: chain, level: level))
    }

    /// 기존 시작 보드와 첫 주문 발급 기준
    public static func chapterOneStart() -> Board {
        var board = Board()
        let layout = [
            "SSSSSSS",
            "SSS.SSS",
            "SS...SS",
            "S.....S",
            ".......",
            ".......",
            ".......",
            "..M.H..",
            ".......",
        ]
        for (row, line) in layout.enumerated() {
            for (column, mark) in line.enumerated() {
                let position = BoardPosition(column: column, row: row)
                switch mark {
                case "S": board[position] = .scrap
                case "M": board[position] = .generator(Generator(chain: .miner))
                case "H": board[position] = .generator(Generator(chain: .hydrofarm))
                default: break
                }
            }
        }
        return board
    }
}
