import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)

private func stockedBoard() -> Board {
    var board = Board()
    let catalog = (2...4).flatMap { level in
        [ItemChain.miner, .hydrofarm].map { Item(chain: $0, level: level) }
    }
    for (index, position) in BoardLayout.allPositions.prefix(40).enumerated() {
        board[position] = .item(catalog[index % catalog.count])
    }
    return board
}

private func withPoints(_ points: Int, claimed: [Int] = []) throws -> MergeGame {
    try edited(MergeGame(board: stockedBoard(), energy: Energy(current: 50, now: start))) { json, _ in
        json["seasonPassState"] = ["season": 1, "startedAt": start.timeIntervalSinceReferenceDate,
                                   "points": points, "claimed": claimed]
    }
}

private func claim(_ game: inout MergeGame, _ tier: Int, at now: Date = start) -> SeasonClaimResult {
    game.claimSeasonReward(tier: tier, now: now)
}

struct SeasonPassTests {
    @Test func freeTrackMatchesPlan() {
        let track = SeasonInfo.schedule[0].freeTrack
        #expect(track.count == 30)
        let matter = track.reduce(0) { sum, reward in
            if case .darkMatter(let amount) = reward { return sum + amount }
            return sum
        }
        #expect(matter == 150)
        #expect(track.last == .cosmetic(id: "decor-picnic"))
        #expect(track.filter { if case .cosmetic = $0 { true } else { false } }.count == 1)
        // 네 가지가 고르게 섞인다: 다섯 단계마다 크레딧, 에너지가 있다
        for window in stride(from: 0, to: 25, by: 5) {
            let slice = track[window..<window + 5]
            #expect(slice.contains { if case .credits = $0 { true } else { false } })
            #expect(slice.contains { if case .energy = $0 { true } else { false } } || window == 25)
        }
        #expect(track.contains { if case .capsule = $0 { true } else { false } })
        #expect(CosmeticCatalog.item("decor-picnic")?.isSeasonReward == true)
        #expect(SeasonInfo.schedule.map(\.title) == ["별빛 소풍", "프로스티아 겨울 축제", "버던 꽃포자 축제"])
    }

    @Test func tiersEvery350Points() throws {
        #expect(try withPoints(349).seasonPass.tier == 0)
        #expect(try withPoints(350).seasonPass.tier == 1)
        #expect(try withPoints(3_600).seasonPass.tier == 10)
        #expect(try withPoints(3_600).seasonPass.progress! == (100, 350))
        #expect(try withPoints(10_500).seasonPass.tier == 30)
        #expect(try withPoints(10_500).seasonPass.progress == nil)
    }

    @Test func deliveryEarnsItemValueSum() throws {
        var game = MergeGame(board: stockedBoard(), energy: Energy(current: 50, now: start))
        let order = try #require(game.station.orders.first { $0.isReady(on: game.board) })
        let expected = order.items.reduce(0) { $0 + (1 << ($1.level - 1)) }
        var rng = SystemRandomNumberGenerator()
        _ = try #require(game.deliver(orderID: order.id, now: start.addingTimeInterval(60), using: &rng))
        #expect(game.seasonPass.points == expected)
        #expect(game.seasonPass.startedAt == start)
    }

    @Test func noPointsAfterSeasonEnds() throws {
        var game = try withPoints(100)
        let order = try #require(game.station.orders.first { $0.isReady(on: game.board) })
        var rng = SystemRandomNumberGenerator()
        let late = start.addingTimeInterval(SeasonInfo.length + 1)
        _ = try #require(game.deliver(orderID: order.id, now: late, using: &rng))
        #expect(game.seasonPass.points == 100)
        #expect(game.seasonPass.remaining(at: late) == 0)
    }

    @Test func pointsCapAtThirtyTiers() {
        var pass = SeasonPass(startedAt: start)
        #expect(pass.earn(20_000, at: start) == SeasonInfo.maxPoints)
        #expect(pass.tier == 30)
    }

    @Test func claimPaysEachRewardOnce() throws {
        var game = try withPoints(10_500)
        let credits = game.station.credits
        #expect(claim(&game, 1) == .claimed(.credits(200)))
        #expect(game.station.credits == credits + 200)
        #expect(claim(&game, 1) == .alreadyClaimed)
        #expect(game.station.credits == credits + 200)

        let energy = game.energy.current
        #expect(claim(&game, 2) == .claimed(.energy(30)))
        #expect(game.energy.current == energy + 30)

        let matter = game.station.darkMatter
        #expect(claim(&game, 5) == .claimed(.darkMatter(15)))
        #expect(game.station.darkMatter == matter + 15)

        #expect(claim(&game, 3) == .claimed(.capsule(level: 1)))
        let capsules = BoardLayout.allPositions.filter {
            if case .special(let source) = game.board[$0] { return source.kind == .capsule && source.level == 1 }
            return false
        }
        #expect(capsules.count + game.pendingSpecials.count >= 1)

        #expect(!game.station.wardrobe.owns("decor-picnic"))
        #expect(claim(&game, 30) == .claimed(.cosmetic(id: "decor-picnic")))
        #expect(game.station.wardrobe.owns("decor-picnic"))
        #expect(game.seasonPass.claimableTiers.count == 30 - 5)
    }

    @Test func cannotClaimUnreachedTier() throws {
        var game = try withPoints(700)
        #expect(game.seasonPass.claimableTiers == [1, 2])
        #expect(claim(&game, 3) == .notReached)
        #expect(claim(&game, 0) == .notReached)
        #expect(claim(&game, 31) == .notReached)
        var empty = try withPoints(0)
        #expect(claim(&empty, 1) == .notReached)
        #expect(empty.seasonPass.claimableTiers.isEmpty)
    }

    @Test func claimsSurviveSaveAndLegacySaveStartsAtFirstLoad() throws {
        var game = try withPoints(1_000)
        _ = claim(&game, 1)
        let loaded = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(loaded.seasonPass.isClaimed(1))
        #expect(loaded.seasonPass.points == 1_000)

        var legacy = try edited(game) { json, _ in json.removeValue(forKey: "seasonPassState") }
        let firstLaunch = start.addingTimeInterval(3_600 * 24 * 10)
        legacy.resume(now: firstLaunch)
        #expect(legacy.seasonPass.startedAt == firstLaunch)
        #expect(legacy.seasonPass.points == 0)
        #expect(legacy.seasonPass.endsAt == firstLaunch.addingTimeInterval(28 * 24 * 3600))
        // 다시 불러와도 시작일은 처음 값을 유지한다
        legacy.resume(now: firstLaunch.addingTimeInterval(500))
        #expect(legacy.seasonPass.startedAt == firstLaunch)
    }

    @Test func seasonMigrationOnlyRequestsSaveOnce() throws {
        let firstLaunch = start.addingTimeInterval(600)
        var fresh = MergeGame.newGame(now: start)
        #expect(fresh.startSeasonIfNeeded(now: firstLaunch) == false)
        var legacy = try edited(fresh) { json, _ in json.removeValue(forKey: "seasonPassState") }
        let needsSave = legacy.startSeasonIfNeeded(now: firstLaunch)
        try #require(needsSave)
        let persisted = try JSONEncoder().encode(legacy)
        for elapsed in [60.0, 120.0] {
            let now = firstLaunch.addingTimeInterval(elapsed)
            var loaded = try JSONDecoder().decode(MergeGame.self, from: persisted)
            #expect(loaded.startSeasonIfNeeded(now: now) == false)
            loaded.resume(now: now)
            #expect(loaded.seasonPass.startedAt == firstLaunch)
        }
    }
}
