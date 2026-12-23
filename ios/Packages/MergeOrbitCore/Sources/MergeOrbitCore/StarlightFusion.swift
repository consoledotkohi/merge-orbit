import Foundation

public struct StarlightFusionQuote: Equatable, Sendable {
    public let lens: BoardPosition
    public let first: BoardPosition
    public let second: BoardPosition
    public let inputs: [Item]
    public let output: Item
    public let duration: TimeInterval
}

public struct StarlightFusion: Codable, Equatable, Sendable {
    public let jobID: UUID
    public let output: Item
    public let readyAt: Date

    init(output: Item, readyAt: Date, jobID: UUID = UUID()) {
        self.jobID = jobID
        self.output = output
        self.readyAt = readyAt
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            output: try values.decode(Item.self, forKey: .output),
            readyAt: try values.decode(Date.self, forKey: .readyAt),
            jobID: try values.decodeIfPresent(UUID.self, forKey: .jobID) ?? UUID()
        )
    }

    static let durations: [TimeInterval] = [15, 18, 21, 25, 30].map { $0 * 60 }

    public static func duration(for output: Item) -> TimeInterval? {
        guard output.chain == .starlight, durations.indices.contains(output.level - 1) else { return nil }
        return durations[output.level - 1]
    }

    public var duration: TimeInterval { Self.durations[output.level - 1] }

    func normalized(at now: Date) -> Self {
        if readyAt <= now { return withReadyAt(.distantPast) }
        return withReadyAt(min(readyAt, now.addingTimeInterval(duration)))
    }

    func withReadyAt(_ readyAt: Date) -> Self {
        Self(output: output, readyAt: readyAt, jobID: jobID)
    }

    public func remaining(at now: Date) -> TimeInterval {
        min(duration, max(0, readyAt.timeIntervalSince(now)))
    }

    public func skipCost(at now: Date) -> Int? {
        let seconds = remaining(at: now)
        return seconds > 0 ? min(15, max(5, Int(ceil(seconds / 120)))) : nil
    }
}

public enum StarlightClaimResult: Equatable, Sendable {
    case board(Item, BoardPosition)
    case storage(Item)
    case unavailable
    case waiting
    case full
}
