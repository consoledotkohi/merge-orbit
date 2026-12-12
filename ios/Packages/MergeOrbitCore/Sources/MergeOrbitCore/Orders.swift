import Foundation

/// 오빗 7호에서는 주문 하나에 아이템 한 개를 받는다.
public struct SupplyOrder: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let item: Item
    public let isDaily: Bool
    public let freeReplacementAt: Date

    public var guestID: String { item.chain == .miner ? "tinkerbot" : "porong" }
    public var guestName: String { item.chain == .miner ? "틴커봇" : "뽀롱이" }
    private var value: Int { 1 << (item.level - 1) }
    private var multiplier: Int { isDaily ? 2 : 1 }
    public var experience: Int { value * multiplier }
    public var credits: Int { value * 3 * multiplier }
    public var cores: Int { max(1, value / 5) * multiplier }
    public var darkMatter: Int { isDaily ? 1 : 0 }
    public func replacementCost(at now: Date) -> Int { now >= freeReplacementAt ? 0 : 50 }
}

public struct Delivery: Equatable, Sendable {
    public let position: BoardPosition
    public let order: SupplyOrder
    public let newLevel: Int?
    public var leveledUp: Bool { newLevel != nil }
    public var credits: Int { order.credits + (newLevel ?? 0) * 50 }
    public var darkMatter: Int { order.darkMatter + (leveledUp ? 5 : 0) }
}

/// 주문 ID와 보상도 보드와 같은 세이브에 기록한다.
public struct StationProgress: Codable, Equatable, Sendable {
    private var construction: Construction?
    var projects: Construction { construction ?? Construction() }
    public var dailyLimit: Int {
        guard projects.completed(Building.controlRoom) else { return 0 }
        return projects.completed(Building.lightningRail) ? 4 : 3
    }
    public static let freeWait: TimeInterval = 60

    public private(set) var orders: [SupplyOrder] = []
    public private(set) var credits = 0
    public private(set) var cores = 0
    public private(set) var darkMatter = 0
    public private(set) var experience = 0
    public private(set) var dailyCompleted = 0
    public private(set) var nextReset: Date
    public private(set) var deliveries = 0
    private var nextID = 0

    private var attainedLevel: Int?
    public var level: Int { attainedLevel ?? 1 }
    public var experiencePerLevel: Int { Int((50 * pow(Double(level), 1.3)).rounded(.up)) }

    init(board: Board, now: Date) {
        nextReset = Self.nextMidnight(after: now)
        for slot in 0..<3 {
            issue(slot: slot, board: board, now: now)
        }
    }

    private static func nextMidnight(after date: Date) -> Date {
        Calendar.current.dateInterval(of: .day, for: date)!.end
    }

    /// 첫 칸은 항상 2단계다. 새 주문은 다른 칸과 겹치지 않게 하고 이미 만든 물건을 우선한다.
    private mutating func issue(slot: Int, board: Board, now: Date) {
        let levels = slot == 0 ? 2...2 : 3...4
        let available = levels.flatMap { level in
            [ItemChain.miner, .hydrofarm].map { Item(chain: $0, level: level) }
        }.filter { candidate in !orders.contains { $0.item == candidate } }
        let ready = available.filter { board.count(of: $0) > 0 }
        let options = ready.isEmpty ? available : ready
        // 새 보드에서는 철광석, 금속판, 우주 상추 순으로 시작한다.
        let item = options[nextID < 3 ? 0 : nextID % options.count]
        nextID += 1
        let order = SupplyOrder(id: nextID, item: item,
                                isDaily: slot == 2 && dailyCompleted < dailyLimit,
                                freeReplacementAt: now.addingTimeInterval(Self.freeWait))
        if orders.indices.contains(slot) {
            orders[slot] = order
        } else {
            orders.append(order)
        }
    }

    mutating func resetDay(board: Board, now: Date) {
        let newDay = now >= nextReset
        if newDay {
            nextReset = Self.nextMidnight(after: now)
            dailyCompleted = 0
        }
        let daily = dailyCompleted < dailyLimit
        if orders[2].isDaily != daily || (newDay && daily) {
            issue(slot: 2, board: board, now: now)
        }
    }

    mutating func build(_ building: Building) -> Bool {
        guard building.isUnlocked, let cost = building.cost, cores >= cost else { return false }
        cores -= cost
        var progress = projects
        progress.advance(building)
        construction = progress
        return true
    }

    func canPay(_ price: StoragePrice) -> Bool {
        (price.currency == .credits ? credits : darkMatter) >= price.amount
    }

    mutating func pay(_ price: StoragePrice) -> Bool {
        guard canPay(price) else { return false }
        switch price.currency {
        case .credits: credits -= price.amount
        case .darkMatter: darkMatter -= price.amount
        }
        return true
    }

    private mutating func spendCredits(_ amount: Int) -> Bool {
        guard amount >= 0, credits >= amount else { return false }
        credits -= amount
        return true
    }

    mutating func replace(id: Int, board: Board, now: Date, maxCost: Int) -> Bool {
        guard let slot = orders.firstIndex(where: { $0.id == id }) else { return false }
        let price = orders[slot].replacementCost(at: now)
        guard price <= maxCost, spendCredits(price) else { return false }
        issue(slot: slot, board: board, now: now)
        return true
    }

    mutating func fulfill(id: Int, board: inout Board, now: Date) -> Delivery? {
        guard let slot = orders.firstIndex(where: { $0.id == id }) else { return nil }
        let order = orders[slot]
        guard let position = BoardLayout.allPositions.first(where: { board[$0] == .item(order.item) })
        else { return nil }

        board[position] = .empty
        if order.isDaily { dailyCompleted += 1 }
        deliveries += 1
        experience += order.experience
        let leveledUp = experience >= experiencePerLevel
        if leveledUp {
            experience -= experiencePerLevel
            attainedLevel = level + 1
        }
        let delivery = Delivery(position: position, order: order, newLevel: leveledUp ? level : nil)
        credits += delivery.credits
        cores += order.cores
        darkMatter += delivery.darkMatter
        issue(slot: slot, board: board, now: now)
        return delivery
    }
}
