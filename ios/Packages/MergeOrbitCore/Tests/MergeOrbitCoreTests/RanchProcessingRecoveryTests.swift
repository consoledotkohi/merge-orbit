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

    @Test func pendingRanchBlocksSmoothieCancelWithThreeEmptyCellsAndFullStorage() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let smoothieID = "dish-mixer-022"
        let ingredients = try ["fruit-3", "beet", "vegetable-7", "drink-1"].map { id in
            try #require(Cell(ingredientID: id))
        }
        let inputs = (1...4).map { BoardPosition(column: $0, row: 7) }
        let ranch = BoardPosition(column: 3, row: 7)
        let mergeSource = BoardPosition(column: 1, row: 0)
        let mergeTarget = BoardPosition(column: 0, row: 0)
        let stone = Item(chain: .miner, level: 1)

        var fullBoard = Board()
        for position in BoardLayout.allPositions { fullBoard[position] = .scrap }
        for (position, ingredient) in zip(inputs, ingredients) { fullBoard[position] = ingredient }
        fullBoard[mergeTarget] = .item(stone)
        // 합치기로 고철이 제거되지 않도록 도착 칸의 이웃도 아이템으로 채운다.
        for position in Board.neighbors(of: mergeTarget) { fullBoard[position] = .item(stone) }

        let original = MergeGame(board: fullBoard, energy: Energy(now: now), chapter: 3)
        let fullStorage = Array(repeating: stone, count: original.storageCapacity)
        let encodedStorage = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fullStorage))
        var game = try edited(original) { save, station in
            station["construction"] = ["stages": [
                String(ProcessingMachine.mixer.unlockBuildingID): 3,
                String(Building.caravanCamp): 3,
            ]]
            save["storage"] = encodedStorage
            save.removeValue(forKey: "processing")
            save.removeValue(forKey: "processingMachines")
        }
        try #require(game.board.emptyCount == 0 && game.storage.count == game.storageCapacity)
        try #require(game.isRanchPending)

        try #require(game.startKitchenProcessing(smoothieID, at: inputs, now: now))
        #expect(game.ranchPosition == ranch)
        try #require(game.board.emptyCount == 3)
        let runningBoard = game.board

        #expect(!game.cancelProcessing(for: .mixer, now: now + 1))
        #expect(game.board == runningBoard)
        #expect(game.storage == fullStorage)

        game = try reload(game)
        game.resume(now: now + 2)
        #expect(game.board == runningBoard)
        #expect(game.storage == fullStorage)
        #expect(game.kitchenProcessingPhase(now: now + 2) == .running(
            outputID: smoothieID, remaining: MergeGame.kitchenProcessingDuration - 2))

        let merged = game.drag(from: mergeSource, to: mergeTarget)
        try #require(merged == .merged(into: .item(Item(chain: .miner, level: 2)),
                                       at: mergeTarget, clearedScrap: []))
        try #require(game.board.emptyCount == 4)
        try #require(game.cancelProcessing(for: .mixer, now: now + 3))

        for ingredient in ingredients {
            #expect(BoardLayout.allPositions.filter { game.board[$0] == ingredient }.count == 1)
        }
        #expect(game.ranchPosition == ranch)
        #expect(game.storage == fullStorage)
        #expect(game.processingPhase(now: now + 3) == .idle)
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }
}
