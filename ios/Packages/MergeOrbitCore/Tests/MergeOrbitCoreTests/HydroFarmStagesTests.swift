import Testing
@testable import MergeOrbitCore

struct HydroFarmStagesTests {
    private static func keys(_ line: ProductionLine, _ levels: ClosedRange<Int>) -> Set<String> {
        Set(levels.compactMap { ProductionCatalog.entry(id: "\(line.rawValue)-\($0)")?.artKey })
    }

    private static let sevenFive = keys(.vegetable, 1...7).union(keys(.fruit, 1...5))
    private static let all = keys(.vegetable, 1...12).union(keys(.fruit, 1...12))

    private static func cell(_ id: String) -> Cell { Cell(ingredientID: id)! }

    @Test func legacyArtKeysAreReused() {
        let keys = Self.sevenFive
        #expect(keys.contains(Item(chain: .hydrofarm, level: 1).assetName))
        #expect(keys.contains(Item(chain: .hydrofarm, level: 5).assetName))
        #expect(keys.contains("vegetable-5"))
        #expect(!keys.contains("fruit-6"))
    }

    @Test func vegetableSevenFruitFiveOpenStages() {
        let veg = HydroFarmStages.entries(line: .vegetable, availableArtKeys: Self.sevenFive)
        let fruit = HydroFarmStages.entries(line: .fruit, availableArtKeys: Self.sevenFive)
        #expect(veg.map(\.level) == Array(1...7))
        #expect(fruit.map(\.level) == Array(1...5))
        #expect(veg.allSatisfy { $0.line == .vegetable })
        #expect(fruit.allSatisfy { $0.line == .fruit })
    }

    @Test func tomatoMergesToCornAndGrapeToMoonberry() {
        let keys = Self.sevenFive
        let tomato = Cell.item(Item(chain: .hydrofarm, level: 4))
        #expect(HydroFarmStages.mergedCell(of: tomato, availableArtKeys: keys) == Self.cell("vegetable-5"))
        #expect(HydroFarmStages.mergeOutcome(tomato, tomato, availableArtKeys: keys)
                == .merged(Self.cell("vegetable-5")))
        let grape = Self.cell("fruit-4")
        #expect(HydroFarmStages.mergedCell(of: grape, availableArtKeys: keys)
                == .item(Item(chain: .hydrofarm, level: 5)))
    }

    @Test func unopenedNextStageIsNil() {
        let keys = Self.sevenFive
        #expect(HydroFarmStages.mergedCell(of: Self.cell("vegetable-7"), availableArtKeys: keys) == nil)
        #expect(HydroFarmStages.mergedCell(of: Self.cell("fruit-5"), availableArtKeys: keys) == nil)
        #expect(HydroFarmStages.mergeOutcome(Self.cell("fruit-5"), Self.cell("fruit-5"), availableArtKeys: keys)
                == .blocked)
    }

    @Test func missingKeysAndMiddleGap() {
        #expect(HydroFarmStages.entries(line: .vegetable, availableArtKeys: []).isEmpty)
        var keys = Self.all
        keys.remove("vegetable-6")
        let veg = HydroFarmStages.validation(line: .vegetable, availableArtKeys: keys)
        #expect(veg.openCount == 5)
        #expect(veg.missingLevels == [6])
        #expect(veg.strandedLevels == Array(7...12))
        #expect(veg.hasGap && !veg.isComplete)
        #expect(HydroFarmStages.mergedCell(of: Self.cell("vegetable-5"), availableArtKeys: keys) == nil)
        #expect(HydroFarmStages.mergedCell(of: Self.cell("vegetable-8"), availableArtKeys: keys) == nil)
        let fruit = HydroFarmStages.validation(line: .fruit, availableArtKeys: keys)
        #expect(fruit.isComplete && !fruit.hasGap)
    }

    @Test func fullTwelveStages() {
        for line in HydroFarmStages.lines {
            let entries = HydroFarmStages.entries(line: line, availableArtKeys: Self.all)
            #expect(entries.map(\.level) == Array(1...12))
            let last = entries[11]
            #expect(HydroFarmStages.mergedCell(of: last, availableArtKeys: Self.all) == nil)
            for entry in entries.dropLast() {
                #expect(HydroFarmStages.mergedCell(of: entry, availableArtKeys: Self.all)
                        == Cell(ingredientID: entry.mergedID!))
            }
        }
        let validations = HydroFarmStages.validations(availableArtKeys: Self.all)
        let allComplete = validations.allSatisfy(\.isComplete)
        #expect(allComplete)
    }

    @Test func nonHydroLinesHaveNoEntries() {
        #expect(HydroFarmStages.entries(line: .drink, availableArtKeys: Self.all).isEmpty)
    }

    @Test func legacySixToEightAreFruitStagesAndNonHydroDelegates() {
        let keys = Self.all
        for level in 6...8 {
            let cell = Cell.item(Item(chain: .hydrofarm, level: level))
            #expect(HydroFarmStages.entry(of: cell)?.id == "fruit-\(level)")
            #expect(!HydroFarmStages.classify(cell).delegatesToLegacy)
            // 합치기 결과는 7·8이면 기존 `.item`, 9부터는 `.kitchen`이다(이중 표현 없음).
            let expected = Cell(ingredientID: "fruit-\(level + 1)")
            #expect(HydroFarmStages.mergedCell(of: cell, availableArtKeys: keys) == expected)
            #expect(HydroFarmStages.mergeOutcome(cell, cell, availableArtKeys: keys) == .merged(expected!))
        }
        let mushroom = Cell.item(Item(chain: .sporeFarm, level: 2))
        #expect(HydroFarmStages.classify(mushroom) == .notTarget)
        #expect(HydroFarmStages.classify(.empty) == .notTarget)
        #expect(HydroFarmStages.classify(Self.cell("drink-3")) == .notTarget)
        #expect(HydroFarmStages.mergeOutcome(mushroom, mushroom, availableArtKeys: keys) == .notApplicable)
    }

    @Test func differentItemsAreNotApplicable() {
        let a = Self.cell("vegetable-3"), b = Self.cell("fruit-3")
        #expect(HydroFarmStages.mergeOutcome(a, b, availableArtKeys: Self.all) == .notApplicable)
        #expect(HydroFarmStages.mergeOutcome(a, Self.cell("vegetable-4"), availableArtKeys: Self.all)
                == .notApplicable)
    }

    @Test func classifyMapsLegacyAndKitchenCells() {
        #expect(HydroFarmStages.entry(of: .item(Item(chain: .hydrofarm, level: 5)))?.id == "fruit-5")
        #expect(HydroFarmStages.entry(of: .item(Item(chain: .hydrofarm, level: 4)))?.id == "vegetable-4")
        #expect(HydroFarmStages.entry(of: Self.cell("fruit-12"))?.id == "fruit-12")
        #expect(HydroFarmStages.entry(of: .item(Item(chain: .hydrofarm, level: 8)))?.id == "fruit-8")
    }
}
