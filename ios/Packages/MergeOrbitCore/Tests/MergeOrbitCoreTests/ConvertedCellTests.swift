import Foundation
import Testing
@testable import MergeOrbitCore

struct ConvertedCellTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func game() -> MergeGame { MergeGame(energy: Energy(now: now)) }

    private func put(_ game: inout MergeGame, _ position: BoardPosition, _ cell: Cell) {
        var board = game.board
        board[position] = cell
        game = MergeGame(board: board, energy: Energy(now: now))
    }

    private func pos(_ column: Int, _ row: Int) -> BoardPosition { BoardPosition(column: column, row: row) }

    @Test func allNineRoundTripThroughCodable() throws {
        #expect(ConvertedIngredient.allCases.count == 9)
        for item in ConvertedIngredient.allCases {
            let cell = Cell.converted(item)
            let decoded = try JSONDecoder().decode(Cell.self, from: JSONEncoder().encode(cell))
            #expect(decoded == cell, "\(item)")
            #expect(cell.isMovable)
        }
        var board = Board()
        for (index, item) in ConvertedIngredient.allCases.enumerated() {
            board[pos(index % 7, index / 7)] = .converted(item)
        }
        let decoded = try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board))
        #expect(decoded == board)
    }

    @Test func legacyCellsStillDecode() throws {
        let cells: [Cell] = [.empty, .scrap, .item(Item(chain: .miner, level: 1)), .generator(Generator(chain: .miner))]
        for cell in cells {
            let data = try JSONEncoder().encode(cell)
            #expect(try JSONDecoder().decode(Cell.self, from: data) == cell)
        }
        var old = Board.chapterOneStart()
        old[pos(3, 4)] = .item(Item(chain: .miner, level: 1))
        let data = try JSONEncoder().encode(old)
        let decoded = try JSONDecoder().decode(Board.self, from: data)
        #expect(decoded == old)
        #expect(decoded.count(of: .cheese) == 0)

        let saved = MergeGame(board: old, energy: Energy(now: now))
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(saved))
        #expect(restored.board == old)
    }

    @Test func gameRoundTripKeepsConvertedCells() throws {
        var saved = game()
        put(&saved, pos(3, 4), .converted(.cheese))
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(saved))
        #expect(restored.board[pos(3, 4)] == .converted(.cheese))
    }

    @Test func dragMergesSameIngredientUsingConversionRules() {
        for item in ConvertedIngredient.allCases {
            var g = game()
            put(&g, pos(2, 4), .converted(item))
            put(&g, pos(3, 4), .converted(item))
            let result = g.drag(from: pos(2, 4), to: pos(3, 4))
            if let next = IngredientConversion.merge(item, item) {
                #expect(result == .merged(into: .converted(next), at: pos(3, 4), clearedScrap: []), "\(item)")
                #expect(g.board[pos(2, 4)] == .empty)
                #expect(g.board[pos(3, 4)] == .converted(next))
            } else {
                #expect(result == .swapped, "\(item)")
                #expect(g.board[pos(2, 4)] == .converted(item))
                #expect(g.board[pos(3, 4)] == .converted(item))
            }
        }
    }

    @Test func mergeChainEndsAtButterAndBeet() {
        #expect(MergeGame.merge(.converted(.whippedCream), .converted(.whippedCream)) == .converted(.freshCream))
        #expect(MergeGame.merge(.converted(.freshCream), .converted(.freshCream)) == .converted(.cheese))
        #expect(MergeGame.merge(.converted(.cheese), .converted(.cheese)) == .converted(.butter))
        #expect(MergeGame.merge(.converted(.beetSprout), .converted(.beetSprout)) == .converted(.beet))
        #expect(MergeGame.merge(.converted(.butter), .converted(.butter)) == nil)
        #expect(MergeGame.merge(.converted(.cheese), .converted(.butter)) == nil)
        #expect(MergeGame.merge(.converted(.cheese), .item(Item(chain: .miner, level: 1))) == nil)
    }

    @Test func dragMovesAndSwaps() {
        var g = game()
        put(&g, pos(2, 4), .converted(.cheese))
        #expect(g.drag(from: pos(2, 4), to: pos(3, 4)) == .moved)
        #expect(g.board[pos(2, 4)] == .empty)
        #expect(g.board[pos(3, 4)] == .converted(.cheese))

        let item = Item(chain: .miner, level: 1)
        put(&g, pos(4, 4), .item(item))
        #expect(g.drag(from: pos(3, 4), to: pos(4, 4)) == .swapped)
        #expect(g.board[pos(3, 4)] == .item(item))
        #expect(g.board[pos(4, 4)] == .converted(.cheese))

        put(&g, pos(0, 0), .scrap)
        #expect(g.drag(from: pos(4, 4), to: pos(0, 0)) == .none)
        #expect(g.board[pos(4, 4)] == .converted(.cheese))
    }

    @Test func mergeClearsAdjacentScrapLikeItems() {
        var g = game()
        put(&g, pos(2, 4), .converted(.whippedCream))
        put(&g, pos(3, 4), .converted(.whippedCream))
        put(&g, pos(3, 3), .scrap)
        let result = g.drag(from: pos(2, 4), to: pos(3, 4))
        #expect(result == .merged(into: .converted(.freshCream), at: pos(3, 4), clearedScrap: [pos(3, 3)]))
        #expect(g.board[pos(3, 3)] == .empty)
    }

    @Test func sortKeepsConvertedCountAndPlacesThemAfterItems() {
        var g = game()
        put(&g, pos(6, 8), .converted(.cheese))
        put(&g, pos(5, 8), .converted(.cheese))
        put(&g, pos(4, 8), .converted(.butter))
        put(&g, pos(6, 7), .item(Item(chain: .miner, level: 1)))
        let before = g.board
        g.sortBoard()
        #expect(g.board.count(of: .cheese) == 2)
        #expect(g.board.count(of: .butter) == 1)
        #expect(g.board.scrapCount == before.scrapCount)
        let free = BoardLayout.allPositions.filter { g.board[$0] != .scrap && !isGenerator(g.board[$0]) }
        let cells = free.map { g.board[$0] }
        let firstConverted = cells.firstIndex { if case .converted = $0 { true } else { false } }
        let lastItem = cells.lastIndex { if case .item = $0 { true } else { false } }
        if let firstConverted, let lastItem { #expect(lastItem < firstConverted) }
        // 정리는 합치지 않는다
        #expect(g.board.count(of: .cheese) == 2)
    }

    @Test func fullBoardOfDistinctUnmergeableIsStuckButPairIsNot() {
        var board = Board()
        let blockers: [Cell] = [.converted(.groundBeef), .converted(.cornKernels), .converted(.appleSlices),
                                .converted(.butter), .converted(.beet)]
        for (index, position) in BoardLayout.allPositions.enumerated() {
            board[position] = blockers[index % blockers.count]
        }
        // 같은 재료지만 최종 단계라 합칠 수 없다
        #expect(board.emptyCount == 0)
        #expect(board.isStuck)

        board[BoardLayout.allPositions[0]] = .converted(.cheese)
        board[BoardLayout.allPositions[1]] = .converted(.cheese)
        #expect(!board.isStuck)
        board[BoardLayout.allPositions[1]] = .converted(.freshCream)
        #expect(board.isStuck)
    }

    private func isGenerator(_ cell: Cell) -> Bool {
        if case .generator = cell { true } else { false }
    }
}
