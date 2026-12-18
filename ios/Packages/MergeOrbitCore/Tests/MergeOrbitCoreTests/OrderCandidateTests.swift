import Foundation
import Testing
@testable import MergeOrbitCore

struct OrderCandidateTests {
    private func inventory(_ levels: [Int], committed: [Int] = []) -> OrderCandidateInventory {
        var board = Board()
        for (position, level) in zip(BoardLayout.allPositions, levels) {
            board[position] = .item(Item(chain: .miner, level: level))
        }
        return OrderCandidateInventory(board: board, committed: committed.map {
            Item(chain: .miner, level: $0)
        })
    }

    @Test func countsProductionAndConsecutiveMergesFromResidualSupplies() {
        let gear = Item(chain: .miner, level: 5)
        let cost = inventory([2, 3, 4]).cost(of: [gear])
        #expect(cost == .init(production: 2, merges: 4, consecutiveMerges: 4))
        let afterCommitment = inventory([2, 3, 4], committed: [2]).cost(of: [gear])
        #expect(afterCommitment.production == 4)
    }

    @Test func valuesStockBackedUpgradesAgainstExtraProductionAndMerges() {
        let ore = Item(chain: .miner, level: 2)
        let bolt = Item(chain: .miner, level: 4)
        let supplies = inventory([3, 2])
        let short = supplies.cost(of: [ore])
        let upgrade = supplies.cost(of: [bolt])
        #expect(short.production == 0)
        #expect(upgrade.production == 2)
        #expect(upgrade.hasBetterYield(value: 8, than: short, value: 2) == false)

        let noSurplus = inventory([])
        let freshOre = noSurplus.cost(of: [ore])
        #expect(upgrade.hasBetterYield(value: 8, than: freshOre, value: 2))
        #expect(noSurplus.cost(of: [bolt]).hasBetterYield(value: 8, than: freshOre, value: 2))
    }

    @Test func protectsExactMatchesAndDoesNotSplitHigherItems() {
        let plate = Item(chain: .miner, level: 3)
        let bolt = Item(chain: .miner, level: 4)
        #expect(inventory([3, 4]).cost(of: [plate, plate]).production == 4)
        #expect(inventory([3]).cost(of: [bolt, plate]).production == 8)
        #expect(inventory([2, 2], committed: [3]).cost(of: [plate]).production == 4)
    }

    @Test func openingOrdersUseFixedRequirementsAndRewards() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let orders = MergeGame.newGame(now: now).station.displayOrders
        #expect(orders.map(\.items) == [
            [Item(chain: .miner, level: 2)],
            [Item(chain: .miner, level: 3)],
            [Item(chain: .hydrofarm, level: 2), Item(chain: .miner, level: 2)],
            [Item(chain: .hydrofarm, level: 4)],
            [Item(chain: .miner, level: 3), Item(chain: .hydrofarm, level: 3)]
        ])
        #expect(orders.map { $0.reward(at: now).credits } == [6, 12, 18, 24, 36])
        #expect(orders.map { $0.reward(at: now).experience } == [2, 4, 6, 8, 12])
        #expect(orders.allSatisfy { !$0.isDaily })
    }

    @Test func nextBatchOffersReadyItemAndResidualCascade() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var board = Board.chapterOneStart()
        var station = StationProgress(board: board, chapter: 1, now: now)
        for _ in 0..<4 {
            let order = try #require(station.orders.first)
            let empty = BoardLayout.allPositions.filter { board[$0] == .empty }
            try #require(empty.count >= order.items.count)
            for (position, item) in zip(empty, order.items) {
                board[position] = .item(item)
            }
            try #require(station.fulfill(id: order.id, board: &board, chapter: 1, now: now) != nil)
        }
        let last = try #require(station.orders.first)
        let ready = Item(chain: .hydrofarm, level: 4)
        let supplies = last.items + [ready, Item(chain: .miner, level: 1), Item(chain: .miner, level: 2)]
        let empty = BoardLayout.allPositions.filter { board[$0] == .empty }
        for (position, item) in zip(empty, supplies) {
            board[position] = .item(item)
        }
        try #require(station.fulfill(id: last.id, board: &board, chapter: 1, now: now) != nil)
        #expect(station.orderBatch.number == 2)
        #expect(station.orders.prefix(2).map(\.item) == [ready, Item(chain: .miner, level: 3)])
        #expect(station.orders[0].isReady(on: board))
        #expect(!station.orders[1].isReady(on: board))
    }

    @Test(arguments: [[0, 1, 2, 3, 4], [0, 1, 3, 4, 2], [0, 1, 4, 2, 3], [0, 1, 4, 3, 2]])
    func openingPathsCanFinishWithOrWithoutRepair(_ sequence: [Int]) throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var game = MergeGame.newGame(now: now)
        var rng = FixedRandom(value: .max)
        let opening = game.station.displayOrders
        let repairFirst = sequence != [0, 1, 4, 3, 2]
        var taps = 0
        var merges = 0
        func make(_ item: Item) throws -> BoardPosition {
            if item.level == 1 {
                let source = try #require(BoardLayout.allPositions.first {
                    game.board[$0] == .generator(Generator(chain: item.chain))
                })
                guard case .produced(_, let position) = game.tapGenerator(at: source, now: now, using: &rng) else {
                    throw ProductionError.failed
                }
                taps += 1
                return position
            }
            let lower = Item(chain: item.chain, level: item.level - 1)
            let first = try make(lower)
            let second = try make(lower)
            guard case .merged = game.drag(from: first, to: second) else { throw ProductionError.failed }
            merges += 1
            return second
        }

        for (step, index) in sequence.enumerated() {
            let order = opening[index]
            for (itemIndex, item) in order.items.enumerated() {
                _ = try make(item)
                if itemIndex + 1 < order.items.count {
                    #expect(!order.isReady(on: game.board))
                }
            }
            let receipt = try #require(game.deliver(orderID: order.id, now: now, using: &rng))
            #expect((receipt.completedOrderBatch != nil) == (step == 4))
            if step == 1 {
                #expect(taps == 6 && merges == 4)
                #expect(game.station.credits == 18)
                if repairFirst {
                    let gate = try #require(game.buildings.first)
                    let repaired = game.build(gate, now: now)
                    try #require(repaired)
                }
            }
            if step == 3 && repairFirst {
                let gate = try #require(game.buildings.first)
                #expect(gate.cost == 48)
                #expect(game.canBuild(gate) == sequence[2...3].contains(4))
            }
        }
        #expect(taps == 26 && merges == 19)
        #expect(game.station.lastCompletedOrderBatch == OrderBatchCompletion(
            number: 1, total: 5, earnedCredits: 96, bonusCredits: 9
        ))
        #expect(game.station.orderBatch.number == 2)
    }

    private enum ProductionError: Error { case failed }
}
