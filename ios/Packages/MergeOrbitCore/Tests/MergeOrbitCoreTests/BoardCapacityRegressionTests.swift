import Foundation
import Testing
@testable import MergeOrbitCore

// 보드·재화·진행도 주입 없이 기본 생산과 첫 슬롯 납품으로 필요한 건설 비용을 번다.
private struct CapacityPlay {
    var now = Date(timeIntervalSince1970: 1_780_000_000)
    var game: MergeGame
    var rng = FixedRandom(value: .max) // 기본 생산 보너스와 납품 확률 캡슐 제외

    init() {
        game = .newGame(now: now)
    }

    mutating func reload() throws {
        let data = try JSONEncoder().encode(game)
        game = try JSONDecoder().decode(MergeGame.self, from: data)
        game.regenerateEnergy(now: now)
        game.refreshDay(now: now)
        game.placePendingSpecials()
    }

    mutating func make(_ item: Item) throws -> BoardPosition {
        if item.level == 1 {
            let source = try #require(BoardLayout.allPositions.first {
                game.board[$0] == .generator(Generator(chain: item.chain))
            })
            if game.energy.current == 0 {
                now += Energy.regenInterval
                game.regenerateEnergy(now: now)
            }
            let result = game.tapGenerator(at: source, now: now, using: &rng)
            guard case .produced(let made, let position) = result, made == item else {
                throw PlayError.production
            }
            return position
        }
        let lower = Item(chain: item.chain, level: item.level - 1)
        let a = try make(lower)
        let b = try make(lower)
        guard case .merged = game.drag(from: a, to: b) else { throw PlayError.merge }
        return b
    }

    enum PlayError: Error { case production, merge }

    mutating func earnCost(of site: Building) throws {
        let cost = try #require(site.cost)
        for _ in 0..<cost where game.station.cores < cost {
            let order = try #require(game.station.orders.first)
            for item in order.items { _ = try make(item) }
            let delivery = game.deliver(orderID: order.id, now: now, using: &rng)
            try #require(delivery != nil)
            game.placePendingSpecials()
        }
        try #require(game.station.cores >= cost)
    }

    mutating func buildStage(_ id: Int) throws {
        let site = try #require(game.buildings.first { $0.id == id })
        try earnCost(of: site)
        let built = game.build(site, now: now)
        try #require(built)
    }

    mutating func park(_ position: BoardPosition) {
        // 생산·합치기 구역을 생성기 근처에 남기고 완성품은 멀리 놓는다.
        func distance(_ p: BoardPosition) -> Int { abs(p.column - 2) + abs(p.row - 7) }
        let empty = BoardLayout.allPositions.filter { game.board[$0] == .empty }
        if let spot = empty.max(by: { distance($0) < distance($1) }), distance(spot) > distance(position) {
            game.drag(from: position, to: spot)
        }
    }

    mutating func grow(_ level: Int, from crate: BoardPosition) throws -> BoardPosition {
        if level == 4 {
            let result = game.openSpecial(at: crate, now: now, using: &rng)
            guard case .produced(let item, let p) = result,
                  item == Item(chain: .hydrofarm, level: 4) else { throw PlayError.production }
            return p
        }
        let a = try grow(level - 1, from: crate)
        let b = try grow(level - 1, from: crate)
        guard case .merged = game.drag(from: a, to: b) else { throw PlayError.merge }
        return b
    }

    mutating func fillBoardAndStorage() throws {
        let ore = Item(chain: .miner, level: 1)
        for _ in 0..<game.storageCapacity {
            let item = try make(ore)
            try #require(game.store(from: item) == .success)
        }
        for _ in 0..<game.board.emptyCount { _ = try make(ore) }
        try #require(game.board.emptyCount == 0)
        try #require(game.storage.count == game.storageCapacity)
        try #require(game.pendingSpecials.isEmpty)
    }
}

struct BoardCapacityRegressionTests {
    @Test func lastCrateUseSurvivesFullBoardAndFreeMerge() throws {
        var play = CapacityPlay()
        try play.buildStage(13)
        try play.buildStage(13)
        let crate = try #require(BoardLayout.allPositions.first {
            play.game.board[$0] == .special(SpecialGenerator(kind: .crate, level: 1))
        })
        for _ in 0..<7 {
            let result = play.game.openSpecial(at: crate, now: play.now, using: &play.rng)
            guard case .produced = result else { throw CapacityPlay.PlayError.production }
        }
        try play.fillBoardAndStorage()
        let before = play.game
        let miner = try #require(BoardLayout.allPositions.first {
            before.board[$0] == .generator(Generator(chain: .miner))
        })
        // 고철이 추가로 걷히지 않는 곳에 합쳐서 빈칸을 정확히 하나만 만든다.
        let ore = Cell.item(Item(chain: .miner, level: 1))
        let pair = BoardLayout.allPositions.filter { position in
            before.board[position] == ore && !Board.neighbors(of: position).contains { before.board[$0] == .scrap }
        }
        try #require(pair.count >= 2)
        let freed = pair[0]
        let target = pair[1]
        try #require(before.energy.current > 0)
        #expect(play.game.tapGenerator(at: miner, now: play.now, using: &play.rng) == .boardFull)
        #expect(play.game.openSpecial(at: crate, now: play.now, using: &play.rng) == .boardFull)
        #expect(play.game.store(from: freed) == .storageFull)
        #expect(play.game.retrieve(slot: 0) == .boardFull)
        try play.reload()
        #expect(play.game.board == before.board)
        #expect(play.game.storage == before.storage)
        #expect(play.game.energy == before.energy)
        #expect(play.game.station == before.station)
        #expect(play.game.discovered == before.discovered)

        let merged = play.game.drag(from: freed, to: target)
        try #require(merged == .merged(into: .item(Item(chain: .miner, level: 2)), at: target, clearedScrap: []))
        try #require(play.game.board.emptyCount == 1)
        let retry = play.game.openSpecial(at: crate, now: play.now, using: &play.rng)
        guard case .produced(let drop, let position) = retry else { throw CapacityPlay.PlayError.production }
        #expect(position == freed)
        #expect(play.game.board[freed] == .item(drop))
        #expect(play.game.openSpecial(at: crate, now: play.now, using: &play.rng) == .cooldown)
        #expect(play.game.station == before.station)
        #expect(play.game.energy == before.energy)
        #expect(play.game.storage == before.storage)
    }

    @Test func blockedMineCompletionRetriesOnceAfterFreeCapsuleExhaustion() throws {
        var play = CapacityPlay()
        for site in play.game.buildings {
            for _ in 0..<site.maxStage { try play.buildStage(site.id) }
        }
        try #require(play.game.chapter == 2)
        try play.buildStage(22)
        try play.buildStage(22)
        let quote = try #require(play.game.buildings.first { $0.id == 22 })
        let cost = try #require(quote.cost)
        try #require(quote.generatorUnlock == .cometTank && quote.isUnlocked)
        try play.earnCost(of: quote)
        try play.fillBoardAndStorage()
        let before = play.game
        try #require(!before.board.generatorChains.contains(.cometTank))
        #expect(play.game.build(quote, now: play.now) == false)
        #expect(play.game.station.cores == before.station.cores)
        #expect(play.game.pendingSpecials == before.pendingSpecials)
        try play.reload()
        #expect(play.game.station == before.station)
        #expect(play.game.buildings == before.buildings)
        #expect(play.game.board == before.board)
        #expect(play.game.storage == before.storage)
        #expect(play.game.pendingSpecials.isEmpty)

        // 챕터 완주로 받은 큰 캡슐은 빈칸을 요구하지 않는다. 유료 단축 없이 끝까지 연다.
        let capsule = try #require(BoardLayout.allPositions.first {
            before.board[$0] == .special(SpecialGenerator(kind: .capsule, level: 3))
        })
        for i in 0..<16 {
            if i > 0 && i.isMultiple(of: 3) { play.now += 600 }
            let result = play.game.openSpecial(at: capsule, now: play.now, using: &play.rng)
            guard case .reward = result else { throw CapacityPlay.PlayError.production }
        }
        try #require(play.game.board.emptyCount == 1)
        try #require(play.game.board[capsule] == .empty)
        let balance = play.game.station.cores
        var expected = play.game.board
        expected[capsule] = .generator(Generator(chain: .cometTank))
        #expect(play.game.build(quote, now: play.now) == true)
        try play.reload()
        #expect(play.game.build(quote, now: play.now) == false)
        #expect(play.game.station.cores == balance - cost)
        #expect(play.game.buildings.first { $0.id == quote.id }?.isComplete == true)
        #expect(play.game.board == expected)
        #expect(play.game.storage == before.storage)
        #expect(play.game.pendingSpecials.isEmpty)
    }

    @Test func freeReplacementFindsTheOnlyDeliverableItemWithoutAMerge() throws {
        var play = CapacityPlay()
        try play.buildStage(13)
        try play.buildStage(13)
        let crate = try #require(BoardLayout.allPositions.first {
            play.game.board[$0] == .special(SpecialGenerator(kind: .crate, level: 1))
        })
        let ore = Item(chain: .miner, level: 1)
        for _ in 0..<4 {
            let p = try play.make(ore)
            try #require(play.game.store(from: p) == .success)
        }
        for _ in 0..<34 {
            let p = try play.make(Item(chain: .miner, level: 8))
            play.park(p)
        }
        for level in [7, 6, 5] {
            let p = try play.make(Item(chain: .miner, level: level))
            play.park(p)
        }
        try #require(play.game.board.emptyCount == 4)
        for level in [6, 5] {
            let p = try play.grow(level, from: crate)
            play.park(p)
        }
        // 고철 19칸은 그대로 두고, 8단계 34개와 서로 겹치지 않는 물건만 남긴다.
        let easy = try #require(play.game.station.orders.first)
        _ = try play.make(Item(chain: easy.item.chain, level: 1))
        let other: ItemChain = easy.item.chain == .miner ? .hydrofarm : .miner
        let generator = try #require(BoardLayout.allPositions.first {
            play.game.board[$0] == .generator(Generator(chain: other))
        })
        play.now += 2 * Energy.regenInterval
        var bonus = FixedRandom(value: 0)
        let last = play.game.tapGenerator(at: generator, now: play.now, using: &bonus)
        guard case .produced(let item, let position) = last else { throw CapacityPlay.PlayError.production }
        try #require(item.level == 2)
        play.now += StationProgress.freeWait
        try play.reload()
        let full = play.game
        try #require(full.board.emptyCount == 0 && full.storage.count == full.storageCapacity)
        try #require(full.board.count(of: Item(chain: .miner, level: 8)) == 34)
        try #require(!full.canExpandStorage)
        try #require(!full.station.orders.contains { $0.isReady(on: full.board) })
        var seen = Set<Cell>()
        for p in BoardLayout.allPositions {
            let cell = full.board[p]
            if !seen.insert(cell).inserted { try #require(MergeGame.merge(cell, cell) == nil) }
        }

        let replaced = play.game.replaceOrder(id: easy.id, now: play.now)
        try #require(replaced)
        #expect(play.game.station.credits == full.station.credits)
        #expect(play.game.station.darkMatter == full.station.darkMatter)
        let replacement = try #require(play.game.station.orders.first { $0.isReady(on: full.board) })
        let delivery = play.game.deliver(orderID: replacement.id, now: play.now, using: &play.rng)
        try #require(delivery?.positions == [position])
        play.game.placePendingSpecials()
        try #require(play.game.board.emptyCount == 1)
        let retry = play.game.tapGenerator(at: generator, now: play.now, using: &play.rng)
        #expect(retry == .produced(Item(chain: other, level: 1), at: position))
        #expect(play.game.energy.current == full.energy.current - 1)
        #expect(play.game.storage == full.storage)
    }
}
