import Foundation

public enum ProcessingMachine: String, CaseIterable, Codable, Hashable, Sendable {
    case mixer, oven, freezer, pan

    public var displayName: String {
        switch self {
        case .mixer: "믹서기"
        case .oven: "오븐"
        case .freezer: "냉동기"
        case .pan: "프라이팬"
        }
    }

    public var unlockBuildingID: Int {
        switch self {
        case .mixer: 12
        case .oven: 14
        case .freezer: 22
        case .pan: 32
        }
    }

    public var unlockBuildingName: String {
        switch self {
        case .mixer: "온실"
        case .oven: "손님 라운지"
        case .freezer: "혜성 채굴장"
        case .pan: "포자 농장"
        }
    }
}

public enum ProcessedItem: String, CaseIterable, Codable, Hashable, Sendable {
    case tomatoBerryJuice = "tomato-berry-juice"
    case sproutSmoothie = "sprout-smoothie"
    case roastedTomato = "roasted-tomato"
    case mushroomGratin = "mushroom-gratin"
    case cometSorbet = "comet-sorbet"
    case sproutPop = "sprout-pop"
    case mushroomSaute = "mushroom-saute"
    case tomatoStirFry = "tomato-stir-fry"

    public var machine: ProcessingMachine {
        switch self {
        case .tomatoBerryJuice, .sproutSmoothie: .mixer
        case .roastedTomato, .mushroomGratin: .oven
        case .cometSorbet, .sproutPop: .freezer
        case .mushroomSaute, .tomatoStirFry: .pan
        }
    }

    public var displayName: String {
        switch self {
        case .tomatoBerryJuice: "토마토 베리 주스"
        case .sproutSmoothie: "새싹 스무디"
        case .roastedTomato: "허브 토마토 구이"
        case .mushroomGratin: "버섯 그라탱"
        case .cometSorbet: "혜성 셔벗"
        case .sproutPop: "새싹 아이스바"
        case .mushroomSaute: "버섯 볶음"
        case .tomatoStirFry: "토마토 버섯 볶음"
        }
    }

    public var ingredients: [Item] {
        switch self {
        case .tomatoBerryJuice: [Item(chain: .hydrofarm, level: 4), Item(chain: .hydrofarm, level: 5)]
        case .sproutSmoothie: [Item(chain: .hydrofarm, level: 2), Item(chain: .hydrofarm, level: 3)]
        case .roastedTomato: [Item(chain: .hydrofarm, level: 3), Item(chain: .hydrofarm, level: 4)]
        case .mushroomGratin: [Item(chain: .sporeFarm, level: 3), Item(chain: .hydrofarm, level: 3)]
        case .cometSorbet: [Item(chain: .cometTank, level: 3), Item(chain: .hydrofarm, level: 4)]
        case .sproutPop: [Item(chain: .cometTank, level: 1), Item(chain: .hydrofarm, level: 2)]
        case .mushroomSaute: [Item(chain: .sporeFarm, level: 2), Item(chain: .hydrofarm, level: 3)]
        case .tomatoStirFry: [Item(chain: .sporeFarm, level: 2), Item(chain: .hydrofarm, level: 4)]
        }
    }

    public var value: Int { SupplyOrder.value(of: ingredients) }

    var requiredBuildingIDs: [Int] {
        if self == .mushroomGratin {
            return [machine.unlockBuildingID, ProcessingMachine.pan.unlockBuildingID]
        }
        return [machine.unlockBuildingID]
    }

    static func recipe(at first: BoardPosition, and second: BoardPosition, on board: Board) -> Self? {
        guard first != second, BoardLayout.contains(first), BoardLayout.contains(second),
              case .item(let firstItem) = board[first], case .item(let secondItem) = board[second]
        else { return nil }
        return allCases.first {
            let ingredients = $0.ingredients
            return ingredients == [firstItem, secondItem] || ingredients == [secondItem, firstItem]
        }
    }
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
