import Foundation
import Testing
@testable import MergeOrbitCore

/// 별빛 목장 육류·조류 한 흐름: 삼겹살 2개 합치기 → 생소고기 → 저장 복원 → 더블 터치 다진 소고기,
/// 재입력 거부와 에너지 1회 소모, 조류와 육류 교차 합치기 금지, 정리·저장 뒤 보존.
/// 단일 칸 규칙은 KitchenBoardCellTests가 맡으므로 여기서는 흐름만 본다.
struct RanchIngredientFlowTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func pos(_ column: Int, _ row: Int) -> BoardPosition { BoardPosition(column: column, row: row) }

    private func kitchen(_ id: String) throws -> Cell {
        .kitchen(try #require(KitchenBoardItem(id: id), "\(id)"))
    }

    private func roundTrip(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func count(_ cell: Cell, in board: Board) -> Int {
        BoardLayout.allPositions.filter { board[$0] == cell }.count
    }

    @Test func ranchMeatAndPoultryFlow() throws {
        let belly = try kitchen("meat-2")
        let beef = try kitchen("meat-3")
        let poultry2 = try kitchen("poultry-2")
        let poultry3 = try kitchen("poultry-3")
        let a = pos(1, 4), b = pos(2, 4)

        var board = Board.chapterOneStart()
        board[a] = belly
        board[b] = belly
        let c = pos(3, 5), d = pos(4, 5), e = pos(5, 5), f = pos(1, 6)
        board[c] = poultry2
        board[d] = belly
        board[e] = .converted(.groundBeef)
        board[f] = poultry3
        var game = MergeGame(board: board, energy: Energy(current: 50, now: now))

        // 1. 삼겹살 2개를 실제 드래그로 합쳐 생소고기. 합치기는 에너지를 쓰지 않는다.
        #expect(game.drag(from: a, to: b) == .merged(into: beef, at: b, clearedScrap: []))
        #expect(game.board[a] == .empty)
        #expect(game.board[b] == beef)
        #expect(game.energy.current == 50)

        // 2. 저장 복원 뒤에도 같은 칸·같은 에너지.
        game = try roundTrip(game)
        #expect(game.board[b] == beef)
        #expect(game.energy.current == 50)

        // 3. 더블 터치(탭 2회 판정 포함)로 다진 소고기, 에너지 1.
        var input = DoubleTouchInput()
        #expect(input.tap(at: b, cell: game.board[b], wasSelected: false, time: 10) == nil)
        let outcome56 = input.tap(at: b, cell: game.board[b], wasSelected: true, time: 10.2)
        let request = try #require(outcome56)
        #expect(request.expected == beef)
        #expect(request.result == .groundBeef)
        #expect(game.doubleTouch(at: request.position, expected: request.expected, now: now)
            == .converted(from: beef, to: .groundBeef, at: b))
        #expect(game.board[b] == .converted(.groundBeef))
        #expect(game.energy.current == 49)

        // 4. 재입력 거부: 오래된 원본·이미 변환된 칸 모두 보드와 에너지가 그대로다.
        #expect(game.doubleTouch(at: b, expected: beef, now: now) == .staleInput)
        #expect(game.doubleTouch(at: b, expected: .converted(.groundBeef), now: now) == .alreadyConverted)
        #expect(game.board[b] == .converted(.groundBeef))
        #expect(game.energy.current == 49)

        // 5. 교차 합치기 금지: 조류와 육류, 다진 소고기끼리도 합쳐지지 않고 자리만 바뀐다.
        #expect(MergeGame.merge(poultry2, belly) == nil)
        #expect(MergeGame.merge(poultry3, beef) == nil)
        #expect(game.drag(from: c, to: d) == .swapped)
        #expect(game.board[c] == belly)
        #expect(game.board[d] == poultry2)
        #expect(game.drag(from: e, to: b) == .swapped)
        #expect(count(.converted(.groundBeef), in: game.board) == 2)

        // 6. 정리·저장 뒤에도 종류별 개수와 에너지가 보존된다.
        let before = game.board
        game.sortBoard()
        game = try roundTrip(game)
        for cell in [belly, poultry2, poultry3, .converted(.groundBeef)] {
            #expect(count(cell, in: game.board) == count(cell, in: before), "\(cell)")
        }
        #expect(count(beef, in: game.board) == 0)
        #expect(game.board.emptyCount == before.emptyCount)
        #expect(game.energy.current == 49)
    }
}
