import Foundation
import Testing
@testable import MergeOrbitCore

/// 4~6장 가공 슬롯의 ABC 주스·스무디 발급과 기존 8종 순환.
struct ABCIssuanceTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let juiceID = "dish-mixer-021"
    private let smoothieID = "dish-mixer-022"
    private let allStages: [String: Int] = ["12": 3, "14": 3, "15": 2, "22": 3, "32": 3, "44": 3]

    /// 이전 묶음을 막 끝낸 상태에서 `number`번째 묶음을 발급한다. 빈 묶음 + 완료 기록이 있는 저장과 같다.
    private func makeGame(
        chapter: Int, batch number: Int, cometTank: Bool = true, hydrofarm: Bool = true, mixer: Bool = true,
        packed: Bool = false
    ) throws -> MergeGame {
        var board = Board()
        if packed {
            for position in BoardLayout.allPositions { board[position] = .scrap }
        }
        var chains: [ItemChain] = [.miner, .sporeFarm, .cargoDock]
        if hydrofarm { chains.append(.hydrofarm) }
        if cometTank { chains.append(.cometTank) }
        for (index, chain) in chains.enumerated() {
            board[BoardPosition(column: index, row: 1)] = .generator(Generator(chain: chain))
        }
        if packed {
            board[BoardPosition(column: 0, row: 0)] = .item(Item(chain: .hydrofarm, level: 4))
            board[BoardPosition(column: 1, row: 0)] = .item(Item(chain: .hydrofarm, level: 5))
        }
        let initial = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
        var stages = allStages
        if !mixer { stages["12"] = nil }
        var made = try edited(initial) { _, station in
            station["orders"] = [] as [Any]
            station["batch"] = nil
            station["displaySlots"] = nil
            station["lastCompletedOrderBatch"] = [
                "number": number - 1, "total": 5, "earnedCredits": 90, "bonusCredits": 9]
            station["construction"] = ["stages": stages]
        }
        made.refreshDay(now: now)
        return made
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func drinkOrders(_ game: MergeGame) -> [SupplyOrder] {
        game.station.orders.filter { $0.kitchenOutputID == juiceID || $0.kitchenOutputID == smoothieID }
    }

    // MARK: 발급

    @Test(arguments: [(4, 12, "dish-mixer-021"), (4, 13, "dish-mixer-022"),
                      (5, 12, "dish-mixer-021"), (5, 13, "dish-mixer-022"),
                      (6, 12, "dish-mixer-021"), (6, 13, "dish-mixer-022")])
    func abcDrinkFollowsEightRecipeCycleInLastProcessingSlot(chapter: Int, batch: Int, drink: String) throws {
        let game = try makeGame(chapter: chapter, batch: batch)
        let orders = game.station.orders
        let drinks = drinkOrders(game)
        #expect(drinks.count == 1)
        let order = try #require(drinks.first)
        #expect(order.kitchenOutputID == drink)
        #expect(orders.last?.id == order.id) // 기존 가공 슬롯(마지막)만 쓴다.
        #expect(orders.allSatisfy { $0.processedItem == nil }) // 한 묶음에 가공성 주문은 하나다.
        #expect(order.items.count == 1 && order.item.level == (chapter == 6 ? 5 : 4))
        #expect(order.item.chain.unlockChapter <= chapter)
        let cell = try #require(Cell(ingredientID: drink))
        #expect(order.requiredCells == [.item(order.item), cell])
        #expect(!order.isDaily && !order.isFinale)
        #expect(order.expressUntil == nil && order.processedItem == nil)
        #expect(order.isMixed)
    }

    @Test func existingSlotsOfChapterFourStayWhileDrinkTakesProcessingSlot() throws {
        let game = try makeGame(chapter: 4, batch: 12)
        let orders = game.station.orders
        #expect(orders.count == 7)
        #expect(orders[1].isExpress(at: now))
        #expect(orders[2].isDaily)
        #expect(orders[4].items.contains { $0.chain == .cargoDock })
        #expect(orders[6].kitchenOutputID == juiceID)
        #expect(orders.filter { $0.processedItem != nil || $0.kitchenOutputID != nil }.count == 1)
        #expect(try reload(game).station.orders == game.station.orders)
    }

    @Test(arguments: Array(ProcessedItem.allCases.indices))
    func firstEightBatchesKeepLegacyRecipeOrder(offset: Int) throws {
        for chapter in 4...6 {
            let game = try makeGame(chapter: chapter, batch: 4 + offset)
            #expect(game.station.orders.compactMap(\.processedItem) == [ProcessedItem.allCases[offset]])
            #expect(drinkOrders(game).isEmpty)
        }
    }

    @Test func cycleWrapsToFirstRecipeAfterBothDrinks() throws {
        let game = try makeGame(chapter: 4, batch: 14)
        #expect(game.station.orders.compactMap(\.processedItem) == [ProcessedItem.allCases[0]])
        #expect(drinkOrders(game).isEmpty)
    }

    // MARK: 대체

    @Test func smoothieFallsBackToLegacyRecipeWithoutCometTank() throws {
        let game = try makeGame(chapter: 4, batch: 13, cometTank: false)
        #expect(drinkOrders(game).isEmpty)
        #expect(game.station.orders.compactMap(\.processedItem) == [ProcessedItem.allCases[1]])
        // 주스는 혜성 탱크 없이도 발급한다.
        let juice = try makeGame(chapter: 4, batch: 12, cometTank: false)
        #expect(drinkOrders(juice).first?.kitchenOutputID == juiceID)
    }

    @Test(arguments: [4, 5, 6])
    func noHydrofarmOrMixerKeepsLegacyIssuance(chapter: Int) throws {
        let noFarm = try makeGame(chapter: chapter, batch: 12, hydrofarm: false)
        #expect(drinkOrders(noFarm).isEmpty)
        let noMixer = try makeGame(chapter: chapter, batch: 12, mixer: false)
        #expect(drinkOrders(noMixer).isEmpty)
        #expect(noMixer.station.orders.allSatisfy { $0.processedItem?.machine != .mixer })
    }

    @Test func bundledArtKeysReachApplesAndCarrots() {
        let keys = HydroFarmStages.bundledArtKeys
        #expect(HydroFarmStages.openCount(line: .fruit, availableArtKeys: keys) >= 3)
        #expect(HydroFarmStages.openCount(line: .vegetable, availableArtKeys: keys) >= 7)
    }

    @Test(arguments: [1, 2, 3, 7])
    func otherChaptersNeverIssueABCDrinks(chapter: Int) throws {
        for batch in [4, 12, 13, 14] {
            let game = try makeGame(chapter: chapter, batch: batch)
            #expect(drinkOrders(game).isEmpty)
            if chapter == 7 { #expect(game.station.orders.allSatisfy { $0.processedItem == nil }) }
        }
    }

    @Test func earlyBatchesNeverIssueDrinks() throws {
        for batch in 1...3 {
            #expect(drinkOrders(try makeGame(chapter: 4, batch: batch)).isEmpty)
        }
    }

    @Test func stuckBoardSkipsDrinkOrder() throws {
        let game = try makeGame(chapter: 4, batch: 12, packed: true)
        #expect(game.board.isStuck)
        #expect(drinkOrders(game).isEmpty)
        #expect(!game.station.orders.isEmpty)
    }

    // MARK: 교체·저장

    @Test func issuedDrinkOrderKeepsReplacementProtectionRules() throws {
        let issued = try makeGame(chapter: 4, batch: 12)
        let drink = try #require(drinkOrders(issued).first)
        // 마지막 한 건이 아니면 교체할 수 없다.
        #expect(issued.orderReplacementCost(id: drink.id, now: now) == nil)

        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([drink]))
        var alone = try edited(issued) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [4], "completed": 6, "earnedCredits": 120]
            station["displaySlots"] = nil
        }
        #expect(alone.orderReplacementCost(id: drink.id, now: now) == 0)
        #expect(try reload(alone).orderReplacementCost(id: drink.id, now: now) == 0)
        let outcome168 = alone.replaceOrder(id: drink.id, now: now, maxCost: 0)
        #expect(outcome168)
        #expect(alone.station.orders.count == 1)
        #expect(alone.station.orders.first?.id != drink.id)
        #expect(alone.station.orders.first?.kitchenOutputID == nil)
    }

    @Test func drinkOrderRoundTripsAndNeverBecomesDaily() throws {
        let game = try makeGame(chapter: 4, batch: 13)
        let drink = try #require(drinkOrders(game).first)
        #expect(drink.kitchenOutputID == smoothieID)
        let reloaded = try reload(game)
        #expect(reloaded.station.orders == game.station.orders)
        #expect(reloaded.station.orders.filter(\.isDaily).allSatisfy { $0.kitchenOutputID == nil })
    }
}
