import Testing
@testable import MergeOrbitCore

struct RecipeAvailabilityTests {
    private let allLines = Set(ProductionLine.allCases)
    private let allMachines = Set(KitchenMachine.allCases)

    private func evaluate(_ id: String, count: Int = 1,
                          lines: Set<ProductionLine>? = nil, machines: Set<KitchenMachine>? = nil,
                          stock: [String: Int] = [:], reserved: [String: Int] = [:]) throws -> RecipeAvailability.Result {
        try RecipeAvailability.evaluate(requests: [.init(item: id, count: count)],
                                        installedLines: lines ?? allLines,
                                        unlockedMachines: machines ?? allMachines,
                                        stock: stock, reserved: reserved)
    }

    @Test func all306RecipesAreAvailableWhenEverythingIsUnlocked() throws {
        var checked = 0
        for recipe in KitchenCatalog.recipes {
            let result = try evaluate(recipe.outputID)
            #expect(result.isAvailable, "\(recipe.outputID)")
            checked += 1
        }
        #expect(checked == 306)
    }

    @Test func all306RecipesReportBlockersWhenNothingIsInstalled() throws {
        for recipe in KitchenCatalog.recipes {
            let result = try evaluate(recipe.outputID, lines: [], machines: [])
            guard case .unavailable(let lines, _) = result else {
                Issue.record("\(recipe.outputID) should be unavailable")
                continue
            }
            #expect(!lines.isEmpty, "\(recipe.outputID)")
        }
    }

    @Test func missingProductionLineBlocksRawIngredient() throws {
        // 딸기 주스: 과일 계열 원재료 + 믹서.
        let result = try evaluate("dish-mixer-001", lines: allLines.subtracting([.fruit]))
        #expect(result == .unavailable(missingLines: [.fruit], lockedMachines: []))
        let ok = try evaluate("dish-mixer-001", lines: [.fruit], machines: [.mixer])
        #expect(ok.plan?.rawProduction == ["fruit-1": 1])
        #expect(ok.plan?.crafted == ["dish-mixer-001": 1])
    }

    @Test func lockedMachineBlocksCraftedItem() throws {
        let result = try evaluate("dish-mixer-001", machines: allMachines.subtracting([.mixer]))
        #expect(result == .unavailable(missingLines: [], lockedMachines: [.mixer]))
        // 체인 가공은 단계마다 기기가 필요하다: 빵가루(믹서) ← 식빵(오븐) ← 반죽(제분소).
        let chain = try evaluate("dish-mixer-031", lines: [], machines: [.mixer])
        #expect(chain == .unavailable(missingLines: [.dough], lockedMachines: [.oven]))
        let counter = try evaluate("dish-counter-001", machines: allMachines.subtracting([.counter]))
        #expect(counter.isAvailable == false)
        if case .unavailable(_, let locked) = counter { #expect(locked.contains(.counter)) }
    }

    @Test func existingCompletedItemNeedsNeitherLineNorMachine() throws {
        // 완성된 식빵 재고가 있으면 오븐·제분소 없이 믹서만으로 빵가루를 만든다.
        let result = try evaluate("dish-mixer-031", lines: [], machines: [.mixer], stock: ["dish-oven-002": 1])
        let plan = try #require(result.plan)
        #expect(plan.rawProduction.isEmpty)
        #expect(plan.crafted == ["dish-mixer-031": 1])
        #expect(plan.stockUsed == ["dish-oven-002": 1])
        // 완성품 자체를 요청하면 아무것도 필요 없다.
        let direct = try evaluate("dish-oven-002", lines: [], machines: [], stock: ["dish-oven-002": 1])
        #expect(direct.plan?.rawProduction.isEmpty == true)
        #expect(direct.plan?.crafted.isEmpty == true)
    }

    @Test func reservedStockCannotCoverShortage() throws {
        let result = try evaluate("dish-mixer-031", lines: [], machines: [.mixer],
                                  stock: ["dish-oven-002": 1], reserved: ["dish-oven-002": 1])
        #expect(result == .unavailable(missingLines: [.dough], lockedMachines: [.oven]))
        // 예약이 일부면 남는 만큼만 쓴다.
        let partial = try evaluate("dish-mixer-031", count: 2, lines: [], machines: [.mixer],
                                   stock: ["dish-oven-002": 2], reserved: ["dish-oven-002": 1])
        #expect(partial == .unavailable(missingLines: [.dough], lockedMachines: [.oven]))
    }

    @Test func conversionAndSameIngredientMergeNeedNoMachine() throws {
        // 치즈 = 우유 4개를 더블 터치 → 휘핑크림 → 생크림 → 치즈. 음료 계열만 있으면 된다.
        let result = try evaluate("cheese", lines: [.drink], machines: [])
        let plan = try #require(result.plan)
        #expect(plan.rawProduction == ["drink-3": 4])
        #expect(plan.crafted["cheese"] == 1)
        let noLine = try evaluate("cheese", lines: [], machines: allMachines)
        #expect(noLine == .unavailable(missingLines: [.drink], lockedMachines: []))
    }

    @Test func legacySproutIdIsCountedAsSproutStock() throws {
        // 새싹 스무디(믹서): 구버전 새싹 재고 하나가 새싹 요구를 대신한다.
        let result = try evaluate("sprout-smoothie", lines: [.vegetable], machines: [.mixer],
                                  stock: ["hydrofarm-2": 1])
        #expect(result.plan?.rawProduction == ["vegetable-3": 1])
        #expect(result.plan?.stockUsed == ["vegetable-2": 1])
    }

    // MARK: - 버섯 수프

    @Test func soupPrefersCheaperMixerPathWhenPossible() throws {
        let result = try evaluate("mushroom-6", lines: [.mushroom, .drink], machines: [.mixer])
        guard case .available(let plan, let usesMixer) = result else { Issue.record("unavailable"); return }
        #expect(usesMixer)
        #expect(plan.rawProduction == ["mushroom-5": 1, "drink-3": 1])
        #expect(plan.crafted == ["mushroom-6": 1])
        #expect(plan.productionValue == 20)
    }

    @Test func soupFallsBackToDirectProductionWhenMixerLocked() throws {
        let result = try evaluate("mushroom-6", lines: [.mushroom, .drink], machines: [])
        guard case .available(let plan, let usesMixer) = result else { Issue.record("unavailable"); return }
        #expect(!usesMixer)
        #expect(plan.rawProduction == ["mushroom-6": 1])
        #expect(plan.crafted.isEmpty)
        #expect(plan.productionValue == 32)
    }

    @Test func soupFallsBackToDirectProductionWhenMilkLineMissing() throws {
        let result = try evaluate("mushroom-6", lines: [.mushroom], machines: [.mixer])
        guard case .available(let plan, let usesMixer) = result else { Issue.record("unavailable"); return }
        #expect(!usesMixer)
        #expect(plan.rawProduction == ["mushroom-6": 1])
    }

    @Test func soupIsBlockedWithoutMushroomLine() throws {
        let result = try evaluate("mushroom-6", lines: [.drink], machines: allMachines)
        #expect(result == .unavailable(missingLines: [.mushroom], lockedMachines: []))
    }

    @Test func soupStockNeedsNothingAndReservedSoupIsIgnored() throws {
        let covered = try evaluate("mushroom-6", lines: [], machines: [], stock: ["mushroom-6": 1])
        #expect(covered.plan?.rawProduction.isEmpty == true)
        let reserved = try evaluate("mushroom-6", lines: [], machines: [],
                                    stock: ["mushroom-6": 1], reserved: ["mushroom-6": 1])
        #expect(reserved.isAvailable == false)
    }

    @Test func soupInsideCompoundRecipeUsesSamePolicy() throws {
        // 스테이크 정식(오븐)은 버섯 수프를 재료로 쓴다.
        let direct = try evaluate("dish-oven-031", machines: [.oven])
        #expect(direct.isAvailable)
        if case .available(_, let usesMixer) = direct { #expect(!usesMixer) }
        let mixed = try evaluate("dish-oven-031", machines: [.oven, .mixer])
        if case .available(let plan, let usesMixer) = mixed {
            #expect(usesMixer)
            #expect(plan.crafted["mushroom-6"] == 1)
        } else {
            Issue.record("unavailable")
        }
    }

    // MARK: - 혼합 수프 계획

    @Test func partialMixerSoupUsesOnlyLeftoverMilk() throws {
        // 우유 계열 없음, 우유 재고 1: 수프 2개 = 믹서 1개(16) + 직접 1개(32) = 48. 전량 직접(64)보다 싸다.
        let result = try evaluate("mushroom-6", count: 2, lines: [.mushroom], machines: [.mixer],
                                  stock: ["drink-3": 1])
        guard case .available(let plan, let usesMixer) = result else { Issue.record("unavailable"); return }
        #expect(usesMixer)
        #expect(plan.rawProduction == ["mushroom-6": 1, "mushroom-5": 1])
        #expect(plan.crafted == ["mushroom-6": 1])
        #expect(plan.stockUsed == ["drink-3": 1])
        #expect(plan.remainingStock == ["drink-3": 0])
        #expect(plan.productionValue == 48)
        #expect(plan.stockValue == 4)
        #expect(plan.totalValue == 52)
    }

    @Test func mixedPlanIgnoresReservedMilkAndLockedMixer() throws {
        let reserved = try evaluate("mushroom-6", count: 2, lines: [.mushroom], machines: [.mixer],
                                    stock: ["drink-3": 1], reserved: ["drink-3": 1])
        guard case .available(let direct, false) = reserved else { Issue.record("unexpected"); return }
        #expect(direct.rawProduction == ["mushroom-6": 2])
        #expect(direct.productionValue == 64)
        #expect(direct.remainingStock == ["drink-3": 1])
        let locked = try evaluate("mushroom-6", count: 2, lines: [.mushroom], machines: [],
                                  stock: ["drink-3": 1])
        #expect(locked.plan?.productionValue == 64)
    }

    @Test func otherRequestsGetMilkBeforeMixedSoup() throws {
        // 앞선 옥수수 수프(우유 1 필요)가 재고 우유를 쓰므로 수프는 남는 우유가 없어 직접 생산한다.
        let result = try RecipeAvailability.evaluate(
            requests: [.init(item: "dish-mixer-033"), .init(item: "mushroom-6")],
            installedLines: [.mushroom, .vegetable], unlockedMachines: [.mixer], stock: ["drink-3": 1])
        guard case .available(let plan, let usesMixer) = result else { Issue.record("unavailable"); return }
        #expect(!usesMixer)
        #expect(plan.stockUsed == ["drink-3": 1])
        #expect(plan.rawProduction["mushroom-6"] == 1)
        #expect(plan.rawProduction["mushroom-5"] == nil)
    }

    @Test func existingSoupAndMushroomBundleStockReduceMixedProduction() throws {
        let finished = try evaluate("mushroom-6", count: 2, lines: [.mushroom], machines: [.mixer],
                                    stock: ["mushroom-6": 1, "drink-3": 1])
        #expect(finished.plan?.rawProduction == ["mushroom-5": 1])
        #expect(finished.plan?.stockUsed == ["mushroom-6": 1, "drink-3": 1])
        #expect(finished.plan?.productionValue == 16)
        #expect(finished.plan?.stockValue == 36)
        #expect(finished.plan?.totalValue == 52)
        let bundle = try evaluate("mushroom-6", count: 2, lines: [.mushroom], machines: [.mixer],
                                  stock: ["mushroom-5": 1, "drink-3": 1])
        #expect(bundle.plan?.rawProduction == ["mushroom-6": 1])
        #expect(bundle.plan?.crafted == ["mushroom-6": 1])
        #expect(bundle.plan?.stockUsed == ["mushroom-5": 1, "drink-3": 1])
        #expect(bundle.plan?.productionValue == 32)
        #expect(bundle.plan?.stockValue == 20)
    }

    @Test func enoughLeftoverMilkMatchesFullMixerPlan() throws {
        let stock = ["drink-3": 5]
        let result = try evaluate("mushroom-6", count: 2, lines: [.mushroom], machines: [.mixer], stock: stock)
        let full = try RecipePlanner.planCatalog(requests: [.init(item: "mushroom-6", count: 2)],
                                                 stock: stock, allowMixerSoup: true)
        #expect(result.plan == full)
        #expect(result.plan?.remainingStock == ["drink-3": 3])
    }

    @Test func mixedSoupInsideCompoundRecipeUsesLeftoverMilk() throws {
        // 스테이크 정식 2개 = 수프 2개. 우유 재고 1이면 하나만 믹서, 하나는 직접 생산한다.
        let result = try evaluate("dish-oven-031", count: 2, lines: [.meat, .vegetable, .mushroom],
                                  machines: [.oven, .mixer], stock: ["drink-3": 1])
        guard case .available(let plan, let usesMixer) = result else { Issue.record("unavailable"); return }
        #expect(usesMixer)
        #expect(plan.rawProduction["mushroom-6"] == 1)
        #expect(plan.rawProduction["mushroom-5"] == 1)
        #expect(plan.crafted["mushroom-6"] == 1)
        #expect(plan.crafted["dish-oven-031"] == 2)
        #expect(plan.stockUsed == ["drink-3": 1])
        #expect(plan.totalValue == plan.productionValue + plan.stockValue)
    }

    // MARK: - 오류

    @Test func unknownIdIsAnErrorNotUnavailable() {
        #expect(throws: RecipePlanner.PlanError.missing(item: "unknown-1")) {
            try evaluate("unknown-1")
        }
        #expect(throws: RecipePlanner.PlanError.invalidRequest(item: "fruit-1", count: 0)) {
            try evaluate("fruit-1", count: 0)
        }
        #expect(throws: RecipePlanner.PlanError.invalidQuantity(item: "fruit-1")) {
            try evaluate("fruit-1", stock: ["fruit-1": -1])
        }
    }
}
