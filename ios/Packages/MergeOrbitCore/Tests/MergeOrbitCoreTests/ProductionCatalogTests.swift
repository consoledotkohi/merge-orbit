import Foundation
import Testing
@testable import MergeOrbitCore

struct ProductionCatalogTests {
    @Test func catalogHas13LinesTwelveLevelsAnd156Entries() {
        #expect(ProductionLine.allCases.count == 13)
        #expect(ProductionLine.maximumLevel == 12)
        for line in ProductionLine.allCases {
            #expect(line.itemNames.count == 12)
        }
        #expect(ProductionCatalog.entries.count == 156)
        #expect(ProductionCatalog.namesByID.count == 156)
        #expect(Set(ProductionCatalog.entries.map(\.id)).count == 156)
    }

    @Test func eightProducersOwnTheThirteenLines() {
        let producers = Set(ProductionLine.allCases.map(\.generatorName))
        #expect(producers == ["별빛 목장", "수경 농장", "얼음 혜성 탱크", "포자 농장",
                              "별가루 제분소", "화물 도크", "플라즈마 발전기", "유물 발굴기"])
    }

    @Test func namesAreNonEmptyAndUniqueWithinLine() {
        for line in ProductionLine.allCases {
            #expect(line.itemNames.allSatisfy { !$0.isEmpty })
            #expect(Set(line.itemNames).count == 12)
        }
        #expect(ProductionCatalog.namesByID["poultry-1"] == "계란")
        #expect(ProductionCatalog.namesByID["relic-12"] == "최초의 워프 열쇠")
        #expect(ProductionCatalog.namesByID["drink-2"] == "물병")
        #expect(ProductionCatalog.namesByID["fruit-5"] == "달빛 베리")
    }

    @Test func twelveStageMergeChainEndsAtCap() {
        for line in ProductionLine.allCases {
            for level in 1...12 {
                let entry = ProductionCatalog.entry(id: "\(line.rawValue)-\(level)")
                #expect(entry != nil)
                if level < 12 {
                    #expect(entry?.mergedID == "\(line.rawValue)-\(level + 1)")
                    #expect(entry?.isMaxLevel == false)
                } else {
                    #expect(entry?.mergedID == nil)
                    #expect(entry?.isMaxLevel == true)
                }
            }
        }
    }

    @Test func explicitLegacyMappingsAvoidNumericOverwrite() {
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 5)) == "fruit-5")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 4)) == "vegetable-4")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 6)) == "fruit-6")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 7)) == "fruit-7")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 8)) == "fruit-8")
        #expect(ProductionCatalog.legacyItem(forID: "fruit-9") == nil)
        #expect(ProductionCatalog.legacyItem(forID: "vegetable-5") == nil)
    }

    @Test func unmatchedLegacyItemsReturnNil() {
        let unmatched = (1...8).map { Item(chain: .miner, level: $0) }
            + (1...5).map { Item(chain: .starlight, level: $0) }
        for item in unmatched {
            #expect(ProductionCatalog.id(forLegacy: item) == nil)
        }
    }

    @Test func cometDrinksUseOneItemPerSavedLevelThroughEight() throws {
        let names = ["얼음조각", "물병", "우유", "혜성 주스", "오로라 소다", "무지개 에이드", "성운 펀치", "은하수 칵테일"]
        let art = ["comet-tank-1", "comet-tank-3", "drink-3", "comet-tank-4", "comet-tank-5",
                   "drink-6", "drink-7", "drink-8"]
        for level in 1...8 {
            let item = Item(chain: .cometTank, level: level)
            let id = "drink-\(level)"
            let cell = Cell.item(item)
            #expect(ProductionCatalog.id(forLegacy: item) == id)
            #expect(ProductionCatalog.legacyItem(forID: id) == item)
            #expect(item.name == names[level - 1])
            #expect(item.assetName == art[level - 1])
            #expect(Cell(ingredientID: id) == cell)
            #expect(KitchenBoardItem(id: id) == nil)
            let mergedCell = try #require(Cell(ingredientID: "drink-\(level + 1)"))
            #expect(MergeGame.merge(cell, cell) == mergedCell)
        }
        #expect(Item(chain: .cometTank, level: 8).merged == nil)
        #expect(ProductionCatalog.legacyItem(forID: "drink-9") == nil)
    }

    @Test func legacyMappingIsInjectiveAndKeepsNames() {
        #expect(Set(ProductionCatalog.legacyItems.values).count == ProductionCatalog.legacyItems.count)
        for (item, id) in ProductionCatalog.legacyItems {
            #expect(ProductionCatalog.namesByID[id] == item.name, "\(item.assetName) -> \(id)")
            #expect(ProductionCatalog.legacyItem(forID: id) == item)
        }
        #expect(ProductionCatalog.legacyItems.count == 48)
    }

    @Test func artKeyReusesExistingAssetsOnlyForMappedItems() {
        for entry in ProductionCatalog.entries {
            if let legacy = entry.legacyItem {
                #expect(entry.artKey == legacy.assetName)
                #expect(legacy.chain.itemNames[legacy.level - 1] == entry.name)
            } else {
                #expect(entry.artKey == entry.id)
            }
        }
        #expect(ProductionCatalog.entry(id: "drink-2")?.artKey == "comet-tank-3")
        #expect(ProductionCatalog.entry(id: "fruit-5")?.artKey == "hydrofarm-5")
        #expect(ProductionCatalog.entry(id: "poultry-1")?.artKey == "poultry-1")
        // 수경 6~8은 과일 6~8 원화를 쓰고, 이름도 카탈로그와 같다.
        #expect((6...8).map { Item(chain: .hydrofarm, level: $0).assetName } == ["fruit-6", "fruit-7", "fruit-8"])
        #expect((6...8).map { Item(chain: .hydrofarm, level: $0).name } == ["망고", "고리별 멜론", "별빛 파인애플"])
        #expect((1...5).map { Item(chain: .hydrofarm, level: $0).assetName }
                == ["hydrofarm-1", "hydrofarm-2", "hydrofarm-3", "hydrofarm-4", "hydrofarm-5"])
        #expect((6...8).allSatisfy { ProductionCatalog.entry(id: "fruit-\($0)")?.artKey == "fruit-\($0)" })
    }

    @Test func existingChainsAreUntouched() {
        #expect(ItemChain.hydrofarm.maximumLevel == 8)
        #expect(ItemChain.cometTank.maximumLevel == 8)
        #expect(ItemChain.allCases.count == 7)
    }
}
