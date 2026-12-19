import Foundation
import Testing
@testable import MergeOrbitCore

struct ABCProcessingTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let juiceID = "dish-mixer-021"
    private let smoothieID = "dish-mixer-022"
    private let juiceIngredients = ["fruit-3", "beet", "vegetable-7"]
    private let smoothieIngredients = ["fruit-3", "beet", "vegetable-7", "drink-1"]
    private let producer = BoardPosition(column: 5, row: 0)
    private let tomato = Item(chain: .hydrofarm, level: 4)
    private let berry = Item(chain: .hydrofarm, level: 5)

    private func pos(_ index: Int) -> BoardPosition { BoardPosition(column: index, row: 0) }

    private func positions(_ count: Int) -> [BoardPosition] { (0..<count).map(pos) }

    private func cell(_ id: String) throws -> Cell { try #require(Cell(ingredientID: id), "\(id)") }

    private func makeGame(
        stage: Int = 3, ingredients: [String]? = nil, packed: Bool = false, extra: [(BoardPosition, Cell)] = []
    ) throws -> MergeGame {
        var board = Board()
        if packed {
            for position in BoardLayout.allPositions { board[position] = .scrap }
        }
        board[producer] = .generator(Generator(chain: .miner, level: 1))
        for (index, id) in (ingredients ?? smoothieIngredients).enumerated() { board[pos(index)] = try cell(id) }
        for (position, cell) in extra { board[position] = cell }
        let game = MergeGame(board: board, energy: Energy(now: now))
        return try edited(game) { _, station in
            station["construction"] = ["stages": ["12": stage]]
        }
    }

    private func counts(_ board: Board) -> [Cell: Int] {
        BoardLayout.allPositions.reduce(into: [:]) { $0[board[$1], default: 0] += 1 }
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    // MARK: 시작·완료·수령

    @Test func juiceUsesThreeCellsRunsFortyFiveSecondsAndClaimsKitchenCell() throws {
        var game = try makeGame(ingredients: juiceIngredients)
        #expect(game.isKitchenProcessingUnlocked(juiceID))
        let outcome50 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome50)
        for index in 0..<3 { #expect(game.board[pos(index)] == .empty) }
        #expect(game.kitchenProcessingOutputID() == juiceID)
        #expect(game.kitchenProcessingPhase(now: now + 5) == .running(outputID: juiceID, remaining: 40))
        #expect(game.kitchenProcessingPhase(now: now + 45) == .ready(outputID: juiceID))

        let result = game.claimProcessing(now: now + 45)
        #expect(result == .claimed(at: pos(0)))
        let juiceItem = try #require(KitchenBoardItem(id: juiceID))
        #expect(game.board[pos(0)] == .kitchen(juiceItem))
        #expect(game.kitchenProcessingOutputID() == nil)
        #expect(game.kitchenProcessingPhase(now: now + 46) == nil)
        #expect(game.processingPhase(now: now + 46) == .idle)
    }

    @Test func smoothieUsesFourCellsInAnyOrder() throws {
        var game = try makeGame()
        let shuffled = [pos(3), pos(1), pos(0), pos(2)]
        let outcome68 = game.startKitchenProcessing(smoothieID, at: shuffled, now: now)
        #expect(outcome68)
        #expect(game.kitchenProcessingPhase(now: now) == .running(outputID: smoothieID, remaining: 45))
        #expect(game.kitchenProcessingPhase(now: now + 45)?.outputID == smoothieID)
        #expect(game.claimProcessing(now: now + 45) == .claimed(at: pos(0)))
        let smoothieItem = try #require(KitchenBoardItem(id: smoothieID))
        #expect(game.board[pos(0)] == .kitchen(smoothieItem))
    }

    @Test func legacyPhaseDoesNotPretendABCIsAProcessedItem() throws {
        var game = try makeGame(ingredients: juiceIngredients)
        let outcome78 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome78)
        #expect(game.processingItem(for: .mixer) == nil)
        #expect(game.processingPhase(now: now + 10) == .running(remaining: 35))
        #expect(game.claimProcessing(now: now + 10) == .notReady)
        #expect(game.kitchenProcessingPhase(now: now + 10) == .running(outputID: juiceID, remaining: 35))
        #expect(game.processingPhase(now: now + 45) == .running(remaining: 0))
        // 완료 뒤 시계가 거꾸로 가도 완성은 유지되고 수령은 한 번만 된다.
        #expect(game.kitchenProcessingPhase(now: now - 300) == .ready(outputID: juiceID))
        #expect(game.claimProcessing(now: now - 300) == .claimed(at: pos(0)))
        #expect(game.claimProcessing(now: now - 300) == .notReady)
        #expect(game.kitchenProcessingOutputID() == nil)
    }

    // MARK: 기존 규칙 유지

    @Test func firstTomatoJuiceStaysFifteenSecondsAfterABC() throws {
        var game = try makeGame(ingredients: juiceIngredients, extra: [(pos(4), .item(tomato)), (pos(6), .item(berry))])
        #expect(game.processingDuration(for: .mixer) == 15)
        let outcome96 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome96)
        _ = game.kitchenProcessingPhase(now: now + 45)
        #expect(game.claimProcessing(now: now + 45) != .notReady)
        #expect(game.processingDuration(for: .mixer) == 15)
        let outcome100 = game.startProcessing(pos(4), pos(6), now: now + 46)
        #expect(outcome100)
        #expect(game.processingPhase(now: now + 46) == .running(remaining: 15))
        #expect(game.kitchenProcessingOutputID() == nil)
    }

    @Test func tomatoJuiceKeepsLegacyEncodingWithoutKitchenKey() throws {
        var game = try makeGame(ingredients: juiceIngredients, extra: [(pos(4), .item(tomato)), (pos(6), .item(berry))])
        let outcome107 = game.startProcessing(pos(4), pos(6), now: now)
        #expect(outcome107)
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        let job = try #require((json["processing"] as? [String: Any])?["job"] as? [String: Any])
        #expect(job["kitchen"] == nil)
        #expect(job["output"] == nil)
        game = try reload(game)
        #expect(game.processingPhase(now: now) == .running(remaining: 15))
    }

    @Test func saveWithoutProcessingStillLoads() throws {
        let game = try makeGame()
        let data = try JSONEncoder().encode(game)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "processing")
        json.removeValue(forKey: "processingMachines")
        var loaded = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(loaded.kitchenProcessingPhase(now: now) == nil)
        #expect(loaded.processingPhase(now: now) == .idle)
    }

    // MARK: 거부

    @Test func rejectionsLeaveBoardAndSlotUntouched() throws {
        var locked = try makeGame(stage: 2, ingredients: juiceIngredients)
        let lockedBoard = locked.board
        #expect(!locked.isKitchenProcessingUnlocked(juiceID))
        let outcome133 = locked.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(!outcome133)
        #expect(locked.board == lockedBoard)

        var game = try makeGame(ingredients: juiceIngredients)
        let before = game.board
        let attempts: [(String, [BoardPosition], ProcessingMachine, Date)] = [
            ("dish-mixer-020", positions(3), .mixer, now), // 지원하지 않는 결과
            ("", positions(3), .mixer, now),
            ("tomato-berry-juice", positions(2), .mixer, now),
            (juiceID, positions(2), .mixer, now), // 칸 부족
            (juiceID, positions(4), .mixer, now), // 칸 초과
            (juiceID, [pos(0), pos(0), pos(1)], .mixer, now), // 중복 위치
            (juiceID, [pos(0), pos(1), BoardPosition(column: 99, row: 0)], .mixer, now), // 보드 밖
            (juiceID, [pos(0), pos(1), pos(3)], .mixer, now), // 빈 칸 포함
            (smoothieID, positions(3), .mixer, now), // 결과와 재료 불일치
            (juiceID, positions(3), .oven, now), // 다른 기기
            (juiceID, positions(3), .pan, now),
            (juiceID, positions(3), .mixer, Date(timeIntervalSinceReferenceDate: .nan)),
            (juiceID, positions(3), .mixer, Date(timeIntervalSinceReferenceDate: .infinity)),
        ]
        for (id, spots, machine, time) in attempts {
            let outcome154 = game.startKitchenProcessing(id, at: spots, on: machine, now: time)
            #expect(!outcome154, "\(id) \(spots.count) \(machine)")
            #expect(game.board == before)
            #expect(game.kitchenProcessingOutputID() == nil)
            #expect(game.processingPhase(now: now) == .idle)
        }

        var wrong = try makeGame(ingredients: ["fruit-3", "beet", "vegetable-6"])
        let wrongBoard = wrong.board
        let outcome162 = wrong.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(!outcome162)
        #expect(wrong.board == wrongBoard)
    }

    @Test func concurrentJobsAreBlockedInBothDirections() throws {
        var secondSet: [(BoardPosition, Cell)] = []
        for (index, id) in juiceIngredients.enumerated() {
            let ingredient = try cell(id)
            secondSet.append((BoardPosition(column: index, row: 1), ingredient))
        }
        var game = try makeGame(
            ingredients: juiceIngredients, extra: secondSet + [(pos(4), .item(tomato)), (pos(6), .item(berry))]
        )
        let outcome175 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome175)
        let running = game.board
        let outcome177 = game.startProcessing(pos(4), pos(6), now: now + 1)
        #expect(!outcome177)
        let outcome178 = game.startKitchenProcessing(juiceID, at: secondSet.map(\.0), now: now + 1)
        #expect(!outcome178)
        #expect(game.board == running)
        #expect(game.kitchenProcessingPhase(now: now + 1) == .running(outputID: juiceID, remaining: 44))

        var other = try makeGame(ingredients: juiceIngredients, extra: [(pos(4), .item(tomato)), (pos(6), .item(berry))])
        let outcome183 = other.startProcessing(pos(4), pos(6), now: now)
        #expect(outcome183)
        let before = other.board
        let outcome185 = other.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(!outcome185)
        #expect(other.board == before)
        #expect(other.processingPhase(now: now) == .running(remaining: 15))
    }

    // MARK: 취소

    @Test func cancelRestoresEveryIngredientAndFreesTheMixer() throws {
        var game = try makeGame()
        // 복구는 빈칸에 비`Item` 칸을 먼저 놓으므로 위치가 아니라 칸 구성이 같은지 본다.
        let before = counts(game.board)
        let outcome196 = game.startKitchenProcessing(smoothieID, at: positions(4), now: now)
        #expect(outcome196)
        game = try reload(game)
        let outcome198 = game.cancelProcessing(now: now + 10)
        #expect(outcome198)
        #expect(counts(game.board) == before)
        #expect(game.storage.isEmpty)
        #expect(game.kitchenProcessingOutputID() == nil)
        #expect(game.processingPhase(now: now + 10) == .idle)
    }

    @Test func cancelWithoutRoomKeepsTheJobAndEverythingElse() throws {
        var game = try makeGame(ingredients: juiceIngredients, packed: true)
        let outcome207 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome207)
        for _ in 0..<3 { _ = game.tapGenerator(at: producer, now: now) }
        #expect(BoardLayout.allPositions.allSatisfy { game.board[$0] != .empty })
        let board = game.board
        let storage = game.storage
        let outcome212 = game.cancelProcessing(now: now + 1)
        #expect(!outcome212)
        game = try reload(game)
        #expect(game.board == board)
        #expect(game.storage == storage)
        #expect(game.kitchenProcessingPhase(now: now + 1) == .running(outputID: juiceID, remaining: 44))
    }

    @Test func cancelAfterCompletionIsRejected() throws {
        var game = try makeGame(ingredients: juiceIngredients)
        let outcome221 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome221)
        let outcome222 = game.cancelProcessing(now: now + 45)
        #expect(!outcome222)
        #expect(game.kitchenProcessingPhase(now: now + 45) == .ready(outputID: juiceID))
    }

    // MARK: 수령

    @Test func claimWithFullBoardKeepsTheFinishedJob() throws {
        var game = try makeGame(ingredients: juiceIngredients, packed: true)
        let outcome230 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome230)
        for _ in 0..<3 { _ = game.tapGenerator(at: producer, now: now) }
        let board = game.board
        #expect(game.claimProcessing(now: now + 45) == .boardFull)
        #expect(game.board == board)
        game = try reload(game)
        #expect(game.kitchenProcessingPhase(now: now + 45) == .ready(outputID: juiceID))
        #expect(game.claimProcessing(now: now + 46) == .boardFull)
    }

    @Test func claimBeforeFinishIsNotReady() throws {
        var game = try makeGame(ingredients: juiceIngredients)
        let outcome242 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome242)
        #expect(game.claimProcessing(now: now + 44) == .notReady)
        #expect(game.kitchenProcessingPhase(now: now + 44) == .running(outputID: juiceID, remaining: 1))
    }

    // MARK: 저장

    @Test func reloadRebasesClockAndKeepsFinishedJob() throws {
        var game = try makeGame()
        let outcome251 = game.startKitchenProcessing(smoothieID, at: positions(4), now: now)
        #expect(outcome251)
        game = try reload(game)
        let earlier = now - 600
        game.resume(now: earlier)
        #expect(game.kitchenProcessingPhase(now: earlier + 5) == .running(outputID: smoothieID, remaining: 40))
        game = try reload(game)
        game.resume(now: earlier + 100)
        #expect(game.kitchenProcessingPhase(now: earlier + 100) == .ready(outputID: smoothieID))
        game = try reload(game)
        #expect(game.claimProcessing(now: earlier + 100) == .claimed(at: pos(0)))
    }

    private func corrupted(_ game: MergeGame, _ change: (inout [String: Any]) -> Void) throws -> Data {
        let data = try JSONEncoder().encode(game)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        change(&json)
        return try JSONSerialization.data(withJSONObject: json)
    }

    @Test func corruptPersistedKitchenJobsAreRejected() throws {
        var game = try makeGame(ingredients: juiceIngredients)
        let outcome272 = game.startKitchenProcessing(juiceID, at: positions(3), now: now)
        #expect(outcome272)

        func edit(_ change: @escaping (inout [String: Any]) -> Void) throws -> Data {
            try corrupted(game) { json in
                var processing = json["processing"] as! [String: Any]
                var job = processing["job"] as! [String: Any]
                change(&job)
                processing["job"] = job
                json["processing"] = processing
            }
        }
        let decoder = JSONDecoder()
        _ = try decoder.decode(MergeGame.self, from: edit { _ in }) // 변경 없는 기준선은 통과

        let bad: [(inout [String: Any]) -> Void] = [
            { $0["remaining"] = 46 },
            { $0["remaining"] = -1 },
            { $0["kitchen"] = ["outputID": "dish-mixer-020", "cells": []] },
            { $0["kitchen"] = ["outputID": "dish-mixer-021", "cells": []] },
            { $0["kitchen"] = ["outputID": "nope", "cells": []] },
            { $0["output"] = "sprout-smoothie" },
        ]
        for change in bad {
            let data = try edit(change)
            #expect(throws: DecodingError.self) { try decoder.decode(MergeGame.self, from: data) }
        }

        // 다른 기기 슬롯으로 옮긴 주방 작업은 거부한다.
        let moved = try corrupted(game) { json in
            let processing = json.removeValue(forKey: "processing")!
            json["processingMachines"] = ["oven": processing]
        }
        #expect(throws: DecodingError.self) { try decoder.decode(MergeGame.self, from: moved) }

        // 해금되지 않은 저장에 진행 중인 작업이 있으면 거부한다.
        let locked = try corrupted(game) { json in
            var station = json["station"] as! [String: Any]
            station["construction"] = ["stages": ["12": 2]]
            json["station"] = station
        }
        #expect(throws: DecodingError.self) { try decoder.decode(MergeGame.self, from: locked) }
    }
}
