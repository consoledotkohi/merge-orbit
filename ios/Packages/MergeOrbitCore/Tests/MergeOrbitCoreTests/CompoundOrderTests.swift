import Foundation
import Testing
@testable import MergeOrbitCore

struct CompoundOrderTests {
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let ore = Item(chain: .miner, level: 4)
    let berry = Item(chain: .hydrofarm, level: 5)

    private func game(order: SupplyOrder, stock: [Item], chapter: Int = 1,
                      legacyExtras: [Item]? = nil) throws -> MergeGame {
        var board = Board()
        for (cell, item) in zip(BoardLayout.allPositions, stock) { board[cell] = .item(item) }
        let game = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
        let data = try JSONEncoder().encode(game)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        var orders = try #require(station["orders"] as? [Any])
        let encoded = try JSONEncoder().encode(order)
        var entry = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        if let legacyExtras {
            entry["additionalItems"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(legacyExtras))
        }
        orders[0] = entry
        station["orders"] = orders
        json["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func duplicateItemsAreAtomic() throws {
        let order = SupplyOrder(id: 1, item: ore, additionalItems: [ore], isDaily: false,
                                freeReplacementAt: now)
        var short = try game(order: order, stock: [ore, berry])
        let before = short
        #expect(!order.isReady(on: short.board))
        #expect(short.deliver(orderID: order.id, now: now) == nil)
        #expect(short.board == before.board)
        #expect(short.station == before.station)

        var ready = try game(order: order, stock: [berry, ore, ore, berry])
        #expect(order.isReady(on: ready.board))
        let result = ready.deliver(orderID: order.id, now: now)
        let delivery = try #require(result)
        #expect(delivery.positions == [1, 2].map { BoardLayout.allPositions[$0] })
        #expect(ready.board.count(of: berry) == 2)
        #expect(ready.board.count(of: ore) == 0)
        #expect(delivery.reward.credits == 48)
        #expect(ready.deliver(orderID: order.id, now: now) == nil)
    }

    @Test func expressDeadlineKeepsTheOrderAndSettlesOnce() throws {
        let order = SupplyOrder(id: 1, item: ore, additionalItems: [ore], isDaily: false,
                                freeReplacementAt: now, expressUntil: now)
        let early = now.addingTimeInterval(-1)
        #expect(order.isExpress(at: early))
        #expect(!order.isExpress(at: now))
        var game = try game(order: order, stock: [ore, ore])
        var copy = game
        let fast = copy.deliver(orderID: order.id, now: early)
        #expect(fast?.credits == 72)
        #expect(fast?.reward == order.reward(at: early))
        #expect(copy.station.orderBatch.earnedCredits == 72)
        let regular = game.deliver(orderID: order.id, now: now)
        #expect(regular?.credits == 48)
        #expect(regular?.reward == order.reward(at: now))
        #expect(game.station.orderBatch.earnedCredits == 48)
        #expect(fast?.credits == 72)
    }

    @Test func largeRewardCanCrossMultipleLevels() throws {
        let item = Item(chain: .miner, level: 8)
        let order = SupplyOrder(id: 1, item: item, additionalItems: [item],
                                isDaily: false, freeReplacementAt: now)
        var game = try game(order: order, stock: order.items)
        let receipt = game.deliver(orderID: order.id, now: now)
        #expect(game.station.level == 3)
        #expect(game.station.experience < game.station.experiencePerLevel)
        #expect(receipt?.darkMatter == 10)
        #expect(receipt?.credits == 256 * 3 + 250)
    }

    @Test func previousSingleItemEncodingStillDecodes() throws {
        let json = #"{"id":12,"item":{"chain":"miner","level":4},"isDaily":true,"freeReplacementAt":0}"#
        let order = try JSONDecoder().decode(SupplyOrder.self, from: Data(json.utf8))
        #expect(order.items == [ore])
        #expect(!order.isMixed)
        #expect(order.credits == 48)
    }

    @Test func chapterRulesAndEasySlot() {
        let limits = [1...1, 1...2, 2...2, 2...2, 2...2, 2...2, 2...2]
        let totals = [5, 6, 6, 7, 7, 8, 8]
        for chapter in 1...7 {
            let game = MergeGame(energy: Energy(now: now), chapter: chapter)
            let orders = game.station.orders
            let range = limits[chapter - 1]
            #expect(orders.count == totals[chapter - 1])
            #expect(orders.allSatisfy { range.contains($0.requiredCells.count) })
            #expect(orders[0].items.count == range.lowerBound)
            if chapter > 1 { #expect(orders.contains { $0.isMixed }) }
        }
    }

    @Test func chapterSevenIssuesMultipleShortMixedOrders() {
        var board = Board()
        for (position, chain) in zip(BoardLayout.allPositions, ItemChain.allCases) {
            board[position] = .generator(Generator(chain: chain))
        }
        let game = MergeGame(board: board, energy: Energy(now: now), chapter: 7)
        let orders = game.station.orders
        #expect(orders[0].items.map(\.level) == [5, 5])
        #expect(orders[0].isMixed)
        #expect(orders[0].guest == .oldlumen)
        #expect(orders[0].reward(at: now).credits == 144)
        #expect(orders[1].guest == .nova)
        let easy = orders.filter { $0.items.map(\.level) == [5, 5] }
        #expect(easy.count == 3)
        #expect(orders.allSatisfy { $0.requiredCells.count == 2 })
        let hard = orders.filter { $0.item.level > 5 }
        #expect(hard.count == 5)
        #expect(hard.allSatisfy { (7...8).contains($0.item.level) })
        #expect(hard.flatMap(\.items).allSatisfy { (6...8).contains($0.level) })
    }

    @Test func unlockedBulkReplacementRequiresTwoOfTheSameItem() throws {
        let initial = MergeGame(energy: Energy(now: now), chapter: 5)
        let workshop = try #require(initial.buildings.first { $0.id == Building.workshop })
        var game = try edited(initial) { _, station in
            station["construction"] = ["stages": [String(workshop.id): workshop.maxStage]]
        }
        let old = game.station.orders[3]
        let replaced = game.replaceOrder(id: old.id, now: old.freeReplacementAt)
        try #require(replaced)
        let bulk = game.station.orders[3]
        #expect(bulk.id != old.id && !bulk.isMixed)
        #expect(bulk.requiredCells == [.item(bulk.item), .item(bulk.item)])
        #expect(game.station.orders.count == initial.station.orders.count)
    }

    @Test func legacyFourItemDailyOrderMigratesAndSurvivesFirstReset() throws {
        let item = Item(chain: .miner, level: 5)
        let order = SupplyOrder(id: 1, item: item, additionalItems: [item],
                                isDaily: true, freeReplacementAt: now + 30, expressUntil: now + 90)
        let saved = try game(order: order, stock: Array(repeating: item, count: 4), chapter: 7)
        let legacyExtras = try JSONSerialization.jsonObject(with: JSONEncoder().encode([item, item, item]))
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        var orders = try #require(station["orders"] as? [[String: Any]])
        orders[0]["additionalItems"] = legacyExtras
        station["orders"] = orders
        station.removeValue(forKey: "batch")
        station["credits"] = 123
        station["darkMatter"] = 7
        station["experience"] = 21
        station["deliveries"] = 9
        station["dailyCompleted"] = 2
        station["construction"] = ["stages": ["15": 2]]
        station["nextReset"] = now.timeIntervalSinceReferenceDate
        json["station"] = station

        var restored = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
        let migrated = try #require(restored.station.orders.first)
        #expect(migrated.requiredCells == [.item(item), .item(item)])
        #expect(migrated.id == order.id && migrated.isDaily)
        #expect(migrated.freeReplacementAt == order.freeReplacementAt && migrated.expressUntil == order.expressUntil)
        #expect(restored.station.credits == 123 && restored.station.darkMatter == 7)
        #expect(restored.station.experience == 21 && restored.station.deliveries == 9)
        #expect(restored.station.dailyCompleted == 2 && restored.station.nextReset == now)
        #expect(restored.station.orders.count == saved.station.orders.count)
        #expect(restored.board == saved.board)
        let reloaded = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(restored))
        #expect(reloaded.station == restored.station && reloaded.board == restored.board)
        restored.resume(now: now)
        #expect(restored.station.orders.first == migrated)
        #expect(restored.station.dailyCompleted == 0)
        let result = restored.deliver(orderID: order.id, now: now)
        let delivery = try #require(result)
        #expect(delivery.positions.count == 2)
        #expect(restored.board.count(of: item) == 2)
        #expect(delivery.reward == order.reward(at: now))
        #expect(restored.station.orderBatch.earnedCredits == delivery.reward.credits)
        #expect(restored.deliver(orderID: order.id, now: now) == nil)
    }

    @Test func migratedChapterSevenOrderCanBeDeliveredOrReplaced() throws {
        let items = [ItemChain.miner, .hydrofarm, .cometTank].map { Item(chain: $0, level: 6) }
        let old = SupplyOrder(id: 1, item: items[0], additionalItems: [items[1]],
                              isDaily: false, freeReplacementAt: now.addingTimeInterval(StationProgress.freeWait),
                              visitor: .oldlumen)
        var loaded = try game(order: old, stock: items, chapter: 7, legacyExtras: Array(items.dropFirst()))
        loaded.refreshDay(now: now)
        #expect(loaded.station.orders[0] == old)
        var replaced = loaded
        #expect(replaced.replaceOrder(id: old.id, now: old.freeReplacementAt) == true)
        #expect(replaced.station.orders[0].items.map(\.level) == [5, 5])
        #expect(replaced.station.orders[0].isMixed)
        #expect(replaced.station.orders.dropFirst() == loaded.station.orders.dropFirst())

        let receipt = loaded.deliver(orderID: old.id, now: now)
        let delivery = try #require(receipt)
        #expect(delivery.order == old)
        #expect(delivery.reward.credits == 288)
        #expect(loaded.station.orders == Array(replaced.station.orders.dropFirst()))
        #expect(loaded.station.orderBatch.completed == 1)
        #expect(loaded.station.orderBatch.earnedCredits == 288)
        #expect(delivery.completedOrderBatch == nil)
    }
}
