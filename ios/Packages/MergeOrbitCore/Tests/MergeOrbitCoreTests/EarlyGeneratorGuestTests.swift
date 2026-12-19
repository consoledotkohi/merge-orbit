import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)

private func generatorBoard(_ chains: [ItemChain]) -> Board {
    var board = Board()
    for chain in chains {
        guard let spot = board.nearestEmpty(to: BoardPosition(column: 0, row: 0)) else { continue }
        board[spot] = .generator(Generator(chain: chain))
    }
    return board
}

/// 무료 교체를 반복하며 발급된 모든 주문의 손님과 품목 체인을 모은다.
private func issued(chapter: Int, chains: [ItemChain], rounds: Int = 40) -> (guests: [GuestSpecies], chains: Set<ItemChain>, station: StationProgress, orders: [SupplyOrder]) {
    let board = generatorBoard(chains)
    var station = StationProgress(board: board, chapter: chapter, now: start)
    var guests = station.orders.map(\.guest)
    var seen = Set(station.orders.flatMap { $0.items.map(\.chain) })
    var all = station.orders
    for round in 0..<rounds {
        let now = start.addingTimeInterval(Double(round + 1) * 3600)
        let id = station.orders[round % station.orders.count].id
        _ = station.replace(id: id, board: board, storageFull: false, chapter: chapter, now: now, maxCost: 0)
        guests += station.orders.map(\.guest)
        all += station.orders
        seen.formUnion(station.orders.flatMap { $0.items.map(\.chain) })
    }
    return (guests, seen, station, all)
}

struct EarlyGeneratorGuestTests {
    @Test func chapterTwoSporeOrdersUseOnlyChapterTwoGuests() {
        let result = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
        #expect(result.chains.contains(.sporeFarm))
        #expect(result.guests.allSatisfy { $0.chapter <= 2 })
        #expect(!result.guests.contains(.murimuri) && !result.guests.contains(.kkumul))
    }

    @Test func chapterThreeCargoOrdersUseOnlyChapterThreeGuests() {
        let result = issued(chapter: 3, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock])
        #expect(result.chains.contains(.cargoDock))
        #expect(result.guests.allSatisfy { $0.chapter <= 3 })
        #expect(!result.guests.contains(.octo) && !result.guests.contains(.lumiwhale))
    }

    @Test func usualGuestsReturnWhenTheirChapterArrives() {
        let spore = issued(chapter: 3, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
        #expect(spore.guests.contains(.murimuri) || spore.guests.contains(.kkumul))
        let cargo = issued(chapter: 4, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock])
        #expect(cargo.guests.contains(.octo) || cargo.guests.contains(.lumiwhale))
    }

    @Test func visitorFollowsTheExistingEvenOddRule() throws {
        let spore = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
            .orders.filter { $0.items.first?.chain == .sporeFarm }
        try #require(!spore.isEmpty)
        for order in spore { #expect(order.guest == (order.id.isMultiple(of: 2) ? .pengla : .fros)) }
        let cargo = issued(chapter: 3, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm, .cargoDock])
            .orders.filter { $0.items.first?.chain == .cargoDock }
        try #require(!cargo.isEmpty)
        for order in cargo { #expect(order.guest == (order.id.isMultiple(of: 2) ? .murimuri : .kkumul)) }
    }

    @Test func otherChainsKeepTheirOwnGuests() {
        let result = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm])
        for order in result.orders where order.items.first?.chain == .miner {
            #expect(order.guest == .tinkerbot)
        }
        for order in result.orders where order.items.first?.chain == .cometTank {
            #expect(order.guest == (order.id.isMultiple(of: 2) ? .pengla : .fros))
        }
    }

    @Test func preferenceBonusUsesTheActualGuest() {
        func order(_ chain: ItemChain, _ guest: GuestSpecies) -> SupplyOrder {
            SupplyOrder(id: 2, item: Item(chain: chain, level: 2), isDaily: false, freeReplacementAt: start,
                        preferencesUnlocked: true, visitor: guest)
        }
        #expect(!order(.sporeFarm, .pengla).hasPreferenceBonus)
        #expect(order(.sporeFarm, .fros).hasPreferenceBonus)
        #expect(!order(.cargoDock, .murimuri).hasPreferenceBonus)
        #expect(!order(.cargoDock, .kkumul).hasPreferenceBonus)
    }

    @Test func reloadedDumplingStockOrderKeepsEarlyGuestAndPreference() throws {
        let stock = try #require(Cell(ingredientID: "dumpling-1"))
        var board = generatorBoard([.miner, .hydrofarm, .cometTank, .sporeFarm])
        let spot = try #require(board.nearestEmpty(to: BoardPosition(column: 5, row: 5)))
        board[spot] = stock
        let station = StationProgress(board: board, chapter: 2, now: start)
        let order = try #require(station.orders.first { $0.requiredCells == [stock] })
        #expect(order.guest.chapter <= 2)
        let reloaded = try JSONDecoder().decode(SupplyOrder.self, from: JSONEncoder().encode(order))
        #expect(reloaded == order)
        #expect(reloaded.guest == order.guest)
        #expect(reloaded.hasPreferenceBonus == order.hasPreferenceBonus)
    }

    @Test func existingOrdersKeepTheirGuestAndChapterSevenVisitorsStay() throws {
        let legacy = SupplyOrder(id: 2, item: Item(chain: .sporeFarm, level: 2), isDaily: false, freeReplacementAt: start)
        let decoded = try JSONDecoder().decode(SupplyOrder.self, from: JSONEncoder().encode(legacy))
        #expect(decoded.guest == .murimuri)
        let late = issued(chapter: 7, chains: ItemChain.allCases, rounds: 12)
        #expect(late.guests.contains(.oldlumen) && late.guests.contains(.nova))
    }

    @Test func reloadingKeepsIssuedGuests() throws {
        let result = issued(chapter: 2, chains: [.miner, .hydrofarm, .cometTank, .sporeFarm], rounds: 12)
        let data = try JSONEncoder().encode(result.station)
        let reloaded = try JSONDecoder().decode(StationProgress.self, from: data)
        #expect(reloaded.orders.map(\.guest) == result.station.orders.map(\.guest))
        #expect(reloaded.orders.map(\.id) == result.station.orders.map(\.id))
    }
}
