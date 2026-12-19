import Foundation
import Testing
@testable import MergeOrbitCore

/// 별가루 제분소 정원 완공 뒤, 보드에 있는 반죽·생면 재고만 일반·막힘 구제 주문으로 허용하는지 확인한다.
struct MillStockOrderTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private let position = BoardPosition(column: 0, row: 0)

    /// 정원(35)과 상단 캠프(33)를 완공한 저장. `garden`이 false면 정원만 뺀다. 주문은 새 묶음으로 다시 발급한다.
    /// `extraStages`는 1장 관제실(15)·라운지(14)처럼 추가로 완공할 건물이다.
    private func makeStation(board: Board, chapter: Int, garden: Bool = true,
                             extraStages: [String: Int] = [:]) throws -> StationProgress {
        let seed = StationProgress(board: Board(), chapter: chapter, now: now)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(seed)) as? [String: Any])
        var stages = ["33": 3]
        if garden { stages["35"] = 3 }
        stages.merge(extraStages) { _, new in new }
        json["construction"] = ["stages": stages]
        json["orders"] = [Any]()
        json["nextID"] = 0
        json["batch"] = nil
        json["displaySlots"] = nil
        json["recentOrdinaryItems"] = nil
        var result = try JSONDecoder().decode(StationProgress.self, from: JSONSerialization.data(withJSONObject: json))
        result.prepareOrderBatch(board: board, chapter: chapter, now: now)
        return result
    }

    private func reloaded(_ station: StationProgress) throws -> StationProgress {
        try JSONDecoder().decode(StationProgress.self, from: JSONEncoder().encode(station))
    }

    private func stockOrder(_ id: String, chapter: Int, garden: Bool = true) throws
        -> (station: StationProgress, stock: Cell, order: SupplyOrder, board: Board) {
        let stock = try #require(Cell(ingredientID: id))
        var board = Board()
        board[position] = stock
        let issued = try makeStation(board: board, chapter: chapter, garden: garden)
        let order = try #require(issued.orders.first { $0.requiredCells == [stock] })
        return (issued, stock, order, board)
    }

    private func stuckBoard(with stock: Cell) throws -> Board {
        var board = Board()
        for spot in BoardLayout.allPositions { board[spot] = .scrap }
        board[position] = stock
        try #require(board.isStuck)
        return board
    }

    // MARK: 발급

    @Test(arguments: ["dough", "noodle"], Array(1...12))
    func ordinaryOrderConsumesOnlyTheExactMillStock(line: String, level: Int) throws {
        let id = "\(line)-\(level)"
        let (initial, stock, order, board) = try stockOrder(id, chapter: 3)
        #expect(initial.orders.filter { $0.requiredCells.contains(stock) }.count == 1)
        #expect(order.items.isEmpty)
        let value = try RecipePlanner.catalogUnitValue(of: id)
        #expect(order.value == value)
        #expect(!order.isReady(on: Board()))
        #expect(initial.orders.allSatisfy { (1...2).contains($0.requiredCells.count) })

        var station = try reloaded(initial)
        var delivered = board
        #expect(station == initial)
        let delivery = try #require(station.fulfill(id: order.id, board: &delivered, chapter: 3, now: now))
        #expect(delivery.positions == [position])
        #expect(delivered[position] == .empty)
        #expect(delivery.reward == initial.reward(for: order, at: now))
        #expect(delivery.reward.credits == order.value * 3)
        #expect(delivery.reward.experience == order.value)
        #expect(station.fulfill(id: order.id, board: &delivered, chapter: 3, now: now) == nil)
    }

    @Test(arguments: ["dough-1", "noodle-12"], [3, 4, 5, 6])
    func millGuestKeepsTheExistingEvenOddRuleAfterChapterThree(id: String, chapter: Int) throws {
        let (_, _, order, _) = try stockOrder(id, chapter: chapter)
        #expect(order.guest == (order.id.isMultiple(of: 2) ? .murimuri : .kkumul))
        #expect(order.guestID == order.guest.rawValue)
        // 대체 체인은 호환용 `item`과 손님 배정에만 쓰고, 실제 요구는 반죽·생면 칸이다.
        #expect(order.item.chain == .sporeFarm)
        #expect(order.items.isEmpty)
        let stock = try #require(Cell(ingredientID: id))
        #expect(order.requiredCells == [stock])
    }

    @Test(arguments: ["dough-5", "noodle-5"], [3, 5])
    func millStockNeverGetsThePreferenceBonusAndKeepsTheResidentBonus(id: String, chapter: Int) throws {
        let (_, _, order, _) = try stockOrder(id, chapter: chapter)
        #expect(!order.hasPreferenceBonus)
        let plain = order.value * 3
        #expect(order.reward(at: now).credits == plain)
        #expect(order.reward(at: now, resident: true).credits == plain * (100 + Affinity.residentBonusPercent) / 100)
        #expect(order.reward(at: now).experience == order.value)
    }

    @Test func existingStockLinesKeepTheirGuestsAndPreference() throws {
        let cream = try stockOrder("icecream-5", chapter: 3)
        #expect(cream.order.item.chain == .cometTank)
        #expect([.pengla, .fros].contains(cream.order.guest))
        let dumpling = try stockOrder("dumpling-5", chapter: 3)
        #expect(dumpling.order.item.chain == .sporeFarm)
        #expect(dumpling.order.guest == (dumpling.order.id.isMultiple(of: 2) ? .murimuri : .kkumul))
        // 대조군: 같은 손님이라도 만두는 기존처럼 선호 보너스를 받고 제분소 재고는 받지 않는다.
        #expect(dumpling.order.hasPreferenceBonus)
        #expect(dumpling.order.reward(at: now).credits > dumpling.order.value * 3)
    }

    @Test(arguments: ["dough-4", "noodle-4"])
    func millStockIsNotIssuedBeforeTheGardenIsComplete(id: String) throws {
        let stock = try #require(Cell(ingredientID: id))
        var board = Board()
        board[position] = stock
        let closed = try makeStation(board: board, chapter: 3, garden: false)
        #expect(!closed.orders.contains { $0.requiredCells.contains(stock) })

        let blocked = try stuckBoard(with: stock)
        var replaceable = try makeStation(board: Board(), chapter: 3, garden: false)
        for storageFull in [true, false] {
            let previous = try #require(replaceable.orders.last)
            let replaced = replaceable.replace(id: previous.id, board: blocked, storageFull: storageFull,
                                               chapter: 3, now: previous.freeReplacementAt, maxCost: 0)
            #expect(replaced)
            #expect(!replaceable.orders.contains { $0.requiredCells.contains(stock) })
        }
    }

    // MARK: 막힘 구제

    @Test(arguments: ["dough-1", "dough-6", "dough-12", "noodle-1", "noodle-6", "noodle-12"], [true, false])
    func blockedBoardHasAStandaloneMillDelivery(id: String, storageFull: Bool) throws {
        for chapter in [3, 5] {
            let stock = try #require(Cell(ingredientID: id))
            var board = try stuckBoard(with: stock)
            var current = try makeStation(board: Board(), chapter: chapter)
            let previous = try #require(current.orders.last)
            #expect(!current.orders.contains { $0.isReady(on: board) })
            let when = previous.freeReplacementAt
            let replaced = current.replace(id: previous.id, board: board, storageFull: storageFull,
                                           chapter: chapter, now: when, maxCost: 0)
            try #require(replaced)
            let order = try #require(current.orders.last)
            #expect(order.id != previous.id)
            #expect(order.requiredCells == [stock])
            #expect(order.guest == (order.id.isMultiple(of: 2) ? .murimuri : .kkumul))
            #expect(!order.hasPreferenceBonus)
            #expect(try reloaded(current) == current)
            let delivery = try #require(current.fulfill(id: order.id, board: &board, chapter: chapter, now: when))
            #expect(delivery.positions == [position])
            #expect(board.emptyCount == 1)
        }
    }

    // MARK: 예약·교체 경계

    @Test(arguments: ["dough-3", "noodle-9"])
    func replacementDoesNotReissueTheSameMillStockAndPaidWindowIsUnchanged(id: String) throws {
        let (issued, stock, order, board) = try stockOrder(id, chapter: 3)
        var station = issued
        // 유료 대기 중에는 무료 한도로 교체할 수 없고 주문은 그대로다.
        let waiting = order.freeReplacementAt.addingTimeInterval(-1)
        #expect(order.replacementCost(at: waiting) == SupplyOrder.paidReplacementCost)
        let blocked = station.replace(id: order.id, board: board, storageFull: false,
                                      chapter: 3, now: waiting, maxCost: 0)
        #expect(!blocked)
        #expect(station == issued)

        let replaced = station.replace(id: order.id, board: board, storageFull: false,
                                       chapter: 3, now: order.freeReplacementAt, maxCost: 0)
        try #require(replaced)
        #expect(!station.orders.contains { $0.requiredCells.contains(stock) })
        #expect(station.credits == issued.credits)
        #expect(try reloaded(station) == station)
    }

    @Test func oneStockPieceReservesOneOrderAndTwoPiecesReserveTwo() throws {
        let stock = try #require(Cell(ingredientID: "dough-7"))
        var board = Board()
        board[position] = stock
        #expect(try makeStation(board: board, chapter: 4).orders.filter { $0.requiredCells == [stock] }.count == 1)
        board[BoardPosition(column: 1, row: 0)] = stock
        let two = try makeStation(board: board, chapter: 4)
        #expect(two.orders.filter { $0.requiredCells == [stock] }.count == 2)
        #expect(try reloaded(two) == two)
    }

    @Test func dailyStatusKeepsTheMillRequirementAndUsesExistingDailyRewards() throws {
        let (_, stock, order, _) = try stockOrder("noodle-4", chapter: 3)
        let daily = order.withDailyStatus(true)
        #expect(daily.requiredCells == [stock])
        #expect(daily.guest == order.guest)
        #expect(daily.withDailyStatus(false) == order)
        #expect(daily.reward(at: now).credits == order.reward(at: now).credits * 2)
        #expect(daily.reward(at: now).darkMatter == 1)
    }

    // MARK: 저장 복원

    @Test func savedMillStockOrdersRestoreAndMalformedOnesAreRejected() throws {
        let (_, stock, order, _) = try stockOrder("dough-12", chapter: 4)
        let data = try JSONEncoder().encode(order)
        let restored = try JSONDecoder().decode(SupplyOrder.self, from: data)
        #expect(restored == order)
        #expect(restored.guest == order.guest)
        #expect(restored.hasPreferenceBonus == order.hasPreferenceBonus)
        #expect(restored.requiredCells == [stock])

        // 정원이 없는 저장에서도 이미 발급된 주문은 그대로 복원한다.
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for valid in ["noodle-1", "dough-1"] {
            object["productionItem"] = valid
            let cell = try #require(Cell(ingredientID: valid))
            #expect(try decodeOrder(object).requiredCells == [cell])
        }
        for invalid in ["dough-13", "noodle-0", "fruit-1", "dish-mixer-021"] {
            object["productionItem"] = invalid
            #expect(throws: DecodingError.self) { try decodeOrder(object) }
        }
        object["productionItem"] = "dough-2"
        object["item"] = ["chain": "sporeFarm", "level": 2]
        #expect(throws: DecodingError.self) { try decodeOrder(object) }
    }

    @Test func reloadingMidBatchKeepsMillOrdersAndGuests() throws {
        var board = Board()
        let first = try #require(Cell(ingredientID: "dough-2"))
        let second = try #require(Cell(ingredientID: "noodle-3"))
        board[position] = first
        board[BoardPosition(column: 1, row: 0)] = second
        let issued = try makeStation(board: board, chapter: 3)
        let again = try reloaded(try reloaded(issued))
        #expect(again == issued)
        #expect(again.orders.map(\.guest) == issued.orders.map(\.guest))
        #expect(again.orders.map(\.requiredCells) == issued.orders.map(\.requiredCells))
        #expect(again.orders.contains { $0.requiredCells == [first] })
        #expect(again.orders.contains { $0.requiredCells == [second] })
    }

    // MARK: 7장 방문자

    @Test func chapterSevenVisitorsStayAndMillStockOnlyGoesToOrdinarySlots() throws {
        let stock = try #require(Cell(ingredientID: "dough-6"))
        var board = Board()
        board[position] = stock
        let withStock = try makeStation(board: board, chapter: 7)
        let without = try makeStation(board: Board(), chapter: 7)
        let visitors: Set<GuestSpecies> = [.oldlumen, .nova]
        #expect(withStock.orders.map { visitors.contains($0.guest) } == without.orders.map { visitors.contains($0.guest) })
        let order = try #require(withStock.orders.first { $0.requiredCells == [stock] })
        #expect(order.guest == (order.id.isMultiple(of: 2) ? .murimuri : .kkumul))
        #expect(!order.hasPreferenceBonus)
    }

    /// 막힘 구제는 방문자 순번(올드루멘·노바·없음)이 도는 7장에서도 반죽·생면 손님을 짝수·홀수 순으로 정해야 한다.
    @Test(arguments: ["dough-3", "noodle-9"], [true, false])
    func chapterSevenRescueIgnoresTheVisitorRotation(id: String, storageFull: Bool) throws {
        let stock = try #require(Cell(ingredientID: id))
        var board = try stuckBoard(with: stock)
        // 1장 건물인 관제실(15)·라운지(14)를 7장 저장에 완공한 상태다(정원 35·상단 캠프 33 포함). 라운지는 호감도 확인용이다.
        var current = try makeStation(board: Board(), chapter: 7, extraStages: ["14": 3, "15": 2])
        var slots = Set<Int>()
        var when = now
        for _ in 0..<6 {
            let previous = try #require(current.orders.last)
            when = previous.freeReplacementAt
            let replaced = current.replace(id: previous.id, board: board, storageFull: storageFull,
                                           chapter: 7, now: when, maxCost: 0)
            try #require(replaced)
            let order = try #require(current.orders.last)
            slots.insert((order.id - 1) % 3)
            #expect(order.requiredCells == [stock])
            #expect(order.guest == (order.id.isMultiple(of: 2) ? .murimuri : .kkumul))
            #expect(!order.hasPreferenceBonus)
            let again = try reloaded(current)
            #expect(again == current)
            #expect(again.orders.map(\.guest) == current.orders.map(\.guest))
        }
        // 방문자 순번 세 자리가 모두 지나갔는지 확인한다.
        #expect(slots == [0, 1, 2])

        // 교체 뒤 납품: 호감도는 짝수·홀수 손님만 오르고 방문자는 오르지 않는다.
        let order = try #require(current.orders.last)
        let species = order.guest
        let before = current.affinity.points(species)
        let result = current.fulfill(id: order.id, board: &board, chapter: 7, now: when)
        let delivery = try #require(result)
        #expect(delivery.affinity?.species == species)
        #expect(current.affinity.points(species) == before + 1)
        #expect(current.affinity.points(.oldlumen) == 0)
        #expect(current.affinity.points(.nova) == 0)
    }

    private func decodeOrder(_ object: [String: Any]) throws -> SupplyOrder {
        try JSONDecoder().decode(SupplyOrder.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
