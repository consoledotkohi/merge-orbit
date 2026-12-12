import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)
private let first = BoardPosition(column: 0, row: 0)

/// Every chapter-one item occurs nine times, enough for repeat deliveries.
private func stockedGame() -> MergeGame {
    var board = Board()
    let catalog = (2...4).flatMap { level in
        [ItemChain.miner, .hydrofarm].map { Item(chain: $0, level: level) }
    }
    for (index, position) in BoardLayout.allPositions.prefix(54).enumerated() {
        board[position] = .item(catalog[index % catalog.count])
    }
    return MergeGame(board: board, energy: Energy(current: 12, now: start))
}

// 자원과 진행도는 실제 저장 형식을 통해 주입해 게임에 테스트 전용 API를 두지 않는다.
private func funded(_ original: MergeGame, credits: Int = 0, cores: Int = 0, dark: Int = 0,
                    chapter: Int = 1) throws -> MergeGame {
    let data = try JSONEncoder().encode(original)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var station = try #require(json["station"] as? [String: Any])
    station["credits"] = credits
    station["cores"] = cores
    station["darkMatter"] = dark
    json["station"] = station
    json["chapter"] = chapter
    return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
}

private func finish(_ id: Int, in game: inout MergeGame) throws {
    while true {
        let site = try #require(game.buildings.first { $0.id == id })
        if site.isComplete { return }
        let built = game.build(site, now: start)
        try #require(built)
    }
}

private func unlockedGame() throws -> MergeGame {
    var game = try funded(stockedGame(), cores: 1000)
    try finish(11, in: &game)
    try finish(12, in: &game)
    try finish(15, in: &game)
    return game
}

struct OrderTests {
    @Test func firstTwoOrdersAndEconomy() {
        let game = MergeGame.newGame(now: start)
        let orders = game.station.orders
        #expect(orders[0].item == Item(chain: .miner, level: 2))
        #expect(orders[0].guestID == "tinkerbot")
        #expect(orders[0].credits == 6)
        #expect(orders[0].cores == 1)
        #expect(orders[0].experience == 2)
        #expect(orders[1].item == Item(chain: .miner, level: 3))
        #expect(game.station.dailyLimit == 0)
        #expect(!orders.contains { $0.isDaily })
    }

    @Test func orderSlotsStayDistinctAndIncludeAnEasyOrder() {
        var game = MergeGame.newGame(now: start)
        for i in 0..<90 {
            let orders = game.station.orders
            #expect(orders.count == 3)
            #expect(Set(orders.map(\.item)).count == 3)
            #expect(orders.contains { $0.item.level == 2 })
            #expect(orders.allSatisfy { (2...4).contains($0.item.level) && $0.item.chain.unlockChapter == 1 })
            let order = orders[i % 3]
            let now = start.addingTimeInterval(Double(i+1) * StationProgress.freeWait)
            #expect(game.replaceOrder(id: order.id, now: now) == true)
            #expect(game.station.orders[i % 3].item != order.item)
        }
    }

    @Test func missingOrStoredItemsAreNotDelivered() {
        var board = Board()
        let item = Item(chain: .miner, level: 2)
        board[first] = .item(item)
        var game = MergeGame(board: board, energy: Energy(now: start))
        let order = game.station.orders[0]
        #expect(order.item == item)
        #expect(game.store(from: first) == .success)
        let before = game.station
        #expect(game.deliver(orderID: order.id, now: start) == nil)
        #expect(game.station == before)
        #expect(game.storage == [item])
        #expect(game.retrieve(slot: 0) == .success)
        #expect(game.deliver(orderID: order.id, now: start)?.position == first)
    }

    @Test func oneItemAndOneRewardEvenAfterReload() throws {
        var game = stockedGame()
        let order = game.station.orders[0]
        let count = game.board.count(of: order.item)
        let result = game.deliver(orderID: order.id, now: start)
        let receipt = try #require(result)
        #expect(game.board[receipt.position] == .empty)
        #expect(game.station.credits == order.credits)
        #expect(game.station.cores == order.cores)
        let data = try JSONEncoder().encode(game)
        var resumed = try JSONDecoder().decode(MergeGame.self, from: data)
        #expect(resumed.deliver(orderID: order.id, now: start) == nil)
        #expect(resumed.station == game.station)
        #expect(resumed.board.count(of: order.item) == count - 1)
    }

    @Test func dailyLimitAndReset() throws {
        var game = try unlockedGame()
        #expect(game.station.dailyLimit == 3)
        for _ in 0..<3 {
            let order = try #require(game.station.orders.first { $0.isDaily })
            #expect(order.credits == (1 << (order.item.level - 1)) * 6)
            #expect(order.darkMatter == 1)
            #expect(game.deliver(orderID: order.id, now: start) != nil)
        }
        #expect(game.station.darkMatter == 3)
        #expect(game.station.dailyCompleted == 3)
        #expect(!game.station.orders.contains { $0.isDaily })
        let old = game.station.orders
        let midnight = game.station.nextReset
        game.refreshDay(now: midnight.addingTimeInterval(-1))
        #expect(game.station.orders == old)
        #expect(game.deliver(orderID: old[2].id, now: midnight) == nil)
        #expect(game.station.dailyCompleted == 0)
        #expect(game.station.orders[2].isDaily)
        #expect(game.station.orders.prefix(2) == old.prefix(2))
        #expect(game.station.darkMatter == 3)
    }

    @Test func paidReplacementRequiresBalanceAndConsent() throws {
        var game = stockedGame()
        let id = game.station.orders[0].id
        #expect(game.replaceOrder(id: id, now: start, maxCost: 50) == false)
        game = try funded(game, credits: 50)
        let balance = game.station.credits
        #expect(game.replaceOrder(id: id, now: start) == false)
        #expect(game.replaceOrder(id: id, now: start, maxCost: 50) == true)
        #expect(game.replaceOrder(id: id, now: start, maxCost: 50) == false)
        #expect(game.station.credits == balance - 50)
        let order = game.station.orders[0]
        #expect(game.replaceOrder(id: order.id, now: order.freeReplacementAt) == true)
        #expect(game.station.credits == balance - 50)
    }

    @Test func levelUpCarriesExperienceOverAndRefillsEnergy() throws {
        var game = stockedGame()
        var earned = 0
        for i in 0..<18 {
            let order = game.station.orders[i % 3]
            let result = game.deliver(orderID: order.id, now: start)
            let delivery = try #require(result)
            earned += order.experience
            if earned >= 50 {
                #expect(delivery.newLevel == 2)
                #expect(delivery.credits == order.credits + 100)
                #expect(game.station.darkMatter == 5)
                #expect(game.station.experience == earned - 50)
                #expect(game.station.experiencePerLevel == 124)
                #expect(game.energy.isFull)
                return
            }
            #expect(!delivery.leveledUp)
        }
        Issue.record("레벨업 실패")
    }

    @Test func oldSaveRetainsBoardStorageAndDiscoveries() throws {
        var game = MergeGame.newGame(now: start)
        let result = game.tapGenerator(at: BoardPosition(column: 2, row: 7), now: start)
        guard case .produced(_, let position) = result else {
            Issue.record("생성 실패")
            return
        }
        #expect(game.store(from: position) == .success)
        let data = try JSONEncoder().encode(game)
        var legacy = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacy.removeValue(forKey: "station")
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: legacy))
        #expect(restored.board == game.board)
        #expect(restored.storage == game.storage)
        #expect(restored.energy == game.energy)
        #expect(restored.discovered == game.discovered)
        #expect(restored.station.orders.count == 3)
        #expect(restored.station.dailyLimit == 0)
    }
}

struct ProgressionTests {
    @Test func expansionChargesOnlyTheNextCurrency() throws {
        var game = try funded(stockedGame(), credits: 18500, dark: 200)
        for cost in [1000, 2500, 5000, 10000] {
            #expect(game.storageExpansionPrice?.currency == .credits)
            #expect(game.storageExpansionCost == cost)
            #expect(game.canExpandStorage)
            #expect(game.expandStorage() == true)
        }
        #expect(game.station.credits == 0)
        #expect(game.station.darkMatter == 200)
        for _ in 0..<2 {
            #expect(game.storageExpansionPrice?.currency == .darkMatter)
            #expect(game.storageExpansionCost == 100)
            #expect(game.expandStorage() == true)
        }
        #expect(game.station.darkMatter == 0)
        #expect(game.storageCapacity == 10)
        #expect(game.storageExpansionPrice == nil)
        #expect(!game.canExpandStorage)
        #expect(game.expandStorage() == false)
    }

    @Test func insufficientBalanceNeverUsesOtherCurrency() throws {
        var game = try funded(stockedGame(), credits: 999, dark: 2000)
        #expect(game.expandStorage() == false)
        #expect(game.storageCapacity == 4)
        #expect(game.station.darkMatter == 2000)
        game = try funded(game, credits: 30000, dark: 99)
        for _ in 0..<4 { #expect(game.expandStorage() == true) }
        #expect(game.expandStorage() == false)
        #expect(game.storageCapacity == 8)
        #expect(game.station.darkMatter == 99)
        #expect(game.station.credits == 11500)
    }

    @Test func fourthDailyUnlocksEvenAfterThreeToday() throws {
        var game = try unlockedGame()
        for _ in 0..<3 {
            #expect(game.deliver(orderID: game.station.orders[2].id, now: start) != nil)
        }
        game = try funded(game, cores: 1000, chapter: 5)
        try finish(51, in: &game)
        #expect(game.station.dailyLimit == 3)
        try finish(54, in: &game)
        #expect(game.station.dailyLimit == 4)
        #expect(game.station.dailyCompleted == 3)
        #expect(game.station.orders[2].isDaily)
        #expect(game.deliver(orderID: game.station.orders[2].id, now: start) != nil)
        #expect(!game.station.orders.contains { $0.isDaily })
        let saved = try JSONEncoder().encode(game)
        var resumed = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(resumed.station == game.station)
        resumed.refreshDay(now: resumed.station.nextReset)
        #expect(resumed.station.dailyLimit == 4)
        #expect(resumed.station.dailyCompleted == 0)
        #expect(resumed.station.orders[2].isDaily)
    }

    @Test(arguments: [4, 7, 8, 9, 10])
    func branchAddsOneSlotOnce(at capacity: Int) throws {
        var game = try funded(stockedGame(), credits: 20000, cores: 1000, dark: 200, chapter: 4)
        for _ in 4..<capacity { #expect(game.expandStorage() == true) }
        for site in 41...45 { try finish(site, in: &game) }
        let before = game.station
        try finish(46, in: &game)
        #expect(game.storageCapacity == min(capacity + 1, 10))
        #expect(game.station.credits == before.credits)
        #expect(game.station.darkMatter == before.darkMatter)
        #expect(game.storageExpansionPrice == StoragePrice.next(after: min(capacity + 1, 10)))
        let last = try #require(game.buildings.last)
        #expect(game.build(last, now: start) == false)
    }

    @Test func constructionRequiresCoresAndCurrentQuote() throws {
        var game = stockedGame()
        let first = game.buildings[0]
        #expect(game.build(first, now: start) == false)
        game = try funded(game, cores: 100)
        #expect(game.build(game.buildings[5], now: start) == false)
        #expect(game.build(first, now: start) == true)
        #expect(game.build(first, now: start) == false)
        #expect(game.station.cores == 97)
        #expect(game.buildings[0].stage == 1)
        #expect(game.station.dailyLimit == 0)
        #expect(game.buildings.reduce(0) { $0 + $1.maxStage } == 15)
    }
}
