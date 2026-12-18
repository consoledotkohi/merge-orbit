import Foundation
import Testing
@testable import MergeOrbitCore

struct HydroFarmMergeTests {
    private static func cell(_ id: String) -> Cell { Cell(ingredientID: id)! }
    private static func legacy(_ level: Int) -> Cell { .item(Item(chain: .hydrofarm, level: level)) }
    private static func pos(_ column: Int, _ row: Int) -> BoardPosition { BoardPosition(column: column, row: row) }

    @Test func tomatoMergesToCorn() {
        let tomato = Self.legacy(4)
        #expect(MergeGame.merge(tomato, tomato) == Self.cell("vegetable-5"))
    }

    @Test func grapeMergesToMoonberry() {
        let grape = Self.cell("fruit-4")
        #expect(MergeGame.merge(grape, grape) == Self.legacy(5))
    }

    @Test func cornAndPumpkinChain() {
        let corn = Self.cell("vegetable-5")
        let pumpkin = Self.cell("vegetable-6")
        #expect(MergeGame.merge(corn, corn) == pumpkin)
        #expect(MergeGame.merge(pumpkin, pumpkin) == Self.cell("vegetable-7"))
    }

    /// 채소 계열에서 지금 열린 마지막 단계(추가 개방 시 자동으로 따라간다).
    private static var lastOpenVegetable: Cell {
        let last = HydroFarmStages.entries(line: .vegetable, availableArtKeys: HydroFarmStages.bundledArtKeys).last!
        return Cell(ingredientID: last.id)!
    }

    @Test func carrotKaleCabbageChain() {
        let carrot = Self.cell("vegetable-7")
        let kale = Self.cell("vegetable-8")
        let cabbage = Self.cell("vegetable-9")
        #expect(MergeGame.merge(carrot, carrot) == kale)
        #expect(MergeGame.merge(kale, kale) == cabbage)
    }

    @Test func lastOpenVegetableIsBlockedAndFruitPathKept() {
        let last = Self.lastOpenVegetable
        #expect(MergeGame.merge(last, last) == nil)
        let keys = HydroFarmStages.bundledArtKeys
        #expect((10...12).allSatisfy { keys.contains("vegetable-\($0)") })
        #expect(HydroFarmStages.openCount(line: .vegetable, availableArtKeys: keys) == ProductionLine.maximumLevel)
        #expect(last == Self.cell("vegetable-12"))
        #expect(HydroFarmStages.openCount(line: .fruit, availableArtKeys: keys) == 5)
    }

    /// 채소 1~12단계를 실제 합치기로 전수 확인한다(고정 7단계 표본과 별개).
    @Test func vegetableOneThroughElevenMergeToNextAndTwelveBlocked() {
        for level in 1...11 {
            let current = Self.cell("vegetable-\(level)")
            #expect(MergeGame.merge(current, current) == Self.cell("vegetable-\(level + 1)"), "채소 \(level)단계")
        }
        let top = Self.cell("vegetable-12")
        #expect(MergeGame.merge(top, top) == nil)
        #expect(MergeGame.merge(Self.cell("vegetable-11"), top) == nil)
    }

    @Test func highVegetableDragSurvivesRoundTripAndKeepsMerging() throws {
        try Self.play(Self.cell("vegetable-10"), first: Self.cell("vegetable-11"), second: Self.cell("vegetable-12"))
    }

    @Test func fruitPathUnchangedByVegetableTwelve() {
        let keys = HydroFarmStages.bundledArtKeys
        #expect(HydroFarmStages.openCount(line: .fruit, availableArtKeys: keys) == 5)
        #expect(MergeGame.merge(Self.cell("fruit-3"), Self.cell("fruit-3")) == Self.cell("fruit-4"))
        #expect(MergeGame.merge(Self.cell("fruit-4"), Self.cell("fruit-4")) == Self.legacy(5))
        #expect(!keys.contains("fruit-6"))
    }

    @Test func moonberryFallsBackToLegacySixOnlyWhileFruitSixClosed() {
        #expect(!HydroFarmStages.bundledArtKeys.contains("fruit-6"))
        let berry = Self.legacy(5)
        #expect(MergeGame.merge(berry, berry) == Self.legacy(6))
    }

    @Test func legacySixSevenEightKeepOldChain() {
        #expect(MergeGame.merge(Self.legacy(6), Self.legacy(6)) == Self.legacy(7))
        #expect(MergeGame.merge(Self.legacy(7), Self.legacy(7)) == Self.legacy(8))
        #expect(MergeGame.merge(Self.legacy(8), Self.legacy(8)) == nil)
    }

    @Test func earlyStagesAndOtherCellsUnchanged() {
        #expect(MergeGame.merge(Self.legacy(1), Self.legacy(1)) == Self.legacy(2))
        #expect(MergeGame.merge(Self.legacy(3), Self.legacy(3)) == Self.legacy(4))
        let fruit1 = Self.cell("fruit-1")
        #expect(MergeGame.merge(fruit1, fruit1) == Self.cell("fruit-2"))
        let ore = Cell.item(Item(chain: .miner, level: 2))
        #expect(MergeGame.merge(ore, ore) == Item(chain: .miner, level: 2).merged.map(Cell.item))
        #expect(MergeGame.merge(.converted(.appleSlices), .converted(.appleSlices))
                == IngredientConversion.merge(.appleSlices, .appleSlices).map(Cell.converted))
    }

    @Test func differentIngredientsDoNotMerge() {
        #expect(MergeGame.merge(Self.legacy(4), Self.cell("vegetable-5")) == nil)
        #expect(MergeGame.merge(Self.cell("vegetable-5"), Self.cell("fruit-5")) == nil)
        #expect(MergeGame.merge(Self.legacy(5), Self.cell("vegetable-7")) == nil)
    }

    @Test func dragMergesAndClearsAdjacentScrap() {
        var board = Board()
        board[Self.pos(3, 3)] = Self.legacy(4)
        board[Self.pos(4, 3)] = Self.legacy(4)
        board[Self.pos(4, 4)] = .scrap
        var game = MergeGame(board: board, energy: Energy(now: Date(timeIntervalSince1970: 0)))
        let result = game.drag(from: Self.pos(3, 3), to: Self.pos(4, 3))
        guard case .merged(let into, let at, let cleared) = result else {
            Issue.record("합치기 실패: \(result)")
            return
        }
        #expect(into == Self.cell("vegetable-5"))
        #expect(at == Self.pos(4, 3))
        #expect(cleared == [Self.pos(4, 4)])
        #expect(game.board[Self.pos(3, 3)] == .empty)
        #expect(game.board[Self.pos(4, 4)] == .empty)
    }

    @Test func blockedLastStageDragSwapsInsteadOfMerging() {
        let carrot = Self.lastOpenVegetable
        var board = Board()
        board[Self.pos(3, 3)] = carrot
        board[Self.pos(4, 3)] = carrot
        var game = MergeGame(board: board, energy: Energy(now: Date(timeIntervalSince1970: 0)))
        #expect(game.drag(from: Self.pos(3, 3), to: Self.pos(4, 3)) == .swapped)
        #expect(game.board[Self.pos(3, 3)] == carrot && game.board[Self.pos(4, 3)] == carrot)
    }

    @Test func moonberryDragDiscoversLegacySix() {
        var board = Board()
        board[Self.pos(3, 3)] = Self.legacy(5)
        board[Self.pos(4, 3)] = Self.legacy(5)
        var game = MergeGame(board: board, energy: Energy(now: Date(timeIntervalSince1970: 0)))
        _ = game.drag(from: Self.pos(3, 3), to: Self.pos(4, 3))
        #expect(game.board[Self.pos(4, 3)] == Self.legacy(6))
        #expect(game.discovered.contains(Item(chain: .hydrofarm, level: 6)))
    }

    @Test func stuckBoardCountsOnlyRealMerges() {
        func fullBoard(_ a: Cell, _ b: Cell) -> Board {
            var board = Board()
            for position in BoardLayout.allPositions where board[position] == .empty { board[position] = .scrap }
            var placed = 0
            for position in BoardLayout.allPositions where board[position] == .scrap && placed < 2 {
                board[position] = placed == 0 ? a : b
                placed += 1
            }
            return board
        }
        let carrot = Self.lastOpenVegetable
        #expect(fullBoard(carrot, carrot).isStuck)
        let kale = Self.cell("vegetable-8")
        #expect(!fullBoard(kale, kale).isStuck)
        #expect(!fullBoard(Self.legacy(4), Self.legacy(4)).isStuck)
    }

    private static func roundTrip(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private static func quad(_ cell: Cell) -> MergeGame {
        var board = Board()
        for position in [pos(3, 3), pos(4, 3), pos(3, 4), pos(4, 4)] { board[position] = cell }
        return MergeGame(board: board, energy: Energy(now: Date(timeIntervalSince1970: 0)))
    }

    /// 첫 짝을 합치고 JSON 왕복한 뒤, 둘째 짝과 결과끼리 이어서 합친다.
    private static func play(_ start: Cell, first: Cell, second: Cell) throws {
        var game = quad(start)
        _ = game.drag(from: pos(3, 3), to: pos(4, 3))
        var restored = try roundTrip(game)
        #expect(restored.board == game.board)
        #expect(restored.discovered == game.discovered)
        #expect(restored.board[pos(4, 3)] == first)
        _ = restored.drag(from: pos(3, 4), to: pos(4, 4))
        #expect(restored.board[pos(4, 4)] == first)
        _ = restored.drag(from: pos(4, 3), to: pos(4, 4))
        #expect(restored.board[pos(4, 4)] == second)
        #expect(restored.board[pos(4, 3)] == .empty)
        if case .item(let item) = first { #expect(restored.discovered.contains(item)) }
        if case .item(let item) = second { #expect(restored.discovered.contains(item)) }
    }

    @Test func tomatoDragSurvivesJSONRoundTripAndKeepsMerging() throws {
        try Self.play(Self.legacy(4), first: Self.cell("vegetable-5"), second: Self.cell("vegetable-6"))
    }

    @Test func grapeDragDiscoversMoonberryAndKeepsMerging() throws {
        try Self.play(Self.cell("fruit-4"), first: Self.legacy(5), second: Self.legacy(6))
    }

    @Test func moonberryDragToLegacySixSurvivesRoundTripAndContinues() throws {
        try Self.play(Self.legacy(5), first: Self.legacy(6), second: Self.legacy(7))
    }

    @Test func carrotDragSurvivesJSONRoundTripAndKeepsMerging() throws {
        try Self.play(Self.cell("vegetable-7"), first: Self.cell("vegetable-8"), second: Self.cell("vegetable-9"))
    }

    @Test func lastStageSurvivesRoundTripAndStaysStuck() throws {
        let last = Self.lastOpenVegetable
        let restored = try Self.roundTrip(Self.quad(last))
        #expect(restored.board[Self.pos(3, 3)] == last)
        var game = restored
        #expect(game.drag(from: Self.pos(3, 3), to: Self.pos(4, 3)) == .swapped)
    }
}
