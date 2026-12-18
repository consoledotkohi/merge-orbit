import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)
private let miner = BoardPosition(column: 2, row: 7)
private let farm = BoardPosition(column: 4, row: 7)

/// 생성기 두 개만 있는 열린 보드. 첫 주문은 보드와 상관없이 발급된다.
private func openGame(chapter: Int) -> MergeGame {
    var board = Board()
    board[miner] = .generator(Generator(chain: .miner))
    board[farm] = .generator(Generator(chain: .hydrofarm))
    return MergeGame(board: board, energy: Energy(now: start), chapter: chapter)
}

/// 고철, 생성기, 주어진 물건으로 꽉 채워 빈칸도 합칠 짝도 없는 보드.
private func stuckBoard(_ items: [Item]) -> Board {
    var board = Board()
    for position in BoardLayout.allPositions { board[position] = .scrap }
    board[miner] = .generator(Generator(chain: .miner))
    board[farm] = .generator(Generator(chain: .hydrofarm))
    for (item, position) in zip(items, BoardLayout.allPositions) { board[position] = .item(item) }
    return board
}

/// 보드와 창고는 실제 저장 형식으로 바꿔 넣는다.
private func replacing(_ game: MergeGame, board: Board, storage: [Item] = []) throws -> MergeGame {
    let data = try JSONEncoder().encode(game)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    json["board"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board))
    json["storage"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(storage))
    return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
}

private func hasReadyOrder(_ game: MergeGame) -> Bool {
    game.station.displayOrders.contains { $0.isReady(on: game.board) }
}

struct OrderReplacementTests {
    /// 창고가 꽉 차 있고 보드에 남은 유일한 납품 후보가 어느 주문과도 맞지 않는다.
    private func blockedChapterOne() throws -> MergeGame {
        let game = openGame(chapter: 1)
        let spare = Item(chain: .hydrofarm, level: 5)
        let full = Array(repeating: Item(chain: .miner, level: 2), count: game.storageCapacity)
        let blocked = try replacing(game, board: stuckBoard([spare]), storage: full)
        try #require(blocked.board.isStuck)
        try #require(blocked.board.emptyCount == 0)
        try #require(blocked.storage.count == blocked.storageCapacity)
        try #require(!hasReadyOrder(blocked))
        return blocked
    }

    @Test(arguments: [0, 1, 2])
    func freeReplacementUnblocksStuckBoardFromAnySlot(slot: Int) throws {
        var game = try blockedChapterOne()
        let order = game.station.orders[slot]
        let before = game.station.credits
        #expect(game.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        #expect(game.station.credits == before)
        #expect(hasReadyOrder(game))
        let ready = try #require(game.station.orders.first { $0.isReady(on: game.board) })
        #expect(game.deliver(orderID: ready.id, now: order.freeReplacementAt) != nil)
        #expect(game.board.emptyCount > 0)
    }

    @Test func stuckBoardStillWaitsForFreeReplacementAndNeverChargesWithoutConsent() throws {
        var game = try blockedChapterOne()
        let order = game.station.orders[0]
        let before = game.station
        #expect(order.replacementCost(at: start) == 50)
        #expect(game.replaceOrder(id: order.id, now: start) == false)
        #expect(game.replaceOrder(id: order.id, now: start, maxCost: 50) == false) // 크레딧 0
        #expect(game.station == before)

        game = try funded(game, credits: 49)
        #expect(game.replaceOrder(id: order.id, now: start, maxCost: 50) == false)
        #expect(game.station.credits == 49)
        #expect(game.station.orders == before.orders)

        let wait = order.freeReplacementAt.addingTimeInterval(-1)
        #expect(game.replaceOrder(id: order.id, now: wait) == false)
        #expect(game.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        #expect(game.station.credits == 49)
    }

    @Test func paidReplacementOnStuckBoardAlsoYieldsReadyOrder() throws {
        var game = try funded(try blockedChapterOne(), credits: 50)
        let order = game.station.orders[0]
        #expect(game.replaceOrder(id: order.id, now: start, maxCost: 50) == true)
        #expect(game.station.credits == 0)
        #expect(hasReadyOrder(game))
        // 새 주문도 짧은 대기 뒤에 무료로 바꿀 수 있다.
        let next = game.station.orders[0]
        #expect(next.id != order.id)
        #expect(next.replacementCost(at: start.addingTimeInterval(StationProgress.freeWait)) == 0)
    }

    /// 3챕터부터는 보통 주문이 두 개를 요구한다. 보드에 한 개뿐이어도 막히지 않아야 한다.
    @Test(arguments: [
        [Item(chain: .hydrofarm, level: 4)],
        [Item(chain: .miner, level: 5), Item(chain: .hydrofarm, level: 3)],
        [Item(chain: .miner, level: 8)],
    ])
    func compoundChapterUnblocksWithWhateverTheBoardHolds(items: [Item]) throws {
        let open = openGame(chapter: 3)
        try #require(open.station.orders.allSatisfy { $0.requiredCells.count == 2 })
        var game = try replacing(open, board: stuckBoard(items))
        try #require(game.board.isStuck)
        try #require(!hasReadyOrder(game))
        for (index, order) in game.station.orders.enumerated() {
            var attempt = game
            #expect(attempt.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
            #expect(hasReadyOrder(attempt), "슬롯 \(index)")
        }
        let order = game.station.orders[0]
        #expect(game.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        let ready = try #require(game.station.orders.first { $0.isReady(on: game.board) })
        #expect(Set(ready.items).isSubset(of: Set(items)))
        #expect(game.deliver(orderID: ready.id, now: order.freeReplacementAt) != nil)
    }

    @Test func openBoardKeepsNormalReplacementRules() throws {
        var game = openGame(chapter: 1)
        try #require(!game.board.isStuck)
        for i in 0..<15 {
            let order = game.station.orders[i % 5]
            #expect(game.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
            #expect(game.station.orders.contains { $0.item.level == 2 })
            #expect(game.station.orders.allSatisfy { (2...4).contains($0.item.level) })
            #expect(Set(game.station.orders.map(\.item)).count == 5)
        }
    }

    @Test func chapterSevenKeepsStuckBoardRescueRules() throws {
        let items = (3...5).map { Item(chain: .miner, level: $0) }
        let open = openGame(chapter: 7)
        let order = open.station.orders[0]
        let full = Array(repeating: items[0], count: open.storageCapacity)
        let board = stuckBoard(items)
        var withRoom = try replacing(open, board: board)
        var withoutRoom = try replacing(open, board: board, storage: full)
        try #require(board.isStuck)
        try #require(!hasReadyOrder(withRoom))
        #expect(withRoom.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        #expect(withRoom.station.orders[0].items == Array(items.prefix(2)))
        #expect(withoutRoom.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        #expect(withoutRoom.station.orders[0].items == [items[0]])
    }

    @Test func relicOnlyBoardStillHasAFreeExit() throws {
        let open = openGame(chapter: 7)
        let relic = Item(chain: .relic, level: 1)
        let full = Array(repeating: relic, count: open.storageCapacity)
        var game = try replacing(open, board: stuckBoard([relic]), storage: full)
        let order = try #require(game.station.orders.first)
        let replaced = game.replaceOrder(id: order.id, now: order.freeReplacementAt)
        #expect(replaced)
        #expect(game.station.credits == 0)
        let ready = try #require(game.station.orders.first { $0.isReady(on: game.board) })
        #expect(ready.items == [relic])
        #expect(game.deliver(orderID: ready.id, now: order.freeReplacementAt) != nil)
        #expect(game.board.emptyCount == 1)
    }

    @Test func mergeOrCapsuleMeansNotStuck() {
        var board = stuckBoard([Item(chain: .miner, level: 3), Item(chain: .miner, level: 3)])
        #expect(!board.isStuck)
        board = stuckBoard([Item(chain: .miner, level: 3)])
        #expect(board.isStuck)
        board[BoardLayout.allPositions[1]] = .special(SpecialGenerator(kind: .capsule, level: 1))
        board[BoardLayout.allPositions[2]] = .special(SpecialGenerator(kind: .capsule, level: 1))
        #expect(!board.isStuck)
        board[BoardLayout.allPositions[2]] = .empty
        #expect(!board.isStuck)
    }

    /// 기기 시계를 되돌려도 무료 교체 대기는 기본 대기보다 길어지지 않는다.
    @Test func clockRollbackDoesNotStretchFreeWait() {
        let game = openGame(chapter: 1)
        let order = game.station.orders[0]
        #expect(order.replacementCost(at: start) == 50)
        #expect(order.replacementCost(at: start.addingTimeInterval(StationProgress.freeWait - 1)) == 50)
        #expect(order.replacementCost(at: start.addingTimeInterval(-3600)) == 0)
    }
}
