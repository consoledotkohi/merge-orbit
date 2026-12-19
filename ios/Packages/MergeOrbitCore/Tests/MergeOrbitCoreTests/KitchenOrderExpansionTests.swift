import Foundation
import Testing
@testable import MergeOrbitCore

struct KitchenOrderExpansionTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let dish = "dish-counter-001"
    private let companion = Item(chain: .miner, level: 5)
    private let olderItem = Item(chain: .miner, level: 2)

    private func position(_ column: Int, _ row: Int) -> BoardPosition {
        BoardPosition(column: column, row: row)
    }

    private func board() throws -> Board {
        var board = Board()
        board[position(0, 0)] = .generator(Generator(chain: .miner))
        board[position(0, 1)] = .item(olderItem)
        for column in 0..<5 { board[position(column, 2)] = .item(companion) }
        board[position(0, 3)] = try #require(Cell(ingredientID: "dish-counter-010"))
        board[position(1, 3)] = try #require(Cell(ingredientID: "fruit-1"))
        return board
    }

    @Test func newDishesUseCatalogIDsAndKeepSoupOnTheItemPath() {
        let abc = ["dish-mixer-021", "dish-mixer-022"]
        let newDishes = Set(KitchenOrderCandidates.outputIDs + abc)
        #expect(newDishes.count == 297)
        #expect(newDishes == Set(KitchenInputs.supportedOutputIDs).subtracting([RecipePlanner.mixerSoupID]))
        let soup = Item(chain: .sporeFarm, level: 6)
        #expect(Cell(ingredientID: RecipePlanner.mixerSoupID) == .item(soup))
        let order = SupplyOrder(id: 1, item: soup, isDaily: false, freeReplacementAt: now,
                                kitchenOutputID: RecipePlanner.mixerSoupID)
        #expect(order.requiredCells == [.item(soup)])
    }

    @Test(arguments: KitchenInputs.supportedOutputIDs.filter { $0 != RecipePlanner.mixerSoupID })
    func orderKeepsOutputIDAndRequiredCellsAcrossSave(output: String) throws {
        let cell = try #require(Cell(ingredientID: output))
        let order = SupplyOrder(id: 1, item: companion, isDaily: false, freeReplacementAt: now,
                                kitchenOutputID: output)
        let restored = try JSONDecoder().decode(SupplyOrder.self, from: JSONEncoder().encode(order))
        #expect(restored.kitchenOutputID == output)
        #expect(restored.requiredCells == [.item(companion), cell])
    }

    @Test func lockedMachineAndReservedStockBlockOnlyUnfillableRecipes() throws {
        let board = try board()
        let locked = Construction()
        let unlocked = try JSONDecoder().decode(Construction.self, from: Data(#"{"stages":{"12":3}}"#.utf8))
        let context = KitchenOrderContext(energy: 0, storage: [], pendingOutputs: [])
        let ready = KitchenOrderCandidates(board: board, orders: [], projects: unlocked, chapter: 7, context: context)
        #expect(ready.canIssue(dish, companion: companion))
        let lockedInventory = KitchenOrderCandidates(board: board, orders: [], projects: locked,
                                                    chapter: 7, context: context)
        #expect(!lockedInventory.canIssue(dish, companion: companion))
        let reserved = SupplyOrder(id: 1, item: olderItem, isDaily: false, freeReplacementAt: now,
                                   kitchenOutputID: "dish-counter-010")
        let committed = KitchenOrderCandidates(board: board, orders: [reserved], projects: unlocked,
                                              chapter: 7, context: context)
        #expect(!committed.canIssue(dish, companion: companion))
        let inProgress = KitchenOrderContext(energy: 0, storage: [], pendingOutputs: ["dish-counter-010"])
        let withWork = KitchenOrderCandidates(board: board, orders: [reserved], projects: unlocked,
                                             chapter: 7, context: inProgress)
        #expect(withWork.canIssue(dish, companion: companion))
    }

    @Test func budgetRejectsHighProductionButAcceptsStockedIngredients() throws {
        var board = Board()
        board[position(0, 0)] = .generator(Generator(chain: .hydrofarm))
        board[position(1, 0)] = .generator(Generator(chain: .cometTank))
        board[position(2, 0)] = .item(companion)
        let unlocked = try JSONDecoder().decode(Construction.self, from: Data(#"{"stages":{"12":3}}"#.utf8))
        let lowEnergy = KitchenOrderContext(energy: 0, storage: [], pendingOutputs: [])
        let budget = KitchenOrderCandidates(board: board, orders: [], projects: unlocked, chapter: 4, context: lowEnergy)
        #expect(budget.canIssue("dish-mixer-001", companion: companion))
        #expect(!budget.canIssue("dish-mixer-020", companion: companion))
        board[position(3, 0)] = try #require(Cell(ingredientID: "vegetable-8"))
        let stocked = KitchenOrderCandidates(board: board, orders: [], projects: unlocked, chapter: 4, context: lowEnergy)
        #expect(stocked.canIssue("dish-mixer-020", companion: companion))
    }

    @Test func restoredCounterOrderSurvivesResetAndDeliversOnce() throws {
        let index = try #require(KitchenOrderCandidates.outputIDs.firstIndex(of: dish))
        let initial = MergeGame(board: try board(), energy: Energy(current: 50, now: now), chapter: 7)
        var game = try edited(initial) { _, station in
            station["orders"] = [] as [Any]
            station["batch"] = nil
            station["displaySlots"] = nil
            station["lastCompletedOrderBatch"] = ["number": index + 3, "total": 8, "earnedCredits": 90, "bonusCredits": 9]
            station["construction"] = ["stages": ["12": 3]]
        }
        let order = try #require(game.station.orders.first { $0.kitchenOutputID == dish })
        #expect(game.station.orders.filter { $0.kitchenOutputID != nil }.count == 1)
        let reset = StationProgress.nextReset(after: now)
        game.refreshDay(now: reset)
        #expect(game.station.orders.contains(order))
        let started = game.startKitchenProcessing(dish, at: [position(0, 3), position(1, 3)], on: .counter, now: reset)
        #expect(started)
        game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(game.deliver(orderID: order.id, now: reset + 45) == nil)
        guard case .claimed(let claimed) = game.claimProcessing(for: .counter, now: reset + 45) else {
            Issue.record("조리대 결과를 수령하지 못했다")
            return
        }
        let result = game.deliver(orderID: order.id, now: reset + 45)
        let delivery = try #require(result)
        #expect(delivery.positions.contains(claimed))
        #expect(game.board[claimed] == .empty)
        #expect(game.deliver(orderID: order.id, now: reset + 45) == nil)
    }

    @Test func finalDeliveryIssuesNextBatchUsingKitchenContext() throws {
        let index = try #require(KitchenOrderCandidates.outputIDs.firstIndex(of: dish))
        let last = SupplyOrder(id: 100, item: olderItem, isDaily: false, freeReplacementAt: now)
        let orderData = try JSONSerialization.jsonObject(with: JSONEncoder().encode([last]))
        let initial = MergeGame(board: try board(), energy: Energy(current: 50, now: now), chapter: 7)
        var game = try edited(initial) { _, station in
            station["orders"] = orderData
            station["batch"] = ["slots": [0], "completed": 7, "earnedCredits": 90]
            station["displaySlots"] = nil
            station["nextID"] = last.id
            station["lastCompletedOrderBatch"] = ["number": index + 2, "total": 8, "earnedCredits": 90, "bonusCredits": 9]
            station["construction"] = ["stages": ["12": 3]]
        }
        #expect(game.deliver(orderID: last.id, now: now)?.completedOrderBatch?.number == index + 3)
        #expect(game.station.orders.contains { $0.kitchenOutputID == dish })
    }
}
