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

    // 수경 5 이상은 기존 `.item` 5~8이 과일 5~8과 같은 표현이다(채소 5부터는 별개).
    // 실제 앱의 새 계열 생산 API로 과일 1단계를 얻어 단계마다 중간 품목을 확인하며 합친다.
    mutating func makeFruit(stage: Int) throws -> BoardPosition {
        let expected = try #require(Cell(ingredientID: "fruit-\(stage)"))
        if stage == 1 {
            let source = try #require(BoardLayout.allPositions.first {
                game.board[$0] == .generator(Generator(chain: .hydrofarm))
            })
            if game.energy.current == 0 {
                now += Energy.regenInterval
                game.regenerateEnergy(now: now)
            }
            // 상위 비트는 모두 1이라 보너스 판정은 항상 빗나가고, Bool 판정에 쓰는 17번 비트만 꺼 과일을 고른다.
            var fruitRng = FixedRandom(value: .max & ~(1 << 17))
            let result = game.tapGeneratorCell(at: source, now: now, using: &fruitRng)
            guard case .produced(let made, let position) = result, made == expected else {
                throw PlayError.production
            }
            return position
        }
        let a = try makeFruit(stage: stage - 1)
        let b = try makeFruit(stage: stage - 1)
        guard case .merged(let into, _, _) = game.drag(from: a, to: b), into == expected,
              game.board[b] == expected else { throw PlayError.merge }
        return b
    }

    mutating func make(_ item: Item) throws -> BoardPosition {
        if item.chain == .hydrofarm, item.level >= 5 {
            let position = try makeFruit(stage: item.level)
            guard game.board[position] == .item(item) else { throw PlayError.merge }
            return position
        }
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
        for _ in 0..<cost where game.station.credits < cost {
            var order = try #require(game.station.orders.first)
            if order.processedItem != nil || order.kitchenOutputID != nil {
                try #require(game.orderReplacementCost(id: order.id, now: now) == 0)
                let replaced = game.replaceOrder(id: order.id, now: now)
                try #require(replaced)
                order = try #require(game.station.orders.first)
            }
            for item in order.items { _ = try make(item) }
            if case .kitchen(let fruit) = order.requiredCells.first,
               let entry = fruit.production, entry.line == .fruit, !order.isReady(on: game.board) {
                _ = try makeFruit(stage: entry.level)
            }
            let delivery = game.deliver(orderID: order.id, now: now, using: &rng)
            try #require(delivery != nil)
            game.placePendingSpecials()
        }
        try #require(game.station.credits >= cost)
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
    @Test(arguments: [2, 4, 7])
    func fullBatchIsProducibleWithBasicGeneratorsAndFreeEnergy(chapter: Int) throws {
        var play = CapacityPlay()
        var board = Board()
        let unlocked = ItemChain.allCases.filter { $0.unlockChapter <= chapter }
        for (position, chain) in zip(BoardLayout.allPositions, unlocked) {
            board[position] = .generator(Generator(chain: chain))
        }
        play.game = MergeGame(board: board, energy: Energy(now: play.now), chapter: chapter)
        let orders = play.game.station.orders
        let count = chapter == 2 ? 6 : chapter == 4 ? 7 : 8
        try #require(orders.count == count)
        #expect(orders.allSatisfy { (1...2).contains($0.requiredCells.count) })
        #expect(orders.flatMap(\.items).allSatisfy { unlocked.contains($0.chain) })
        if chapter == 7 {
            #expect(orders.filter { $0.items.map(\.level) == [5, 5] }.count == 3)
            let baseDrops = orders.reduce(0) { $0 + $1.value }
            #expect(baseDrops < 5 * 4 * (1 << 7) + 3 * 2 * (1 << 4))
        }
        var orderGold = 0
        var receivedGold = 0
        for (index, order) in orders.enumerated() {
            for item in order.items { _ = try play.make(item) }
            let receiptResult = play.game.deliver(orderID: order.id, now: play.now, using: &play.rng)
            let receipt = try #require(receiptResult)
            orderGold += receipt.reward.credits
            receivedGold += receipt.credits
            let remaining = count - index - 1
            #expect((receipt.completedOrderBatch != nil) == (remaining == 0))
            try play.reload()
            #expect(play.game.station.orders.count == (remaining == 0 ? count : remaining))
            #expect(play.game.station.orders.allSatisfy { (1...2).contains($0.requiredCells.count) })
            #expect(play.game.deliver(orderID: order.id, now: play.now, using: &play.rng) == nil)
        }
        let batch = try #require(play.game.station.lastCompletedOrderBatch)
        #expect(batch.earnedCredits == orderGold)
        #expect(batch.bonusCredits == orderGold / 10)
        #expect(play.game.station.credits == receivedGold)
        #expect(play.game.station.orderBatch.number == 2)
        #expect(play.game.station.orderBatch.total == count)
        #expect(play.game.station.energyRefillsRemaining == StationProgress.dailyEnergyRefillLimit)
    }

    @Test(arguments: [6, 7])
    func lastTwoHardOrdersHaveAFreeProductionRoute(chapter: Int) throws {
        var play = CapacityPlay()
        // 당시 보드에 놓인 생성기 체인만 주문할 수 있다.
        var board = Board()
        let unlocked: [ItemChain] = [.miner, .hydrofarm, .cometTank]
        for (position, chain) in zip(BoardLayout.allPositions, unlocked) {
            board[position] = .generator(Generator(chain: chain))
        }
        play.game = MergeGame(board: board, energy: Energy(now: play.now), chapter: chapter)
        let orders = play.game.station.displayOrders
        try #require(orders.count == 8)
        #expect(orders.flatMap(\.items).allSatisfy { unlocked.contains($0.chain) })
        let hardest = orders.sorted { $0.value > $1.value }
        for order in hardest.dropFirst(2) {
            for item in order.items { _ = try play.make(item) }
            #expect(play.game.deliver(orderID: order.id, now: play.now, using: &play.rng) != nil)
        }
        try play.reload()
        let hard = Array(hardest.prefix(2))
        #expect(Set(play.game.station.orders.map(\.id)) == Set(hard.map(\.id)))
        #expect(hard.allSatisfy { $0.value > 32 })
        var earned = play.game.station.orderBatch.earnedCredits

        for remaining in [2, 1] {
            let order = try #require(play.game.station.orders.first)
            let lockedAt = order.freeReplacementAt - 1
            let lockedStation = play.game.station
            #expect(order.replacementCost(at: lockedAt) == SupplyOrder.paidReplacementCost)
            #expect(play.game.replaceOrder(id: order.id, now: lockedAt) == false)
            #expect(play.game.station == lockedStation)
            play.now = max(play.now, order.freeReplacementAt)
            let progress = play.game.station.orderBatch
            let balance = play.game.station.credits
            let replaced = play.game.replaceOrder(id: order.id, now: play.now)
            try #require(replaced)
            let easy = try #require(play.game.station.orders.first)
            #expect(easy.id != order.id)
            #expect(easy.items.map(\.level) == [5, 5])
            #expect(play.game.station.orderBatch == progress)
            #expect(play.game.station.credits == balance)
            #expect(play.game.station.orders.count == remaining)
            #expect(play.game.deliver(orderID: order.id, now: play.now, using: &play.rng) == nil)
            for item in easy.items { _ = try play.make(item) }
            let result = play.game.deliver(orderID: easy.id, now: play.now, using: &play.rng)
            let receipt = try #require(result)
            earned += receipt.reward.credits
            try play.reload()
            #expect(play.game.deliver(orderID: easy.id, now: play.now, using: &play.rng) == nil)
            if remaining == 1 {
                #expect(receipt.completedOrderBatch == OrderBatchCompletion(number: 1, total: 8,
                                                                             earnedCredits: earned, bonusCredits: earned / 10))
                #expect(play.game.station.orderBatch.number == 2)
                #expect(play.game.station.orders.count == 8)
            } else {
                #expect(receipt.completedOrderBatch == nil)
                #expect(play.game.station.orders.count == 1)
            }
        }
        #expect(play.game.station.energyRefillsRemaining == StationProgress.dailyEnergyRefillLimit)
    }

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
        #expect(play.game.station.credits == before.station.credits)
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
        let balance = play.game.station.credits
        var expected = play.game.board
        expected[capsule] = .generator(Generator(chain: .cometTank))
        #expect(play.game.build(quote, now: play.now) == true)
        try play.reload()
        #expect(play.game.build(quote, now: play.now) == false)
        #expect(play.game.station.credits == balance - cost)
        #expect(play.game.buildings.first { $0.id == quote.id }?.isComplete == true)
        #expect(play.game.board == expected)
        #expect(play.game.storage == before.storage)
        #expect(play.game.pendingSpecials.isEmpty)
    }

    @Test(arguments: [1, 2])
    func freeExitAfterMaxTierStockpiling(lastLevel: Int) throws {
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
        // 마지막 한 칸에 2단계가 나오면 정상 범위다. 1단계면 보드에 2~4단계가 전혀 없다.
        var bonus = FixedRandom(value: lastLevel == 2 ? 0 : .max)
        let last = play.game.tapGenerator(at: generator, now: play.now, using: &bonus)
        guard case .produced(let item, let position) = last else { throw CapacityPlay.PlayError.production }
        try #require(item.level == lastLevel)
        play.now += StationProgress.freeWait
        try play.reload()
        let full = play.game
        try #require(full.board.emptyCount == 0 && full.storage.count == full.storageCapacity)
        try #require(full.board.count(of: Item(chain: .miner, level: 8)) == 34)
        try #require(!full.canExpandStorage)
        try #require(!full.station.orders.contains { $0.isReady(on: full.board) })
        try #require(full.board.isStuck)

        let replaced = play.game.replaceOrder(id: easy.id, now: play.now)
        try #require(replaced)
        try play.reload()
        #expect(play.game.board == full.board)
        #expect(play.game.storage == full.storage)
        #expect(play.game.station.credits == full.station.credits)
        #expect(play.game.station.darkMatter == full.station.darkMatter)
        let replacement = try #require(play.game.station.orders.first)
        try #require(replacement.id != easy.id)
        try #require(replacement.items.count == 1 && replacement.item.level == lastLevel)
        #expect(replacement.freeReplacementAt == play.now + StationProgress.freeWait)
        let freed = try #require(replacement.positions(on: full.board)?.first)
        if lastLevel == 2 { #expect(freed == position) }
        #expect(play.game.replaceOrder(id: easy.id, now: play.now) == false)
        #expect(play.game.replaceOrder(id: replacement.id, now: play.now) == false)
        let delivery = play.game.deliver(orderID: replacement.id, now: play.now, using: &play.rng)
        try #require(delivery?.positions == [freed])
        play.game.placePendingSpecials()
        try play.reload()
        #expect(play.game.deliver(orderID: replacement.id, now: play.now, using: &play.rng) == nil)
        #expect(play.game.station.deliveries == full.station.deliveries + 1)
        let value = 1 << (lastLevel - 1)
        #expect(play.game.station.credits == full.station.credits + 3 * value)
        #expect(play.game.station.experience == full.station.experience + value)
        #expect(play.game.station.darkMatter == full.station.darkMatter)
        try #require(play.game.board.emptyCount == 1)
        let retry = play.game.tapGenerator(at: generator, now: play.now, using: &play.rng)
        #expect(retry == .produced(Item(chain: other, level: 1), at: freed))
        #expect(play.game.energy.current == full.energy.current - 1)
        #expect(play.game.storage == full.storage)
    }

    // 6장 주문 선택 규칙만 따로 검사한다. 보드에 유물과 일반 물건이 함께 있는 경우다.
    @Test func singleItemRescueExcludesRelicsAndRequiresNoOtherExit() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var board = Board.chapterOneStart()
        let station = StationProgress(board: board, chapter: 6, now: now)
        let cells = BoardLayout.allPositions.filter { board[$0] == .empty }
        for p in cells { board[p] = .item(Item(chain: .miner, level: 8)) }
        let seed = Item(chain: .hydrofarm, level: 1)
        board[cells[0]] = .item(seed)
        board[cells[1]] = .item(Item(chain: .relic, level: 5))
        board[cells[2]] = .generator(Generator(chain: .relic))
        board[cells[3]] = .special(SpecialGenerator(kind: .crate, level: 3))

        func replace(_ original: StationProgress, full: Bool = true) throws -> StationProgress {
            var state = original
            let order = try #require(state.orders.first)
            let changed = state.replace(id: order.id, board: board, storageFull: full,
                                        chapter: 6, now: order.freeReplacementAt, maxCost: 0)
            try #require(changed)
            return state
        }

        let spareStorage = try replace(station, full: false)
        #expect(spareStorage.orders[0].requiredCells.count == 2)
        var paid = station
        paid.credit(.credits(50))
        let charged = paid.replace(id: station.orders[0].id, board: board, storageFull: true,
                                   chapter: 6, now: now, maxCost: 50)
        try #require(charged)
        #expect(paid.credits == 0)
        #expect(paid.orders[0].requiredCells.count == 2)

        let rescued = try replace(station)
        #expect(rescued.orders[0].items == [seed])
        let alreadyReady = try replace(rescued)
        #expect(alreadyReady.orders[0].requiredCells.count == 2)

        let inRange = Item(chain: .miner, level: 6)
        board[cells[4]] = .item(inRange)
        let preferred = try replace(station)
        #expect(preferred.orders[0].items == [inRange])
        board[cells[5]] = .special(SpecialGenerator(kind: .capsule, level: 1))
        let consumable = try replace(station)
        #expect(consumable.orders[0].requiredCells.count == 2)
    }
}
