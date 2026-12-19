import Foundation
import Testing
@testable import MergeOrbitCore

/// 실제로 발급된 ABC 주스·스무디 주문 하나를 끝까지 따라가는 연결 회귀.
/// 새싹 2개 더블터치(각 에너지 1) → 비트 합치기 → 믹서 시작·저장 왕복 → 완료 수령 → 해당 주문 납품 1회.
/// 개별 규칙(발급, 변환, 믹서 거부·취소, 주문 모델)은 각 단위 테스트가 맡고 여기서는 이음새만 본다.
struct ABCOrderFlowTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let allStages: [String: Int] = ["12": 3, "14": 3, "15": 2, "22": 3, "32": 3, "44": 3]
    private let startEnergy = 50

    private func pos(_ column: Int, _ row: Int) -> BoardPosition { BoardPosition(column: column, row: row) }

    private func cell(_ id: String) throws -> Cell { try #require(Cell(ingredientID: id), "\(id)") }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    /// 이전 묶음을 막 끝낸 4장 저장에서 `batch`번째 묶음을 발급받아 ABC 음료 주문을 꺼낸다.
    private func issuedDrinkOrder(batch number: Int) throws -> SupplyOrder {
        var board = Board()
        let chains: [ItemChain] = [.miner, .sporeFarm, .cargoDock, .hydrofarm, .cometTank]
        for (index, chain) in chains.enumerated() {
            board[pos(index, 1)] = .generator(Generator(chain: chain))
        }
        let initial = MergeGame(board: board, energy: Energy(now: now), chapter: 4)
        var game = try edited(initial) { _, station in
            station["orders"] = [] as [Any]
            station["batch"] = nil
            station["displaySlots"] = nil
            station["lastCompletedOrderBatch"] = [
                "number": number - 1, "total": 5, "earnedCredits": 90, "bonusCredits": 9]
            station["construction"] = ["stages": allStages]
        }
        game.refreshDay(now: now)
        return try #require(game.station.orders.first { $0.kitchenOutputID != nil })
    }

    /// 원재료만 놓인 보드에 발급 주문 하나만 남긴 저장. 주문 품목은 보드 아래쪽 줄에 따로 둔다.
    private func flowGame(order: SupplyOrder, ingredients: [(BoardPosition, Cell)]) throws -> MergeGame {
        var board = Board()
        for (position, cell) in ingredients { board[position] = cell }
        for (index, item) in order.items.enumerated() { board[pos(index, 6)] = .item(item) }
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        let game = MergeGame(board: board, energy: Energy(current: startEnergy, now: now), chapter: 4)
        return try edited(game) { _, station in
            station["orders"] = orders
            station["batch"] = ["slots": [4], "completed": 6, "earnedCredits": 120]
            station["displaySlots"] = nil
            station["nextID"] = order.id // 납품 뒤 재발급 주문이 원주문 ID를 다시 쓰지 않게 한다.
            station["construction"] = ["stages": allStages]
        }
    }

    @Test(arguments: [(12, "dish-mixer-021", false), (13, "dish-mixer-022", true)])
    func issuedABCOrderIsDeliveredOnceAfterSproutsBecomeBeetAndMixerFinishes(
        batch: Int, drink: String, withIce: Bool
    ) throws {
        let order = try issuedDrinkOrder(batch: batch)
        #expect(order.kitchenOutputID == drink)

        // 원재료 보드: 새싹 2개(구 키와 신규 키가 같은 칸), 사과, 당근, (스무디만) 얼음조각.
        let sprout = try cell("vegetable-2")
        #expect(sprout == .item(Item(chain: .hydrofarm, level: 2)))
        let sproutA = pos(0, 3), sproutB = pos(1, 3), apple = pos(2, 3), carrot = pos(3, 3), ice = pos(4, 3)
        var ingredients: [(BoardPosition, Cell)] = [
            (sproutA, sprout), (sproutB, sprout), (apple, try cell("fruit-3")), (carrot, try cell("vegetable-7")),
        ]
        if withIce { ingredients.append((ice, try cell("drink-1"))) }
        var game = try flowGame(order: order, ingredients: ingredients)
        #expect(game.station.orders == [order])
        #expect(game.isKitchenProcessingUnlocked(drink))

        // 변환: 새싹마다 에너지 1, 같은 입력 재호출은 거절되고 에너지를 더 쓰지 않는다.
        #expect(game.doubleTouch(at: sproutA, expected: sprout, now: now)
            == .converted(from: sprout, to: .beetSprout, at: sproutA))
        #expect(game.energy.current == startEnergy - 1)
        #expect(game.doubleTouch(at: sproutA, expected: sprout, now: now) == .staleInput)
        #expect(game.energy.current == startEnergy - 1)
        #expect(game.doubleTouch(at: sproutB, expected: sprout, now: now)
            == .converted(from: sprout, to: .beetSprout, at: sproutB))
        #expect(game.energy.current == startEnergy - 2)
        #expect(game.board[sproutA] == .converted(.beetSprout) && game.board[sproutB] == .converted(.beetSprout))

        // 비트 새싹 둘을 합치면 비트 하나가 남고 합치기는 에너지를 쓰지 않는다.
        #expect(game.drag(from: sproutA, to: sproutB) == .merged(into: .converted(.beet), at: sproutB, clearedScrap: []))
        #expect(game.board[sproutA] == .empty && game.board[sproutB] == .converted(.beet))
        #expect(game.energy.current == startEnergy - 2)

        // 재료가 갖춰지기 전에는 납품이 안 되고, 믹서 시작은 비트·사과·당근(·얼음)만 소비한다.
        var early = game
        #expect(early.deliver(orderID: order.id, now: now) == nil)
        let mixed = [sproutB, apple, carrot] + (withIce ? [ice] : [])
        let outcome96 = game.startKitchenProcessing(drink, at: mixed, now: now)
        #expect(outcome96)
        for position in mixed { #expect(game.board[position] == .empty) }
        for (index, item) in order.items.enumerated() { #expect(game.board[pos(index, 6)] == .item(item)) }
        #expect(game.energy.current == startEnergy - 2)
        // 가공 시작 표시(processingStarted)가 붙은 주문은 원주문과 `==`가 아니므로 시작 뒤 값을 따로 잡는다.
        let started = try #require(game.station.orders.first { $0.id == order.id })
        #expect(started.item == order.item && started.items == order.items)
        #expect(started.kitchenOutputID == drink && started.isDaily == order.isDaily)
        #expect(game.kitchenProcessingPhase(now: now) == .running(outputID: drink, remaining: 45))

        // 진행 중에는 수령도 납품도 안 되고, 저장 왕복 뒤에도 같은 작업과 주문이 남는다.
        #expect(game.claimProcessing(now: now + 5) == .notReady)
        #expect(game.deliver(orderID: order.id, now: now + 5) == nil)
        game = try reload(game)
        game.resume(now: now + 10)
        #expect(game.kitchenProcessingPhase(now: now + 10) == .running(outputID: drink, remaining: 35))
        #expect(game.station.orders.first { $0.id == order.id } == started)

        game = try reload(game)
        game.resume(now: now + 100)
        #expect(game.kitchenProcessingPhase(now: now + 100) == .ready(outputID: drink))
        #expect(game.deliver(orderID: order.id, now: now + 100) == nil) // 수령 전에는 보드에 음료가 없다.

        // 수령한 음료와 주문 품목으로 해당 주문만 한 번 납품된다.
        let claimedAt: BoardPosition
        switch game.claimProcessing(now: now + 100) {
        case .claimed(let at): claimedAt = at
        default: Issue.record("완료 수령이 실패했다"); return
        }
        let drinkCell = try cell(drink)
        #expect(game.board[claimedAt] == drinkCell)
        #expect(order.isReady(on: game.board))
        #expect(game.kitchenProcessingOutputID() == nil)

        let deliveries = game.station.deliveries
        let outcome131 = game.deliver(orderID: order.id, now: now + 100)
        let delivery = try #require(outcome131)
        #expect(delivery.order == started)
        #expect(delivery.order.id == order.id && delivery.order.items == order.items)
        #expect(delivery.order.kitchenOutputID == drink)
        #expect(delivery.positions.contains(claimedAt))
        #expect(delivery.positions.count == order.items.count + 1)
        #expect(delivery.credits >= delivery.reward.credits && delivery.reward.credits > 0)
        #expect(game.station.deliveries == deliveries + 1)
        #expect(!game.station.orders.contains { $0.id == order.id }) // 재발급 주문이 같은 ID를 쓰지 않는다.
        #expect(game.board[claimedAt] == .empty)
        for (index, _) in order.items.enumerated() { #expect(game.board[pos(index, 6)] == .empty) }

        // 같은 주문은 저장을 다시 읽어도 두 번 납품되지 않는다.
        #expect(game.deliver(orderID: order.id, now: now + 101) == nil)
        game = try reload(game)
        #expect(game.deliver(orderID: order.id, now: now + 102) == nil)
        #expect(game.station.deliveries == deliveries + 1)
    }
}
