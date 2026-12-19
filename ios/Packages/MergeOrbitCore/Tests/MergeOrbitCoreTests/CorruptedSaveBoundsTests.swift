import Foundation
import Testing
@testable import MergeOrbitCore

struct CorruptedSaveBoundsTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func decode(edit: (inout [String: Any]) -> Void) throws -> MergeGame {
        let game = MergeGame(energy: Energy(now: start))
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        edit(&json)
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func corruptedChapterIsClampedToValidRange() throws {
        for (saved, expected) in [(-5, 1), (0, 1), (1, 1), (7, 7), (8, 7), (Int.max, 7)] {
            let game = try decode { $0["chapter"] = saved }
            #expect(game.chapter == expected)
        }
    }

    @Test func corruptedLevelNeverBreaksExperienceMath() throws {
        for saved in [Int.min, -1, 0, 1, 12, 1_000_000, 1_000_001, Int.max] {
            let game = try decode { json in
                var station = json["station"] as? [String: Any] ?? [:]
                station["attainedLevel"] = saved
                json["station"] = station
            }
            #expect(game.station.level >= 1)
            #expect(game.station.level <= 1_000_000)
            #expect(game.station.experiencePerLevel > 0)
        }
        #expect(try decode { _ in }.station.level == 1)
    }

    @Test func crateUpgradeKeepsUsedCountAndCooldown() {
        var crate = SpecialGenerator(kind: .crate, level: 1)
        for _ in 0..<3 { crate.use(now: start) }
        let upgraded = crate.upgraded(toLevel: 2)
        #expect(upgraded.level == 2)
        #expect(upgraded.remaining(at: start) == crate.remaining(at: start) + 2)

        var cooling = SpecialGenerator(kind: .crate, level: 1)
        for _ in 0..<8 { cooling.use(now: start) }
        #expect(cooling.skipCost(at: start) != nil)
        #expect(cooling.upgraded(toLevel: 2).cooldownUntil == cooling.cooldownUntil)
        #expect(cooling.upgraded(toLevel: 2).remaining(at: start) == 0)
    }
}
