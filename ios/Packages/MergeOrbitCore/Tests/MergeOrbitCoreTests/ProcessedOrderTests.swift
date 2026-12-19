import Foundation
import Testing
@testable import MergeOrbitCore

struct ProcessedOrderTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let firstIngredientPosition = BoardPosition(column: 0, row: 0)
    private let secondIngredientPosition = BoardPosition(column: 1, row: 0)
    private let ironPosition = BoardPosition(column: 2, row: 0)
    private let producerPosition = BoardPosition(column: 3, row: 0)
    private let iron = Item(chain: .miner, level: 2)
    private let output = ProcessedItem.sproutSmoothie

    private func gameBeforeNextBatch(
        chapter: Int = 1, greenhouse: Bool, packed: Bool = false, withHydrofarm: Bool = true,
        previousBatch: Int = 3, recipe: ProcessedItem = .sproutSmoothie
    ) throws -> MergeGame {
        var board = Board()
        if packed {
            for position in BoardLayout.allPositions { board[position] = .scrap }
        }
        board[firstIngredientPosition] = .item(recipe.ingredients[0])
        board[secondIngredientPosition] = .item(recipe.ingredients[1])
        board[ironPosition] = .item(iron)
        board[producerPosition] = .generator(Generator(chain: .miner))
        if withHydrofarm {
            board[BoardPosition(column: 4, row: 0)] = .generator(Generator(chain: .hydrofarm))
        }
        let initial = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
        let id = try #require(initial.station.orders.last?.id)
        let order = SupplyOrder(id: id, item: iron, isDaily: false, freeReplacementAt: now)
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        return try edited(initial) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [4], "completed": 4, "earnedCredits": 80]
            station["lastCompletedOrderBatch"] = ["number": previousBatch - 1, "total": 5, "earnedCredits": 90, "bonusCredits": 9]
            if greenhouse { station["construction"] = ["stages": ["12": 3]] }
        }
    }

    private func completePreviousBatch(_ game: inout MergeGame) throws {
        let number = game.station.orderBatch.number
        let id = try #require(game.station.orders.first?.id)
        let result = game.deliver(orderID: id, now: now)
        let delivery = try #require(result)
        #expect(delivery.completedOrderBatch?.number == number)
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
            #expect(order.requiredCells == [.item(iron), .processed(output)])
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

    @Test func earlyBatchAndMissingIngredientProducerSkipMixedOrders() throws {
        var early = try gameBeforeNextBatch(greenhouse: true, previousBatch: 2)
        try completePreviousBatch(&early)
        #expect(early.station.orders.allSatisfy { $0.processedItem == nil })

        var missing = try gameBeforeNextBatch(greenhouse: true, withHydrofarm: false)
        try completePreviousBatch(&missing)
        #expect(missing.station.orders.allSatisfy { $0.processedItem == nil })
    }

    @Test(arguments: [false, true])
    func chapterTwoHeavyRecipeRequiresStock(stocked: Bool) throws {
        var game = try gameBeforeNextBatch(chapter: 2, greenhouse: true)
        if stocked {
            var board = game.board
            board[BoardPosition(column: 5, row: 0)] = .processed(.tomatoBerryJuice)
            for position in BoardLayout.allPositions where (2...3).contains(position.row) {
                board[position] = .item(Item(chain: .miner, level: 3))
            }
            let savedBoard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
            game = try edited(game) { json, _ in json["board"] = savedBoard }
        }
        try completePreviousBatch(&game)
        let mixed = game.station.orders.filter { $0.processedItem != nil }
        #expect(mixed.count == 1)
        #expect(mixed.first?.processedItem == (stocked ? .tomatoBerryJuice : .sproutSmoothie))
    }

    @Test(arguments: Array(ProcessedItem.allCases.indices))
    func chapterFourRotatesAllEightRecipesAndKeepsFeaturedSlot(offset: Int) throws {
        var game = try gameBeforeNextBatch(chapter: 4, greenhouse: true, previousBatch: 3 + offset)
        var board = game.board
        for (index, chain) in [ItemChain.cometTank, .sporeFarm, .cargoDock].enumerated() {
            board[BoardPosition(column: index, row: 1)] = .generator(Generator(chain: chain))
        }
        let savedBoard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
        game = try edited(game) { json, station in
            json["board"] = savedBoard
            station["construction"] = ["stages": ["12": 3, "14": 3, "15": 2, "22": 3, "32": 3, "44": 3]]
        }
        try completePreviousBatch(&game)
        let orders = game.station.orders
        #expect(orders.count == 7)
        #expect(orders[1].isExpress(at: now))
        #expect(orders[2].isDaily)
        #expect(orders[4].items.contains { $0.chain == .cargoDock })
        #expect(orders.compactMap(\.processedItem) == [ProcessedItem.allCases[offset]])
        #expect(orders.last?.requiredCells.count == 2)
    }

    @Test func gratinRequiresBothBuildingsEvenWithItsProducerInstalled() throws {
        var game = try gameBeforeNextBatch(chapter: 4, greenhouse: false, previousBatch: 6)
        var board = game.board
        board[BoardPosition(column: 0, row: 1)] = .generator(Generator(chain: .sporeFarm))
        let savedBoard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
        game = try edited(game) { json, station in
            json["board"] = savedBoard
            station["construction"] = ["stages": ["14": 3]]
        }
        try completePreviousBatch(&game)
        #expect(game.station.orders.compactMap(\.processedItem) == [.roastedTomato])
    }

    @Test func fullBoardPreservesReadyOutputUntilClaimAndSave() throws {
        let output = ProcessedItem.tomatoBerryJuice
        var game = try gameBeforeNextBatch(greenhouse: true, packed: true, recipe: output)
        let started = game.startProcessing(firstIngredientPosition, secondIngredientPosition, now: now)
        #expect(started)
        // 실제 난수면 약 10% 확률로 철(레벨 2)이 생산돼 도감에 들어가므로 상위 레벨 굴림을 고정해 막는다
        var rng = FixedRandom(value: .max)
        _ = game.tapGenerator(at: producerPosition, now: now, using: &rng)
        _ = game.tapGenerator(at: producerPosition, now: now, using: &rng)
        let readyAt = now + 15
        #expect(game.claimProcessing(now: readyAt) == .boardFull)
        game = try reload(game)
        #expect(game.processingPhase(now: now) == .ready(output))
        #expect(game.store(from: ironPosition) == .success)
        #expect(game.claimProcessing(now: readyAt) == .claimed(at: ironPosition))
        #expect(game.claimProcessing(now: readyAt) == .notReady)
        #expect(game.board[ironPosition] == .processed(output))
        #expect(game.drag(from: ironPosition, to: firstIngredientPosition) == .swapped)
        game.sortBoard()
        game = try reload(game)
        #expect(game.board.count(of: output) == 1)
        #expect(game.processingPhase(now: readyAt) == .idle)
        #expect(MergeGame.merge(.processed(output), .processed(output)) == nil)
        #expect(MergeGame.merge(.processed(output), .item(.lighthouseEmber)) == nil)
        #expect(!game.discovered.contains(iron))
    }

    @Test func mixedDeliveryRequiresBothCellsAndRewardsOnlyOnceAcrossReload() throws {
        var game = try gameBeforeNextBatch(greenhouse: true)
        try completePreviousBatch(&game)
        let order = try #require(game.station.orders.first { $0.processedItem == output })
        let started = game.startProcessing(firstIngredientPosition, secondIngredientPosition, now: now)
        #expect(started)
        let readyAt = now + 15
        #expect(game.claimProcessing(now: readyAt) == .claimed(at: firstIngredientPosition))
        #expect(game.deliver(orderID: order.id, now: readyAt) == nil)
        #expect(game.board.count(of: output) == 1)

        var board = game.board
        board[ironPosition] = .item(iron)
        let savedBoard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
        game = try edited(game) { json, _ in json["board"] = savedBoard }
        let goldBefore = game.station.credits
        let result = game.deliver(orderID: order.id, now: readyAt)
        let delivery = try #require(result)
        #expect(delivery.positions == [ironPosition, firstIngredientPosition])
        #expect(delivery.order.value == 8)
        #expect(delivery.reward == OrderReward(credits: 36, experience: 12, darkMatter: 0))
        #expect(game.station.credits == goldBefore + delivery.credits)
        #expect(game.board.count(of: output) == 0)
        #expect(game.board.count(of: iron) == 0)
        game = try reload(game)
        let paidGold = game.station.credits
        #expect(game.deliver(orderID: order.id, now: readyAt) == nil)
        #expect(game.station.credits == paidGold)
    }

    @Test func runningMixedOrderSurvivesDawnWithFullInventoriesAndPaysOnce() throws {
        var game = try gameBeforeNextBatch(greenhouse: true, packed: true)
        var rng = FixedRandom(value: .max)
        let previousOrder = try #require(game.station.orders.first)
        let previousDelivery = game.deliver(orderID: previousOrder.id, now: now, using: &rng)
        try #require(previousDelivery?.completedOrderBatch?.number == 3)

        let reset = game.station.nextReset
        let calendar = Calendar.current
        let resetTime = calendar.dateComponents([.hour, .minute, .second], from: reset)
        #expect(resetTime.hour == 5 && resetTime.minute == 0 && resetTime.second == 0)
        let nextReset = try #require(calendar.date(byAdding: .day, value: 1, to: reset))
        let startedAt = reset - game.processingDuration(for: output.machine)
        let spareFirst = BoardPosition(column: 0, row: 8)
        let spareSecond = BoardPosition(column: 1, row: 8)
        var board = game.board
        board[ironPosition] = .item(iron)
        board[spareFirst] = .item(output.ingredients[0])
        board[spareSecond] = .item(output.ingredients[1])
        let storage = Array(repeating: iron, count: game.storageCapacity)
        let encodedBoard = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
        let encodedStorage = try JSONSerialization.jsonObject(with: JSONEncoder().encode(storage))
        game = try edited(game) { json, station in
            json["board"] = encodedBoard
            json["storage"] = encodedStorage
            station["construction"] = ["stages": ["12": 3, "15": 2]]
            station["dailyCompleted"] = 1
        }
        game.refreshDay(now: startedAt)

        let started = game.startProcessing(firstIngredientPosition, secondIngredientPosition, now: startedAt)
        try #require(started)
        let stone = Item(chain: .miner, level: 1)
        let firstDrop = game.tapGenerator(at: producerPosition, now: startedAt + 1, using: &rng)
        let secondDrop = game.tapGenerator(at: producerPosition, now: startedAt + 1, using: &rng)
        try #require(firstDrop == .produced(stone, at: secondIngredientPosition))
        try #require(secondDrop == .produced(stone, at: firstIngredientPosition))
        let packedBoard = game.board
        try #require(packedBoard.emptyCount == 0 && game.storage.count == game.storageCapacity)
        let mixed = try #require(game.station.orders.first { $0.processedItem == output })
        let oldDaily = try #require(game.station.orders.first { $0.isDaily })
        let oldStation = game.station
        var legacy = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        var legacyStation = try #require(legacy["station"] as? [String: Any])
        var legacyOrders = try #require(legacyStation["orders"] as? [[String: Any]])
        let mixedIndex = try #require(legacyOrders.firstIndex { $0["id"] as? Int == mixed.id })
        legacyOrders[mixedIndex]["additionalItems"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode([stone]))
        legacyStation["orders"] = legacyOrders
        legacy["station"] = legacyStation
        let saved = try JSONSerialization.data(withJSONObject: legacy)

        func resumed(at time: Date) throws -> MergeGame {
            var restored = try JSONDecoder().decode(MergeGame.self, from: saved)
            restored.resume(now: time)
            return restored
        }

        var before = try resumed(at: reset - 1)
        #expect(before.processingPhase(now: reset - 1) == .running(remaining: 1))
        #expect(before.claimProcessing(now: reset - 1) == .notReady)
        #expect(before.station == oldStation)
        #expect(before.station.dailyCompleted == 1)

        var atReset = try resumed(at: reset)
        #expect(atReset.processingPhase(now: reset) == .ready(output))
        #expect(atReset.claimProcessing(now: reset) == .boardFull)
        #expect(atReset.station.dailyCompleted == 0)
        #expect(atReset.station.nextReset == nextReset)
        #expect(atReset.station.orderBatch == oldStation.orderBatch)
        let newDaily = try #require(atReset.station.orders.first { $0.isDaily })
        #expect(newDaily.id != oldDaily.id)
        #expect((1...2).contains(newDaily.requiredCells.count))
        #expect(atReset.station.displayOrders.filter(\.isDaily) == [newDaily])
        #expect(atReset.station.displayOrders.filter { !$0.isDaily } == oldStation.displayOrders.filter { !$0.isDaily })

        let afterReset = reset + 1
        var resetThenReloaded = try reload(atReset)
        resetThenReloaded.resume(now: afterReset)
        #expect(resetThenReloaded.station == atReset.station)

        game = try resumed(at: afterReset)
        #expect(game.processingPhase(now: afterReset) == .ready(output))
        #expect(game.claimProcessing(now: afterReset) == .boardFull)
        #expect(game.station.dailyCompleted == 0)
        #expect(game.station.nextReset == nextReset)
        #expect(game.station.orderBatch == oldStation.orderBatch)
        #expect(game.station.displayOrders.map(\.id) == atReset.station.displayOrders.map(\.id))
        #expect(game.station.displayOrders.filter { !$0.isDaily } == atReset.station.displayOrders.filter { !$0.isDaily })
        for restored in [before, atReset, game] {
            #expect(restored.board == packedBoard)
            #expect(restored.storage == storage)
            #expect(restored.station.orders.first { $0.id == mixed.id } == mixed)
        }

        let afterResetStation = game.station
        game = try reload(game)
        game.resume(now: afterReset)
        #expect(game.station == afterResetStation)
        _ = game.drag(from: firstIngredientPosition, to: secondIngredientPosition)
        let free = try #require(BoardLayout.allPositions.first { game.board[$0] == .empty })
        #expect(game.claimProcessing(now: afterReset) == .claimed(at: free))
        #expect(game.claimProcessing(now: afterReset) == .notReady)
        game = try reload(game)
        game.resume(now: afterReset)
        #expect(game.claimProcessing(now: afterReset) == .notReady)
        #expect(game.board.count(of: output) == 1)
        #expect(game.station == afterResetStation)

        let beforeDelivery = game.station
        let points = game.seasonPass.points
        // 재료 칸 둘을 합친 철도 같은 철이다. 납품은 보드 순서상 앞선 철(합쳐진 칸)을 먼저 쓴다.
        let mergedIronPosition = secondIngredientPosition
        #expect(game.board[mergedIronPosition] == .item(iron))
        let result = game.deliver(orderID: mixed.id, now: afterReset, using: &rng)
        let delivery = try #require(result)
        #expect(delivery.positions == [mergedIronPosition, free])
        #expect(delivery.reward == OrderReward(credits: 36, experience: 12, darkMatter: 0))
        #expect(game.station.credits == beforeDelivery.credits + 36)
        #expect(game.station.experience == beforeDelivery.experience + 12)
        #expect(game.station.darkMatter == beforeDelivery.darkMatter)
        #expect(game.station.deliveries == beforeDelivery.deliveries + 1)
        #expect(game.seasonPass.points == points + mixed.value)
        #expect(game.board[mergedIronPosition] == .empty && game.board[free] == .empty)
        #expect(game.board[ironPosition] == .item(iron))
        #expect(game.board[spareFirst] == .item(output.ingredients[0]))
        #expect(game.board[spareSecond] == .item(output.ingredients[1]))
        #expect(game.storage == storage)

        let deliveredStation = game.station
        let deliveredBoard = game.board
        let deliveredSeason = game.seasonPass
        #expect(game.deliver(orderID: mixed.id, now: afterReset, using: &rng) == nil)
        game = try reload(game)
        game.resume(now: afterReset)
        #expect(game.deliver(orderID: mixed.id, now: afterReset, using: &rng) == nil)
        #expect(game.claimProcessing(now: afterReset) == .notReady)
        #expect(game.station == deliveredStation)
        #expect(game.board == deliveredBoard)
        #expect(game.seasonPass == deliveredSeason)
        #expect(game.storage == storage)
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
        let started = startedGame.startProcessing(firstIngredientPosition, secondIngredientPosition, now: now)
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

    @Test func unrelatedJobInSameMixerLeavesLastMixedOrderReplaceable() throws {
        let unrelated = ProcessedItem.tomatoBerryJuice
        var game = try gameBeforeNextBatch(greenhouse: true, recipe: unrelated)
        try completePreviousBatch(&game)
        let order = try #require(game.station.orders.first { $0.processedItem == output })
        game = try retainOnly(order, in: game)
        let started = game.startProcessing(firstIngredientPosition, secondIngredientPosition, now: now)
        try #require(started)
        #expect(game.orderReplacementCost(id: order.id, now: now) == 0)
        let cancelled = game.cancelProcessing(now: now)
        try #require(cancelled)
        game = try reload(game)
        #expect(game.orderReplacementCost(id: order.id, now: now) == 0)
    }
}
