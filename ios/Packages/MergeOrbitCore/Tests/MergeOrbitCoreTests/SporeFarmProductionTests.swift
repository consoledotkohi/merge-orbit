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
        let unlockChapter = ItemChain.sporeFarm.unlockChapter
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let source = BoardPosition(column: 3, row: 4)
        let farm = Cell.generator(Generator(chain: .sporeFarm))
        var board = Board()
        board[source] = farm
        var rng = Rolls([1, 0])

        for (chapter, line, draws) in [
            (unlockChapter - 1, ProductionLine.mushroom, 0),
            (unlockChapter, .dumpling, 1),
            (unlockChapter + 1, .mushroom, 2),
        ] {
            let original = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
            let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(original))
            #expect(restored.board[source] == farm)
            #expect(restored.chapter == chapter)
            #expect(SporeFarmProduction.chooseLine(chapter: restored.chapter, using: &rng) == line)
            #expect(rng.draws == draws)
        }
    }
}
