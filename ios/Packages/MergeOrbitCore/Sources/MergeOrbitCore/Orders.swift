import Foundation

/// 오빗 7호에서는 주문 하나에 아이템 한 개를 받는다.
public struct SupplyOrder: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let item: Item
    public let isDaily: Bool
    public let freeReplacementAt: Date

    private var guest: (id: String, name: String) {
        switch item.chain {
        case .miner: ("tinkerbot", "틴커봇")
        case .hydrofarm: ("porong", "뽀롱이")
        case .cometTank: id.isMultiple(of: 2) ? ("pengla", "펭글라") : ("fros", "프로스")
        case .sporeFarm: id.isMultiple(of: 2) ? ("murimuri", "무리무리") : ("kkumul", "꾸물 상단")
        case .cargoDock: id.isMultiple(of: 2) ? ("octo", "옥토 선장") : ("lumiwhale", "루미웨일")
        case .plasma: id.isMultiple(of: 2) ? ("electric", "스파키") : ("lizard", "렙토")
        case .relic: id.isMultiple(of: 2) ? ("echo", "에코링") : ("owl", "부엉 교수")
        }
    }
    public var guestID: String { guest.id }
    public var guestName: String { guest.name }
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

    init(board: Board, chapter: Int, now: Date) {
        nextReset = Self.nextMidnight(after: now)
        for slot in 0..<3 {
            issue(slot: slot, board: board, chapter: chapter, now: now)
        }
    }

    private static func nextMidnight(after date: Date) -> Date {
        Calendar.current.dateInterval(of: .day, for: date)!.end
    }

    private func orderLevels(chapter: Int) -> ClosedRange<Int> {
        switch chapter {
        case 1: 2...4
        case 2, 3: 3...5
        case 4: 4...6
        case 5: 4...7
        case 6: 5...7
        default: 6...8
        }
    }

    /// 첫 칸은 현재 챕터의 가장 쉬운 단계다. 새 주문은 이미 만든 물건을 우선한다.
    private mutating func issue(slot: Int, board: Board, chapter: Int, now: Date) {
        let orderLevels = orderLevels(chapter: chapter)
        let lowest = orderLevels.lowerBound
        let levels = slot == 0 ? lowest...lowest : (lowest + 1)...orderLevels.upperBound
        let active = board.generatorChains
        let chains = ItemChain.allCases.filter { active.contains($0) || $0.unlockChapter == 1 }
        let candidates = levels.flatMap { level in chains.map { Item(chain: $0, level: level) } }
        let available = candidates.filter { candidate in !orders.contains { $0.item == candidate } }
        let ready = available.filter { board.count(of: $0) > 0 }
        // 챕터 전환 직후에는 이전 주문이 새 챕터의 최저 단계를 모두 차지할 수 있다.
        let options: [Item]
        if !ready.isEmpty {
            options = ready
        } else if !available.isEmpty {
            options = available
        } else {
            options = candidates
        }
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

    mutating func refreshOrders(board: Board, chapter: Int, now: Date) {
        let newDay = now >= nextReset
        if newDay {
            nextReset = Self.nextMidnight(after: now)
            dailyCompleted = 0
        }
        let count = projects.completed(Building.plaza) ? 5 : projects.completed(Building.garden) ? 4 : 3
        while orders.count < count {
            issue(slot: orders.count, board: board, chapter: chapter, now: now)
        }
        let daily = dailyCompleted < dailyLimit
        if orders[2].isDaily != daily || (newDay && daily) {
            issue(slot: 2, board: board, chapter: chapter, now: now)
        }
    }

    mutating func completeChapter() {
        darkMatter += 30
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

    mutating func replace(id: Int, board: Board, chapter: Int, now: Date, maxCost: Int) -> Bool {
        guard let slot = orders.firstIndex(where: { $0.id == id }) else { return false }
        let price = orders[slot].replacementCost(at: now)
        guard price <= maxCost, spendCredits(price) else { return false }
        issue(slot: slot, board: board, chapter: chapter, now: now)
        return true
    }

    mutating func fulfill(id: Int, board: inout Board, chapter: Int, now: Date) -> Delivery? {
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
        issue(slot: slot, board: board, chapter: chapter, now: now)
        return delivery
    }
}
