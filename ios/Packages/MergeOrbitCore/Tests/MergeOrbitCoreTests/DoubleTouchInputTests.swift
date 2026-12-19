import Foundation
import Testing
@testable import MergeOrbitCore

struct DoubleTouchInputTests {
    private let spot = BoardPosition(column: 3, row: 4)
    private let other = BoardPosition(column: 2, row: 4)
    private let sprout = Cell.item(Item(chain: .hydrofarm, level: 2))
    private let plain = Cell.item(Item(chain: .hydrofarm, level: 1))

    @Test func firstTapNeverReturnsRequestAndSecondWithinWindowDoes() {
        var input = DoubleTouchInput()
        #expect(input.tap(at: spot, cell: sprout, wasSelected: false, time: 10) == nil)
        #expect(input.hasPendingTap)
        let request = input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.35)
        #expect(request == DoubleTouchRequest(position: spot, expected: sprout, result: .beetSprout))
        #expect(!input.hasPendingTap)
    }

    @Test func requestIsOneShot() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.1) != nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.2) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.3) != nil)
    }

    @Test func outsideWindowBecomesNewFirstTap() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.36) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.5) != nil)
    }

    @Test func windowBoundaryIsInclusiveWithoutSubtractionError() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 1.0)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 1.35) != nil)
        let deadline = 1.0 + DoubleTouchInput.window
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 1.0)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: deadline) != nil)
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 1.0)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: deadline.nextUp) == nil)
    }

    @Test func timeGoingBackwardsResetsWithoutRequest() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 9.9) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.0) != nil)
        var nonFinite = DoubleTouchInput()
        _ = nonFinite.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(nonFinite.tap(at: spot, cell: sprout, wasSelected: true, time: .nan) == nil)
        #expect(!nonFinite.hasPendingTap)
    }

    @Test func duplicateEventAtSameTimeIsIgnoredAndKeepsFirstTap() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.2) != nil)
    }

    @Test func positionOrSourceChangeStartsOver() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: other, cell: sprout, wasSelected: true, time: 10.1) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.2) == nil)
        #expect(input.tap(at: spot, cell: plain, wasSelected: true, time: 10.25) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.3) == nil)
    }

    @Test func lostSelectionDoesNotConvert() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: false, time: 10.1) == nil)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.2) != nil)
    }

    @Test func resetDropsPendingTap() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        input.reset()
        #expect(!input.hasPendingTap)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.1) == nil)
    }

    @Test func nonTargetsAndConvertedResultsNeverRecordOrConvert() {
        var input = DoubleTouchInput()
        for cell in [plain, .empty, .converted(.beetSprout), .converted(.whippedCream)] {
            #expect(input.tap(at: spot, cell: cell, wasSelected: false, time: 10) == nil)
            #expect(!input.hasPendingTap)
            #expect(input.tap(at: spot, cell: cell, wasSelected: true, time: 10.1) == nil)
        }
    }

    @Test func resultAfterConversionAtSameSpotIsNotReentered() {
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: sprout, wasSelected: false, time: 10)
        #expect(input.tap(at: spot, cell: sprout, wasSelected: true, time: 10.1) != nil)
        let converted = Cell.converted(.beetSprout)
        #expect(input.tap(at: spot, cell: converted, wasSelected: true, time: 10.15) == nil)
        #expect(input.tap(at: spot, cell: converted, wasSelected: true, time: 10.2) == nil)
    }

    @Test func requestFeedsExistingDoubleTouchWithSingleEnergyCost() throws {
        var board = Board.chapterOneStart()
        board[spot] = sprout
        var game = MergeGame(board: board, energy: Energy(current: 5, now: Date(timeIntervalSince1970: 0)))
        var input = DoubleTouchInput()
        _ = input.tap(at: spot, cell: game.board[spot], wasSelected: false, time: 1)
        let outcome112 = input.tap(at: spot, cell: game.board[spot], wasSelected: true, time: 1.2)
        let request = try #require(outcome112)
        #expect(game.doubleTouch(at: request.position, expected: request.expected, now: Date(timeIntervalSince1970: 0))
            == .converted(from: sprout, to: request.result, at: spot))
    }
}
