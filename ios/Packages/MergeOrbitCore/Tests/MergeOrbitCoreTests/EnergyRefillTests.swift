import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)
private let miner = BoardPosition(column: 2, row: 7)

struct EnergyRefillTests {
    @Test func requiresBalanceAndConsent() throws {
        let initial = MergeGame(energy: Energy(current: 0, now: start))
        var game = try funded(initial, credits: 5000, dark: 19)
        #expect(!game.canRefillEnergy)
        #expect(game.refillEnergy(now: start, maxCost: 20) == false)
        #expect(game.station.darkMatter == 19)
        #expect(game.station.credits == 5000)
        #expect(game.station.energyRefillsRemaining == 2)
        game = try funded(initial, dark: 20)
        #expect(game.canRefillEnergy)
        #expect(game.refillEnergy(now: start, maxCost: 19) == false)
        #expect(game.energy.current == 0)
        #expect(game.refillEnergy(now: start, maxCost: 20) == true)
        #expect(game.energy.current == 100)
        #expect(game.station.darkMatter == 0)
        #expect(game.station.energyRefillsRemaining == 1)
    }

    @Test func naturalRecoveryDuringConfirmationDoesNotSpend() throws {
        var game = try funded(MergeGame(energy: Energy(current: 99, now: start)), dark: 40)
        #expect(game.canRefillEnergy)
        #expect(game.refillEnergy(now: start + 90, maxCost: 20) == false)
        #expect(game.energy.isFull)
        #expect(game.station.darkMatter == 40)
        #expect(game.station.energyRefillsRemaining == 2)
    }

    @Test func dailyLimitPersistsAndResetsAtMidnight() throws {
        var game = try funded(MergeGame(energy: Energy(current: 99, now: start)), dark: 80)
        let midnight = game.station.nextReset
        let time = midnight - 1
        #expect(game.refillEnergy(now: start, maxCost: 20) == true)
        #expect(game.refillEnergy(now: start, maxCost: 20) == false)
        _ = game.tapGenerator(at: miner, now: time)
        #expect(game.refillEnergy(now: time, maxCost: 20) == true)
        _ = game.tapGenerator(at: miner, now: time)
        game = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(game.station.energyRefillsRemaining == 0)
        #expect(!game.canRefillEnergy)
        #expect(game.refillEnergy(now: time, maxCost: 20) == false)
        #expect(game.station.darkMatter == 40)
        #expect(game.refillEnergy(now: midnight, maxCost: 20) == true)
        #expect(game.station.energyRefillsRemaining == 1)
        #expect(game.station.darkMatter == 20)
    }
}
