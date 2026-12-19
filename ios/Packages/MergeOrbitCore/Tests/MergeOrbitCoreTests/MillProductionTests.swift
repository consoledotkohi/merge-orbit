import Foundation
import Testing
@testable import MergeOrbitCore

struct MillProductionTests {
    private struct Rolls: RandomNumberGenerator {
        let values: [UInt64]
        private(set) var draws = 0

        init(_ values: [UInt64]) { self.values = values }

        mutating func next() -> UInt64 {
            defer { draws += 1 }
            return draws < values.count ? values[draws] : .max
        }
    }

    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let garden = Building.garden

    /// 3장 건물 31~34를 완공하고 빛버섯 정원을 `gardenStage` 단계로 둔 저장을 만든다.
    private func savedGame(chapter: Int = 3, gardenStage: Int) throws -> MergeGame {
        let initial = MergeGame(board: Board(), energy: Energy(now: now), chapter: chapter)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(initial)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        var stages = [31: 3, 32: 3, 33: 3, 34: 3]
        if gardenStage > 0 { stages[garden] = gardenStage }
        station["construction"] = ["stages": Dictionary(uniqueKeysWithValues: stages.map { (String($0.key), $0.value) })]
        station["credits"] = 100_000
        json["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func roundTrip(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    @Test func publishesEvenIndependentProbabilities() {
        #expect(MillProduction.doughPercent == 50)
        #expect(MillProduction.noodlePercent == 50)
        #expect(MillProduction.unlockBuildingID == 35)
    }

    @Test func drawsEachLineFromOneRollWithFixedValues() {
        var rng = Rolls([0, 2, 1, .max, 0, 3])
        let expected: [ProductionLine] = [.dough, .dough, .noodle, .noodle, .dough, .noodle]
        for (index, line) in expected.enumerated() {
            #expect(MillProduction.chooseLine(isUnlocked: true, using: &rng) == line)
            #expect(rng.draws == index + 1)
        }
    }

    @Test func consumesNoRandomnessBeforeUnlock() throws {
        var rng = Rolls([1, 0])
        #expect(MillProduction.chooseLine(isUnlocked: false, using: &rng) == nil)
        for stage in 0...2 {
            let locked = try savedGame(gardenStage: stage)
            #expect(!MillProduction.isUnlocked(locked))
            #expect(MillProduction.chooseLine(for: locked, using: &rng) == nil)
        }
        #expect(rng.draws == 0)
    }

    @Test func unlocksExactlyWhenTheGardenIsCompleted() throws {
        var game = try savedGame(gardenStage: 2)
        #expect(!MillProduction.isUnlocked(game))
        let site = try #require(game.buildings.first { $0.id == garden })
        #expect(site.finishes)
        let outcome69 = game.build(site, now: now)
        try #require(outcome69)
        #expect(game.buildings.first { $0.id == garden }?.isComplete == true)
        #expect(MillProduction.isUnlocked(game))

        var rng = Rolls([1, 0])
        #expect(MillProduction.chooseLine(for: game, using: &rng) == .noodle)
        #expect(MillProduction.chooseLine(for: game, using: &rng) == .dough)
        #expect(rng.draws == 2)
    }

    @Test func existingSavesKeepTheSameResultAfterRestoreAndAcrossChapters() throws {
        for chapter in 3...7 {
            let original = try savedGame(chapter: chapter, gardenStage: 3)
            let restored = try roundTrip(original)
            #expect(MillProduction.isUnlocked(original))
            #expect(MillProduction.isUnlocked(restored))
            var first = Rolls([1, 0, 1])
            var second = Rolls([1, 0, 1])
            for _ in 0..<3 {
                #expect(MillProduction.chooseLine(for: original, using: &first)
                        == MillProduction.chooseLine(for: restored, using: &second))
            }
            #expect(first.draws == 3 && second.draws == 3)
        }
    }

    @Test func otherChapterThreeBuildingsDoNotUnlockTheMill() throws {
        let initial = MergeGame(board: Board(), energy: Energy(now: now), chapter: 3)
        #expect(!MillProduction.isUnlocked(initial))
        #expect(!MillProduction.isUnlocked(try roundTrip(initial)))
        var rng = Rolls([0])
        #expect(MillProduction.chooseLine(for: initial, using: &rng) == nil)
        #expect(rng.draws == 0)
    }

    @Test func seededGeneratorGivesRepeatableSequencesAndBothLines() {
        struct Seeded: RandomNumberGenerator {
            var state: UInt64
            mutating func next() -> UInt64 {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                return state >> 33
            }
        }
        func sequence() -> [ProductionLine?] {
            var rng = Seeded(state: 42)
            return (0..<64).map { _ in MillProduction.chooseLine(isUnlocked: true, using: &rng) }
        }
        let lines = sequence()
        #expect(lines == sequence())
        #expect(lines.contains(.dough) && lines.contains(.noodle))
        #expect(lines.allSatisfy { $0 == .dough || $0 == .noodle })
    }
}
