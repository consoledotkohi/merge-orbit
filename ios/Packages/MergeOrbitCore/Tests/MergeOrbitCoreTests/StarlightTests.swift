import Foundation
import Testing
@testable import MergeOrbitCore

struct StarlightTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let lens = BoardPosition(column: 0, row: 0)
    private let first = BoardPosition(column: 1, row: 0)
    private let second = BoardPosition(column: 2, row: 0)

    private func game(
        board: Board, stages: [String: Int] = [:], credits: Int = 0, matter: Int = 0,
        storage: [Item] = [], capacity: Int = 4, legacy: Bool = false
    ) throws -> MergeGame {
        let source = MergeGame(board: board, energy: Energy(now: now), chapter: 7, storageCapacity: capacity)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(source))
        var snapshot = try #require(json as? [String: Any])
        var station = try #require(snapshot["station"] as? [String: Any])
        station["construction"] = ["stages": stages]
        station["credits"] = credits
        station["darkMatter"] = matter
        snapshot["station"] = station
        snapshot["storage"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(storage))
        if legacy { snapshot.removeValue(forKey: "starlightSlots") }
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
    }

    private func roundTrip(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func ingredients(level: Int, full: Bool = false) -> Board {
        var board = Board()
        if full {
            for position in BoardLayout.allPositions { board[position] = .scrap }
        }
        board[lens] = .special(SpecialGenerator(kind: .starlightLens, level: 1))
        board[first] = .item(Item(chain: .miner, level: level))
        board[second] = .item(Item(chain: .hydrofarm, level: level))
        return board
    }

    @Test(arguments: [15, 18, 21, 25, 30].enumerated().map { ($0.offset + 3, $0.element) })
    func recipesConsumeInputsAndSurviveSave(recipe: (level: Int, minutes: Int)) throws {
        var game = try game(board: ingredients(level: recipe.level), legacy: true)
        let quote = try #require(game.starlightFusionQuote(lens: lens, first: first, second: second))
        #expect(quote.output == Item(chain: .starlight, level: recipe.level - 2))
        #expect(quote.duration == Double(recipe.minutes * 60))
        let invalidSlotRejected = !game.startStarlightFusion(quote, slot: 3, now: now)
        #expect(invalidSlotRejected)
        let started = game.startStarlightFusion(quote, slot: 0, now: now)
        #expect(started)
        let staleQuoteRejected = !game.startStarlightFusion(quote, slot: 1, now: now)
        #expect(staleQuoteRejected)
        #expect(game.board[first] == .empty)
        #expect(game.board[second] == .empty)
        game = try roundTrip(game)
        #expect(game.starlightSlots[0]?.remaining(at: now - 3600) == quote.duration)
        let waitingBeforeDeadline = game.claimStarlightFusion(slot: 0, lens: lens, now: now + quote.duration - 1) == .waiting
        #expect(waitingBeforeDeadline)
        let collectedAtDeadline = game.claimStarlightFusion(slot: 0, lens: lens, now: now + quote.duration) == .board(quote.output, first)
        #expect(collectedAtDeadline)
        #expect(game.discovered.contains(quote.output))
        let repeatClaimRejected = game.claimStarlightFusion(slot: 0, lens: lens, now: now + quote.duration) == .unavailable
        #expect(repeatClaimRejected)
    }

    @Test func fullOutputsPersistThroughSaveAndCanBeRetrieved() throws {
        var board = ingredients(level: 4, full: true)
        let generator = BoardPosition(column: 3, row: 0)
        board[generator] = .generator(Generator(chain: .miner))
        let stored = Item(chain: .relic, level: 1)
        var game = try game(board: board, storage: [stored], capacity: 1)
        let quote = try #require(game.starlightFusionQuote(lens: lens, first: first, second: second))
        let started = game.startStarlightFusion(quote, slot: 2, now: now)
        #expect(started)
        _ = game.tapGenerator(at: generator, now: now)
        _ = game.tapGenerator(at: generator, now: now)
        #expect(game.board.emptyCount == 0)
        let ready = now + quote.duration
        let blockedWhileFull = game.claimStarlightFusion(slot: 2, lens: lens, now: ready) == .full
        #expect(blockedWhileFull)
        #expect(!game.discovered.contains(quote.output))
        game.resume(now: ready)
        game = try roundTrip(game)
        let persistedWhileFull = game.claimStarlightFusion(slot: 2, lens: lens, now: now) == .full
        #expect(persistedWhileFull)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(game))
        var snapshot = try #require(json as? [String: Any])
        snapshot["storageCapacity"] = 2
        game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
        let sentToStorage = game.claimStarlightFusion(slot: 2, lens: lens, now: now) == .storage(quote.output)
        #expect(sentToStorage)
        #expect(game.storage == [stored, quote.output])
        #expect(game.discovered.contains(quote.output))
    }

    @Test func slotsRunIndependentlyAndStarlightCanMerge() throws {
        var board = ingredients(level: 3)
        let pairs = stride(from: 1, through: 5, by: 2).map { column in
            (BoardPosition(column: column, row: 0), BoardPosition(column: column + 1, row: 0))
        }
        for (a, b) in pairs {
            board[a] = .item(Item(chain: .miner, level: 3))
            board[b] = .item(Item(chain: .hydrofarm, level: 3))
        }
        var game = try game(board: board)
        for (slot, pair) in pairs.enumerated() {
            let quote = try #require(game.starlightFusionQuote(lens: lens, first: pair.0, second: pair.1))
            let started = game.startStarlightFusion(quote, slot: slot, now: now + Double(slot))
            #expect(started)
        }
        #expect(game.starlightSlots.compactMap { $0 }.count == 3)
        let firstSlotReady = game.claimStarlightFusion(slot: 0, lens: lens, now: now + 900) == .board(Item(chain: .starlight, level: 1), first)
        #expect(firstSlotReady)
        let secondSlotWaiting = game.claimStarlightFusion(slot: 1, lens: lens, now: now + 900) == .waiting
        #expect(secondSlotWaiting)
        guard case .board(_, let next) = game.claimStarlightFusion(slot: 1, lens: lens, now: now + 901) else {
            Issue.record("The second slot did not release its output")
            return
        }
        let merged = Item(chain: .starlight, level: 2)
        let mergedOnBoard = game.drag(from: first, to: next) == .merged(into: .item(merged), at: next, clearedScrap: [])
        #expect(mergedOnBoard)
        #expect(game.discovered.contains(merged))
        #expect(MergeGame.merge(.item(.lighthouseEmber), .item(.lighthouseEmber)) == nil)
    }

    @Test func paidAndAdAccelerationAreSingleUse() throws {
        var game = try game(board: ingredients(level: 7), matter: 15)
        let quote = try #require(game.starlightFusionQuote(lens: lens, first: first, second: second))
        let started = game.startStarlightFusion(quote, slot: 0, now: now)
        #expect(started)
        let lowerQuoteRejected = !game.skipStarlightFusion(slot: 0, lens: lens, now: now, maxCost: 14)
        #expect(lowerQuoteRejected)
        #expect(game.station.darkMatter == 15)
        let paid = game.skipStarlightFusion(slot: 0, lens: lens, now: now, maxCost: 15)
        #expect(paid)
        let secondPaymentRejected = !game.skipStarlightFusion(slot: 0, lens: lens, now: now - 60, maxCost: 15)
        #expect(secondPaymentRejected)
        let unnecessaryAdRejected = !game.claimStarlightCooldownAd(.rewarded(token: "once"), slot: 0, lens: lens, now: now)
        #expect(unnecessaryAdRejected)
        #expect(game.station.cooldownAdSkipsRemaining == 3)
        #expect(game.station.darkMatter == 0)
    }

    @Test func baseCatalogCompletionAndStarlightRemainIndependent() {
        let basic = ItemChain.allCases.flatMap { chain in
            (1...chain.maximumLevel).map { Item(chain: chain, level: $0) }
        }
        let starlight = (1...5).map { Item(chain: .starlight, level: $0) }
        let original = CatalogRewards(discovered: Set(basic), claims: CatalogRewardClaims(), remainingCapacity: 999)
        let all = CatalogRewards(discovered: Set(basic + starlight), claims: CatalogRewardClaims(), remainingCapacity: 999)
        let outstanding = CatalogRewards(discovered: Set(basic + starlight), claims: original.claimsAfterCollecting, remainingCapacity: 999)
        #expect(original.pendingTotal == 240)
        #expect(all.pendingTotal == 258)
        #expect(outstanding.pendingTotal == 18)
        #expect(outstanding.completionStatus == .claimed)
        #expect(outstanding.sectionStatus(.starlight) == .pending)
    }
}

extension StarlightTests {
    @Test func finaleConsumesOneEmberAndGatesConstructionExactlyOnce() throws {
        let stages = ["71": 3, "72": 4, "73": 3, "74": 3, "75": 3]
        var board = Board()
        for (position, chain) in zip(BoardLayout.allPositions, ItemChain.allCases) {
            board[position] = .generator(Generator(chain: chain))
        }
        var game = try game(board: board, stages: stages, credits: 3_000, legacy: true)
        let stairs = try #require(game.buildings.first { $0.id == Building.lighthouseStairs })
        let order = try #require(game.station.orders.first { $0.isFinale })
        #expect(order.item == Item(chain: ItemChain.allCases[(order.id - 1) % ItemChain.allCases.count], level: 6))
        #expect(order.requiredCells == [.item(order.item), .item(.lighthouseEmber)])
        let replacementRejected = !game.replaceOrder(id: order.id, now: now + 120)
        #expect(replacementRejected)
        #expect(stairs.requiresFinaleDelivery)
        #expect(!game.canBuild(stairs))
        let lockedBuildRejected = !game.build(stairs, now: now)
        #expect(lockedBuildRejected)
        #expect(game.station.credits == 3_000)
        let incompleteOrderRejected = game.deliver(orderID: order.id, now: now) == nil
        #expect(incompleteOrderRejected)

        let empty = BoardLayout.allPositions.filter { board[$0] == .empty }
        for (position, item) in zip(empty, order.items) { board[position] = .item(item) }
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(game))
        var snapshot = try #require(json as? [String: Any])
        snapshot["board"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
        var station = try #require(snapshot["station"] as? [String: Any])
        var orders = try #require(station["orders"] as? [[String: Any]])
        let finaleIndex = try #require(orders.firstIndex { $0["id"] as? Int == order.id })
        let legacyExtras = [Item(chain: .cometTank, level: 6), Item(chain: .plasma, level: 6), .lighthouseEmber]
        orders[finaleIndex]["additionalItems"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(legacyExtras))
        station["orders"] = orders
        snapshot["station"] = station
        game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
        let migrated = try #require(game.station.orders.first { $0.isFinale })
        #expect(migrated.id == order.id && migrated.requiredCells == order.requiredCells)
        var rng = FixedRandom(value: .max)
        let delivered = game.deliver(orderID: order.id, now: now, using: &rng)?.order.isFinale == true
        #expect(delivered)
        #expect(game.board.count(of: .lighthouseEmber) == 0)
        #expect(game.finaleDelivered)
        let repeatDeliveryRejected = game.deliver(orderID: order.id, now: now, using: &rng) == nil
        #expect(repeatDeliveryRejected)
        game = try roundTrip(game)
        #expect(game.finaleDelivered)
        #expect(game.station.orders.allSatisfy { !$0.isFinale })
        let gold = game.station.credits
        let builtStairs = game.build(stairs, now: now)
        #expect(builtStairs)
        #expect(game.station.credits == gold - (stairs.cost ?? 0))
        let staleBuildRejected = !game.build(stairs, now: now)
        #expect(staleBuildRejected)

        let matter = game.station.darkMatter
        for _ in 0..<2 {
            let top = try #require(game.buildings.first { $0.id == Building.lighthouseTop })
            let builtStage = game.build(top, now: now)
            #expect(builtStage)
        }
        let lighting = try #require(game.buildings.first { $0.id == Building.lighthouseTop })
        let lightingGold = game.station.credits
        #expect(lighting.requiresLighthouseEmber)
        #expect(!game.canBuild(lighting))
        let reusedFinaleEmber = game.build(lighting, now: now)
        #expect(!reusedFinaleEmber)
        #expect(game.station.credits == lightingGold)
        #expect(game.station.darkMatter == matter)
        #expect(!game.isLighthouseLit)
        game = try funded(game, credits: lightingGold, dark: matter, chapter: 7, lightingEmber: true)
        let lit = game.build(lighting, now: now)
        #expect(lit)
        #expect(!game.hasLighthouseEmber)
        #expect(game.station.credits == lightingGold - (lighting.cost ?? 0))
        #expect(game.isLighthouseLit)
        #expect(game.station.darkMatter == matter + 30)
        game = try roundTrip(game)
        #expect(game.isLighthouseLit)
        #expect(game.station.darkMatter == matter + 30)
        let regular = try #require(game.station.orders.first)
        let regularReplacementSucceeded = game.replaceOrder(id: regular.id, now: now + 120)
        #expect(regularReplacementSucceeded)
        #expect(game.station.orders.allSatisfy { !$0.items.contains(.lighthouseEmber) })
        let availableOrder = try #require(game.station.orders.first)
        var postLightingBoard = game.board
        let freeCells = BoardLayout.allPositions.filter { postLightingBoard[$0] == .empty }
        for (position, item) in zip(freeCells, availableOrder.items) { postLightingBoard[position] = .item(item) }
        let postLightingJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(game))
        var postLightingSave = try #require(postLightingJSON as? [String: Any])
        postLightingSave["board"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(postLightingBoard))
        game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: postLightingSave))
        let regularDelivery = game.deliver(orderID: availableOrder.id, now: now + 120, using: &rng)
        #expect(regularDelivery?.order.id == availableOrder.id)
        #expect(game.isLighthouseLit)
        #expect(!game.station.orders.isEmpty)
    }

    @Test(arguments: [false, true])
    func unfinishedLegacyLightingConsumesExactlyOneEmberWhenAffordable(warehouseOnly: Bool) throws {
        let stages = ["71": 3, "72": 4, "73": 3, "74": 4, "75": 3, "76": 2]
        var board = Board()
        if !warehouseOnly { board[first] = .item(.lighthouseEmber) }
        let stored = Item(chain: .miner, level: 2)
        let inventory = [stored, .lighthouseEmber, stored]
        var game = try game(board: board, stages: stages, credits: 0, matter: 12, storage: inventory, legacy: true)
        let lighting = try #require(game.buildings.first { $0.id == Building.lighthouseTop })
        let cost = try #require(lighting.cost)
        #expect(game.finaleDelivered)
        #expect(!game.isLighthouseLit)
        #expect(game.hasLighthouseEmber)
        #expect(!game.canBuild(lighting))
        let unfundedBuild = game.build(lighting, now: now)
        #expect(!unfundedBuild)
        #expect(game.board == board)
        #expect(game.storage == inventory)
        #expect(game.station.credits == 0)
        #expect(game.station.darkMatter == 12)
        game = try funded(game, credits: cost, dark: 12, chapter: 7)
        #expect(game.canBuild(lighting))
        let fundedBuild = game.build(lighting, now: now)
        #expect(fundedBuild)
        #expect(game.isLighthouseLit)
        #expect(game.board.count(of: .lighthouseEmber) == 0)
        #expect(game.storage == (warehouseOnly ? [stored, stored] : inventory))
        #expect(game.station.credits == 0)
        #expect(game.station.darkMatter == 42)
        game = try roundTrip(game)
        let replay = game.build(lighting, now: now)
        #expect(!replay)
        #expect(game.storage == (warehouseOnly ? [stored, stored] : inventory))
        #expect(game.station.darkMatter == 42)
    }

    @Test func completedLegacyFinaleKeepsProgressAndLensIsGrantedOnce() throws {
        let stages = ["71": 3, "72": 4, "73": 3, "74": 4, "75": 3, "76": 3]
        var game = try game(board: Board(), stages: stages, credits: 80, matter: 30, legacy: true)
        #expect(game.finaleDelivered)
        #expect(game.isLighthouseLit)
        #expect(game.starlightSlots.allSatisfy { $0 == nil })
        #expect(game.station.orders.allSatisfy { !$0.isFinale })
        #expect(game.pendingSpecials.filter { $0.kind == .starlightLens }.count == 1)
        let placedLens = game.placePendingSpecials(allowStarlightLens: true).count == 1
        #expect(placedLens)
        game = try roundTrip(game)
        #expect(game.pendingSpecials.isEmpty)
        #expect(game.station.credits == 80)
        #expect(game.station.darkMatter == 30)
    }
}

extension StarlightTests {
    @Test func specialAndLensAdsShareQuotaAndRejectDuplicateRewards() throws {
        var board = ingredients(level: 3)
        let specials = (3...5).map { BoardPosition(column: $0, row: 0) }
        for position in specials {
            var capsule = SpecialGenerator(kind: .capsule, level: 3)
            for _ in 0..<3 { capsule.use(now: now) }
            board[position] = .special(capsule)
        }
        var game = try game(board: board)
        let quote = try #require(game.starlightFusionQuote(lens: lens, first: first, second: second))
        let started = game.startStarlightFusion(quote, slot: 0, now: now)
        #expect(started)
        let firstClaim = game.claimSpecialCooldownAd(.rewarded(token: "first"), at: specials[0], now: now)
        #expect(firstClaim)
        let duplicate = game.claimStarlightCooldownAd(.rewarded(token: "first"), slot: 0, lens: lens, now: now)
        #expect(!duplicate)
        let lensClaim = game.claimStarlightCooldownAd(.rewarded(token: "lens"), slot: 0, lens: lens, now: now)
        #expect(lensClaim)
        let lastClaim = game.claimSpecialCooldownAd(.rewarded(token: "last"), at: specials[1], now: now)
        #expect(lastClaim)
        let exhausted = game.claimSpecialCooldownAd(.rewarded(token: "exhausted"), at: specials[2], now: now)
        #expect(!exhausted)
        #expect(game.station.cooldownAdSkipsRemaining == 0)
        game = try roundTrip(game)
        #expect(game.station.cooldownAdSkipsRemaining == 0)
        game.resume(now: game.station.nextReset)
        #expect(game.station.cooldownAdSkipsRemaining == 3)
    }
}

extension StarlightTests {
    /// 렌즈 공방 완공 저장을 불러온 뒤 resume 이후에 대기 렌즈가 마지막 칸을 채우면 피날레 단독 구제 판정이 다시 이뤄져야 한다.
    @Test func pendingLensFillingLastCellRescuesLoneFinale() throws {
        let positions = BoardLayout.allPositions
        let stockItem = Item(chain: .hydrofarm, level: 1)
        var board = Board()
        for position in positions.dropLast(2) { board[position] = .scrap }
        board[positions[positions.count - 2]] = .item(stockItem)
        let finale = SupplyOrder(id: 7001, item: Item(chain: .miner, level: 6), additionalItems: [.lighthouseEmber],
                                 isDaily: false, freeReplacementAt: now, visitor: .oldlumen, isFinale: true)
        let source = MergeGame(board: board, energy: Energy(now: now), chapter: 7)
        var snapshot = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(source)) as? [String: Any])
        var station = try #require(snapshot["station"] as? [String: Any])
        station["orders"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode([finale]))
        station["batch"] = ["slots": [0], "completed": 7, "earnedCredits": 100]
        station["displaySlots"] = nil
        station["nextID"] = 7001
        // 렌즈 공방 완공 저장은 대기 렌즈를 소급 지급받는다.
        station["construction"] = ["stages": ["72": 4]]
        snapshot["station"] = station
        snapshot["pendingSpecials"] = nil
        var game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
        #expect(game.pendingSpecials.filter { $0.kind == .starlightLens }.count == 1)

        game.resume(now: now)
        #expect(!game.board.isStuck)
        #expect(game.station.orders.map(\.isFinale) == [true])
        let withoutNow = game.placePendingSpecials(allowStarlightLens: true)
        #expect(withoutNow.count == 1)
        #expect(game.board.isStuck)
        #expect(game.station.orders.map(\.isFinale) == [true], "now 없이 배치하면 구제 판정은 하지 않는다")

        // 같은 조건을 now 전달로 다시 만든다.
        var again = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
        again.resume(now: now)
        let placed = again.placePendingSpecials(allowStarlightLens: true, now: now)
        #expect(placed.count == 1)
        #expect(again.station.orders.count == 2)
        #expect(again.station.orders.filter(\.isFinale).count == 1)
        let ordinary = try #require(again.station.orders.first { !$0.isFinale })
        #expect(ordinary.isReady(on: again.board))

        let idsBeforeRepeat = again.station.orders.map(\.id)
        let repeated = again.placePendingSpecials(allowStarlightLens: true, now: now)
        #expect(repeated.isEmpty)
        again.refreshDay(now: now)
        let ids = again.station.orders.map(\.id)
        #expect(ids == idsBeforeRepeat)
        #expect(Set(ids).count == ids.count)

        let delivered = again.deliver(orderID: ordinary.id, now: now) != nil
        #expect(delivered)
        let afterIDs = again.station.orders.map(\.id)
        #expect(Set(afterIDs).count == afterIDs.count)
    }
}
