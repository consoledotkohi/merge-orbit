import Foundation

public enum ProcessedItem: String, Codable, Hashable, Sendable {
    case tomatoBerryJuice = "tomato-berry-juice"

    public var ingredients: [Item] {
        [Item(chain: .hydrofarm, level: 4), Item(chain: .hydrofarm, level: 5)]
    }

    public var value: Int { 24 }
}

public enum ProcessingClaimResult: Equatable, Sendable {
    case notReady
    case boardFull
    case claimed(at: BoardPosition)
}

public struct Processing: Codable, Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case running(remaining: TimeInterval)
        case ready(ProcessedItem)
    }

    private struct Job: Codable, Equatable, Sendable {
        var remaining: TimeInterval
        var observedAt: Date
    }

    private var job: Job?
    private var hasCompletedFirstBatch = false

    public init() {}

    public var nextDuration: TimeInterval { hasCompletedFirstBatch ? 45 : 15 }

    public var phase: Phase {
        guard let job else { return .idle }
        return job.remaining > 0 ? .running(remaining: job.remaining) : .ready(.tomatoBerryJuice)
    }

    /// Call after checking the greenhouse unlock. Revalidates both cells at confirmation.
    @discardableResult
    public mutating func start(
        _ first: BoardPosition, _ second: BoardPosition, board: inout Board, at now: Date
    ) -> Bool {
        guard job == nil, now.timeIntervalSinceReferenceDate.isFinite,
              first != second, BoardLayout.contains(first), BoardLayout.contains(second),
              case .item(let firstItem) = board[first], case .item(let secondItem) = board[second],
              Set([firstItem, secondItem]) == Set(ProcessedItem.tomatoBerryJuice.ingredients)
        else { return false }

        board[first] = .empty
        board[second] = .empty
        job = Job(remaining: nextDuration, observedAt: now)
        return true
    }

    /// Advance on load and before displaying the phase. A backward clock change
    /// rebases the observation without adding time to the saved remainder.
    public mutating func update(at now: Date) {
        guard now.timeIntervalSinceReferenceDate.isFinite, var job, job.remaining > 0 else { return }
        let elapsed = max(0, now.timeIntervalSince(job.observedAt))
        job.remaining = max(0, job.remaining - elapsed)
        job.observedAt = now
        self.job = job
        if job.remaining == 0 { hasCompletedFirstBatch = true }
    }

    /// Restore both ingredients as one operation, filling board cells before storage.
    @discardableResult
    public mutating func cancel(
        board: inout Board, storage: inout [Item], freeStorageSlots: Int, at now: Date
    ) -> Bool {
        update(at: now)
        guard case .running = phase else { return false }
        let ingredients = ProcessedItem.tomatoBerryJuice.ingredients
        let destinations = BoardLayout.allPositions.filter { board[$0] == .empty }.prefix(ingredients.count)
        guard max(0, freeStorageSlots) >= ingredients.count - destinations.count else { return false }

        for (position, item) in zip(destinations, ingredients) {
            board[position] = .item(item)
        }
        storage.append(contentsOf: ingredients.dropFirst(destinations.count))
        job = nil
        return true
    }

    /// The caller supplies a destination inventory and its current free capacity.
    @discardableResult
    public mutating func claim(
        into inventory: inout [ProcessedItem], freeSlots: Int, at now: Date
    ) -> Bool {
        update(at: now)
        guard freeSlots > 0, case .ready(let output) = phase else { return false }
        inventory.append(output)
        job = nil
        return true
    }

    mutating func claim(board: inout Board, at now: Date) -> ProcessingClaimResult {
        update(at: now)
        guard case .ready(let output) = phase else { return .notReady }
        guard let position = BoardLayout.allPositions.first(where: { board[$0] == .empty }) else {
            return .boardFull
        }
        board[position] = .processed(output)
        job = nil
        return .claimed(at: position)
    }

    private enum CodingKeys: String, CodingKey {
        case job, hasCompletedFirstBatch
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        job = try values.decodeIfPresent(Job.self, forKey: .job)
        hasCompletedFirstBatch = try values.decodeIfPresent(Bool.self, forKey: .hasCompletedFirstBatch) ?? false
        if let job {
            guard job.observedAt.timeIntervalSinceReferenceDate.isFinite,
                  (0...nextDuration).contains(job.remaining),
                  job.remaining > 0 || hasCompletedFirstBatch
            else {
                throw DecodingError.dataCorruptedError(forKey: .job, in: values, debugDescription: "Invalid processing job")
            }
        }
    }
}
