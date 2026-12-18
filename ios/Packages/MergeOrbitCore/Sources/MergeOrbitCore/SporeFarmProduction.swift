/// 포자 농장 해금 이후의 생산 계열 확률.
public enum SporeFarmProduction {
    public static let mushroomPercent = 50
    public static let dumplingPercent = 100 - mushroomPercent

    static func chooseLine<R: RandomNumberGenerator>(chapter: Int, using rng: inout R) -> ProductionLine {
        guard chapter >= ItemChain.sporeFarm.unlockChapter else { return .mushroom }

        // 최하위 비트로 균등한 50% 구간 두 개 중 하나를 고른다.
        let roll = Int(rng.next() & 1) * (100 / 2)
        return roll < mushroomPercent ? .mushroom : .dumpling
    }
}
