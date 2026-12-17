import Foundation
import Testing
@testable import MergeOrbitCore

struct ProcessedOrderTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let tomatoPosition = BoardPosition(column: 0, row: 0)
    private let berryPosition = BoardPosition(column: 1, row: 0)
    private let platePosition = BoardPosition(column: 2, row: 0)
    private let producerPosition = BoardPosition(column: 3, row: 0)
    private let plate = Item(chain: .miner, level: 3)
    private let output = ProcessedItem.tomatoBerryJuice

    private func gameBeforeNextBatch(chapter: Int = 1, greenhouse: Bool, packed: Bool = false) throws -> MergeGame {
        var board = Board()
        if packed {
            for position in BoardLayout.allPositions { board[position] = .scrap }
        }
        board[tomatoPosition] = .item(output.ingredients[0])
        board[berryPosition] = .item(output.ingredients[1])
        board[platePosition] = .item(plate)
        board[producerPosition] = .generator(Generator(chain: .miner))
        let initial = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
        let id = try #require(initial.station.orders.last?.id)
        let order = SupplyOrder(id: id, item: plate, isDaily: false, freeReplacementAt: now)
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        return try edited(initial) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [4], "completed": 4, "earnedCredits": 80]
            station["lastCompletedOrderBatch"] = ["number": 1, "total": 5, "earnedCredits": 90, "bonusCredits": 9]
            if greenhouse { station["construction"] = ["stages": ["12": 3]] }
        }
    }

    private func completePreviousBatch(_ game: inout MergeGame) throws {
        let id = try #require(game.station.orders.first?.id)
        let result = game.deliver(orderID: id, now: now)
        let delivery = try #require(result)
        #expect(delivery.completedOrderBatch?.number == 2)
    }

    private func retainOnly(_ order: SupplyOrder, in game: MergeGame) throws -> MergeGame {
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        return try edited(game) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [4], "completed": 4, "earnedCredits": 80]
        }
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    @Test(arguments: [false, true])
    func mixedOrderAppearsOnlyInNewUnlockedBatch(greenhouse: Bool) throws {
        var game = try gameBeforeNextBatch(greenhouse: greenhouse)
        #expect(game.station.orders.allSatisfy { $0.processedItem == nil })
        try completePreviousBatch(&game)
        let mixed = game.station.orders.filter { $0.processedItem != nil }
        #expect(mixed.count == (greenhouse ? 1 : 0))
        #expect(game.station.orders.count == 5)
        #expect(try reload(game).station.orders == game.station.orders)
        if let order = mixed.first {
            #expect(order.requiredCells == [.item(plate), .processed(output)])
            #expect(order.isMixed)
            #expect(!order.isExpress(at: now))
            #expect(!order.isDaily)
            #expect(game.orderReplacementCost(id: order.id, now: now) == nil)
        }
    }

    @Test func chapterSevenKeepsItsExistingOrderSet() throws {
        var game = try gameBeforeNextBatch(chapter: 7, greenhouse: true)
        try completePreviousBatch(&game)
        #expect(game.station.orders.count == 8)
        #expect(game.station.orders.allSatisfy { $0.processedItem == nil })
        #expect(try reload(game).station.orders == game.station.orders)
    }

    @Test func fullBoardPreservesReadyOutputUntilClaimAndSave() throws {
        var game = try gameBeforeNextBatch(greenhouse: true, packed: true)
        let started = game.startProcessing(tomatoPosition, berryPosition, now: now)
        #expect(started)
        _ = game.tapGenerator(at: producerPosition, now: now)
        _ = game.tapGenerator(at: producerPosition, now: now)
        let readyAt = now + 15
        #expect(game.claimProcessing(now: readyAt) == .boardFull)
        game = try reload(game)
        #expect(game.processingPhase(now: now) == .ready(output))
        #expect(game.store(from: platePosition) == .success)
        #expect(game.claimProcessing(now: readyAt) == .claimed(at: platePosition))
        #expect(game.claimProcessing(now: readyAt) == .notReady)
        #expect(game.board[platePosition] == .processed(output))
        #expect(game.drag(from: platePosition, to: tomatoPosition) == .swapped)
        game.sortBoard()
        game = try reload(game)
        #expect(game.board.count(of: output) == 1)
        #expect(game.processingPhase(now: readyAt) == .idle)
        #expect(MergeGame.merge(.processed(output), .processed(output)) == nil)
        #expect(MergeGame.merge(.processed(output), .item(.lighthouseEmber)) == nil)
        #expect(!game.discovered.contains(plate))
    }

    @Test func mixedDeliveryRequiresBothCellsAndRewardsOnlyOnceAcrossReload() throws {
        var game = try gameBeforeNextBatch(greenhouse: true)
        try completePreviousBatch(&game)
        let order = try #require(game.station.orders.first { $0.processedItem == output })
        let started = game.startProcessing(tomatoPosition, berryPosition, now: now)
        #expect(started)
        let readyAt = now + 15
        #expect(game.claimProcessing(now: readyAt) == .claimed(at: tomatoPosition))
        #expect(game.deliver(orderID: order.id, now: readyAt) == nil)
        #expect(game.board.count(of: output) == 1)

        var board = game.board
        board[platePosition] = .item(plate)
        let savedBoard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
        game = try edited(game) { json, _ in json["board"] = savedBoard }
        let goldBefore = game.station.credits
        let result = game.deliver(orderID: order.id, now: readyAt)
        let delivery = try #require(result)
        #expect(delivery.positions == [platePosition, tomatoPosition])
        #expect(delivery.order.value == 28)
        #expect(delivery.reward == OrderReward(credits: 126, experience: 42, darkMatter: 0))
        #expect(game.station.credits == goldBefore + delivery.credits)
        #expect(game.board.count(of: output) == 0)
        #expect(game.board.count(of: plate) == 0)
        game = try reload(game)
        let paidGold = game.station.credits
        #expect(game.deliver(orderID: order.id, now: readyAt) == nil)
        #expect(game.station.credits == paidGold)
    }

    @Test func onlyUnstartedLastMixedOrderIsReplacedForFree() throws {
        var game = try gameBeforeNextBatch(greenhouse: true)
        try completePreviousBatch(&game)
        let order = try #require(game.station.orders.first { $0.processedItem == output })
        let earlyReplacement = game.replaceOrder(id: order.id, now: now, maxCost: 50)
        #expect(!earlyReplacement)
        game = try retainOnly(order, in: game)
        #expect(game.orderReplacementCost(id: order.id, now: now) == 0)

        var startedGame = game
        let started = startedGame.startProcessing(tomatoPosition, berryPosition, now: now)
        #expect(started)
        let cancelled = startedGame.cancelProcessing(now: now)
        #expect(cancelled)
        startedGame = try edited(startedGame) { _, station in
            station["construction"] = ["stages": ["12": 3, "15": 2]]
        }
        #expect(startedGame.station.dailyLimit > 0)
        startedGame.resume(now: startedGame.station.nextReset)
        #expect(startedGame.station.orders.count == 1)
        #expect(startedGame.station.orders.first?.processedItem == output)
        #expect(startedGame.station.orders.first?.isDaily == false)
        #expect(startedGame.orderReplacementCost(id: order.id, now: now) == nil)
        let startedReplacement = startedGame.replaceOrder(id: order.id, now: now, maxCost: 50)
        #expect(!startedReplacement)

        let before = game.station.credits
        let replaced = game.replaceOrder(id: order.id, now: now)
        #expect(replaced)
        #expect(game.station.orders.count == 1)
        #expect(game.station.orders.first?.processedItem == nil)
        #expect(game.station.credits == before)
    }
}
