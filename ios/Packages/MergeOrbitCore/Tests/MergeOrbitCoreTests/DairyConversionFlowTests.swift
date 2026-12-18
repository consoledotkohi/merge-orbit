import Foundation
import Testing
@testable import MergeOrbitCore

struct DairyConversionFlowTests {
    @Test func eightMilksBecomeOneButterAcrossSaveAndRestore() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let startingEnergy = 50
        let milk = Cell.kitchen(try #require(KitchenBoardItem(id: "drink-3")))
        let waterBottle = Cell.item(Item(chain: .cometTank, level: 3))
        let bottlePosition = BoardPosition(column: 0, row: 2)
        let milkPositions = (0..<8).map { BoardPosition(column: $0 % 4, row: $0 / 4) }

        var board = Board()
        for position in milkPositions {
            board[position] = milk
        }
        board[bottlePosition] = waterBottle
        var game = MergeGame(board: board, energy: Energy(current: startingEnergy, now: now))

        var input = DoubleTouchInput()
        for (index, position) in milkPositions.enumerated() {
            let time = TimeInterval(index + 1)
            #expect(input.tap(at: position, cell: game.board[position], wasSelected: false, time: time) == nil)
            let request = try #require(
                input.tap(at: position, cell: game.board[position], wasSelected: true, time: time + 0.2)
            )
            #expect(request.result == .whippedCream)
            #expect(game.doubleTouch(at: request.position, expected: request.expected, now: now)
                == .converted(from: milk, to: .whippedCream, at: position))
            #expect(game.board[position] == .converted(.whippedCream))
            #expect(game.energy.current == startingEnergy - index - 1)
        }

        let freshCreamPositions = mergePairs(at: milkPositions, into: .freshCream, game: &game)
        let savedBoard = game.board
        let savedEnergy = game.energy
        let data = try JSONEncoder().encode(game)
        game = try JSONDecoder().decode(MergeGame.self, from: data)
        #expect(game.board == savedBoard)
        #expect(game.energy == savedEnergy)
        #expect(game.board.count(of: .freshCream) == 4)
        #expect(game.energy.current == startingEnergy - 8)

        let cheesePositions = mergePairs(at: freshCreamPositions, into: .cheese, game: &game)
        let butterPositions = mergePairs(at: cheesePositions, into: .butter, game: &game)
        let butterPosition = try #require(butterPositions.first)
        var expectedBoard = Board()
        expectedBoard[butterPosition] = .converted(.butter)
        expectedBoard[bottlePosition] = waterBottle
        #expect(game.board == expectedBoard)
        #expect(game.energy.current == startingEnergy - 8)

        // 구 저장의 comet-tank 3단계는 우유와 다른 물병이다.
        #expect(input.tap(at: bottlePosition, cell: game.board[bottlePosition], wasSelected: false, time: 10) == nil)
        #expect(input.tap(at: bottlePosition, cell: game.board[bottlePosition], wasSelected: true, time: 10.2) == nil)
        #expect(game.doubleTouch(at: bottlePosition, expected: waterBottle, now: now) == .notConvertible)
        #expect(game.board == expectedBoard)
        #expect(game.energy == savedEnergy)
    }

    private func mergePairs(
        at positions: [BoardPosition], into ingredient: ConvertedIngredient, game: inout MergeGame
    ) -> [BoardPosition] {
        let result = Cell.converted(ingredient)
        return stride(from: 1, to: positions.count, by: 2).map { index in
            let source = positions[index - 1]
            let destination = positions[index]
            let energyBefore = game.energy
            #expect(game.drag(from: source, to: destination)
                == .merged(into: result, at: destination, clearedScrap: []))
            #expect(game.board[source] == .empty)
            #expect(game.board[destination] == result)
            #expect(game.energy == energyBefore)
            return destination
        }
    }
}
