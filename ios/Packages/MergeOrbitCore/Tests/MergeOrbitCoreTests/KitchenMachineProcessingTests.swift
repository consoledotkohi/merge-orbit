import Foundation
import Testing
@testable import MergeOrbitCore

struct KitchenMachineProcessingTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let producer = BoardPosition(column: 6, row: 8)

    private func load(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func game(_ board: Board, buildingStages: [Int: Int]) throws -> MergeGame {
        try edited(MergeGame(board: board, energy: Energy(now: now))) { _, station in
            station["construction"] = ["stages": Dictionary(uniqueKeysWithValues:
                buildingStages.map { (String($0.key), $0.value) })]
        }
    }

    private func contents(_ board: Board) -> [Cell: Int] {
        BoardLayout.allPositions.reduce(into: [:]) { $0[board[$1], default: 0] += 1 }
    }

    @Test(arguments: KitchenInputs.supportedOutputIDs)
    func recipeLifecycle(outputID: String) throws {
        let recipe = try #require(KitchenCatalog.recipe(forOutputID: outputID))
        let machine = try #require(ProcessingMachine(rawValue: recipe.machine.rawValue))
        let expectedBuilding: Int
        switch recipe.machine {
        case .mixer, .counter: expectedBuilding = 12
        case .oven: expectedBuilding = 14
        case .freezer: expectedBuilding = 22
        case .pan: expectedBuilding = 32
        }
        let inputs = try recipe.inputIDs.map { id in try #require(Cell(ingredientID: id)) }
        let output = try #require(Cell(ingredientID: outputID))
        if outputID == "mushroom-6" {
            #expect(output == .item(Item(chain: .sporeFarm, level: 6)))
        }
        let positions = Array(BoardLayout.allPositions.prefix(inputs.count))
        let sparePositions = Array(BoardLayout.allPositions.dropFirst(inputs.count).prefix(inputs.count))
        var board = Board()
        for (position, input) in zip(positions + sparePositions, inputs + inputs) { board[position] = input }

        var locked = try game(board, buildingStages: [expectedBuilding: 2])
        #expect(!locked.isKitchenProcessingUnlocked(outputID))
        let startsLocked = locked.startKitchenProcessing(outputID, at: positions, on: machine, now: now)
        #expect(!startsLocked)
        #expect(locked.board == board)

        var unlocked = try game(board, buildingStages: [expectedBuilding: 3])
        #expect(unlocked.isKitchenProcessingUnlocked(outputID))
        let initial = unlocked.board
        let wrongMachine: ProcessingMachine = machine == .mixer ? .counter : .mixer
        let startsOnWrongMachine = unlocked.startKitchenProcessing(outputID, at: positions, on: wrongMachine, now: now)
        #expect(!startsOnWrongMachine)
        let startsWithoutAllInputs = unlocked.startKitchenProcessing(outputID, at: Array(positions.dropLast()),
                                                                     on: machine, now: now)
        #expect(!startsWithoutAllInputs)
        #expect(unlocked.board == initial)

        let starts = unlocked.startKitchenProcessing(outputID, at: Array(positions.reversed()), on: machine, now: now)
        try #require(starts)
        #expect(positions.allSatisfy { unlocked.board[$0] == .empty })
        let startsWhileBusy = unlocked.startKitchenProcessing(outputID, at: sparePositions, on: machine, now: now)
        #expect(!startsWhileBusy)
        #expect(sparePositions.map { unlocked.board[$0] } == inputs)

        var cancelled = try load(unlocked)
        let cancels = cancelled.cancelProcessing(for: machine, now: now + 1)
        #expect(cancels)
        #expect(contents(cancelled.board) == contents(initial))
        #expect(cancelled.storage.isEmpty)
        #expect(try load(cancelled).kitchenProcessingOutputID(for: machine) == nil)

        var finished = try load(unlocked)
        #expect(finished.claimProcessing(for: machine, now: now + 44) == .notReady)
        #expect(finished.kitchenProcessingPhase(for: machine, now: now + 45) == .ready(outputID: outputID))
        finished = try load(finished)
        let result = finished.claimProcessing(for: machine, now: now + 45)
        guard case .claimed(let position) = result else {
            Issue.record("수령 실패: \(result)")
            return
        }
        #expect(finished.board[position] == output)
        #expect(finished.claimProcessing(for: machine, now: now + 46) == .notReady)
    }

    @Test func allMachinesKeepIndependentSlotsWhenBoardIsFull() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[producer] = .generator(Generator(chain: .miner, level: 1))

        var jobs: [(ProcessingMachine, String, [BoardPosition])] = []
        var used = 0
        for machine in ProcessingMachine.allCases {
            let outputID = try #require(KitchenInputs.supportedOutputIDs.first {
                ProcessingMachine.kitchenMachine(for: $0) == machine
            })
            let inputs = try #require(KitchenInputs.requiredCells(for: outputID))
            let positions = Array(BoardLayout.allPositions.dropFirst(used).prefix(inputs.count))
            for (position, cell) in zip(positions, inputs) { board[position] = cell }
            used += inputs.count
            jobs.append((machine, outputID, positions))
        }

        var running = try game(board, buildingStages: [12: 3, 14: 3, 22: 3, 32: 3])
        for (machine, outputID, positions) in jobs {
            let starts = running.startKitchenProcessing(outputID, at: positions, on: machine, now: now)
            try #require(starts)
        }
        for _ in 0..<used { _ = running.tapGenerator(at: producer, now: now) }
        try #require(BoardLayout.allPositions.allSatisfy { running.board[$0] != .empty })

        running = try load(running)
        let packed = running.board
        for (machine, outputID, _) in jobs {
            let cancels = running.cancelProcessing(for: machine, now: now + 1)
            #expect(!cancels)
            #expect(running.kitchenProcessingPhase(for: machine, now: now + 1)
                    == .running(outputID: outputID, remaining: 44))
        }
        #expect(running.board == packed)
        #expect(running.storage.isEmpty)

        for (machine, _, _) in jobs {
            #expect(running.claimProcessing(for: machine, now: now + 45) == .boardFull)
        }
        running = try load(running)
        for (machine, outputID, _) in jobs {
            #expect(running.kitchenProcessingPhase(for: machine, now: now + 45) == .ready(outputID: outputID))
        }
        #expect(running.board == packed)
    }
}
