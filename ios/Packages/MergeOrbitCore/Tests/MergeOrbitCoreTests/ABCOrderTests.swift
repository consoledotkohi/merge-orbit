import Foundation
import Testing
@testable import MergeOrbitCore

/// 일반 주문의 선택 필드 `kitchenOutputID`(ABC 음료 요구). 아직 발급 경로는 없고 모델만 검증한다.
struct ABCOrderTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let juiceID = "dish-mixer-021"
    private let smoothieID = "dish-mixer-022"
    private let iron = Item(chain: .miner, level: 2)
    private let producer = BoardPosition(column: 6, row: 0)

    private func pos(_ index: Int) -> BoardPosition { BoardPosition(column: index, row: 1) }

    private func drinkCell(_ id: String) throws -> Cell { try #require(Cell(ingredientID: id)) }

    private func order(
        _ drink: String? = nil, id: Int = 900, daily: Bool = false, freeAt: Date? = nil
    ) -> SupplyOrder {
        SupplyOrder(id: id, item: iron, isDaily: daily, freeReplacementAt: freeAt ?? now,
                    kitchenOutputID: drink ?? juiceID)
    }

    private func json(_ order: SupplyOrder) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(order)) as? [String: Any])
    }

    private func decode(_ object: [String: Any]) throws -> SupplyOrder {
        try JSONDecoder().decode(SupplyOrder.self, from: JSONSerialization.data(withJSONObject: object))
    }

    // MARK: 요구·보상

    @Test func requiresItemThenDrinkCellAndIsMixed() throws {
        let order = order()
        #expect(order.requiredCells == [.item(iron), try drinkCell(juiceID)])
        #expect(order.isMixed)
        #expect(order.items == [iron])
        #expect(order.processedItem == nil)
    }

    @Test(arguments: ["dish-mixer-021", "dish-mixer-022"])
    func valueAndRewardUseCatalogUnitValue(drink: String) throws {
        let order = order(drink)
        let unit = try RecipePlanner.catalogUnitValue(of: drink)
        #expect(unit > 0)
        #expect(order.value == 2 + unit) // 철 2단계 가치 2
        let reward = order.reward(at: now)
        #expect(reward.credits == order.value * 3 * 3 / 2)
        #expect(reward.experience == order.value * 3 / 2)
        let plain = SupplyOrder(id: 1, item: iron, isDaily: false, freeReplacementAt: now)
        #expect(plain.value == 2)
        #expect(plain.kitchenOutputID == nil && plain.isMixed == false)
    }

    @Test func positionsNeedExactDrinkAndEachCellOnce() throws {
        let order = order()
        var board = Board()
        board[pos(0)] = .item(iron)
        #expect(order.positions(on: board) == nil) // 미보유
        board[pos(1)] = try drinkCell(smoothieID)
        #expect(order.positions(on: board) == nil) // 다른 음료
        #expect(!order.isReady(on: board))
        board[pos(2)] = try drinkCell(juiceID)
        #expect(order.positions(on: board) == [pos(0), pos(2)])
        board[pos(0)] = .empty
        #expect(order.positions(on: board) == nil) // 음료만 있고 품목 없음
    }

    @Test func drinkOrderNeverBecomesDaily() {
        let updated = order().withDailyStatus(true)
        #expect(!updated.isDaily)
        #expect(updated.kitchenOutputID == juiceID)
        // 일일 후보가 필요한 일반 주문은 그대로 일일이 된다.
        let plain = SupplyOrder(id: 2, item: iron, isDaily: false, freeReplacementAt: now)
        #expect(plain.withDailyStatus(true).isDaily)
    }

    @Test func dailyCandidateSkipsDrinkOrder() throws {
        let drink = order(id: 901)
        let plain = SupplyOrder(id: 902, item: iron, isDaily: false, freeReplacementAt: now)
        var game = try gameWith(drink)
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([drink, plain]))
        game = try edited(game) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [2, 3], "completed": 3, "earnedCredits": 60]
        }
        var station = game.station
        station.refreshOrders(board: game.board, chapter: 1, now: now)
        #expect(station.orders.first { $0.id == 901 }?.isDaily == false)
        #expect(station.orders.first { $0.id == 901 }?.kitchenOutputID == juiceID)
    }

    // MARK: 검증·저장

    @Test func initDropsInvalidOrConflictingDrinkRequests() {
        let unknown = SupplyOrder(id: 1, item: iron, isDaily: false, freeReplacementAt: now,
                                  kitchenOutputID: "dish-mixer-020")
        #expect(unknown.kitchenOutputID == nil)
        let withProcessed = SupplyOrder(id: 2, item: iron, isDaily: false, freeReplacementAt: now,
                                        processedItem: .sproutSmoothie, kitchenOutputID: juiceID)
        #expect(withProcessed.kitchenOutputID == nil && withProcessed.processedItem == .sproutSmoothie)
        let withExtra = SupplyOrder(id: 3, item: iron, additionalItems: [iron], isDaily: false,
                                    freeReplacementAt: now, kitchenOutputID: juiceID)
        #expect(withExtra.kitchenOutputID == nil)
        let finale = SupplyOrder(id: 4, item: .init(chain: .miner, level: 6), isDaily: false, freeReplacementAt: now,
                                 visitor: .oldlumen, isFinale: true, kitchenOutputID: juiceID)
        #expect(finale.kitchenOutputID == nil)
        let visitor = SupplyOrder(id: 5, item: iron, isDaily: false, freeReplacementAt: now,
                                  visitor: .oldlumen, kitchenOutputID: juiceID)
        #expect(visitor.kitchenOutputID == nil)
        let daily = SupplyOrder(id: 6, item: iron, isDaily: true, freeReplacementAt: now, kitchenOutputID: juiceID)
        #expect(daily.kitchenOutputID == nil)
        let express = SupplyOrder(id: 7, item: iron, isDaily: false, freeReplacementAt: now,
                                  expressUntil: now.addingTimeInterval(60), kitchenOutputID: juiceID)
        #expect(express.kitchenOutputID == nil)
    }

    @Test func decodeRejectsInvalidIDsAndConflicts() throws {
        var base = try json(order())
        #expect(try decode(base).kitchenOutputID == juiceID)

        for bad in ["dish-mixer-020", "tomato-berry-juice", "", "fruit-3", "dish-mixer-999"] {
            base["kitchenOutputID"] = bad
            #expect(throws: DecodingError.self) { try decode(base) }
        }
        base["kitchenOutputID"] = juiceID

        var withProcessed = base
        withProcessed["processedItem"] = "sprout-smoothie"
        #expect(throws: DecodingError.self) { try decode(withProcessed) }

        var withExtra = base
        let encodedIron = try JSONEncoder().encode(iron)
        let ironObject = try JSONSerialization.jsonObject(with: encodedIron)
        withExtra["additionalItems"] = [try #require(ironObject)]
        #expect(throws: DecodingError.self) { try decode(withExtra) }

        var finale = base
        finale["finale"] = true
        #expect(throws: DecodingError.self) { try decode(finale) }

        var visitor = base
        visitor["visitor"] = "oldlumen"
        #expect(throws: DecodingError.self) { try decode(visitor) }

        var daily = base
        daily["isDaily"] = true
        #expect(throws: DecodingError.self) { try decode(daily) }

        var express = base
        express["expressUntil"] = now.timeIntervalSinceReferenceDate + 60
        #expect(throws: DecodingError.self) { try decode(express) }
    }

    @Test func legacyOrdersDecodeWithoutDrinkAndEncodeWithoutKey() throws {
        let plain = SupplyOrder(id: 7, item: iron, isDaily: false, freeReplacementAt: now)
        let object = try json(plain)
        #expect(object["kitchenOutputID"] == nil)
        let decoded = try decode(object)
        #expect(decoded == plain && decoded.kitchenOutputID == nil)
        #expect(decoded.requiredCells == [.item(iron)])

        let processed = SupplyOrder(id: 8, item: iron, isDaily: false, freeReplacementAt: now,
                                    processedItem: .sproutSmoothie)
        #expect(try decode(json(processed)) == processed)
        #expect(try json(processed)["kitchenOutputID"] == nil)
    }

    @Test func roundTripPreservesDrinkRequest() throws {
        let order = order(smoothieID)
        #expect(try decode(json(order)) == order)
        let game = try gameWith(order)
        let reloaded = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(reloaded.station.orders == game.station.orders)
        #expect(reloaded.station.orders.first?.kitchenOutputID == smoothieID)
    }

    // MARK: 게임 연동

    private func gameWith(
        _ order: SupplyOrder, board: Board? = nil, stage: Int = 3
    ) throws -> MergeGame {
        var base = board ?? Board()
        if board == nil { base[producer] = .generator(Generator(chain: .miner, level: 1)) }
        let game = MergeGame(board: base, energy: Energy(now: now))
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        return try edited(game) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [4], "completed": 4, "earnedCredits": 80]
            station["construction"] = ["stages": ["12": stage]]
        }
    }

    @Test func deliveryConsumesItemAndDrinkWithCatalogReward() throws {
        let order = order(freeAt: now)
        var board = Board()
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        board[pos(0)] = try drinkCell(juiceID)
        board[pos(1)] = .item(iron)
        var game = try gameWith(order, board: board)
        let before = game.station.credits
        let outcome202 = game.deliver(orderID: order.id, now: now)
        let delivery = try #require(outcome202)
        #expect(Set(delivery.positions) == [pos(0), pos(1)])
        #expect(game.board[pos(0)] == .empty && game.board[pos(1)] == .empty)
        #expect(delivery.reward == order.reward(at: now))
        #expect(game.station.credits >= before + delivery.reward.credits)
    }

    @Test func deliveryRefusedWithoutDrinkAndKeepsBoard() throws {
        let order = order()
        var board = Board()
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        board[pos(0)] = try drinkCell(smoothieID)
        board[pos(1)] = .item(iron)
        var game = try gameWith(order, board: board)
        #expect(game.deliver(orderID: order.id, now: now) == nil)
        #expect(game.board == board)
    }

    private func processingGame(drink: String, order: SupplyOrder) throws -> MergeGame {
        let ids = drink == juiceID ? ["fruit-3", "beet", "vegetable-7"] : ["fruit-3", "beet", "vegetable-7", "drink-1"]
        var board = Board()
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        for (index, id) in ids.enumerated() { board[pos(index)] = try drinkCell(id) }
        var game = try gameWith(order, board: board)
        let outcome226 = game.startKitchenProcessing(drink, at: (0..<ids.count).map(pos), now: now)
        #expect(outcome226)
        return game
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    @Test func lastUnstartedDrinkOrderReplacesForFreeEvenWhileWaiting() throws {
        let waiting = order(freeAt: now.addingTimeInterval(30)) // 일반 규칙이면 50
        let idle = try gameWith(waiting)
        #expect(idle.orderReplacementCost(id: waiting.id, now: now) == 0)
        var board = Board()
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        board[pos(5)] = try drinkCell(juiceID) // 완제품이 보드에 있으면 교체 불가
        let finished = try gameWith(waiting, board: board)
        #expect(finished.orderReplacementCost(id: waiting.id, now: now) == nil)
    }

    @Test func drinkOrderNeedsToBeTheOnlyOrder() throws {
        let drink = order(id: 901, freeAt: now.addingTimeInterval(30))
        let other = SupplyOrder(id: 902, item: iron, isDaily: false, freeReplacementAt: now)
        let game = try edited(try gameWith(drink)) { _, station in
            station["orders"] = [] as [Any]
        }
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([drink, other]))
        let two = try edited(game) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [3, 4], "completed": 3, "earnedCredits": 60]
        }
        #expect(two.orderReplacementCost(id: 901, now: now) == nil)
    }

    @Test func startedDrinkStaysProtectedThroughCancelClaimAndReload() throws {
        let drink = order(freeAt: now.addingTimeInterval(30))
        var game = try processingGame(drink: juiceID, order: drink)
        #expect(game.station.orders.first?.kitchenOutputID == juiceID)
        #expect(game.orderReplacementCost(id: drink.id, now: now) == nil)
        let outcome264 = game.replaceOrder(id: drink.id, now: now, maxCost: 100)
        #expect(!outcome264)
        #expect(game.station.orders.first?.id == drink.id)
        #expect(try reload(game).orderReplacementCost(id: drink.id, now: now) == nil)

        var cancelled = game
        let outcome269 = cancelled.cancelProcessing(now: now + 5)
        #expect(outcome269)
        #expect(cancelled.orderReplacementCost(id: drink.id, now: now + 5) == nil)
        #expect(try reload(cancelled).orderReplacementCost(id: drink.id, now: now + 5) == nil)

        #expect(game.orderReplacementCost(id: drink.id, now: now + 60) == nil)
        _ = game.claimProcessing(now: now + 60)
        #expect(game.orderReplacementCost(id: drink.id, now: now + 60) == nil)
        #expect(try reload(game).orderReplacementCost(id: drink.id, now: now + 60) == nil)
    }

    @Test func otherDrinkOrUnrelatedProcessingDoesNotStartOrProtect() throws {
        let drink = order(freeAt: now.addingTimeInterval(30))
        let other = try processingGame(drink: smoothieID, order: drink)
        #expect(other.orderReplacementCost(id: drink.id, now: now) == 0)
        #expect(try reload(other).orderReplacementCost(id: drink.id, now: now) == 0)

        var board = Board()
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        board[pos(0)] = .item(Item(chain: .hydrofarm, level: 4))
        board[pos(1)] = .item(Item(chain: .hydrofarm, level: 5))
        var game = try gameWith(drink, board: board)
        let outcome290 = game.startProcessing(pos(0), pos(1), now: now)
        #expect(outcome290)
        #expect(game.orderReplacementCost(id: drink.id, now: now) == 0)
        let outcome292 = game.replaceOrder(id: drink.id, now: now, maxCost: 0)
        #expect(outcome292)
        #expect(game.station.orders.first?.kitchenOutputID == nil)
    }
}
