import Foundation
import Testing
@testable import MergeOrbitCore

private let now = Date(timeIntervalSince1970: 1_780_000_000)
private let origin = BoardPosition(column: 0, row: 0)
private let neighbor = BoardPosition(column: 1, row: 0)

private func gameWith(_ kind: SpecialGenerator.Kind, level: Int = 1) -> MergeGame {
    var board = Board()
    board[origin] = .special(SpecialGenerator(kind: kind, level: level))
    board[neighbor] = .generator(Generator(chain: .hydrofarm))
    return MergeGame(board: board, energy: Energy(current: 0, now: now))
}

private func reload(_ game: MergeGame) throws -> MergeGame {
    try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
}

private func unfinishedLensWorkshop(on board: Board = Board()) throws -> MergeGame {
    var game = try funded(MergeGame(board: board, energy: Energy(now: now)),
                          credits: 12_000, dark: 77, chapter: 7)
    for _ in 0..<3 {
        let quote = try #require(game.buildings.first { $0.id == Building.lensWorkshop })
        let built = game.build(quote, now: now)
        try #require(built)
        #expect(game.pendingSpecials.isEmpty)
    }
    return try reload(game)
}

struct SpecialGeneratorTests {
    @Test func starlightLensIsGrantedOnceOnCompletionAndStaysOffTheUnintegratedBoard() throws {
        var game = try unfinishedLensWorkshop()
        let workshop = try #require(game.buildings.first { $0.id == Building.lensWorkshop })
        #expect(workshop.stage == 3)
        #expect(game.pendingSpecials.isEmpty)
        let balance = game.station.credits
        let built = game.build(workshop, now: now)
        try #require(built)
        #expect(game.buildings.first { $0.id == Building.lensWorkshop }?.isComplete == true)
        #expect(game.station.credits == balance - (workshop.cost ?? 0))
        let expected = SpecialGenerator(kind: .starlightLens, level: 1)
        let retried = game.build(workshop, now: now)
        #expect(!retried)
        let noPlacement = game.placePendingSpecials()
        #expect(noPlacement.isEmpty)
        #expect(game.board == Board())
        #expect(game.pendingSpecials == [expected])

        game = try reload(game)
        #expect(game.pendingSpecials == [expected])
        let placed = game.placePendingSpecials(allowStarlightLens: true)
        let position = try #require(placed.first)
        #expect(placed.count == 1)
        #expect(game.board[position] == .special(expected))
        #expect(game.pendingSpecials.isEmpty)
        game = try reload(game)
        #expect(game.board[position] == .special(expected))
        let again = game.placePendingSpecials(allowStarlightLens: true)
        #expect(again.isEmpty)
        #expect(game.pendingSpecials.isEmpty)

        let before = game
        let opened = game.openSpecial(at: position, now: now)
        let tapped = game.tapGenerator(at: position, now: now)
        let skipped = game.skipCooldown(at: position, now: now, maxCost: 15)
        #expect(opened == .notSpecial)
        #expect(tapped == .notAGenerator)
        #expect(!skipped)
        #expect(MergeGame.merge(.special(expected), .special(expected)) == nil)
        #expect(MergeGame.merge(.special(expected), .special(SpecialGenerator(kind: .capsule, level: 1))) == nil)
        #expect(game.board == before.board)
        #expect(game.energy == before.energy)
        #expect(game.station == before.station)
        #expect(game.discovered == before.discovered)
    }

    @Test func starlightLensWaitsOnFullBoardWithoutBlockingOtherRewards() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .item(Item(chain: .miner, level: 1)) }
        var game = try unfinishedLensWorkshop(on: board)
        let workshop = try #require(game.buildings.first { $0.id == Building.lensWorkshop })
        let built = game.build(workshop, now: now)
        try #require(built)
        let lens = SpecialGenerator(kind: .starlightLens, level: 1)
        #expect(game.board == board)
        let fullAttempt = game.placePendingSpecials(allowStarlightLens: true)
        #expect(fullAttempt.isEmpty)
        game = try reload(game)
        #expect(game.pendingSpecials == [lens])

        // Isolate the reward queue from order delivery, which frees cells.
        game = try funded(game, credits: game.station.credits, dark: game.station.darkMatter,
                          chapter: 7, finaleDelivered: true, lightingEmber: true)
        // 이미 대기 중인 렌즈 뒤에 챕터 완료 캡슐이 생겨도 기존 지급을 막지 않는다.
        for site in game.buildings where !site.isComplete {
            for _ in site.stage..<site.maxStage {
                let quote = try #require(game.buildings.first { $0.id == site.id })
                let built = game.build(quote, now: now)
                try #require(built)
            }
        }
        let capsule = SpecialGenerator(kind: .capsule, level: 3)
        #expect(game.pendingSpecials == [lens, capsule])
        let stored = game.store(from: origin)
        #expect(stored == .success)
        let normal = game.placePendingSpecials()
        #expect(normal == [origin])
        #expect(game.board[origin] == .special(capsule))
        #expect(game.pendingSpecials == [lens])
        let freed = game.store(from: neighbor)
        #expect(freed == .success)
        let inert = game.placePendingSpecials()
        #expect(inert.isEmpty)
        #expect(game.board[neighbor] == .empty)
        let placed = game.placePendingSpecials(allowStarlightLens: true)
        #expect(placed == [neighbor])
        #expect(game.board[neighbor] == .special(lens))
        #expect(game.pendingSpecials.isEmpty)
    }

    @Test func olderCompletedWorkshopGetsOneLensWithoutReplayingConstruction() throws {
        var game = try unfinishedLensWorkshop()
        let workshop = try #require(game.buildings.first { $0.id == Building.lensWorkshop })
        let built = game.build(workshop, now: now)
        try #require(built)
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        old.removeValue(forKey: "pendingSpecials")
        let legacy = try JSONSerialization.data(withJSONObject: old)
        let resumed = try JSONDecoder().decode(MergeGame.self, from: legacy)
        #expect(resumed.pendingSpecials.map(\.kind) == [.starlightLens])
        #expect(resumed.station == game.station)
        #expect(resumed.board == game.board)
        #expect(resumed.buildings == game.buildings)
        #expect(resumed.chapter == 7)
        let resaved = try reload(resumed)
        #expect(resaved.pendingSpecials.map(\.kind) == [.starlightLens])
    }

    @Test(arguments: [1, 2, 3])
    func crateDropsAndRechargesAfterReload(level: Int) throws {
        var game = gameWith(.crate, level: level)
        let count = [8, 10, 12][level - 1]
        for i in 0..<count {
            guard case .produced(let item, let position) = game.openSpecial(at: origin, now: now) else {
                Issue.record("보급 상자 생산 실패")
                return
            }
            #expect(item.chain == .hydrofarm)
            #expect((level + 1...level + 3).contains(item.level))
            #expect(game.board[position] == .item(item))
            #expect(game.discovered.contains(item))
            if i == 3 { game = try reload(game) }
        }
        #expect(game.energy.current == 0)
        game = try reload(game)
        guard case .special(let crate) = game.board[origin] else {
            Issue.record("상자 누락")
            return
        }
        #expect(crate.skipCost(at: now) == 10)
        #expect(crate.skipCost(at: now + 1199) == 5)
        #expect(crate.remaining(at: now + 1200) == count)
        #expect(crate.skipCost(at: now + 1200) == nil)
        #expect(game.openSpecial(at: origin, now: now + 1199) == .cooldown)
        #expect(game.skipCooldown(at: origin, now: now, maxCost: 10) == false)
        game = try funded(game, dark: 11)
        #expect(game.skipCooldown(at: origin, now: now, maxCost: 9) == false)
        #expect(game.station.darkMatter == 11)
        #expect(game.skipCooldown(at: origin, now: now + 120, maxCost: 10) == true)
        #expect(game.skipCooldown(at: origin, now: now + 120, maxCost: 10) == false)
        #expect(game.station.darkMatter == 2)
        #expect(game.board[origin] == .special(SpecialGenerator(kind: .crate, level: level)))
    }

    @Test func legacyWarehouseGetsExactlyOneCrate() throws {
        let old = MergeGame.newGame(now: now)
        var game = try funded(old, credits: 600)
        for _ in 0..<2 {
            let warehouse = try #require(game.buildings.first { $0.id == 13 })
            #expect(game.build(warehouse, now: now) == true)
        }
        // 과거 저장에는 창고 완성 이력만 있고 보드와 대기열에는 상자가 없다.
        var save = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        save["board"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old.board))
        save.removeValue(forKey: "pendingSpecials")
        game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: save))
        #expect(game.board == old.board)
        #expect(game.pendingSpecials == [SpecialGenerator(kind: .crate, level: 1)])
        let placed = game.placePendingSpecials()
        let position = try #require(placed.first)
        for _ in 0..<8 { _ = game.openSpecial(at: position, now: now) }
        let restored = try reload(game)
        #expect(restored.pendingSpecials.isEmpty)
        #expect(restored.board == game.board)
        guard case .special(let crate) = restored.board[position] else {
            Issue.record("상자 복원 실패")
            return
        }
        #expect(crate.remaining(at: now) == 0)
    }

    @Test func fullBoardKeepsWarehouseRewardUntilSpaceOpens() throws {
        var board = Board()
        for pos in BoardLayout.allPositions { board[pos] = .item(Item(chain: .miner, level: 1)) }
        var game = try funded(MergeGame(board: board, energy: Energy(now: now)), credits: 600)
        for _ in 0..<2 {
            let warehouse = try #require(game.buildings.first { $0.id == 13 })
            #expect(game.build(warehouse, now: now) == true)
        }
        let crate = SpecialGenerator(kind: .crate, level: 1)
        #expect(game.pendingSpecials == [crate])
        game = try reload(game)
        #expect(game.store(from: origin) == .success)
        #expect(game.placePendingSpecials() == [origin])
        #expect(game.openSpecial(at: origin, now: now) == .boardFull)
        #expect(game.board[origin] == .special(crate))
        #expect(game.store(from: origin) == .notStorable)
        #expect(game.pendingSpecials.isEmpty)
        #expect(game.store(from: neighbor) == .success)
        _ = game.openSpecial(at: origin, now: now)
        let resumed = try reload(game)
        #expect(resumed.board == game.board)
        #expect(resumed.pendingSpecials.isEmpty)
    }

    @Test(arguments: [1, 2, 3])
    func capsulesHaveFiniteUsesAndCooldown(level: Int) throws {
        var game = gameWith(.capsule, level: level)
        let count = [6, 10, 16][level - 1]
        var rng = FixedRandom(value: .max)
        var time = now
        for i in 0..<count {
            if i > 0 && i.isMultiple(of: 3) {
                game = try reload(game)
                #expect(game.openSpecial(at: origin, now: time + 599) == .cooldown)
                time += 600
            }
            let amount = i == count - 1 && level == 3 ? 3 : 1
            let reward = game.openSpecial(at: origin, now: time, using: &rng)
            #expect(reward == .reward(.darkMatter(amount)))
        }
        #expect(game.board[origin] == .empty)
        #expect(game.station.darkMatter == count + (level == 3 ? 2 : 0))
        #expect(game.openSpecial(at: origin, now: time) == .notSpecial)
    }

    @Test func actualRewardReflectsRegenerationAndBalances() {
        var game = gameWith(.capsule)
        var rng = FixedRandom(value: UInt64.max / 5 * 3)
        let time = now + 98 * Energy.regenInterval
        let result = game.openSpecial(at: origin, now: time, using: &rng)
        // 자연 회복 98에 캡슐 +5를 더하면 100을 넘어 그대로 쌓인다
        #expect(result == .reward(.energy(5)))
        #expect(game.energy.current == 103)
        // 999 근처에서는 남은 만큼만 주고, 999면 크레딧으로 바꾼다
        var nearCapacity = MergeGame(board: game.board, energy: Energy(current: 997, now: time))
        var capacityRng = FixedRandom(value: UInt64.max / 5 * 3)
        #expect(nearCapacity.openSpecial(at: origin, now: time, using: &capacityRng) == .reward(.energy(2)))
        #expect(nearCapacity.energy.current == Energy.capacity)
        #expect(nearCapacity.openSpecial(at: origin, now: time, using: &capacityRng) == .reward(.credits(10)))
        #expect(nearCapacity.station.credits == 10)
        #expect(nearCapacity.energy.current == Energy.capacity)
    }

    @Test(arguments: [1, 2, 3])
    func formerCoreCapsuleBranchGrantsGold(level: Int) {
        var game = gameWith(.capsule, level: level)
        var rng = FixedRandom(value: UInt64.max / 5 * 4)
        #expect(game.openSpecial(at: origin, now: now, using: &rng) == .reward(.credits(12 * level)))
        #expect(game.station.credits == 12 * level)
        #expect(game.station.darkMatter == 0)
        #expect(game.energy.current == 0)
    }

    @Test func mergeRetainsCooldownAndSortingKeepsPosition() {
        var board = Board()
        board[origin] = .special(SpecialGenerator(kind: .capsule, level: 1))
        board[neighbor] = board[origin]
        var game = MergeGame(board: board, energy: Energy(now: now))
        for _ in 0..<3 { _ = game.openSpecial(at: origin, now: now) }
        _ = game.drag(from: origin, to: neighbor)
        #expect(game.board[origin] == .empty)
        guard case .special(let medium) = game.board[neighbor] else {
            Issue.record("합치기 실패")
            return
        }
        #expect(medium.level == 2)
        #expect(medium.remaining(at: now) == 0)
        #expect(medium.remaining(at: now + 600) == 3)
        game.sortBoard()
        #expect(game.board[neighbor] == .special(medium))
        #expect(game.drag(from: neighbor, to: origin) == .moved)
        let large = Cell.special(SpecialGenerator(kind: .capsule, level: 3))
        #expect(MergeGame.merge(large, large) == nil)
        #expect(MergeGame.merge(large, .special(medium)) == nil)
    }
}
