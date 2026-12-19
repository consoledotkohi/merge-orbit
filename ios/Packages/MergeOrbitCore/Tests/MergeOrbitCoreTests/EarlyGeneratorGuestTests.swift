import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)

private func generatorBoard(_ chains: [ItemChain]) -> Board {
    var board = Board()
    for chain in chains {
        guard let spot = board.nearestEmpty(to: BoardPosition(column: 0, row: 0)) else { continue }
        board[spot] = .generator(Generator(chain: chain))
    }
    return board
}

/// 무료 교체를 반복하며 발급된 모든 주문의 손님과 품목 체인을 모은다.
private func issued(chapter: Int, chains: [ItemChain], rounds: Int = 40) -> (guests: [GuestSpecies], chains: Set<ItemChain>, station: StationProgress, orders: [SupplyOrder]) {
    let board = generatorBoard(chains)
    var station = StationProgress(board: board, chapter: chapter, now: start)
    var guests = station.orders.map(\.guest)
    var seen = Set(station.orders.flatMap { $0.items.map(\.chain) })
    var all = station.orders
    for round in 0..<rounds {
        let now = start.addingTimeInterval(Double(round + 1) * 3600)
        let id = station.orders[round % station.orders.count].id
        _ = station.replace(id: id, board: board, storageFull: false, chapter: chapter, now: now, maxCost: 0)
        guests += station.orders.map(\.guest)
        all += station.orders
        seen.formUnion(station.orders.flatMap { $0.items.map(\.chain) })
    }
    return (guests, seen, station, all)
}

struct EarlyGeneratorGuestTests {
    @Test func chapterTwoSporeOrdersUseOnlyChapterTwoGuests() {
        let result = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
        #expect(result.chains.contains(.sporeFarm))
        #expect(result.guests.allSatisfy { $0.chapter <= 2 })
        #expect(!result.guests.contains(.murimuri) && !result.guests.contains(.kkumul))
    }

    @Test func chapterThreeCargoOrdersUseOnlyChapterThreeGuests() {
        let result = issued(chapter: 3, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock])
        #expect(result.chains.contains(.cargoDock))
        #expect(result.guests.allSatisfy { $0.chapter <= 3 })
        #expect(!result.guests.contains(.octo) && !result.guests.contains(.lumiwhale))
    }

    @Test func usualGuestsReturnWhenTheirChapterArrives() {
        let spore = issued(chapter: 3, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
        #expect(spore.guests.contains(.murimuri) || spore.guests.contains(.kkumul))
        let cargo = issued(chapter: 4, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock])
        #expect(cargo.guests.contains(.octo) || cargo.guests.contains(.lumiwhale))
    }

    @Test func visitorFollowsTheExistingEvenOddRule() throws {
        let spore = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
            .orders.filter { $0.items.first?.chain == .sporeFarm }
        try #require(!spore.isEmpty)
        for order in spore { #expect(order.guest == (order.id.isMultiple(of: 2) ? .pengla : .fros)) }
        let cargo = issued(chapter: 3, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock])
            .orders.filter { $0.items.first?.chain == .cargoDock }
        try #require(!cargo.isEmpty)
        for order in cargo { #expect(order.guest == (order.id.isMultiple(of: 2) ? .murimuri : .kkumul)) }
    }

    @Test func otherChainsKeepTheirOwnGuests() {
        let result = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
        for order in result.orders where order.items.first?.chain == .miner {
            #expect(order.guest == .tinkerbot)
        }
        for order in result.orders where order.items.first?.chain == .cometTank {
            #expect(order.guest == (order.id.isMultiple(of: 2) ? .pengla : .fros))
        }
    }

    @Test func preferenceBonusUsesTheActualGuest() {
        func order(_ chain: ItemChain, _ guest: GuestSpecies) -> SupplyOrder {
            SupplyOrder(id: 2, item: Item(chain: chain, level: 2), isDaily: false, freeReplacementAt: start,
                        preferencesUnlocked: true, visitor: guest)
        }
        #expect(!order(.sporeFarm, .pengla).hasPreferenceBonus)
        #expect(order(.sporeFarm, .fros).hasPreferenceBonus)
        #expect(!order(.cargoDock, .murimuri).hasPreferenceBonus)
        #expect(!order(.cargoDock, .kkumul).hasPreferenceBonus)
    }

    @Test func reloadedDumplingStockOrderKeepsEarlyGuestAndPreference() throws {
        let stock = try #require(Cell(ingredientID: "dumpling-1"))
        var board = generatorBoard([.miner, .hydrofarm, .cometTank, .sporeFarm])
        let spot = try #require(board.nearestEmpty(to: BoardPosition(column: 5, row: 5)))
        board[spot] = stock
        let station = StationProgress(board: board, chapter: 2, now: start)
        let order = try #require(station.orders.first { $0.requiredCells == [stock] })
        #expect(order.guest.chapter <= 2)
        let reloaded = try JSONDecoder().decode(SupplyOrder.self, from: JSONEncoder().encode(order))
        #expect(reloaded == order)
        #expect(reloaded.guest == order.guest)
        #expect(reloaded.hasPreferenceBonus == order.hasPreferenceBonus)
    }

    @Test func existingOrdersKeepTheirGuestAndChapterSevenVisitorsStay() throws {
        let legacy = SupplyOrder(id: 2, item: Item(chain: .sporeFarm, level: 2), isDaily: false, freeReplacementAt: start)
        let decoded = try JSONDecoder().decode(SupplyOrder.self, from: JSONEncoder().encode(legacy))
        #expect(decoded.guest == .murimuri)
        let late = issued(chapter: 7, chains: ItemChain.allCases, rounds: 12)
        #expect(late.guests.contains(.oldlumen) && late.guests.contains(.nova))
    }

    @Test func reloadingKeepsIssuedGuests() throws {
        let result = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm], rounds: 12)
        let data = try JSONEncoder().encode(result.station)
        let reloaded = try JSONDecoder().decode(StationProgress.self, from: data)
        #expect(reloaded.orders.map(\.guest) == result.station.orders.map(\.guest))
        #expect(reloaded.orders.map(\.id) == result.station.orders.map(\.id))
    }
}

// MARK: - 조기 손님 납품 호감도와 입주 보상

private let earlyChains: [ItemChain] = [.miner, .hydrofarm, .cometTank, .sporeFarm]
private let earlyCargoChains: [ItemChain] = earlyChains + [.cargoDock]

/// 저장 형식을 고쳐 건설 단계, 호감도, 보드를 바꾼 뒤 다시 불러온다. nil인 항목은 그대로 둔다.
private func rewritten(_ game: MergeGame, stages: [String: Int]? = nil, points: [String: Int]? = nil,
                       board: Board? = nil) throws -> MergeGame {
    let data = try JSONEncoder().encode(game)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var station = try #require(json["station"] as? [String: Any])
    if let stages { station["construction"] = ["stages": stages] }
    if let points { station["guestAffinity"] = ["points": points] }
    if let board {
        json["board"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board), options: [.fragmentsAllowed])
    }
    json["station"] = station
    return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
}

private func reloaded(_ game: MergeGame) throws -> MergeGame {
    try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
}

private func newGame(chapter: Int, chains: [ItemChain], extra: [Cell] = [], stages: [String: Int]) throws -> MergeGame {
    var board = generatorBoard(chains)
    for cell in extra {
        let spot = try #require(board.nearestEmpty(to: BoardPosition(column: 5, row: 5)))
        board[spot] = cell
    }
    let game = MergeGame(board: board, energy: Energy(current: 12, now: start), chapter: chapter)
    return try rewritten(game, stages: stages)
}

private func at(_ round: Int) -> Date { start.addingTimeInterval(Double(round) * 120) }

/// 무료 교체(난수 없음, 주문 ID 순환)를 최대 60번 반복해 조건에 맞는 실제 발급 주문을 찾는다. 없으면 nil이라 호출한 테스트가 실패한다.
private func findOrder(in game: inout MergeGame, from first: Int = 1, rounds: Int = 60,
                       where matches: (SupplyOrder) -> Bool) -> (order: SupplyOrder, round: Int)? {
    for round in first..<(first + rounds) {
        if let hit = game.station.orders.first(where: matches) { return (hit, round) }
        let orders = game.station.orders
        guard !orders.isEmpty else { return nil }
        _ = game.replaceOrder(id: orders[round % orders.count].id, now: at(round))
    }
    return nil
}

private func isEarlyCargo(_ order: SupplyOrder) -> Bool {
    order.items.first?.chain == .cargoDock && order.processedItem == nil && order.kitchenOutputID == nil
        && order.guest.chapter == 3
}

private func isEarlyMushroom(_ order: SupplyOrder) -> Bool {
    order.items.first?.chain == .sporeFarm && order.processedItem == nil && order.kitchenOutputID == nil
        && order.guest.chapter == 2
}

/// 요구 칸을 보드에 올려 즉시 납품 가능하게 만든다.
private func stocked(_ order: SupplyOrder, chains: [ItemChain]) throws -> Board {
    var board = generatorBoard(chains)
    for cell in order.requiredCells {
        let spot = try #require(board.nearestEmpty(to: BoardPosition(column: 5, row: 5)))
        board[spot] = cell
    }
    return board
}

/// 난수 결과(캡슐 5%)가 검증 대상이 아니므로 고정 난수로 재현한다.
private struct FixedRolls: RandomNumberGenerator {
    mutating func next() -> UInt64 { 0x9E37_79B9_7F4A_7C15 }
}

private func points(_ game: MergeGame) -> [GuestSpecies: Int] {
    Dictionary(uniqueKeysWithValues: GuestSpecies.allCases.map { ($0, game.station.affinity.points($0)) })
}

/// 지급 금화 = 주문 보상 + 레벨업 보상 + 묶음 완료 보너스. 세 가지를 따로 계산해 구분한다.
private func expectPaidBreakdown(_ delivery: Delivery, oldLevel: Int) {
    // fulfill은 attainedLevel을 먼저 올린 뒤 도달한 레벨 × 50을 더한다.
    let levelUp = delivery.newLevel.map { newLevel in
        ((oldLevel + 1)...newLevel).reduce(0) { $0 + $1 * 50 }
    } ?? 0
    let batch = delivery.completedOrderBatch?.bonusCredits ?? 0
    #expect(delivery.credits == delivery.reward.credits + levelUp + batch)
}

struct EarlyGuestAffinityTests {
    /// 납품 한 번이 실제 손님 한 종족만 1 올리고, 저장을 복원해도 다시 세지 않는다.
    private func expectSingleIncrease(_ play: MergeGame, order: SupplyOrder, now: Date) throws {
        var play = play
        let before = points(play)
        #expect(play.station.affinityUnlocked)
        var rng = FixedRolls()
        let delivery = try #require(play.deliver(orderID: order.id, now: now, using: &rng))
        #expect(delivery.order.id == order.id)
        #expect(delivery.order.guest == order.guest)
        let change = try #require(delivery.affinity)
        #expect(change.species == order.guest)
        #expect(!change.movedIn)

        var expected = before
        expected[order.guest, default: 0] += 1
        #expect(points(play) == expected)
        #expect(GuestSpecies.allCases.filter { points(play)[$0] != before[$0] } == [order.guest])

        let restored = try reloaded(play)
        #expect(points(restored) == expected)
        #expect(restored.station.affinity == play.station.affinity)
        #expect(!restored.station.orders.contains { $0.id == order.id })
        var again = restored
        #expect(again.deliver(orderID: order.id, now: now, using: &rng) == nil)
        #expect(points(again) == expected)
    }

    @Test func chapterTwoDumplingStockDeliveryRaisesOnlyItsEarlyGuestOnce() throws {
        let stock = try #require(Cell(ingredientID: "dumpling-1"))
        let play = try newGame(chapter: 2, chains: earlyChains, extra: [stock], stages: ["14": 3])
        let order = try #require(play.station.orders.first { $0.requiredCells == [stock] },
                                 "만두 재고를 요구하는 2장 포자 주문이 있어야 한다")
        #expect(order.processedItem == nil)
        #expect(order.guest == .pengla || order.guest == .fros)
        #expect(order.isReady(on: play.board))
        try expectSingleIncrease(play, order: order, now: start)
    }

    @Test func chapterTwoMushroomDeliveryRaisesOnlyItsEarlyGuestOnce() throws {
        var scratch = try newGame(chapter: 2, chains: earlyChains, stages: ["14": 3])
        let found = try #require(findOrder(in: &scratch, where: isEarlyMushroom),
                                 "2장 일반 버섯 조기 손님 주문이 발급되어야 한다")
        #expect(found.order.guest == .pengla || found.order.guest == .fros)
        let play = try rewritten(scratch, board: stocked(found.order, chains: earlyChains))
        let order = try #require(play.station.orders.first { $0.id == found.order.id })
        #expect(order == found.order)
        #expect(order.isReady(on: play.board))
        try expectSingleIncrease(play, order: order, now: at(found.round))
    }

    @Test func chapterThreeCargoDeliveryRaisesOnlyItsEarlyGuestOnce() throws {
        var scratch = try newGame(chapter: 3, chains: earlyCargoChains, stages: ["14": 3])
        let found = try #require(findOrder(in: &scratch, where: isEarlyCargo),
                                 "3장 화물 조기 손님 주문이 발급되어야 한다")
        #expect(found.order.guest == .murimuri || found.order.guest == .kkumul)
        let play = try rewritten(scratch, board: stocked(found.order, chains: earlyCargoChains))
        let order = try #require(play.station.orders.first { $0.id == found.order.id })
        #expect(order == found.order)
        #expect(order.isReady(on: play.board))
        try expectSingleIncrease(play, order: order, now: at(found.round))
    }

    @Test func chapterThreeFortiethDeliveryPaysBeforeResidencyThenNextPaysBonus() throws {
        let stages = ["14": 3, "34": 3]
        var scratch = try newGame(chapter: 3, chains: earlyCargoChains, stages: stages)
        let first = try #require(findOrder(in: &scratch, where: isEarlyCargo),
                                 "3장 화물 조기 손님 주문이 발급되어야 한다")
        let guest = first.order.guest
        let nowA = at(first.round)

        // 숙소가 완공됐고 하트 4개(39점)인 상태. 아직 입주 전이라 견적은 보너스가 없다.
        var play = try rewritten(scratch, points: [guest.rawValue: 39],
                                 board: stocked(first.order, chains: earlyCargoChains))
        let orderA = try #require(play.station.orders.first { $0.id == first.order.id })
        #expect(play.station.residencyUnlocked)
        #expect(play.station.affinity.points(guest) == 39)
        #expect(play.station.affinity.hearts(guest) == 4)
        #expect(!play.station.isResident(guest))
        let baseA = orderA.reward(at: nowA).credits
        let quoteA = play.station.reward(for: orderA, at: nowA).credits
        #expect(quoteA == baseA)
        let others = points(play).filter { $0.key != guest }
        let balanceA = play.station.credits
        let levelA = play.station.level

        var rng = FixedRolls()
        let deliveryA = try #require(play.deliver(orderID: orderA.id, now: nowA, using: &rng))
        #expect(deliveryA.order.guest == guest)
        #expect(deliveryA.affinity == AffinityChange(species: guest, heartsBefore: 4, heartsAfter: 5, movedIn: true))
        #expect(deliveryA.reward.credits == quoteA)
        expectPaidBreakdown(deliveryA, oldLevel: levelA)
        #expect(play.station.credits - balanceA == deliveryA.credits)
        #expect(play.station.affinity.points(guest) == 40)
        #expect(points(play).filter { $0.key != guest } == others)
        #expect(play.station.residents == [guest])

        // 복원해도 입주와 점수가 중복되지 않는다.
        var restored = try reloaded(play)
        #expect(restored.station.affinity.points(guest) == 40)
        #expect(restored.station.residents == [guest])
        #expect(restored.station.credits == play.station.credits)

        // 같은 손님의 다음 주문부터 +10%가 붙는다.
        let second = try #require(findOrder(in: &restored, from: first.round + 1) {
            // 정수 절사로 10금화 미만에서는 +10%가 0일 수 있어 기본 보상 10 이상만 고른다.
            isEarlyCargo($0) && $0.guest == guest && $0.reward(at: start).credits >= 10
        }, "입주한 같은 손님의 다음 화물 주문이 발급되어야 한다")
        let nowB = at(second.round)
        var next = try rewritten(restored, board: stocked(second.order, chains: earlyCargoChains))
        let orderB = try #require(next.station.orders.first { $0.id == second.order.id })
        let baseB = orderB.reward(at: nowB).credits
        let quoteB = next.station.reward(for: orderB, at: nowB).credits
        #expect(quoteB == orderB.reward(at: nowB, resident: true).credits)
        #expect(quoteB > baseB)
        let balanceB = next.station.credits
        let levelB = next.station.level

        let deliveryB = try #require(next.deliver(orderID: orderB.id, now: nowB, using: &rng))
        #expect(deliveryB.order.guest == guest)
        #expect(deliveryB.affinity == AffinityChange(species: guest, heartsBefore: 5, heartsAfter: 5, movedIn: false))
        #expect(deliveryB.reward.credits == quoteB)
        expectPaidBreakdown(deliveryB, oldLevel: levelB)
        #expect(next.station.credits - balanceB == deliveryB.credits)
        #expect(next.station.affinity.points(guest) == 41)
    }
}

// MARK: - 05시 일일 주문 갱신

struct EarlyDailyResetTests {
    /// 포자 농장(2장) 또는 화물 도크(3장)만 설치하면 후보가 그 체인 하나로 고정되어 탐색 없이 검증한다.
    @Test(arguments: [(2, ItemChain.sporeFarm, GuestSpecies.pengla, GuestSpecies.fros),
                      (3, ItemChain.cargoDock, GuestSpecies.murimuri, GuestSpecies.kkumul)])
    func dailyOrderRenewsOnlyAtFiveWithEarlyChainAndGuestAndSurvivesReload(
        chapter: Int, chain: ItemChain, even: GuestSpecies, odd: GuestSpecies
    ) throws {
        let initial = MergeGame(board: generatorBoard([chain]), energy: Energy(current: 12, now: start), chapter: chapter)
        var game = try rewritten(initial, stages: ["15": 2])
        game.refreshDay(now: start)
        let before = game.station
        let oldDailyOrder = before.orders.first(where: \.isDaily)
        let oldDaily = try #require(oldDailyOrder)
        let reset = before.nextReset

        // 05시 직전에는 저장을 복원해도 같은 주문이 유지된다.
        game.refreshDay(now: reset - 1)
        #expect(game.station == before)
        var early = try reloaded(game)
        early.refreshDay(now: reset - 1)
        #expect(early.station == before)

        game.refreshDay(now: reset)
        let dailyOrder = game.station.orders.first(where: \.isDaily)
        let daily = try #require(dailyOrder)
        #expect(daily.id != oldDaily.id)
        #expect(daily.items.first?.chain == chain)
        #expect(daily.guest == (daily.id.isMultiple(of: 2) ? even : odd))
        #expect(game.station.orders.filter { !$0.isDaily } == before.orders.filter { !$0.isDaily })
        #expect(game.station.nextReset == StationProgress.nextReset(after: reset))

        // 갱신 뒤 복원하고 같은 시각에 다시 갱신해도 새 주문이 유지된다.
        var restored = try reloaded(game)
        restored.refreshDay(now: reset)
        #expect(restored.station == game.station)
        #expect(restored.station.orders.first(where: \.isDaily) == daily)
    }
}
