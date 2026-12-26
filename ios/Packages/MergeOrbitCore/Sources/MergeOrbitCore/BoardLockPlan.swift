extension KitchenBoardItem {
    var isLockMaterial: Bool {
        guard let line = production?.line else { return false }
        return [.poultry, .meat, .dough, .noodle].contains(line)
    }
}

struct LockHistory: Codable, Sendable {
    enum Facility: String, Codable, CaseIterable, Sendable {
        case ranch = "star-ranch", mill = "stardust-mill"
        init?(_ cell: Cell) {
            guard case .lockedKitchen(let item) = cell, item.isLockMaterial else { return nil }
            self = item.production?.line == .meat || item.production?.line == .poultry ? .ranch : .mill
        }
    }
    var seen: Set<String> = []
    var seenKeys: Set<String> = []
    var epoch = 0
    var firstReady: [String: Int] = [:]

    mutating func record(_ cell: Cell) {
        if let facility = Facility(cell), case .lockedKitchen(let item) = cell {
            seen.insert(facility.rawValue)
            seenKeys.insert(item.id)
        } else if case .locked(let item) = cell {
            seen.insert(item.chain.rawValue)
            seenKeys.insert(item.chain.rawValue + "-" + String(item.level))
        }
    }
}

extension MergeGame {
    // Moonlight locks R2, zero-based row-major indices. The original 16 visible locks stay in Board.
    private static let lockPlan: [Int: [Cell]] = {
        var plan: [Int: [Cell]] = [:]
        func set(_ indices: [Int], _ chain: ItemChain, _ level: Int) {
            for index in indices { plan[index, default: []].append(.locked(Item(chain: chain, level: level))) }
        }
        set([0, 4], .plasma, 6)
        set([1, 13], .plasma, 5)
        set([9, 12, 14], .plasma, 4)
        set([2, 6], .relic, 6)
        set([5, 7], .relic, 5)
        set([3], .cargoDock, 5)
        set([8, 11], .cargoDock, 4)
        set([21, 27], .cargoDock, 3)
        set([10], .sporeFarm, 4)
        set([15, 19], .sporeFarm, 3)
        set([26, 56], .sporeFarm, 2)
        set([20], .cometTank, 4)
        set([25, 62], .cometTank, 2)
        set([17], .miner, 3)
        set([28], .miner, 2)
        set([23, 34], .hydrofarm, 2)
        for (index, id) in [16: "dough-4", 18: "noodle-3", 22: "meat-2", 24: "poultry-3"] {
            if let item = KitchenBoardItem(id: id) { plan[index] = [.lockedKitchen(item)] }
        }
        // Secondary options from the same R2 table use the same live eligibility checks.
        set([0, 6], .miner, 6)
        set([3], .miner, 5)
        set([4], .hydrofarm, 4)
        set([5], .miner, 4)
        set([13], .hydrofarm, 3)
        return plan
    }()

    private static let kitchenLocks = ["meat-2", "poultry-3", "dough-4", "noodle-3"]
        .compactMap { KitchenBoardItem(id: $0).map(Cell.lockedKitchen) }

    private func canUse(_ facility: LockHistory.Facility) -> Bool {
        switch facility {
        case .ranch: chapter >= 2 && station.projects.completed(Building.icePier) && ranchPosition != nil
        case .mill: chapter >= 3 && isMillUnlocked && millPosition != nil
        }
    }

    mutating func refreshLockHistory(revealing: Bool = false, usable: (Cell) -> Bool = { _ in true }) {
        var history = lockHistory ?? LockHistory()
        if lockHistory == nil {
            for position in BoardLayout.allPositions { history.record(board[position]) }
            if let lastRevealedMaterial { history.record(lastRevealedMaterial) }
        }
        let newlyReady = LockHistory.Facility.allCases.filter { facility in
            history.firstReady[facility.rawValue] == nil && canUse(facility)
                && Self.kitchenLocks.contains { LockHistory.Facility($0) == facility && usable($0) }
        }
        if revealing || !newlyReady.isEmpty {
            if history.epoch < Int.max { history.epoch += 1 }
            for facility in newlyReady { history.firstReady[facility.rawValue] = history.epoch }
        }
        lockHistory = history
    }

    func newLock(at position: BoardPosition, avoiding previous: Cell?, usable: (Cell) -> Bool = { _ in true }) -> Cell? {
        guard BoardLayout.contains(position) else { return nil }
        let installed = board.generatorChains
        let index = position.row * BoardLayout.columns + position.column
        var candidates = Self.lockPlan[index] ?? [Board.lockedMaterial(at: position)]
        guard let preferred = candidates.first else { return nil }
        let level: Int
        switch preferred {
        case .lockedKitchen(let item): level = item.production?.level ?? 1
        case .locked(let item): level = item.level
        default: return nil
        }
        let priority: [ItemChain] = [.relic, .plasma, .cargoDock, .sporeFarm, .cometTank, .miner, .hydrofarm]
        for stage in stride(from: level, through: 1, by: -1) {
            for chain in priority where chain != .hydrofarm || stage <= 4 {
                candidates.append(.locked(Item(chain: chain, level: stage)))
            }
        }
        candidates += Self.kitchenLocks
        let available = priority.filter { chain in
            guard installed.contains(chain), chapter >= chain.unlockChapter else { return false }
            if chain == .miner || chain == .hydrofarm { return true }
            guard let gate = Building.generatorUnlocks.first(where: { $0.value == chain })?.key else { return false }
            return station.projects.completed(gate)
        }
        var pool = candidates.filter { lock in
            guard usable(lock), let source = lock.lockRequirement, Self.merge(source, lock) != nil else { return false }
            if case .locked(let item) = lock { return available.contains(item.chain) }
            return LockHistory.Facility(lock).map(canUse) == true
        }
        let due = LockHistory.Facility.allCases.filter { facility in
            lockHistory?.seen.contains(facility.rawValue) == false
                && pool.contains { LockHistory.Facility($0) == facility }
        }.min {
            (lockHistory?.firstReady[$0.rawValue] ?? .max) < (lockHistory?.firstReady[$1.rawValue] ?? .max)
        }
        if let due {
            pool = pool.filter { LockHistory.Facility($0) == due }
        } else if let history = lockHistory, !pool.contains(preferred) {
            let unseen = pool.filter {
                if case .lockedKitchen(let item) = $0 { return !history.seenKeys.contains(item.id) }
                return false
            }
            pool = unseen + pool
        }
        let other = pool.filter { $0 != previous }
        let neighbors = Board.neighbors(of: position).map { board[$0] }
        return other.first { !neighbors.contains($0) } ?? other.first ?? pool.first
    }
}
