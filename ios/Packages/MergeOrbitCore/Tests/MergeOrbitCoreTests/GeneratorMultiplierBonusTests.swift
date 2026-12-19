import Foundation
import Testing
@testable import MergeOrbitCore

struct GeneratorMultiplierBonusTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let origin = BoardPosition(column: 0, row: 0)

    private struct Roll: RandomNumberGenerator {
        let value: UInt64
        private(set) var draws = 0

        mutating func next() -> UInt64 {
            draws += 1
            return value
        }
    }

    // Double.random(in: 0..<1) samples multiples of 2^-53.
    private func firstMiss(at percent: Int) -> UInt64 {
        let threshold = Double(percent) / 100
        return UInt64((threshold * Double(1 << 53)).rounded(.up))
    }

    private func unlocked(_ original: MergeGame, selecting multiplier: EnergyMultiplier,
                          withMill: Bool = false) throws -> MergeGame {
        var save = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        try setCompletedMultiplierBuildings(in: &save)
        if withMill {
            var station = try #require(save["station"] as? [String: Any])
            var construction = try #require(station["construction"] as? [String: [String: Int]])
            construction["stages"]?[String(Building.garden)] = 3
            station["construction"] = construction
            save["station"] = station
        }
        save["multiplier"] = multiplier.rawValue
        let game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: save))
        try #require(game.availableMultipliers == [.x1, .x2, .x4, .x8])
        try #require(game.multiplier == multiplier)
        return game
    }

    @Test(arguments: EnergyMultiplier.allCases, 1...5)
    func productionUsesOneRollAtTheLevelThreshold(_ multiplier: EnergyMultiplier, _ generatorLevel: Int) throws {
        let percents = multiplier == .x1 ? [10, 15, 20, 25, 30] : [5, 10, 15, 20, 25]
        let cutoff = firstMiss(at: percents[generatorLevel - 1])
        let baseLevels: [EnergyMultiplier: Int] = [.x1: 1, .x2: 2, .x4: 3, .x8: 4]
        let baseLevel = try #require(baseLevels[multiplier])
        var board = Board()
        board[origin] = .generator(Generator(chain: .miner, level: generatorLevel))
        let initial = try unlocked(MergeGame(board: board, energy: Energy(now: now), chapter: 6),
                                   selecting: multiplier)

        for (value, level) in [(cutoff - 1, baseLevel + 1), (cutoff, baseLevel)] {
            var game = initial
            var rng = Roll(value: value)
            let target = try #require(board.nearestEmpty(to: origin))
            let output = Cell.item(Item(chain: .miner, level: level))
            #expect(game.tapGeneratorCell(at: origin, now: now, using: &rng) == .produced(output, at: target))
            #expect(game.board[target] == output)
            #expect(game.energy.current == 100 - multiplier.rawValue)
            #expect(rng.draws == 1)
        }
    }

    @Test(arguments: EnergyMultiplier.allCases, [Cell.ranch, .mill])
    func producersWithoutLevelsKeepTheirThreshold(_ multiplier: EnergyMultiplier, _ producer: Cell) throws {
        var board = Board()
        board[origin] = producer
        let initial = try unlocked(MergeGame(board: board, energy: Energy(now: now), chapter: 6),
                                   selecting: multiplier, withMill: producer == .mill)
        let cutoff = firstMiss(at: multiplier == .x1 ? 10 : 5)
        for (value, bonus) in [(cutoff - 1, 1), (cutoff, 0)] {
            var game = initial
            var rng = Roll(value: value)
            let target = try #require(game.board.nearestEmpty(to: origin))
            let stage = multiplier.baseLevel + bonus
            let line = producer == .mill ? (value.isMultiple(of: 2) ? "dough" : "noodle")
                                         : (value.isMultiple(of: 2) ? "poultry" : "meat")
            let output = try #require(Cell(ingredientID: "\(line)-\(stage)"))
            #expect(game.tapGeneratorCell(at: origin, now: now, using: &rng) == .produced(output, at: target))
            #expect(game.energy.current == 100 - multiplier.rawValue)
            #expect(rng.draws == 2)
        }
    }

    @Test func tutorialSkipsTheFirstFourBonusRolls() {
        var game = MergeGame.newGame(now: now)
        var rng = Roll(value: 0)
        let miner = BoardPosition(column: 2, row: 7)
        for _ in 0..<4 {
            guard case .produced(let item, _) = game.tapGenerator(at: miner, now: now, using: &rng) else {
                Issue.record("Expected tutorial production")
                return
            }
            #expect(item.level == 1)
        }
        #expect(rng.draws == 0)
        guard case .produced(let item, _) = game.tapGenerator(at: miner, now: now, using: &rng) else {
            Issue.record("Expected production after the tutorial")
            return
        }
        #expect(item.level == 2)
        #expect(rng.draws == 1)
        #expect(game.energy.current == 95)
    }

    @Test func fullBoardAndInsufficientEnergySkipTheRoll() throws {
        var full = Board()
        for position in BoardLayout.allPositions { full[position] = .scrap }
        let producer = Cell.generator(Generator(chain: .miner, level: 5))
        full[origin] = producer
        var game = try unlocked(MergeGame(board: full, energy: Energy(now: now), chapter: 6), selecting: .x8)
        var rng = Roll(value: 0)
        #expect(game.tapGeneratorCell(at: origin, now: now, using: &rng) == .boardFull)
        #expect(game.energy.current == 100)
        #expect(game.board == full)

        var board = Board()
        board[origin] = producer
        game = try unlocked(MergeGame(board: board, energy: Energy(current: 7, now: now), chapter: 6),
                            selecting: .x8)
        let before = game.board
        #expect(game.tapGeneratorCell(at: origin, now: now, using: &rng) == .notEnoughEnergy)
        #expect(game.energy.current == 7)
        #expect(game.board == before)
        #expect(rng.draws == 0)
    }
}
