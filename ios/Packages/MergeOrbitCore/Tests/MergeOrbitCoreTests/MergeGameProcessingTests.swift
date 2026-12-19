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

    @Test func machineJobsRemainIndependentAcrossReload() throws {
        let recipePositions = Array(BoardLayout.allPositions.prefix(10))
        let recipes: [ProcessedItem] = [
            .sproutSmoothie, .roastedTomato, .cometSorbet, .mushroomSaute, .mushroomGratin
        ]
        var board = Board()
        for (index, recipe) in recipes.enumerated() {
            board[recipePositions[index * 2]] = .item(recipe.ingredients[0])
            board[recipePositions[index * 2 + 1]] = .item(recipe.ingredients[1])
        }
        var game = try edited(MergeGame(board: board, energy: Energy(now: now), chapter: 3)) { _, station in
            station["construction"] = ["stages": ["12": 3, "14": 3, "22": 3, "32": 3]]
        }
        for (index, recipe) in recipes.dropLast().enumerated() {
            #expect(game.isProcessingUnlocked(recipe))
            let outcome189 = game.startProcessing(recipePositions[index * 2 + 1], recipePositions[index * 2], now: now)
            #expect(outcome189)
        }
        let outcome191 = game.startProcessing(recipePositions[8], recipePositions[9], now: now)
        #expect(!outcome191)
        #expect(game.board[recipePositions[8]] == board[recipePositions[8]])
        #expect(game.board[recipePositions[9]] == board[recipePositions[9]])

        game = try reload(game)
        for recipe in recipes.dropLast() {
            #expect(game.processingItem(for: recipe.machine) == recipe)
        }
        let outcome199 = game.cancelProcessing(for: .pan, now: now + 1)
        #expect(outcome199)
        #expect(game.board[recipePositions[0]] == .item(ProcessedItem.mushroomSaute.ingredients[0]))
        #expect(game.board[recipePositions[1]] == .item(ProcessedItem.mushroomSaute.ingredients[1]))
        game.resume(now: now + 45)
        #expect(game.processingPhase(for: .mixer, now: now + 45) == .ready(.sproutSmoothie))
        #expect(game.processingDuration(for: .mixer) == 15)
        #expect(game.processingPhase(for: .oven, now: now + 45) == .ready(.roastedTomato))
        #expect(game.claimProcessing(for: .freezer, now: now + 45) == .claimed(at: recipePositions[2]))
        #expect(game.board[recipePositions[2]] == .processed(.cometSorbet))
        game = try reload(game)
        #expect(game.claimProcessing(for: .freezer, now: now + 45) == .notReady)
        #expect(game.processingItem(for: .pan) == nil)
    }

    @Test func persistedMachineJobsValidateRecipeAndAllUnlocks() throws {
        let game = try makeGame()
        let ovenJob: [String: Any] = ["output": "mushroom-gratin", "remaining": 45, "observedAt": 0]
        let stages = ["12": 3, "14": 3, "32": 3]
        let loaded = try edited(game) { json, station in
            station["construction"] = ["stages": stages]
            json["processingMachines"] = ["oven": ["job": ovenJob]]
        }
        #expect(loaded.processingItem(for: .oven) == .mushroomGratin)
        #expect(loaded.isProcessingUnlocked(.mushroomGratin))

        let loungeOnly = try edited(game) { _, station in
            station["construction"] = ["stages": ["12": 3, "14": 3]]
        }
        #expect(loungeOnly.isProcessingUnlocked(.roastedTomato))
        #expect(!loungeOnly.isProcessingUnlocked(.mushroomGratin))
        #expect(throws: DecodingError.self) {
            try edited(loungeOnly) { json, _ in
                json["processingMachines"] = ["oven": ["job": ovenJob]]
            }
        }
        for invalidSlot in ["mixer", "pan", "unknown"] {
            #expect(throws: DecodingError.self) {
                try edited(game) { json, station in
                    station["construction"] = ["stages": stages]
                    json["processingMachines"] = [invalidSlot: ["job": ovenJob]]
                }
            }
        }
    }

    @Test(arguments: [ProcessedItem.tomatoBerryJuice, .sproutSmoothie])
    func onlyMatchingOutputBlocksReplacement(orderOutput: ProcessedItem) throws {
        let recipe = ProcessedItem.sproutSmoothie
        var board = Board()
        board[first] = .item(recipe.ingredients[0])
        board[second] = .item(recipe.ingredients[1])
        let order = SupplyOrder(id: 1, item: stored, isDaily: false, freeReplacementAt: now, processedItem: orderOutput)
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        var game = try edited(MergeGame(board: board, energy: Energy(now: now))) { _, station in
            station["orders"] = orders
            station["construction"] = ["stages": ["12": 3]]
        }
        #expect(game.orderReplacementCost(id: order.id, now: now) == 0)
        let outcome257 = game.startProcessing(first, second, now: now)
        #expect(outcome257)
        #expect(game.orderReplacementCost(id: order.id, now: now) == (orderOutput == recipe ? nil : 0))
        let outcome259 = game.cancelProcessing(for: .mixer, now: now)
        #expect(outcome259)
        #expect(game.orderReplacementCost(id: order.id, now: now) == (orderOutput == recipe ? nil : 0))
    }
}
