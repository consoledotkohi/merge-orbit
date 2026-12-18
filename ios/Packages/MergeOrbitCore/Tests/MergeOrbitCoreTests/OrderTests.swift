import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)
private let first = BoardPosition(column: 0, row: 0)

/// Every chapter-one item occurs nine times, enough for repeat deliveries.
private func stockedGame(lateItems: Bool = false) -> MergeGame {
    var board = Board()
    let catalog = (2...4).flatMap { level in
        [ItemChain.miner, .hydrofarm].map { Item(chain: $0, level: level) }
    }
    for (index, position) in BoardLayout.allPositions.prefix(54).enumerated() {
        board[position] = .item(catalog[index % catalog.count])
    }
    if lateItems {
        for level in 5...7 {
            board[BoardPosition(column: level - 5, row: 8)] = .item(Item(chain: .miner, level: level))
            board[BoardPosition(column: level - 2, row: 8)] = .item(Item(chain: .hydrofarm, level: level))
        }
    }
    return MergeGame(board: board, energy: Energy(current: 12, now: start))
}

// 자원과 진행도는 실제 저장 형식을 통해 주입해 게임에 테스트 전용 API를 두지 않는다.
func funded(_ original: MergeGame, credits: Int = 0, dark: Int = 0,
            chapter: Int = 1, finaleDelivered: Bool = false, lightingEmber: Bool = false) throws -> MergeGame {
    let data = try JSONEncoder().encode(original)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var station = try #require(json["station"] as? [String: Any])
    station["credits"] = credits
    station["darkMatter"] = dark
    if finaleDelivered { station["deliveredFinale"] = true }
    json["station"] = station
    json["chapter"] = chapter
    if lightingEmber {
        json["storage"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(original.storage + [.lighthouseEmber]))
    }
    return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
}

private func finish(_ id: Int, in game: inout MergeGame) throws {
    while true {
        let site = try #require(game.buildings.first { $0.id == id })
        if site.isComplete { return }
        let built = game.build(site, now: start)
        try #require(built)
        if site.stage + 1 == site.maxStage { return }
    }
}

func unlockedGame() throws -> MergeGame {
    var game = try funded(stockedGame(lateItems: true), credits: 12_000)
    try finish(11, in: &game)
    try finish(12, in: &game)
    try finish(15, in: &game)
    return game
}

struct OrderTests {
    @Test(arguments: [0, 1, 2])
    func deliveredCardLeavesFiniteBatchAndNextBatchStartsOnce(index: Int) throws {
        var game = stockedGame()
        var rng = FixedRandom(value: .max)
        var earned = 0
        for completed in 1...5 {
            var expected = game.station.displayOrders
            let order = expected.remove(at: min(index, expected.count - 1))
            let balance = game.station.credits
            let result = game.deliver(orderID: order.id, now: start, using: &rng)
            let delivery = try #require(result)
            earned += delivery.reward.credits
            let shown = game.station.displayOrders
            if completed < 5 {
                #expect(shown == expected)
                #expect(delivery.completedOrderBatch == nil)
                #expect(game.station.orderBatch == OrderBatchProgress(number: 1, total: 5,
                                                                      completed: completed, earnedCredits: earned))
            } else {
                let batch = try #require(delivery.completedOrderBatch)
                #expect(batch == OrderBatchCompletion(number: 1, total: 5, earnedCredits: earned,
                                                      bonusCredits: max(1, earned / 10)))
                #expect(game.station.lastCompletedOrderBatch == batch)
                #expect(shown.count == 5 && shown.allSatisfy { $0.id > 5 })
                #expect(game.station.orderBatch == OrderBatchProgress(number: 2, total: 5,
                                                                      completed: 0, earnedCredits: 0))
            }
            #expect(game.station.credits == balance + delivery.credits)
            if !delivery.leveledUp {
                #expect(delivery.credits == delivery.reward.credits + (delivery.completedOrderBatch?.bonusCredits ?? 0))
            }
            let saved = game.station
            let data = try JSONEncoder().encode(game)
            game = try JSONDecoder().decode(MergeGame.self, from: data)
            #expect(game.station == saved)
            #expect(game.deliver(orderID: order.id, now: start, using: &rng) == nil)
            #expect(game.station == saved)
        }
    }

    @Test func legacyQueueJoinsFirstBatchInSavedDisplayOrder() throws {
        let original = stockedGame()
        let data = try JSONEncoder().encode(original)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        let orders = try #require(station["orders"] as? [[String: Any]])
        station.removeValue(forKey: "batch")
        station["orders"] = Array(orders.prefix(3))
        station["displaySlots"] = [2, 0, 1]
        station["credits"] = 91
        station["deliveries"] = 12
        json["station"] = station

        var game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
        let legacyOrder = [2, 0, 1].map { original.station.orders[$0] }
        #expect(Array(game.station.displayOrders.prefix(3)) == legacyOrder)
        #expect(game.station.credits == 91)
        #expect(game.station.deliveries == 12)
        #expect(game.station.orderBatch == OrderBatchProgress(number: 1, total: 5, completed: 0, earnedCredits: 0))
        let receiptResult = game.deliver(orderID: legacyOrder[1].id, now: start)
        let receipt = try #require(receiptResult)
        #expect(receipt.order == legacyOrder[1])
        #expect(Array(game.station.displayOrders.prefix(2)) == [legacyOrder[0], legacyOrder[2]])
        let saved = try JSONEncoder().encode(game)
        let restored = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(restored.station == game.station)
    }

    @Test func replacementAndResetKeepBatchLedger() throws {
        var game = try unlockedGame()
        let daily = try #require(game.station.orders.first { $0.isDaily })
        let resultResult = game.deliver(orderID: daily.id, now: start)
        let result = try #require(resultResult)
        let progress = game.station.orderBatch
        #expect(progress.earnedCredits == result.reward.credits)
        let remaining = try #require(game.station.orders.first)
        let replaced = game.replaceOrder(id: remaining.id, now: remaining.freeReplacementAt)
        #expect(replaced)
        #expect(game.station.orderBatch == progress)

        let reset = game.station.nextReset
        game.refreshDay(now: reset)
        #expect(game.station.dailyCompleted == 0)
        #expect(game.station.orderBatch == progress)
        var earned = result.reward.credits
        for order in game.station.orders {
            let deliveryResult = game.deliver(orderID: order.id, now: reset)
            let delivery = try #require(deliveryResult)
            earned += delivery.reward.credits
        }
        let batch = try #require(game.station.lastCompletedOrderBatch)
        #expect(batch.earnedCredits == earned)
        #expect(batch.bonusCredits == earned / 10)
    }

    @Test(arguments: [1, 2])
    func lastReadyOrdersSurviveReloadAtDailyReset(remaining: Int) throws {
        var game = try unlockedGame()
        var rng = FixedRandom(value: .max)
        var earned = 0
        for _ in 0..<(game.station.orders.count - remaining) {
            let order = try #require(game.station.orders.first { $0.isDaily } ?? game.station.orders.first)
            let receipt = game.deliver(orderID: order.id, now: start, using: &rng)
            let delivered = try #require(receipt)
            earned += delivered.reward.credits
            #expect(delivered.completedOrderBatch == nil)
        }
        let surviving = game.station.displayOrders
        let progress = game.station.orderBatch
        let reset = game.station.nextReset
        game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        game.resume(now: reset)
        #expect(game.station.dailyCompleted == 0)
        #expect(game.station.orderBatch == progress)
        #expect(game.station.displayOrders.map(\.id) == surviving.map(\.id))
        #expect(game.station.displayOrders.map(\.items) == surviving.map(\.items))
        #expect(game.station.displayOrders.map(\.freeReplacementAt) == surviving.map(\.freeReplacementAt))
        #expect(game.station.displayOrders.filter(\.isDaily).count == 1)

        for (index, order) in surviving.enumerated() {
            let result = game.deliver(orderID: order.id, now: reset, using: &rng)
            let receipt = try #require(result)
            earned += receipt.reward.credits
            if index + 1 == remaining {
                #expect(receipt.completedOrderBatch == OrderBatchCompletion(number: 1, total: 5,
                                                                             earnedCredits: earned, bonusCredits: earned / 10))
            } else {
                #expect(receipt.completedOrderBatch == nil)
            }
            let saved = game.station
            game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
            #expect(game.deliver(orderID: order.id, now: reset, using: &rng) == nil)
            #expect(game.station == saved)
        }
        #expect(game.station.orderBatch == OrderBatchProgress(number: 2, total: 5, completed: 0, earnedCredits: 0))
    }

    @Test func chapterTransitionUsesNewSizeAfterFinishingCurrentBatch() throws {
        var game = try funded(stockedGame(), credits: 12_000)
        let first = try #require(game.station.orders.first)
        let receiptResult = game.deliver(orderID: first.id, now: start)
        let receipt = try #require(receiptResult)
        let progress = game.station.orderBatch
        let remainingIDs = game.station.displayOrders.map(\.id)
        for site in game.buildings { try finish(site.id, in: &game) }
        #expect(game.chapter == 2)
        #expect(game.station.orderBatch == progress)
        #expect(game.station.displayOrders.map(\.id) == remainingIDs)

        var earned = receipt.reward.credits
        for id in remainingIDs {
            let deliveryResult = game.deliver(orderID: id, now: start)
            let delivery = try #require(deliveryResult)
            earned += delivery.reward.credits
        }
        #expect(game.station.lastCompletedOrderBatch == OrderBatchCompletion(number: 1, total: 5,
                                                                             earnedCredits: earned, bonusCredits: earned / 10))
        #expect(game.station.orderBatch == OrderBatchProgress(number: 2, total: 6, completed: 0, earnedCredits: 0))
        #expect(game.station.displayOrders.count == 6)
    }

    @Test func replacementAndDailyRefreshKeepDisplayPositions() throws {
        var game = try unlockedGame()
        let first = game.station.displayOrders[0]
        #expect(game.deliver(orderID: first.id, now: start) != nil)
        let shown = game.station.displayOrders
        #expect(shown[1].isDaily)
        #expect(game.replaceOrder(id: shown[0].id, now: shown[0].freeReplacementAt) == true)
        #expect(game.station.displayOrders.dropFirst() == shown.dropFirst())
        let beforeReset = game.station.displayOrders
        game.refreshDay(now: game.station.nextReset)
        #expect(game.station.displayOrders[1].isDaily)
        #expect(game.station.displayOrders[1].id != beforeReset[1].id)
        #expect(game.station.displayOrders[0] == beforeReset[0])
        #expect(game.station.displayOrders[2] == beforeReset[2])
    }

    @Test func deliveryCapsuleIssuedOnlyOnce() throws {
        var game = stockedGame()
        var rng = FixedRandom(value: 0)
        let id = game.station.orders[0].id
        let result = game.deliver(orderID: id, now: start, using: &rng)
        try #require(result != nil)
        #expect(game.deliver(orderID: id, now: start, using: &rng) == nil)
        #expect(game.pendingSpecials == [SpecialGenerator(kind: .capsule, level: 1)])
        let positions = game.placePendingSpecials()
        #expect(positions.count == 1)
        #expect(game.pendingSpecials.isEmpty)
    }

    @Test func firstTwoOrdersAndEconomy() {
        let game = MergeGame.newGame(now: start)
        let orders = game.station.orders
        #expect(orders[0].item == Item(chain: .miner, level: 2))
        #expect(orders[0].guestID == "tinkerbot")
        #expect(orders[0].credits == 6)
        #expect(orders[0].experience == 2)
        #expect(orders[1].item == Item(chain: .miner, level: 3))
        #expect(game.station.dailyLimit == 0)
        #expect(!orders.contains { $0.isDaily })
    }

    @Test func orderSlotsStayDistinctAndIncludeAnEasyOrder() {
        var game = MergeGame.newGame(now: start)
        for i in 0..<90 {
            let orders = game.station.orders
            #expect(orders.count == 5)
            #expect(Set(orders.map(\.items)).count == 5)
            #expect(orders.contains { $0.item.level == 2 })
            #expect(orders.allSatisfy { (2...4).contains($0.item.level) && $0.item.chain.unlockChapter == 1 })
            let order = orders[i % 3]
            let now = start.addingTimeInterval(Double(i+1) * StationProgress.freeWait)
            #expect(game.replaceOrder(id: order.id, now: now) == true)
            #expect(game.station.orders[i % 3].item != order.item)
        }
    }

    @Test func missingOrStoredItemsAreNotDelivered() {
        var board = Board()
        let item = Item(chain: .miner, level: 2)
        board[first] = .item(item)
        var game = MergeGame(board: board, energy: Energy(now: start))
        let order = game.station.orders[0]
        #expect(order.item == item)
        #expect(game.store(from: first) == .success)
        let before = game.station
        #expect(game.deliver(orderID: order.id, now: start) == nil)
        #expect(game.station == before)
        #expect(game.storage == [item])
        #expect(game.retrieve(slot: 0) == .success)
        #expect(game.deliver(orderID: order.id, now: start)?.position == first)
    }

    @Test func oneItemAndOneRewardEvenAfterReload() throws {
        var game = stockedGame()
        let order = game.station.orders[0]
        let count = game.board.count(of: order.item)
        let result = game.deliver(orderID: order.id, now: start)
        let receipt = try #require(result)
        #expect(game.board[receipt.position] == .empty)
        #expect(game.station.credits == order.credits)
        let data = try JSONEncoder().encode(game)
        var resumed = try JSONDecoder().decode(MergeGame.self, from: data)
        #expect(resumed.deliver(orderID: order.id, now: start) == nil)
        #expect(resumed.station == game.station)
        #expect(resumed.board.count(of: order.item) == count - 1)
    }

    @Test func dailyLimitAndReset() throws {
        var game = try unlockedGame()
        #expect(game.station.dailyLimit == 3)
        for _ in 0..<3 {
            let order = try #require(game.station.orders.first { $0.isDaily })
            #expect(order.credits == (1 << (order.item.level - 1)) * 6)
            #expect(order.darkMatter == 1)
            #expect(game.deliver(orderID: order.id, now: start) != nil)
        }
        #expect(game.station.darkMatter == 3)
        #expect(game.station.dailyCompleted == 3)
        #expect(!game.station.orders.contains { $0.isDaily })
        let old = game.station.orders
        let midnight = game.station.nextReset
        game.refreshDay(now: midnight.addingTimeInterval(-1))
        #expect(game.station.orders == old)
        game.refreshDay(now: midnight)
        #expect(game.station.dailyCompleted == 0)
        #expect(game.station.orders[0] == old[0].withDailyStatus(true))
        #expect(game.station.orders.dropFirst() == old.dropFirst())
        #expect(game.station.darkMatter == 3)
    }

    @Test func paidReplacementRequiresBalanceAndConsent() throws {
        var game = stockedGame()
        let id = game.station.orders[0].id
        #expect(game.replaceOrder(id: id, now: start, maxCost: 50) == false)
        game = try funded(game, credits: 50)
        let balance = game.station.credits
        #expect(game.replaceOrder(id: id, now: start) == false)
        #expect(game.replaceOrder(id: id, now: start, maxCost: 50) == true)
        #expect(game.replaceOrder(id: id, now: start, maxCost: 50) == false)
        #expect(game.station.credits == balance - 50)
        let order = game.station.orders[0]
        #expect(game.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        #expect(game.station.credits == balance - 50)
    }

    @Test func levelUpCarriesExperienceOverAndRefillsEnergy() throws {
        var game = stockedGame()
        var earned = 0
        var rng = FixedRandom(value: .max)
        for i in 0..<18 {
            let order = game.station.orders[i % game.station.orders.count]
            let result = game.deliver(orderID: order.id, now: start, using: &rng)
            let delivery = try #require(result)
            earned += order.experience
            if earned >= 50 {
                #expect(game.pendingSpecials == [SpecialGenerator(kind: .capsule, level: 1)])
                #expect(delivery.newLevel == 2)
                #expect(delivery.credits == order.credits + 100 + (delivery.completedOrderBatch?.bonusCredits ?? 0))
                #expect(game.station.darkMatter == 5)
                #expect(game.station.experience == earned - 50)
                #expect(game.station.experiencePerLevel == 124)
                #expect(game.energy.isFull)
                return
            }
            #expect(!delivery.leveledUp)
        }
        Issue.record("레벨업 실패")
    }

    @Test func oldSaveRetainsBoardStorageAndDiscoveries() throws {
        var game = MergeGame.newGame(now: start)
        let result = game.tapGenerator(at: BoardPosition(column: 2, row: 7), now: start)
        guard case .produced(_, let position) = result else {
            Issue.record("생성 실패")
            return
        }
        #expect(game.store(from: position) == .success)
        let data = try JSONEncoder().encode(game)
        var legacy = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacy.removeValue(forKey: "station")
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: legacy))
        #expect(restored.board == game.board)
        #expect(restored.storage == game.storage)
        #expect(restored.energy == game.energy)
        #expect(restored.discovered == game.discovered)
        #expect(restored.station.orders.count == 5)
        #expect(restored.station.dailyLimit == 0)
    }
}

struct ProgressionTests {
    @Test func expansionChargesGoldForOneSlotAtEachPrice() throws {
        let costs = [1_000, 2_500, 5_000, 10_000, 10_000, 10_000]
            + Array(repeating: 10_000, count: 10)
        var game = try funded(stockedGame(), credits: 148_500, dark: 200)
        for (offset, cost) in costs.enumerated() {
            let capacity = 4 + offset
            let credits = game.station.credits
            #expect(game.storageCapacity == capacity)
            #expect(game.storageExpansionPrice?.currency == .credits)
            #expect(game.storageExpansionCost == cost)
            #expect(game.canExpandStorage)
            #expect(game.expandStorage(quotedCapacity: capacity) == true)
            #expect(game.storageCapacity == capacity + 1)
            #expect(game.station.credits == credits - cost)
            #expect(game.station.darkMatter == 200)
        }
        #expect(game.station.credits == 10_000)
        #expect(game.storageCapacity == 20)
        #expect(game.storageExpansionPrice == nil)
        #expect(!game.canExpandStorage)
        #expect(game.expandStorage(quotedCapacity: game.storageCapacity) == false)
        #expect(game.station.credits == 10_000)
    }

    @Test(arguments: [4, 5, 6, 7, 8, 9, 10, 19])
    func expansionRequiresEnoughGoldAndRejectsStaleQuotes(_ capacity: Int) throws {
        var original = try funded(stockedGame(), credits: 138_500, dark: 2_000)
        for _ in 4..<capacity {
            try #require(original.expandStorage(quotedCapacity: original.storageCapacity) == true)
        }
        try #require(original.store(from: first) == .success)

        // Open a pre-existing save with items and previously unlocked slots.
        let cost = try #require(original.storageExpansionCost)
        var insufficient = try funded(original, credits: cost - 1, dark: 2_000)
        #expect(!insufficient.canExpandStorage)
        #expect(insufficient.expandStorage(quotedCapacity: capacity) == false)
        #expect(insufficient.station.credits == cost - 1)
        #expect(insufficient.station.darkMatter == 2_000)
        #expect(insufficient.storageCapacity == capacity)
        #expect(insufficient.storage == original.storage)

        var exact = try funded(original, credits: cost, dark: 0)
        #expect(exact.canExpandStorage)
        #expect(exact.expandStorage(quotedCapacity: capacity) == true)
        #expect(exact.station.credits == 0)
        #expect(exact.storageCapacity == capacity + 1)

        // Retain enough gold for a second purchase to exercise the stale-quote guard.
        var game = try funded(original, credits: cost + 10_000, dark: 2_000)
        #expect(game.expandStorage(quotedCapacity: capacity) == true)
        #expect(game.expandStorage(quotedCapacity: capacity) == false)
        #expect(game.storageCapacity == capacity + 1)
        #expect(game.station.credits == 10_000)
        #expect(game.station.darkMatter == 2_000)
        #expect(game.storage == original.storage)

        var restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(restored.expandStorage(quotedCapacity: capacity) == false)
        #expect(restored.storageCapacity == capacity + 1)
        #expect(restored.station == game.station)
        #expect(restored.storage == original.storage)
        #expect(restored.retrieve(slot: 0, to: first) == .success)
        #expect(restored.board[first] == .item(original.storage[0]))
    }

    @Test func fourthDailyUnlocksEvenAfterThreeToday() throws {
        var game = try unlockedGame()
        for _ in 0..<3 {
            let daily = try #require(game.station.orders.first { $0.isDaily })
            #expect(game.deliver(orderID: daily.id, now: start) != nil)
        }
        game = try funded(game, credits: 12_000, chapter: 5)
        try finish(51, in: &game)
        #expect(game.station.dailyLimit == 3)
        try finish(54, in: &game)
        #expect(game.station.dailyLimit == 4)
        #expect(game.station.dailyCompleted == 3)
        let fourth = try #require(game.station.orders.first { $0.isDaily })
        #expect(game.deliver(orderID: fourth.id, now: start) != nil)
        #expect(!game.station.orders.contains { $0.isDaily })
        let saved = try JSONEncoder().encode(game)
        var resumed = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(resumed.station == game.station)
        resumed.refreshDay(now: resumed.station.nextReset)
        #expect(resumed.station.dailyLimit == 4)
        #expect(resumed.station.dailyCompleted == 0)
        #expect(resumed.station.orders.filter(\.isDaily).count == 1)
    }

    @Test(arguments: [4, 7, 8, 9, 10, 19, 20])
    func branchAddsOneSlotOnce(at capacity: Int) throws {
        var game = try funded(stockedGame(), credits: 152_000, dark: 200, chapter: 4)
        for _ in 4..<capacity { #expect(game.expandStorage(quotedCapacity: game.storageCapacity) == true) }
        for site in 41...45 { try finish(site, in: &game) }
        let before = game.station
        var constructionSpent = 0
        // 지점의 마지막 단계는 즉시 5장으로 이동하므로 4장의 견적을 먼저 보관한다.
        for _ in 0..<2 {
            let next = try #require(game.buildings.first { $0.id == 46 })
            #expect(game.build(next, now: start) == true)
            #expect(game.storageCapacity == capacity)
            constructionSpent += try #require(next.cost)
        }
        let last = try #require(game.buildings.first { $0.id == 46 })
        let finalCost = try #require(last.cost)
        #expect(game.build(last, now: start) == true)
        #expect(game.chapter == 5)
        #expect(game.storageCapacity == min(capacity + 1, 20))
        #expect(game.station.credits == before.credits - constructionSpent - finalCost)
        #expect(game.station.darkMatter == before.darkMatter + 30)
        #expect(game.storageExpansionPrice == StoragePrice.next(after: min(capacity + 1, 20)))
        #expect(finalCost == 360)
        let completed = game.station
        let slots = game.storageCapacity
        #expect(game.build(last, now: start) == false)
        #expect(game.station == completed)
        #expect(game.storageCapacity == slots)
        let saved = try JSONEncoder().encode(game)
        var resumed = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(resumed.build(last, now: start) == false)
        #expect(resumed.storageCapacity == slots)
        #expect(resumed.station == completed)
    }

    @Test(arguments: [1, 7])
    func constructionRequiresExactGoldAndCurrentQuote(chapter: Int) throws {
        let expectedCost = chapter == 1 ? 18 : 300
        var game = try funded(stockedGame(), credits: expectedCost - 1, chapter: chapter)
        let quote = game.buildings[0]
        #expect(quote.cost == expectedCost)
        let before = game.station
        #expect(game.build(quote, now: start) == false)
        #expect(game.station == before)
        #expect(game.buildings[0] == quote)

        game = try funded(game, credits: expectedCost, chapter: chapter)
        #expect(game.build(game.buildings[5], now: start) == false)
        #expect(game.station.credits == expectedCost)
        #expect(game.build(quote, now: start) == true)
        #expect(game.station.credits == 0)
        #expect(game.buildings[0].stage == 1)
        #expect(game.buildings[0].cost == (chapter == 1 ? 48 : 312))
        game = try funded(game, credits: 1_000, chapter: chapter)
        let after = game.station
        #expect(game.build(quote, now: start) == false)
        #expect(game.station == after)
    }
}

struct ChapterFlowTests {
    @Test func firstConstructionFromProductionWithoutSeededResources() throws {
        var game = MergeGame.newGame(now: start)
        var rng = FixedRandom(value: .max)
        for order in game.station.orders {
            for item in order.items {
                let generator = try #require(BoardLayout.allPositions.first {
                    game.board[$0] == .generator(Generator(chain: item.chain))
                })
                for _ in 0..<(1 << (item.level - 1)) {
                    let produced = game.tapGenerator(at: generator, now: start, using: &rng)
                    guard case .produced = produced else {
                        Issue.record("생산 실패")
                        return
                    }
                }
                for level in 1..<item.level {
                    let cell = Cell.item(Item(chain: item.chain, level: level))
                    let matches = BoardLayout.allPositions.filter { game.board[$0] == cell }
                    try #require(matches.count.isMultiple(of: 2))
                    for i in stride(from: 0, to: matches.count, by: 2) {
                        game.drag(from: matches[i], to: matches[i + 1])
                    }
                }
            }
            #expect(game.deliver(orderID: order.id, now: start, using: &rng) != nil)
        }
        #expect(game.energy.current == 74)
        #expect(game.station.credits == 105)
        let gate = game.buildings[0]
        #expect(game.build(gate, now: start) == true)
        #expect(game.station.credits == 87)
        let saved = try JSONEncoder().encode(game)
        let restored = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(restored.buildings[0].stage == 1)
        #expect(restored.station.deliveries == 5)
    }


    @Test func progressThroughAllChaptersWithReloads() throws {
        var game = try funded(.newGame(now: start), credits: 60_000)
        let stageCounts = [15, 16, 17, 18, 18, 19, 20]
        let chapterCosts = [1_194, 2_496, 3_696, 4_860, 6_048, 7_296, 8_400]
        var spent = 0
        for chapter in 1...7 {
            #expect(game.chapter == chapter)
            // Finale delivery has separate coverage. Keep this test focused on construction prices.
            if chapter == 7 {
                game = try funded(game, credits: game.station.credits, dark: game.station.darkMatter,
                                  chapter: chapter, finaleDelivered: true, lightingEmber: true)
            }
            let startingGold = game.station.credits
            let easyOrder = game.station.orders[0]
            let buildings = game.buildings
            #expect(buildings.count == 6)
            #expect(buildings.reduce(0) { $0 + $1.maxStage } == stageCounts[chapter - 1])
            for building in buildings {
                for stage in 0..<building.maxStage {
                    let quote = try #require(game.buildings.first { $0.id == building.id })
                    #expect(quote.stage == stage)
                    let cost = try #require(quote.cost)
                    let built = game.build(quote, now: start)
                    try #require(built)
                    spent += cost
                    #expect(game.station.credits == 60_000 - spent)
                    #expect(game.build(quote, now: start) == false)
                }
            }
            let data = try JSONEncoder().encode(game)
            game = try JSONDecoder().decode(MergeGame.self, from: data)
            #expect(game.chapter == min(chapter + 1, 7))
            #expect(game.station.orders[0] == easyOrder)
            #expect(startingGold - game.station.credits == chapterCosts[chapter - 1])
            let sources = BoardLayout.allPositions.compactMap { position -> SpecialGenerator? in
                guard case .special(let source) = game.board[position] else { return nil }
                return source
            }
            let crateLevel = chapter >= 5 ? 3 : chapter >= 3 ? 2 : 1
            #expect(sources.filter { $0.kind == .crate }.map(\.level) == [crateLevel])
            #expect(sources.filter { $0.kind == .capsule && $0.level == 3 }.count == chapter)
            #expect(game.pendingSpecials.map(\.kind) == (chapter == 7 ? [.starlightLens] : []))
            #expect(game.station.darkMatter == chapter * 30)
            #expect(game.station.dailyLimit == (chapter >= 5 ? 4 : 3))
            #expect(game.station.orders.count == 5)
            #expect(game.storageCapacity == (chapter >= 4 ? 5 : 4))
            #expect(game.availableMultipliers == EnergyMultiplier.unlocked(chapter: chapter))
            #expect(game.board.generatorChains == Set(ItemChain.allCases.filter { $0.unlockChapter <= chapter }))
            let now = start.addingTimeInterval(60 * Double(chapter))
            for order in game.station.orders {
                #expect(game.replaceOrder(id: order.id, now: now) == true)
            }
            #expect(game.station.orders.allSatisfy { game.board.generatorChains.contains($0.item.chain) })
            #expect(Set(game.station.orders.map(\.item)).count == game.station.orders.count)
        }
        #expect(game.buildings.allSatisfy { $0.isComplete })
        #expect(game.station.orders[0].items.map(\.level) == [5, 5])
        #expect(game.station.orders[0].isMixed)
        #expect(game.station.orders.filter { $0.items.map(\.level) == [5, 5] }.count >= 2)
        #expect(game.station.orders.filter { (7...8).contains($0.item.level) }.count == 3)
    }

    @Test func fullBoardDoesNotSpendGoldOrLoseGenerator() throws {
        var board = Board()
        for position in BoardLayout.allPositions {
            board[position] = .item(Item(chain: .miner, level: 1))
        }
        var game = try funded(MergeGame(board: board, energy: Energy(now: start)), credits: 1_200, chapter: 2)
        for _ in 0..<2 {
            let site = game.buildings[1]
            #expect(game.build(site, now: start) == true)
        }
        let last = game.buildings[1]
        let before = game.station
        #expect(game.build(last, now: start) == false)
        #expect(game.station == before)
        #expect(game.board == board)
        #expect(game.store(from: first) == .success)
        #expect(game.build(last, now: start) == true)
        #expect(game.board[first] == .generator(Generator(chain: .cometTank)))
        #expect(game.availableMultipliers == [.x1])
        try finish(21, in: &game)
        try finish(24, in: &game)
        game.cycleMultiplier()
        #expect(game.multiplier == .x2)
    }

    @Test func tutorialUsesFourSuccessfulTapsAcrossReload() throws {
        var game = MergeGame.newGame(now: start)
        let miner = BoardPosition(column: 2, row: 7)
        var bonus = FixedRandom(value: 0)
        for index in 0..<5 {
            let production = game.tapGenerator(at: miner, now: start, using: &bonus)
            guard case .produced(let item, _) = production else {
                Issue.record("생산 실패")
                return
            }
            #expect(item.level == (index < 4 ? 1 : 2))
            game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        }
        #expect(game.energy.current == 95)
    }
}
