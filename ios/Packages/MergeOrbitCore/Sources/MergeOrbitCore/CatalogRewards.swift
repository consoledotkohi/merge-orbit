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
