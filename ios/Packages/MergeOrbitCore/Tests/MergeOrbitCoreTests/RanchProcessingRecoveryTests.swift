import Foundation
import Testing
@testable import MergeOrbitCore

struct RanchProcessingRecoveryTests {
    @Test func pendingRanchBlocksABCCancelUntilAThirdCellIsFreed() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let juiceID = "dish-mixer-021"
        let ingredients = try ["fruit-3", "beet", "vegetable-7"].map { id in
            try #require(Cell(ingredientID: id))
        }
        let inputs = (1...3).map { BoardPosition(column: $0, row: 7) }
        let ranch = BoardPosition(column: 3, row: 7)
        let storablePosition = BoardPosition(column: 4, row: 7)
        let storableItem = Item(chain: .miner, level: 1)

        var fullBoard = Board()
        for position in BoardLayout.allPositions { fullBoard[position] = .scrap }
        for (position, ingredient) in zip(inputs, ingredients) { fullBoard[position] = ingredient }
        fullBoard[storablePosition] = .item(storableItem)
        let original = MergeGame(board: fullBoard, energy: Energy(now: now), chapter: 3)
        var game = try edited(original) { save, station in
            station["construction"] = ["stages": [
                String(ProcessingMachine.mixer.unlockBuildingID): 3,
                String(Building.caravanCamp): 3,
            ]]
            save.removeValue(forKey: "processing")
            save.removeValue(forKey: "processingMachines")
        }
        #expect(game.board == fullBoard)
        try #require(game.isRanchPending)

        try #require(game.startKitchenProcessing(juiceID, at: inputs, now: now))
        var runningBoard = fullBoard
        for position in inputs { runningBoard[position] = .empty }
        runningBoard[ranch] = .ranch
        #expect(game.board == runningBoard)
        #expect(game.board.emptyCount == 2)
        #expect(!game.isRanchPending)

        // 창고가 비어 있어도 ABC 재료 세 칸은 모두 보드로 돌아가야 한다.
        #expect(game.storage.isEmpty)
        #expect(!game.cancelProcessing(for: .mixer, now: now + 1))
        #expect(game.board == runningBoard)
        #expect(game.storage.isEmpty)
        #expect(game.kitchenProcessingOutputID() == juiceID)

        game = try reload(game)
        game.resume(now: now + 2)
        #expect(game.board == runningBoard)
        #expect(game.storage.isEmpty)
        #expect(!game.isRanchPending)
        #expect(game.kitchenProcessingPhase(now: now + 2) == .running(outputID: juiceID, remaining: 43))

        try #require(game.store(from: storablePosition) == .success)
        #expect(game.board.emptyCount == 3)
        try #require(game.cancelProcessing(for: .mixer, now: now + 3))

        var recoveredBoard = fullBoard
        recoveredBoard[ranch] = .ranch
        recoveredBoard[storablePosition] = ingredients[2]
        #expect(game.board == recoveredBoard)
        #expect(game.storage == [storableItem])
        #expect(game.kitchenProcessingOutputID() == nil)

        game = try reload(game)
        #expect(game.board == recoveredBoard)
        #expect(game.storage == [storableItem])
        #expect(!game.isRanchPending)
        #expect(game.processingPhase(now: now + 4) == .idle)
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }
}
