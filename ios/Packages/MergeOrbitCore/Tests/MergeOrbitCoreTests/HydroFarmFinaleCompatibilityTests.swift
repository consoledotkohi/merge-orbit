import Foundation
import Testing
@testable import MergeOrbitCore

/// 구 저장 진행이 달빛 베리 합치기(과일 6~8로 대응된 기존 수경 6~8)로 그대로 이어지는지 보는 연결 회귀.
/// 달빛 베리 8개를 실제 드래그로 구 수경 6→7→8까지 합치고(단계마다 저장 왕복),
/// 구 최종장 주문(수경 8단계 + 등대의 불씨) 납품과 도감 발견, 미수령 구역 보상 보존을 한 흐름으로 확인한다.
/// 합치기 규칙, 도감 보상 계산, 최종장 발급은 각 단위 테스트가 맡고 여기서는 이음새만 본다.
/// 수경 6~8은 `ProductionCatalog.legacyItems`로 과일 6~8에 대응하므로 합치기 결과 칸은 그대로 기존 `.item`이다.
struct HydroFarmFinaleCompatibilityTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let initialEnergy = 100
    private let finaleID = 7001

    private func legacy(_ level: Int) -> Item { Item(chain: .hydrofarm, level: level) }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func itemJSON(_ item: Item) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(item))
    }

    /// 달빛 베리 8개와 등대의 불씨가 놓인 7장 구 저장. 수경 1~5단계는 발견, 1~4단계만 수령하고 구역 보상은 미수령이다.
    /// 최종장 주문은 수경 8단계 + 등대의 불씨 하나만 남겨 둔다.
    private func oldSave() throws -> (game: MergeGame, berries: [BoardPosition], ember: BoardPosition) {
        let positions = BoardLayout.allPositions
        let berries = Array(positions.prefix(8))
        let ember = positions[12]
        var board = Board()
        for position in berries { board[position] = .item(legacy(5)) }
        board[ember] = .item(.lighthouseEmber)

        let order = SupplyOrder(id: finaleID, item: legacy(8), additionalItems: [.lighthouseEmber], isDaily: false,
                                freeReplacementAt: now, visitor: .oldlumen, isFinale: true)
        let orders = try JSONSerialization.jsonObject(with: JSONEncoder().encode([order]))
        let discovered = try (1...5).map { try itemJSON(legacy($0)) }
        let claimedItems = try (1...4).map { try itemJSON(legacy($0)) }

        let start = MergeGame(board: board, energy: Energy(current: initialEnergy, now: now), chapter: 7)
        let game = try edited(start) { json, station in
            json["discovered"] = discovered
            json["catalogRewardClaims"] = ["items": claimedItems, "sections": [] as [Any], "completion": false]
            station["orders"] = orders
            station["batch"] = ["slots": [0], "completed": 7, "earnedCredits": 100]
            station["displaySlots"] = nil
            station["nextID"] = finaleID
        }
        return (game, berries, ember)
    }

    private func expectHydrofarmStatuses(
        _ rewards: CatalogRewards, claimed: ClosedRange<Int>, pending: ClosedRange<Int>?,
        section: CatalogRewardStatus, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        for level in 1...8 {
            let expected: CatalogRewardStatus = claimed.contains(level) ? .claimed
                : (pending?.contains(level) == true ? .pending : .locked)
            #expect(rewards.itemStatus(legacy(level)) == expected, "수경 \(level)단계", sourceLocation: sourceLocation)
        }
        #expect(rewards.sectionStatus(.hydrofarm) == section, sourceLocation: sourceLocation)
        #expect(rewards.completionStatus == .locked, sourceLocation: sourceLocation)
    }

    @Test func moonberryDragsReachLegacyEightAndKeepFinaleDeliveryAndPendingRewards() throws {
        #expect(HydroFarmStages.bundledArtKeys.contains("fruit-6"))
        #expect((6...8).allSatisfy { Cell(ingredientID: "fruit-\($0)") == .item(legacy($0)) }, "기존 표현만 사용")
        let saved = try oldSave()
        var game = saved.game
        let b = saved.berries, ember = saved.ember
        let order = try #require(game.station.orders.first)
        #expect(order.isFinale && order.requiredCells == [.item(legacy(8)), .item(.lighthouseEmber)])
        #expect(!game.finaleDelivered)

        // 구 저장 상태: 5단계만 미수령, 6~8단계는 아직 발견 전.
        expectHydrofarmStatuses(game.catalogRewards(now: now), claimed: 1...4, pending: 5...5, section: .locked)
        #expect(game.catalogRewards(now: now).pendingTotal == 2)
        #expect(game.discovered == Set((1...5).map(legacy)))

        // 달빛 베리 8개 → 구 6단계 4개. 저장 왕복 뒤에도 같은 보드와 도감이 남는다.
        for pair in stride(from: 0, to: 8, by: 2) {
            #expect(game.drag(from: b[pair], to: b[pair + 1])
                == .merged(into: .item(legacy(6)), at: b[pair + 1], clearedScrap: []))
        }
        var restored = try reload(game)
        #expect(restored.board == game.board && restored.discovered == game.discovered)
        game = restored
        #expect(game.discovered.contains(legacy(6)) && !game.discovered.contains(legacy(7)))

        // 구 6단계 → 7단계 2개 → 8단계 1개.
        #expect(game.drag(from: b[1], to: b[3]) == .merged(into: .item(legacy(7)), at: b[3], clearedScrap: []))
        #expect(game.drag(from: b[5], to: b[7]) == .merged(into: .item(legacy(7)), at: b[7], clearedScrap: []))
        restored = try reload(game)
        #expect(restored.board == game.board && restored.discovered == game.discovered)
        game = restored
        var early = game // 8단계가 아직 없으면 최종장 주문은 납품되지 않는다.
        #expect(early.deliver(orderID: finaleID, now: now) == nil)
        #expect(game.drag(from: b[3], to: b[7]) == .merged(into: .item(legacy(8)), at: b[7], clearedScrap: []))
        game = try reload(game)
        #expect(game.board[b[7]] == .item(legacy(8)))
        #expect(game.board.count(of: legacy(5)) == 0 && game.board.count(of: legacy(8)) == 1)
        #expect(game.discovered == Set((1...8).map(legacy)))

        // 합치기만으로 보상이 바뀌지 않는다: 5~8단계 + 구역 미수령, 에너지 그대로.
        let rewards = game.catalogRewards(now: now)
        expectHydrofarmStatuses(rewards, claimed: 1...4, pending: 5...8, section: .pending)
        #expect(rewards.pendingTotal == 4 * 2 + CatalogRewards.sectionEnergy)
        #expect(game.energy.current == initialEnergy)

        // 구 최종장 주문: 8단계와 불씨가 갖춰진 뒤 한 번만 납품된다.
        var rng = FixedRandom(value: .max)
        let delivery = try #require(game.deliver(orderID: finaleID, now: now, using: &rng))
        #expect(delivery.order.isFinale && delivery.order.id == finaleID)
        #expect(delivery.positions == [b[7], ember])
        #expect(game.board[b[7]] == .empty && game.board[ember] == .empty)
        #expect(game.finaleDelivered)
        #expect(game.deliver(orderID: finaleID, now: now, using: &rng) == nil)
        game = try reload(game)
        #expect(game.finaleDelivered)
        #expect(game.station.orders.allSatisfy { !$0.isFinale })
        #expect(game.deliver(orderID: finaleID, now: now, using: &rng) == nil)

        // 납품 뒤에도 도감 발견과 미수령 보상이 그대로이고, 수령은 한 번만 된다.
        #expect(game.discovered == Set((1...8).map(legacy)))
        expectHydrofarmStatuses(game.catalogRewards(now: now), claimed: 1...4, pending: 5...8, section: .pending)
        #expect(game.claimAllCatalogRewards(now: now) == .claimed(4 * 2 + CatalogRewards.sectionEnergy))
        #expect(game.energy.current == initialEnergy + 4 * 2 + CatalogRewards.sectionEnergy)
        expectHydrofarmStatuses(game.catalogRewards(now: now), claimed: 1...8, pending: nil, section: .claimed)
        #expect(game.claimAllCatalogRewards(now: now) == .nothingToClaim)

        var restarted = try reload(game)
        expectHydrofarmStatuses(restarted.catalogRewards(now: now), claimed: 1...8, pending: nil, section: .claimed)
        #expect(restarted.claimAllCatalogRewards(now: now) == .nothingToClaim)
        #expect(restarted.energy.current == game.energy.current)
    }
}
