import Foundation
import Testing
@testable import MergeOrbitCore

/// 구버전 저장의 재료가 저장 당시 체인과 단계로 복원되는지 확인한다.
/// 입력 JSON과 기대값은 모두 구버전 값(체인 + 단계)을 손으로 적었고, 새 매핑표나 현재 레시피로 계산하지 않는다.
struct LegacyIngredientSaveTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    // 구버전 아이템: 소행성 채굴기 2단계(철광석), 얼음 혜성 탱크 3단계(당시 물병), 수경 농장 4단계(별 토마토)
    private let ironOre = Item(chain: .miner, level: 2)
    private let legacyLevelThree = Item(chain: .cometTank, level: 3)
    private let tomato = Item(chain: .hydrofarm, level: 4)

    private let ironOreJSON: [String: Any] = ["chain": "miner", "level": 2]
    private let legacyLevelThreeJSON: [String: Any] = ["chain": "comet-tank", "level": 3]
    private let fillerJSON: [String: Any] = ["chain": "miner", "level": 3]

    private var timestamp: Double { now.timeIntervalSinceReferenceDate }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    // MARK: 철광석·혜성 탱크 주문

    /// 구버전 주문 두 건(철광석 단독, 철광석 + 물병)을 저장 JSON으로 직접 넣은 게임.
    /// 나머지 주문은 생성된 그대로 두어 주문 묶음 크기를 유지한다.
    private func makeOrderGame() throws -> MergeGame {
        var board = Board()
        board[BoardPosition(column: 1, row: 2)] = .item(ironOre)
        board[BoardPosition(column: 5, row: 2)] = .item(legacyLevelThree)
        board[BoardPosition(column: 3, row: 5)] = .item(ironOre)
        board[BoardPosition(column: 6, row: 8)] = .generator(Generator(chain: .miner, level: 1))
        let game = MergeGame(board: board, energy: Energy(now: now))

        let single: [String: Any] = [
            "id": 9101, "item": ironOreJSON, "isDaily": false, "freeReplacementAt": timestamp,
        ]
        let mixed: [String: Any] = [
            "id": 9102, "item": ironOreJSON, "additionalItems": [legacyLevelThreeJSON],
            "isDaily": false, "freeReplacementAt": timestamp,
        ]
        let rest = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Array(game.station.orders.dropFirst(2)))) as? [Any]
        )
        return try edited(game) { _, station in
            station["orders"] = [single, mixed] + rest
        }
    }

    @Test func legacyItemsUseCurrentCatalogNames() {
        #expect(ironOre.name == "철광석")
        #expect(legacyLevelThree.name == "우유")
        #expect(tomato.name == "별 토마토")
    }

    @Test func cometSaveKeepsInventoryDiscoveryAndRewardClaimsByLevel() throws {
        let levels = [2, 3, 6, 7, 8]
        let items = levels.map { Item(chain: .cometTank, level: $0) }
        let savedItems = levels.map { ["chain": "comet-tank", "level": $0] as [String: Any] }
        let itemCells: [[String: Any]] = savedItems.map { ["item": ["_0": $0]] }
        let kitchenCells: [[String: Any]] = ["drink-3", "drink-6", "drink-7", "drink-8"]
            .map { ["kitchen": ["_0": $0]] }
        let occupied = itemCells + kitchenCells
        let emptyCell: [String: Any] = ["empty": [String: Any]()]
        let emptyCells = Array(repeating: emptyCell, count: BoardLayout.allPositions.count - occupied.count)
        let saved = try edited(MergeGame(board: Board(), energy: Energy(now: now))) { json, _ in
            json["board"] = ["cells": occupied + emptyCells]
            json["storage"] = Array(savedItems.dropFirst())
            json["discovered"] = savedItems
            json["catalogRewardClaims"] = [
                "items": Array(savedItems.dropFirst()), "sections": ["comet-tank"], "completion": true,
            ]
        }
        let expectedBoardItems = items + Array(items.dropFirst())
        for game in [saved, try reload(saved)] {
            #expect(BoardLayout.allPositions.filter { game.board[$0] != .empty }.count == occupied.count)
            for (position, item) in zip(BoardLayout.allPositions, expectedBoardItems) {
                #expect(game.board[position] == .item(item))
            }
            #expect(game.storage == Array(items.dropFirst()))
            #expect(game.discovered == Set(items))
            let rewards = game.catalogRewards(now: now)
            #expect(rewards.itemStatus(items[0]) == .pending)
            for item in items.dropFirst() {
                #expect(rewards.itemStatus(item) == .claimed)
            }
            #expect(rewards.sectionStatus(.cometTank) == .claimed)
            #expect(rewards.completionStatus == .claimed)
            #expect(rewards.pendingTotal == 1)
        }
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
            #expect(mixed.items == [ironOre, legacyLevelThree])
            #expect(mixed.processedItem == nil)
            #expect(mixed.isMixed)
            #expect(mixed.value == 6)
            game = try reload(game)
        }
    }

    @Test func legacyOrdersLocateAndDeliverTheSameBoardCellsAfterReload() throws {
        var game = try reload(makeOrderGame())
        let ironA = BoardPosition(column: 1, row: 2)
        let cometPosition = BoardPosition(column: 5, row: 2)
        let ironB = BoardPosition(column: 3, row: 5)
        let generator = BoardPosition(column: 6, row: 8)

        let mixed = try #require(game.station.orders.first { $0.id == 9102 })
        #expect(mixed.positions(on: game.board) == [ironA, cometPosition])
        let single = try #require(game.station.orders.first { $0.id == 9101 })
        #expect(single.positions(on: game.board) == [ironA])

        // 혼합 주문: 가치 6, 혼합이라 배율 3 → 금화 27, 경험치 9
        let outcome125 = game.deliver(orderID: 9102, now: now)
        let mixedDelivery = try #require(outcome125)
        #expect(mixedDelivery.positions == [ironA, cometPosition])
        #expect(mixedDelivery.reward.credits == 27)
        #expect(mixedDelivery.reward.experience == 9)
        #expect(game.board[ironA] == .empty)
        #expect(game.board[cometPosition] == .empty)
        #expect(game.board[ironB] == .item(ironOre))
        #expect(game.station.orders.contains { $0.id == 9101 })
        #expect(!game.station.orders.contains { $0.id == 9102 })

        game = try reload(game)
        let remaining = try #require(game.station.orders.first { $0.id == 9101 })
        #expect(remaining.positions(on: game.board) == [ironB])

        // 단독 주문: 가치 2, 배율 2 → 금화 6, 경험치 2
        let outcome140 = game.deliver(orderID: 9101, now: now)
        let singleDelivery = try #require(outcome140)
        #expect(singleDelivery.positions == [ironB])
        #expect(singleDelivery.reward.credits == 6)
        #expect(singleDelivery.reward.experience == 2)
        #expect(game.board[ironB] == .empty)
        #expect(game.board[generator] == .generator(Generator(chain: .miner, level: 1)))
        #expect(game.station.experience == 11)
    }

    @Test func legacyMixedOrderStaysUndeliverableWithoutTheSavedCometItem() throws {
        var game = try makeOrderGame()
        let cometPosition = BoardPosition(column: 5, row: 2)
        #expect(game.store(from: cometPosition) == .success)
        game = try reload(game)

        let mixed = try #require(game.station.orders.first { $0.id == 9102 })
        #expect(mixed.positions(on: game.board) == nil)
        #expect(game.deliver(orderID: 9102, now: now) == nil)
        #expect(game.storage == [legacyLevelThree])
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

    @Test func cancellingLegacySorbetReturnsLevelThreeAndTomatoToBoard() throws {
        var game = try reload(makeSorbetGame(emptyCells: 2))
        let firstCell = BoardPosition(column: 0, row: 0)
        let secondCell = BoardPosition(column: 1, row: 0)
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == [legacyLevelThree, tomato])
        #expect(game.committedProcessingIngredients(for: .sproutPop) == nil)
        let outcome202 = game.cancelProcessing(for: .freezer, now: now + 10)
        #expect(outcome202)
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == nil)

        #expect(Set([game.board[firstCell], game.board[secondCell]]) == [.item(legacyLevelThree), .item(tomato)])
        #expect(game.board.count(of: legacyLevelThree) == 1)
        #expect(game.board.count(of: tomato) == 1)
        #expect(game.storage.isEmpty)
        #expect(game.processingItem(for: .freezer) == nil)
        #expect(game.processingPhase(for: .freezer, now: now + 10) == .idle)

        game = try reload(game)
        #expect(game.processingItem(for: .freezer) == nil)
        #expect(game.board.count(of: legacyLevelThree) == 1)
        #expect(game.board.count(of: tomato) == 1)
        let outcome216 = game.cancelProcessing(for: .freezer, now: now + 10)
        #expect(!outcome216)
    }

    @Test func legacySorbetShowsCommittedIngredientsUntilClaim() throws {
        var game = try reload(makeSorbetGame(emptyCells: 2))
        let readyAt = now + 45
        #expect(game.processingPhase(for: .freezer, now: readyAt) == .ready(.cometSorbet))
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == [legacyLevelThree, tomato])
        let outcome224 = game.cancelProcessing(for: .freezer, now: readyAt)
        #expect(!outcome224)
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == [legacyLevelThree, tomato])
        let firstCell = BoardPosition(column: 0, row: 0)
        #expect(game.claimProcessing(for: .freezer, now: readyAt) == .claimed(at: firstCell))
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == nil)
    }

    @Test func cancellingNewSorbetReturnsLevelTwoBottleAfterReload() throws {
        let bottle = Item(chain: .cometTank, level: 2)
        let first = BoardPosition(column: 0, row: 0)
        let second = BoardPosition(column: 1, row: 0)
        var board = Board()
        board[first] = .item(bottle)
        board[second] = .item(tomato)
        var game = try edited(MergeGame(board: board, energy: Energy(now: now))) { _, station in
            station["construction"] = ["stages": ["22": 3]]
        }
        #expect(ProcessedItem.cometSorbet.value == 12)
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == nil)
        let outcome243 = game.startProcessing(first, second, now: now)
        #expect(outcome243)
        game = try reload(game)
        #expect(game.committedProcessingIngredients(for: .cometSorbet) == [bottle, tomato])
        let outcome246 = game.cancelProcessing(for: .freezer, now: now + 10)
        #expect(outcome246)
        #expect(game.board == board)
        #expect(game.storage.isEmpty)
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
            #expect(recovered == [.item(legacyLevelThree), .item(tomato)])
            #expect(game.board.count(of: legacyLevelThree) + game.storage.filter { $0 == legacyLevelThree }.count == 1)
            #expect(game.board.count(of: tomato) + game.storage.filter { $0 == tomato }.count == 1)
            #expect(game.processingItem(for: .freezer) == nil)
        } else {
            #expect(game.board == boardBefore)
            #expect(game.storage == storageBefore)
            #expect(game.processingItem(for: .freezer) == .cometSorbet)
            #expect(game.committedProcessingIngredients(for: .cometSorbet) == [legacyLevelThree, tomato])
            #expect(game.processingPhase(for: .freezer, now: now + 10) == .running(remaining: 35))
        }
    }
}
