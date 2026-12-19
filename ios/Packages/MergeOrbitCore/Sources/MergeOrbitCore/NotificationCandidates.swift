import Foundation

/// 현재 게임 상태에서 계산한 미래 알림 후보 시각.
public struct NotificationCandidates: Equatable, Sendable {
    public struct SpecialGeneratorCompletion: Equatable, Sendable {
        public let position: BoardPosition
        public let readyAt: Date
    }

    public let energyFullAt: Date?
    /// 보드 순서대로 나열한 각 특수 생성기의 쿨다운 종료 시각.
    public let specialGeneratorCompletions: [SpecialGeneratorCompletion]
    let seasonPass: SeasonPass?

    init(energyFullAt: Date?, specialGeneratorCompletions: [SpecialGeneratorCompletion], seasonPass: SeasonPass? = nil) {
        self.energyFullAt = energyFullAt
        self.specialGeneratorCompletions = specialGeneratorCompletions
        self.seasonPass = seasonPass
    }
}

extension MergeGame {
    public func notificationCandidates(now: Date) -> NotificationCandidates {
        let recovered = energy.regenerated(now: now)
        let timeUntilFull = recovered.timeUntilFull(now: now)
        let energyFullAt = now.addingTimeInterval(timeUntilFull)

        let completions = BoardLayout.allPositions.compactMap { position -> NotificationCandidates.SpecialGeneratorCompletion? in
            guard case .special(let generator) = board[position], !generator.isEmpty,
                  let readyAt = generator.activeCooldownEnd(at: now) else { return nil }
            return .init(position: position, readyAt: readyAt)
        }

        return NotificationCandidates(
            energyFullAt: energyFullAt > now ? energyFullAt : nil,
            specialGeneratorCompletions: completions,
            seasonPass: seasonPassState
        )
    }
}
