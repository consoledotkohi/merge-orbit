import Foundation
import Testing
@testable import MergeOrbitCore

struct ProductionStockOrderTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let position = BoardPosition(column: 0, row: 0)

    @Test(arguments: ["icecream", "dumpling"], Array(1...12))
    func ordinaryOrderConsumesOnlyTheExactStock(line: String, level: Int) throws {
        let id = "\(line)-\(level)"
        let stock = try #require(Cell(ingredientID: id))
        var board = Board()
        board[position] = stock
        let initial = StationProgress(board: board, chapter: 3, now: now)
        let matching = initial.orders.filter { $0.requiredCells.contains(stock) }
        try #require(matching.count == 1)
        let order = try #require(matching.first)
        #expect(order.requiredCells == [stock])
        #expect(order.items.isEmpty)
        let value = try RecipePlanner.catalogUnitValue(of: id)
        #expect(order.value == value)
        #expect(order.item.chain == (line == "icecream" ? .cometTank : .sporeFarm))
        #expect(initial.orders.allSatisfy { (1...2).contains($0.requiredCells.count) })
        #expect(!order.isReady(on: Board()))

        var station = try JSONDecoder().decode(StationProgress.self, from: JSONEncoder().encode(initial))
        board = try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board))
        #expect(station == initial)
        let fulfilled = station.fulfill(id: order.id, board: &board, chapter: 3, now: now)
        let delivery = try #require(fulfilled)
        #expect(delivery.positions == [position])
        #expect(board[position] == .empty)
        #expect(delivery.reward == initial.reward(for: order, at: now))
        #expect(delivery.reward.credits == order.value * 3)
        #expect(delivery.reward.experience == order.value)
        #expect(station.credits == delivery.credits)
        let duplicate = station.fulfill(id: order.id, board: &board, chapter: 3, now: now)
        #expect(duplicate == nil)
    }

    @Test(arguments: [false, true])
    func singleHighTierStockDeliveryPreservesAllLevelRewardsAfterReload(rollsOrderCapsule: Bool) throws {
        let stock = try #require(Cell(ingredientID: "dumpling-12"))
        var board = Board()
        for occupied in BoardLayout.allPositions.dropLast() { board[occupied] = .scrap }
        board[position] = stock
        let issued = MergeGame(board: board, energy: Energy(current: 12, now: now), chapter: 3)
        let order = try #require(issued.station.orders.first { $0.requiredCells == [stock] })

        // 이 재고 주문을 묶음의 마지막 카드로 남겨 묶음 보상도 함께 정산한다.
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var save = try #require(JSONSerialization.jsonObject(with: encoder.encode(issued)) as? [String: Any])
        var station = try #require(save["station"] as? [String: Any])
        station["orders"] = try JSONSerialization.jsonObject(with: encoder.encode([order]))
        station["batch"] = ["slots": [0], "completed": 5, "earnedCredits": 80]
        station.removeValue(forKey: "displaySlots")
        station["credits"] = 80
        station["dailyCompleted"] = issued.station.dailyLimit
        save["station"] = station
        var game = try decoder.decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: save))
        try #require(now < game.station.nextReset)
        game.refreshDay(now: now)
        let before = game.station
        try #require(before.level == 1 && before.orders == [order] && game.board.emptyCount == 1)
        let refreshedOrder = try #require(before.orders.first)
        #expect(before.dailyCompleted == before.dailyLimit)
        try #require(!refreshedOrder.isDaily)
        let orderReward = before.reward(for: refreshedOrder, at: now)
        #expect(orderReward.experience == 2_048)

        var rng = FixedRandom(value: rollsOrderCapsule ? 0 : .max)
        let delivery = try #require(game.deliver(orderID: order.id, now: now, using: &rng))
        let batch = try #require(delivery.completedOrderBatch)
        #expect(delivery.reward == orderReward)
        #expect(batch.bonusCredits == (before.orderBatch.earnedCredits + orderReward.credits) / 10)
        #expect(delivery.positions == [position])
        #expect(delivery.newLevel == 7)
        #expect(game.station.level == 7)
        #expect(game.station.experience == 441)
        #expect(game.energy.isFull)

        let levelCredits = 1_350 // 도달 레벨 2~7에 각각 50을 곱한 합계.
        let levelDarkMatter = 30
        #expect(delivery.credits - delivery.reward.credits - batch.bonusCredits == levelCredits)
        #expect(delivery.darkMatter - delivery.reward.darkMatter == levelDarkMatter)
        #expect(game.station.credits - before.credits == delivery.credits)
        #expect(game.station.darkMatter - before.darkMatter == delivery.darkMatter)

        let capsule = SpecialGenerator(kind: .capsule, level: 1)
        let totalCapsules = 6 + (rollsOrderCapsule ? 1 : 0)
        #expect(game.pendingSpecials == Array(repeating: capsule, count: totalCapsules))
        let placed = game.placePendingSpecials()
        #expect(placed.count == 2)
        #expect(game.board.emptyCount == 0)
        let waiting = Array(repeating: capsule, count: totalCapsules - 2)
        #expect(game.pendingSpecials == waiting)

        var restored = try decoder.decode(MergeGame.self, from: encoder.encode(game))
        let onBoard = BoardLayout.allPositions.filter { restored.board[$0] == .special(capsule) }
        #expect(Set(onBoard) == Set(placed))
        #expect(restored.pendingSpecials == waiting)
        #expect(onBoard.count + restored.pendingSpecials.count == totalCapsules)
        #expect(restored.board == game.board)
        #expect(restored.station == game.station)
        #expect(restored.placePendingSpecials().isEmpty)
        #expect(restored.pendingSpecials == waiting)
    }

    @Test(arguments: ["icecream", "dumpling"], Array(1...12))
    func blockedBoardWithFullStorageHasAStandaloneDelivery(line: String, level: Int) throws {
        try assertRescue(id: "\(line)-\(level)", storageFull: true)
    }

    @Test(arguments: ["icecream-1", "icecream-12", "dumpling-1", "dumpling-12"])
    func blockedBoardWithStorageSpaceAlsoHasAStandaloneDelivery(id: String) throws {
        try assertRescue(id: id, storageFull: false)
    }

    private func assertRescue(id: String, storageFull: Bool) throws {
        let stock = try #require(Cell(ingredientID: id))
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[position] = stock
        try #require(board.isStuck)
        var station = StationProgress(board: Board(), chapter: 3, now: now)
        let previous = try #require(station.orders.last)
        #expect(!station.orders.contains { $0.isReady(on: board) })
        let when = previous.freeReplacementAt
        let replaced = station.replace(id: previous.id, board: board, storageFull: storageFull,
                                       chapter: 3, now: when, maxCost: 0)
        try #require(replaced)
        let order = try #require(station.orders.last)
        #expect(order.id != previous.id)
        #expect(order.requiredCells == [stock])
        #expect(station.credits == 0)
        let fulfilled = station.fulfill(id: order.id, board: &board, chapter: 3, now: when)
        let delivery = try #require(fulfilled)
        #expect(delivery.positions == [position])
        #expect(board.emptyCount == 1)
    }

    @Test func openReplacementDoesNotReissueTheSameStockRequestOrInventStock() throws {
        var board = Board()
        let stock = try #require(Cell(ingredientID: "dumpling-12"))
        board[position] = stock
        var station = StationProgress(board: board, chapter: 3, now: now)
        let order = try #require(station.orders.first { $0.requiredCells == [stock] })
        let replaced = station.replace(id: order.id, board: board, storageFull: false,
                                       chapter: 3, now: order.freeReplacementAt, maxCost: 0)
        try #require(replaced)
        #expect(!station.orders.contains { $0.requiredCells.contains(stock) })
        let empty = StationProgress(board: Board(), chapter: 3, now: now)
        #expect(empty.orders.flatMap(\.requiredCells).allSatisfy {
            if case .kitchen = $0 { return false }
            return true
        })
    }

    @Test func malformedProductionRequirementsAreRejectedAndLegacyOrdersStillDecode() throws {
        let legacy = SupplyOrder(id: 1, item: Item(chain: .miner, level: 2),
                                 isDaily: false, freeReplacementAt: now)
        let data = try JSONEncoder().encode(legacy)
        #expect(try JSONDecoder().decode(SupplyOrder.self, from: data) == legacy)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["productionItem"] = "icecream-1"
        #expect(throws: DecodingError.self) { try decodeOrder(object) }
        object["item"] = nil
        object["additionalItems"] = nil
        let stock = try #require(Cell(ingredientID: "icecream-1"))
        #expect(try decodeOrder(object).requiredCells == [stock])
        for id in ["fruit-1", "dish-mixer-021", "dumpling-13"] {
            object["productionItem"] = id
            #expect(throws: DecodingError.self) { try decodeOrder(object) }
        }
        object["productionItem"] = nil
        #expect(throws: DecodingError.self) { try decodeOrder(object) }
    }

    @Test func dailyStatusKeepsTheProductionRequirementAndUsesExistingDailyRewards() throws {
        let stock = try #require(Cell(ingredientID: "icecream-4"))
        var board = Board()
        board[position] = stock
        let station = StationProgress(board: board, chapter: 3, now: now)
        let order = try #require(station.orders.first { $0.requiredCells == [stock] })
        let daily = order.withDailyStatus(true)
        #expect(daily.requiredCells == [stock])
        #expect(daily.withDailyStatus(false) == order)
        #expect(daily.reward(at: now).credits == order.reward(at: now).credits * 2)
        #expect(daily.reward(at: now).darkMatter == 1)
    }

    private func decodeOrder(_ object: [String: Any]) throws -> SupplyOrder {
        try JSONDecoder().decode(SupplyOrder.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
