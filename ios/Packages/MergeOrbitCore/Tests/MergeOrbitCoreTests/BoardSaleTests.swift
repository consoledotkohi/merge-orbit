import Foundation
import Testing
@testable import MergeOrbitCore

struct BoardSaleTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let target = BoardPosition(column: 0, row: 0)
    private let other = BoardPosition(column: 1, row: 0)
    private let ore = Cell.item(Item(chain: .miner, level: 1))

    @Test(arguments: [("icecream-12", 12), ("dumpling-1", 1)])
    func fullBoardSaleFreesExactlyOneCellAndSurvivesReload(id: String, price: Int) throws {
        let iceCream = try #require(KitchenBoardItem(id: "icecream-12"))
        let selected = Cell.kitchen(try #require(KitchenBoardItem(id: id)))
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .kitchen(iceCream) }
        board[target] = selected
        var game = MergeGame(board: board, energy: Energy(current: 37, now: now), chapter: 3)
        game = try reload(game)
        let before = game
        try #require(before.board.isStuck)
        #expect(MergeGame.salePrice(for: selected) == price)
        try #require(game.sell(at: target, expected: selected))
        board[target] = .empty
        for _ in 0..<2 {
            #expect(game.board == board)
            #expect(game.board.emptyCount == 1)
            #expect(!game.sell(at: target, expected: selected))
            expectState(game, comparedTo: before, credited: price)
            game = try reload(game)
        }
        #expect(game.board == board)
        expectState(game, comparedTo: before, credited: price)
    }

    @Test func eligibleCellsSellWithEmptySpace() throws {
        let dish = try #require(KitchenBoardItem(id: "dish-pan-015"))
        let eligible: [(Cell, Int)] = [
            (ore, 1), (.item(Item(chain: .relic, level: 5)), 5), (.item(Item(chain: .starlight, level: 4)), 4),
            (.processed(.tomatoBerryJuice), 1), (.kitchen(dish), 1),
            (.converted(.whippedCream), 1), (.converted(.freshCream), 2),
            (.converted(.cheese), 3), (.converted(.butter), 4),
            (.converted(.beetSprout), 1), (.converted(.beet), 2),
            (.converted(.groundBeef), 1), (.converted(.cornKernels), 1), (.converted(.appleSlices), 1),
        ]
        for (cell, price) in eligible {
            var board = Board()
            board[target] = cell
            board[other] = cell
            var game = MergeGame(board: board, energy: Energy(now: now))
            let before = game
            #expect(MergeGame.salePrice(for: cell) == price)
            try #require(game.sell(at: target, expected: cell))
            board[target] = .empty
            #expect(!game.sell(at: target, expected: cell))
            #expect(game.board == board)
            expectState(game, comparedTo: before, credited: price)
        }
    }

    @Test(arguments: [("icecream-2", 2), ("dumpling-3", 3)])
    func saleAndDeliveryCannotBothConsumeTheLastOrderedStock(id: String, saleCredits: Int) throws {
        let stock = try #require(Cell(ingredientID: id))
        var board = Board()
        board[target] = stock
        var issued = MergeGame(board: board, energy: Energy(now: now), chapter: 3)
        issued.refreshDay(now: now)
        let order = try #require(issued.station.orders.first { $0.requiredCells == [stock] })
        try #require(order.isReady(on: issued.board))
        let orderCredits = issued.station.reward(for: order, at: now).credits
        let initialCredits = issued.station.credits
        board[target] = .empty
        var rng = FixedRandom(value: .max)

        var sold = issued
        try #require(sold.sell(at: target, expected: stock))
        sold = try reload(sold)
        #expect(sold.board == board)
        #expect(sold.station.credits == initialCredits + saleCredits)
        let restoredOrder = try #require(sold.station.orders.first { $0.id == order.id })
        #expect(restoredOrder == order)
        #expect(!restoredOrder.isReady(on: sold.board))
        let soldStation = sold.station
        #expect(sold.deliver(orderID: order.id, now: now, using: &rng) == nil)
        #expect(sold.station == soldStation)
        #expect(!sold.sell(at: target, expected: stock))
        try #require(sold.replaceOrder(id: order.id, now: restoredOrder.freeReplacementAt, maxCost: 0))
        #expect(sold.station.orders.count == issued.station.orders.count)
        #expect(!sold.station.orders.contains { $0.id == order.id || $0.requiredCells.contains(stock) })
        #expect(sold.station.credits == initialCredits + saleCredits)
        #expect(sold.board == board)

        var delivered = issued
        let receipt = try #require(delivered.deliver(orderID: order.id, now: now, using: &rng))
        #expect(receipt.positions == [target])
        #expect(receipt.credits == orderCredits)
        #expect(delivered.station.credits == initialCredits + orderCredits)
        let deliveredStation = delivered.station
        #expect(!delivered.sell(at: target, expected: stock))
        #expect(delivered.deliver(orderID: order.id, now: now, using: &rng) == nil)
        #expect(delivered.station == deliveredStation)
        #expect(delivered.board == board)
    }

    @Test func salePriceFollowsProductionLevelAcrossLegacyMergeBoundary() throws {
        let levelEight = Cell.item(Item(chain: .cometTank, level: 8))
        let levelNine = Cell.kitchen(try #require(KitchenBoardItem(id: "drink-9")))
        #expect(MergeGame.merge(levelEight, levelEight) == levelNine)

        var board = Board()
        board[target] = levelEight
        board[other] = levelNine
        var game = try reload(MergeGame(board: board, energy: Energy(now: now)))
        let before = game
        #expect(MergeGame.salePrice(for: game.board[target]) == 8)
        #expect(MergeGame.salePrice(for: game.board[other]) == 9)
        try #require(game.sell(at: target, expected: levelEight))
        expectState(game, comparedTo: before, credited: 8)
        try #require(game.sell(at: other, expected: levelNine))
        game = try reload(game)
        board[target] = .empty
        board[other] = .empty
        #expect(game.board == board)
        expectState(game, comparedTo: before, credited: 17)
    }

    @Test func protectedCellsCannotBeSold() {
        let protected: [Cell] = [
            .empty, .scrap, .item(.lighthouseEmber), .generator(Generator(chain: .miner)),
            .ranch, .mill, .special(SpecialGenerator(kind: .crate, level: 1)),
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

    @Test func multiCoinOverflowLeavesItemInPlace() throws {
        let levelNine = Cell.kitchen(try #require(KitchenBoardItem(id: "drink-9")))
        let levelTwelve = Cell.kitchen(try #require(KitchenBoardItem(id: "icecream-12")))
        var board = Board()
        board[target] = levelNine
        board[other] = levelTwelve
        let original = MergeGame(board: board, energy: Energy(now: now))
        var game = try restoredFixture(original, credits: Int.max - 9)
        try #require(game.station.credits == Int.max - 9)
        let before = game
        #expect(!game.sell(at: other, expected: levelTwelve))
        #expect(game.board == before.board)
        expectState(game, comparedTo: before, credited: 0)

        try #require(game.sell(at: target, expected: levelNine))
        game = try reload(game)
        board[target] = .empty
        #expect(!game.sell(at: other, expected: levelTwelve))
        #expect(game.board == board)
        expectState(game, comparedTo: before, credited: 9)
    }

    @Test func pendingRanchOccupiesFreedCellOnce() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[target] = ore
        let original = MergeGame(board: board, energy: Energy(now: now), chapter: 2)
        var game = try restoredFixture(original, credits: 7, pierCompleted: true)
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

    private func restoredFixture(_ game: MergeGame, credits: Int, pierCompleted: Bool = false) throws -> MergeGame {
        let encoded = try JSONEncoder().encode(game)
        var save = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var station = try #require(save["station"] as? [String: Any])
        station["credits"] = credits
        if pierCompleted {
            station["construction"] = ["stages": [String(Building.icePier): 3]]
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
