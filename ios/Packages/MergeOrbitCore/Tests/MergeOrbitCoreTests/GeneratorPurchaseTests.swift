import Foundation
import Testing
@testable import MergeOrbitCore

private let now = Date(timeIntervalSince1970: 1_780_000_000)

private func finish(_ id: Int, in game: inout MergeGame, leavingLastStage: Bool = false) throws {
    while let building = game.buildings.first(where: { $0.id == id && !$0.isComplete }) {
        if leavingLastStage && building.finishes { return }
        let built = game.build(building, now: now)
        try #require(built)
    }
}

private func marketGame(board: Board = .chapterOneStart(), credits: Int = 20_000,
                        leavingLastStage: Bool = false) throws -> MergeGame {
    var game = try funded(MergeGame(board: board, energy: Energy(now: now)),
                          credits: 10_000, dark: 99, chapter: 2)
    try finish(21, in: &game)
    try finish(23, in: &game)
    try finish(Building.penguinMarket, in: &game, leavingLastStage: leavingLastStage)
    return try funded(game, credits: credits, dark: game.station.darkMatter, chapter: game.chapter)
}

private func rejected(_ game: inout MergeGame, _ quote: GeneratorPurchaseQuote,
                      with failure: GeneratorPurchaseFailure) {
    let before = game
    let result = game.buyGenerator(quoted: quote)
    #expect(result == .failure(failure))
    #expect(game.board == before.board)
    #expect(game.station == before.station)
    #expect(game.energy == before.energy)
    #expect(game.storage == before.storage)
}

// 조기 지급 이전에 완공한 단계를 저장 형식으로 고정한 이전 저장을 만든다.
private func legacyMarketSave(board: Board, stages: [Int: Int], credits: Int, chapter: Int) throws -> MergeGame {
    let original = MergeGame(board: board, energy: Energy(now: now), chapter: chapter)
    var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
    var station = try #require(json["station"] as? [String: Any])
    station["construction"] = ["stages": Dictionary(uniqueKeysWithValues: stages.map { (String($0.key), $0.value) })]
    json["station"] = station
    let saved = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    return try funded(saved, credits: credits, dark: saved.station.darkMatter, chapter: chapter)
}

struct GeneratorPurchaseTests {
    @Test(arguments: [(ItemChain.sporeFarm, 2), (ItemChain.cargoDock, 3)])
    func legacyFullBoardGrantsMissingChainThenChargesPurchaseOnce(_ sample: (ItemChain, Int)) throws {
        let (missing, chapter) = sample
        let source = BoardPosition(column: 0, row: 0)
        let firstFree = BoardPosition(column: 1, row: 0)
        let secondFree = BoardPosition(column: 2, row: 0)
        var board = Board()
        for p in BoardLayout.allPositions { board[p] = .item(Item(chain: .miner, level: 1)) }
        board[source] = .generator(Generator(chain: .miner))
        board[BoardPosition(column: 3, row: 7)] = .ranch
        var stages = [21: 3, 23: 3, 25: 3]
        if missing == .cargoDock {
            board[BoardPosition(column: 3, row: 6)] = .generator(Generator(chain: .sporeFarm))
            stages[31] = 3
        }
        var game = try legacyMarketSave(board: board, stages: stages, credits: 1_600, chapter: chapter)
        #expect(game.board == board)
        #expect(game.pendingGeneratorChains == [missing])
        #expect(!game.isRanchPending)
        #expect(game.generatorPurchaseQuote(for: missing) == .failure(.chainNotOwned))

        let quote = GeneratorPurchaseQuote(generator: Generator(chain: missing), price: .credits(800))
        rejected(&game, quote, with: .chainNotOwned)
        game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(game.board == board)
        #expect(game.pendingGeneratorChains == [missing])

        let stored = game.store(from: firstFree)
        #expect(stored == .success)
        #expect(game.board[firstFree] == .generator(Generator(chain: missing)))
        #expect(game.pendingGeneratorChains.isEmpty)
        #expect(game.station.credits == 1_600)
        #expect(game.generatorPurchaseQuote(for: missing) == .failure(.boardFull))
        rejected(&game, quote, with: .boardFull)

        let storedAgain = game.store(from: secondFree)
        #expect(storedAgain == .success)
        #expect(try game.generatorPurchaseQuote(for: missing).get() == quote)
        let copy = try game.buyGenerator(quoted: quote).get()
        #expect(copy == secondFree)
        #expect(game.station.credits == 800)
        rejected(&game, quote, with: .mergePartnerAlreadyOwned)

        game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        let owned = BoardLayout.allPositions.filter { game.board[$0] == .generator(Generator(chain: missing)) }
        #expect(owned == [firstFree, secondFree])
        #expect(game.station.credits == 800)
        #expect(game.storage.count == 2)
        rejected(&game, quote, with: .mergePartnerAlreadyOwned)
    }

    @Test func marketNeedsCompletionAndTheChainNeedsItsFirstGenerator() throws {
        var game = try marketGame(leavingLastStage: true)
        #expect(game.generatorPurchaseQuote(for: .miner) == .failure(.marketLocked))
        let later = try marketGame()
        let valid = try later.generatorPurchaseQuote(for: .miner).get()
        rejected(&game, valid, with: .marketLocked)

        try finish(Building.penguinMarket, in: &game)
        #expect(game.generatorPurchaseQuote(for: .cometTank) == .failure(.chainNotOwned))
        try finish(22, in: &game)
        let cometQuote = try game.generatorPurchaseQuote(for: .cometTank).get()
        #expect(cometQuote.generator == Generator(chain: .cometTank))
        #expect(cometQuote.price == .credits(800))
        game = later
        rejected(&game, cometQuote, with: .chainNotOwned)
    }

    @Test func progressivelyBuyMergeAndRestore() throws {
        var game = try marketGame(credits: 19_800)
        let original = try #require(BoardLayout.allPositions.first {
            game.board[$0] == .generator(Generator(chain: .miner))
        })
        for (level, cost) in [800, 2_000, 5_000, 12_000].enumerated() {
            let sourceLevel = level + 1
            if sourceLevel == 4 {
                #expect(game.generatorPurchaseQuote(for: .miner) == .failure(.observatoryLocked))
                let purchaseBudget = game.station.credits
                game = try funded(game, credits: 30_000, dark: game.station.darkMatter, chapter: game.chapter)
                while game.chapter < 5 {
                    for site in game.buildings { try finish(site.id, in: &game) }
                }
                try finish(51, in: &game)
                try finish(52, in: &game)
                try finish(Building.stormObservatory, in: &game, leavingLastStage: true)
                #expect(game.generatorPurchaseQuote(for: .miner) == .failure(.observatoryLocked))
                try finish(Building.stormObservatory, in: &game)
                game = try funded(game, credits: purchaseBudget, dark: game.station.darkMatter, chapter: game.chapter)
            }
            let quote = try game.generatorPurchaseQuote(for: .miner).get()
            #expect(quote.generator == Generator(chain: .miner, level: sourceLevel))
            #expect(quote.targetLevel == sourceLevel + 1)
            #expect(quote.price == .credits(cost))
            let expectedPosition = game.board.nearestEmpty(to: original)
            let before = game
            let copy = try game.buyGenerator(quoted: quote).get()
            #expect(copy == expectedPosition)
            #expect(game.board[original] == .generator(quote.generator))
            #expect(game.board[copy] == .generator(quote.generator))
            #expect(game.board.emptyCount == before.board.emptyCount - 1)
            #expect(game.station.credits == before.station.credits - cost)
            #expect(game.station.darkMatter == before.station.darkMatter)
            #expect(game.energy == before.energy)
            rejected(&game, quote, with: .mergePartnerAlreadyOwned)

            game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
            #expect(game.board[copy] == .generator(quote.generator))
            #expect(game.station.credits == before.station.credits - cost)
            rejected(&game, quote, with: .mergePartnerAlreadyOwned)
            let upgraded = Cell.generator(Generator(chain: .miner, level: sourceLevel + 1))
            guard case .merged(let cell, let position, _) = game.drag(from: copy, to: original) else {
                Issue.record("구매한 생성기가 합쳐지지 않음")
                return
            }
            #expect(cell == upgraded)
            #expect(position == original)
            #expect(game.board[copy] == .empty)
            game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
            #expect(game.board[original] == upgraded)
            if sourceLevel < 3 { rejected(&game, quote, with: .quoteChanged) }
            if sourceLevel == 4 { rejected(&game, quote, with: .maximumLevel) }
        }
        #expect(game.station.credits == 0)
        #expect(game.generatorPurchaseQuote(for: .miner) == .failure(.maximumLevel))
    }

    @Test func changedBalanceAndFullBoardPreserveState() throws {
        let source = BoardPosition(column: 0, row: 0)
        let empty = BoardPosition(column: 1, row: 0)
        let ranch = BoardPosition(column: 3, row: 7)
        let sporeFarm = BoardPosition(column: 3, row: 6)
        var board = Board()
        for p in BoardLayout.allPositions where p != empty && p != ranch && p != sporeFarm {
            board[p] = .item(Item(chain: .miner, level: 1))
        }
        board[source] = .generator(Generator(chain: .miner))
        var game = try marketGame(board: board, credits: 800)
        #expect(game.board[ranch] == .ranch)
        #expect(game.board[sporeFarm] == .generator(Generator(chain: .sporeFarm)))
        try #require(game.board.emptyCount == 1)
        let quote = try game.generatorPurchaseQuote(for: .miner).get()
        var rng = FixedRandom(value: .max)
        let production = game.tapGenerator(at: source, now: now, using: &rng)
        #expect(production == .produced(Item(chain: .miner, level: 1), at: empty))
        rejected(&game, quote, with: .boardFull)
        #expect(game.generatorPurchaseQuote(for: .miner) == .failure(.boardFull))
        let stored = game.store(from: empty)
        #expect(stored == .success)
        let purchased = try game.buyGenerator(quoted: quote).get()
        #expect(purchased == empty)
        #expect(game.station.credits == 0)

        var short = try marketGame(board: board, credits: 799)
        rejected(&short, quote, with: .insufficientCredits(required: 800))
        #expect(short.generatorPurchaseQuote(for: .miner) == .failure(.insufficientCredits(required: 800)))

        var balanceChanged = try marketGame(board: board, credits: 800)
        let confirmed = try balanceChanged.generatorPurchaseQuote(for: .miner).get()
        let cosmetic = balanceChanged.buyCosmetic(id: "decor-pot", quoted: .credits(500))
        #expect(cosmetic == .purchased)
        rejected(&balanceChanged, confirmed, with: .insufficientCredits(required: 800))
    }
}
