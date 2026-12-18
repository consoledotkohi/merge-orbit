/// 일반 주문용 가공 레시피 계산기. 외부 의존과 저장 상태가 없는 순수 계산이다.
///
/// 정책
/// - 재고는 `stock - reserved`(0 미만은 0)만 쓸 수 있고, 요청은 입력 순서대로 같은 재고에서 차례로 차감한다.
///   그래서 같은 재고를 두 요청이나 두 재료 칸이 중복으로 쓰지 못한다.
/// - 재료 한 개를 구할 때 가용 재고(중간 가공품 포함)를 먼저 쓰고, 없으면 직접 생산, 그다음 가공 순서다.
/// - 한 품목이 기본 생산값과 레시피를 모두 가지면 **직접 생산이 우선**이며 그 레시피는 쓰지 않는다.
///   재고가 있으면 그 재고가 더 먼저다.
/// - 같은 재료가 한 레시피에 여러 번 있으면 그 개수만큼 정확히 소비한다.
/// - 어떤 오류든 결과를 돌려주지 않는다(전부 아니면 전무). 입력은 값 타입이라 호출자의 데이터는 바뀌지 않는다.
public enum RecipePlanner {
    public static let maxIngredients = 4
    public static let maxRequests = 100
    public static let maxCountPerRequest = 999
    static let maxVisits = 100_000
    /// 재귀 깊이 상한. 실제 데이터의 가공 깊이는 9단계 이하다.
    public static let maxDepth = 64

    public struct Request: Equatable, Sendable {
        public let item: String
        public let count: Int
        public init(item: String, count: Int = 1) {
            self.item = item
            self.count = count
        }
    }

    public enum PlanError: Error, Equatable, Sendable {
        case invalidRequest(item: String, count: Int)
        case tooManyRequests
        case invalidBaseValue(item: String)
        case invalidRecipe(item: String)
        case invalidQuantity(item: String)
        case missing(item: String)
        case cycle(item: String)
        case overflow
        case tooLarge
        case tooDeep
    }

    public struct Plan: Equatable, Sendable {
        /// 새로 직접 생산해야 하는 원재료 개수.
        public let rawProduction: [String: Int]
        /// 가공으로 새로 만들어야 하는 품목 개수.
        public let crafted: [String: Int]
        /// 사용한 재고 개수(원재료와 중간 가공품 모두).
        public let stockUsed: [String: Int]
        /// 계획 적용 후 재고. 예약분은 그대로 포함한다.
        public let remainingStock: [String: Int]
        /// 새로 생산할 원재료의 기본 생산값 합.
        public let productionValue: Int
        /// 재고로 대체한 품목을 원재료로 환산한 값 합.
        public let stockValue: Int
        /// 요청 전체의 원재료 환산값(재고 사용 여부와 무관). `productionValue + stockValue`.
        public let totalValue: Int
    }

    /// 품목 하나를 재고 없이 만들 때의 원재료 환산값.
    public static func unitValue(of item: String,
                                 baseValues: [String: Int],
                                 recipes: [String: [String]]) throws -> Int {
        var state = State(available: [:])
        return try state.fullValue(item, path: [], baseValues: baseValues, recipes: recipes)
    }

    public static func plan(requests: [Request],
                            baseValues: [String: Int],
                            recipes: [String: [String]],
                            stock: [String: Int] = [:],
                            reserved: [String: Int] = [:],
                            referenceBaseValues: [String: Int]? = nil) throws -> Plan {
        guard requests.count <= maxRequests else { throw PlanError.tooManyRequests }
        for request in requests where request.count < 1 || request.count > maxCountPerRequest {
            throw PlanError.invalidRequest(item: request.item, count: request.count)
        }
        var available: [String: Int] = [:]
        for (item, count) in stock {
            guard count >= 0 else { throw PlanError.invalidQuantity(item: item) }
            guard let held = reserved[item] else { available[item] = count; continue }
            guard held >= 0 else { throw PlanError.invalidQuantity(item: item) }
            available[item] = max(0, count - held)
        }
        for (item, held) in reserved where held < 0 { throw PlanError.invalidQuantity(item: item) }

        var state = State(available: available, referenceBases: referenceBaseValues)
        for request in requests {
            for _ in 0..<request.count {
                _ = try state.resolve(request.item, path: [], baseValues: baseValues, recipes: recipes)
            }
        }
        var remaining = stock
        for (item, used) in state.stockUsed { remaining[item, default: 0] -= used }
        // 두 값은 각각 안전해도 합은 넘칠 수 있으므로 Plan을 만들기 전에 검사한다.
        let (total, overflow) = state.productionValue.addingReportingOverflow(state.stockValue)
        if overflow { throw PlanError.overflow }
        return Plan(rawProduction: state.raw, crafted: state.crafted, stockUsed: state.stockUsed,
                    remainingStock: remaining, productionValue: state.productionValue,
                    stockValue: state.stockValue, totalValue: total)
    }

    private struct State {
        var available: [String: Int]
        var raw: [String: Int] = [:]
        var crafted: [String: Int] = [:]
        var stockUsed: [String: Int] = [:]
        var productionValue = 0
        var stockValue = 0
        var visits = 0
        var valueCache: [String: Int] = [:]
        /// 재고로 대체한 품목의 환산값을 매길 기준 기본값. nil이면 계획에 쓰는 기본값과 같다.
        let referenceBases: [String: Int]?

        init(available: [String: Int], referenceBases: [String: Int]? = nil) {
            self.available = available
            self.referenceBases = referenceBases
        }

        mutating func resolve(_ item: String, path: [String],
                              baseValues: [String: Int], recipes: [String: [String]]) throws -> Int {
            try visit()
            guard path.count < RecipePlanner.maxDepth else { throw PlanError.tooDeep }
            if let have = available[item], have > 0 {
                let value = try fullValue(item, path: path, baseValues: referenceBases ?? baseValues, recipes: recipes)
                available[item] = have - 1
                stockUsed[item, default: 0] += 1
                stockValue = try Self.add(stockValue, value)
                return value
            }
            guard !path.contains(item) else { throw PlanError.cycle(item: item) }
            if let base = baseValues[item] {
                guard base > 0 else { throw PlanError.invalidBaseValue(item: item) }
                raw[item, default: 0] += 1
                productionValue = try Self.add(productionValue, base)
                return base
            }
            guard let parts = recipes[item] else { throw PlanError.missing(item: item) }
            guard (1...RecipePlanner.maxIngredients).contains(parts.count) else {
                throw PlanError.invalidRecipe(item: item)
            }
            var total = 0
            for part in parts {
                // self를 변경하는 호출을 먼저 끝낸 뒤 합산한다(독점 접근 겹침 방지).
                let value = try resolve(part, path: path + [item], baseValues: baseValues, recipes: recipes)
                total = try Self.add(total, value)
            }
            crafted[item, default: 0] += 1
            return total
        }

        mutating func fullValue(_ item: String, path: [String],
                                baseValues: [String: Int], recipes: [String: [String]]) throws -> Int {
            try visit()
            guard path.count < RecipePlanner.maxDepth else { throw PlanError.tooDeep }
            if let cached = valueCache[item] { return cached }
            guard !path.contains(item) else { throw PlanError.cycle(item: item) }
            let value: Int
            if let base = baseValues[item] {
                guard base > 0 else { throw PlanError.invalidBaseValue(item: item) }
                value = base
            } else if let parts = recipes[item] {
                guard (1...RecipePlanner.maxIngredients).contains(parts.count) else {
                    throw PlanError.invalidRecipe(item: item)
                }
                var total = 0
                for part in parts {
                    let partValue = try fullValue(part, path: path + [item],
                                                  baseValues: baseValues, recipes: recipes)
                    total = try Self.add(total, partValue)
                }
                value = total
            } else {
                throw PlanError.missing(item: item)
            }
            valueCache[item] = value
            return value
        }

        private mutating func visit() throws {
            visits += 1
            if visits > RecipePlanner.maxVisits { throw PlanError.tooLarge }
        }

        private static func add(_ lhs: Int, _ rhs: Int) throws -> Int {
            let (sum, overflow) = lhs.addingReportingOverflow(rhs)
            if overflow { throw PlanError.overflow }
            return sum
        }
    }
}

// MARK: - 실제 카탈로그 연결

extension RecipePlanner {
    /// 생산기 13계열 12단계 156개. 기본 생산값은 합치기 가치와 같은 2^(level-1)이다.
    public static let catalogBaseValues: [String: Int] =
        Dictionary(uniqueKeysWithValues: ProductionCatalog.entries.map { ($0.id, 1 << ($0.level - 1)) })

    /// 가공 레시피 전체: 더블터치 5종, 합치기 4종, 가공기 306개.
    /// 결과 ID가 기본 품목과 겹치는 조합(`mushroom-6` 버섯 수프)은 직접 생산 우선 정책으로 레시피가 쓰이지 않는다.
    public static let catalogRecipes: [String: [String]] = {
        var table: [String: [String]] = [:]
        for source in DoubleTouchIngredient.allCases {
            table[source.result.rawValue] = [RecipePlanner.canonicalID(source.assetNames.last ?? "")]
        }
        for item in ConvertedIngredient.allCases {
            if let merged = item.merged { table[merged.rawValue] = [item.rawValue, item.rawValue] }
        }
        for recipe in KitchenCatalog.recipes where table[recipe.outputID] == nil {
            table[recipe.outputID] = recipe.inputIDs.map { RecipePlanner.canonicalID($0) }
        }
        return table
    }()

    /// 구버전 새싹 `hydrofarm-2`를 `vegetable-2`로 통일한다.
    public static func canonicalID(_ id: String) -> String {
        DoubleTouchIngredient.sprout.assetNames.contains(id) ? "vegetable-2" : id
    }

    /// 기본 생산도 되고 믹서 가공도 되는 모호한 품목 ID(버섯 수프). 12단계 명세상 합치기와 믹서 모두 가능하다.
    public static let mixerSoupID = "mushroom-6"

    /// `mixerSoupID`를 직접 생산 대상에서 빼, 믹서 레시피(버섯 묶음 + 우유)로 만들 수 있게 한 기본값 표.
    private static let mixerSoupBaseValues: [String: Int] =
        catalogBaseValues.filter { $0.key != mixerSoupID }

    /// 실제 데이터로 계획한다. 요청·재고·예약의 새싹 ID는 하나로 합쳐 센다.
    ///
    /// - `allowMixerSoup`: 기본 false. 완성 버섯 수프(`mushroom-6`)는 어느 경우든 가용 재고를 먼저 쓴다.
    ///   재고가 부족할 때 false면 직접 생산(기본값 32)으로, true면 믹서 레시피
    ///   버섯 묶음(`mushroom-5`, 16) + 우유(`drink-3`, 4) = 20으로 만든다.
    ///   재고로 대체한 품목의 환산값(`stockValue`)은 옵션과 무관하게 기준값(수프 32)으로 센다.
    ///   요청 항목뿐 아니라 스테이크 정식·버섯 수프 세트 같은 가공 재료 안의 버섯 수프에도 똑같이 적용한다.
    public static func planCatalog(requests: [Request],
                                   stock: [String: Int] = [:],
                                   reserved: [String: Int] = [:],
                                   allowMixerSoup: Bool = false) throws -> Plan {
        try plan(requests: requests.map { Request(item: canonicalID($0.item), count: $0.count) },
                 baseValues: allowMixerSoup ? mixerSoupBaseValues : catalogBaseValues,
                 recipes: catalogRecipes,
                 stock: try canonical(stock), reserved: try canonical(reserved),
                 referenceBaseValues: catalogBaseValues)
    }

    /// 품목 하나를 재고 없이 만들 때의 원재료 환산값. 기준값이므로 `mushroom-6`는 항상 직접 생산 32이며,
    /// 믹서로 만드는 20은 `planCatalog(allowMixerSoup: true)`의 실제 생산 비용에만 반영된다.
    public static func catalogUnitValue(of item: String) throws -> Int {
        try unitValue(of: canonicalID(item), baseValues: catalogBaseValues, recipes: catalogRecipes)
    }

    private static func canonical(_ counts: [String: Int]) throws -> [String: Int] {
        var merged: [String: Int] = [:]
        for (id, count) in counts {
            guard count >= 0 else { throw PlanError.invalidQuantity(item: id) }
            let key = canonicalID(id)
            guard let existing = merged[key] else { merged[key] = count; continue }
            let (sum, overflow) = existing.addingReportingOverflow(count)
            if overflow { throw PlanError.overflow }
            merged[key] = sum
        }
        return merged
    }
}
