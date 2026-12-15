import Foundation

/** O1 에너지 충전 수단. 잔여 횟수는 수단마다 따로 세고 기기 현지 05:00에 갱신한다 */
public enum EnergyRefillSource: String, CaseIterable, Codable, Sendable {
    /** 다이아로 +100, 에너지 0~99 */
    case darkMatter
    /** 선택 광고 보상 +20, 하루 2회, 에너지 0~979 */
    case ad
    /** 정기 보급 +100, 하루 1회, 에너지 0~899 */
    case supply

    public var amount: Int {
        switch self {
        case .darkMatter: 100
        case .ad: 20
        case .supply: 100
        }
    }

    /** 다이아 즉시 충전에는 일일 횟수 상한이 없어 Int.max를 돌려준다. */
    public var dailyLimit: Int {
        switch self {
        case .darkMatter: .max
        case .ad: 2
        case .supply: 1
        }
    }

    /** 첫 구매 가격. 현재 가격은 게임에서 견적을 조회한다. */
    public var darkMatterCost: Int { self == .darkMatter ? 10 : 0 }

    /** 지급 직전 에너지가 이 범위 안일 때만 충전한다 */
    public var allowedEnergy: ClosedRange<Int> {
        switch self {
        case .darkMatter: 0...(Energy.maximum - 1)
        case .ad, .supply: 0...(Energy.capacity - amount)
        }
    }
}

/** 충전할 수 없는 이유. 어떤 경우에도 재화와 횟수는 줄지 않는다 */
public enum EnergyRefillBlock: Error, Equatable, Sendable {
    /** 허용 범위를 넘는 에너지 (다이아 100 이상, 광고 980 이상, 보급 900 이상) */
    case energyTooHigh
    /** 오늘 횟수 소진 */
    case limitReached
    case notEnoughDarkMatter
    /** 확인한 견적이 현재 구매 차례와 다름 */
    case costChanged
    case boardFull
    /** 광고 보상을 확인할 수 없음 (본앱 미연동 포함) */
    case adUnavailable
    /** 유효한 정기 보급 이용자로 확인되지 않음 (본앱 미연동 포함) */
    case notEligible
    /** 같은 수단의 충전이 이미 진행 중 */
    case inProgress
    case cancelled
    /** 이미 지급한 광고 보상 */
    case duplicateReward
}

/** 지급을 허락하는 근거. 광고와 보급은 외부에서 확인한 값만 받는다 */
public enum EnergyRefillAuthorization: Equatable, Sendable {
    /** 기존 호출용 가격 상한. 구매 차례를 확인하려면 darkMatterQuote를 사용한다. */
    case darkMatter(maxCost: Int)
    case darkMatterQuote(EnergyPurchaseQuote)
    /** 광고 SDK가 보상 획득을 확인한 고유 토큰 */
    case adReward(token: String)
    /** 정기 보급 자격 확인 결과 */
    case supply(verified: Bool)
}

public struct EnergyRefillStatus: Equatable, Sendable {
    public let source: EnergyRefillSource
    public let amount: Int
    public let cost: Int
    public let remaining: Int
    public let quote: EnergyPurchaseQuote?
    public let block: EnergyRefillBlock?
    public var isAvailable: Bool { block == nil }
}

public struct EnergyRefillResult: Equatable, Sendable {
    public let source: EnergyRefillSource
    public let amount: Int
    public let energyBefore: Int
    public let energyAfter: Int
    public let darkMatterSpent: Int
    public let remaining: Int
}

/** 광고 보상 요청 결과 */
public enum AdRewardOutcome: Equatable, Sendable {
    case rewarded(token: String)
    case cancelled
    case unavailable
}

/** 선택 광고 제공자. 실광고 연동 전까지 본앱은 UnavailableAdRewards를 쓴다 */
public protocol AdRewardProviding: Sendable {
    var isAvailable: Bool { get }
    func requestEnergyReward() async -> AdRewardOutcome
}

/** 정기 보급 자격 확인. 결제 연동 전까지 본앱은 UnverifiedSupply를 쓴다 */
public protocol SupplyEligibilityProviding: Sendable {
    func isEligible(now: Date) -> Bool
}

public struct UnavailableAdRewards: AdRewardProviding {
    public init() {}
    public var isAvailable: Bool { false }
    public func requestEnergyReward() async -> AdRewardOutcome { .unavailable }
}

public struct UnverifiedSupply: SupplyEligibilityProviding {
    public init() {}
    public func isEligible(now: Date) -> Bool { false }
}

/** 다이아 구매 차례를 확인하는 견적. 같은 가격이어도 구매 후에는 다시 조회한다. */
public struct EnergyPurchaseQuote: Equatable, Sendable {
    enum Product: Sendable { case refill, box }

    let product: Product
    public let cost: Int
    public let usedToday: Int
    public let nextReset: Date
    public let block: EnergyRefillBlock?
    public var isAvailable: Bool { block == nil }

    func matches(_ current: Self) -> Bool {
        product == current.product && nextReset == current.nextReset
            && usedToday == current.usedToday && cost == current.cost
    }
}
