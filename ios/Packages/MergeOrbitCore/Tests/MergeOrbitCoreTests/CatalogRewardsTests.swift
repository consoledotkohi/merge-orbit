import Foundation
import Testing
@testable import MergeOrbitCore

struct CatalogRewardsTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    private var allItems: [Item] {
        ItemChain.allCases.flatMap { chain in
            (1...chain.maximumLevel).map { Item(chain: chain, level: $0) }
        }
    }

    private func savedGame(_ game: MergeGame, discovered: [Item], legacy: Bool = false, energy: Int? = nil) throws -> MergeGame {
        let encoded = try JSONEncoder().encode(game)
        var saved = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        saved["discovered"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(discovered))
        if legacy { saved.removeValue(forKey: "catalogRewardClaims") }
        if let energy {
            saved["energy"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Energy(current: energy, now: now)))
        }
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: saved))
    }

    @Test func legacyDiscoveriesAreClaimableWithoutAutomaticEnergy() throws {
        let start = MergeGame(energy: Energy(now: now))
        var game = try savedGame(start, discovered: allItems, legacy: true)
        let rewards = game.catalogRewards(now: now)
        #expect(game.energy.current == 100)
        #expect(allItems.count == 56)
        #expect(allItems.map(CatalogRewards.itemEnergy).reduce(0, +) == 84)
        for item in allItems {
            #expect(rewards.itemStatus(item) == .pending)
            #expect(CatalogRewards.itemEnergy(item) == (item.level <= 4 ? 1 : 2))
        }
        for chain in ItemChain.allCases {
            #expect(rewards.sectionStatus(chain) == .pending)
            #expect(rewards.hasPendingRewards(in: chain))
        }
        #expect(rewards.completionStatus == .pending)
        #expect(rewards.pendingTotal == 240)
        #expect(rewards.canClaimAll)
        #expect(game.claimAllCatalogRewards(now: now) == .claimed(240))
        #expect(game.energy.current == 340)
        #expect(game.claimAllCatalogRewards(now: now) == .nothingToClaim)

        var restarted = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        let restored = restarted.catalogRewards(now: now)
        #expect(restored.pendingTotal == 0)
        #expect(!restored.canClaimAll)
        #expect(restored.completionStatus == .claimed)
        for chain in ItemChain.allCases {
            #expect(restored.sectionStatus(chain) == .claimed)
            #expect(!restored.hasPendingRewards(in: chain))
        }
        for item in allItems { #expect(restored.itemStatus(item) == .claimed) }
        #expect(restarted.claimAllCatalogRewards(now: now) == .nothingToClaim)
        #expect(restarted.energy.current == 340)
    }

    @Test func lastDiscoveryUnlocksOnlyOutstandingRewards() throws {
        let last = try #require(allItems.last)
        let firstPosition = BoardPosition(column: 0, row: 0)
        let secondPosition = BoardPosition(column: 1, row: 0)
        let ingredient = Item(chain: last.chain, level: last.level - 1)
        var board = Board()
        board[firstPosition] = .item(ingredient)
        board[secondPosition] = .item(ingredient)
        let start = MergeGame(board: board, energy: Energy(current: 12, now: now))
        var game = try savedGame(start, discovered: Array(allItems.dropLast()))
        let before = game.catalogRewards(now: now)
        #expect(before.itemStatus(last) == .locked)
        #expect(before.sectionStatus(last.chain) == .locked)
        #expect(before.completionStatus == .locked)
        #expect(before.pendingTotal == 130)
        #expect(game.claimAllCatalogRewards(now: now) == .claimed(130))

        #expect(game.drag(from: firstPosition, to: secondPosition)
            == .merged(into: .item(last), at: secondPosition, clearedScrap: []))
        #expect(game.energy.current == 142)
        let after = game.catalogRewards(now: now)
        #expect(after.itemStatus(last) == .pending)
        #expect(after.sectionStatus(last.chain) == .pending)
        #expect(after.completionStatus == .pending)
        #expect(after.pendingTotal == 110)
        #expect(game.claimAllCatalogRewards(now: now) == .claimed(110))
        #expect(game.energy.current == 252)
    }

    @Test func overCapacityLeavesEveryRewardPendingAndExactCapacitySucceeds() throws {
        let start = MergeGame(energy: Energy(current: 760, now: now))
        var game = try savedGame(start, discovered: allItems)
        let before = game.energy
        let later = now.addingTimeInterval(90)

        #expect(game.catalogRewards(now: later).remainingCapacity == 239)
        #expect(!game.catalogRewards(now: later).canClaimAll)
        #expect(game.claimAllCatalogRewards(now: later) == .wouldExceedCapacity)
        #expect(game.energy == before)

        game = try savedGame(game, discovered: allItems, energy: 759)
        #expect(game.catalogRewards(now: later).remainingCapacity == 240)
        #expect(game.catalogRewards(now: later).pendingTotal == 240)
        #expect(game.catalogRewards(now: later).canClaimAll)
        #expect(game.claimAllCatalogRewards(now: later) == .claimed(240))
        #expect(game.energy.current == 999)
        #expect(game.catalogRewards(now: later).remainingCapacity == 0)
    }

    @Test func naturalRegenerationKeepsItsOwnLimit() throws {
        let start = MergeGame(energy: Energy(current: 98, now: now))
        var game = try savedGame(start, discovered: Array(allItems.prefix(1)))
        let later = now.addingTimeInterval(900)
        #expect(game.catalogRewards(now: later).remainingCapacity == 899)
        #expect(game.claimAllCatalogRewards(now: later) == .claimed(1))
        #expect(game.energy.current == 101)
        #expect(game.energy.regenerated(now: later.addingTimeInterval(900)).current == 101)
    }
}
