import Foundation

/// 유형별 명시 동의. 이 값은 기존의 단일 알림 설정과 별개로 관리한다.
public struct NotificationConsent: Codable, Equatable, Sendable {
    public var energyFull: Bool
    public var specialGeneratorReady: Bool
    public var seasonStart: Bool

    public init(
        energyFull: Bool = false,
        specialGeneratorReady: Bool = false,
        seasonStart: Bool = false
    ) {
        self.energyFull = energyFull
        self.specialGeneratorReady = specialGeneratorReady
        self.seasonStart = seasonStart
    }
}

public enum NotificationPolicy {
    public struct Plan: Equatable, Sendable {
        public enum Kind: String, Sendable {
            case energyFull
            case specialGeneratorReady
            case seasonStart
        }

        public let kind: Kind
        public let fireAt: Date
        /// 발송이 지연되면 이 시각부터는 해당 계획을 폐기한다.
        public let expiresAt: Date
    }

    /// 최신 게임 상태, 동의, OS 권한, 기기 시간대로 단일 예약 목표를 계산한다.
    /// `lastDeliveredAt`에는 확인한 실제 발송 시각을 전달한다. nil은 확인된 발송 이력이
    /// 없을 때 사용한다. 호출자는 정책 호출 전에 미확인 예약의 발송 여부를 대조한다.
    /// 기존 예약이 새 목표와 일치하면 유지할 수 있으며, 결과가 nil이면 취소 대상이다.
    public static func nextPlan(
        candidates: NotificationCandidates,
        confirmedSeasonStartsAt: Date? = nil,
        consent: NotificationConsent,
        osAllowsNotifications: Bool,
        lastDeliveredAt: Date?,
        now: Date,
        timeZone: TimeZone
    ) -> Plan? {
        guard osAllowsNotifications else { return nil }
        return nextPlan(
            candidates: candidates,
            seasonStartAt: SeasonSchedule(confirmedSeasonStartsAt: confirmedSeasonStartsAt)
                .nextStart(current: candidates.seasonPass, now: now),
            consent: consent, lastDeliveredAt: lastDeliveredAt, now: now, timeZone: timeZone
        )
    }

    private static func nextPlan(
        candidates: NotificationCandidates,
        seasonStartAt: Date?,
        consent: NotificationConsent,
        lastDeliveredAt: Date?,
        now: Date,
        timeZone: TimeZone
    ) -> Plan? {
        guard now.timeIntervalSinceReferenceDate.isFinite else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var availableFrom = now
        if let lastDeliveredAt {
            // 시계가 뒤로 이동했을 때는 확인된 발송 이후로 돌아올 때까지 보류한다.
            guard lastDeliveredAt.timeIntervalSinceReferenceDate.isFinite,
                  lastDeliveredAt <= now else { return nil }
            availableFrom = StationProgress.nextReset(after: lastDeliveredAt, calendar: calendar)
        }

        var earliest: (kind: Plan.Kind, date: Date)?
        func consider(_ kind: Plan.Kind, at date: Date?) {
            guard let date, date.timeIntervalSinceReferenceDate.isFinite,
                  date > now, date >= availableFrom else { return }
            if let earliest, earliest.date <= date { return }
            earliest = (kind, date)
        }

        // 시각이 같으면 에너지, 특수 생성기, 시즌 순서로 선택한다.
        if consent.energyFull {
            consider(.energyFull, at: candidates.energyFullAt)
        }
        if consent.specialGeneratorReady {
            for completion in candidates.specialGeneratorCompletions {
                consider(.specialGeneratorReady, at: completion.readyAt)
            }
        }
        if consent.seasonStart {
            consider(.seasonStart, at: seasonStartAt)
        }

        guard let earliest else { return nil }
        let expiresAt = StationProgress.nextReset(after: earliest.date, calendar: calendar)
        guard expiresAt > earliest.date else { return nil }
        return Plan(kind: earliest.kind, fireAt: earliest.date, expiresAt: expiresAt)
    }

    /// 확인·미확인 발송 이력과 초 단위 예약 시각을 적용한 예약 목표를 계산한다.
    public static func nextSchedulablePlan(
        candidates: NotificationCandidates,
        confirmedSeasonStartsAt: Date? = nil,
        consent: NotificationConsent,
        osAllowsNotifications: Bool,
        lastDeliveredAt: Date?,
        lastUnconfirmedAt: Date?,
        now: Date,
        timeZone: TimeZone,
        seasonClockOffset: TimeInterval = 0
    ) -> Plan? {
        guard osAllowsNotifications, now.timeIntervalSinceReferenceDate.isFinite else { return nil }
        if let lastDeliveredAt, lastDeliveredAt > now { return nil }

        var candidateAfter = now
        if let lastUnconfirmedAt {
            guard lastUnconfirmedAt.timeIntervalSinceReferenceDate.isFinite,
                  lastUnconfirmedAt <= now else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            // 미확인 예약의 한도는 별도로 적용하며, 정확히 05시인 후보를 포함한다.
            let reset = StationProgress.nextReset(after: lastUnconfirmedAt, calendar: calendar)
            let justBeforeReset = Date(timeIntervalSinceReferenceDate: reset.timeIntervalSinceReferenceDate.nextDown)
            candidateAfter = max(now, justBeforeReset)
        }

        let seasonStartAt = SeasonSchedule(confirmedSeasonStartsAt: confirmedSeasonStartsAt)
            .nextStart(current: candidates.seasonPass, now: now + seasonClockOffset)
            .map { $0 - seasonClockOffset }
        while let plan = nextPlan(
            candidates: candidates,
            seasonStartAt: seasonStartAt,
            consent: consent,
            lastDeliveredAt: lastDeliveredAt,
            now: candidateAfter,
            timeZone: timeZone
        ) {
            if roundedFireDate(for: plan) < plan.expiresAt { return plan }
            // 같은 시각의 후보에는 같은 만료 시각이 적용된다.
            candidateAfter = plan.fireAt
        }
        return nil
    }

    public static func roundedFireDate(for plan: Plan) -> Date {
        Date(timeIntervalSinceReferenceDate: plan.fireAt.timeIntervalSinceReferenceDate.rounded(.up))
    }
}
