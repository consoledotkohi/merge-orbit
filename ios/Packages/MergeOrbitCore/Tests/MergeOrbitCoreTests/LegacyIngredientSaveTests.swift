import Foundation
import Testing
@testable import MergeOrbitCore

/// 구버전 저장의 재료(철광석·물병·별 토마토)가 새 생산기 품목 체계와 무관하게 그대로 복원되는지 확인한다.
/// 입력 JSON과 기대값은 모두 구버전 값(체인 + 단계)을 손으로 적었고, 새 매핑표나 현재 레시피로 계산하지 않는다.
struct LegacyIngredientSaveTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    // 구버전 아이템: 소행성 채굴기 2단계(철광석), 얼음 혜성 탱크 3단계(물병), 수경 농장 4단계(별 토마토)
    private let ironOre = Item(chain: .miner, level: 2)
    private let waterBottle = Item(chain: .cometTank, level: 3)
    private let tomato = Item(chain: .hydrofarm, level: 4)

    private let ironOreJSON: [String: Any] = ["chain": "miner", "level": 2]
    private let waterBottleJSON: [String: Any] = ["chain": "comet-tank", "level": 3]
    private let fillerJSON: [String: Any] = ["chain": "miner", "level": 3]

    private var timestamp: Double { now.timeIntervalSinceReferenceDate }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    // MARK: 철광석·물병 주문

    /// 구버전 주문 두 건(철광석 단독, 철광석 + 물병)을 저장 JSON으로 직접 넣은 게임.
    /// 나머지 주문은 생성된 그대로 두어 주문 묶음 크기를 유지한다.
    private func makeOrderGame() throws -> MergeGame {
        var board = Board()
        board[BoardPosition(column: 1, row: 2)] = .item(ironOre)
        board[BoardPosition(column: 5, row: 2)] = .item(waterBottle)
        board[BoardPosition(column: 3, row: 5)] = .item(ironOre)
        board[BoardPosition(column: 6, row: 8)] = .generator(Generator(chain: .miner, level: 1))
        let game = MergeGame(board: board, energy: Energy(now: now))

        let single: [String: Any] = [
            "id": 9101, "item": ironOreJSON, "isDaily": false, "freeReplacementAt": timestamp,
        ]
        let mixed: [String: Any] = [
            "id": 9102, "item": ironOreJSON, "additionalItems": [waterBottleJSON],
            "isDaily": false, "freeReplacementAt": timestamp,
        ]
        let rest = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Array(game.station.orders.dropFirst(2)))) as? [Any]
        )
        return try edited(game) { _, station in
            station["orders"] = [single, mixed] + rest
        }
    }

    @Test func itemNamesStayAsLegacyCatalogNames() {
        #expect(ironOre.name == "철광석")
        #expect(waterBottle.name == "물병")
        #expect(tomato.name == "별 토마토")
    }

    @Test func legacyOrdersKeepItemsValueAndMixedStatusAcrossReload() throws {
        var game = try makeOrderGame()
        for _ in 0..<2 {
            let single = try #require(game.station.orders.first { $0.id == 9101 })
            let mixed = try #require(game.station.orders.first { $0.id == 9102 })
            #expect(single.items == [ironOre])
            #expect(single.processedItem == nil)
            #expect(!single.isMixed)
            #expect(single.value == 2)
            #expect(mixed.items == [ironOre, waterBottle])
            #expect(mixed.processedItem == nil)
            #expect(mixed.isMixed)
            #expect(mixed.value == 6)
            game = try reload(game)
        }
    }

    @Test func legacyOrdersLocateAndDeliverTheSameBoardCellsAfterReload() throws {
        var game = try reload(makeOrderGame())
        let ironA = BoardPosition(column: 1, row: 2)
        let bottle = BoardPosition(column: 5, row: 2)
        let ironB = BoardPosition(column: 3, row: 5)
        let generator = BoardPosition(column: 6, row: 8)

        let mixed = try #require(game.station.orders.first { $0.id == 9102 })
        #expect(mixed.positions(on: game.board) == [ironA, bottle])
        let single = try #require(game.station.orders.first { $0.id == 9101 })
        #expect(single.positions(on: game.board) == [ironA])

        // 혼합 주문: 가치 6, 혼합이라 배율 3 → 금화 27, 경험치 9
        let mixedDelivery = try #require(game.deliver(orderID: 9102, now: now))
        #expect(mixedDelivery.positions == [ironA, bottle])
        #expect(mixedDelivery.reward.credits == 27)
        #expect(mixedDelivery.reward.experience == 9)
        #expect(game.board[ironA] == .empty)
        #expect(game.board[bottle] == .empty)
        #expect(game.board[ironB] == .item(ironOre))
        #expect(game.station.orders.contains { $0.id == 9101 })
        #expect(!game.station.orders.contains { $0.id == 9102 })

        game = try reload(game)
        let remaining = try #require(game.station.orders.first { $0.id == 9101 })
        #expect(remaining.positions(on: game.board) == [ironB])

        // 단독 주문: 가치 2, 배율 2 → 금화 6, 경험치 2
        let singleDelivery = try #require(game.deliver(orderID: 9101, now: now))
        #expect(singleDelivery.positions == [ironB])
        #expect(singleDelivery.reward.credits == 6)
        #expect(singleDelivery.reward.experience == 2)
        #expect(game.board[ironB] == .empty)
        #expect(game.board[generator] == .generator(Generator(chain: .miner, level: 1)))
        #expect(game.station.experience == 11)
    }

    @Test func legacyMixedOrderStaysUndeliverableWithoutTheBottle() throws {
        var game = try makeOrderGame()
        let bottle = BoardPosition(column: 5, row: 2)
        #expect(game.store(from: bottle) == .success)
        game = try reload(game)

        let mixed = try #require(game.station.orders.first { $0.id == 9102 })
        #expect(mixed.positions(on: game.board) == nil)
        #expect(game.deliver(orderID: 9102, now: now) == nil)
        #expect(game.storage == [waterBottle])
        #expect(game.board.count(of: ironOre) == 2)
        #expect(game.station.orders.contains { $0.id == 9102 })
    }

    // MARK: 혜성 셔벗 진행 슬롯

    private func makeSorbetGame(
        emptyCells: Int, storedCount: Int = 0, remaining: Double = 45
    ) throws -> MergeGame {
        var board = Board()
        for (index, position) in BoardLayout.allPositions.enumerated() {
            board[position] = index < emptyCells ? .empty : .scrap
        }
        board[BoardPosition(column: 6, row: 8)] = .generator(Generator(chain: .miner, level: 1))
        let game = MergeGame(board: board, energy: Energy(now: now))
        let job: [String: Any] = ["output": "comet-sorbet", "remaining": remaining, "observedAt": timestamp]
        return try edited(game) { json, station in
            // 혜성 채굴장(22) 완공 = 냉동기 해금
            station["construction"] = ["stages": ["22": 3]]
            json["storage"] = Array(repeating: fillerJSON, count: storedCount)
            json["processingMachines"] = ["freezer": ["job": job]]
        }
    }

    @Test func sorbetSlotSurvivesReloadWithRemainingTime() throws {
        var game = try makeSorbetGame(emptyCells: 2)
        #expect(game.processingItem(for: .freezer) == .cometSorbet)
        #expect(game.processingItem(for: .mixer) == nil)
        #expect(game.processingPhase(for: .freezer, now: now + 10) == .running(remaining: 35))

        game = try reload(game)
        #expect(game.processingItem(for: .freezer) == .cometSorbet)
        #expect(game.processingPhase(for: .freezer, now: now + 10) == .running(remaining: 35))
        game.resume(now: now + 20)
        #expect(game.processingPhase(for: .freezer, now: now + 20) == .running(remaining: 25))
    }

    @Test func cancellingSorbetReturnsTheRealBottleAndTomatoToBoard() throws {
        var game = try reload(makeSorbetGame(emptyCells: 2))
        let firstCell = BoardPosition(column: 0, row: 0)
        let secondCell = BoardPosition(column: 1, row: 0)
        #expect(game.cancelProcessing(for: .freezer, now: now + 10))

        #expect(Set([game.board[firstCell], game.board[secondCell]]) == [.item(waterBottle), .item(tomato)])
        #expect(game.board.count(of: waterBottle) == 1)
        #expect(game.board.count(of: tomato) == 1)
        #expect(game.storage.isEmpty)
        #expect(game.processingItem(for: .freezer) == nil)
        #expect(game.processingPhase(for: .freezer, now: now + 10) == .idle)

        game = try reload(game)
        #expect(game.processingItem(for: .freezer) == nil)
        #expect(game.board.count(of: waterBottle) == 1)
        #expect(game.board.count(of: tomato) == 1)
        #expect(!game.cancelProcessing(for: .freezer, now: now + 10))
    }

    struct SpaceCase: Sendable {
        let emptyCells: Int
        let storedCount: Int
        let canCancel: Bool
    }

    /// 보관함 기본 용량 4칸. 빈 보드 칸이 모자라면 나머지는 보관함 여유 칸에만 넣을 수 있다.
    @Test(arguments: [
        SpaceCase(emptyCells: 2, storedCount: 4, canCancel: true),
        SpaceCase(emptyCells: 1, storedCount: 3, canCancel: true),
        SpaceCase(emptyCells: 0, storedCount: 2, canCancel: true),
        SpaceCase(emptyCells: 1, storedCount: 4, canCancel: false),
        SpaceCase(emptyCells: 0, storedCount: 3, canCancel: false),
        SpaceCase(emptyCells: 0, storedCount: 4, canCancel: false),
    ])
    func cancelNeedsRoomForBothIngredientsOrKeepsEverything(space: SpaceCase) throws {
        var game = try reload(makeSorbetGame(emptyCells: space.emptyCells, storedCount: space.storedCount))
        let boardBefore = game.board
        let storageBefore = game.storage
        #expect(storageBefore.count == space.storedCount)
        #expect(game.storage.allSatisfy { $0 == Item(chain: .miner, level: 3) })

        let cancelled = game.cancelProcessing(for: .freezer, now: now + 10)
        #expect(cancelled == space.canCancel)
        game = try reload(game)

        if space.canCancel {
            let returnedToStorage = game.storage.dropFirst(storageBefore.count)
            let returnedToBoard = BoardLayout.allPositions
                .filter { boardBefore[$0] == .empty }
                .map { game.board[$0] }
                .filter { $0 != .empty }
            #expect(Array(game.storage.prefix(storageBefore.count)) == storageBefore)
            #expect(returnedToBoard.count == min(space.emptyCells, 2))
            #expect(returnedToStorage.count == 2 - returnedToBoard.count)
            let recovered = Set(returnedToBoard + returnedToStorage.map(Cell.item))
            #expect(recovered == [.item(waterBottle), .item(tomato)])
            #expect(game.board.count(of: waterBottle) + game.storage.filter { $0 == waterBottle }.count == 1)
            #expect(game.board.count(of: tomato) + game.storage.filter { $0 == tomato }.count == 1)
            #expect(game.processingItem(for: .freezer) == nil)
        } else {
            #expect(game.board == boardBefore)
            #expect(game.storage == storageBefore)
            #expect(game.processingItem(for: .freezer) == .cometSorbet)
            #expect(game.processingPhase(for: .freezer, now: now + 10) == .running(remaining: 35))
        }
    }
}
