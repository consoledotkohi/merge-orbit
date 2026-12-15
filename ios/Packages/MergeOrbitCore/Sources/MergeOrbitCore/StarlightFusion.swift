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
    public let output: Item
    public let readyAt: Date

    static let durations: [TimeInterval] = [15, 18, 21, 25, 30].map { $0 * 60 }

    private var duration: TimeInterval { Self.durations[output.level - 1] }

    func normalized(at now: Date) -> Self {
        if readyAt <= now { return Self(output: output, readyAt: .distantPast) }
        return Self(output: output, readyAt: min(readyAt, now.addingTimeInterval(duration)))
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
