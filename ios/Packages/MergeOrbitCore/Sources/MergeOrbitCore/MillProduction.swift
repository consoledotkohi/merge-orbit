/// 별가루 제분소의 생산 계열 확률.
///
/// 3장 「빛버섯 정원」(`Building.garden`)을 완공하면 열린다. 판정은 저장된 건물 완공 상태만 보므로
/// 이미 정원을 완공한 기존 저장도 장 번호와 무관하게 같은 결과를 낸다.
/// 생산 연결은 `Cell.mill`이 탭될 때 `MergeGame.tapGeneratorCell`에서 이 판정을 부른다.
public enum MillProduction {
    public static let doughPercent = 50
    public static let noodlePercent = 100 - doughPercent

    /// 제분소 해금 조건인 건물(3장 35 빛버섯 정원).
    static let unlockBuildingID = Building.garden

    /// 완공 여부만으로 판정한다. 장 번호나 보드 상태는 쓰지 않는다.
    static func isUnlocked(_ game: MergeGame) -> Bool {
        game.station.projects.completed(unlockBuildingID)
    }

    /// 해금 전에는 난수를 소비하지 않고 nil을 돌려준다. 해금 후에는 한 번에 한 번만 추첨한다.
    static func chooseLine<R: RandomNumberGenerator>(isUnlocked: Bool, using rng: inout R) -> ProductionLine? {
        guard isUnlocked else { return nil }

        // 최하위 비트로 균등한 50% 구간 두 개 중 하나를 고른다.
        let roll = Int(rng.next() & 1) * (100 / 2)
        return roll < doughPercent ? .dough : .noodle
    }

    static func chooseLine<R: RandomNumberGenerator>(for game: MergeGame, using rng: inout R) -> ProductionLine? {
        chooseLine(isUnlocked: isUnlocked(game), using: &rng)
    }
}
