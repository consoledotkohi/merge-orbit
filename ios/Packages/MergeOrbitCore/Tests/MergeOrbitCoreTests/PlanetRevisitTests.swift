import Foundation
import Testing
@testable import MergeOrbitCore

struct PlanetRevisitTests {
    @Test func onlyCompletedEarlierPlanetsOpenAfterLightningRail() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var game = try funded(MergeGame.newGame(now: now), credits: 1_234, cores: 10_000, dark: 44)
        while game.chapter < 5 {
            let building = try #require(game.buildings.first { !$0.isComplete })
            let built = game.build(building, now: now)
            try #require(built)
        }
        for id in [51, Building.lightningRail] {
            let stages = id == 51 ? 3 : 2
            for _ in 0..<stages {
                let building = try #require(game.buildings.first { $0.id == id })
                let built = game.build(building, now: now)
                try #require(built)
            }
        }
        #expect(!game.canRevisitPlanets)
        #expect(game.revisitBuildings(in: 1) == nil)
        let rail = try #require(game.buildings.first { $0.id == Building.lightningRail })
        let built = game.build(rail, now: now)
        try #require(built)

        let saved = try JSONEncoder().encode(game)
        let resumed = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(resumed.canRevisitPlanets)
        for (chapter, stages) in [15, 16, 17, 18].enumerated() {
            let planet = chapter + 1
            let buildings = try #require(resumed.revisitBuildings(in: planet))
            #expect(buildings.map(\.id) == (1...6).map { planet * 10 + $0 })
            #expect(buildings.allSatisfy { $0.isComplete && $0.cost == nil })
            #expect(buildings.reduce(0) { $0 + $1.stage } == stages)
        }
        for wrong in [Int.min, -1, 0, 5, 6, 7, 8, Int.max] {
            #expect(resumed.revisitBuildings(in: wrong) == nil)
        }
        #expect(resumed.chapter == 5)
        #expect(resumed.station == game.station)
        #expect(resumed.board == game.board)
        #expect(resumed.pendingSpecials == game.pendingSpecials)

        // 챕터 번호만 앞서 있는 저장도 완료 이력이 없는 행성은 열지 않는다.
        var incomplete = try funded(MergeGame.newGame(now: now), cores: 1_000, chapter: 5)
        for id in [51, Building.lightningRail] {
            for _ in 0..<3 {
                let building = try #require(incomplete.buildings.first { $0.id == id })
                let built = incomplete.build(building, now: now)
                try #require(built)
            }
        }
        #expect(incomplete.canRevisitPlanets)
        #expect(incomplete.revisitBuildings(in: 1) == nil)
    }
}
