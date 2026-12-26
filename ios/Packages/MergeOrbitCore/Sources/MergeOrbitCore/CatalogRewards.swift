public enum CatalogRewardStatus: Equatable, Sendable {
    case locked
    case pending
    case claimed
}

public enum CatalogRewardClaimResult: Equatable, Sendable {
    case claimed(Int)
    case nothingToClaim
    case wouldExceedCapacity
}

struct CatalogRewardClaims: Codable, Sendable {
    var items: Set<Item> = []
    var sections: Set<ItemChain> = []
    var completion = false
}

public struct CatalogRewards: Sendable {
    public static let sectionEnergy = 8
    public static let completionEnergy = 100

    private static let itemsBySection = Dictionary(uniqueKeysWithValues: ItemChain.catalogChains.map { chain in
        (chain, Set((1...chain.maximumLevel).map { Item(chain: chain, level: $0) }))
    })

    private let claims: CatalogRewardClaims
    private let pending: CatalogRewardClaims
    public let pendingTotal: Int
    public let remainingCapacity: Int

    public var canClaimAll: Bool { pendingTotal > 0 && pendingTotal <= remainingCapacity }

    public static func itemEnergy(_ item: Item) -> Int {
        item.chain == .starlight || item.level > 4 ? 2 : 1
    }

    init(discovered: Set<Item>, claims: CatalogRewardClaims, remainingCapacity: Int) {
        self.claims = claims
        self.remainingCapacity = remainingCapacity

        var pending = CatalogRewardClaims()
        var completeSections = 0
        for (chain, items) in Self.itemsBySection {
            pending.items.formUnion(items.intersection(discovered).subtracting(claims.items))
            if items.isSubset(of: discovered) {
                if chain != .starlight { completeSections += 1 }
                if !claims.sections.contains(chain) {
                    pending.sections.insert(chain)
                }
            }
        }
        pending.completion = completeSections == ItemChain.allCases.count && !claims.completion
        self.pending = pending
        pendingTotal = pending.items.map(Self.itemEnergy).reduce(0, +)
            + pending.sections.count * Self.sectionEnergy
            + (pending.completion ? Self.completionEnergy : 0)
    }

    public func itemStatus(_ item: Item) -> CatalogRewardStatus {
        if claims.items.contains(item) { return .claimed }
        return pending.items.contains(item) ? .pending : .locked
    }

    public func sectionStatus(_ chain: ItemChain) -> CatalogRewardStatus {
        if claims.sections.contains(chain) { return .claimed }
        return pending.sections.contains(chain) ? .pending : .locked
    }

    public var completionStatus: CatalogRewardStatus {
        if claims.completion { return .claimed }
        return pending.completion ? .pending : .locked
    }

    public func hasPendingRewards(in chain: ItemChain) -> Bool {
        pending.sections.contains(chain) || pending.items.contains { $0.chain == chain }
    }

    var claimsAfterCollecting: CatalogRewardClaims {
        CatalogRewardClaims(
            items: claims.items.union(pending.items),
            sections: claims.sections.union(pending.sections),
            completion: claims.completion || pending.completion
        )
    }
}

// MARK: - Individual collection rewards

public struct CatalogDiscovery: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let artKey: String
    public let legacy: Item?
    fileprivate let series: String?

    /// Legacy board representations use their canonical production IDs when one exists.
    static func id(for item: Item) -> String {
        ProductionCatalog.id(forLegacy: item) ?? item.assetName
    }

    private static let seriesEntries: [Self] = legacyEntries(for: .miner) + ProductionCatalog.entries.map {
        Self(id: $0.id, name: $0.name, artKey: $0.artKey, legacy: $0.legacyItem, series: $0.line.rawValue)
    } + legacyEntries(for: .starlight)

    private static let craftedEntries: [Self] = ProcessedItem.allCases.map {
        Self(id: $0.rawValue, name: $0.displayName, artKey: $0.rawValue, legacy: nil, series: nil)
    } + ConvertedIngredient.allCases.map {
        Self(id: $0.rawValue, name: $0.displayName, artKey: $0.rawValue, legacy: nil, series: nil)
    } + KitchenBoardItem.resultItems.compactMap { item in
        guard KitchenInputs.requiredCells(for: item.id) != nil,
              ProcessingMachine.kitchenMachine(for: item.id) != nil else { return nil }
        return Self(id: item.id, name: item.displayName, artKey: item.artKey, legacy: nil, series: nil)
    }

    public static let entries = seriesEntries + craftedEntries

    private static func legacyEntries(for chain: ItemChain) -> [Self] {
        (1...chain.maximumLevel).map { level in
            let item = Item(chain: chain, level: level)
            return Self(id: id(for: item), name: item.name, artKey: item.assetName, legacy: item, series: chain.rawValue)
        }
    }

    static let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
    fileprivate static let bySeries = Dictionary(grouping: seriesEntries, by: \.series)

    /// One currency per series. Adjacent production lines alternate where possible.
    public static let seriesBonuses: [String: CatalogRewardAmount] = [
        ItemChain.miner.rawValue: .energy(20),
        ProductionLine.poultry.rawValue: .gold(30),
        ProductionLine.meat.rawValue: .energy(20),
        ProductionLine.vegetable.rawValue: .gold(30),
        ProductionLine.fruit.rawValue: .energy(20),
        ProductionLine.drink.rawValue: .energy(20),
        ProductionLine.iceCream.rawValue: .gold(30),
        ProductionLine.mushroom.rawValue: .gold(30),
        ProductionLine.dumpling.rawValue: .energy(20),
        ProductionLine.dough.rawValue: .gold(30),
        ProductionLine.noodle.rawValue: .energy(20),
        ProductionLine.cargoDock.rawValue: .gold(30),
        ProductionLine.plasma.rawValue: .energy(20),
        ProductionLine.relic.rawValue: .gold(30),
        ItemChain.starlight.rawValue: .energy(20),
    ]

    fileprivate static let legacySections: [ItemChain: [String]] = [
        .miner: [ItemChain.miner.rawValue],
        .hydrofarm: [ProductionLine.vegetable.rawValue, ProductionLine.fruit.rawValue],
        .cometTank: [ProductionLine.drink.rawValue],
        .sporeFarm: [ProductionLine.mushroom.rawValue],
        .cargoDock: [ProductionLine.cargoDock.rawValue],
        .plasma: [ProductionLine.plasma.rawValue],
        .relic: [ProductionLine.relic.rawValue],
        .starlight: [ItemChain.starlight.rawValue],
    ]
    fileprivate static let oldSeriesByNew = Dictionary(uniqueKeysWithValues: legacySections.flatMap { old, current in
        current.map { ($0, old) }
    })
}

public struct CatalogRewardAmount: Hashable, Sendable {
    public let energy: Int
    public let gold: Int

    static func energy(_ amount: Int) -> Self { Self(energy: amount, gold: 0) }
    static func gold(_ amount: Int) -> Self { Self(energy: 0, gold: amount) }

    fileprivate static func + (lhs: Self, rhs: Self) -> Self {
        Self(energy: lhs.energy + rhs.energy, gold: lhs.gold + rhs.gold)
    }
}

public struct CatalogRewardOffer: Hashable, Sendable {
    public static let completionID = "catalog-completion"
    public let id: String
    public let amount: CatalogRewardAmount
    fileprivate let item: Bool
    fileprivate let series: String?
    fileprivate let oldSeries: ItemChain?
}

public enum CatalogIndividualClaimResult: Equatable, Sendable {
    case claimed(CatalogRewardAmount)
    case unavailable
    case wouldExceedEnergyCapacity
    case wouldExceedGoldCapacity
}

struct CatalogDiscoveryState: Codable, Sendable {
    var productionDiscoveries: Set<String> = []
    var productionClaims: Set<String> = []
    var seriesClaims: Set<String> = []
    var lastDiscoveries: [String: String] = [:]
    var inheritedSections: Set<ItemChain> = []

    static func migrated(discovered: Set<Item>, claims: CatalogRewardClaims) -> Self {
        var state = Self()
        for chain in ItemChain.catalogChains where !claims.sections.contains(chain) {
            if (1...chain.maximumLevel).allSatisfy({ discovered.contains(Item(chain: chain, level: $0)) }) {
                state.inheritedSections.insert(chain)
            }
        }
        return state
    }

    mutating func record(id: String) {
        guard let entry = CatalogDiscovery.byID[id] else { return }
        if entry.legacy == nil, !productionDiscoveries.insert(id).inserted { return }
        if let series = entry.series { lastDiscoveries[series] = id }
    }

    mutating func apply(_ offer: CatalogRewardOffer, to claims: inout CatalogRewardClaims) {
        if offer.id == CatalogRewardOffer.completionID { claims.completion = true }
        if offer.item {
            if let item = CatalogDiscovery.byID[offer.id]?.legacy { claims.items.insert(item) }
            else { productionClaims.insert(offer.id) }
        }
        if let series = offer.series { seriesClaims.insert(series) }
        if let oldSeries = offer.oldSeries {
            inheritedSections.remove(oldSeries)
            if let current = CatalogDiscovery.legacySections[oldSeries] { seriesClaims.formUnion(current) }
            claims.sections.insert(oldSeries)
        }
    }
}

public struct CatalogCollection: Sendable {
    public let items: [CatalogDiscovery]
    public let offers: [String: CatalogRewardOffer]
    public var hasPending: Bool { !offers.isEmpty }

    init(discovered: Set<Item>, claims: CatalogRewardClaims, state: CatalogDiscoveryState) {
        let found = Set(discovered.map(CatalogDiscovery.id(for:))).union(state.productionDiscoveries)
        let alreadyPaid = Set(claims.items.map(CatalogDiscovery.id(for:))).union(state.productionClaims)
        items = CatalogDiscovery.entries.filter { found.contains($0.id) }
        let pending = found.subtracting(alreadyPaid)
        var result: [String: CatalogRewardOffer] = [:]
        for item in items where pending.contains(item.id) {
            result[item.id] = CatalogRewardOffer(id: item.id, amount: .init(energy: 1, gold: 1),
                                                 item: true, series: nil, oldSeries: nil)
        }

        // An earned pre-upgrade section right can still be collected once, even if it
        // now belongs to a larger series. Preserve the separate total-completion right.
        for old in ItemChain.catalogChains where state.inheritedSections.contains(old) && !claims.sections.contains(old) {
            let ids = (1...old.maximumLevel).map { CatalogDiscovery.id(for: Item(chain: old, level: $0)) }
            guard ids.allSatisfy(found.contains), let key = ids.last(where: pending.contains) ?? ids.last,
                  let series = CatalogDiscovery.legacySections[old]?.first,
                  let bonus = CatalogDiscovery.seriesBonuses[series] else { continue }
            result[key] = Self.withBonus(result[key], at: key, amount: bonus, series: nil, old: old)
        }

        for (series, entries) in CatalogDiscovery.bySeries {
            guard let series, !state.seriesClaims.contains(series), entries.allSatisfy({ found.contains($0.id) }),
                  let bonus = CatalogDiscovery.seriesBonuses[series] else { continue }
            if let old = CatalogDiscovery.oldSeriesByNew[series],
               claims.sections.contains(old) || state.inheritedSections.contains(old) { continue }
            guard let key = state.lastDiscoveries[series].flatMap({ id in entries.contains { $0.id == id } ? id : nil })
                    ?? entries.last(where: { pending.contains($0.id) })?.id ?? entries.last?.id else { continue }
            result[key] = Self.withBonus(result[key], at: key, amount: bonus, series: series, old: nil)
        }

        if !claims.completion,
           ItemChain.allCases.allSatisfy({ chain in
               (1...chain.maximumLevel).allSatisfy { discovered.contains(Item(chain: chain, level: $0)) }
           }) {
            let id = CatalogRewardOffer.completionID
            result[id] = CatalogRewardOffer(id: id, amount: .energy(CatalogRewards.completionEnergy),
                                           item: false, series: nil, oldSeries: nil)
        }
        offers = result
    }

    private static func withBonus(_ offer: CatalogRewardOffer?, at id: String, amount: CatalogRewardAmount,
                                  series: String?, old: ItemChain?) -> CatalogRewardOffer {
        CatalogRewardOffer(id: id, amount: (offer?.amount ?? .energy(0)) + amount,
                           item: offer?.item ?? false, series: series, oldSeries: old)
    }
}
