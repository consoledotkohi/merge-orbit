/// 얼음 혜성 탱크의 생산 계열 확률.
public enum CometTankProduction {
    public static let drinkPercent = 75
    public static let iceCreamPercent = 100 - drinkPercent

    static func chooseLine<R: RandomNumberGenerator>(using rng: inout R) -> ProductionLine {
        // 하위 2비트로 균등한 25% 구간 네 개 중 하나를 고른다.
        let roll = Int(rng.next() & 3) * (100 / 4)
        return roll < drinkPercent ? .drink : .iceCream
    }
}
