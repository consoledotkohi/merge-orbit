import Foundation
import Testing
@testable import MergeOrbitCore

struct NotificationCandidatesTests {
    private let start = Date(timeIntervalSince1970: 1_780_000_000)
    private let first = BoardPosition(column: 0, row: 0)
    private let second = BoardPosition(column: 1, row: 0)

    @Test func energyCandidateAccountsForElapsedTicksAndPartialProgress() {
        let game = MergeGame(energy: Energy(current: 97, now: start))
        let fullAt = start + 270
        #expect(game.notificationCandidates(now: start - 10).energyFullAt == fullAt - 10)
        #expect(game.notificationCandidates(now: start + 135).energyFullAt == fullAt)
        #expect(game.notificationCandidates(now: fullAt - 0.25).energyFullAt == fullAt)
        #expect(game.notificationCandidates(now: fullAt).energyFullAt == nil)
        #expect(game.notificationCandidates(now: fullAt + 90).energyFullAt == nil)
        #expect(game.energy == Energy(current: 97, now: start))
    }

    @Test(arguments: [100, 101, 999])
    func alreadyFullEnergyHasNoCandidate(amount: Int) {
        let game = MergeGame(energy: Energy(current: amount, now: start))
        #expect(game.notificationCandidates(now: start + 90).energyFullAt == nil)
    }

    @Test func candidatesUseOneTimeWithoutChangingSavedState() throws {
        var board = Board()
        board[first] = .special(coolingGenerator(.crate, at: start))
        board[second] = .special(coolingGenerator(.capsule, at: start))
        board[BoardPosition(column: 2, row: 0)] = .special(SpecialGenerator(kind: .starlightLens, level: 1))
        board[BoardPosition(column: 3, row: 0)] = .special(SpecialGenerator(kind: .crate, level: 1))
        let game = MergeGame(board: board, energy: Energy(current: 90, now: start))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let saved = try encoder.encode(game)
        let justBeforeCapsule = game.notificationCandidates(now: start + 599.75)
        #expect(justBeforeCapsule.energyFullAt == start + 900)
        #expect(justBeforeCapsule.specialGeneratorCompletions == [
            .init(position: first, readyAt: start + 1200),
            .init(position: second, readyAt: start + 600),
        ])
        #expect(game.notificationCandidates(now: start + 600).specialGeneratorCompletions == [
            .init(position: first, readyAt: start + 1200),
        ])
        #expect(game.notificationCandidates(now: start + 1200).specialGeneratorCompletions.isEmpty)
        #expect(game.notificationCandidates(now: start + 1201).specialGeneratorCompletions.isEmpty)
        #expect(try encoder.encode(game) == saved)
        let restored = try JSONDecoder().decode(MergeGame.self, from: saved)
        #expect(restored.notificationCandidates(now: start + 599.75) == justBeforeCapsule)
    }

    @Test func skipRemovesOldCandidateAndReuseCreatesNewCandidate() throws {
        var board = Board()
        board[first] = .special(coolingGenerator(.capsule, at: start))
        var game = try funded(MergeGame(board: board, energy: Energy(now: start)), dark: 5)
        let reuseAt = start + 60
        let skippedCapsule = game.skipCooldown(at: first, now: reuseAt, maxCost: 5)
        #expect(skippedCapsule)
        #expect(game.notificationCandidates(now: reuseAt).specialGeneratorCompletions.isEmpty)
        var rng = FixedRandom(value: .max)
        for _ in 0..<3 {
            guard case .reward = game.openSpecial(at: first, now: reuseAt, using: &rng) else {
                Issue.record("캡슐 보상 누락")
                return
            }
        }
        #expect(game.board[first] == .empty)
        #expect(game.notificationCandidates(now: reuseAt).specialGeneratorCompletions.isEmpty)

        board[first] = .special(coolingGenerator(.crate, at: start))
        game = try funded(MergeGame(board: board, energy: Energy(now: start)), dark: 10)
        let skippedCrate = game.skipCooldown(at: first, now: reuseAt, maxCost: 10)
        #expect(skippedCrate)
        #expect(game.notificationCandidates(now: reuseAt).specialGeneratorCompletions.isEmpty)
        for _ in 0..<8 {
            guard case .produced = game.openSpecial(at: first, now: reuseAt, using: &rng) else {
                Issue.record("보급 상자 생산 실패")
                return
            }
        }
        #expect(game.notificationCandidates(now: reuseAt).specialGeneratorCompletions == [
            .init(position: first, readyAt: reuseAt + 1200),
        ])
    }

    @Test func mergingCapsulesLeavesOnlyTheCurrentGeneratorsCooldown() {
        var board = Board()
        board[first] = .special(coolingGenerator(.capsule, at: start))
        board[second] = .special(coolingGenerator(.capsule, at: start + 60))
        var game = MergeGame(board: board, energy: Energy(now: start))
        _ = game.drag(from: second, to: first)
        #expect(game.board[second] == .empty)
        #expect(game.notificationCandidates(now: start + 60).specialGeneratorCompletions == [
            .init(position: first, readyAt: start + 660),
        ])
    }

    private func coolingGenerator(_ kind: SpecialGenerator.Kind, at time: Date) -> SpecialGenerator {
        var generator = SpecialGenerator(kind: kind, level: 1)
        for _ in 0..<(kind == .crate ? 8 : 3) {
            generator.use(now: time)
        }
        return generator
    }
}
