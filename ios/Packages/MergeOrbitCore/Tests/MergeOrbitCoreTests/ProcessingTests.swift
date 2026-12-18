import Foundation
import Testing
@testable import MergeOrbitCore

struct ProcessingTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let first = BoardPosition(column: 0, row: 0)
    private let second = BoardPosition(column: 1, row: 0)
    private let tomato = Item(chain: .hydrofarm, level: 4)
    private let berry = Item(chain: .hydrofarm, level: 5)

    private func ingredients() -> Board {
        var board = Board()
        board[first] = .item(tomato)
        board[second] = .item(berry)
        return board
    }

    private func reload(_ processing: Processing) throws -> Processing {
        try JSONDecoder().decode(Processing.self, from: JSONEncoder().encode(processing))
    }

    @Test func startValidatesBothCellsBeforeConsuming() {
        var board = ingredients()
        var processing = Processing()
        let invalid = BoardPosition(column: -1, row: 0)
        #expect(!processing.start(first, invalid, board: &board, at: now))
        #expect(!processing.start(first, first, board: &board, at: now))
        board[second] = .item(tomato)
        #expect(!processing.start(first, second, board: &board, at: now))
        #expect(board[first] == .item(tomato))
        #expect(board[second] == .item(tomato))
        #expect(processing.phase == .idle)

        board = ingredients()
        #expect(processing.start(second, first, board: &board, at: now))
        #expect(board[first] == .empty)
        #expect(board[second] == .empty)
        #expect(processing.phase == .running(remaining: 15))
        board = ingredients()
        #expect(!processing.start(first, second, board: &board, at: now))
        #expect(board == ingredients())
    }

    @Test func cancellationRequiresSpaceForBothIngredients() {
        var board = ingredients()
        var processing = Processing()
        var storage: [Item] = []
        #expect(processing.start(first, second, board: &board, at: now))
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[first] = .empty
        let before = board
        #expect(!processing.cancel(board: &board, storage: &storage, freeStorageSlots: 0, at: now))
        #expect(board == before)
        #expect(storage.isEmpty)
        #expect(processing.phase == .running(remaining: 15))
        #expect(processing.cancel(board: &board, storage: &storage, freeStorageSlots: 1, at: now))
        #expect(!processing.cancel(board: &board, storage: &storage, freeStorageSlots: 1, at: now))
        #expect(board[first] == .item(tomato))
        #expect(storage == [berry])
        #expect(processing.phase == .idle)
        #expect(processing.nextDuration == 15)
    }

    @Test func readyOutputSurvivesFullDestinationAndIsClaimedOnce() throws {
        var board = ingredients()
        var processing = Processing()
        var inventory: [ProcessedItem] = []
        #expect(processing.start(first, second, board: &board, at: now))
        #expect(!processing.claim(into: &inventory, freeSlots: 1, at: now.addingTimeInterval(14)))
        processing = try reload(processing)
        let deadline = now.addingTimeInterval(15)
        var storage: [Item] = []
        #expect(!processing.cancel(board: &board, storage: &storage, freeStorageSlots: 2, at: deadline))
        #expect(!processing.claim(into: &inventory, freeSlots: 0, at: deadline))
        #expect(processing.phase == .ready(.tomatoBerryJuice))
        #expect(board[first] == .empty)
        #expect(board[second] == .empty)
        #expect(storage.isEmpty)
        processing = try reload(processing)
        #expect(processing.claim(into: &inventory, freeSlots: 1, at: now))
        #expect(!processing.claim(into: &inventory, freeSlots: 1, at: deadline))
        #expect(inventory == [.tomatoBerryJuice])
        #expect(inventory.first?.value == 24)

        processing = try reload(processing)
        board = ingredients()
        #expect(processing.start(first, second, board: &board, at: deadline))
        #expect(processing.phase == .running(remaining: 45))
        processing.update(at: deadline.addingTimeInterval(45))
        #expect(processing.phase == .ready(.tomatoBerryJuice))
    }

    @Test func rollbackAfterSavePreservesRemainderAndContinuesCounting() throws {
        var board = ingredients()
        var processing = Processing()
        #expect(processing.start(first, second, board: &board, at: now))
        processing.update(at: now.addingTimeInterval(7))
        processing = try reload(processing)
        let earlier = now.addingTimeInterval(-60)
        processing.update(at: earlier)
        #expect(processing.phase == .running(remaining: 8))
        processing.update(at: earlier.addingTimeInterval(3))
        #expect(processing.phase == .running(remaining: 5))
        processing.update(at: earlier.addingTimeInterval(8))
        #expect(processing.phase == .ready(.tomatoBerryJuice))
    }

    @Test func legacySaveCanDefaultMissingProcessingWithoutChangingInventory() throws {
        struct LegacySave: Codable {
            let board: Board
            let storage: [Item]
        }
        struct Save: Decodable {
            let board: Board
            let storage: [Item]
            let processing: Processing?
        }
        let legacy = LegacySave(board: ingredients(), storage: [tomato])
        let save = try JSONDecoder().decode(Save.self, from: JSONEncoder().encode(legacy))
        #expect(save.board == legacy.board)
        #expect(save.storage == legacy.storage)
        #expect((save.processing ?? Processing()).phase == .idle)
        #expect((save.processing ?? Processing()).nextDuration == 15)
    }

    @Test func invalidPersistedJobIsRejected() {
        let data = Data(#"{"job":{"remaining":46,"observedAt":0},"hasCompletedFirstBatch":true}"#.utf8)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Processing.self, from: data)
        }
    }

    @Test func legacyJuiceJobKeepsItsOutputAndFirstBatchTiming() throws {
        let data = Data(#"{"job":{"remaining":8,"observedAt":0},"hasCompletedFirstBatch":false}"#.utf8)
        var processing = try JSONDecoder().decode(Processing.self, from: data)
        #expect(processing.phase == .running(remaining: 8))
        processing.update(at: Date(timeIntervalSinceReferenceDate: 8))
        #expect(processing.phase == .ready(.tomatoBerryJuice))
        #expect(processing.nextDuration == 45)
    }
}
