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
    /// 보드 위 `.kitchen` 생산품(수경 과일 1~4 등) 재고. 키는 `ProductionEntry.id`.
    private var kitchenCounts: [String: Int] = [:]

    init(board: Board, committed: [Item]) {
        for position in BoardLayout.allPositions {
            if case .item(let item) = board[position] {
                counts[item, default: 0] += 1
            } else if case .kitchen(let kitchen) = board[position], kitchen.production != nil {
                kitchenCounts[kitchen.id, default: 0] += 1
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
        // 실제 합치기가 `.kitchen` 재료(과일 4 → 달빛 베리 등)를 쓰면 그 재료 재고로 계산한다.
        if let material = kitchenMaterial(of: item) { return makePair(of: material) }
        let material = Item(chain: item.chain, level: item.level - 1)
        let left = make(material)
        let right = make(material)
        return Cost(production: left.production + right.production,
                    merges: left.merges + right.merges + 1,
                    consecutiveMerges: max(left.consecutiveMerges, right.consecutiveMerges) + 1)
    }

    /// 합치면 이 아이템이 되는 `.kitchen` 재료 품목. 기존 같은 체인 합치기가 맞는 경우(수경 1~4, 6~8, 타 계열)는 nil.
    /// 수경 5(달빛 베리)는 과일 4 둘의 합치기 결과라 수경 4가 아니라 과일 4가 재료다.
    private func kitchenMaterial(of item: Item) -> ProductionEntry? {
        guard item.chain == .hydrofarm,
              let id = ProductionCatalog.id(forLegacy: item),
              let entry = ProductionCatalog.entry(id: id), entry.level > 1,
              HydroFarmStages.lines.contains(entry.line),
              let previous = ProductionCatalog.entry(id: "\(entry.line.rawValue)-\(entry.level - 1)"),
              case .kitchen(_)? = Cell(ingredientID: previous.id),
              HydroFarmStages.mergedCell(of: previous, availableArtKeys: HydroFarmStages.bundledArtKeys)
                == Cell.item(item) else { return nil }
        return previous
    }

    /// 같은 재료 품목 둘을 만들어 합치는 비용. 재고를 하나씩 예약하며 내려가므로 같은 칸을 두 번 쓰지 않는다.
    private mutating func makePair(of entry: ProductionEntry) -> Cost {
        let left = makeProduction(entry)
        let right = makeProduction(entry)
        return Cost(production: left.production + right.production,
                    merges: left.merges + right.merges + 1,
                    consecutiveMerges: max(left.consecutiveMerges, right.consecutiveMerges) + 1)
    }

    private mutating func makeProduction(_ entry: ProductionEntry) -> Cost {
        if case .item(let legacy)? = Cell(ingredientID: entry.id) { return make(legacy) }
        if let count = kitchenCounts[entry.id], count > 0 {
            kitchenCounts[entry.id] = count - 1
            return Cost()
        }
        if entry.level == 1 { return Cost(production: 1) }
        guard let material = ProductionCatalog.entry(id: "\(entry.line.rawValue)-\(entry.level - 1)") else {
            return Cost(production: 1)
        }
        return makePair(of: material)
    }
}
