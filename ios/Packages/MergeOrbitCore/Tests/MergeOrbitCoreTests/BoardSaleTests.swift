import Foundation
import Testing
@testable import MergeOrbitCore

struct BoardSaleTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let target = BoardPosition(column: 0, row: 0)
    private let other = BoardPosition(column: 1, row: 0)
    private let ore = Cell.item(Item(chain: .miner, level: 1))

    @Test(arguments: ["icecream-12", "dumpling-1"])
    func fullBoardSaleFreesExactlyOneCellAndSurvivesReload(id: String) throws {
        let iceCream = try #require(KitchenBoardItem(id: "icecream-12"))
        let selected = Cell.kitchen(try #require(KitchenBoardItem(id: id)))
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .kitchen(iceCream) }
        board[target] = selected
        var game = MergeGame(board: board, energy: Energy(current: 37, now: now), chapter: 3)
        game = try reload(game)
        let before = game
        try #require(before.board.isStuck)
        #expect(MergeGame.salePrice(for: selected) == 1)
        try #require(game.sell(at: target, expected: selected))
        board[target] = .empty
        for _ in 0..<2 {
            #expect(game.board == board)
            #expect(game.board.emptyCount == 1)
            #expect(!game.sell(at: target, expected: selected))
            expectState(game, comparedTo: before, credited: 1)
            game = try reload(game)
        }
        #expect(game.board == board)
        expectState(game, comparedTo: before, credited: 1)
    }

    @Test func eligibleCellsSellWithEmptySpace() throws {
        let dish = try #require(KitchenBoardItem(id: "dish-pan-015"))
        let eligible: [Cell] = [
            ore, .item(Item(chain: .relic, level: 5)), .item(Item(chain: .starlight, level: 4)),
            .processed(.tomatoBerryJuice), .converted(.cheese), .kitchen(dish),
        ]
        for cell in eligible {
            var board = Board()
            board[target] = cell
            board[other] = cell
            var game = MergeGame(board: board, energy: Energy(now: now))
            let before = game
            #expect(MergeGame.salePrice(for: cell) == 1)
            #expect(game.sell(at: target, expected: cell))
            board[target] = .empty
            #expect(game.board == board)
            expectState(game, comparedTo: before, credited: 1)
        }
    }

    @Test func protectedCellsCannotBeSold() {
        let protected: [Cell] = [
            .empty, .scrap, .item(.lighthouseEmber), .generator(Generator(chain: .miner)),
            .ranch, .special(SpecialGenerator(kind: .crate, level: 1)),
            .energyBox(EnergyBox()), .energyPiece(.hundred),
        ]
        for cell in protected {
            var board = Board()
            board[target] = cell
            var game = MergeGame(board: board, energy: Energy(now: now))
            let before = game
            #expect(MergeGame.salePrice(for: cell) == nil)
            #expect(!game.sell(at: target, expected: cell))
            #expect(game.board == before.board)
            expectState(game, comparedTo: before, credited: 0)
        }
    }

    @Test func invalidCoordinatesAndStaleSelectionLeaveStateIntact() {
        var board = Board()
        board[target] = ore
        var game = MergeGame(board: board, energy: Energy(now: now))
        let before = game
        let invalid = [
            BoardPosition(column: -1, row: 1),
            BoardPosition(column: BoardLayout.columns, row: 0),
            BoardPosition(column: 0, row: BoardLayout.rows),
            BoardPosition(column: Int.max, row: Int.min),
        ]
        for position in invalid { #expect(!game.sell(at: position, expected: ore)) }
        #expect(!game.sell(at: other, expected: ore))
        #expect(!game.sell(at: target, expected: .item(Item(chain: .miner, level: 2))))
        #expect(game.board == before.board)
        expectState(game, comparedTo: before, credited: 0)
    }

    @Test func overflowLeavesItemInPlace() throws {
        var board = Board()
        board[target] = ore
        board[other] = ore
        let original = MergeGame(board: board, energy: Energy(now: now))
        var game = try restoredFixture(original, credits: Int.max - 1)
        try #require(game.station.credits == Int.max - 1)
        try #require(game.sell(at: target, expected: ore))
        #expect(game.station.credits == Int.max)
        #expect(game.board[target] == .empty)
        let before = game
        #expect(!game.sell(at: other, expected: ore))
        #expect(game.board == before.board)
        expectState(game, comparedTo: before, credited: 0)
    }

    @Test func pendingRanchOccupiesFreedCellOnce() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[target] = ore
        let original = MergeGame(board: board, energy: Energy(now: now), chapter: 3)
        var game = try restoredFixture(original, credits: 7, campCompleted: true)
        try #require(game.isRanchPending)
        let before = game
        try #require(game.sell(at: target, expected: ore))
        board[target] = .ranch
        #expect(game.board == board)
        #expect(!game.isRanchPending)
        game = try reload(game)
        #expect(!game.sell(at: target, expected: ore))
        #expect(game.board == board)
        expectState(game, comparedTo: before, credited: 1)
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func restoredFixture(_ game: MergeGame, credits: Int, campCompleted: Bool = false) throws -> MergeGame {
        let encoded = try JSONEncoder().encode(game)
        var save = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var station = try #require(save["station"] as? [String: Any])
        station["credits"] = credits
        if campCompleted {
            station["construction"] = ["stages": [String(Building.caravanCamp): 3]]
        }
        save["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: save))
    }

    private func expectState(_ game: MergeGame, comparedTo before: MergeGame, credited: Int) {
        var expectedStation = before.station
        if credited > 0 { expectedStation.credit(.credits(credited)) }
        #expect(game.station.credits == before.station.credits + credited)
        #expect(game.station == expectedStation)
        #expect(game.discovered == before.discovered)
        #expect(game.energy == before.energy)
        #expect(game.multiplier == before.multiplier)
        #expect(game.storage == before.storage)
        #expect(game.storageCapacity == before.storageCapacity)
        #expect(game.pendingSpecials == before.pendingSpecials)
        #expect(game.starlightSlots == before.starlightSlots)
        #expect(game.seasonPass == before.seasonPass)
    }
}
