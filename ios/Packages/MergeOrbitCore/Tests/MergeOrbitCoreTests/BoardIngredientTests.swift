import Testing
@testable import MergeOrbitCore

struct BoardIngredientTests {
    @Test func coversAll165WithUniqueStableIDs() {
        #expect(BoardIngredient.all.count == 165)
        #expect(Set(BoardIngredient.all.map(\.id)).count == 165)
        #expect(Set(BoardIngredient.all.map(\.artKey)).count == 165)
        #expect(BoardIngredient.all.filter { if case .production = $0 { true } else { false } }.count == 156)
    }

    @Test func everyIngredientRoundTripsAndHasNames() {
        for item in BoardIngredient.all {
            #expect(BoardIngredient(key: item.id) == item)
            #expect(!item.displayName.isEmpty)
            #expect(!item.artKey.isEmpty)
        }
    }

    @Test func namesAndArtKeysComeFromExistingAPIs() {
        for entry in ProductionCatalog.entries {
            let item = BoardIngredient(key: entry.id)
            #expect(item?.displayName == entry.name)
            #expect(item?.artKey == entry.artKey)
        }
        for converted in ConvertedIngredient.allCases {
            let item = BoardIngredient(key: converted.rawValue)
            #expect(item?.displayName == converted.displayName)
            #expect(item?.artKey == converted.rawValue)
        }
    }

    @Test func legacyKeysSameAsMappedIDResolveAsCanonicalID() {
        var count = 0
        for (legacy, mappedID) in ProductionCatalog.legacyItems where legacy.assetName == mappedID {
            #expect(BoardIngredient(key: legacy.assetName)?.id == mappedID, "\(mappedID)")
            count += 1
        }
        // 기존 24키 + 수경 6~8이 fruit-6~8로 같아진 3키.
        #expect(count == 27)
        for level in 6...8 {
            let item = Item(chain: .hydrofarm, level: level)
            #expect(item.assetName == "fruit-\(level)", "\(level)")
            #expect(ProductionCatalog.id(forLegacy: item) == "fruit-\(level)", "\(level)")
            #expect(BoardIngredient(key: "fruit-\(level)")?.id == "fruit-\(level)", "\(level)")
        }
        for chain in ["cargo-dock", "plasma", "relic"] {
            for level in 1...8 { #expect(BoardIngredient(key: "\(chain)-\(level)") != nil) }
            // 9~12단계는 기존 키가 없는 신규 정식 ID다.
            for level in 9...12 {
                let key = "\(chain)-\(level)"
                #expect(BoardIngredient(key: key)?.id == key, "\(key)")
            }
        }
    }

    @Test func onlySproutNormalizesAmongDifferingLegacyKeys() {
        #expect(BoardIngredient(key: "hydrofarm-2")?.id == "vegetable-2")
        #expect(BoardIngredient(key: "hydrofarm-2")?.displayName == "새싹")
        for (legacy, mappedID) in ProductionCatalog.legacyItems
        where legacy.assetName != mappedID && legacy.assetName != "hydrofarm-2" {
            #expect(BoardIngredient(key: legacy.assetName) == nil, "\(legacy.assetName)")
        }
        for key in ["", " vegetable-2", "Vegetable-2", "vegetable-0", "vegetable-13", "unknown", "hydrofarm-2 ",
                    "cargo-dock-13", "plasma-0", "relic-13"] {
            #expect(BoardIngredient(key: key) == nil, "\(key)")
        }
    }

    @Test func legacyBottleIsExplicitMappingNotMilk() throws {
        #expect(BoardIngredient(key: "comet-tank-3") == nil)
        #expect(ProductionCatalog.id(forLegacy: Item(chain: .cometTank, level: 3)) == "drink-2")
        let bottle = try #require(BoardIngredient(key: "drink-2"))
        let milk = try #require(BoardIngredient(key: "drink-3"))
        #expect(bottle.displayName == "물병")
        #expect(bottle.artKey == "comet-tank-3")
        #expect(bottle.doubleTouchResult == nil)
        #expect(milk.displayName == "우유")
        #expect(milk.doubleTouchResult?.id == "whipped-cream")
        #expect(bottle != milk)
        #expect(bottle.merged(with: milk) == nil)
    }

    @Test func productionMergeFollowsCatalogAndStopsAtLevel12() {
        for item in BoardIngredient.all {
            guard case .production(let entry) = item else { continue }
            #expect(item.mergedResult?.id == entry.mergedID)
            #expect(item.merged(with: item)?.id == entry.mergedID)
            #expect((item.mergedResult == nil) == entry.isMaxLevel)
        }
    }

    @Test func dairyAndBeetChainsStaySeparateFromPlainMilkMerge() {
        func id(_ key: String) -> BoardIngredient { BoardIngredient(key: key)! }
        // 일반 우유 2개 → 혜성 주스(drink-4)
        #expect(id("drink-3").merged(with: id("drink-3"))?.id == "drink-4")
        // 우유 더블 터치 → 휘핑크림 → 생크림 → 치즈 → 버터
        let chain = ["whipped-cream", "fresh-cream", "cheese", "butter"]
        #expect(id("drink-3").doubleTouchResult?.id == chain[0])
        for (a, b) in zip(chain, chain.dropFirst()) {
            #expect(id(a).merged(with: id(a))?.id == b)
        }
        #expect(id("butter").mergedResult == nil)
        // 새싹 → 비트 새싹 → 비트, 일반 새싹 2개 → 우주 상추
        #expect(id("hydrofarm-2").merged(with: id("vegetable-2"))?.id == "vegetable-3")
        #expect(id("vegetable-2").doubleTouchResult?.id == "beet-sprout")
        #expect(id("beet-sprout").merged(with: id("beet-sprout"))?.id == "beet")
        #expect(id("beet").mergedResult == nil)
    }

    @Test func mixedMergesAreRejected() {
        func id(_ key: String) -> BoardIngredient { BoardIngredient(key: key)! }
        #expect(id("drink-3").merged(with: id("whipped-cream")) == nil)
        #expect(id("whipped-cream").merged(with: id("fresh-cream")) == nil)
        #expect(id("vegetable-2").merged(with: id("vegetable-3")) == nil)
        #expect(id("vegetable-2").merged(with: id("beet-sprout")) == nil)
    }

    @Test func doubleTouchOnlyFiveProductionsAndNeverConverted() {
        let expected: [String: String] = [
            "drink-3": "whipped-cream", "vegetable-2": "beet-sprout", "meat-3": "ground-beef",
            "vegetable-5": "corn-kernels", "fruit-3": "apple-slices",
        ]
        for item in BoardIngredient.all {
            #expect(item.doubleTouchResult?.id == expected[item.id], "\(item.id)")
        }
        #expect(BoardIngredient.all.compactMap(\.doubleTouchResult).count == 5)
    }

    @Test func totalMergeTargetsStayInsideAll165() {
        let ids = Set(BoardIngredient.all.map(\.id))
        for item in BoardIngredient.all {
            if let merged = item.mergedResult { #expect(ids.contains(merged.id)) }
            if let touched = item.doubleTouchResult { #expect(ids.contains(touched.id)) }
        }
    }
}
