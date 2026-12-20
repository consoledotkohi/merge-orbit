import Foundation
import Testing
@testable import MergeOrbitCore

struct BuildableBuildingCountTests {
    enum Requirement: Int, CaseIterable {
        case generatorSpace = 12
        case finaleDelivery = 74
        case lighthouseEmber = 76
    }

    @Test
    func badgeFollowsPresentedBalanceUntilDeliveryFinishes() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let game = MergeGame(board: Board(), energy: Energy(now: now), chapter: 1)
        let gate = try #require(game.buildings.first { $0.id == Building.dockingGate })
        let cost = try #require(gate.cost)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var snapshot = try #require(JSONSerialization.jsonObject(with: encoder.encode(game)) as? [String: Any])
        var station = try #require(snapshot["station"] as? [String: Any])
        station["credits"] = cost
        snapshot["station"] = station
        let rewarded = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
        let before = try encoder.encode(rewarded)

        #expect(rewarded.canBuild(gate))
        #expect(rewarded.buildableBuildingCount(displayedCredits: cost - 1) == 0)
        #expect(rewarded.buildableBuildingCount(displayedCredits: cost) == 1)
        #expect(rewarded.buildableBuildingCount() == 1)
        #expect(try encoder.encode(rewarded) == before)
    }

    @Test(arguments: Requirement.allCases, [false, true])
    func badgeMatchesConstructionWithoutChangingSave(requirement: Requirement, satisfied: Bool) throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let position = try #require(BoardLayout.allPositions.first)
        var board = Board()
        let stages: [String: Int]
        let chapter: Int
        switch requirement {
        case .generatorSpace:
            chapter = 1
            stages = ["11": 3, "12": 2]
            for spot in BoardLayout.allPositions { board[spot] = .scrap }
            if satisfied { board[position] = .empty }
        case .finaleDelivery:
            chapter = 7
            stages = ["71": 3, "72": 4, "73": 3, "74": 3, "75": 3]
        case .lighthouseEmber:
            chapter = 7
            stages = ["71": 3, "72": 4, "73": 3, "74": 4, "75": 3, "76": 2]
            if satisfied { board[position] = .item(.lighthouseEmber) }
        }

        let source = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try JSONSerialization.jsonObject(with: encoder.encode(source))
        var snapshot = try #require(json as? [String: Any])
        var station = try #require(snapshot["station"] as? [String: Any])
        station["construction"] = ["stages": stages]
        station["credits"] = 3_000
        if requirement == .finaleDelivery { station["deliveredFinale"] = satisfied }
        snapshot["station"] = station
        let game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: snapshot))
        let building = try #require(game.buildings.first { $0.id == requirement.rawValue })
        let before = try encoder.encode(game)
        let credits = game.station.credits
        let savedBoard = game.board

        let oldBadge = game.buildings.filter {
            $0.isUnlocked && ($0.cost.map { $0 <= credits } ?? false)
        }.count
        #expect(oldBadge == (requirement == .generatorSpace ? 3 : 1))
        #expect(game.canBuild(building) == satisfied)
        let expectedBadge = oldBadge - (satisfied ? 0 : 1)
        #expect(game.buildableBuildingCount() == expectedBadge)
        #expect(game.buildableBuildingCount() == expectedBadge)
        #expect(game.buildableBuildingCount(displayedCredits: 0) == 0)
        #expect(game.buildableBuildingCount(displayedCredits: credits) == expectedBadge)
        #expect(game.station.credits == credits)
        #expect(game.board == savedBoard)
        #expect(try encoder.encode(game) == before)

        var actualBuilds = 0
        for quote in game.buildings {
            var copy = game
            let built = copy.build(quote, now: now)
            if built { actualBuilds += 1 }
            if quote == building { #expect(built == satisfied) }
        }
        #expect(actualBuilds == expectedBadge)
    }
}
