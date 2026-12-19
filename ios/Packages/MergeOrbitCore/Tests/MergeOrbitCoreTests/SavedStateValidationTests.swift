import Foundation
import Testing
@testable import MergeOrbitCore

struct SavedStateValidationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func decode<T: Decodable>(_ type: T.Type, _ json: [String: Any]) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test(arguments: [0, 62, 64])
    func rejectsIncorrectBoardCellCount(_ count: Int) {
        let cells = Array(repeating: ["empty": [String: String]()], count: count)
        #expect(throws: DecodingError.self) {
            try decode(Board.self, ["cells": cells])
        }
    }

    @Test func rejectsInvalidSpecialGeneratorNumbers() {
        for (kind, level, used) in [
            ("capsule", 0, 0), ("capsule", Int.max, 0),
            ("crate", 1, -1), ("crate", 1, 8), ("crate", 3, Int.min),
            ("capsule", 2, 11), ("capsule", 3, Int.max), ("starlightLens", 1, 1)
        ] {
            #expect(throws: DecodingError.self) {
                try decode(SpecialGenerator.self, ["kind": kind, "level": level, "used": used])
            }
        }
        #expect(throws: DecodingError.self) {
            try decode(SpecialGenerator.self, ["kind": "crate", "level": 1, "used": 0, "cooldownUntil": 1e100])
        }
    }

    @Test func legacySpecialsPreserveUsageAndOptionalCooldown() throws {
        let crate = try decode(SpecialGenerator.self, ["kind": "crate", "level": 2, "used": 9])
        #expect(crate.remaining(at: now) == 1)
        let capsule = try decode(SpecialGenerator.self, [
            "kind": "capsule", "level": 3, "used": 15,
            "cooldownUntil": now.timeIntervalSinceReferenceDate + 600
        ])
        #expect(capsule.remaining(at: now) == 0)
        #expect(capsule.remaining(at: now.addingTimeInterval(600)) == 1)
        #expect(capsule.skipCost(at: now.addingTimeInterval(-1e100)) == 15)

        var board = Board.chapterOneStart()
        board[BoardLayout.allPositions[0]] = .special(crate)
        board[BoardLayout.allPositions[1]] = .special(capsule)
        let restored = try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board))
        #expect(restored == board)
    }

    @Test func rejectsInvalidSeasonData() {
        let valid: [String: Any] = [
            "season": 1, "startedAt": now.timeIntervalSinceReferenceDate, "points": 350, "claimed": [1]
        ]
        let invalidFields: [(String, Any)] = [
            ("season", Int.max), ("startedAt", 1e100), ("points", -1),
            ("points", Int.max), ("claimed", [0]), ("claimed", [2]), ("claimed", [1, 1])
        ]
        for (field, value) in invalidFields {
            var json = valid
            json[field] = value
            #expect(throws: DecodingError.self) {
                try decode(SeasonPass.self, json)
            }
        }
    }

    @Test func largeAwardsKeepSeasonAndAffinityInRange() throws {
        var pass = try decode(SeasonPass.self, [
            "season": 1, "startedAt": now.timeIntervalSinceReferenceDate, "points": 350, "claimed": [1]
        ])
        #expect(pass.earn(Int.max, at: now) == SeasonInfo.maxPoints - 350)
        #expect(pass.earn(Int.max, at: now) == 0)
        #expect(pass.isClaimed(1))

        #expect(throws: DecodingError.self) {
            try decode(Affinity.self, ["points": ["porong": Int.min]])
        }
        var affinity = try decode(Affinity.self, ["points": ["porong": 99]])
        #expect(affinity.points(.porong) == 99)
        affinity.add(.porong, amount: Int.max)
        affinity.add(.porong)
        #expect(affinity.points(.porong) == Int.max)
        #expect(affinity.hearts(.porong) == Affinity.maxHearts)
        #expect(try JSONDecoder().decode(Affinity.self, from: JSONEncoder().encode(affinity)) == affinity)
    }

    @Test func gameDecodePropagatesNestedCorruptionAndAcceptsMissingLegacyFields() throws {
        let game = MergeGame.newGame(now: now)
        let original = try JSONEncoder().encode(game)
        var json = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        station.removeValue(forKey: "guestAffinity")
        json["station"] = station
        json.removeValue(forKey: "pendingSpecials")
        json.removeValue(forKey: "seasonPassState")
        let restored = try decode(MergeGame.self, json)
        #expect(restored.board == game.board)
        #expect(restored.pendingSpecials.isEmpty)
        #expect(restored.seasonPass.points == 0)
        #expect(restored.station.affinity == Affinity())

        json["pendingSpecials"] = [["kind": "capsule", "level": Int.max, "used": 0]]
        #expect(throws: DecodingError.self) {
            try decode(MergeGame.self, json)
        }

        json.removeValue(forKey: "pendingSpecials")
        json["board"] = ["cells": []]
        #expect(throws: DecodingError.self) {
            try decode(MergeGame.self, json)
        }
    }
}
