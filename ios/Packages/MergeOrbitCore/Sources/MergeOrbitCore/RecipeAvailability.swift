/// 설치된 생산기 계열과 해금된 가공 기기로 레시피 요청을 조달할 수 있는지 판단하는 순수 계산.
/// 저장·주문 발급·보상·UI와 무관하며 입력은 값 타입이라 호출자의 데이터를 바꾸지 않는다.
///
/// 정책
/// - 계산은 `RecipePlanner.planCatalog`의 `rawProduction`과 `crafted`만 근거로 한다.
///   재고(예약 제외)로 충당한 품목은 계획에 나오지 않으므로 생산기도 기기도 요구하지 않는다.
/// - 직접 생산해야 하는 원재료는 그 계열의 생산기가 설치돼 있어야 한다.
/// - 새로 가공해야 하는 품목 중 `KitchenCatalog`에 등록된 것은 그 기기가 해금돼 있어야 한다.
///   더블 터치·동일 재료 합치기 결과(`ConvertedIngredient`)는 기기가 필요 없다.
/// - 버섯 수프(`RecipePlanner.mixerSoupID`)는 직접 생산, 전량 믹서, 일부 믹서(혼합) 계획을 모두 만들어
///   가능한 것 중 새 생산 환산값(`productionValue`)이 적은 쪽을 쓴다. 같으면 앞의 후보(직접 → 전량 → 혼합)를 고른다.
///   혼합 계획은 우유 같은 재료 계열이 없을 때 남는 재고로 만들 수 있는 수량만 믹서로 바꾼다.
/// - 등록되지 않은 ID는 불가능으로 숨기지 않고 오류로 던진다. 플래너 오류도 그대로 전달한다.
public enum RecipeAvailability {
    public enum AvailabilityError: Error, Equatable, Sendable {
        /// 생산기 계열을 알 수 없는 원재료 ID.
        case unknownRawItem(String)
        /// 기기도 변환 규칙도 없는 가공 품목 ID.
        case unknownCraftedItem(String)
    }

    public enum Result: Equatable, Sendable {
        /// 조달 가능. `usesMixerSoup`은 버섯 수프를 믹서 경로로 만드는 계획일 때만 true.
        case available(RecipePlanner.Plan, usesMixerSoup: Bool)
        /// 조달 불가. 가장 적게 막히는 경로의 부족분이다.
        case unavailable(missingLines: Set<ProductionLine>, lockedMachines: Set<KitchenMachine>)

        public var plan: RecipePlanner.Plan? {
            if case .available(let plan, _) = self { return plan }
            return nil
        }

        public var isAvailable: Bool { plan != nil }
    }

    /// 결과 ID → 필요한 기기. 기기가 필요 없는 변환 결과는 포함하지 않는다. 중복 ID는 먼저 나온 쪽이 이긴다.
    private static let machineByOutputID: [String: KitchenMachine] =
        Dictionary(KitchenCatalog.recipes.map { ($0.outputID, $0.machine) }, uniquingKeysWith: { first, _ in first })

    public static func evaluate(requests: [RecipePlanner.Request],
                                installedLines: Set<ProductionLine>,
                                unlockedMachines: Set<KitchenMachine>,
                                stock: [String: Int] = [:],
                                reserved: [String: Int] = [:]) throws -> Result {
        // 후보 순서가 곧 동률 우선순위다: 직접 생산 → 전량 믹서 → 일부 믹서(혼합).
        let direct = try RecipePlanner.planCatalog(requests: requests, stock: stock, reserved: reserved)
        var candidates = [direct,
                          try RecipePlanner.planCatalog(requests: requests, stock: stock, reserved: reserved,
                                                        allowMixerSoup: true)]
        if let mixed = try mixedPlan(from: direct, installedLines: installedLines,
                                     unlockedMachines: unlockedMachines, stock: stock, reserved: reserved) {
            candidates.append(mixed)
        }
        var best: RecipePlanner.Plan?
        var fallback: (lines: Set<ProductionLine>, machines: Set<KitchenMachine>)?
        for plan in candidates {
            let blockers = try missing(in: plan, installedLines: installedLines, unlockedMachines: unlockedMachines)
            if blockers.lines.isEmpty && blockers.machines.isEmpty {
                if best == nil || plan.productionValue < best!.productionValue { best = plan }
            } else if fallback == nil
                        || blockers.lines.count + blockers.machines.count
                            < fallback!.lines.count + fallback!.machines.count {
                fallback = blockers
            }
        }
        if let best { return .available(best, usesMixerSoup: (best.crafted[RecipePlanner.mixerSoupID] ?? 0) > 0) }
        // 후보가 모두 막혔다면 fallback이 반드시 채워진다.
        let blocked = fallback ?? (lines: [], machines: [])
        return .unavailable(missingLines: blocked.lines, lockedMachines: blocked.machines)
    }

    /// 직접 생산 계획에서 새로 생산할 수프 중 일부만 믹서 레시피로 바꾼 혼합 계획.
    /// 바꿀 수 있는 수량은 설치되지 않은 계열의 재료를 직접 계획이 쓰고 남긴 재고(예약 제외)로 제한한다.
    /// 설치된 계열의 재료는 남은 재고를 먼저 쓰고 모자란 만큼 직접 생산한다. 요청 수만큼 계획을 반복하지 않고
    /// 직접 계획의 수치를 바꾼 수량만큼 고쳐 쓴다. 바꿀 수 없으면 nil.
    private static func mixedPlan(from direct: RecipePlanner.Plan,
                                  installedLines: Set<ProductionLine>,
                                  unlockedMachines: Set<KitchenMachine>,
                                  stock: [String: Int], reserved: [String: Int]) throws -> RecipePlanner.Plan? {
        let soup = RecipePlanner.mixerSoupID
        let bases = RecipePlanner.catalogBaseValues
        guard let shortage = direct.rawProduction[soup], shortage > 0,
              let recipe = KitchenCatalog.recipes.first(where: { $0.outputID == soup && $0.machine == .mixer }),
              unlockedMachines.contains(recipe.machine), let soupValue = bases[soup] else { return nil }
        var parts: [String: Int] = [:]
        for id in recipe.inputIDs {
            guard bases[id] != nil else { return nil } // 재료가 가공품이면 지원하지 않는다.
            parts[id, default: 0] += 1
        }
        func spare(_ id: String) -> Int {
            max(0, max(0, (stock[id] ?? 0) - max(0, reserved[id] ?? 0)) - (direct.stockUsed[id] ?? 0))
        }
        var count = shortage
        for (id, perSoup) in parts {
            guard let entry = ProductionCatalog.entry(id: id) else { throw AvailabilityError.unknownRawItem(id) }
            if !installedLines.contains(entry.line) { count = min(count, spare(id) / perSoup) }
        }
        guard count > 0 else { return nil }

        let soupSaving = try mul(count, soupValue)
        var raw = direct.rawProduction
        var crafted = direct.crafted
        var used = direct.stockUsed
        var remaining = direct.remainingStock
        var productionValue = direct.productionValue - soupSaving
        var stockValue = direct.stockValue
        raw[soup] = shortage == count ? nil : shortage - count
        crafted[soup, default: 0] += count
        for (id, perSoup) in parts {
            let need = try mul(count, perSoup)
            let fromStock = min(need, spare(id))
            let produced = need - fromStock
            if produced > 0 {
                raw[id, default: 0] += produced
                productionValue = try add(productionValue, try mul(produced, bases[id] ?? 0))
            }
            if fromStock > 0 {
                used[id, default: 0] += fromStock
                remaining[id, default: 0] -= fromStock
                stockValue = try add(stockValue, try mul(fromStock, bases[id] ?? 0))
            }
        }
        return RecipePlanner.Plan(rawProduction: raw, crafted: crafted, stockUsed: used, remainingStock: remaining,
                                  productionValue: productionValue, stockValue: stockValue,
                                  totalValue: try add(productionValue, stockValue))
    }

    private static func add(_ lhs: Int, _ rhs: Int) throws -> Int {
        let (sum, overflow) = lhs.addingReportingOverflow(rhs)
        if overflow { throw RecipePlanner.PlanError.overflow }
        return sum
    }

    private static func mul(_ lhs: Int, _ rhs: Int) throws -> Int {
        let (product, overflow) = lhs.multipliedReportingOverflow(by: rhs)
        if overflow { throw RecipePlanner.PlanError.overflow }
        return product
    }

    private static func missing(in plan: RecipePlanner.Plan,
                                installedLines: Set<ProductionLine>,
                                unlockedMachines: Set<KitchenMachine>) throws
        -> (lines: Set<ProductionLine>, machines: Set<KitchenMachine>) {
        var lines: Set<ProductionLine> = []
        for (id, count) in plan.rawProduction where count > 0 {
            guard let entry = ProductionCatalog.entry(id: id) else { throw AvailabilityError.unknownRawItem(id) }
            if !installedLines.contains(entry.line) { lines.insert(entry.line) }
        }
        var machines: Set<KitchenMachine> = []
        for (id, count) in plan.crafted where count > 0 {
            if let machine = machineByOutputID[id] {
                if !unlockedMachines.contains(machine) { machines.insert(machine) }
            } else if RecipePlanner.catalogRecipes[id] == nil {
                throw AvailabilityError.unknownCraftedItem(id)
            }
        }
        return (lines, machines)
    }
}
