import Testing
@testable import MergeOrbitCore

struct RecipeOrderBatchTests {
    private let allLines = Set(ProductionLine.allCases)
    private let allMachines = Set(KitchenMachine.allCases)

    private func makeBatch(lines: Set<ProductionLine>? = nil, machines: Set<KitchenMachine>? = nil,
                           stock: [String: Int] = [:], reserved: [String: Int] = [:],
                           limit: Int? = nil, energyLimit: Int? = nil) throws -> RecipeOrderBatch {
        try RecipeOrderBatch(installedLines: lines ?? allLines, unlockedMachines: machines ?? allMachines,
                             stock: stock, reserved: reserved, productionLimit: limit, energyLimit: energyLimit)
    }

    @Test func adoptionCarriesRemainingStockReservedAndValueForward() throws {
        var batch = try makeBatch(stock: ["fruit-1": 1, "fruit-2": 2], reserved: ["fruit-2": 1])
        let first = try batch.offer(["fruit-1", "fruit-2"])
        guard case .adopted(let plan, false) = first else { Issue.record("not adopted"); return }
        #expect(plan.productionValue == 0)
        #expect(batch.stock == ["fruit-1": 0, "fruit-2": 1])
        #expect(batch.reserved == ["fruit-2": 1])
        #expect(batch.productionValue == 0)
        // 남은 fruit-2 한 개는 예약분이라 못 쓰고, fruit-1은 새로 생산한다. 예약을 다시 빼지 않는다.
        let second = try batch.offer(["fruit-1", "fruit-2"])
        guard case .adopted(let next, _) = second else { Issue.record("not adopted"); return }
        #expect(next.rawProduction == ["fruit-1": 1, "fruit-2": 1])
        #expect(next.stockUsed.isEmpty)
        #expect(batch.productionValue == 3)
        #expect(batch.stock == ["fruit-1": 0, "fruit-2": 1])
    }

    @Test func sameIntermediateUsedTwiceIsConsumedTwice() throws {
        var batch = try makeBatch(lines: [.dough], machines: [.mixer, .oven], stock: ["dish-oven-002": 1])
        let outcome = try batch.offer(["dish-mixer-031", "dish-mixer-031"])
        guard case .adopted(let plan, _) = outcome else { Issue.record("not adopted"); return }
        #expect(plan.stockUsed == ["dish-oven-002": 1])
        #expect(plan.rawProduction == ["dough-2": 1])
        #expect(plan.crafted == ["dish-oven-002": 1, "dish-mixer-031": 2])
        #expect(batch.stock == ["dish-oven-002": 0])
        #expect(batch.productionValue == 2)
        // 다음 후보는 재고가 없으니 다시 생산한다.
        let next = try batch.offer(["dish-mixer-031"])
        #expect(next.isAdopted)
        #expect(batch.productionValue == 4)
    }

    @Test func reservedStockIsNotDeductedTwiceAcrossCandidates() throws {
        var batch = try makeBatch(lines: [], machines: [.mixer], stock: ["dish-oven-002": 2],
                                  reserved: ["dish-oven-002": 1])
        #expect(try batch.offer(["dish-mixer-031"]).isAdopted)
        #expect(batch.stock == ["dish-oven-002": 1])
        #expect(batch.reserved == ["dish-oven-002": 1])
        // 남은 한 개는 예약분이므로 쓸 수 없고, 반죽 계열과 오븐이 없어 거절된다.
        let blocked = try batch.offer(["dish-mixer-031"])
        #expect(blocked == .unavailable(missingLines: [.dough], lockedMachines: [.oven]))
        #expect(batch.stock == ["dish-oven-002": 1])
    }

    @Test func legacySproutAliasCountsAsSproutStockAndCarriesForward() throws {
        var batch = try makeBatch(lines: [.vegetable], machines: [.mixer], stock: ["hydrofarm-2": 1])
        let first = try batch.offer(["sprout-smoothie"])
        guard case .adopted(let plan, _) = first else { Issue.record("not adopted"); return }
        #expect(plan.stockUsed == ["vegetable-2": 1])
        #expect(plan.rawProduction == ["vegetable-3": 1])
        #expect(batch.stock == ["vegetable-2": 0])
        #expect(batch.productionValue == 4)
        let second = try batch.offer(["sprout-smoothie"])
        #expect(second.isAdopted)
        #expect(batch.productionValue == 10)
        // 별칭으로 예약한 새싹은 정식 ID 재고에서도 쓰지 못한다.
        var held = try makeBatch(lines: [.vegetable], machines: [.mixer], stock: ["vegetable-2": 1],
                                 reserved: ["hydrofarm-2": 1])
        let outcome = try held.offer(["sprout-smoothie"])
        guard case .adopted(let heldPlan, _) = outcome else { Issue.record("not adopted"); return }
        #expect(heldPlan.stockUsed.isEmpty)
        #expect(held.productionValue == 6)
    }

    @Test func limitBoundaryAcceptsEqualAndRejectsOver() throws {
        var batch = try makeBatch(lines: [.vegetable, .fruit], machines: [.mixer],
                                  stock: ["hydrofarm-2": 1], limit: 5)
        #expect(try batch.offer(["sprout-smoothie"]).isAdopted) // 4
        #expect(try batch.offer(["fruit-1"]).isAdopted) // 5 == 한도
        let snapshot = batch
        let over = try batch.offer(["fruit-1"])
        #expect(over == .overLimit(required: 1, remaining: 0))
        #expect(batch == snapshot)
        // 재고로 충당돼 생산값이 0이면 한도가 가득 차도 채택한다.
        var covered = try makeBatch(stock: ["fruit-1": 1], limit: 0)
        #expect(try covered.offer(["fruit-1"]).isAdopted)
        #expect(try covered.offer(["fruit-1"]) == .overLimit(required: 1, remaining: 0))
    }

    @Test func twelfthTierCandidateRespectsLimit() throws {
        var tight = try makeBatch(limit: 2047)
        #expect(try tight.offer(["poultry-12"]) == .overLimit(required: 2048, remaining: 2047))
        #expect(tight.productionValue == 0)
        var exact = try makeBatch(limit: 4096)
        #expect(try exact.offer(["fruit-12", "meat-12"]).isAdopted)
        #expect(exact.productionValue == 4096)
        #expect(try exact.offer(["fruit-1"]) == .overLimit(required: 1, remaining: 0))
    }

    @Test func rejectionAndErrorsLeaveStateUntouched() throws {
        var batch = try makeBatch(lines: [.fruit], machines: [], stock: ["fruit-1": 1], limit: 10)
        let snapshot = batch
        #expect(try batch.offer(["dish-mixer-001"]) == .unavailable(missingLines: [], lockedMachines: [.mixer]))
        #expect(try batch.offer(["fruit-1", "meat-1"]) == .unavailable(missingLines: [.meat], lockedMachines: []))
        #expect(batch == snapshot)
        #expect(throws: RecipePlanner.PlanError.missing(item: "unknown-1")) { try batch.offer(["unknown-1"]) }
        #expect(throws: RecipeOrderBatch.BatchError.invalidCandidate(itemCount: 0)) { try batch.offer([]) }
        #expect(throws: RecipeOrderBatch.BatchError.invalidCandidate(itemCount: 3)) {
            try batch.offer(["fruit-1", "fruit-1", "fruit-1"])
        }
        #expect(batch == snapshot)
        #expect(throws: RecipeOrderBatch.BatchError.invalidLimit(-1)) { try makeBatch(limit: -1) }
        var bad = try makeBatch(stock: ["fruit-1": -1])
        #expect(throws: RecipePlanner.PlanError.invalidQuantity(item: "fruit-1")) { try bad.offer(["fruit-1"]) }
    }

    @Test func retryAfterMachineUnlockAdopts() throws {
        var batch = try makeBatch(machines: [], stock: ["fruit-1": 1])
        let snapshot = batch
        #expect(try batch.offer(["dish-mixer-001"]) == .unavailable(missingLines: [], lockedMachines: [.mixer]))
        #expect(batch == snapshot)
        batch.unlockedMachines.insert(.mixer)
        let retry = try batch.offer(["dish-mixer-001"])
        guard case .adopted(let plan, _) = retry else { Issue.record("not adopted"); return }
        #expect(plan.stockUsed == ["fruit-1": 1])
        #expect(batch.stock == ["fruit-1": 0])
        #expect(batch.productionValue == 0)
    }

    @Test func mixedSoupConsumesLeftoverMilkThenFallsBackToDirect() throws {
        var batch = try makeBatch(lines: [.mushroom], machines: [.mixer], stock: ["drink-3": 1])
        let first = try batch.offer(["mushroom-6", "mushroom-6"])
        guard case .adopted(let plan, true) = first else { Issue.record("not adopted"); return }
        #expect(plan.rawProduction == ["mushroom-6": 1, "mushroom-5": 1])
        #expect(plan.productionValue == 48)
        #expect(batch.stock == ["drink-3": 0])
        let second = try batch.offer(["mushroom-6"])
        guard case .adopted(let direct, false) = second else { Issue.record("not adopted"); return }
        #expect(direct.rawProduction == ["mushroom-6": 1])
        #expect(batch.productionValue == 80)
    }

    @Test func reservedMilkIsKeptForMixedSoup() throws {
        var batch = try makeBatch(lines: [.mushroom], machines: [.mixer], stock: ["drink-3": 2],
                                  reserved: ["drink-3": 1])
        let first = try batch.offer(["mushroom-6"])
        guard case .adopted(_, true) = first else { Issue.record("mixer expected"); return }
        #expect(batch.stock == ["drink-3": 1])
        #expect(batch.reserved == ["drink-3": 1])
        let second = try batch.offer(["mushroom-6"])
        guard case .adopted(let direct, false) = second else { Issue.record("direct expected"); return }
        #expect(direct.rawProduction == ["mushroom-6": 1])
        #expect(batch.stock == ["drink-3": 1])
        #expect(batch.productionValue == 16 + 32) // 믹서 경로는 버섯 묶음 16만 새로 생산한다.
    }

    // MARK: - 변환 에너지

    private func plan(_ outcome: RecipeOrderBatch.Outcome) -> RecipePlanner.Plan? {
        if case .adopted(let plan, _) = outcome { return plan }
        return nil
    }

    @Test func milkBecomesWhippedCreamWithOneConversionEnergy() throws {
        var batch = try makeBatch(lines: [.drink], machines: [])
        let adopted = try plan(batch.offer(["whipped-cream"]))
        #expect(adopted?.crafted == ["whipped-cream": 1])
        #expect(try adopted?.conversionEnergy() == 1)
        #expect(adopted?.productionValue == 4) // 우유 drink-3
        #expect(try adopted?.totalEnergyAtX1() == 5)
        #expect(batch.conversionEnergy == 1)
        #expect(batch.totalEnergyAtX1 == 5)
        #expect(batch.productionValue == 4)
    }

    @Test func stockedMilkStillNeedsConversionButStockedCreamDoesNot() throws {
        var milk = try makeBatch(lines: [], machines: [], stock: ["drink-3": 1])
        let fromMilk = try plan(milk.offer(["whipped-cream"]))
        #expect(fromMilk?.productionValue == 0)
        #expect(try fromMilk?.conversionEnergy() == 1)
        #expect(try fromMilk?.totalEnergyAtX1() == 1)
        var cream = try makeBatch(lines: [], machines: [], stock: ["whipped-cream": 1])
        let held = try plan(cream.offer(["whipped-cream"]))
        #expect(held?.crafted.isEmpty == true)
        #expect(try held?.conversionEnergy() == 0)
        #expect(cream.conversionEnergy == 0)
        #expect(cream.totalEnergyAtX1 == 0)
        #expect(cream.stock == ["whipped-cream": 0])
    }

    @Test func beetAndButterCountEveryRecursiveConversionOnly() throws {
        var beet = try makeBatch(lines: [.vegetable], machines: [])
        let beetPlan = try plan(beet.offer(["beet"]))
        #expect(beetPlan?.crafted == ["beet": 1, "beet-sprout": 2])
        #expect(try beetPlan?.conversionEnergy() == 2) // 합치기 자체는 세지 않는다.
        #expect(beetPlan?.productionValue == 4) // 새싹 vegetable-2 두 개
        #expect(try beetPlan?.totalEnergyAtX1() == 6)
        var butter = try makeBatch(lines: [.drink], machines: [])
        let butterPlan = try plan(butter.offer(["butter"]))
        #expect(butterPlan?.crafted["whipped-cream"] == 8)
        #expect(try butterPlan?.conversionEnergy() == 8)
        #expect(butterPlan?.productionValue == 32)
        #expect(try butterPlan?.totalEnergyAtX1() == 40)
        // 중간 재고(치즈 1개)가 있으면 그만큼 변환이 줄어든다.
        var cheese = try makeBatch(lines: [.drink], machines: [], stock: ["cheese": 1])
        #expect(try plan(cheese.offer(["butter"]))?.conversionEnergy() == 4)
    }

    @Test func energyIsAccumulatedAndSeparatedFromProduction() throws {
        var batch = try makeBatch(lines: [.drink], machines: [])
        _ = try batch.offer(["whipped-cream"])
        _ = try batch.offer(["whipped-cream", "drink-3"])
        #expect(batch.conversionEnergy == 2)
        #expect(batch.productionValue == 12)
        #expect(batch.totalEnergyAtX1 == 14)
    }

    @Test func energyLimitDefaultsToUnlimitedAndKeepsExistingBehavior() throws {
        var unlimited = try makeBatch(lines: [.drink], machines: [])
        #expect(unlimited.energyLimit == nil)
        for _ in 0..<5 { #expect(try unlimited.offer(["butter"]).isAdopted) }
        #expect(unlimited.totalEnergyAtX1 == 200)
        // 에너지 한도 없이는 생산량 한도 결과도 기존과 같다(변환 에너지는 생산량 한도에 들어가지 않는다).
        var limited = try makeBatch(lines: [.drink], machines: [], limit: 4)
        #expect(try limited.offer(["whipped-cream"]).isAdopted)
        #expect(limited.productionValue == 4)
    }

    @Test func energyLimitBoundaryAcceptsEqualAndRejectsOverAtomically() throws {
        var batch = try makeBatch(lines: [.drink], machines: [], energyLimit: 5)
        #expect(try batch.offer(["whipped-cream"]).isAdopted) // 5 == 한도
        let snapshot = batch
        #expect(try batch.offer(["whipped-cream"]) == .overEnergyLimit(required: 5, remaining: 0))
        #expect(batch == snapshot)
        var tight = try makeBatch(lines: [.drink], machines: [], energyLimit: 4)
        #expect(try tight.offer(["whipped-cream"]) == .overEnergyLimit(required: 5, remaining: 4))
        #expect(tight.stock.isEmpty && tight.productionValue == 0 && tight.conversionEnergy == 0)
        // 재고 크림은 에너지 0이라 한도가 0이어도 채택한다.
        var zero = try makeBatch(lines: [], machines: [], stock: ["whipped-cream": 1], energyLimit: 0)
        #expect(try zero.offer(["whipped-cream"]).isAdopted)
        #expect(throws: RecipeOrderBatch.BatchError.invalidEnergyLimit(-1)) { try makeBatch(energyLimit: -1) }
    }

    @Test func productionLimitIsCheckedBeforeEnergyLimitAndEachRejectionIsAtomic() throws {
        var batch = try makeBatch(lines: [.drink], machines: [], limit: 3, energyLimit: 1)
        let snapshot = batch
        #expect(try batch.offer(["whipped-cream"]) == .overLimit(required: 4, remaining: 3))
        #expect(batch == snapshot)
        var energyFirst = try makeBatch(lines: [.drink], machines: [], limit: 4, energyLimit: 4)
        #expect(try energyFirst.offer(["whipped-cream"]) == .overEnergyLimit(required: 5, remaining: 4))
        #expect(energyFirst.productionValue == 0)
    }

    @Test func unavailableAndErrorsLeaveEnergyUntouched() throws {
        var batch = try makeBatch(lines: [], machines: [], energyLimit: 10)
        let snapshot = batch
        #expect(try batch.offer(["whipped-cream"]) == .unavailable(missingLines: [.drink], lockedMachines: []))
        #expect(throws: RecipePlanner.PlanError.missing(item: "unknown-1")) { try batch.offer(["unknown-1"]) }
        #expect(batch == snapshot)
    }

    @Test func reservedCreamIsNotUsedAndMilkReservationKeepsMixedSoupEnergyZero() throws {
        var creamHeld = try makeBatch(lines: [.drink], machines: [], stock: ["whipped-cream": 1],
                                      reserved: ["whipped-cream": 1])
        let plan1 = try plan(creamHeld.offer(["whipped-cream"]))
        #expect(plan1?.stockUsed.isEmpty == true)
        #expect(try plan1?.conversionEnergy() == 1)
        // 우유로 만드는 수프(믹서)는 더블 터치 변환이 아니므로 변환 에너지가 없다.
        var soup = try makeBatch(lines: [.mushroom], machines: [.mixer], stock: ["drink-3": 2],
                                 reserved: ["drink-3": 1])
        let soupPlan = try plan(soup.offer(["mushroom-6"]))
        #expect(try soupPlan?.conversionEnergy() == 0)
        #expect(try soupPlan?.totalEnergyAtX1() == soupPlan?.productionValue)
        #expect(soup.reserved == ["drink-3": 1])
    }

    @Test func duplicateAndMixedSoupWithConversionCandidates() throws {
        // 같은 크림을 두 번 요구하면 변환도 두 번이다. 우유 재고 1개는 한 번만 소비한다.
        var batch = try makeBatch(lines: [.drink], machines: [], stock: ["drink-3": 1])
        let twice = try plan(batch.offer(["whipped-cream", "whipped-cream"]))
        #expect(twice?.crafted == ["whipped-cream": 2])
        #expect(try twice?.conversionEnergy() == 2)
        #expect(twice?.productionValue == 4)
        #expect(try twice?.totalEnergyAtX1() == 6)
        // 혼합 수프 계획의 믹서 변환은 에너지에 들어가지 않는다.
        var mixed = try makeBatch(lines: [.mushroom, .drink], machines: [.mixer], stock: ["drink-3": 1])
        let outcome = try mixed.offer(["mushroom-6", "whipped-cream"])
        guard case .adopted(let mixedPlan, _) = outcome else { Issue.record("not adopted"); return }
        #expect(try mixedPlan.conversionEnergy() == 1)
    }

    @Test func conversionEnergyCountsOnlyDoubleTouchResultsAndDetectsOverflow() throws {
        let allResults = Dictionary(uniqueKeysWithValues:
            DoubleTouchIngredient.allCases.map { ($0.result.rawValue, 2) })
        var crafted = allResults
        crafted["fresh-cream"] = 99
        crafted["dish-mixer-001"] = 99
        let counted = RecipePlanner.Plan(rawProduction: [:], crafted: crafted, stockUsed: [:], remainingStock: [:],
                                         productionValue: 7, stockValue: 0, totalValue: 7)
        #expect(try counted.conversionEnergy() == 2 * DoubleTouchIngredient.allCases.count * DoubleTouchConversion.energyCost)
        #expect(try counted.totalEnergyAtX1() == 7 + 10)
        let huge = RecipePlanner.Plan(rawProduction: [:], crafted: ["whipped-cream": Int.max, "beet-sprout": 1],
                                      stockUsed: [:], remainingStock: [:], productionValue: 0, stockValue: 0,
                                      totalValue: 0)
        #expect(throws: RecipePlanner.PlanError.overflow) { try huge.conversionEnergy() }
        let nearMax = RecipePlanner.Plan(rawProduction: [:], crafted: ["whipped-cream": 1], stockUsed: [:],
                                         remainingStock: [:], productionValue: Int.max, stockValue: 0,
                                         totalValue: Int.max)
        #expect(throws: RecipePlanner.PlanError.overflow) { try nearMax.totalEnergyAtX1() }
    }
}
