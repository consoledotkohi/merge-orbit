/// Supplies that can reach the board after an order is issued.
struct KitchenOrderContext {
    let energy: Int
    let storage: [Item]
    let pendingOutputs: [String]
}

struct KitchenOrderCandidates {
    private let stock: [String: Int]
    private let reserved: [String: Int]
    private let bases: [String: Int]
    private let routes: [[String: [String]]]
    private let placedMachines: Set<ProcessingMachine>
    private let energyLimit: Int

    static let outputIDs = KitchenCatalog.recipes.map(\.outputID).filter {
        KitchenInputs.supportedOutputIDs.contains($0)
            && $0 != RecipePlanner.mixerSoupID
            && $0 != "dish-mixer-021" && $0 != "dish-mixer-022"
    }

    init(board: Board, orders: [SupplyOrder], projects: Construction, chapter: Int, context: KitchenOrderContext) {
        let cells = BoardLayout.allPositions.map { board[$0] }
        let placedMachines = Set(cells.compactMap { cell -> ProcessingMachine? in
            guard case .processingMachine(let machine) = cell else { return nil }
            return machine
        })
        self.placedMachines = placedMachines
        let supplies = cells + context.storage.map(Cell.item)
        var stock: [String: Int] = [:]
        for id in supplies.compactMap(Self.id) + context.pendingOutputs {
            stock[id, default: 0] += 1
        }
        self.stock = stock

        var bases: [String: Int] = [:]
        func install(_ lines: [ProductionLine], cost: Int = 1) {
            for line in lines { bases["\(line.rawValue)-1"] = cost }
        }
        for chain in board.generatorChains where chain.unlockChapter <= chapter {
            switch chain {
            case .miner: bases["miner-1"] = 1
            case .hydrofarm: install([.vegetable, .fruit], cost: 2)
            case .cometTank: install([.drink, .iceCream], cost: 2)
            case .sporeFarm: install([.mushroom, .dumpling], cost: 2)
            case .cargoDock: install([.cargoDock])
            case .plasma: install([.plasma])
            case .relic: install([.relic])
            case .starlight: break
            }
        }
        if cells.contains(.ranch) { install([.poultry, .meat], cost: 2) }
        if cells.contains(.mill), projects.completed(MillProduction.unlockBuildingID) {
            install([.dough, .noodle], cost: 2)
        }
        self.bases = bases

        let direct = Self.mergeAndConversionRoutes.merging(Self.machineRoutes.filter { output, _ in
            if let legacy = ProcessedItem(rawValue: output) {
                return placedMachines.contains(legacy.machine) && legacy.requiredBuildingIDs.allSatisfy { projects.completed($0) }
            }
            guard output != RecipePlanner.mixerSoupID,
                  let machine = ProcessingMachine.kitchenMachine(for: output) else { return false }
            return placedMachines.contains(machine) && projects.completed(machine.unlockBuildingID)
        }) { merge, _ in merge }
        var routes = [direct]
        if placedMachines.contains(.mixer),
           let soupRecipe = Self.machineRoutes[RecipePlanner.mixerSoupID] {
            var mixer = direct
            mixer[RecipePlanner.mixerSoupID] = soupRecipe
            routes.append(mixer)
        }
        self.routes = routes
        // Leave a modest production budget for a recipe even on a low-energy board.
        // Later chapters allow more work, and stocked ingredients let expensive dishes qualify.
        energyLimit = min(max(8, context.energy), min(64, 16 + 8 * chapter))

        let commitments = orders.flatMap(\.requiredCells).compactMap(Self.id)
        var reserved: [String: Int] = [:]
        for id in commitments { reserved[id, default: 0] += 1 }
        // Reserve exact requirements before allocating lower-stage ingredients for shortages.
        for id in reserved.keys.sorted() {
            guard let shortage = reserved[id].map({ $0 - (stock[id] ?? 0) }), shortage > 0,
                  let plan = try? RecipePlanner.plan(
                    requests: [.init(item: id, count: shortage)], baseValues: bases, recipes: direct,
                    stock: stock, reserved: reserved, referenceBaseValues: Self.stockValues) else { continue }
            for (part, count) in plan.stockUsed { reserved[part, default: 0] += count }
        }
        self.reserved = reserved
    }

    func canIssue(_ output: String, companion: Item) -> Bool {
        guard let machine = ProcessingMachine.kitchenMachine(for: output),
              placedMachines.contains(machine),
              let companionID = Self.id(.item(companion)), reserved[output] == nil else { return false }
        let requests = [companionID, output].map { RecipePlanner.Request(item: $0) }
        return routes.contains { recipes in
            guard let plan = try? RecipePlanner.plan(
                requests: requests, baseValues: bases, recipes: recipes, stock: stock,
                reserved: reserved, referenceBaseValues: Self.stockValues),
                  let energy = try? plan.totalEnergyAtX1(), energy <= energyLimit else { return false }
            let processingSteps = plan.crafted.reduce(0) { steps, entry in
                steps + (recipes[entry.key] == Self.machineRoutes[entry.key] ? entry.value : 0)
            }
            return processingSteps <= 4
        }
    }

    private static func id(_ cell: Cell) -> String? {
        switch cell {
        case .item(let item): ProductionCatalog.id(forLegacy: item) ?? item.assetName
        case .processed(let item): item.rawValue
        case .converted(let item): item.rawValue
        case .kitchen(let item): item.id
        default: nil
        }
    }

    private static let machineRoutes: [String: [String]] = Dictionary(uniqueKeysWithValues:
        KitchenCatalog.recipes.compactMap { recipe in
            let output = recipe.outputID
            if let legacy = ProcessedItem(rawValue: output) {
                let parts = legacy.ingredients.map(Cell.item).compactMap(id)
                return parts.count == legacy.ingredients.count ? (output, parts) : nil
            }
            guard let inputs = KitchenInputs.requiredCells(for: output) else { return nil }
            let parts = inputs.compactMap(id)
            return parts.count == inputs.count ? (output, parts) : nil
        }
    )

    private static let mergeAndConversionRoutes: [String: [String]] = {
        var routes: [String: [String]] = [:]
        for entry in ProductionCatalog.entries {
            guard let input = Cell(ingredientID: entry.id),
                  let result = MergeGame.merge(input, input), let output = id(result) else { continue }
            routes[output] = [entry.id, entry.id]
        }
        for level in 2...ItemChain.miner.maximumLevel {
            routes["miner-\(level)"] = ["miner-\(level - 1)", "miner-\(level - 1)"]
        }
        for source in DoubleTouchIngredient.allCases {
            guard let key = source.assetNames.last, let cell = Cell(ingredientID: key),
                  cell.doubleTouchResult == source.result else { continue }
            routes[source.result.rawValue] = [key]
        }
        for ingredient in ConvertedIngredient.allCases {
            if let merged = ingredient.merged { routes[merged.rawValue] = [ingredient.rawValue, ingredient.rawValue] }
        }
        return routes
    }()

    private static let stockValues: [String: Int] = {
        var values = RecipePlanner.catalogBaseValues
        for id in RecipePlanner.catalogRecipes.keys {
            values[id] = try? RecipePlanner.catalogUnitValue(of: id)
        }
        for level in 1...ItemChain.miner.maximumLevel { values["miner-\(level)"] = 1 << (level - 1) }
        values[Item.lighthouseEmber.assetName] = 1 << (Item.lighthouseEmber.level - 1)
        return values
    }()
}
