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

struct SpecialGeneratorTests {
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
        var game = try funded(old, cores: 50)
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
        var game = try funded(MergeGame(board: board, energy: Energy(now: now)), cores: 50)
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
        rng = FixedRandom(value: UInt64.max / 5 * 4)
        #expect(game.openSpecial(at: origin, now: time, using: &rng) == .reward(.cores(1)))
        #expect(game.station.cores == 1)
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
