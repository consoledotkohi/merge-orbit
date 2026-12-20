import Foundation
import Testing
@testable import MergeOrbitCore

struct GuidedStartTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    @Test func earnGateAndContinueToGreenhouse() throws {
        var game = try reload(.newGame(now: now, guided: true))
        #expect(game.guidesGate && !game.guidesGreenhouse)
        let gate = try #require(game.buildings.first)
        #expect(game.build(gate, now: now) == false)
        var rng = FixedRandom(value: .max)
        let miner = BoardPosition(column: 2, row: 7)
        func ore() throws -> BoardPosition {
            let a = game.tapGeneratorCell(at: miner, now: now, using: &rng)
            let b = game.tapGeneratorCell(at: miner, now: now, using: &rng)
            guard case .produced(_, let first) = a, case .produced(_, let second) = b,
                  case .merged = game.drag(from: first, to: second) else { throw Problem.crafting }
            return second
        }
        _ = try ore()
        try #require(game.deliver(orderID: 1, now: now, using: &rng) != nil)
        let a = try ore()
        let b = try ore()
        _ = game.drag(from: a, to: b)
        try #require(game.deliver(orderID: 2, now: now, using: &rng) != nil)
        #expect(game.station.credits == 18)
        game = try reload(game)
        try #require(game.build(gate, now: now) == true)
        game = try reload(game)
        #expect(game.station.credits == 0)
        #expect(game.buildings.first?.isComplete == true)
        #expect(!game.guidesGate && game.guidesGreenhouse)
        #expect(game.build(gate, now: now) == false)
        let legacy = try reload(.newGame(now: now, guided: false))
        #expect(!legacy.guidesGate && legacy.board == .chapterOneStart())
    }

    @Test func bothFruitsAppearOnceAndConsumeTheExactCellAfterReload() throws {
        var board = Board.chapterOneStart()
        var station = StationProgress(board: board, chapter: 1, now: now)
        let fruit = try ["fruit-1", "fruit-2"].map { try #require(Cell(ingredientID: $0)) }
        for (i, cell) in fruit.enumerated() { board[BoardPosition(column: i, row: 8)] = cell }
        for order in station.orders {
            let free = BoardLayout.allPositions.filter { board[$0] == .empty }
            for (pos, cell) in zip(free, order.requiredCells) { board[pos] = cell }
            try #require(station.fulfill(id: order.id, board: &board, chapter: 1, now: now) != nil)
        }
        station = try JSONDecoder().decode(StationProgress.self, from: JSONEncoder().encode(station))
        for cell in fruit {
            let matches = station.orders.filter { $0.requiredCells == [cell] }
            try #require(matches.count == 1)
            let order = matches[0]
            #expect(order.guest == .porong && order.value > 0)
            let delivery = try #require(station.fulfill(id: order.id, board: &board, chapter: 1, now: now))
            #expect(delivery.positions.count == 1 && !order.isReady(on: board))
            #expect(station.fulfill(id: order.id, board: &board, chapter: 1, now: now) == nil)
        }
    }

    @Test func onlyMatchingLockedDestinationOpensOneLayer() throws {
        var game = MergeGame.newGame(now: now, guided: true)
        let lock = BoardPosition(column: 2, row: 4)
        let above = BoardPosition(column: 2, row: 3)
        let diagonal = BoardPosition(column: 1, row: 3)
        let miner = BoardPosition(column: 2, row: 7)
        let stone = Item(chain: .miner, level: 1)
        let ore = Item(chain: .miner, level: 2)
        #expect(game.board.emptyCount == 13)
        #expect(game.board[lock] == .locked(stone))
        #expect(game.board[above] == .sealed)
        #expect(game.board.count(of: ore) == 0)
        #expect(game.station.orders[0].isReady(on: game.board) == false)
        var rng = FixedRandom(value: .max)
        func rock() throws -> BoardPosition {
            guard case .produced(_, let position) = game.tapGeneratorCell(at: miner, now: now, using: &rng) else {
                throw Problem.crafting
            }
            return position
        }
        let first = try rock()
        let second = try rock()
        let before = game.board
        #expect(game.drag(from: first, to: above) == .none)
        #expect(game.drag(from: lock, to: first) == .none)
        #expect(game.drag(from: first, to: BoardPosition(column: 1, row: 4)) == .none)
        #expect(game.board == before)
        let next = BoardPosition(column: 2, row: 5)
        if second != next { _ = game.drag(from: second, to: next) }
        _ = game.drag(from: first, to: next)
        #expect(game.board[lock] == .locked(stone))
        #expect(game.board[above] == .sealed)
        let third = try rock()
        let previous = game.board
        let outcome = game.drag(from: third, to: lock)
        #expect(outcome == .merged(into: .item(ore), at: lock, clearedScrap: [lock]))
        #expect(game.board[lock] == .item(ore) && game.board[third] == .empty)
        #expect(game.board[above] == Board.lockedMaterial(at: above))
        #expect(game.board[diagonal] == .sealed)
        for position in BoardLayout.allPositions where ![third, lock, above].contains(position) {
            #expect(game.board[position] == previous[position])
        }
        game.sortBoard()
        let restored = try reload(game)
        #expect(restored.board == game.board)
        #expect(restored.board[above] == Board.lockedMaterial(at: above))
    }

    @Test func everyLockIsReachableWithoutOpeningNeighborsForFree() throws {
        var board = Board.guidedStart()
        let source = BoardPosition(column: 3, row: 6)
        let all = BoardLayout.allPositions
        func locked(_ cell: Cell) -> Bool {
            if case .locked = cell { return true }
            return false
        }
        #expect(all.filter { locked(board[$0]) }.count == 16)
        #expect(all.filter { board[$0] == .sealed }.count == 32)
        for step in 1...48 {
            let destination = try #require(all.first { locked(board[$0]) })
            guard case .locked(let material) = board[destination] else { throw Problem.crafting }
            board[source] = .item(material)
            var game = MergeGame(board: board, energy: Energy(now: now))
            let result = game.drag(from: source, to: destination)
            guard case .merged(_, let target, let cleared) = result else { throw Problem.crafting }
            #expect(target == destination && cleared == [destination])
            for position in all where position != destination && position != source {
                let reveal = board[position] == .sealed && Board.neighbors(of: target).contains(position)
                #expect(game.board[position] == (reveal ? Board.lockedMaterial(at: position) : board[position]))
            }
            board = game.board
            #expect(all.filter { locked(board[$0]) || board[$0] == .sealed }.count == 48 - step)
        }
    }

    @Test func fruitRequestsRotateWhenThereIsNoFruitStock() throws {
        var board = Board.chapterOneStart()
        var station = StationProgress(board: board, chapter: 1, now: now)
        for batch in 2...6 {
            for order in station.orders {
                let free = BoardLayout.allPositions.filter { board[$0] == .empty }
                for (pos, cell) in zip(free, order.requiredCells) { board[pos] = cell }
                try #require(station.fulfill(id: order.id, board: &board, chapter: 1, now: now) != nil)
            }
            let fruit = try #require(Cell(ingredientID: batch.isMultiple(of: 2) ? "fruit-1" : "fruit-2"))
            #expect(station.orders.filter { $0.requiredCells == [fruit] }.count == 1)
            #expect(station.orders.contains { $0.items.contains { $0.chain == .miner } })
            #expect(station.orders.contains { $0.items.contains { $0.chain == .hydrofarm } })
        }
    }

    private enum Problem: Error { case crafting }
}
