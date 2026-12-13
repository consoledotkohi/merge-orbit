import Foundation
import Testing
@testable import MergeOrbitCore

struct CompoundOrderTests {
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let ore = Item(chain: .miner, level: 4)
    let berry = Item(chain: .hydrofarm, level: 5)

    private func game(order: SupplyOrder, stock: [Item]) throws -> MergeGame {
        var board = Board()
        for (cell, item) in zip(BoardLayout.allPositions, stock) { board[cell] = .item(item) }
        let game = MergeGame(board: board, energy: Energy(now: now))
        let data = try JSONEncoder().encode(game)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        var orders = try #require(station["orders"] as? [Any])
        orders[0] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(order))
        station["orders"] = orders
        json["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func duplicateItemsAreAtomic() throws {
        let order = SupplyOrder(id: 1, item: ore, additionalItems: [berry, ore], isDaily: false,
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
        #expect(delivery.positions == [1, 0, 2].map { BoardLayout.allPositions[$0] })
        #expect(ready.board.count(of: berry) == 1)
        #expect(ready.board.count(of: ore) == 0)
        #expect(delivery.reward.credits == 144)
        #expect(delivery.cores == 9)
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
        let regular = game.deliver(orderID: order.id, now: now)
        #expect(regular?.credits == 48)
        #expect(regular?.reward == order.reward(at: now))
        #expect(fast?.credits == 72)
    }

    @Test func largeRewardCanCrossMultipleLevels() throws {
        let item = Item(chain: .miner, level: 8)
        let order = SupplyOrder(id: 1, item: item, additionalItems: [item, item, item],
                                isDaily: false, freeReplacementAt: now)
        var game = try game(order: order, stock: order.items)
        let receipt = game.deliver(orderID: order.id, now: now)
        #expect(game.station.level == 4)
        #expect(game.station.experience < game.station.experiencePerLevel)
        #expect(receipt?.darkMatter == 15)
        #expect(receipt?.credits == 512 * 3 + 450)
    }

    @Test func previousSingleItemEncodingStillDecodes() throws {
        let json = #"{"id":12,"item":{"chain":"miner","level":4},"isDaily":true,"freeReplacementAt":0}"#
        let order = try JSONDecoder().decode(SupplyOrder.self, from: Data(json.utf8))
        #expect(order.items == [ore])
        #expect(!order.isMixed)
        #expect(order.credits == 48)
    }

    @Test func chapterRulesAndEasySlot() {
        let limits = [1...1, 1...2, 2...2, 2...3, 2...3, 3...3, 3...4]
        for chapter in 1...7 {
            let game = MergeGame(energy: Energy(now: now), chapter: chapter)
            let orders = game.station.orders
            let range = limits[chapter - 1]
            #expect(orders.allSatisfy { range.contains($0.items.count) })
            #expect(orders[0].items.count == range.lowerBound)
            if chapter > 1 { #expect(orders.contains { $0.isMixed }) }
        }
    }
}
