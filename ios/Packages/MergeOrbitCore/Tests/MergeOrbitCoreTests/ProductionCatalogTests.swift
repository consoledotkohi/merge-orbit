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
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .cometTank, level: 3)) == "drink-2")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 5)) == "fruit-5")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .cometTank, level: 1)) == "drink-1")
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .hydrofarm, level: 4)) == "vegetable-4")
        #expect(ProductionCatalog.legacyItem(forID: "drink-3") == nil)
        #expect(ProductionCatalog.legacyItem(forID: "vegetable-5") == nil)
    }

    @Test func unmatchedLegacyItemsReturnNil() {
        let unmatched: [Item] = [
            Item(chain: .cometTank, level: 2), Item(chain: .cometTank, level: 6),
            Item(chain: .cometTank, level: 7), Item(chain: .cometTank, level: 8),
            Item(chain: .hydrofarm, level: 6), Item(chain: .hydrofarm, level: 7),
            Item(chain: .hydrofarm, level: 8),
        ] + (1...8).map { Item(chain: .miner, level: $0) }
          + (1...5).map { Item(chain: .starlight, level: $0) }
        for item in unmatched {
            #expect(ProductionCatalog.id(forLegacy: item) == nil)
        }
    }

    @Test func legacyMappingIsInjectiveAndKeepsNames() {
        #expect(Set(ProductionCatalog.legacyItems.values).count == ProductionCatalog.legacyItems.count)
        for (item, id) in ProductionCatalog.legacyItems {
            #expect(ProductionCatalog.namesByID[id] == item.name, "\(item.assetName) -> \(id)")
            #expect(ProductionCatalog.legacyItem(forID: id) == item)
        }
        #expect(ProductionCatalog.legacyItems.count == 41)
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
    }

    @Test func existingChainsAreUntouched() {
        #expect(ItemChain.hydrofarm.maximumLevel == 8)
        #expect(ItemChain.cometTank.maximumLevel == 8)
        #expect(ItemChain.allCases.count == 7)
    }
}
