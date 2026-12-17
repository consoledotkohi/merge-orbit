import Foundation
import Testing
@testable import MergeOrbitCore

struct MergeGameProcessingTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let first = BoardPosition(column: 0, row: 0)
    private let second = BoardPosition(column: 1, row: 0)
    private let producer = BoardPosition(column: 2, row: 0)
    private let tomato = Item(chain: .hydrofarm, level: 4)
    private let berry = Item(chain: .hydrofarm, level: 5)
    private let stored = Item(chain: .miner, level: 3)

    private func makeGame(stage: Int = 3, packed: Bool = false, storedCount: Int = 0) throws -> MergeGame {
        var board = Board()
        if packed {
            for position in BoardLayout.allPositions { board[position] = .scrap }
        }
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        board[first] = .item(tomato)
        board[second] = .item(berry)
        let game = MergeGame(board: board, energy: Energy(now: now))
        let order = try #require(game.station.orders.first)
        let replacement = SupplyOrder(id: order.id, item: tomato, additionalItems: [berry],
                                      isDaily: order.isDaily, freeReplacementAt: order.freeReplacementAt)
        let orders = [replacement] + game.station.orders.dropFirst()
        let orderJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(orders))
        let storageJSON = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(Array(repeating: stored, count: storedCount))
        )
        return try edited(game) { json, station in
            json["storage"] = storageJSON
            station["construction"] = ["stages": ["12": stage]]
            station["orders"] = orderJSON
        }
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    @Test func unlockAndConfirmationValidateCurrentBoard() throws {
        var locked = try makeGame(stage: 2)
        let before = locked.board
        #expect(!locked.isProcessingUnlocked)
        let startedWhileLocked = locked.startProcessing(first, second, now: now)
        #expect(!startedWhileLocked)
        #expect(locked.board == before)
        #expect(locked.processingPhase(now: now) == .idle)

        var game = try makeGame()
        #expect(game.isProcessingUnlocked)
        #expect(game.store(from: second) == .success)
        let startedWithoutBerry = game.startProcessing(first, second, now: now)
        #expect(!startedWithoutBerry)
        #expect(game.board[first] == .item(tomato))
        #expect(game.storage == [berry])
        #expect(game.retrieve(slot: 0, to: second) == .success)
        let started = game.startProcessing(second, first, now: now)
        #expect(started)
        #expect(game.processingPhase(now: now) == .running(remaining: 15))
    }

    @Test func reloadRebasesClockAndPreservesFinishedSlot() throws {
        var game = try makeGame()
        let started = game.startProcessing(first, second, now: now)
        #expect(started)
        #expect(game.processingPhase(now: now + 7) == .running(remaining: 8))
        game = try reload(game)
        let earlier = now - 60
        game.resume(now: earlier)
        #expect(game.processingPhase(now: earlier + 3) == .running(remaining: 5))
        game = try reload(game)
        game.resume(now: earlier + 8)
        #expect(game.processingPhase(now: earlier + 8) == .ready(.tomatoBerryJuice))

        game = try reload(game)
        let cancelledReady = game.cancelProcessing(now: earlier)
        #expect(!cancelledReady)
        #expect(game.board[first] == .empty)
        #expect(game.board[second] == .empty)
        #expect(game.processingPhase(now: earlier) == .ready(.tomatoBerryJuice))
    }

    @Test(arguments: [false, true])
    func cancelRespectsRemainingUnlockedStorage(hasRoom: Bool) throws {
        let storedCount = hasRoom ? MergeGame.defaultStorageCapacity - 1 : MergeGame.defaultStorageCapacity
        var game = try makeGame(packed: true, storedCount: storedCount)
        let started = game.startProcessing(first, second, now: now)
        #expect(started)
        _ = game.tapGenerator(at: producer, now: now)
        let empty = try #require(BoardLayout.allPositions.first { game.board[$0] == .empty })
        let boardBefore = game.board
        let storageBefore = game.storage

        #expect(game.cancelProcessing(now: now + 1) == hasRoom)
        game = try reload(game)
        if hasRoom {
            #expect(game.board[empty] == .item(tomato))
            #expect(game.storage == storageBefore + [berry])
            #expect(game.processingPhase(now: now + 1) == .idle)
        } else {
            #expect(game.board == boardBefore)
            #expect(game.storage == storageBefore)
            #expect(game.processingPhase(now: now + 1) == .running(remaining: 14))
        }
    }

    @Test func fullBoardAndStorageKeepBothIngredientsInTheJob() throws {
        var game = try makeGame(packed: true, storedCount: MergeGame.defaultStorageCapacity)
        let started = game.startProcessing(first, second, now: now)
        #expect(started)
        _ = game.tapGenerator(at: producer, now: now)
        _ = game.tapGenerator(at: producer, now: now)
        let boardBefore = game.board
        let storageBefore = game.storage
        #expect(BoardLayout.allPositions.allSatisfy { game.board[$0] != .empty })
        let cancelled = game.cancelProcessing(now: now)
        #expect(!cancelled)
        game = try reload(game)
        #expect(game.board == boardBefore)
        #expect(game.storage == storageBefore)
        #expect(game.processingPhase(now: now) == .running(remaining: 15))
    }

    @Test(arguments: [false, true])
    func orderAndProcessingCannotSpendTheSameIngredients(processFirst: Bool) throws {
        var game = try makeGame()
        let order = try #require(game.station.orders.first)
        #expect(order.isReady(on: game.board))
        if processFirst {
            let started = game.startProcessing(first, second, now: now)
            #expect(started)
            game = try reload(game)
            game.resume(now: now + 1)
            #expect(!order.isReady(on: game.board))
            #expect(game.deliver(orderID: order.id, now: now + 1) == nil)
            let cancelled = game.cancelProcessing(now: now + 1)
            #expect(cancelled)
            #expect(game.deliver(orderID: order.id, now: now + 1) != nil)
        } else {
            #expect(game.deliver(orderID: order.id, now: now) != nil)
            game = try reload(game)
            let startedAfterDelivery = game.startProcessing(first, second, now: now)
            #expect(!startedAfterDelivery)
            #expect(game.processingPhase(now: now) == .idle)
        }
    }

    @Test func missingProcessingPreservesLegacySaveButCorruptStateThrows() throws {
        let game = try makeGame(storedCount: 1)
        var legacy = try edited(game) { json, _ in json.removeValue(forKey: "processing") }
        #expect(legacy.board == game.board)
        #expect(legacy.storage == game.storage)
        #expect(legacy.station.orders == game.station.orders)
        #expect(legacy.processingPhase(now: now) == .idle)
        let started = legacy.startProcessing(first, second, now: now)
        #expect(started)
        #expect(legacy.processingPhase(now: now) == .running(remaining: 15))

        #expect(throws: DecodingError.self) {
            try edited(game) { json, _ in json["processing"] = NSNull() }
        }
        #expect(throws: DecodingError.self) {
            try edited(legacy) { json, _ in
                json["processing"] = ["job": ["remaining": -1, "observedAt": 0]]
            }
        }
        #expect(throws: DecodingError.self) {
            try edited(legacy) { _, station in station["construction"] = ["stages": ["12": 2]] }
        }
    }
}
