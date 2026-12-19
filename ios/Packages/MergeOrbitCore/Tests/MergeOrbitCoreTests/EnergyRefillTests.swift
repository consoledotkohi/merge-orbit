import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)
private let miner = BoardPosition(column: 2, row: 7)
private let calendar = Calendar.current

/** 기기 현지 시각 기준 날짜 (시간대와 무관하게 05시 경계를 검증한다) */
private func local(day: Int, hour: Int, minute: Int = 0, second: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour, minute: minute, second: second))!
}

private let morning = local(day: 10, hour: 10)
private let beforeFive = local(day: 11, hour: 4, minute: 59, second: 59)
private let five = local(day: 11, hour: 5)

/** 저장 형식으로 에너지를 바꿔 넣는다 (게임에 테스트 전용 API를 두지 않는다) */
private func with(_ game: MergeGame, energy: Int, at time: Date) throws -> MergeGame {
    let data = try JSONEncoder().encode(game)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    json["energy"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Energy(current: energy, now: time)))
    return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
}

private func reload(_ game: MergeGame) throws -> MergeGame {
    try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
}

private func game(energy: Int, dark: Int = 0, at time: Date = morning) throws -> MergeGame {
    try funded(MergeGame(energy: Energy(current: energy, now: time)), dark: dark)
}

private func refill(_ game: inout MergeGame, _ source: EnergyRefillSource, at time: Date,
                    token: String = UUID().uuidString) -> Result<EnergyRefillResult, EnergyRefillBlock> {
    let authorization: EnergyRefillAuthorization = switch source {
    case .darkMatter: .darkMatterQuote(game.energyRefillStatus(
        .darkMatter, now: time, adsAvailable: false, supplyVerified: false
    ).quote!)
    case .ad: .adReward(token: token)
    case .supply: .supply(verified: true)
    }
    return game.refillEnergy(source, now: time, authorization: authorization)
}

private func failure(_ result: Result<EnergyRefillResult, EnergyRefillBlock>) -> EnergyRefillBlock? {
    if case .failure(let block) = result { return block }
    return nil
}

struct EnergyCapacityTests {
    @Test func naturalRecoveryStopsAtHundredWithoutBankingTime() {
        var energy = Energy(current: 98, now: start)
        energy.regenerate(now: start + 10 * Energy.regenInterval)
        #expect(energy.current == 100)
        // 100에서 한참 쉬어도 시간을 쌓지 않는다: 쓰고 나서 90초가 지나야 1 회복
        energy.regenerate(now: start + 100 * Energy.regenInterval)
        let spendAt = start + 100 * Energy.regenInterval
        let spent = energy.spend(1, now: spendAt)
        #expect(spent)
        energy.regenerate(now: spendAt + Energy.regenInterval - 1)
        #expect(energy.current == 99)
        energy.regenerate(now: spendAt + Energy.regenInterval)
        #expect(energy.current == 100)
    }

    @Test func aboveHundredDoesNotRecoverAndTimerStartsBelowHundred() {
        var energy = Energy(current: 150, now: start)
        energy.regenerate(now: start + 3600)
        #expect(energy.current == 150)
        #expect(energy.timeUntilNext(now: start + 3600) == nil)
        let later = start + 7200
        let spent = energy.spend(51, now: later)
        #expect(spent)
        #expect(energy.current == 99)
        #expect(energy.timeUntilNext(now: later) == Energy.regenInterval)
        energy.regenerate(now: later + Energy.regenInterval)
        #expect(energy.current == 100)
    }

    @Test func automaticGrantsStopAtCapacity() {
        var energy = Energy(current: 997, now: start)
        let first = energy.add(5, now: start)
        #expect(first == 2)
        #expect(energy.current == Energy.capacity)
        let second = energy.add(5, now: start)
        #expect(second == 0)
        #expect(energy.current == Energy.capacity)
    }

    @Test func levelUpFillsToHundredAndKeepsSurplus() {
        var low = Energy(current: 37, now: start)
        low.refill(now: start)
        #expect(low.current == 100)
        var high = Energy(current: 340, now: start)
        high.refill(now: start)
        #expect(high.current == 340)
    }

    @Test func savedEnergyAboveHundredSurvivesAndCorruptValuesClamp() throws {
        let saved = try JSONDecoder().decode(Energy.self, from: JSONEncoder().encode(Energy(current: 640, now: start)))
        #expect(saved.current == 640)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        json["current"] = 5000
        let clamped = try JSONDecoder().decode(Energy.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(clamped.current == Energy.capacity)
    }
}

struct EnergyRefillTests {
    @Test func failedRefillsAtFiveLeaveRegenerationAndDailyStateUntouched() throws {
        let savedAt = five - Energy.regenInterval
        var game = try game(energy: 0, dark: 100, at: savedAt)
        let stale = try #require(game.energyRefillStatus(
            .darkMatter, now: savedAt, adsAvailable: false, supplyVerified: false
        ).quote)
        _ = try refill(&game, .ad, at: savedAt, token: "already-claimed").get()
        _ = try refill(&game, .supply, at: savedAt).get()
        game = try with(game, energy: 0, at: savedAt)
        let before = game

        #expect(failure(game.refillEnergy(.darkMatter, now: five, authorization: .darkMatterQuote(stale)))
                == .costChanged)
        #expect(failure(refill(&game, .ad, at: five, token: "already-claimed")) == .duplicateReward)
        #expect(failure(game.refillEnergy(.supply, now: five, authorization: .supply(verified: false)))
                == .notEligible)
        #expect(game.energy == before.energy)
        #expect(game.station == before.station)

        let result = try refill(&game, .ad, at: five).get()
        #expect(result.energyBefore == 1)
        #expect(result.remaining == 1)
        #expect(game.station.energyRefillsRemaining(.supply) == 1)
        #expect(game.station.nextReset == StationProgress.nextReset(after: five))
    }

    @Test func requiresBalanceAndConsent() throws {
        let initial = MergeGame(energy: Energy(current: 0, now: start))
        var game = try funded(initial, credits: 5000, dark: 9)
        #expect(!game.canRefillEnergy)
        #expect(game.refillEnergy(now: start, maxCost: 10) == false)
        #expect(game.station.darkMatter == 9)
        #expect(game.station.credits == 5000)
        #expect(game.station.energyRefillsRemaining == .max)
        game = try funded(initial, dark: 20)
        #expect(game.canRefillEnergy)
        #expect(game.refillEnergy(now: start, maxCost: 9) == false)
        #expect(game.energy.current == 0)
        #expect(game.station.darkMatter == 20)
        #expect(game.refillEnergy(now: start, maxCost: 10) == true)
        #expect(game.energy.current == 100)
        #expect(game.station.darkMatter == 10)
        #expect(game.station.energyRefillsRemaining == .max)
    }

    @Test func darkMatterAddsHundredFromNinetyNine() throws {
        var game = try game(energy: 99, dark: 20)
        let result = try refill(&game, .darkMatter, at: morning).get()
        #expect(result.energyBefore == 99)
        #expect(result.energyAfter == 199)
        #expect(result.darkMatterSpent == 10)
        #expect(game.energy.current == 199)
    }

    @Test(arguments: [
        (EnergyRefillSource.darkMatter, 99, 100),
        (EnergyRefillSource.ad, 979, 980),
        (EnergyRefillSource.supply, 899, 900),
    ])
    func rangeEdgesGrantOrLeaveEverythingUntouched(source: EnergyRefillSource, allowed: Int, blocked: Int) throws {
        var ok = try game(energy: allowed, dark: 40)
        let result = try refill(&ok, source, at: morning).get()
        #expect(result.energyAfter == allowed + source.amount)
        #expect(result.energyAfter <= Energy.capacity)
        #expect(ok.station.energyRefillsRemaining(source) == (source == .darkMatter ? .max : source.dailyLimit - 1))

        var over = try game(energy: blocked, dark: 40)
        let status = over.energyRefillStatus(source, now: morning, adsAvailable: true, supplyVerified: true)
        #expect(status.block == .energyTooHigh)
        #expect(failure(refill(&over, source, at: morning)) == .energyTooHigh)
        #expect(over.energy.current == blocked)
        #expect(over.station.darkMatter == 40)
        #expect(over.station.energyRefillsRemaining(source) == source.dailyLimit)
    }

    @Test func balanceNineOrTen() throws {
        var poor = try game(energy: 0, dark: 9)
        #expect(poor.energyRefillStatus(.darkMatter, now: morning, adsAvailable: false, supplyVerified: false).block
                == .notEnoughDarkMatter)
        #expect(failure(refill(&poor, .darkMatter, at: morning)) == .notEnoughDarkMatter)
        #expect(poor.station.darkMatter == 9)
        #expect(poor.energy.current == 0)
        #expect(poor.station.energyRefillsRemaining == .max)

        var exact = try game(energy: 0, dark: 10)
        #expect(exact.energyRefillStatus(.darkMatter, now: morning, adsAvailable: false, supplyVerified: false).isAvailable)
        #expect(try refill(&exact, .darkMatter, at: morning).get().energyAfter == 100)
        #expect(exact.station.darkMatter == 0)
    }

    @Test func naturalRecoveryDuringConfirmationDoesNotSpend() throws {
        var game = try funded(MergeGame(energy: Energy(current: 99, now: start)), dark: 40)
        let before = game.energy
        let tick = start + Energy.regenInterval
        #expect(game.canRefillEnergy)
        #expect(game.refillEnergy(now: tick, maxCost: 20) == false)
        #expect(game.energy == before)
        #expect(game.energy.regenerated(now: tick).isFull)
        #expect(game.station.darkMatter == 40)
        #expect(game.station.energyRefillsRemaining == .max)
    }

    @Test func statusRevalidatesRightAfterNaturalRecovery() throws {
        var game = try game(energy: 99, dark: 40, at: morning)
        let tick = morning + Energy.regenInterval
        #expect(game.energyRefillStatus(.darkMatter, now: morning, adsAvailable: false, supplyVerified: false).isAvailable)
        // 상태 미리보기는 저장 상태를 바꾸지 않는다
        #expect(game.energyRefillStatus(.darkMatter, now: tick, adsAvailable: false, supplyVerified: false).block
                == .energyTooHigh)
        #expect(game.energy.current == 99)
        #expect(failure(refill(&game, .darkMatter, at: tick)) == .energyTooHigh)
        #expect(game.station.darkMatter == 40)
        // 광고는 100에서도 가능
        #expect(try refill(&game, .ad, at: tick).get().energyAfter == 120)
    }

    @Test func rapidTapsGrantOnce() throws {
        var game = try game(energy: 0, dark: 100)
        var successes = 0
        for _ in 0..<5 {
            if case .success = refill(&game, .darkMatter, at: morning) { successes += 1 }
        }
        #expect(successes == 1)
        #expect(game.energy.current == 100)
        #expect(game.station.darkMatter == 90)
        #expect(game.station.energyRefillsRemaining == .max)
    }

    @Test func cancelAndUnverifiedSourcesNeverGrant() throws {
        var game = try game(energy: 10, dark: 40)
        #expect(failure(game.claimAdRefill(.cancelled, now: morning)) == .cancelled)
        #expect(failure(game.claimAdRefill(.unavailable, now: morning)) == .adUnavailable)
        #expect(failure(game.claimAdRefill(.rewarded(token: ""), now: morning)) == .adUnavailable)
        #expect(failure(game.refillEnergy(.supply, now: morning, authorization: .supply(verified: false))) == .notEligible)
        #expect(failure(game.refillEnergy(.ad, now: morning, authorization: .darkMatter(maxCost: 20))) == .adUnavailable)
        #expect(failure(game.refillEnergy(.supply, now: morning, authorization: .adReward(token: "x"))) == .notEligible)
        #expect(game.energyRefillStatus(.ad, now: morning, adsAvailable: false, supplyVerified: false).block == .adUnavailable)
        #expect(game.energyRefillStatus(.supply, now: morning, adsAvailable: false, supplyVerified: false).block == .notEligible)
        #expect(game.energy.current == 10)
        #expect(game.station.darkMatter == 40)
        for source in EnergyRefillSource.allCases {
            #expect(game.station.energyRefillsRemaining(source) == source.dailyLimit)
        }
    }

    @Test func duplicateAdRewardIsPaidOnceEvenAfterReload() throws {
        var game = try game(energy: 0)
        #expect(try game.claimAdRefill(.rewarded(token: "reward-1"), now: morning).get().energyAfter == 20)
        #expect(failure(game.claimAdRefill(.rewarded(token: "reward-1"), now: morning)) == .duplicateReward)
        game = try reload(game)
        #expect(failure(game.claimAdRefill(.rewarded(token: "reward-1"), now: morning)) == .duplicateReward)
        #expect(game.energy.current == 20)
        #expect(game.station.energyRefillsRemaining(.ad) == 1)
        #expect(try game.claimAdRefill(.rewarded(token: "reward-2"), now: morning).get().remaining == 0)
        #expect(failure(game.claimAdRefill(.rewarded(token: "reward-3"), now: morning)) == .limitReached)
        #expect(game.energy.current == 40)
    }

    @Test func sourcesCountIndependently() throws {
        var game = try game(energy: 0, dark: 100)
        _ = try refill(&game, .darkMatter, at: morning).get()
        game = try with(game, energy: 0, at: morning)
        _ = try refill(&game, .darkMatter, at: morning).get()
        #expect(game.station.energyRefillsRemaining(.darkMatter) == .max)
        #expect(game.station.energyRefillsRemaining(.ad) == 2)
        #expect(game.station.energyRefillsRemaining(.supply) == 1)
        _ = try refill(&game, .supply, at: morning).get()
        #expect(failure(refill(&game, .supply, at: morning)) == .limitReached)
        #expect(game.station.energyRefillsRemaining(.ad) == 2)
    }

    @Test func freeCountersResetAtFiveLocal() throws {
        var game = try game(energy: 0, dark: 200)
        #expect(game.station.nextReset == five)
        for source in [EnergyRefillSource.ad, .supply] {
            for _ in 0..<source.dailyLimit {
                game = try with(game, energy: 0, at: morning)
                _ = try refill(&game, source, at: morning).get()
            }
        }
        game = try reload(with(game, energy: 0, at: beforeFive))
        for source in [EnergyRefillSource.ad, .supply] {
            #expect(game.energyRefillStatus(source, now: beforeFive, adsAvailable: true, supplyVerified: true).block
                    == .limitReached)
            #expect(failure(refill(&game, source, at: beforeFive)) == .limitReached)
        }
        #expect(game.station.darkMatter == 200)
        #expect(try refill(&game, .ad, at: five).get().remaining == 1)
        #expect(game.station.energyRefillsRemaining(.supply) == 1)
        #expect(game.station.nextReset == local(day: 12, hour: 5))
    }

    @Test func dailyOrdersRefreshAtFiveLocalNotMidnight() throws {
        var game = try unlockedGame()
        let reset = game.station.nextReset
        #expect(calendar.component(.hour, from: reset) == StationProgress.resetHour)
        #expect(calendar.component(.minute, from: reset) == 0)
        for _ in 0..<3 {
            let order = try #require(game.station.orders.first { $0.isDaily })
            #expect(game.deliver(orderID: order.id, now: reset - 6 * 3600) != nil)
        }
        // 전날 23시에 다 쓴 일일 주문은 00시가 지나도 그대로다
        game.resume(now: calendar.startOfDay(for: reset))
        #expect(game.station.dailyCompleted == 3)
        game.resume(now: reset - 1)
        #expect(game.station.dailyCompleted == 3)
        #expect(!game.station.orders.contains { $0.isDaily })
        game.resume(now: reset)
        #expect(game.station.dailyCompleted == 0)
        #expect(game.station.orders.filter(\.isDaily).count == 1)
        #expect(game.station.nextReset == StationProgress.nextReset(after: reset))
    }

    @Test func legacyMidnightSaveDoesNotResetTwice() throws {
        // 이전 버전: 자정 갱신, 광고·보급 횟수와 갱신 방식 필드 없음, 다이아 2회 사용
        var current = try game(energy: 0, dark: 100, at: local(day: 10, hour: 23))
        _ = try refill(&current, .darkMatter, at: local(day: 10, hour: 23)).get()
        current = try with(current, energy: 0, at: local(day: 10, hour: 23))
        _ = try refill(&current, .darkMatter, at: local(day: 10, hour: 23)).get()
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(current)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        for key in ["resetSchedule", "nextEnergyPurchaseReset", "adEnergyRefills", "supplyEnergyRefills", "claimedAdRewards"] {
            station.removeValue(forKey: key)
        }
        station["nextReset"] = local(day: 11, hour: 0).timeIntervalSinceReferenceDate
        json["station"] = station
        let data = try JSONSerialization.data(withJSONObject: json)

        var game = try JSONDecoder().decode(MergeGame.self, from: data)
        game.resume(now: local(day: 11, hour: 0, minute: 30))
        #expect(game.station.nextReset == five)
        #expect(game.station.energyRefillsRemaining(.ad) == 2)
        #expect(game.station.energyRefillsRemaining(.supply) == 1)
        // 00시 이후, 05시 직전에는 갱신하지 않는다
        for time in [local(day: 11, hour: 0, minute: 30), beforeFive] {
            game = try with(game, energy: 0, at: time)
            game.resume(now: time)
            #expect(game.energyRefillStatus(.darkMatter, now: time, adsAvailable: false, supplyVerified: false).cost == 40)
        }
        // 05시에 한 번만 갱신하고, 그날 다시 늘지 않는다
        game = try with(game, energy: 0, at: five)
        _ = try refill(&game, .darkMatter, at: five).get()
        game = try reload(with(game, energy: 0, at: five + 3600))
        _ = try refill(&game, .darkMatter, at: five + 3600).get()
        game = try with(game, energy: 0, at: local(day: 12, hour: 0, minute: 30))
        game.resume(now: local(day: 12, hour: 0, minute: 30))
        #expect(game.energyRefillStatus(.darkMatter, now: local(day: 12, hour: 0, minute: 30),
                                        adsAvailable: false, supplyVerified: false).cost == 40)
        #expect(game.station.darkMatter == 40)
        // 보드와 진행도는 그대로 이어진다
        #expect(game.board == current.board)
    }

    /// 이전 버전 저장: 갱신 방식 필드와 광고·보급 횟수가 없고, 다이아 2회와 일일 주문 3개를 이미 썼다.
    private func legacySave(savedAt: Date) throws -> MergeGame {
        var current = try game(energy: 0, dark: 100, at: savedAt)
        _ = try refill(&current, .darkMatter, at: savedAt).get()
        current = try with(current, energy: 0, at: savedAt)
        _ = try refill(&current, .darkMatter, at: savedAt).get()
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(current)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        for key in ["resetSchedule", "nextEnergyPurchaseReset", "adEnergyRefills", "supplyEnergyRefills", "claimedAdRewards"] {
            station.removeValue(forKey: key)
        }
        // 이전 버전이 저장하던 값: 저장한 날의 다음 자정
        let midnight = calendar.dateInterval(of: .day, for: savedAt)!.end
        station["nextReset"] = midnight.timeIntervalSinceReferenceDate
        station["dailyCompleted"] = 3
        json["station"] = station
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// 저장 시각, 첫 실행 시각, 그 뒤 확인 시각, 확인 시점에 갱신되어 있어야 하는지
    @Test(arguments: [
        // 자정 직전 저장: 05시 전 첫 실행은 그날 05:00에 한 번 갱신
        (local(day: 10, hour: 23, minute: 59), local(day: 11, hour: 4, minute: 59), local(day: 11, hour: 4, minute: 59, second: 59), false),
        (local(day: 10, hour: 23, minute: 59), local(day: 11, hour: 4, minute: 59), local(day: 11, hour: 5), true),
        // 자정 직전 저장, 05시 이후 첫 실행: 바로 갱신
        (local(day: 10, hour: 23, minute: 59), local(day: 11, hour: 9), local(day: 11, hour: 9), true),
        // 자정 직후 저장(이전 앱이 00시에 이미 갱신), 04:59 첫 실행 → 저장도 05시 전이 확실하므로 그날 05:00
        (local(day: 11, hour: 0, minute: 1), local(day: 11, hour: 4, minute: 59), local(day: 11, hour: 4, minute: 59, second: 59), false),
        (local(day: 11, hour: 0, minute: 1), local(day: 11, hour: 4, minute: 59), local(day: 11, hour: 5), true),
        // 자정 직후 저장, 05시 이후 첫 실행: 저장이 05시 이후였을 수도 있어 다음 날 05:00까지 기다린다 (보수적)
        (local(day: 11, hour: 0, minute: 1), local(day: 11, hour: 9), local(day: 11, hour: 23), false),
        (local(day: 11, hour: 0, minute: 1), local(day: 11, hour: 9), local(day: 12, hour: 5), true),
        // 여러 날 경과: 첫 실행에 한 번만 갱신
        (local(day: 10, hour: 23, minute: 59), local(day: 14, hour: 3), local(day: 14, hour: 3), true),
        (local(day: 11, hour: 0, minute: 1), local(day: 14, hour: 9), local(day: 14, hour: 9), true),
    ])
    func legacySaveFirstFiveOClockReset(savedAt: Date, firstLaunch: Date, checkAt: Date, refreshed: Bool) throws {
        var game = try legacySave(savedAt: savedAt)
        game.resume(now: firstLaunch)
        game = try reload(game)
        game.resume(now: checkAt)
        #expect(game.energyRefillStatus(.darkMatter, now: checkAt, adsAvailable: false, supplyVerified: false)
            .cost == (refreshed ? 10 : 40))
        #expect(game.station.dailyCompleted == (refreshed ? 0 : 3))
        #expect(game.station.nextReset > checkAt)
        #expect(calendar.component(.hour, from: game.station.nextReset) == StationProgress.resetHour)
        if refreshed {
            // 갱신은 한 번뿐: 다시 다 쓰면 다음 05:00 전까지 늘지 않는다
            for _ in 0..<2 {
                game = try with(game, energy: 0, at: checkAt)
                _ = try refill(&game, .darkMatter, at: checkAt).get()
            }
            let justBefore = game.station.nextReset - 1
            game = try reload(game)
            game.resume(now: justBefore)
            #expect(game.energyRefillStatus(.darkMatter, now: justBefore, adsAvailable: false, supplyVerified: false).cost == 40)
        }
    }

    @Test func resumeAfterLongAbsenceCapsRecoveryAndRefreshesDay() throws {
        var game = try game(energy: 10, dark: 40, at: morning)
        _ = try refill(&game, .darkMatter, at: morning).get()
        game = try with(game, energy: 10, at: morning)
        game = try reload(game)
        game.resume(now: local(day: 12, hour: 9))
        #expect(game.energy.current == 100)
        #expect(game.station.energyRefillsRemaining == .max)
        #expect(game.station.nextReset == local(day: 13, hour: 5))
    }

    @Test func legacyTapFlowUsesCurrentPrice() throws {
        var game = try funded(MergeGame(energy: Energy(current: 0, now: morning)), dark: 80)
        #expect(game.refillEnergy(now: morning, maxCost: 20) == true)
        #expect(game.refillEnergy(now: morning, maxCost: 20) == false)
        for _ in 0..<5 { _ = game.tapGenerator(at: miner, now: morning) }
        game = try with(game, energy: 0, at: morning)
        #expect(game.refillEnergy(now: morning, maxCost: 20) == true)
        #expect(!game.canRefillEnergy)
        #expect(game.station.darkMatter == 50)
    }
}

struct EnergyPurchaseTests {
    private func instantQuote(_ game: MergeGame, now: Date = morning) throws -> EnergyPurchaseQuote {
        try #require(game.energyRefillStatus(.darkMatter, now: now,
                                             adsAvailable: true, supplyVerified: true).quote)
    }

    @Test func independentPricesRejectReplayedQuotesAtCeilingAndAfterReload() throws {
        var game = try game(energy: 0, dark: 1000)
        for (index, price) in [10, 20, 40, 80, 80].enumerated() {
            let refillQuote = try instantQuote(game)
            let boxQuote = game.energyBoxPurchaseQuote(now: morning)
            #expect(refillQuote.cost == price && refillQuote.usedToday == index)
            #expect(boxQuote.cost == price && boxQuote.usedToday == index)
            #expect(game.buyEnergyBox(quoted: refillQuote, now: morning) == .failure(.costChanged))
            let position = try game.buyEnergyBox(quoted: boxQuote, now: morning).get()
            #expect(game.board[position] == .energyBox(EnergyBox()))
            #expect(game.energy.current == 0)
            #expect(try instantQuote(game) == refillQuote)
            let result = try game.refillEnergy(.darkMatter, now: morning, authorization: .darkMatterQuote(refillQuote)).get()
            #expect(result.darkMatterSpent == price)
            #expect(result.energyAfter == 100)
            game = try reload(with(game, energy: 0, at: morning))
            let balance = game.station.darkMatter
            #expect(game.buyEnergyBox(quoted: boxQuote, now: morning) == .failure(.costChanged))
            #expect(game.refillEnergy(.darkMatter, now: morning, authorization: .darkMatterQuote(refillQuote))
                    == .failure(.costChanged))
            #expect(game.station.darkMatter == balance)
            #expect(game.energy.current == 0)
        }
        #expect(game.station.darkMatter == 540)
        #expect(game.station.energyRefillsRemaining(.ad) == 2)
        #expect(game.station.energyRefillsRemaining(.supply) == 1)
        _ = try refill(&game, .ad, at: morning).get()
        _ = try refill(&game, .supply, at: morning).get()
        #expect(try instantQuote(game).usedToday == 5)
        #expect(game.energyBoxPurchaseQuote(now: morning).usedToday == 5)
    }

    @Test func resetsAtFiveAndDoesNotRollBackAcrossRestart() throws {
        var game = try game(energy: 0, dark: 100)
        let stale = game.energyBoxPurchaseQuote(now: morning)
        _ = try game.buyEnergyBox(quoted: stale, now: morning).get()
        _ = try refill(&game, .darkMatter, at: morning).get()
        #expect(game.energyBoxPurchaseQuote(now: beforeFive).cost == 20)
        #expect(try instantQuote(game, now: beforeFive).cost == 20)

        let fresh = game.energyBoxPurchaseQuote(now: five)
        #expect(fresh.cost == 10)
        #expect(try instantQuote(game, now: five).cost == 10)
        #expect(game.buyEnergyBox(quoted: stale, now: five) == .failure(.costChanged))
        _ = try game.buyEnergyBox(quoted: fresh, now: five).get()
        game = try reload(game)
        #expect(game.energyBoxPurchaseQuote(now: morning).cost == 20)
        #expect(try instantQuote(game, now: morning).cost == 10)
        #expect(game.buyEnergyBox(quoted: fresh, now: morning) == .failure(.costChanged))
        game = try with(game, energy: 0, at: five)
        _ = try refill(&game, .darkMatter, at: five).get()
        #expect(try instantQuote(game, now: morning).cost == 20)
    }

    @Test func boxPurchaseBlocksForBalanceAndFullBoardWithoutMutation() throws {
        var poor = try game(energy: 100, dark: 9)
        let quote = poor.energyBoxPurchaseQuote(now: morning)
        let boardBefore = poor.board
        #expect(quote.block == .notEnoughDarkMatter)
        #expect(poor.buyEnergyBox(quoted: quote, now: morning) == .failure(.notEnoughDarkMatter))
        #expect(poor.board == boardBefore)
        #expect(poor.station.darkMatter == 9)
        #expect(poor.energyBoxPurchaseQuote(now: morning) == quote)

        var full = Board()
        for position in BoardLayout.allPositions { full[position] = .scrap }
        var blocked = try funded(MergeGame(board: full, energy: Energy(now: morning)), dark: 100)
        let fullQuote = blocked.energyBoxPurchaseQuote(now: morning)
        #expect(fullQuote.block == .boardFull)
        #expect(blocked.buyEnergyBox(quoted: fullQuote, now: morning) == .failure(.boardFull))
        #expect(blocked.station.darkMatter == 100)
        #expect(blocked.board == full)
    }

    @Test func dropsPersistAndMergeToOneHundredWithoutGameplaySideEffects() throws {
        let scrap = BoardPosition(column: 6, row: 8)
        let nearScrap = BoardPosition(column: 5, row: 8)
        var board = Board()
        board[scrap] = .scrap
        var game = try funded(MergeGame(board: board, energy: Energy(current: 200, now: morning), chapter: 6), dark: 100)
        game.cycleMultiplier()
        let multiplier = game.multiplier
        let orders = game.station.orders
        let experience = game.station.experience
        let points = game.seasonPass.points
        let quote = game.energyBoxPurchaseQuote(now: morning)
        let original = try game.buyEnergyBox(quoted: quote, now: morning).get()
        let box = BoardPosition(column: 5, row: 7)
        #expect(game.drag(from: original, to: box) == .moved)
        var amounts: [Int] = []
        for index in 0..<12 {
            if index == 5 { game = try reload(game) }
            guard case .produced(let piece, let position) = game.tapEnergyBox(at: box) else {
                Issue.record("Expected energy piece")
                return
            }
            amounts.append(piece.amount)
            #expect((position == box) == (index == 11))
        }
        #expect(amounts == [1, 1, 2, 1, 1, 2, 1, 1, 2, 1, 1, 2])
        game.sortBoard()
        for piece: EnergyPiece in [.one, .two, .eight, .thirty] {
            let positions = BoardLayout.allPositions.filter { game.board[$0] == .energyPiece(piece) }
            #expect(positions.count.isMultiple(of: 2))
            for index in stride(from: 0, to: positions.count, by: 2) {
                let first = positions[index]
                let second = positions[index + 1]
                #expect(game.drag(from: first, to: nearScrap) == .moved)
                #expect(game.drag(from: second, to: nearScrap)
                        == .merged(into: .energyPiece(try #require(piece.merged)), at: nearScrap, clearedScrap: []))
                #expect(game.drag(from: nearScrap, to: second) == .moved)
            }
        }
        #expect(game.board[scrap] == .scrap)
        #expect(game.energy.current == 200)
        #expect(game.multiplier == multiplier)
        let position = try #require(BoardLayout.allPositions.first { game.board[$0] == .energyPiece(.hundred) })
        #expect(game.collectEnergyPiece(at: position, now: morning) == .collected(100))
        #expect(game.collectEnergyPiece(at: position, now: morning) == .notAnEnergyPiece)
        #expect(game.energy.current == 300)
        #expect(game.station.orders == orders)
        #expect(game.station.experience == experience)
        #expect(game.seasonPass.points == points)
        #expect(game.discovered.isEmpty)
    }

    @Test(arguments: [true, false])
    func fullBoardBlocksWithoutLosingDropExceptForLastTap(final: Bool) throws {
        var box = EnergyBox()
        if final { for _ in 0..<11 { _ = box.takePiece() } }
        let position = BoardLayout.allPositions[0]
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[position] = .energyBox(box)
        var game = MergeGame(board: board, energy: Energy(now: morning))
        if final {
            #expect(game.tapEnergyBox(at: position) == .produced(.two, at: position))
            #expect(game.board[position] == .energyPiece(.two))
        } else {
            #expect(game.tapEnergyBox(at: position) == .boardFull)
            #expect(game.board == board)
        }
    }

    @Test func blocksWholePieceOverCapacityAndAllowsExactCapacity() throws {
        let position = BoardLayout.allPositions[0]
        var board = Board()
        board[position] = .energyPiece(.thirty)
        var game = MergeGame(board: board, energy: Energy(current: 970, now: morning))
        #expect(game.collectEnergyPiece(at: position, now: morning) == .capacityExceeded)
        #expect(game.energy.current == 970)
        #expect(game.board == board)
        game = try with(game, energy: 969, at: morning)
        #expect(game.collectEnergyPiece(at: position, now: morning) == .collected(30))
        #expect(game.energy.current == 999)
        #expect(game.board[position] == .empty)
    }
}
