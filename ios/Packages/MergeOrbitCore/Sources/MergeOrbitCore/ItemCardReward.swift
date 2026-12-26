public enum ItemCardReward: Hashable, Codable, Sendable {
    case item(Item)
    case special(SpecialGenerator)
    case processingMachine(ProcessingMachine)
}

public struct PendingItemReward: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let reward: ItemCardReward
}

public enum ItemCardClaimResult: Equatable, Sendable {
    case placed(at: BoardPosition)
    case boardFull
    case empty
    case stale
}
