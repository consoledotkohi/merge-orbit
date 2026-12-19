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
                String(Building.icePier): 3,
            ]]
            save.removeValue(forKey: "processing")
            save.removeValue(forKey: "processingMachines")
        }
        #expect(game.board == fullBoard)
        try #require(game.isRanchPending)

        let outcome33 = game.startKitchenProcessing(juiceID, at: inputs, now: now)
        try #require(outcome33)
        var runningBoard = fullBoard
        for position in inputs { runningBoard[position] = .empty }
        runningBoard[ranch] = .ranch
        #expect(game.board == runningBoard)
        #expect(game.board.emptyCount == 2)
        #expect(!game.isRanchPending)

        // 창고가 비어 있어도 ABC 재료 세 칸은 모두 보드로 돌아가야 한다.
        #expect(game.storage.isEmpty)
        let outcome43 = game.cancelProcessing(for: .mixer, now: now + 1)
        #expect(!outcome43)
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
        let outcome57 = game.cancelProcessing(for: .mixer, now: now + 3)
        try #require(outcome57)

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
                String(Building.icePier): 3,
            ]]
            save["storage"] = encodedStorage
            save.removeValue(forKey: "processing")
            save.removeValue(forKey: "processingMachines")
        }
        try #require(game.board.emptyCount == 0 && game.storage.count == game.storageCapacity)
        try #require(game.isRanchPending)

        let outcome107 = game.startKitchenProcessing(smoothieID, at: inputs, now: now)
        try #require(outcome107)
        #expect(game.ranchPosition == ranch)
        try #require(game.board.emptyCount == 3)
        let runningBoard = game.board

        let outcome112 = game.cancelProcessing(for: .mixer, now: now + 1)
        #expect(!outcome112)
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
        let outcome127 = game.cancelProcessing(for: .mixer, now: now + 3)
        try #require(outcome127)

        for ingredient in ingredients {
            #expect(BoardLayout.allPositions.filter { game.board[$0] == ingredient }.count == 1)
        }
        #expect(game.ranchPosition == ranch)
        #expect(game.storage == fullStorage)
        #expect(game.processingPhase(now: now + 3) == .idle)
    }

    @Test func fullBoardNormalProcessingFillsSporeAndCargoBeforeRanchWaits() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let inputs = [BoardPosition(column: 1, row: 7), BoardPosition(column: 2, row: 7)]
        var game = try missingCompletionGame(
            ingredients: [.item(Item(chain: .hydrofarm, level: 2)), .item(Item(chain: .hydrofarm, level: 3))],
            inputs: inputs, now: now)
        let outcome143 = game.startProcessing(inputs[0], inputs[1], now: now)
        try #require(outcome143)

        // 두 칸이 비면 포자 농장과 화물 도크가 먼저 채우고 목장은 계속 기다린다.
        #expect(game.board.emptyCount == 0)
        #expect(game.board.generatorChains == [.sporeFarm, .cargoDock])
        #expect(game.ranchPosition == nil)
        #expect(game.isRanchPending)

        try settleFullBoardClaim(
            game, now: now, output: .processed(.sproutSmoothie), storesNeeded: 2,
            isReady: { $0.processingPhase(now: $1) == .ready(.sproutSmoothie) })
    }

    @Test func fullBoardABCProcessingFillsSporeCargoAndRanchThenClaimsOnce() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let juiceID = "dish-mixer-021"
        let ingredients = try ["fruit-3", "beet", "vegetable-7"].map { try #require(Cell(ingredientID: $0)) }
        let inputs = (1...3).map { BoardPosition(column: $0, row: 7) }
        var game = try missingCompletionGame(ingredients: ingredients, inputs: inputs, now: now)
        let outcome162 = game.startKitchenProcessing(juiceID, at: inputs, now: now)
        try #require(outcome162)

        // 세 칸이 비면 포자·화물에 이어 남은 목장까지 모두 놓여 대기가 없다.
        #expect(game.board.emptyCount == 0)
        #expect(game.board.generatorChains == [.sporeFarm, .cargoDock])
        #expect(game.ranchPosition != nil)
        #expect(!game.isRanchPending)

        try settleFullBoardClaim(
            game, now: now, output: try #require(Cell(ingredientID: juiceID)), storesNeeded: 1,
            isReady: { $0.kitchenProcessingPhase(now: $1) == .ready(outputID: juiceID) })
    }

    /// 2장 얼음 부두(21)·오로라 온천(23)과 3장 버섯 착륙장(31)·온실(12)이 완공됐지만 지급이 누락된 만석 저장.
    private func missingCompletionGame(ingredients: [Cell], inputs: [BoardPosition], now: Date) throws -> MergeGame {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        for (position, ingredient) in zip(inputs, ingredients) { board[position] = ingredient }
        for position in Self.storables { board[position] = .item(Self.stone) }
        let original = MergeGame(board: board, energy: Energy(now: now), chapter: 3)
        let game = try edited(original) { save, station in
            station["construction"] = ["stages": Dictionary(uniqueKeysWithValues: [
                ProcessingMachine.mixer.unlockBuildingID, Building.icePier, Building.auroraSprings, Building.mushroomLanding,
            ].map { (String($0), 3) })]
            save.removeValue(forKey: "processing")
            save.removeValue(forKey: "processingMachines")
        }
        try #require(game.board == board && game.board.emptyCount == 0)
        try #require(game.isRanchPending && game.pendingGeneratorChains == [.sporeFarm, .cargoDock])
        return game
    }

    /// 만석 완료 → 수령 거절·작업 보존 → 재로드 → 보관으로 대기 해소와 빈칸 확보 → 정확히 한 번 수령.
    private func settleFullBoardClaim(
        _ started: MergeGame, now: Date, output: Cell, storesNeeded: Int,
        isReady: (inout MergeGame, Date) -> Bool
    ) throws {
        var game = started
        let done = now + 3600
        let fullBoard = game.board
        #expect(game.claimProcessing(now: done) == .boardFull)
        #expect(game.board == fullBoard)
        let readyBeforeReload = isReady(&game, done)
        #expect(readyBeforeReload)

        game = try reload(game)
        #expect(game.board == fullBoard)
        #expect(game.claimProcessing(now: done) == .boardFull)
        let readyAfterReload = isReady(&game, done)
        #expect(readyAfterReload)

        for (index, position) in Self.storables.prefix(storesNeeded).enumerated() {
            try #require(game.store(from: position) == .success)
            // 목장이 놓이면 빈칸이 다시 막히므로 마지막 보관 전까지 수령은 계속 거절된다.
            if index < storesNeeded - 1 { #expect(game.claimProcessing(now: done) == .boardFull) }
        }
        #expect(game.storage == Array(repeating: Self.stone, count: storesNeeded))
        #expect(game.ranchPosition != nil && !game.isRanchPending)
        #expect(game.board.emptyCount == 1)

        guard case .claimed(let position) = game.claimProcessing(now: done) else {
            Issue.record("빈칸이 생겼는데 수령되지 않았다")
            return
        }
        #expect(game.board[position] == output)
        #expect(game.claimProcessing(now: done) == .notReady)
        #expect(game.processingPhase(now: done) == .idle)

        let claimedBoard = game.board
        game = try reload(game)
        #expect(game.board == claimedBoard)
        #expect(game.claimProcessing(now: done) == .notReady)
        #expect(BoardLayout.allPositions.filter { game.board[$0] == output }.count == 1)
        #expect(BoardLayout.allPositions.filter { game.board[$0] == .ranch }.count == 1)
        #expect(game.board.generatorChains == [.sporeFarm, .cargoDock])
        #expect(game.storage == Array(repeating: Self.stone, count: storesNeeded))
    }

    private static let stone = Item(chain: .miner, level: 1)
    private static let storables = [BoardPosition(column: 0, row: 0), BoardPosition(column: 1, row: 0)]

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }
}
