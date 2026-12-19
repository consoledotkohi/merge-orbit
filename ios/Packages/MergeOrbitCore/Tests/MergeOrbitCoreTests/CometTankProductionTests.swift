import Foundation
import Testing
@testable import MergeOrbitCore

struct CometTankProductionTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let source = BoardPosition(column: 3, row: 4)
    private let anchor = BoardPosition(column: 0, row: 0)

    private struct Rolls: RandomNumberGenerator {
        let values: [UInt64]
        private(set) var draws = 0

        init(_ values: [UInt64]) { self.values = values }

        mutating func next() -> UInt64 {
            defer { draws += 1 }
            return draws < values.count ? values[draws] : .max
        }
    }

    private func tankBoard(level: Int = 1) -> Board {
        var board = Board()
        board[source] = .generator(Generator(chain: .cometTank, level: level))
        return board
    }

    @Test func rerollsAllFourBucketsOnTheSameTank() throws {
        #expect(CometTankProduction.drinkPercent == 75)
        #expect(CometTankProduction.iceCreamPercent == 25)
        let ice = try #require(Cell(ingredientID: "icecream-1"))
        let drink = Item(chain: .cometTank, level: 1)
        var board = tankBoard()
        board[anchor] = ice
        var game = MergeGame(board: board, energy: Energy(now: now), chapter: 2)
        let station = game.station
        var rng = Rolls([.max, 3, .max, 3, .max, 0, .max, 1, .max, 2])
        for expected in [ice, ice, .item(drink), .item(drink), .item(drink)] {
            let result = game.tapGeneratorCell(at: source, now: now, using: &rng)
            guard case .produced(let cell, let target) = result else {
                Issue.record("탱크 생산 실패")
                return
            }
            #expect(cell == expected)
            #expect(game.board[target] == cell)
            if rng.draws == 2 { #expect(Board.neighbors(of: anchor).contains(target)) }
        }
        #expect(rng.draws == 10)
        #expect(game.energy.current == 95)
        #expect(game.board[source] == board[source])
        #expect(game.discovered == [drink])
        #expect(game.station == station)
    }

    @Test func chapterOneAndLegacyTapRetainItemAndSingleBonusRoll() throws {
        let ice = try #require(Cell(ingredientID: "icecream-2"))
        for chapter in [1, 2, 7] {
            var legacy = MergeGame(board: tankBoard(), energy: Energy(now: now), chapter: chapter)
            var cellGame = legacy
            var legacyRng = Rolls([0, 3])
            let old = legacy.tapGenerator(at: source, now: now, using: &legacyRng)
            guard case .produced(let item, let target) = old else {
                Issue.record("기존 탱크 생산 실패")
                return
            }
            #expect(item == Item(chain: .cometTank, level: 2))
            #expect(legacyRng.draws == 1)
            var cellRng = Rolls([0, 3])
            let expected = chapter == 1 ? Cell.item(item) : ice
            #expect(cellGame.tapGeneratorCell(at: source, now: now, using: &cellRng) == .produced(expected, at: target))
            #expect(cellRng.draws == (chapter == 1 ? 1 : 2))
            #expect(cellGame.energy == legacy.energy)
        }
    }

    @Test func firstTapAfterCompletingTheChapterTwoTankProject() throws {
        let tankProject = 22
        let initial = MergeGame(board: Board(), energy: Energy(now: now), chapter: 2)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(initial)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        station["construction"] = ["stages": [String(tankProject): 2]]
        station["credits"] = 4_000
        json["station"] = station
        var game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
        var rng = Rolls([.max, 3])
        #expect(game.tapGeneratorCell(at: source, now: now, using: &rng) == .notAGenerator)
        #expect(rng.draws == 0)

        let project = try #require(game.buildings.first { $0.id == tankProject })
        let outcome90 = game.build(project, now: now)
        try #require(outcome90)
        let tank = try #require(BoardLayout.allPositions.first {
            game.board[$0] == .generator(Generator(chain: .cometTank))
        })
        let target = try #require(game.board.nearestEmpty(to: tank))
        let ice = try #require(Cell(ingredientID: "icecream-1"))
        #expect(game.tapGeneratorCell(at: tank, now: now, using: &rng) == .produced(ice, at: target))
        #expect(rng.draws == 2)
    }

    @Test func multipliersAndGeneratorBonusKeepTheirExistingStagesAndCosts() throws {
        let original = MergeGame(board: tankBoard(level: 5), energy: Energy(now: now), chapter: 6)
        let encoded = try JSONEncoder().encode(original)
        for (multiplier, stage) in [(EnergyMultiplier.x1, 1), (.x2, 2), (.x4, 3), (.x8, 4)] {
            for (bonusRoll, extraStage) in [(UInt64.max, 0), (0, 1)] {
                var json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
                try setCompletedMultiplierBuildings(in: &json)
                json["multiplier"] = multiplier.rawValue
                var game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
                // 세 번째·네 번째 확률 구간으로 동일 단계의 음료와 아이스크림을 대조한다.
                var rng = Rolls([bonusRoll, 2, bonusRoll, 3])
                let expectedStage = stage + extraStage
                for id in ["drink-\(expectedStage)", "icecream-\(expectedStage)"] {
                    let expected = try #require(Cell(ingredientID: id))
                    let target = try #require(game.board.nearestEmpty(to: source))
                    #expect(game.tapGeneratorCell(at: source, now: now, using: &rng) == .produced(expected, at: target))
                }
                #expect(rng.draws == 4)
                #expect(game.energy.current == 100 - 2 * multiplier.energyCost)
            }
        }
    }

    @Test func blockedProductionLeavesBoardAndRandomnessUntouched() {
        var board = tankBoard()
        for position in BoardLayout.allPositions where position != source { board[position] = .scrap }
        var full = MergeGame(board: board, energy: Energy(now: now), chapter: 2)
        var tired = MergeGame(board: tankBoard(), energy: Energy(current: 0, now: now), chapter: 2)
        let fullBefore = full
        let tiredBefore = tired
        var rng = Rolls([0, 3])
        let later = now + Energy.regenInterval
        #expect(full.tapGeneratorCell(at: source, now: later, using: &rng) == .boardFull)
        #expect(tired.tapGeneratorCell(at: source, now: now, using: &rng) == .notEnoughEnergy)
        for (game, before) in [(full, fullBefore), (tired, tiredBefore)] {
            #expect(game.board == before.board)
            #expect(game.energy == before.energy)
            #expect(game.discovered == before.discovered)
            #expect(game.station == before.station)
        }
        #expect(rng.draws == 0)
    }

    @Test func preexistingSaveUsesNewMixAndPersistsBothCellRepresentations() throws {
        var board = tankBoard()
        let drink = Item(chain: .cometTank, level: 2)
        board[anchor] = .item(drink)
        let original = MergeGame(board: board, energy: Energy(now: now), chapter: 4)
        let oldData = try JSONEncoder().encode(original)
        var game = try JSONDecoder().decode(MergeGame.self, from: oldData)
        let ice = try #require(Cell(ingredientID: "icecream-2"))
        var rng = Rolls([0, 3, 0, 2])
        for expected in [ice, .item(drink)] {
            let target = try #require(game.board.nearestEmpty(adjacentTo: expected, toward: source)
                                      ?? game.board.nearestEmpty(to: source))
            #expect(game.tapGeneratorCell(at: source, now: now, using: &rng) == .produced(expected, at: target))
        }
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(restored.board == game.board)
        #expect(restored.energy == game.energy)
        #expect(restored.discovered == [drink])
        #expect(restored.storage == original.storage)
        #expect(restored.station.orders == game.station.orders)
        #expect(rng.draws == 4)
    }
}
