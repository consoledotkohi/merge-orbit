import Testing
@testable import MergeOrbitCore

struct RecipeOrderBatchTests {
    private let allLines = Set(ProductionLine.allCases)
    private let allMachines = Set(KitchenMachine.allCases)

    private func makeBatch(lines: Set<ProductionLine>? = nil, machines: Set<KitchenMachine>? = nil,
                           stock: [String: Int] = [:], reserved: [String: Int] = [:],
                           limit: Int? = nil) throws -> RecipeOrderBatch {
        try RecipeOrderBatch(installedLines: lines ?? allLines, unlockedMachines: machines ?? allMachines,
                             stock: stock, reserved: reserved, productionLimit: limit)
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
}
