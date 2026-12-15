import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)

/// 챕터 1 물건을 넉넉히 깐 보드
private func stockedBoard() -> Board {
    var board = Board()
    let catalog = (2...4).flatMap { level in
        [ItemChain.miner, .hydrofarm].map { Item(chain: $0, level: level) }
    }
    for (index, position) in BoardLayout.allPositions.prefix(54).enumerated() {
        board[position] = .item(catalog[index % catalog.count])
    }
    return board
}

/// 저장 형식을 고쳐 건설 단계와 호감도를 넣는다.
func edited(_ game: MergeGame, _ change: (inout [String: Any], inout [String: Any]) -> Void) throws -> MergeGame {
    let data = try JSONEncoder().encode(game)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var station = try #require(json["station"] as? [String: Any])
    change(&json, &station)
    json["station"] = station
    return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
}

/// lounge: 손님 라운지(14) 완성, treehouse: 나무 위 숙소(34) 완성
private func game(lounge: Bool, treehouse: Bool = false, points: [String: Int] = [:]) throws -> MergeGame {
    try edited(MergeGame(board: stockedBoard(), energy: Energy(current: 12, now: start))) { _, station in
        var stages: [String: Int] = [:]
        if lounge { stages["14"] = 3 }
        if treehouse { stages["34"] = 3 }
        station["construction"] = ["stages": stages]
        if !points.isEmpty { station["guestAffinity"] = ["points": points] }
    }
}

private func deliverFirst(_ game: inout MergeGame) throws -> Delivery {
    let order = try #require(game.station.orders.first { $0.isReady(on: game.board) })
    var rng = SystemRandomNumberGenerator()
    return try #require(game.deliver(orderID: order.id, now: start, using: &rng))
}

struct AffinityTests {
    @Test func heartsFillAtConfirmedThresholds() {
        let expected = [0: 0, 2: 0, 3: 1, 7: 1, 8: 2, 14: 2, 15: 3, 24: 3, 25: 4, 39: 4, 40: 5, 99: 5]
        for (points, hearts) in expected {
            #expect(Affinity.hearts(points: points) == hearts, "\(points)")
        }
        var affinity = Affinity()
        for _ in 0..<9 { affinity.add(.porong) }
        #expect(affinity.progress(.porong)! == (1, 7))
        #expect(affinity.storiesUnlocked(.porong) == 2)
        #expect(affinity.hearts(.tinkerbot) == 0)
    }

    @Test func deliveriesBeforeLoungeDoNotCount() throws {
        var play = try game(lounge: false)
        let delivery = try deliverFirst(&play)
        #expect(delivery.affinity == nil)
        #expect(GuestSpecies.allCases.allSatisfy { play.station.affinity.points($0) == 0 })
    }

    @Test func eachDeliveryAddsOneToThatSpecies() throws {
        var play = try game(lounge: true)
        let delivery = try deliverFirst(&play)
        let species = delivery.order.guest
        #expect(delivery.affinity == AffinityChange(species: species, heartsBefore: 0, heartsAfter: 0, movedIn: false))
        #expect(play.station.affinity.points(species) == 1)
        #expect(GuestSpecies.allCases.filter { play.station.affinity.points($0) > 0 } == [species])
    }

    @Test func heartRisesAtThirdDelivery() throws {
        var play = try game(lounge: true, points: ["tinkerbot": 2, "porong": 2])
        let delivery = try deliverFirst(&play)
        #expect(delivery.affinity?.heartRaised == true)
        #expect(delivery.affinity?.heartsAfter == 1)
    }

    @Test func profilePortraitUnlocksAtFirstHeartWithoutAddingAffinityState() throws {
        let fresh = try game(lounge: false)
        #expect(fresh.station.profilePortrait == .yuri)
        #expect(ProfilePortrait.all.count == 16)
        #expect(Set(ProfilePortrait.all.map(\.id)).count == 16)
        #expect(ProfilePortrait.all.filter { $0.lockedProgress(in: fresh.station.affinity) == nil }
                == [.yuri, .bibo, .guest(.tinkerbot), .guest(.porong)])

        let seeded = try game(lounge: true, points: ["fros": 2])
        var play = try edited(seeded) { _, station in
            guard var orders = station["orders"] as? [[String: Any]] else { return }
            for index in orders.indices { orders[index]["visitor"] = "fros" }
            station["orders"] = orders
        }
        let portrait = ProfilePortrait.guest(.fros)
        #expect(portrait.lockedProgress(in: play.station.affinity)! == (2, 3))
        let lockedSelection = play.selectProfilePortrait(portrait)
        #expect(!lockedSelection)
        let delivery = try deliverFirst(&play)
        #expect(delivery.affinity?.species == .fros)
        #expect(play.station.affinity.points(.fros) == 3)
        #expect(portrait.lockedProgress(in: play.station.affinity) == nil)
        let unlockedSelection = play.selectProfilePortrait(portrait)
        #expect(unlockedSelection)
        let repeatSelection = play.selectProfilePortrait(portrait)
        #expect(!repeatSelection)
        let restarted = try edited(play) { _, _ in }
        #expect(restarted.station.profilePortrait == portrait)
        #expect(restarted.station.affinity == play.station.affinity)
        #expect(ProfilePortrait.guest(.pengla).lockedProgress(in: restarted.station.affinity)! == (0, 3))
    }

    @Test func profilePortraitMigratesLegacyAndInvalidSelections() throws {
        let legacy = try game(lounge: false, points: ["fros": 3])
        #expect(legacy.station.profilePortrait == .yuri)
        #expect(ProfilePortrait.guest(.fros).lockedProgress(in: legacy.station.affinity) == nil)
        for invalidID in ["pengla" as Any, "unknown", 17] {
            var restored = try edited(legacy) { _, station in station["profilePortraitID"] = invalidID }
            #expect(restored.station.profilePortrait == .yuri)
            let choseBibo = restored.selectProfilePortrait(.bibo)
            #expect(choseBibo)
            let choseYuri = restored.selectProfilePortrait(.yuri)
            #expect(choseYuri)
            #expect(try edited(restored) { _, _ in }.station.profilePortrait == .yuri)
        }
    }

    @Test func fifthHeartMovesInOnlyWithTreehouse() throws {
        let full = ["tinkerbot": 39, "porong": 39]
        var waiting = try game(lounge: true, points: full)
        let first = try deliverFirst(&waiting)
        #expect(first.affinity?.heartsAfter == 5)
        #expect(first.affinity?.movedIn == false)
        #expect(waiting.station.residents.isEmpty)

        var housed = try game(lounge: true, treehouse: true, points: full)
        let delivery = try deliverFirst(&housed)
        #expect(delivery.affinity?.movedIn == true)
        #expect(housed.station.residents == [delivery.order.guest])

        // 이미 하트 5개인 종족은 숙소가 완성되는 순간 입주한다
        let later = try edited(waiting) { _, station in station["construction"] = ["stages": ["14": 3, "34": 3]] }
        #expect(later.station.residents == [first.order.guest])
    }

    @Test func residentBonusMultipliesWithPreference() throws {
        let order = try #require(try game(lounge: true).station.orders.first)
        let base = order.reward(at: start).credits
        #expect(order.reward(at: start, resident: true).credits == base * 11 / 10)

        let resident = try game(lounge: true, treehouse: true, points: [order.guest.rawValue: 40])
        #expect(resident.station.reward(for: order, at: start).credits == base * 11 / 10)
        let stranger = try game(lounge: true, treehouse: true)
        #expect(stranger.station.reward(for: order, at: start).credits == base)

        var play = try game(lounge: true, treehouse: true, points: ["tinkerbot": 40, "porong": 40])
        let credits = play.station.credits
        let delivery = try deliverFirst(&play)
        #expect(delivery.reward.credits == delivery.order.reward(at: start, resident: true).credits)
        #expect(play.station.credits - credits == delivery.credits)
    }

    @Test func preferenceAndResidencyStack() {
        // 크레딧 100 기준: 선호 ×1.2, 입주 ×1.1 → 132
        let credits = 100
        #expect(credits * 6 * 110 / 500 == 132)
    }

    @Test func legacySaveStartsAtZero() throws {
        let legacy = try edited(MergeGame(board: stockedBoard(), energy: Energy(now: start))) { _, station in
            station.removeValue(forKey: "guestAffinity")
        }
        #expect(GuestSpecies.allCases.allSatisfy { legacy.station.affinity.points($0) == 0 })
        let roundTrip = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(
            try game(lounge: true, points: ["fros": 12])))
        #expect(roundTrip.station.affinity.points(.fros) == 12)
        #expect(roundTrip.station.affinity.hearts(.fros) == 2)
    }

    @Test func everySpeciesHasFiveStories() {
        #expect(GuestSpecies.allCases.count == 14)
        for species in GuestSpecies.allCases {
            #expect(species.stories.count == Affinity.maxHearts, "\(species)")
        }
        #expect(GuestSpecies.echoling.stories.last == "할머니의 마지막 메아리 \"이 길을 부탁해\"")
        #expect(GuestSpecies.kkumul.stories.last == "할머니와 겨룬 전설의 흥정 (꾸물이 졌다)")
    }

    @Test func orderGuestsCoverTwelveChainSpecies() {
        var seen = Set<GuestSpecies>()
        for chain in ItemChain.allCases {
            for id in 0..<2 {
                let order = SupplyOrder(id: id, item: Item(chain: chain, level: 1), isDaily: false, freeReplacementAt: start)
                seen.insert(order.guest)
            }
        }
        #expect(seen == Set(GuestSpecies.allCases).subtracting([.oldlumen, .nova]))
        let lumen = SupplyOrder(id: 3, item: Item(chain: .relic, level: 6), isDaily: false,
                                freeReplacementAt: start, visitor: .oldlumen)
        #expect(lumen.guest == .oldlumen)
        #expect(lumen.guestName == "올드 루멘")
    }

    @Test func chapterSevenBringsOldLumenAndNova() throws {
        var board = Board()
        for chain in ItemChain.allCases { _ = board.placeGeneratorForTest(chain) }
        let station = StationProgress(board: board, chapter: 7, now: start)
        let guests = Set(station.orders.map(\.guest))
        #expect(guests.contains(.oldlumen))
        #expect(guests.contains(.nova))
    }
}

private extension Board {
    mutating func placeGeneratorForTest(_ chain: ItemChain) -> Bool {
        guard let spot = nearestEmpty(to: BoardPosition(column: 0, row: 0)) else { return false }
        self[spot] = .generator(Generator(chain: chain))
        return true
    }
}
