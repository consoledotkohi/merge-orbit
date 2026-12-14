import Foundation
import Testing
@testable import MergeOrbitCore

struct GoldMigrationTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    private func snapshot(_ game: MergeGame) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
    }

    private func restore(_ snapshot: [String: Any]) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
    }

    @Test func legacyBalanceMigratesOnceAcrossTwoRoundTrips() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .item(Item(chain: .miner, level: 1)) }
        var original = try funded(MergeGame(board: board, energy: Energy(now: now)),
                                  credits: 10_000, dark: 23)
        for id in [11, 13] {
            for _ in 0..<(id == 11 ? 1 : 2) {
                let quote = try #require(original.buildings.first { $0.id == id })
                let built = original.build(quote, now: now)
                try #require(built)
            }
        }
        let crate = SpecialGenerator(kind: .crate, level: 1)
        #expect(original.pendingSpecials == [crate])
        var legacy = try snapshot(original)
        let pending = [crate, SpecialGenerator(kind: .capsule, level: 3)]
        legacy["pendingSpecials"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pending))
        var station = try #require(legacy["station"] as? [String: Any])
        station.removeValue(forKey: "goldBalanceMigrated")
        station["cores"] = 17
        legacy["station"] = station

        let migrated = try restore(legacy)
        #expect(migrated.station.credits == original.station.credits + 204)
        #expect(migrated.station.darkMatter == 23)
        #expect(migrated.station.orders == original.station.orders)
        #expect(migrated.buildings == original.buildings)
        #expect(migrated.chapter == original.chapter)
        #expect(migrated.board == original.board)
        #expect(migrated.energy == original.energy)
        #expect(migrated.pendingSpecials == pending)

        var restored = migrated
        for _ in 0..<2 {
            let saved = try snapshot(restored)
            let savedStation = try #require(saved["station"] as? [String: Any])
            #expect(savedStation["goldBalanceMigrated"] as? Bool == true)
            #expect(savedStation["cores"] == nil)
            restored = try restore(saved)
            #expect(restored.station == migrated.station)
            #expect(restored.pendingSpecials == pending)
        }
    }

    @Test func freshSaveStartsMigratedWithZeroGold() throws {
        let fresh = MergeGame.newGame(now: now)
        let saved = try snapshot(fresh)
        let station = try #require(saved["station"] as? [String: Any])
        #expect(station["goldBalanceMigrated"] as? Bool == true)
        #expect(station["cores"] == nil)
        #expect(try restore(saved).station.credits == 0)
    }

    @Test(arguments: [1, Int.max])
    func overflowSaturatesWithoutBreakingLaterRewards(cores: Int) throws {
        var board = Board.chapterOneStart()
        board[BoardPosition(column: 0, row: 0)] = .item(Item(chain: .miner, level: 2))
        let fresh = MergeGame(board: board, energy: Energy(now: now))
        var legacy = try snapshot(fresh)
        var station = try #require(legacy["station"] as? [String: Any])
        station.removeValue(forKey: "goldBalanceMigrated")
        station["credits"] = Int.max - 2
        station["cores"] = cores
        legacy["station"] = station
        var restored = try restore(legacy)
        #expect(restored.station.credits == .max)

        let order = try #require(restored.station.orders.first { $0.isReady(on: restored.board) })
        var rng = FixedRandom(value: .max)
        let delivery = restored.deliver(orderID: order.id, now: now, using: &rng)
        #expect(delivery?.credits == order.reward(at: now).credits)
        #expect(restored.station.credits == .max)
    }
}
