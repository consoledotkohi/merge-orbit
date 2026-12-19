import Foundation
import Testing
@testable import MergeOrbitCore

struct MillGeneratorTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let garden = Building.garden
    private let origin = BoardPosition(column: 3, row: 7)
    private let top = BoardPosition(column: 0, row: 0)
    private let next = BoardPosition(column: 1, row: 0)
    private let third = BoardPosition(column: 2, row: 0)
    private let fourth = BoardPosition(column: 3, row: 0)
    private let cargo = Cell.generator(Generator(chain: .cargoDock))

    private struct Rolls: RandomNumberGenerator {
        let values: [UInt64]
        private(set) var draws = 0

        init(values: [UInt64] = []) { self.values = values }

        mutating func next() -> UInt64 {
            defer { draws += 1 }
            return draws < values.count ? values[draws] : .max
        }
    }

    /// 3장 31~34 완공은 화물 도크를 요구하므로 보드에 미리 둔 저장을 쓴다.
    private let chapterThree = [31: 3, 32: 3, 33: 3, 34: 3]

    private func savedGame(board: Board = Board(), stages: [Int: Int], energy: Int = 100,
                           chapter: Int = 3) throws -> MergeGame {
        let original = MergeGame(board: board, energy: Energy(current: energy, now: now), chapter: chapter)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        station["construction"] = ["stages": Dictionary(uniqueKeysWithValues: stages.map { (String($0.key), $0.value) })]
        station["credits"] = 100_000
        json["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func boardWithCargo() -> Board {
        var board = Board()
        board[origin] = cargo
        return board
    }

    private func millPositions(_ game: MergeGame) -> [BoardPosition] {
        BoardLayout.allPositions.filter { game.board[$0] == .mill }
    }

    // MARK: 지급

    @Test func gardenCompletionPlacesOneMillAndNoOtherCell() throws {
        var game = try savedGame(board: boardWithCargo(), stages: chapterThree.merging([garden: 0]) { $1 })
        #expect(!game.isMillPending)
        for _ in 0..<2 {
            let building = try #require(game.buildings.first { $0.id == garden })
            let outcome62 = game.build(building, now: now)
            try #require(outcome62)
            #expect(game.millPosition == nil)
            #expect(!game.isMillPending)
        }
        var expected = game.board
        let spot = try #require(expected.nearestEmpty(to: origin))
        expected[spot] = .mill

        let building = try #require(game.buildings.first { $0.id == garden })
        let cost = try #require(building.cost)
        let credits = game.station.credits
        let energy = game.energy
        let outcome74 = game.build(building, now: now)
        try #require(outcome74)
        #expect(game.station.credits == credits - cost)
        #expect(game.energy == energy)
        #expect(game.board == expected)
        #expect(millPositions(game) == [spot])
        #expect(!game.isMillPending)
        #expect(!game.isRanchPending)
        #expect(game.pendingGeneratorChains.isEmpty)
        let outcome82 = game.build(building, now: now)
        #expect(!outcome82)
        #expect(game.station.credits == credits - cost)
        #expect(try reload(game).board == expected)
    }

    @Test func earlierCompletedGardenGrantsOnlyTheMissingMillOnce() throws {
        var game = try savedGame(board: boardWithCargo(), stages: chapterThree.merging([garden: 3]) { $1 }, chapter: 5)
        let spot = try #require(boardWithCargo().nearestEmpty(to: origin))
        var expected = boardWithCargo()
        expected[spot] = .mill
        for _ in 0..<2 {
            #expect(game.board == expected)
            #expect(game.station.credits == 100_000)
            #expect(!game.isMillPending)
            game = try reload(game)
            game.resume(now: now)
        }
        #expect(millPositions(game) == [spot])
    }

    @Test func existingMillIsNeverDuplicatedAfterItMoves() throws {
        var board = boardWithCargo()
        board[origin] = .mill
        board[BoardPosition(column: 3, row: 6)] = cargo
        var game = try savedGame(board: board, stages: chapterThree.merging([garden: 3]) { $1 })
        #expect(game.board == board)
        try #require(game.drag(from: origin, to: top) == .moved)
        for _ in 0..<2 {
            game = try reload(game)
            game.resume(now: now)
            #expect(millPositions(game) == [top])
            #expect(!game.isMillPending)
        }
        game.sortBoard()
        #expect(game.board[top] == .mill)
        #expect(game.store(from: top) == .notStorable)
        let outcome118 = game.sell(at: top, expected: .mill)
        #expect(!outcome118)
        #expect(millPositions(game) == [top])
    }

    @Test func millAndRanchAreIndependentCells() throws {
        var board = boardWithCargo()
        board[top] = .ranch
        let game = try savedGame(board: board, stages: chapterThree.merging([21: 3, garden: 3]) { $1 })
        #expect(game.board[top] == .ranch)
        #expect(game.ranchPosition == top)
        let spot = try #require(game.millPosition)
        #expect(spot != top)
        #expect(millPositions(game) == [spot])
    }

    @Test func fullSavePlacesProducersInExistingPriorityThenMill() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        let positions = [top, next, third, fourth]
        let item = Item(chain: .miner, level: 1)
        for position in positions { board[position] = .item(item) }
        var game = try savedGame(board: board, stages: [21: 3, 23: 3, 31: 3, garden: 3], chapter: 4)
        game = try reload(game)
        #expect(game.board == board)
        #expect(game.isMillPending)
        #expect(game.pendingGeneratorChains == [.sporeFarm, .cargoDock])

        let grants: [Cell] = [
            .generator(Generator(chain: .sporeFarm)), .generator(Generator(chain: .cargoDock)), .ranch, .mill,
        ]
        for (index, position) in positions.enumerated() {
            try #require(game.store(from: position) == .success)
            board[position] = grants[index]
            #expect(game.board == board)
            game = try reload(game)
            #expect(game.board == board)
            #expect(game.station.credits == 100_000)
            #expect(game.isRanchPending == (index < 2))
            #expect(game.isMillPending == (index < 3))
        }
        #expect(millPositions(game) == [fourth])
    }

    @Test func fullBoardKeepsMillPendingAcrossReloadAndPlacesAfterMerge() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        let item = Cell.item(Item(chain: .miner, level: 1))
        board[top] = item
        board[next] = item
        // 31·34를 미완공으로 두면 화물 도크 대기 없이 정원만 착공할 수 있다.
        var game = try savedGame(board: board, stages: [32: 3, 33: 3, garden: 2])
        let site = try #require(game.buildings.first { $0.id == garden })
        let outcome170 = game.build(site, now: now)
        try #require(outcome170)
        #expect(game.isMillPending)
        #expect(game.board == board)
        game = try reload(game)
        #expect(game.isMillPending)
        guard case .merged(_, _, let cleared) = game.drag(from: top, to: next) else {
            Issue.record("합치기로 배치 공간을 만들어야 함")
            return
        }
        let spot = try #require(game.millPosition)
        #expect(([top] + cleared).contains(spot))
        #expect(millPositions(game).count == 1)
        #expect(!game.isMillPending)
        #expect(try reload(game).board == game.board)
    }

    @Test func gardenNotCompletedNeverGrantsMill() throws {
        for stage in 0...2 {
            let game = try savedGame(board: boardWithCargo(), stages: chapterThree.merging([garden: stage]) { $1 })
            #expect(!game.isMillPending)
            #expect(game.millPosition == nil)
            #expect(game.board == boardWithCargo())
        }
    }

    // MARK: 저장 형식

    @Test func millCellRoundTripsAndOldSavesStillDecode() throws {
        let encoded = try JSONEncoder().encode(Cell.mill)
        #expect(try JSONDecoder().decode(Cell.self, from: encoded) == .mill)
        #expect(try JSONDecoder().decode(Cell.self, from: Data(#"{"mill":{}}"#.utf8)) == .mill)
        #expect(try JSONDecoder().decode(Cell.self, from: Data(#"{"ranch":{}}"#.utf8)) == .ranch)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Cell.self, from: Data(#"{"mill":{},"ranch":{}}"#.utf8))
        }
        var board = Board()
        board[top] = .mill
        board[next] = .ranch
        #expect(try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board)) == board)
    }

    @Test func millIsMovableAndSwapsLikeRanch() {
        #expect(Cell.mill.isMovable)
        var board = Board()
        board[top] = .mill
        board[next] = .ranch
        var game = MergeGame(board: board, energy: Energy(now: now))
        #expect(game.drag(from: top, to: next) == .swapped)
        #expect(game.board[top] == .ranch && game.board[next] == .mill)
        #expect(MergeGame.salePrice(for: .mill) == nil)
        #expect(Cell.mill.doubleTouchResult == nil)
        #expect(MergeGame.merge(.mill, .mill) == nil)
    }

    // MARK: 생산 (실제 탭 경계)

    private func producingGame(energy: Int = 100) throws -> MergeGame {
        var board = Board()
        board[origin] = .mill
        board[BoardPosition(column: 3, row: 6)] = cargo
        return try savedGame(board: board, stages: chapterThree.merging([garden: 3, 24: 2]) { $1 }, energy: energy)
    }

    @Test func tapRollsEachLineAndKeepsMultiplierBonusAndEnergy() throws {
        var game = try producingGame()
        var rng = Rolls(values: [.max, 0, .max, 1, 0, 0, .max, 1])
        let expected = ["dough-1", "noodle-1", "dough-3", "noodle-2"]
        for (index, id) in expected.enumerated() {
            if index == 2 { game.cycleMultiplier() }
            let cell = try #require(Cell(ingredientID: id))
            guard case .produced(let output, let target) = game.tapGeneratorCell(at: origin, now: now, using: &rng) else {
                Issue.record("제분소 생산에 실패함")
                return
            }
            #expect(output == cell)
            #expect(game.board[target] == cell)
        }
        #expect(rng.draws == 8)
        #expect(game.energy.current == 94)
        #expect(game.board[origin] == .mill)
        #expect(game.discovered.isEmpty)
    }

    @Test func legacyGeneratorTapIgnoresMillWithoutSpendingAnything() throws {
        var game = try producingGame()
        let board = game.board
        let energy = game.energy
        var rng = Rolls()
        #expect(game.tapGenerator(at: origin, now: now, using: &rng) == .notAGenerator)
        #expect(game.board == board)
        #expect(game.energy == energy)
        #expect(rng.draws == 0)
    }

    @Test func insufficientEnergyLeavesMillAndRandomnessUntouched() throws {
        var game = try producingGame(energy: 0)
        game.cycleMultiplier()
        let board = game.board
        let energy = game.energy
        var rng = Rolls()
        #expect(game.tapGeneratorCell(at: origin, now: now + Energy.regenInterval, using: &rng) == .notEnoughEnergy)
        #expect(game.board == board)
        #expect(game.energy == energy)
        #expect(rng.draws == 0)
    }

    @Test func fullBoardLeavesEnergyAndRandomnessUntouched() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[top] = .mill
        board[origin] = cargo
        var game = try savedGame(board: board, stages: chapterThree.merging([garden: 3]) { $1 })
        let energy = game.energy
        var rng = Rolls()
        #expect(game.tapGeneratorCell(at: top, now: now, using: &rng) == .boardFull)
        #expect(game.board == board)
        #expect(game.energy == energy)
        #expect(rng.draws == 0)
    }

    @Test func lockedMillCellIsNotAGeneratorAndSpendsNothing() throws {
        var board = Board()
        board[origin] = .mill
        var game = try savedGame(board: board, stages: [:])
        let energy = game.energy
        var rng = Rolls()
        #expect(game.tapGeneratorCell(at: origin, now: now, using: &rng) == .notAGenerator)
        #expect(game.board == board)
        #expect(game.energy == energy)
        #expect(rng.draws == 0)
    }

    @Test func tappingNonMillCellsKeepsRanchBehavior() throws {
        var board = Board()
        board[origin] = .ranch
        var game = try savedGame(board: board, stages: [21: 3, 24: 2])
        var rng = Rolls(values: [.max, 0])
        guard case .produced(let output, _) = game.tapGeneratorCell(at: origin, now: now, using: &rng) else {
            Issue.record("목장 생산에 실패함")
            return
        }
        #expect(output == Cell(ingredientID: "poultry-1"))
        #expect(rng.draws == 2)
    }
}
