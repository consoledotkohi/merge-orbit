import Foundation
import Testing
@testable import MergeOrbitCore

struct NotificationPolicyTests {
    private let all = NotificationConsent(energyFull: true, specialGeneratorReady: true, seasonStart: true)
    private let utc = TimeZone(secondsFromGMT: 0)!

    @Test func defaultsAndOSPermissionGateEveryKind() {
        let now = date("2026-12-19T04:30:00Z")
        let energy = now + 60
        let generator = now + 120
        let season = now + 180
        let input = candidates(energy: energy, generators: [generator])

        #expect(plan(input, season: season, now: now, consent: .init()) == nil)
        #expect(plan(input, season: season, now: now, allowed: false) == nil)
        #expect(plan(input, season: season, now: now, consent: .init(energyFull: true))?.kind == .energyFull)
        #expect(plan(input, season: season, now: now, consent: .init(specialGeneratorReady: true))?.kind == .specialGeneratorReady)
        #expect(plan(input, season: season, now: now, consent: .init(seasonStart: true))?.kind == .seasonStart)
    }

    @Test func legacyEnabledFlagCannotDecodeAsExplicitConsent() {
        let decoder = JSONDecoder()
        #expect(throws: DecodingError.self) {
            try decoder.decode(NotificationConsent.self, from: Data("true".utf8))
        }
        #expect(throws: DecodingError.self) {
            try decoder.decode(NotificationConsent.self, from: Data(#"{"notifications":true}"#.utf8))
        }
    }

    @Test func choosesEarliestAcrossKindsAndAllGeneratorsWithStableTies() {
        let now = date("2026-12-19T04:30:00Z")
        let soon = now + 60
        let later = now + 120
        let latest = now + 180
        let input = candidates(energy: latest, generators: [latest, later])

        #expect(plan(input, season: soon, now: now)?.kind == .seasonStart)
        #expect(plan(input, season: later, now: now)?.kind == .specialGeneratorReady)
        #expect(plan(input, now: now)?.fireAt == later)
        #expect(plan(candidates(energy: later, generators: [later]), season: later, now: now)?.kind == .energyFull)
    }

    @Test func ignoresUnconfirmedPastAndExactlyDueCandidates() {
        let now = date("2026-12-19T04:30:00Z")
        let input = candidates(energy: now, generators: [now - 60, now])

        #expect(plan(input, now: now) == nil)
        #expect(plan(input, season: now - 1, now: now)?.fireAt == now - 1 + SeasonInfo.length)
        #expect(plan(input, season: now, now: now)?.fireAt == now + SeasonInfo.length)
        #expect(plan(input, season: now + 0.25, now: now)?.fireAt == now + 0.25)
    }

    @Test func allowsExactlyFiveAfterEarlierDeliveryAndBlocksTheRestOfThatDay() {
        let boundary = date("2026-12-19T05:00:00Z")
        let now = boundary - 60
        let input = candidates(energy: boundary - 0.25, generators: [boundary])
        let selected = plan(input, season: boundary + 60, now: now, delivered: now - 60)

        #expect(selected?.kind == .specialGeneratorReady)
        #expect(selected?.fireAt == boundary)
        #expect(selected?.expiresAt == date("2026-12-20T05:00:00Z"))
        #expect(plan(candidates(), season: boundary + 60, now: boundary, delivered: boundary) == nil)
    }

    @Test func expiredOrCancelledReservationDoesNotConsumeQuotaAcrossRestart() throws {
        let now = date("2026-12-19T04:30:00Z")
        let oldTime = now + 60
        let newTime = now + 180
        let input = candidates(energy: oldTime, generators: [newTime])
        let oldPlan = try #require(plan(input, now: now))
        let restoredConsent = try JSONDecoder().decode(NotificationConsent.self, from: JSONEncoder().encode(all))

        #expect(plan(input, now: now, consent: restoredConsent) == oldPlan)
        #expect(plan(input, now: oldTime, consent: restoredConsent)?.fireAt == newTime)
        #expect(plan(input, now: oldTime, consent: restoredConsent, delivered: oldTime) == nil)
        #expect(plan(input, now: now, consent: .init(specialGeneratorReady: true))?.fireAt == newTime)
        #expect(plan(input, now: now, allowed: false) == nil)
        #expect(plan(candidates(), now: now) == nil)
    }

    @Test func rebucketsActualDeliveryInCurrentTimeZone() throws {
        let seoul = try #require(TimeZone(identifier: "Asia/Seoul"))
        let now = date("2026-12-19T05:10:00Z")
        let previous = date("2026-12-19T04:45:00Z")
        let seoulBoundary = date("2026-12-19T20:00:00Z")
        let input = candidates(energy: now + 60)

        #expect(plan(input, season: seoulBoundary, now: now, delivered: previous)?.fireAt == now + 60)
        #expect(plan(input, season: seoulBoundary, now: now, delivered: previous, zone: seoul)?.fireAt == seoulBoundary)
    }

    @Test(arguments: [
        ["2026-03-07T13:00:00Z", "2026-03-08T12:00:00Z"],
        ["2026-10-31T12:00:00Z", "2026-11-01T13:00:00Z"],
    ])
    func resetUsesLocalFiveAcrossDaylightSavingTime(boundaries: [String]) throws {
        let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let first = date(boundaries[0])
        let second = date(boundaries[1])
        let input = candidates(energy: first, generators: [second - 0.25])

        #expect(plan(input, season: second, now: first - 1, zone: pacific)?.expiresAt == second)
        #expect(plan(input, season: second, now: first, delivered: first, zone: pacific)?.fireAt == second)
    }

    @Test func clockRollbackAndInvalidCandidateDatesDoNotCreatePlans() {
        let now = date("2026-12-19T04:30:00Z")
        let invalid = Date(timeIntervalSinceReferenceDate: .infinity)
        let input = candidates(energy: invalid, generators: [now + 60])

        #expect(plan(input, season: invalid, now: now)?.fireAt == now + 60)
        #expect(plan(input, now: now, delivered: now + 1) == nil)
        #expect(plan(input, now: now, delivered: invalid) == nil)
        #expect(plan(input, now: invalid) == nil)
    }

    @Test func roundingPastExpiryKeepsNextCandidate() throws {
        let reset = date("2026-12-19T05:00:00Z")
        let beforeReset = reset - 0.25
        let afterReset = reset + 0.25
        let input = candidates(energy: beforeReset, generators: [beforeReset, afterReset])

        let raw = try #require(plan(input, now: reset - 60))
        #expect(raw.fireAt == beforeReset)
        #expect(NotificationPolicy.roundedFireDate(for: raw) == reset)
        #expect(raw.expiresAt == reset)

        let selected = try #require(schedulablePlan(input, now: reset - 60))
        #expect(selected.kind == .specialGeneratorReady)
        #expect(selected.fireAt == afterReset)
        #expect(NotificationPolicy.roundedFireDate(for: selected) == reset + 1)
    }

    @Test func roundingPastExpiryLeavesNoPlanWhenAllCandidatesExpire() {
        let reset = date("2026-12-19T05:00:00Z")
        let input = candidates(energy: reset - 0.5, generators: [reset - 0.25])

        #expect(schedulablePlan(input, season: reset - 0.125, now: reset - 60) == nil)
    }

    @Test func confirmedAndUnconfirmedLimitsBothAllowTheExactReset() throws {
        let reset = date("2026-12-19T05:00:00Z")
        let nextReset = date("2026-12-20T05:00:00Z")
        let beforeReset = reset - 120
        let now = reset + 60
        let input = candidates(energy: now + 60, generators: [nextReset])

        let confirmed = try #require(schedulablePlan(input, now: now, delivered: reset, unconfirmed: beforeReset))
        let unconfirmed = try #require(schedulablePlan(input, now: now, delivered: beforeReset, unconfirmed: reset))
        #expect(confirmed == unconfirmed)
        #expect(confirmed.kind == .specialGeneratorReady)
        #expect(confirmed.fireAt == nextReset)
        #expect(NotificationPolicy.roundedFireDate(for: confirmed) == nextReset)
        #expect(confirmed.expiresAt == date("2026-12-21T05:00:00Z"))
    }

    @Test func schedulingRecalculatesBothLimitsInTheCurrentTimeZone() throws {
        let seoul = try #require(TimeZone(identifier: "Asia/Seoul"))
        let now = date("2026-12-19T05:10:00Z")
        let delivered = date("2026-12-19T04:30:00Z")
        let unconfirmed = date("2026-12-19T04:45:00Z")
        let seoulReset = date("2026-12-19T20:00:00Z")
        let input = candidates(energy: now + 60, generators: [seoulReset])

        #expect(schedulablePlan(input, now: now, delivered: delivered, unconfirmed: unconfirmed)?.fireAt == now + 60)
        #expect(schedulablePlan(input, now: now, delivered: delivered, unconfirmed: unconfirmed, zone: seoul)?.fireAt == seoulReset)
    }

    @Test func schedulingChecksBothHistoryDatesAgainstTheActualClock() {
        let reset = date("2026-12-19T05:00:00Z")
        let now = reset - 60
        let earlier = now - 1
        let later = now + 1
        let input = candidates(energy: reset)

        #expect(schedulablePlan(input, now: now, delivered: later, unconfirmed: earlier) == nil)
        #expect(schedulablePlan(input, now: now, delivered: earlier, unconfirmed: later) == nil)
        #expect(schedulablePlan(input, now: later, delivered: earlier, unconfirmed: later)?.fireAt == reset)
    }

    @Test(arguments: [-3_600.0, 3_600.0])
    func seasonStartUsesGameplayClockAndReservesInSystemTime(offset: TimeInterval) {
        let now = Date(timeIntervalSinceReferenceDate: Date.now.timeIntervalSinceReferenceDate.rounded(.down))
        let launch = now + offset + 60
        let consent = NotificationConsent(seasonStart: true)
        for elapsed in [0.0, 60.0] {
            let plan = NotificationPolicy.nextSchedulablePlan(
                candidates: candidates(), confirmedSeasonStartsAt: launch,
                consent: consent, osAllowsNotifications: true,
                lastDeliveredAt: nil, lastUnconfirmedAt: nil,
                now: now + elapsed, timeZone: utc, seasonClockOffset: offset
            )
            let expected = elapsed == 0 ? now + 60 : now + 60 + SeasonInfo.length
            #expect(plan?.fireAt == expected)
        }
    }

    private func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private func candidates(energy: Date? = nil, generators: [Date] = []) -> NotificationCandidates {
        NotificationCandidates(
            energyFullAt: energy,
            specialGeneratorCompletions: generators.enumerated().map { index, readyAt in
                .init(position: BoardPosition(column: index, row: 0), readyAt: readyAt)
            }
        )
    }

    private func plan(
        _ candidates: NotificationCandidates,
        season: Date? = nil,
        now: Date,
        consent: NotificationConsent? = nil,
        allowed: Bool = true,
        delivered: Date? = nil,
        zone: TimeZone? = nil
    ) -> NotificationPolicy.Plan? {
        NotificationPolicy.nextPlan(
            candidates: candidates,
            confirmedSeasonStartsAt: season,
            consent: consent ?? all,
            osAllowsNotifications: allowed,
            lastDeliveredAt: delivered,
            now: now,
            timeZone: zone ?? utc
        )
    }

    private func schedulablePlan(
        _ candidates: NotificationCandidates,
        season: Date? = nil,
        now: Date,
        delivered: Date? = nil,
        unconfirmed: Date? = nil,
        zone: TimeZone? = nil
    ) -> NotificationPolicy.Plan? {
        NotificationPolicy.nextSchedulablePlan(
            candidates: candidates,
            confirmedSeasonStartsAt: season,
            consent: all,
            osAllowsNotifications: true,
            lastDeliveredAt: delivered,
            lastUnconfirmedAt: unconfirmed,
            now: now,
            timeZone: zone ?? utc
        )
    }
}
