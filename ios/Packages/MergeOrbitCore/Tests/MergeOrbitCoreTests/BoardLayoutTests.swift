import Testing
@testable import MergeOrbitCore

struct BoardLayoutTests {

    @Test func boardHas63Cells() {
        #expect(BoardLayout.allPositions.count == 63)
        #expect(Set(BoardLayout.allPositions).count == 63)
    }

    @Test func containsChecksBounds() {
        #expect(BoardLayout.contains(BoardPosition(column: 0, row: 0)))
        #expect(BoardLayout.contains(BoardPosition(column: 6, row: 8)))
        #expect(!BoardLayout.contains(BoardPosition(column: 7, row: 0)))
        #expect(!BoardLayout.contains(BoardPosition(column: 0, row: 9)))
        #expect(!BoardLayout.contains(BoardPosition(column: -1, row: 0)))
    }
}
