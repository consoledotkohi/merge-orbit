import Foundation
import Testing
@testable import MergeOrbitCore

struct SporeFarmProductionTests {
    private struct Rolls: RandomNumberGenerator {
        let values: [UInt64]
        private(set) var draws = 0

        init(_ values: [UInt64]) { self.values = values }

        mutating func next() -> UInt64 {
            defer { draws += 1 }
            return draws < values.count ? values[draws] : .max
        }
    }

    @Test func drawsEachLineAtItsPublishedProbability() {
        #expect(SporeFarmProduction.mushroomPercent == 50)
        #expect(SporeFarmProduction.dumplingPercent == 50)

        let chapter = ItemChain.sporeFarm.unlockChapter
        var rng = Rolls([0, 2, 1, .max, 0])
        let expected: [ProductionLine] = [.mushroom, .mushroom, .dumpling, .dumpling, .mushroom]
        for (index, line) in expected.enumerated() {
            #expect(SporeFarmProduction.chooseLine(chapter: chapter, using: &rng) == line)
            #expect(rng.draws == index + 1)
        }
    }

    @Test func usesTheSavedChapterAtTheUnlockBoundary() throws {
        #expect(ItemChain.sporeFarm.unlockChapter == 2)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let source = BoardPosition(column: 3, row: 4)
        let farm = Cell.generator(Generator(chain: .sporeFarm))
        var board = Board()
        board[source] = farm
        var rng = Rolls([1, 0])

        for (chapter, line, draws) in [
            (1, ProductionLine.mushroom, 0),
            (2, .dumpling, 1),
            (3, .mushroom, 2),
        ] {
            let original = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
            let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(original))
            #expect(restored.board[source] == farm)
            #expect(restored.chapter == chapter)
            #expect(SporeFarmProduction.chooseLine(chapter: restored.chapter, using: &rng) == line)
            #expect(rng.draws == draws)
        }
    }

    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let source = BoardPosition(column: 3, row: 4)

    private func farmBoard(level: Int = 1) -> Board {
        var board = Board()
        board[source] = .generator(Generator(chain: .sporeFarm, level: level))
        return board
    }

    @Test func savedFarmRerollsOnEachTapAndPersistsBothLines() throws {
        let mushroom = Item(chain: .sporeFarm, level: 2)
        let dumpling = try #require(Cell(ingredientID: "dumpling-2"))
        let anchor = BoardPosition(column: 0, row: 0)
        var board = farmBoard()
        board[anchor] = .item(mushroom)
        let original = MergeGame(board: board, energy: Energy(now: now), chapter: 3)
        let save = try JSONEncoder().encode(original)
        var game = try JSONDecoder().decode(MergeGame.self, from: save)
        var rng = Rolls([0, 0, 0, 1, 0, 1, 0, 0])

        for expected in [Cell.item(mushroom), dumpling, dumpling, .item(mushroom)] {
            let target = try #require(game.board.nearestEmpty(adjacentTo: expected, toward: source)
                                      ?? game.board.nearestEmpty(to: source))
            #expect(game.tapGeneratorCell(at: source, now: now, using: &rng) == .produced(expected, at: target))
            #expect(game.board[target] == expected)
        }

        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(restored.board == game.board)
        #expect(restored.board[source] == board[source])
        #expect(restored.energy == game.energy)
        #expect(restored.energy.current == original.energy.current - 4)
        #expect(restored.discovered == [mushroom])
        #expect(restored.storage == original.storage)
        #expect(game.station == original.station)
        #expect(rng.draws == 8)
    }

    @Test func multipliersKeepStagesAndChargeOncePerSuccessfulTap() throws {
        let original = MergeGame(board: farmBoard(level: 5), energy: Energy(now: now), chapter: 6)
        let save = try JSONEncoder().encode(original)
        for (multiplier, stage, cost) in [(EnergyMultiplier.x1, 1, 1), (.x2, 2, 2), (.x4, 3, 4), (.x8, 4, 8)] {
            var json = try #require(JSONSerialization.jsonObject(with: save) as? [String: Any])
            try setCompletedMultiplierBuildings(in: &json)
            json["multiplier"] = multiplier.rawValue
            var game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
            var rng = Rolls([.max, 1, .max, 0, 0, 1, 0, 0])
            let expectedIDs = ["dumpling-\(stage)", "mushroom-\(stage)",
                               "dumpling-\(stage + 1)", "mushroom-\(stage + 1)"]
            for (index, id) in expectedIDs.enumerated() {
                let expected = try #require(Cell(ingredientID: id))
                let target = try #require(game.board.nearestEmpty(to: source))
                #expect(game.tapGeneratorCell(at: source, now: now, using: &rng) == .produced(expected, at: target))
                #expect(game.energy.current == original.energy.current - (index + 1) * cost)
                #expect(rng.draws == (index + 1) * 2)
            }
        }
    }

    @Test func lockedChapterAndLegacyTapKeepMushroomsAndOnlyUseBonusRoll() throws {
        let item = Item(chain: .sporeFarm, level: 2)
        var locked = MergeGame(board: farmBoard(), energy: Energy(now: now), chapter: 1)
        var unlocked = MergeGame(board: farmBoard(), energy: Energy(now: now), chapter: 2)
        let target = try #require(locked.board.nearestEmpty(to: source))
        var lockedRng = Rolls([0, 1])
        var legacyRng = Rolls([0, 1])
        #expect(locked.tapGeneratorCell(at: source, now: now, using: &lockedRng) == .produced(.item(item), at: target))
        #expect(unlocked.tapGenerator(at: source, now: now, using: &legacyRng) == .produced(item, at: target))
        #expect(lockedRng.draws == 1)
        #expect(legacyRng.draws == 1)
        #expect(locked.energy == unlocked.energy)
    }

    @Test func blockedTapsPreserveEnergyAndDoNotDraw() {
        var board = farmBoard()
        for position in BoardLayout.allPositions where position != source { board[position] = .scrap }
        var full = MergeGame(board: board, energy: Energy(now: now), chapter: 3)
        var tired = MergeGame(board: farmBoard(), energy: Energy(current: 0, now: now), chapter: 3)
        let fullBefore = full
        let tiredBefore = tired
        var rng = Rolls([0, 1])

        #expect(full.tapGeneratorCell(at: source, now: now, using: &rng) == .boardFull)
        #expect(tired.tapGeneratorCell(at: source, now: now, using: &rng) == .notEnoughEnergy)
        #expect(rng.draws == 0)
        for (game, before) in [(full, fullBefore), (tired, tiredBefore)] {
            #expect(game.board == before.board)
            #expect(game.energy == before.energy)
            #expect(game.discovered == before.discovered)
            #expect(game.station == before.station)
        }
    }
}
