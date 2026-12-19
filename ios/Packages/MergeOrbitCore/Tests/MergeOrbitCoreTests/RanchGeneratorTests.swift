import Foundation
import Testing
@testable import MergeOrbitCore

struct RanchGeneratorTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let pier = Building.icePier
    private let origin = BoardPosition(column: 3, row: 7)
    private let top = BoardPosition(column: 0, row: 0)
    private let next = BoardPosition(column: 1, row: 0)

    private struct Rolls: RandomNumberGenerator {
        let values: [UInt64]
        private(set) var draws = 0

        init(values: [UInt64] = []) { self.values = values }

        mutating func next() -> UInt64 {
            defer { draws += 1 }
            return draws < values.count ? values[draws] : .max
        }
    }

    private func savedGame(board: Board = Board(), stages: [Int: Int] = [:], energy: Int = 100,
                           chapter: Int = 2) throws -> MergeGame {
        let original = MergeGame(board: board, energy: Energy(current: energy, now: now), chapter: chapter)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        let savedStages = Dictionary(uniqueKeysWithValues: stages.map { (String($0.key), $0.value) })
        station["construction"] = ["stages": savedStages]
        station["credits"] = 4_000
        json["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    @Test func icePierCompletionPlacesOneFreeRanch() throws {
        var game = try savedGame()
        for _ in 0..<2 {
            let building = try #require(game.buildings.first { $0.id == pier })
            let outcome44 = game.build(building, now: now)
            #expect(outcome44)
            #expect(game.ranchPosition == nil)
            #expect(!game.isRanchPending)
        }
        let building = try #require(game.buildings.first { $0.id == pier })
        let cost = try #require(building.cost)
        let credits = game.station.credits
        let outcome51 = game.build(building, now: now)
        #expect(outcome51)
        #expect(game.station.credits == credits - cost)
        #expect(game.energy.current == 100)
        #expect(game.ranchPosition == origin)
        let outcome55 = game.build(building, now: now)
        #expect(!outcome55)
        #expect(game.station.credits == credits - cost)
        #expect(game.board.emptyCount == BoardLayout.allPositions.count - 1)
        #expect(game.board.generatorChains.isEmpty)
    }

    @Test func earlierCompletedPierRestoresRanchAndKeepsItsNewPosition() throws {
        var board = Board()
        let item = Cell.item(Item(chain: .miner, level: 1))
        board[top] = item
        var game = try savedGame(board: board, stages: [pier: 3], chapter: 5)
        #expect(game.ranchPosition == origin)
        #expect(game.station.credits == 4_000)
        #expect(game.drag(from: origin, to: top) == .swapped)
        #expect(game.board[origin] == item)
        #expect(game.drag(from: top, to: next) == .moved)
        game.sortBoard()
        #expect(game.board[next] == .ranch)
        #expect(game.store(from: next) == .notStorable)
        game = try reload(game)
        #expect(game.ranchPosition == next)
        #expect(game.board.emptyCount == BoardLayout.allPositions.count - 2)
    }

    @Test(arguments: [(23, 2, ItemChain.sporeFarm), (31, 3, .cargoDock)])
    func earlyGeneratorAppearsOnlyOnCompletion(_ sample: (Int, Int, ItemChain)) throws {
        let (id, chapter, chain) = sample
        #expect(chain.unlockChapter == chapter)
        var game = try savedGame(chapter: chapter)
        let initialBoard = game.board
        for _ in 0..<2 {
            let building = try #require(game.buildings.first { $0.id == id })
            let outcome87 = game.build(building, now: now)
            try #require(outcome87)
            #expect(game.board == initialBoard)
            #expect(game.pendingGeneratorChains.isEmpty)
        }
        let final = try #require(game.buildings.first { $0.id == id })
        let cost = try #require(final.cost)
        let credits = game.station.credits
        let outcome94 = game.build(final, now: now)
        try #require(outcome94)
        #expect(game.station.credits == credits - cost)
        let outcome96 = game.build(final, now: now)
        #expect(!outcome96)
        #expect(game.station.credits == credits - cost)

        var expected = initialBoard
        expected[origin] = .generator(Generator(chain: chain))
        #expect(game.board == expected)
        #expect(game.pendingGeneratorChains.isEmpty)
        #expect(try reload(game).board == expected)
    }

    @Test func oldBuildingsKeepPanWithoutGrantingProducers() throws {
        var game = try savedGame(stages: [32: 2, 33: 3, 42: 3], chapter: 3)
        let initialBoard = game.board
        #expect(!game.isProcessingUnlocked(.mushroomSaute))
        #expect(!game.isRanchPending)
        #expect(game.pendingGeneratorChains.isEmpty)
        #expect(initialBoard == Board())
        let panSite = try #require(game.buildings.first { $0.id == 32 })
        let outcome114 = game.build(panSite, now: now)
        try #require(outcome114)
        #expect(game.isProcessingUnlocked(.mushroomSaute))
        #expect(game.board == initialBoard)
        let restored = try reload(game)
        #expect(restored.isProcessingUnlocked(.mushroomSaute))
        #expect(restored.board == initialBoard)
    }

    @Test func earlierSaveGrantsOnlyMissingProducers() throws {
        let existingSpore = Cell.generator(Generator(chain: .sporeFarm, level: 2))
        var board = Board()
        board[top] = existingSpore
        let stages = [21: 3, 23: 3, 31: 3]
        var game = try savedGame(board: board, stages: stages, chapter: 4)

        board[origin] = .generator(Generator(chain: .cargoDock))
        let ranch = try #require(board.nearestEmpty(to: origin))
        board[ranch] = .ranch
        for _ in 0..<2 {
            #expect(game.board == board)
            #expect(game.station.credits == 4_000)
            #expect(game.pendingGeneratorChains.isEmpty)
            #expect(!game.isRanchPending)
            game = try reload(game)
        }
        #expect(game.board == board)
    }

    @Test func fullLegacySavePlacesEachPendingProducerOnceAsCellsFreeUp() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        let positions = [top, next, BoardPosition(column: 2, row: 0)]
        let item = Item(chain: .miner, level: 1)
        for position in positions { board[position] = .item(item) }
        var game = try savedGame(board: board, stages: [21: 3, 23: 3, 31: 3], chapter: 4)
        game = try reload(game)
        #expect(game.board == board)
        #expect(game.isRanchPending)
        #expect(game.pendingGeneratorChains == [.sporeFarm, .cargoDock])

        let grants: [Cell] = [
            .generator(Generator(chain: .sporeFarm)), .generator(Generator(chain: .cargoDock)), .ranch,
        ]
        let remaining: [[ItemChain]] = [[.cargoDock], [], []]
        for (index, position) in positions.enumerated() {
            try #require(game.store(from: position) == .success)
            board[position] = grants[index]
            #expect(game.board == board)
            game = try reload(game)
            #expect(game.board == board)
            #expect(game.storage == Array(repeating: item, count: index + 1))
            #expect(game.station.credits == 4_000)
            #expect(game.pendingGeneratorChains == remaining[index])
            #expect(game.isRanchPending == (index < 2))
        }
    }

    @Test func completedCargoDockSaveKeepsMovedGeneratorsAcrossTwoReloads() throws {
        let sporeStart = BoardPosition(column: 3, row: 6)
        let cargoStart = BoardPosition(column: 4, row: 7)
        let cargoTarget = BoardPosition(column: 2, row: 0)
        let spore = Cell.generator(Generator(chain: .sporeFarm, level: 2))
        let cargo = Cell.generator(Generator(chain: .cargoDock, level: 3))
        var board = Board()
        board[origin] = .ranch
        board[sporeStart] = spore
        board[cargoStart] = cargo

        // 조기 해금 이전 저장의 완공 단계를 고정한다.
        let stages = [
            11: 3, 12: 3, 13: 2, 14: 3, 15: 2, 16: 2,
            21: 3, 22: 3, 23: 3, 24: 2, 25: 3, 26: 2,
            31: 3, 32: 3, 33: 3, 34: 3, 35: 3, 36: 2,
            41: 3, 42: 3,
        ]
        var game = try savedGame(board: board, stages: stages, chapter: 4)
        try #require(game.drag(from: origin, to: top) == .moved)
        try #require(game.drag(from: sporeStart, to: next) == .moved)
        try #require(game.drag(from: cargoStart, to: cargoTarget) == .moved)

        for _ in 0..<2 {
            game = try reload(game)
            game.resume(now: now)
            #expect(game.chapter == 4)
            #expect(game.buildings.contains { $0.id == 42 && $0.isComplete })
            #expect(BoardLayout.allPositions.filter { game.board[$0] == .ranch } == [top])
            #expect(!game.isRanchPending)
            for (chain, target, savedCell) in [(ItemChain.sporeFarm, next, spore), (.cargoDock, cargoTarget, cargo)] {
                let positions = BoardLayout.allPositions.filter {
                    guard case .generator(let generator) = game.board[$0] else { return false }
                    return generator.chain == chain
                }
                #expect(positions == [target])
                #expect(game.board[target] == savedCell)
            }
        }
    }

    @Test func fullBoardRetainsGrantAcrossReloadAndPlacesAfterMerge() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        let item = Cell.item(Item(chain: .miner, level: 1))
        board[top] = item
        board[next] = item
        var game = try savedGame(board: board, stages: [pier: 2])
        let building = try #require(game.buildings.first { $0.id == pier })
        let outcome220 = game.build(building, now: now)
        #expect(outcome220)
        #expect(game.isRanchPending)
        #expect(game.board == board)
        game = try reload(game)
        #expect(game.isRanchPending)
        #expect(game.board == board)
        let upgraded = Cell.item(Item(chain: .miner, level: 2))
        guard case .merged(let output, let target, let cleared) = game.drag(from: top, to: next) else {
            Issue.record("합치기로 배치 공간을 만들어야 함")
            return
        }
        #expect(output == upgraded)
        #expect(target == next)
        let ranch = try #require(game.ranchPosition)
        #expect(([top] + cleared).contains(ranch))
        #expect(game.board[next] == upgraded)
        #expect(!game.isRanchPending)
        #expect(try reload(game).board == game.board)
    }

    @Test func fullLegacySavePlacesRanchInOnlyFreedCell() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[top] = .item(Item(chain: .miner, level: 1))
        var game = try savedGame(board: board, stages: [pier: 3])
        #expect(game.isRanchPending)
        #expect(game.board == board)
        #expect(game.store(from: top) == .success)
        #expect(game.ranchPosition == top)
        #expect(game.board.isStuck)
        #expect(game.storage == [Item(chain: .miner, level: 1)])
        board[top] = .ranch
        #expect(game.board == board)
        var rng = Rolls()
        let energy = game.energy
        #expect(game.tapGeneratorCell(at: top, now: now, using: &rng) == .boardFull)
        #expect(game.board == board)
        #expect(game.energy == energy)
        #expect(rng.draws == 0)
    }

    @Test func productionRollsEachLineAndKeepsMultiplierAndBonus() throws {
        let poultry = try #require(Cell(ingredientID: "poultry-1"))
        var board = Board()
        board[top] = poultry
        var game = try savedGame(board: board, stages: [pier: 3, Building.boilerRoom: 2])
        var rng = Rolls(values: [.max, 0, .max, 0, .max, 1, 0, 1])
        #expect(game.tapGenerator(at: origin, now: now, using: &rng) == .notAGenerator)
        #expect(rng.draws == 0)
        for (index, id) in ["poultry-1", "poultry-1", "meat-1", "meat-3"].enumerated() {
            if index == 3 { game.cycleMultiplier() }
            let expected = try #require(Cell(ingredientID: id))
            guard case .produced(let output, let target) = game.tapGeneratorCell(at: origin, now: now, using: &rng) else {
                Issue.record("목장 생산에 실패함")
                return
            }
            #expect(output == expected)
            #expect(game.board[target] == expected)
            if index == 0 { #expect(Board.neighbors(of: top).contains(target)) }
        }
        #expect(rng.draws == 8)
        #expect(game.energy.current == 95)
        #expect(game.board[origin] == .ranch)
        #expect(game.discovered.isEmpty)
    }

    @Test func insufficientEnergyLeavesRanchAndRandomnessUntouched() throws {
        var game = try savedGame(stages: [pier: 3, Building.boilerRoom: 2], energy: 0)
        game.cycleMultiplier()
        let board = game.board
        let energy = game.energy
        var rng = Rolls()
        #expect(game.tapGeneratorCell(at: origin, now: now + Energy.regenInterval, using: &rng) == .notEnoughEnergy)
        #expect(game.board == board)
        #expect(game.energy == energy)
        #expect(rng.draws == 0)
    }
}
