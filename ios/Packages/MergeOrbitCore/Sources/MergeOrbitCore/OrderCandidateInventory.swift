/// A disposable view of the supplies available when issuing an order.
struct OrderCandidateInventory {
    struct Cost: Equatable {
        var production = 0
        var merges = 0
        var consecutiveMerges = 0

        func hasBetterYield(value: Int, than other: Cost, value otherValue: Int) -> Bool {
            // Include the delivery itself so ready orders have a finite yield.
            let actions = 1 + production + merges
            let otherActions = 1 + other.production + other.merges
            return (actions * otherValue, -value) < (otherActions * value, -otherValue)
        }
    }

    private var counts: [Item: Int] = [:]

    init(board: Board, committed: [Item]) {
        for position in BoardLayout.allPositions {
            if case .item(let item) = board[position] {
                counts[item, default: 0] += 1
            }
        }
        for item in removeExact(committed) {
            _ = make(item)
        }
    }

    func cost(of requirements: [Item]) -> Cost {
        var inventory = self
        var result = Cost()
        for item in inventory.removeExact(requirements) {
            let step = inventory.make(item)
            result.production += step.production
            result.merges += step.merges
            result.consecutiveMerges = max(result.consecutiveMerges, step.consecutiveMerges)
        }
        return result
    }

    /// Save exact matches first, so a higher target cannot consume a lower requirement.
    private mutating func removeExact(_ requirements: [Item]) -> [Item] {
        requirements.filter { !take($0) }.sorted { $0.level > $1.level }
    }

    private mutating func take(_ item: Item) -> Bool {
        guard let count = counts[item], count > 0 else { return false }
        counts[item] = count - 1
        return true
    }

    private mutating func make(_ item: Item) -> Cost {
        if take(item) { return Cost() }
        if item.level == 1 { return Cost(production: 1) }
        let material = Item(chain: item.chain, level: item.level - 1)
        let left = make(material)
        let right = make(material)
        return Cost(production: left.production + right.production,
                    merges: left.merges + right.merges + 1,
                    consecutiveMerges: max(left.consecutiveMerges, right.consecutiveMerges) + 1)
    }
}
