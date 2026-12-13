import Foundation

/** O1 에너지 충전 수단. 잔여 횟수는 수단마다 따로 세고 기기 현지 05:00에 갱신한다 */
public enum EnergyRefillSource: String, CaseIterable, Codable, Sendable {
    /** 다크 매터 20개로 +100, 하루 2회, 에너지 0~99 */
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

    public var dailyLimit: Int {
        switch self {
        case .darkMatter: 2
        case .ad: 2
        case .supply: 1
        }
    }

    public var darkMatterCost: Int { self == .darkMatter ? 20 : 0 }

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
    /** 허용 범위를 넘는 에너지 (다크 매터 100 이상, 광고 980 이상, 보급 900 이상) */
    case energyTooHigh
    /** 오늘 횟수 소진 */
    case limitReached
    case notEnoughDarkMatter
    /** 확인창에서 본 가격보다 비싸짐 */
    case costChanged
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
    /** 사용자가 확인창에서 본 다크 매터 가격 */
    case darkMatter(maxCost: Int)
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
