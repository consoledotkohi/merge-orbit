/// 12단계 일반 주문 후보를 한 건씩 차례로 심사하는 순수 값 타입.
/// `OrderCandidateInventory`가 후보마다 보드 재고에서 커밋된 요구를 빼 가며 다음 후보를 보게 하는 것과 같은 흐름이며,
/// 여기서는 같은 일을 `RecipeAvailability.evaluate`의 계획(`Plan.remainingStock`)으로 한다.
/// 저장·주문 발급·보상·UI와 무관하고, 별도 난도 정책이나 주문 모드를 만들지 않는다.
///
/// 정책
/// - 후보 한 건은 1~2개 품목이며 품목마다 1개다. 같은 ID가 두 번 나와도 그만큼 각각 소비한다.
/// - 조달 가능 여부와 계획은 `RecipeAvailability.evaluate` 결과를 그대로 쓴다.
/// - `productionLimit`은 외부에서 주는 선택적 상한이다. 채택한 후보들의 `productionValue` 누적합이
///   한도를 넘으면 거절하고, 같으면(경계) 채택한다. nil이면 제한이 없다.
/// - 거절(`unavailable`, `overLimit`)과 오류(throw)는 상태를 바꾸지 않는다. 채택할 때만
///   재고를 `plan.remainingStock`으로 바꾸고 `productionValue`를 누적한다. 예약분(`reserved`)은 그대로 유지한다.
///   남은 재고에는 예약분이 포함돼 있으므로 다음 후보도 `재고 - 예약`만 쓰고 예약을 다시 빼지 않는다.
/// - 설치 계열·해금 기기는 호출자가 바꿀 수 있다(예: 가공기 해금 뒤 같은 후보 재시도).
public struct RecipeOrderBatch: Equatable, Sendable {
    public enum BatchError: Error, Equatable, Sendable {
        /// 후보 품목 수가 1~2개가 아니다.
        case invalidCandidate(itemCount: Int)
        /// 생산량 한도가 음수다.
        case invalidLimit(Int)
        /// 누적 생산값이 `Int` 범위를 넘는다.
        case overflow
    }

    public enum Outcome: Equatable, Sendable {
        /// 채택됨. 상태에 반영했다.
        case adopted(RecipePlanner.Plan, usesMixerSoup: Bool)
        /// 설치되지 않은 계열이나 잠긴 기기 때문에 조달 불가. 상태는 그대로다.
        case unavailable(missingLines: Set<ProductionLine>, lockedMachines: Set<KitchenMachine>)
        /// 생산량 한도 초과. `required`는 이 후보의 생산값, `remaining`은 남은 한도. 상태는 그대로다.
        case overLimit(required: Int, remaining: Int)

        public var isAdopted: Bool {
            if case .adopted = self { return true }
            return false
        }
    }

    public var installedLines: Set<ProductionLine>
    public var unlockedMachines: Set<KitchenMachine>
    /// 다음 후보가 볼 재고. 채택할 때마다 계획의 `remainingStock`으로 바뀐다.
    public private(set) var stock: [String: Int]
    /// 기존 예약분. 바뀌지 않는다.
    public let reserved: [String: Int]
    /// 채택한 후보들의 새 생산 환산값 누적.
    public private(set) var productionValue = 0
    public let productionLimit: Int?

    public init(installedLines: Set<ProductionLine>, unlockedMachines: Set<KitchenMachine>,
                stock: [String: Int] = [:], reserved: [String: Int] = [:],
                productionLimit: Int? = nil) throws {
        if let productionLimit, productionLimit < 0 { throw BatchError.invalidLimit(productionLimit) }
        self.installedLines = installedLines
        self.unlockedMachines = unlockedMachines
        self.stock = stock
        self.reserved = reserved
        self.productionLimit = productionLimit
    }

    /// 후보 한 건을 심사한다. 채택일 때만 상태가 바뀐다.
    public mutating func offer(_ itemIDs: [String]) throws -> Outcome {
        guard (1...2).contains(itemIDs.count) else { throw BatchError.invalidCandidate(itemCount: itemIDs.count) }
        let result = try RecipeAvailability.evaluate(requests: itemIDs.map { .init(item: $0, count: 1) },
                                                     installedLines: installedLines,
                                                     unlockedMachines: unlockedMachines,
                                                     stock: stock, reserved: reserved)
        switch result {
        case .unavailable(let lines, let machines):
            return .unavailable(missingLines: lines, lockedMachines: machines)
        case .available(let plan, let usesMixerSoup):
            let (total, overflow) = productionValue.addingReportingOverflow(plan.productionValue)
            if overflow { throw BatchError.overflow }
            if let productionLimit, total > productionLimit {
                return .overLimit(required: plan.productionValue, remaining: productionLimit - productionValue)
            }
            stock = plan.remainingStock
            productionValue = total
            return .adopted(plan, usesMixerSoup: usesMixerSoup)
        }
    }
}
