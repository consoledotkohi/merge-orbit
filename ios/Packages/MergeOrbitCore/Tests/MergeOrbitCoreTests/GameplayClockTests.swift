import Foundation
import Testing
@testable import MergeOrbitCore

struct GameplayClockTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let bootID = UUID()

    @Test func calendarJumpsDoNotChangeGameTimers() throws {
        let url = try makeAnchorURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reset = StationProgress.nextReset(after: start)
        let beforeReset = reset.addingTimeInterval(-60)
        var elapsed: TimeInterval = 100
        let clock = GameplayClock(localAnchorURL: url, bootID: bootID, wallTime: beforeReset) { elapsed }
        var energy = Energy(current: 10, now: clock.now)
        var game = MergeGame.newGame(now: clock.now)
        let item = Item(chain: .miner, level: 1)
        let order = SupplyOrder(id: 1, item: item, isDaily: false, freeReplacementAt: clock.now,
                                expressUntil: clock.now.addingTimeInterval(StationProgress.expressWindow))
        var crate = SpecialGenerator(kind: .crate, level: 1)
        for _ in 0..<crate.capacity { crate.use(now: clock.now) }

        // Reopen after each wall-clock correction with the same boot elapsed time.
        for wallTime in [beforeReset.addingTimeInterval(-86_400), beforeReset.addingTimeInterval(86_400),
                         beforeReset] {
            let reopened = GameplayClock(localAnchorURL: url, bootID: bootID, wallTime: wallTime) { elapsed }
            energy.regenerate(now: reopened.now)
            game.resume(now: reopened.now)
            #expect(energy.current == 10)
            #expect(energy.lastRegenAt == beforeReset)
            #expect(game.station.nextReset == reset)
            #expect(order.isExpress(at: reopened.now))
            #expect(crate.remaining(at: reopened.now) == 0)
            #expect(crate.skipCost(at: reopened.now) == 10)
        }

        elapsed += 60
        game.resume(now: clock.now)
        #expect(game.station.nextReset > reset)

        elapsed += 30
        energy.regenerate(now: clock.now)
        #expect(energy.current == 11)

        elapsed += StationProgress.expressWindow - 90
        let reopened = GameplayClock(localAnchorURL: url, bootID: bootID,
                                     wallTime: beforeReset.addingTimeInterval(-86_400)) { elapsed }
        #expect(!order.isExpress(at: reopened.now))
        #expect(order.reward(at: reopened.now) == order.reward(at: clock.now))
        #expect(crate.remaining(at: reopened.now) == 0)

        elapsed += 300
        #expect(crate.remaining(at: reopened.now) == crate.capacity)
        #expect(crate.skipCost(at: reopened.now) == nil)
    }

    @Test func legacySaveAndNewBootKeepOfflineRecovery() throws {
        let url = try makeAnchorURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let persistedEnergy = try JSONEncoder().encode(Energy(current: 10, now: start))
        var energy = try JSONDecoder().decode(Energy.self, from: persistedEnergy)

        let first = GameplayClock(localAnchorURL: url, bootID: bootID,
                                 wallTime: start.addingTimeInterval(180)) { 100 }
        energy.regenerate(now: first.now)
        #expect(energy.current == 12)

        let reboot = GameplayClock(localAnchorURL: url, bootID: UUID(),
                                  wallTime: start.addingTimeInterval(360)) { 200 }
        energy.regenerate(now: reboot.now)
        #expect(energy.current == 14)

        let transferred = GameplayClock(localAnchorURL: url, bootID: UUID(),
                                        wallTime: start.addingTimeInterval(540)) { 300 }
        energy.regenerate(now: transferred.now)
        #expect(energy.current == 16)
    }

    @Test func unavailableBootIdentifierStillUsesElapsedTimeInProcess() throws {
        let url = try makeAnchorURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var elapsed: TimeInterval = 10
        let clock = GameplayClock(localAnchorURL: url, bootID: nil, wallTime: start) { elapsed }
        elapsed += 3_600
        #expect(clock.now == start.addingTimeInterval(3_600))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    private func makeAnchorURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory.appending(path: "game.json.clock")
    }
}
