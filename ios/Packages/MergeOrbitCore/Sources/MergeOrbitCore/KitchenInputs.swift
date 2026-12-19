import Foundation

/**
 ID 기반 주방 조합이 실제로 소비한 입력 칸의 스냅샷.
 이후 `Processing.Job`에 넣어 저장·취소 복구에 쓴다. 슬롯·타이머·UI는 다루지 않는다.

 - 입력은 `KitchenCatalog` 조합표의 재료 ID를 `Cell(ingredientID:)`로 옮긴 칸이다.
 - 순서와 상관없이 수량까지 같아야 유효하고, 저장 순서는 조합표 순서로 고정한다.
 - 결과 ID·개수·재료가 하나라도 다르면 만들 수 없고 디코드도 거부한다.
 */
public struct KitchenInputs: Codable, Equatable, Sendable {
    public let outputID: String
    public let cells: [Cell]

    /// 기존 `ProcessedItem` 8종을 제외한 조합 결과 ID. 조합표 순서로 제공한다.
    public static let supportedOutputIDs: [String] = KitchenCatalog.recipes
        .map(\.outputID)
        .filter { ProcessedItem(rawValue: $0) == nil }

    private static let supportedOutputs = Set(supportedOutputIDs)

    static func supports(_ outputID: String) -> Bool {
        supportedOutputs.contains(outputID)
    }

    /// 결과가 요구하는 입력 칸(조합표 순서). 지원하지 않는 결과이거나 ID를 칸으로 옮길 수 없으면 nil.
    public static func requiredCells(for outputID: String) -> [Cell]? {
        guard supports(outputID), let recipe = KitchenCatalog.recipe(forOutputID: outputID)
        else { return nil }
        var cells: [Cell] = []
        for id in recipe.inputIDs {
            guard let cell = Cell(ingredientID: id) else { return nil }
            cells.append(cell)
        }
        return cells
    }

    /// 요구 입력을 그대로 담은 스냅샷. 지원하지 않는 결과면 nil.
    public init?(outputID: String) {
        guard let cells = Self.requiredCells(for: outputID) else { return nil }
        self.outputID = outputID
        self.cells = cells
    }

    /// 실제 칸 배열이 요구 구성(순서 무관, 수량 보존)과 같을 때만 만든다.
    public init?(outputID: String, cells: [Cell]) {
        guard let required = Self.requiredCells(for: outputID),
              Self.counts(cells) == Self.counts(required)
        else { return nil }
        self.outputID = outputID
        self.cells = required
    }

    private enum CodingKeys: String, CodingKey { case outputID, cells }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let outputID = try values.decode(String.self, forKey: .outputID)
        let cells = try values.decode([Cell].self, forKey: .cells)
        guard let inputs = Self(outputID: outputID, cells: cells) else {
            throw DecodingError.dataCorruptedError(
                forKey: .cells, in: values, debugDescription: "주방 입력이 결과 조합과 맞지 않음")
        }
        self = inputs
    }

    private static func counts(_ cells: [Cell]) -> [Cell: Int] {
        cells.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    // MARK: 시작

    /// 서로 다른 유효 위치의 칸이 요구 구성과 같을 때만 한꺼번에 비우고 스냅샷을 돌려준다.
    /// 하나라도 맞지 않으면 보드는 그대로이고 nil이다.
    public static func consume(
        outputID: String, at positions: [BoardPosition], from board: inout Board
    ) -> KitchenInputs? {
        guard let required = requiredCells(for: outputID),
              positions.count == required.count,
              Set(positions).count == positions.count,
              positions.allSatisfy(BoardLayout.contains)
        else { return nil }
        let actual = positions.map { board[$0] }
        guard let inputs = Self(outputID: outputID, cells: actual) else { return nil }
        for position in positions { board[position] = .empty }
        return inputs
    }

    // MARK: 취소

    /// 소비한 입력을 원본 그대로 되돌린다. 기존 `Processing.cancel`과 같은 규칙이다.
    /// 비`Item` 칸은 창고에 들어갈 수 없어 보드 빈칸에 먼저 놓고, `Item`은 남은 빈칸 다음에 창고 여유로 넘긴다.
    /// 자리가 모자라면 보드와 창고 모두 바꾸지 않고 false.
    @discardableResult
    public func restore(board: inout Board, storage: inout [Item], freeStorageSlots: Int) -> Bool {
        let empties = BoardLayout.allPositions.filter { board[$0] == .empty }
        var items: [Item] = []
        var others: [Cell] = []
        for cell in cells {
            if case .item(let item) = cell { items.append(item) } else { others.append(cell) }
        }
        guard others.count <= empties.count else { return false }
        let itemsOnBoard = min(items.count, empties.count - others.count)
        guard max(0, freeStorageSlots) >= items.count - itemsOnBoard else { return false }

        let boardCells = others + items.prefix(itemsOnBoard).map(Cell.item)
        for (position, cell) in zip(empties, boardCells) { board[position] = cell }
        storage.append(contentsOf: items.dropFirst(itemsOnBoard))
        return true
    }
}
