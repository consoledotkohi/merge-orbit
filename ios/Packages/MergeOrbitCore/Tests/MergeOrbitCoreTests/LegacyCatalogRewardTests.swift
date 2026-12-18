import Foundation
import Testing
@testable import MergeOrbitCore

/// 도감 보상을 일부만 수령한 구버전 저장이 재로드 뒤에도 미수령분만 수령되고 중복 지급되지 않는지 확인한다.
/// 표본은 일곱 계열 × 8단계 고정값이며 입력 저장 JSON과 기대값 모두 손으로 적었다.
/// 12단계 전환 전에 지켜야 하는 회귀다. 구 저장의 미수령 구역·완성 보상은 단계 수와 무관하게 수령 가능해야 하고,
/// 전환이 이를 깨면 이 테스트가 실패해 보존 방식(예: 구 8단계 기준 판정)을 정하게 한다.
struct LegacyCatalogRewardTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    private struct Sample {
        let chain: ItemChain
        let discovered: [Int]
        let claimed: [Int]
        let sectionClaimed: Bool
        let pending: [Int]
    }

    // 계열별 발견·수령 상태. 수령 에너지: 4단계 이하 1, 5단계 이상 2.
    private let samples: [Sample] = [
        // 전부 발견, 전부 수령, 구역 수령 → 남은 보상 없음
        Sample(chain: .miner, discovered: Array(1...8), claimed: Array(1...8), sectionClaimed: true, pending: []),
        // 전부 발견, 1~4 수령, 구역 미수령 → 5~8 (2×4) + 구역 8
        Sample(chain: .hydrofarm, discovered: Array(1...8), claimed: [1, 2, 3, 4], sectionClaimed: false, pending: [5, 6, 7, 8]),
        // 1~6 발견, 1~3 수령 → 4(1) + 5,6(2×2)
        Sample(chain: .cometTank, discovered: Array(1...6), claimed: [1, 2, 3], sectionClaimed: false, pending: [4, 5, 6]),
        // 전부 발견, 홀수 수령 → 2,4(1×2) + 6,8(2×2) + 구역 8
        Sample(chain: .sporeFarm, discovered: Array(1...8), claimed: [1, 3, 5, 7], sectionClaimed: false, pending: [2, 4, 6, 8]),
        // 전부 발견, 아이템은 전부 수령, 구역만 미수령 → 구역 8
        Sample(chain: .cargoDock, discovered: Array(1...8), claimed: Array(1...8), sectionClaimed: false, pending: []),
        // 2,3,7 발견, 2 수령 → 3(1) + 7(2)
        Sample(chain: .plasma, discovered: [2, 3, 7], claimed: [2], sectionClaimed: false, pending: [3, 7]),
        // 1,2 발견, 수령 없음 → 1(1) + 2(1)
        Sample(chain: .relic, discovered: [1, 2], claimed: [], sectionClaimed: false, pending: [1, 2]),
    ]

    /// 구 저장의 고정 7계열. 현행 `ItemChain.allCases`가 바뀌어도 표본은 변하지 않는다.
    private var legacyChains: [ItemChain] { samples.map(\.chain) }

    private let initialEnergy = 100

    // 구 저장 표본에서 구역 보상이 대기 중인 계열. 단계 수와 무관하게 고정이다.
    private let pendingSections: Set<ItemChain> = [.hydrofarm, .sporeFarm, .cargoDock]
    private let expectedTotal = 48   // 항목 24 + 구역 3 × 8

    private func itemJSON(_ chain: ItemChain, _ level: Int) -> [String: Any] {
        ["chain": chain.rawValue, "level": level]
    }

    private func decodedSave(energy: Int, discovered: [[String: Any]], claims: [String: Any]) throws -> MergeGame {
        let start = MergeGame(energy: Energy(current: energy, now: now))
        var saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(start)) as? [String: Any])
        saved["discovered"] = discovered
        saved["catalogRewardClaims"] = claims
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: saved))
    }

    private func legacySave(energy: Int? = nil) throws -> MergeGame {
        try decodedSave(
            energy: energy ?? initialEnergy,
            discovered: samples.flatMap { sample in sample.discovered.map { itemJSON(sample.chain, $0) } },
            claims: [
                "items": samples.flatMap { sample in sample.claimed.map { itemJSON(sample.chain, $0) } },
                "sections": samples.filter(\.sectionClaimed).map { $0.chain.rawValue },
                "completion": false,
            ])
    }

    /// 7계열 × 8단계 전부 발견, 항목과 구역 전부 수령, 완성 보상(100)만 미수령인 구 저장.
    private func completionOnlySave(energy: Int? = nil) throws -> MergeGame {
        let chains = legacyChains
        return try decodedSave(
            energy: energy ?? initialEnergy,
            discovered: chains.flatMap { chain in (1...8).map { itemJSON(chain, $0) } },
            claims: [
                "items": chains.flatMap { chain in (1...8).map { itemJSON(chain, $0) } },
                "sections": chains.map(\.rawValue),
                "completion": false,
            ])
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
    }

    private func expectMixedStatuses(_ rewards: CatalogRewards, afterClaim: Bool) {
        for sample in samples {
            for level in 1...8 {
                let item = Item(chain: sample.chain, level: level)
                let expected: CatalogRewardStatus
                if sample.claimed.contains(level) || (afterClaim && sample.pending.contains(level)) {
                    expected = .claimed
                } else if sample.pending.contains(level) {
                    expected = .pending
                } else {
                    expected = .locked
                }
                #expect(rewards.itemStatus(item) == expected, "\(sample.chain.rawValue)-\(level)")
            }
            let sectionExpected: CatalogRewardStatus
            if sample.sectionClaimed || (afterClaim && pendingSections.contains(sample.chain)) {
                sectionExpected = .claimed
            } else if pendingSections.contains(sample.chain) {
                sectionExpected = .pending
            } else {
                sectionExpected = .locked
            }
            #expect(rewards.sectionStatus(sample.chain) == sectionExpected, "\(sample.chain.rawValue)")
        }
        // 별빛 렌즈는 발견·수령 모두 없고, 일곱 구역이 다 차지 않았으므로 완성 보상도 잠김.
        #expect(rewards.sectionStatus(.starlight) == .locked)
        #expect(rewards.completionStatus == .locked)
    }

    @Test func mixedLegacyClaimsExposeOnlyUnclaimedRewards() throws {
        let game = try legacySave()
        let rewards = game.catalogRewards(now: now)
        expectMixedStatuses(rewards, afterClaim: false)
        #expect(rewards.pendingTotal == expectedTotal)
        #expect(rewards.canClaimAll)
        #expect(!rewards.hasPendingRewards(in: .miner))
        #expect(rewards.hasPendingRewards(in: .relic))
        #expect(rewards.hasPendingRewards(in: .cargoDock) == pendingSections.contains(.cargoDock))
        #expect(!rewards.hasPendingRewards(in: .starlight))
        #expect(game.energy.current == initialEnergy)
    }

    @Test func reloadedMixedSaveClaimsOnlyOutstandingOnceWithoutDuplicates() throws {
        var game = try reload(legacySave())
        let rewards = game.catalogRewards(now: now)
        expectMixedStatuses(rewards, afterClaim: false)

        #expect(game.claimAllCatalogRewards(now: now) == .claimed(expectedTotal))
        #expect(game.energy.current == initialEnergy + expectedTotal)
        expectMixedStatuses(game.catalogRewards(now: now), afterClaim: true)
        #expect(game.claimAllCatalogRewards(now: now) == .nothingToClaim)

        var restarted = try reload(game)
        let restored = restarted.catalogRewards(now: now)
        expectMixedStatuses(restored, afterClaim: true)
        #expect(restored.pendingTotal == 0)
        #expect(!restored.canClaimAll)
        #expect(restarted.claimAllCatalogRewards(now: now) == .nothingToClaim)
        #expect(restarted.energy.current == initialEnergy + expectedTotal)
    }

    @Test func discoveriesAfterReloadAddOnlyTheNewRewards() throws {
        var game = try reload(legacySave())
        #expect(game.claimAllCatalogRewards(now: now) == .claimed(expectedTotal))
        let energyAfterFirstClaim = game.energy.current

        // 이미 수령한 2단계(철광석)를 다시 발견 목록에 넣어도 새 보상은 없다. 새로 발견한 relic 3·plasma 4만 1씩.
        var saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        var discovered = try #require(saved["discovered"] as? [[String: Any]])
        discovered.append(itemJSON(.miner, 2))
        discovered.append(itemJSON(.relic, 3))
        discovered.append(itemJSON(.plasma, 4))
        saved["discovered"] = discovered
        var later = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: saved))

        let rewards = later.catalogRewards(now: now)
        #expect(rewards.pendingTotal == 2)
        #expect(rewards.itemStatus(Item(chain: .relic, level: 3)) == .pending)
        #expect(rewards.itemStatus(Item(chain: .plasma, level: 4)) == .pending)
        #expect(rewards.itemStatus(Item(chain: .miner, level: 2)) == .claimed)
        #expect(rewards.itemStatus(Item(chain: .relic, level: 1)) == .claimed)
        #expect(later.claimAllCatalogRewards(now: now) == .claimed(2))
        #expect(later.energy.current == energyAfterFirstClaim + 2)
        #expect(later.claimAllCatalogRewards(now: now) == .nothingToClaim)
    }

    @Test func mixedSaveOverCapacityKeepsRewardsPendingAndExactCapacityClaimsOnce() throws {
        // 남은 용량이 미수령 합계보다 1 모자라면 아무것도 바뀌지 않는다.
        var tooFull = try reload(legacySave(energy: Energy.capacity - expectedTotal + 1))
        let before = tooFull.energy
        #expect(tooFull.catalogRewards(now: now).remainingCapacity == expectedTotal - 1)
        #expect(!tooFull.catalogRewards(now: now).canClaimAll)
        #expect(tooFull.claimAllCatalogRewards(now: now) == .wouldExceedCapacity)
        #expect(tooFull.energy == before)
        expectMixedStatuses(tooFull.catalogRewards(now: now), afterClaim: false)

        var exact = try reload(legacySave(energy: Energy.capacity - expectedTotal))
        #expect(exact.claimAllCatalogRewards(now: now) == .claimed(expectedTotal))
        #expect(exact.energy.current == Energy.capacity)
        #expect(exact.claimAllCatalogRewards(now: now) == .nothingToClaim)
        #expect(exact.energy.current == Energy.capacity)
    }

    // MARK: 완성 보상만 남은 구 저장

    @Test func completionOnlyLegacySaveClaimsHundredOnceAcrossReloads() throws {
        #expect(legacyChains.count == 7)
        var game = try reload(completionOnlySave())
        let rewards = game.catalogRewards(now: now)
        #expect(rewards.pendingTotal == CatalogRewards.completionEnergy)
        #expect(rewards.pendingTotal == 100)
        #expect(rewards.completionStatus == .pending)
        #expect(rewards.canClaimAll)
        for chain in legacyChains {
            #expect(rewards.sectionStatus(chain) == .claimed)
            #expect(!rewards.hasPendingRewards(in: chain))
            for level in 1...8 { #expect(rewards.itemStatus(Item(chain: chain, level: level)) == .claimed) }
        }

        #expect(game.claimAllCatalogRewards(now: now) == .claimed(100))
        #expect(game.energy.current == initialEnergy + 100)
        #expect(game.claimAllCatalogRewards(now: now) == .nothingToClaim)

        var restarted = try reload(game)
        let restored = restarted.catalogRewards(now: now)
        #expect(restored.completionStatus == .claimed)
        #expect(restored.pendingTotal == 0)
        #expect(!restored.canClaimAll)
        #expect(restarted.claimAllCatalogRewards(now: now) == .nothingToClaim)
        #expect(restarted.energy.current == initialEnergy + 100)
    }

    @Test func completionOnlySaveRespectsEnergyCapacityExactly() throws {
        var tooFull = try reload(completionOnlySave(energy: Energy.capacity - 99))
        let before = tooFull.energy
        #expect(tooFull.claimAllCatalogRewards(now: now) == .wouldExceedCapacity)
        #expect(tooFull.energy == before)
        #expect(tooFull.catalogRewards(now: now).completionStatus == .pending)

        var exact = try reload(completionOnlySave(energy: Energy.capacity - 100))
        #expect(exact.claimAllCatalogRewards(now: now) == .claimed(100))
        #expect(exact.energy.current == Energy.capacity)
        #expect(exact.claimAllCatalogRewards(now: now) == .nothingToClaim)
    }
}
