import Testing
@testable import MergeOrbitCore

struct RecipePlannerTests {
    // 임의 재료: 반죽·크림·딸기 24, 별사탕 26. 실제 주문 값은 RecipePlannerCatalogTests가 검증한다. 시트 24, 생크림 48, 케이크 96.
    private let base = ["반죽": 24, "크림": 24, "딸기": 24, "별사탕": 26]
    private let recipes = [
        "시트": ["반죽"],
        "생크림": ["크림", "크림"],
        "케이크": ["시트", "생크림", "딸기"]
    ]

    private func plan(_ requests: [RecipePlanner.Request],
                      stock: [String: Int] = [:], reserved: [String: Int] = [:],
                      base: [String: Int]? = nil, recipes: [String: [String]]? = nil) throws -> RecipePlanner.Plan {
        try RecipePlanner.plan(requests: requests, baseValues: base ?? self.base,
                               recipes: recipes ?? self.recipes, stock: stock, reserved: reserved)
    }

    @Test func multipleRequestsAccumulateRawAndCraftedCounts() throws {
        #expect(try RecipePlanner.unitValue(of: "시트", baseValues: base, recipes: recipes) == 24)
        #expect(try RecipePlanner.unitValue(of: "케이크", baseValues: base, recipes: recipes) == 96)
        let result = try plan([.init(item: "케이크"), .init(item: "시트"), .init(item: "별사탕")])
        #expect(result.totalValue == 146)
        #expect(result.productionValue == 146)
        #expect(result.stockValue == 0)
        #expect(result.rawProduction == ["반죽": 2, "크림": 2, "딸기": 1, "별사탕": 1])
        #expect(result.crafted == ["시트": 2, "생크림": 1, "케이크": 1])
    }

    @Test func intermediateStockIsUsedFirstAndRemainderReported() throws {
        let result = try plan([.init(item: "케이크")], stock: ["생크림": 1, "크림": 5, "별": 3])
        #expect(result.stockUsed == ["생크림": 1])
        #expect(result.rawProduction == ["반죽": 1, "딸기": 1])
        #expect(result.productionValue == 48)
        #expect(result.stockValue == 48)
        #expect(result.totalValue == 96)
        #expect(result.remainingStock == ["생크림": 0, "크림": 5, "별": 3])
    }

    @Test func reservedStockIsNotUsable() throws {
        let result = try plan([.init(item: "케이크")], stock: ["생크림": 1], reserved: ["생크림": 1])
        #expect(result.stockUsed.isEmpty)
        #expect(result.productionValue == 96)
        #expect(result.remainingStock == ["생크림": 1])
        let partial = try plan([.init(item: "생크림", count: 2)], stock: ["생크림": 2], reserved: ["생크림": 1])
        #expect(partial.stockUsed == ["생크림": 1])
        #expect(partial.rawProduction == ["크림": 2])
        #expect(partial.remainingStock == ["생크림": 1])
    }

    @Test func duplicateRequestsCannotReuseSameStock() throws {
        let result = try plan([.init(item: "케이크"), .init(item: "케이크")], stock: ["생크림": 1])
        #expect(result.stockUsed == ["생크림": 1])
        #expect(result.rawProduction == ["반죽": 2, "딸기": 2, "크림": 2])
        #expect(result.totalValue == 192)
        #expect(result.remainingStock == ["생크림": 0])
    }

    @Test func duplicateIngredientsConsumeExactly() throws {
        let one = try plan([.init(item: "생크림")], stock: ["크림": 1])
        #expect(one.stockUsed == ["크림": 1])
        #expect(one.rawProduction == ["크림": 1])
        let two = try plan([.init(item: "생크림")], stock: ["크림": 2])
        #expect(two.stockUsed == ["크림": 2])
        #expect(two.rawProduction.isEmpty)
        #expect(two.productionValue == 0)
        #expect(two.crafted == ["생크림": 1])
    }

    @Test func directProductionWinsOverRecipe() throws {
        let both = try plan([.init(item: "크림")], recipes: recipes.merging(["크림": ["딸기"]]) { $1 })
        #expect(both.rawProduction == ["크림": 1])
        #expect(both.crafted.isEmpty)
        let stocked = try plan([.init(item: "크림")], stock: ["크림": 1],
                               recipes: recipes.merging(["크림": ["딸기"]]) { $1 })
        #expect(stocked.stockUsed == ["크림": 1])
    }

    @Test func failureIsAtomicAndDoesNotLeakState() throws {
        let stock = ["생크림": 1]
        #expect(throws: RecipePlanner.PlanError.missing(item: "없음")) {
            try plan([.init(item: "케이크"), .init(item: "없음")], stock: stock)
        }
        let after = try plan([.init(item: "케이크")], stock: stock)
        #expect(after.stockUsed == ["생크림": 1])
        #expect(stock == ["생크림": 1])
    }

    @Test func cycleMissingAndInvalidInputs() throws {
        #expect(throws: RecipePlanner.PlanError.cycle(item: "가")) {
            try plan([.init(item: "가")], recipes: ["가": ["나"], "나": ["가"]])
        }
        #expect(throws: RecipePlanner.PlanError.cycle(item: "가")) {
            try plan([.init(item: "가")], recipes: ["가": ["가", "반죽"]])
        }
        #expect(throws: RecipePlanner.PlanError.missing(item: "소금")) {
            try plan([.init(item: "시트")], recipes: ["시트": ["반죽", "소금"]])
        }
        #expect(throws: RecipePlanner.PlanError.invalidRecipe(item: "빈")) {
            try plan([.init(item: "빈")], recipes: ["빈": []])
        }
        #expect(throws: RecipePlanner.PlanError.invalidRecipe(item: "다섯")) {
            try plan([.init(item: "다섯")], recipes: ["다섯": ["반죽", "반죽", "반죽", "반죽", "반죽"]])
        }
        #expect(throws: RecipePlanner.PlanError.invalidBaseValue(item: "반죽")) {
            try plan([.init(item: "반죽")], base: ["반죽": 0])
        }
        #expect(throws: RecipePlanner.PlanError.invalidRequest(item: "시트", count: 0)) {
            try plan([.init(item: "시트", count: 0)])
        }
        #expect(throws: RecipePlanner.PlanError.invalidQuantity(item: "반죽")) {
            try plan([.init(item: "시트")], stock: ["반죽": -1])
        }
        #expect(throws: RecipePlanner.PlanError.invalidQuantity(item: "반죽")) {
            try plan([.init(item: "시트")], reserved: ["반죽": -1])
        }
    }

    @Test func overflowIsReported() throws {
        let huge = ["큰": Int.max / 2 + 1]
        #expect(throws: RecipePlanner.PlanError.overflow) {
            try plan([.init(item: "쌍")], base: huge, recipes: ["쌍": ["큰", "큰"]])
        }
        #expect(throws: RecipePlanner.PlanError.overflow) {
            try plan([.init(item: "큰", count: 2)], base: huge, recipes: [:])
        }
    }

    @Test func sizeLimitsAreEnforced() throws {
        let many = Array(repeating: RecipePlanner.Request(item: "시트"), count: RecipePlanner.maxRequests + 1)
        #expect(throws: RecipePlanner.PlanError.tooManyRequests) { try plan(many) }
        #expect(throws: RecipePlanner.PlanError.invalidRequest(item: "시트", count: 1000)) {
            try plan([.init(item: "시트", count: 1000)])
        }
    }

    // MARK: - 합산 오버플로와 깊이

    @Test func sumOfProductionAndStockValueOverflowIsRejected() throws {
        let values = ["큰": Int.max - 5, "작": 10]
        #expect(throws: RecipePlanner.PlanError.overflow) {
            try plan([.init(item: "큰"), .init(item: "작")], stock: ["작": 1], base: values, recipes: [:])
        }
        // 합이 정확히 Int.max면 통과한다.
        let edge = try plan([.init(item: "큰"), .init(item: "작")], stock: ["작": 1],
                            base: ["큰": Int.max - 10, "작": 10], recipes: [:])
        #expect(edge.totalValue == Int.max)
    }

    @Test func deepRecipeChainIsRejectedWithoutStackOverflow() throws {
        var chain: [String: [String]] = [:]
        for index in 0..<(RecipePlanner.maxDepth + 10) { chain["n\(index)"] = ["n\(index + 1)"] }
        chain["n\(RecipePlanner.maxDepth + 10)"] = ["반죽"]
        #expect(throws: RecipePlanner.PlanError.tooDeep) { try plan([.init(item: "n0")], recipes: chain) }
        #expect(throws: RecipePlanner.PlanError.tooDeep) {
            try RecipePlanner.unitValue(of: "n0", baseValues: base, recipes: chain)
        }
        var shallow: [String: [String]] = [:]
        for index in 0..<10 { shallow["n\(index)"] = ["n\(index + 1)"] }
        shallow["n10"] = ["반죽"]
        #expect(try plan([.init(item: "n0")], recipes: shallow).totalValue == 24)
    }
}

struct RecipePlannerCatalogTests {
    private func request(_ id: String, _ count: Int = 1) -> RecipePlanner.Request {
        .init(item: id, count: count)
    }

    @Test func baseValuesCoverAll156ItemsAsPowersOfTwo() {
        #expect(RecipePlanner.catalogBaseValues.count == 156)
        #expect(RecipePlanner.catalogBaseValues.count == ProductionCatalog.entries.count)
        for entry in ProductionCatalog.entries {
            #expect(RecipePlanner.catalogBaseValues[entry.id] == 1 << (entry.level - 1))
        }
        #expect(RecipePlanner.catalogBaseValues["relic-12"] == 2048)
    }

    @Test func recipeTableHolds306KitchenPlus5ConversionsAnd4Merges() {
        let recipes = RecipePlanner.catalogRecipes
        #expect(KitchenCatalog.recipes.count == 306)
        // mushroom-6은 기본 품목과 ID가 같아 레시피가 따로 남는다(직접 생산 우선).
        #expect(recipes.count == 306 + 5 + 4)
        #expect(recipes["whipped-cream"] == ["drink-3"])
        #expect(recipes["beet-sprout"] == ["vegetable-2"])
        #expect(recipes["fresh-cream"] == ["whipped-cream", "whipped-cream"])
        #expect(recipes["beet"] == ["beet-sprout", "beet-sprout"])
        for ids in recipes.values { #expect((1...4).contains(ids.count)) }
    }

    @Test func realOrdersMatch146And96And24() throws {
        func id(_ name: String) throws -> String {
            try #require(KitchenCatalog.recipes.first { $0.outputName == name }?.outputID)
        }
        let birthday = try id("해피버스데이 케이크")
        let backpack = try id("고대 탐사 배낭")
        let soda = try id("여름 해변 소다")
        // 아이스크림 케이크(128) + 작은 상자(2) + 플라즈마 구슬(16)
        #expect(try RecipePlanner.catalogUnitValue(of: birthday) == 146)
        // 고대 나침반(64) + 탐사 배낭(32)
        #expect(try RecipePlanner.catalogUnitValue(of: backpack) == 96)
        // 메아리 조개(8) + 오로라 소다(16)
        #expect(try RecipePlanner.catalogUnitValue(of: soda) == 24)

        let plan = try RecipePlanner.planCatalog(requests: [request(birthday), request(backpack), request(soda)])
        #expect(plan.totalValue == 146 + 96 + 24)
        #expect(plan.productionValue == 266)
        #expect(plan.rawProduction["icecream-8"] == 1)
        #expect(plan.crafted[birthday] == 1)
    }

    @Test func stockReducesProductionAndKeepsRemainder() throws {
        let birthday = try #require(KitchenCatalog.recipes.first { $0.outputName == "해피버스데이 케이크" }?.outputID)
        let plan = try RecipePlanner.planCatalog(requests: [request(birthday)],
                                                 stock: ["icecream-8": 2, "plasma-5": 1],
                                                 reserved: ["icecream-8": 1, "plasma-5": 1])
        #expect(plan.stockUsed == ["icecream-8": 1])
        #expect(plan.productionValue == 18)
        #expect(plan.stockValue == 128)
        #expect(plan.totalValue == 146)
        #expect(plan.remainingStock == ["icecream-8": 1, "plasma-5": 1])
    }

    @Test func every306RecipeOutputResolves() throws {
        var checked = 0
        for recipe in KitchenCatalog.recipes {
            let value = try RecipePlanner.catalogUnitValue(of: recipe.outputID)
            #expect(value > 0)
            let plan = try RecipePlanner.planCatalog(requests: [request(recipe.outputID)])
            #expect(plan.totalValue == value)
            #expect(plan.productionValue == value)
            checked += 1
        }
        #expect(checked == 306)
        for entry in ProductionCatalog.entries {
            #expect(try RecipePlanner.catalogUnitValue(of: entry.id) == 1 << (entry.level - 1))
        }
        for item in ConvertedIngredient.allCases {
            #expect(try RecipePlanner.catalogUnitValue(of: item.rawValue) > 0)
        }
    }

    @Test func legacySproutAndNewSproutAreTheSameIngredient() throws {
        let plan = try RecipePlanner.planCatalog(requests: [request("beet", 1)],
                                                 stock: ["hydrofarm-2": 1, "vegetable-2": 1])
        #expect(plan.stockUsed == ["vegetable-2": 2])
        #expect(plan.rawProduction.isEmpty)
        #expect(plan.remainingStock == ["vegetable-2": 0])
        let reservedOne = try RecipePlanner.planCatalog(requests: [request("beet-sprout")],
                                                        stock: ["hydrofarm-2": 1],
                                                        reserved: ["vegetable-2": 1])
        #expect(reservedOne.stockUsed.isEmpty)
        #expect(reservedOne.rawProduction == ["vegetable-2": 1])
    }

    @Test func mushroomSoupUsesDirectProductionPolicy() throws {
        let plan = try RecipePlanner.planCatalog(requests: [request("mushroom-6")])
        #expect(plan.rawProduction == ["mushroom-6": 1])
        #expect(plan.crafted.isEmpty)
        #expect(plan.totalValue == 32)
    }

    @Test func catalogRejectsUnknownAndNegativeInput() {
        #expect(throws: RecipePlanner.PlanError.missing(item: "unknown-1")) {
            try RecipePlanner.planCatalog(requests: [request("unknown-1")])
        }
        #expect(throws: RecipePlanner.PlanError.invalidQuantity(item: "hydrofarm-2")) {
            try RecipePlanner.planCatalog(requests: [request("vegetable-2")],
                                          stock: ["hydrofarm-2": -1, "vegetable-2": 1])
        }
        #expect(throws: RecipePlanner.PlanError.overflow) {
            try RecipePlanner.planCatalog(requests: [request("vegetable-2")],
                                          stock: ["hydrofarm-2": Int.max, "vegetable-2": 1])
        }
    }

    // MARK: - 버섯 수프(mushroom-6) 옵션

    private func plan(_ id: String, count: Int = 1, stock: [String: Int] = [:], reserved: [String: Int] = [:],
                      mixer: Bool) throws -> RecipePlanner.Plan {
        try RecipePlanner.planCatalog(requests: [request(id, count)], stock: stock, reserved: reserved,
                                      allowMixerSoup: mixer)
    }

    @Test func soupOptionDefaultsToDirectProduction() throws {
        let off = try plan("mushroom-6", mixer: false)
        #expect(off.totalValue == 32)
        let byDefault = try RecipePlanner.planCatalog(requests: [request("mushroom-6")])
        #expect(byDefault == off)
        #expect(try RecipePlanner.catalogUnitValue(of: "mushroom-6") == 32)
    }

    @Test func soupOptionUsesMixerRecipeWhenStockIsShort() throws {
        let on = try plan("mushroom-6", mixer: true)
        #expect(on.rawProduction == ["mushroom-5": 1, "drink-3": 1])
        #expect(on.crafted == ["mushroom-6": 1])
        #expect(on.productionValue == 20)
        #expect(on.totalValue == 20)
        // 기준값은 옵션과 무관하게 32다.
        #expect(try RecipePlanner.catalogUnitValue(of: "mushroom-6") == 32)
    }

    @Test func finishedSoupStockComesBeforeEitherPolicy() throws {
        for mixer in [false, true] {
            let result = try plan("mushroom-6", stock: ["mushroom-6": 1, "mushroom-5": 3, "drink-3": 3], mixer: mixer)
            #expect(result.stockUsed == ["mushroom-6": 1])
            #expect(result.productionValue == 0)
            #expect(result.stockValue == 32)
            #expect(result.remainingStock == ["mushroom-6": 0, "mushroom-5": 3, "drink-3": 3])
        }
    }

    @Test func soupOptionHandlesReservedAndDuplicateRequests() throws {
        let reserved = try plan("mushroom-6", stock: ["mushroom-6": 1], reserved: ["mushroom-6": 1], mixer: true)
        #expect(reserved.stockUsed.isEmpty)
        #expect(reserved.productionValue == 20)
        #expect(reserved.remainingStock == ["mushroom-6": 1])
        // 재고 1개로 3개 요청: 첫 개만 재고, 나머지 둘은 믹서.
        let three = try plan("mushroom-6", count: 3, stock: ["mushroom-6": 1], mixer: true)
        #expect(three.stockUsed == ["mushroom-6": 1])
        #expect(three.rawProduction == ["mushroom-5": 2, "drink-3": 2])
        #expect(three.crafted == ["mushroom-6": 2])
        #expect(three.productionValue == 40)
        #expect(three.totalValue == 72)
        // 재료 부분 재고: 우유만 있으면 우유는 쓰고 버섯 묶음만 생산한다.
        let partial = try plan("mushroom-6", stock: ["drink-3": 1], mixer: true)
        #expect(partial.stockUsed == ["drink-3": 1])
        #expect(partial.rawProduction == ["mushroom-5": 1])
        #expect(partial.productionValue == 16)
        #expect(partial.totalValue == 20)
    }

    @Test func soupOptionAppliesToSoupSetAndSteakSet() throws {
        func id(_ name: String) throws -> String {
            try #require(KitchenCatalog.recipes.first { $0.outputName == name }?.outputID)
        }
        let soupSet = try id("버섯 수프 세트")   // 수프 + 바게트(8)
        let steak = try id("스테이크 정식")      // 티본 8 + 토마토 8 + 호박 32 + 수프
        #expect(try plan(soupSet, mixer: false).totalValue == 40)
        #expect(try plan(soupSet, mixer: true).totalValue == 28)
        #expect(try plan(steak, mixer: false).totalValue == 80)
        #expect(try plan(steak, mixer: true).totalValue == 68)
        // 기준값은 32 그대로.
        #expect(try RecipePlanner.catalogUnitValue(of: soupSet) == 40)
        #expect(try RecipePlanner.catalogUnitValue(of: steak) == 80)
        // 완성 수프 재고가 있으면 두 옵션 모두 수프를 재고로 쓰고 총 환산값이 같다.
        for mixer in [false, true] {
            let stocked = try plan(steak, stock: ["mushroom-6": 1], mixer: mixer)
            #expect(stocked.stockUsed == ["mushroom-6": 1])
            #expect(stocked.productionValue == 48)
            #expect(stocked.totalValue == 80)
        }
        // 예약된 수프는 쓰지 않고 옵션에 따라 만든다.
        let reservedSteak = try plan(steak, stock: ["mushroom-6": 1], reserved: ["mushroom-6": 1], mixer: true)
        #expect(reservedSteak.stockUsed.isEmpty)
        #expect(reservedSteak.productionValue == 68)
        // 수프 세트 두 개: 재고 수프 1개는 첫 세트만, 둘째는 옵션대로.
        let two = try plan(soupSet, count: 2, stock: ["mushroom-6": 1], mixer: true)
        #expect(two.stockUsed == ["mushroom-6": 1])
        #expect(two.productionValue == 8 + 20 + 8)
        #expect(two.crafted["mushroom-6"] == 1)
    }
}
