import Foundation
import Testing
@testable import MergeOrbitCore

struct KitchenBoardCellTests {
    private static let extendedLegacyLines: [(ItemChain, ProductionLine)] = [
        (.cometTank, .drink),
        (.sporeFarm, .mushroom),
        (.cargoDock, .cargoDock),
        (.plasma, .plasma),
        (.relic, .relic),
    ]

    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func pos(_ column: Int, _ row: Int) -> BoardPosition { BoardPosition(column: column, row: row) }

    private func kitchen(_ id: String) throws -> KitchenBoardItem {
        try #require(KitchenBoardItem(id: id), "\(id)")
    }

    private func game(energy: Int = 50, _ cells: [(BoardPosition, Cell)] = []) -> MergeGame {
        var board = Board.chapterOneStart()
        for (position, cell) in cells { board[position] = cell }
        return MergeGame(board: board, energy: Energy(current: energy, now: now))
    }

    // MARK: 대상 목록

    @Test func coversOnlyNewProductionAndNewResults() {
        let legacyIDs = Set(ProductionCatalog.legacyItems.values)
        #expect(KitchenBoardItem.productionItems.count == ProductionCatalog.entries.count - legacyIDs.count)
        #expect(KitchenBoardItem.productionItems.allSatisfy { !legacyIDs.contains($0.id) })

        let ids = KitchenBoardItem.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for item in KitchenBoardItem.all {
            #expect(KitchenBoardItem(id: item.id) == item)
            #expect(!item.displayName.isEmpty)
            #expect(item.displayName != item.id, "\(item.id)")
            #expect(!item.artKey.isEmpty)
        }
    }

    @Test func existingRepresentationsAreNeverDuplicated() {
        for processed in ProcessedItem.allCases {
            #expect(KitchenBoardItem(id: processed.rawValue) == nil, "\(processed)")
        }
        for converted in ConvertedIngredient.allCases {
            #expect(KitchenBoardItem(id: converted.rawValue) == nil, "\(converted)")
        }
        for id in ProductionCatalog.legacyItems.values {
            #expect(KitchenBoardItem(id: id) == nil, "\(id)")
        }
        // 이중 경로 버섯 수프는 기존 Item 대응을 유지한다.
        #expect(KitchenBoardItem(id: "mushroom-6") == nil)
        #expect(Cell(ingredientID: "mushroom-6") == .item(Item(chain: .sporeFarm, level: 6)))
        #expect(KitchenCatalog.recipe(forOutputID: "mushroom-6") != nil)
    }

    @Test func unknownAndAliasIDsAreRejected() {
        for id in ["", "dish-mixer-000", "dish-mixer-999", "fruit-13", "hydrofarm-2", "vegetable-2", "comet-tank-3", "Fruit-3 ", "fruit-03"] {
            #expect(KitchenBoardItem(id: id) == nil, "\(id)")
            #expect(Cell(ingredientID: id) == nil || id == "vegetable-2", "\(id)")
        }
    }

    // MARK: 저장

    @Test func roundTripsAsASingleID() throws {
        let item = try kitchen("dish-mixer-005")
        let data = try JSONEncoder().encode(Cell.kitchen(item))
        #expect(try JSONDecoder().decode(Cell.self, from: data) == .kitchen(item))
        #expect(try JSONDecoder().decode(KitchenBoardItem.self, from: JSONEncoder().encode(item)) == item)
        let text = try #require(String(data: JSONEncoder().encode(item), encoding: .utf8))
        #expect(text == "\"dish-mixer-005\"")
    }

    @Test func everyAllowedItemRoundTripsInABoardAndGame() throws {
        var board = Board()
        for (index, item) in KitchenBoardItem.all.prefix(63).enumerated() {
            board[pos(index % 7, index / 7)] = .kitchen(item)
        }
        #expect(try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board)) == board)
        let saved = MergeGame(board: board, energy: Energy(now: now))
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(saved))
        #expect(restored.board == board)
    }

    @Test func unknownIDIsRejectedOnDecode() throws {
        for id in ["dish-mixer-999", "tomato-berry-juice", "cheese", "vegetable-1", "mushroom-6", "drink-2", ""] {
            let data = Data(#"{"kitchen":{"_0":"\#(id)"}}"#.utf8)
            #expect(throws: DecodingError.self) { try JSONDecoder().decode(Cell.self, from: data) }
        }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(KitchenBoardItem.self, from: Data("7".utf8)) }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(KitchenBoardItem.self, from: Data(#""drink-3""#.utf8))
        }

        var board = Board()
        board[pos(1, 1)] = .kitchen(try kitchen("dish-mixer-005"))
        let saved = try #require(String(data: JSONEncoder().encode(board), encoding: .utf8))
        let tampered = saved.replacingOccurrences(of: "dish-mixer-005", with: "dish-mixer-999")
        #expect(tampered != saved)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Board.self, from: Data(tampered.utf8)) }
    }

    @Test func previousSavesStillDecode() throws {
        var board = Board.chapterOneStart()
        board[pos(3, 4)] = .item(Item(chain: .hydrofarm, level: 2))
        board[pos(2, 4)] = .converted(.cheese)
        let saved = MergeGame(board: board, energy: Energy(now: now))
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(saved))
        #expect(restored.board == board)
    }

    // MARK: 조회

    @Test func accessorsReuseCatalogs() throws {
        let apple = try kitchen("fruit-3")
        #expect(apple.displayName == "사과")
        #expect(apple.artKey == "fruit-3")
        #expect(apple.doubleTouchResult == .appleSlices)
        let grape = try kitchen("fruit-4")
        #expect(apple.mergedResult?.id == "fruit-4")
        #expect(apple.mergedCell == .kitchen(grape))

        let juice = try kitchen("dish-mixer-005")
        #expect(juice.displayName == "사과 주스")
        #expect(juice.artKey == "dish-mixer-005")
        #expect(juice.mergedResult == nil)
        #expect(juice.mergedCell == nil)
        #expect(juice.doubleTouchResult == nil)
    }

    @Test func mergedResultCrossesIntoLegacyItemWhenMapped() throws {
        // fruit-4 다음 fruit-5는 기존 수경 농장 5단계와 명시 대응되어 .kitchen이 아니라 .item이 된다.
        let grape = try kitchen("fruit-4")
        #expect(grape.mergedResult?.id == "fruit-5")
        #expect(grape.mergedCell == .item(Item(chain: .hydrofarm, level: 5)))
        var g = game(energy: 50, [(pos(3, 4), .kitchen(grape)), (pos(4, 4), .kitchen(grape))])
        _ = g.drag(from: pos(3, 4), to: pos(4, 4))
        #expect(g.board[pos(4, 4)] == .item(Item(chain: .hydrofarm, level: 5)))
        #expect(g.board[pos(3, 4)] == .empty)
    }

    @Test func maxLevelHasNoMerge() throws {
        let top = try kitchen("fruit-12")
        #expect(top.mergedResult == nil)
        #expect(MergeGame.merge(.kitchen(top), .kitchen(top)) == nil)
    }

    @Test(arguments: KitchenBoardCellTests.extendedLegacyLines)
    func mergesAcrossTheLegacyBoundaryAndSurvivesSaving(chain: ItemChain, line: ProductionLine) throws {
        try #require(chain.maximumLevel == 8)
        for level in 1..<8 {
            let cell = Cell.item(Item(chain: chain, level: level))
            #expect(MergeGame.merge(cell, cell) == .item(Item(chain: chain, level: level + 1)))
        }

        let source = pos(3, 4)
        let target = pos(4, 4)
        let stored = pos(5, 4)
        let legacy = Item(chain: chain, level: 8)
        var input = Cell.item(legacy)
        for level in 9...12 {
            let output = Cell.kitchen(try kitchen("\(line.rawValue)-\(level)"))
            var g = game([(source, input), (target, input), (stored, .item(legacy))])
            #expect(g.store(from: stored) == .success)
            g = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(g))
            #expect(g.drag(from: source, to: target) == .merged(into: output, at: target, clearedScrap: []))
            #expect(g.board[source] == .empty)
            #expect(g.board[target] == output)
            #expect(g.discovered.isEmpty)

            let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(g))
            #expect(restored.board == g.board)
            #expect(restored.storage == [legacy])
            try #require(restored.board[target] == output)
            input = restored.board[target]
        }

        #expect(MergeGame.merge(input, input) == nil)
        var terminal = game([(source, input), (target, input)])
        let before = terminal.board
        #expect(terminal.drag(from: source, to: target) == .swapped)
        #expect(terminal.board == before)
    }

    @Test(arguments: [(ItemChain.cargoDock, "cargo-dock-8"), (.plasma, "plasma-8"), (.relic, "relic-8")])
    func extendedLineKeepsLegacyCatalogAndOrderIdentity(chain: ItemChain, key: String) throws {
        let source = pos(3, 4)
        let target = pos(4, 4)
        let spare = pos(5, 4)
        let previous = Cell.item(Item(chain: chain, level: 7))
        let legacy = Item(chain: chain, level: 8)
        let legacyCell = Cell.item(legacy)
        #expect(legacy.assetName == key)
        #expect(ProductionCatalog.id(forLegacy: legacy) == key)
        #expect(ProductionCatalog.entry(id: key)?.artKey == key)
        #expect(Cell(ingredientID: key) == legacyCell)

        let order = SupplyOrder(id: 1, item: legacy, isDaily: false, freeReplacementAt: now)
        let restoredOrder = try JSONDecoder().decode(SupplyOrder.self, from: JSONEncoder().encode(order))
        #expect(restoredOrder.requiredCells == [legacyCell])

        var g = game([(source, previous), (target, previous), (spare, legacyCell)])
        #expect(g.drag(from: source, to: target) == .merged(into: legacyCell, at: target, clearedScrap: []))
        #expect(restoredOrder.isReady(on: g.board))
        let next = Cell.kitchen(try kitchen("\(chain.rawValue)-9"))
        #expect(g.drag(from: spare, to: target) == .merged(into: next, at: target, clearedScrap: []))

        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(g))
        #expect(restored.board[target] == next)
        #expect(restored.discovered == [legacy])
        #expect(!restoredOrder.isReady(on: restored.board))
    }

    @Test(arguments: KitchenBoardCellTests.extendedLegacyLines)
    func fullBoardRecognizesOnlyMergeablePairs(chain: ItemChain, line: ProductionLine) throws {
        try #require(chain.maximumLevel == 8)
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        let source = pos(0, 0)
        let target = pos(1, 0)
        let legacy = Cell.item(Item(chain: chain, level: 8))
        let next = Cell.kitchen(try kitchen("\(line.rawValue)-9"))
        let terminal = Cell.kitchen(try kitchen("\(line.rawValue)-12"))
        board[source] = legacy
        board[target] = next
        #expect(board.isStuck)
        board[target] = legacy
        #expect(!board.isStuck)
        board[source] = next
        board[target] = next
        #expect(!board.isStuck)
        board[source] = terminal
        board[target] = terminal
        #expect(board.isStuck)
    }

    @Test func resolverGivesExactlyOneCellPerRecipeIngredient() throws {
        let apple = try kitchen("fruit-3")
        let carrot = try kitchen("vegetable-7")
        #expect(Cell(ingredientID: "fruit-3") == .kitchen(apple))
        #expect(Cell(ingredientID: "vegetable-7") == .kitchen(carrot))
        #expect(Cell(ingredientID: "drink-1") == .item(Item(chain: .cometTank, level: 1)))
        #expect(Cell(ingredientID: "beet") == .converted(.beet))
        #expect(Cell(ingredientID: "sprout-smoothie") == .processed(.sproutSmoothie))
        for recipe in KitchenCatalog.recipes {
            for id in recipe.inputIDs {
                #expect(Cell(ingredientID: id) != nil, "\(recipe.outputID) ← \(id)")
            }
        }
        for item in KitchenBoardItem.all {
            #expect(Cell(ingredientID: item.id) == .kitchen(item), "\(item.id)")
        }
    }

    // MARK: 중점 조합: 사과·당근·ABC 주스와 스무디

    @Test func appleCarrotAndABCRecipesUseRepresentableCells() throws {
        let juices = [("dish-mixer-005", "사과 주스"), ("dish-mixer-021", "ABC 주스"), ("dish-mixer-028", "당근 망고 주스")]
        let smoothies = [
            ("dish-mixer-006", "사과 스무디"), ("dish-mixer-022", "ABC 스무디"),
            ("dish-mixer-029", "당근 망고 스무디"), ("dish-mixer-025", "토마토 베리 스무디"),
        ]
        for (id, name) in juices + smoothies {
            let item = try kitchen(id)
            #expect(item.displayName == name)
            #expect(item.recipe?.outputID == id)
            #expect(item.recipe?.inputIDs.allSatisfy { Cell(ingredientID: $0) != nil } == true, "\(id)")
        }
        // 기존 가공품과 같은 ID는 새 칸으로 만들 수 없다: 새싹 스무디·토마토 베리 주스.
        #expect(KitchenBoardItem(id: "sprout-smoothie") == nil)
        #expect(KitchenBoardItem(id: "tomato-berry-juice") == nil)
        // ABC 입력: 사과(.kitchen) + 비트(.converted) + 당근(.kitchen).
        let abc = try #require(KitchenCatalog.recipe(forOutputID: "dish-mixer-021"))
        let cells = abc.inputIDs.compactMap(Cell.init(ingredientID:))
        #expect(cells.contains(.converted(.beet)))
        let apple = try kitchen("fruit-3")
        let carrot = try kitchen("vegetable-7")
        #expect(cells.contains(.kitchen(apple)))
        #expect(cells.contains(.kitchen(carrot)))
    }

    // MARK: 조작

    @Test(arguments: [ProductionLine.iceCream, .dumpling, .dough, .noodle], 1...12)
    func restoredKitchenPairsMergeByDragThroughLevelTwelve(line: ProductionLine, level: Int) throws {
        let source = pos(3, 4)
        let target = pos(4, 4)
        let id = "\(line.rawValue)-\(level)"
        let cell = Cell.kitchen(try kitchen(id))
        let saved = game([(source, cell), (target, cell)])
        var restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(saved))
        #expect(restored.board == saved.board, "\(id)")

        let result = restored.drag(from: source, to: target)
        if level == 12 {
            #expect(result == .swapped)
            #expect(restored.board == saved.board)
        } else {
            let next = Cell.kitchen(try kitchen("\(line.rawValue)-\(level + 1)"))
            #expect(result == .merged(into: next, at: target, clearedScrap: []), "\(id)")
            #expect(restored.board[source] == .empty, "\(id)")
            #expect(restored.board[target] == next, "\(id)")
        }
    }

    @Test func differentProductionLinesSwapAtTheSameLevelInBothDirections() throws {
        let source = pos(3, 4)
        let target = pos(4, 4)
        let pairs: [(Cell, Cell)] = [
            (.kitchen(try kitchen("icecream-8")), .item(Item(chain: .cometTank, level: 8))),
            (.kitchen(try kitchen("icecream-9")), .kitchen(try kitchen("drink-9"))),
            (.kitchen(try kitchen("dumpling-8")), .item(Item(chain: .sporeFarm, level: 8))),
            (.kitchen(try kitchen("dumpling-9")), .kitchen(try kitchen("mushroom-9"))),
        ]
        for (first, second) in pairs {
            var g = game([(source, first), (target, second)])
            let before = g.board
            #expect(g.drag(from: source, to: target) == .swapped)
            #expect(g.board[source] == second)
            #expect(g.board[target] == first)
            #expect(g.drag(from: source, to: target) == .swapped)
            #expect(g.board == before)
        }
    }

    @Test(arguments: 1...12)
    func doughAndNoodleSwapAtTheSameLevelInBothDirections(level: Int) throws {
        let source = pos(3, 4)
        let target = pos(4, 4)
        let dough = Cell.kitchen(try kitchen("dough-\(level)"))
        let noodle = Cell.kitchen(try kitchen("noodle-\(level)"))
        var g = game([(source, dough), (target, noodle)])
        let before = g.board
        #expect(g.drag(from: source, to: target) == .swapped)
        #expect(g.board[source] == noodle)
        #expect(g.board[target] == dough)
        #expect(g.drag(from: source, to: target) == .swapped)
        #expect(g.board == before)
    }

    @Test func isMovableAndMovesToEmptyCell() throws {
        let cell = Cell.kitchen(try kitchen("vegetable-7"))
        #expect(cell.isMovable)
        var g = game(energy: 50, [(pos(3, 4), cell)])
        #expect(g.drag(from: pos(3, 4), to: pos(4, 4)) == .moved)
        #expect(g.board[pos(4, 4)] == cell)
        #expect(g.board[pos(3, 4)] == .empty)
    }

    @Test func swapsWithOtherCellsAndNeverOntoScrap() throws {
        let cell = Cell.kitchen(try kitchen("fruit-3"))
        let other = Cell.kitchen(try kitchen("vegetable-7"))
        let scrapSpot = pos(0, 0)
        var g = game(energy: 50, [(pos(3, 4), cell), (pos(4, 4), other), (pos(5, 4), .converted(.cheese))])
        #expect(g.drag(from: pos(3, 4), to: pos(4, 4)) == .swapped)
        #expect(g.board[pos(3, 4)] == other && g.board[pos(4, 4)] == cell)
        #expect(g.drag(from: pos(4, 4), to: pos(5, 4)) == .swapped)
        #expect(g.board[pos(5, 4)] == cell && g.board[pos(4, 4)] == .converted(.cheese))
        #expect(g.board[scrapSpot] == .scrap)
        #expect(g.drag(from: pos(5, 4), to: scrapSpot) == .none)
        #expect(g.board[pos(5, 4)] == cell)
    }

    @Test func identicalProductionItemsMerge() throws {
        let corn = try kitchen("vegetable-5")
        let next = try kitchen("vegetable-6")
        var g = game(energy: 50, [(pos(3, 3), .kitchen(corn)), (pos(3, 4), .kitchen(corn))])
        let result = g.drag(from: pos(3, 3), to: pos(3, 4))
        guard case .merged(let into, let at, _) = result else {
            Issue.record("합치기 실패: \(result)")
            return
        }
        #expect(into == .kitchen(next))
        #expect(at == pos(3, 4))
        #expect(g.board[pos(3, 3)] == .empty)
        #expect(g.board.count(of: corn) == 0)
        #expect(g.board.count(of: next) == 1)
    }

    @Test func differentOrCookedItemsDoNotMerge() throws {
        let a = Cell.kitchen(try kitchen("fruit-3"))
        let b = Cell.kitchen(try kitchen("vegetable-7"))
        #expect(MergeGame.merge(a, b) == nil)
        let juice = Cell.kitchen(try kitchen("dish-mixer-005"))
        #expect(MergeGame.merge(juice, juice) == nil)
        #expect(MergeGame.merge(a, .converted(.appleSlices)) == nil)
        #expect(MergeGame.merge(a, .item(Item(chain: .hydrofarm, level: 5))) == nil)
    }

    @Test func countsPerItemAndStuckDetection() throws {
        let apple = try kitchen("fruit-3")
        let juice = try kitchen("dish-mixer-005")
        var board = Board()
        board[pos(0, 0)] = .kitchen(apple)
        board[pos(1, 0)] = .kitchen(apple)
        board[pos(2, 0)] = .kitchen(juice)
        #expect(board.count(of: apple) == 2)
        #expect(board.count(of: juice) == 1)
        #expect(board.emptyCount == 63 - 3)

        // 가득 찬 보드: 서로 다른 요리 결과만 있으면 막힘, 같은 생산품 쌍이 있으면 막히지 않는다.
        var full = Board()
        let dishes = KitchenBoardItem.resultItems
        for index in 0..<63 { full[pos(index % 7, index / 7)] = .kitchen(dishes[index]) }
        #expect(full.isStuck)
        full[pos(0, 0)] = .kitchen(apple)
        full[pos(1, 0)] = .kitchen(apple)
        #expect(!full.isStuck)
    }

    @Test func sortBoardKeepsEveryKitchenCellAndFixedCells() throws {
        let apple = try kitchen("fruit-3")
        let juice = try kitchen("dish-mixer-005")
        let carrot = try kitchen("vegetable-7")
        let items: [Cell] = [
            .kitchen(apple), .kitchen(juice), .kitchen(apple), .item(Item(chain: .miner, level: 1)),
            .converted(.cheese), .kitchen(carrot),
        ]
        var cells = items.enumerated().map { (pos(($0.offset * 2) % 7, 8 - $0.offset / 4), $0.element) }
        cells.append((pos(0, 6), .empty))
        var g = game(energy: 50, cells)
        let before = g.board
        g.sortBoard()
        for position in BoardLayout.allPositions {
            switch before[position] {
            case .scrap, .generator, .special: #expect(g.board[position] == before[position])
            default: break
            }
        }
        #expect(g.board.count(of: apple) == 2)
        #expect(g.board.count(of: juice) == 1)
        #expect(g.board.count(of: carrot) == 1)
        #expect(g.board.count(of: .cheese) == 1)
        #expect(g.board.emptyCount == before.emptyCount)
    }

    // MARK: 더블 터치

    @Test func onlyConvertibleProductionItemsConvert() throws {
        let expected: [(String, ConvertedIngredient)] = [
            ("drink-3", .whippedCream), ("meat-3", .groundBeef),
            ("vegetable-5", .cornKernels), ("fruit-3", .appleSlices),
        ]
        for (id, result) in expected {
            let cell = try #require(Cell(ingredientID: id))
            #expect(cell.doubleTouchResult == result, "\(id)")
            var g = game(energy: 10, [(pos(3, 4), cell)])
            #expect(g.doubleTouch(at: pos(3, 4), expected: cell, now: now)
                == .converted(from: cell, to: result, at: pos(3, 4)), "\(id)")
            #expect(g.board[pos(3, 4)] == .converted(result))
            #expect(g.energy.current == 9)
        }
        // 변환 대상이 아닌 생산품·조합 결과·합친 가공 재료는 에너지도 보드도 그대로.
        var others: [Cell] = []
        for id in ["fruit-4", "vegetable-7", "dish-mixer-005", "dish-mixer-006", "dish-mixer-021"] {
            others.append(.kitchen(try kitchen(id)))
        }
        for cell in others {
            #expect(cell.doubleTouchResult == nil)
            var g = game(energy: 10, [(pos(3, 4), cell)])
            #expect(g.doubleTouch(at: pos(3, 4), expected: cell, now: now) == .notConvertible)
            #expect(g.board[pos(3, 4)] == cell)
            #expect(g.energy.current == 10)
        }
    }

    @Test func doubleTouchRejectsStaleAndLowEnergyForKitchenCells() throws {
        let apple = Cell.kitchen(try kitchen("fruit-3"))
        var g = game(energy: 0, [(pos(3, 4), apple)])
        #expect(g.doubleTouch(at: pos(3, 4), expected: apple, now: now) == .notEnoughEnergy)
        #expect(g.board[pos(3, 4)] == apple)
        #expect(g.doubleTouch(at: pos(3, 4), expected: .converted(.appleSlices), now: now) == .staleInput)
    }

    @Test func legacyDoubleTouchStillWorks() {
        let sprout = Cell.item(Item(chain: .hydrofarm, level: 2))
        #expect(sprout.doubleTouchResult == .beetSprout)
        #expect(Cell.item(Item(chain: .cometTank, level: 2)).doubleTouchResult == nil)
        #expect(Cell.item(Item(chain: .cometTank, level: 3)).doubleTouchResult == .whippedCream)
    }
}
