import Foundation

public enum ProcessingMachine: String, CaseIterable, Codable, Hashable, Sendable {
    case mixer, oven, freezer, pan, counter

    /// 조합표의 결과 ID에 대응하는 가공 기기. 기존 가공품 ID도 조회할 수 있다.
    public static func kitchenMachine(for outputID: String) -> ProcessingMachine? {
        guard let recipe = KitchenCatalog.recipe(forOutputID: outputID) else { return nil }
        return ProcessingMachine(rawValue: recipe.machine.rawValue)
    }

    public var displayName: String {
        switch self {
        case .mixer: "믹서기"
        case .oven: "오븐"
        case .freezer: "냉동기"
        case .pan: "프라이팬"
        case .counter: "조리대"
        }
    }

    public var unlockBuildingID: Int {
        switch self {
        case .mixer: 12
        case .counter: 13
        case .oven: 14
        case .freezer: 22
        case .pan: 32
        }
    }

    static let unlockOrder: [Self] = allCases.sorted { $0.unlockBuildingID < $1.unlockBuildingID }

    public var unlockBuildingName: String {
        switch self {
        case .mixer: "온실"
        case .counter: "창고"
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
        case .cometSorbet: [Item(chain: .cometTank, level: 2), Item(chain: .hydrofarm, level: 4)]
        case .sproutPop: [Item(chain: .cometTank, level: 1), Item(chain: .hydrofarm, level: 2)]
        case .mushroomSaute: [Item(chain: .sporeFarm, level: 2), Item(chain: .hydrofarm, level: 3)]
        case .tomatoStirFry: [Item(chain: .sporeFarm, level: 2), Item(chain: .hydrofarm, level: 4)]
        }
    }

    fileprivate static let legacyCometSorbetIngredients = [
        Item(chain: .cometTank, level: 3), Item(chain: .hydrofarm, level: 4)
    ]

    public var value: Int {
        // 혜성 셔벗이 포함된 저장 주문의 보상은 기존 재료 가치로 계산한다.
        SupplyOrder.value(of: self == .cometSorbet ? Self.legacyCometSorbetIngredients : ingredients)
    }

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
        var output: ProcessedItem? // Legacy jobs without an output or kitchen inputs are tomato berry juice.
        /// ID 기반 주방 조합이 소비한 입력. 있으면 `output`은 항상 nil이다.
        var kitchen: KitchenInputs?
        /// 이 키가 없는 구 혜성 셔벗 작업은 3단계 재료를 소비했다.
        var usesLevelTwoBottle: Bool?
        var remaining: TimeInterval
        var observedAt: Date

        /// 기존 8종 가공품. 주방 조합 작업이면 nil.
        var item: ProcessedItem? { kitchen == nil ? (output ?? .tomatoBerryJuice) : nil }

        private enum CodingKeys: String, CodingKey {
            case output, kitchen, usesLevelTwoBottle, remaining, observedAt
        }

        init(kitchen: KitchenInputs, remaining: TimeInterval, observedAt: Date) {
            self.output = nil
            self.kitchen = kitchen
            self.usesLevelTwoBottle = nil
            self.remaining = remaining
            self.observedAt = observedAt
        }

        init(output: ProcessedItem, remaining: TimeInterval, observedAt: Date) {
            self.output = output == .tomatoBerryJuice ? nil : output
            self.usesLevelTwoBottle = output == .cometSorbet ? true : nil
            self.remaining = remaining
            self.observedAt = observedAt
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            if values.contains(.output) {
                let item = try values.decode(ProcessedItem.self, forKey: .output)
                output = item == .tomatoBerryJuice ? nil : item
            }
            kitchen = try values.decodeIfPresent(KitchenInputs.self, forKey: .kitchen)
            if kitchen != nil, values.contains(.output) {
                throw DecodingError.dataCorruptedError(
                    forKey: .kitchen, in: values, debugDescription: "Kitchen job cannot have a legacy output")
            }
            usesLevelTwoBottle = try values.decodeIfPresent(Bool.self, forKey: .usesLevelTwoBottle)
            if let usesLevelTwoBottle, output != .cometSorbet || !usesLevelTwoBottle {
                throw DecodingError.dataCorruptedError(
                    forKey: .usesLevelTwoBottle, in: values, debugDescription: "Invalid comet sorbet input marker")
            }
            remaining = try values.decode(TimeInterval.self, forKey: .remaining)
            observedAt = try values.decode(Date.self, forKey: .observedAt)
        }
    }

    private var job: Job?
    private var hasCompletedFirstBatch = false

    /// ID 기반 주방 조합 진행 상태. 기존 `Phase`에 케이스를 더하지 않으려 따로 둔다.
    public enum KitchenPhase: Equatable, Sendable {
        case running(outputID: String, remaining: TimeInterval)
        case ready(outputID: String)

        public var outputID: String {
            switch self {
            case .running(let id, _), .ready(let id): id
            }
        }
    }

    public init() {}

    public var nextDuration: TimeInterval { nextDuration(for: .mixer) }

    static let standardDuration: TimeInterval = 45

    /// Lv.1 주방 조합 작업 길이. 최초 토마토 주스 특례와 무관하다.
    public static let kitchenDuration: TimeInterval = standardDuration

    func nextDuration(for machine: ProcessingMachine, standardDuration: TimeInterval = Self.standardDuration) -> TimeInterval {
        machine == .mixer && !hasCompletedFirstBatch ? 15 : standardDuration
    }

    var item: ProcessedItem? { job?.item }

    /// 기존 가공 작업에 실제로 넣은 재료. 수령 대기 중에도 슬롯이 비워질 때까지 조회할 수 있다.
    var committedIngredients: [Item]? {
        guard let job, let item = job.item else { return nil }
        return item == .cometSorbet && job.usesLevelTwoBottle == nil
            ? ProcessedItem.legacyCometSorbetIngredients : item.ingredients
    }

    var kitchenOutputID: String? { job?.kitchen?.outputID }

    /// 주방 조합 작업이 없으면 nil. 시간 갱신은 `update(at:)`가 맡는다.
    public var kitchenPhase: KitchenPhase? {
        guard let job, let kitchen = job.kitchen else { return nil }
        return job.remaining > 0
            ? .running(outputID: kitchen.outputID, remaining: job.remaining)
            : .ready(outputID: kitchen.outputID)
    }

    func belongs(to machine: ProcessingMachine) -> Bool {
        guard machine == .mixer || !hasCompletedFirstBatch else { return false }
        if let id = kitchenOutputID { return ProcessingMachine.kitchenMachine(for: id) == machine }
        return (item?.machine ?? machine) == machine
    }

    var isIdle: Bool { job == nil }

    public var phase: Phase {
        guard let job else { return .idle }
        if job.remaining > 0 { return .running(remaining: job.remaining) }
        // 주방 조합 작업은 ProcessedItem이 아니므로 기존 호출자에게는 0초 진행으로만 보인다. `kitchenPhase`를 쓴다.
        return job.item.map(Phase.ready) ?? .running(remaining: 0)
    }

    /// Call after checking the greenhouse unlock. Revalidates both cells at confirmation.
    @discardableResult
    public mutating func start(
        _ first: BoardPosition, _ second: BoardPosition, board: inout Board, at now: Date
    ) -> Bool {
        guard ProcessedItem.recipe(at: first, and: second, on: board) == .tomatoBerryJuice else { return false }
        return start(.tomatoBerryJuice, first, second, board: &board, at: now)
    }

    /// 주방 조합 시작. 슬롯이 비었고 시각이 유한하며, 위치의 칸이 조합과 정확히 맞을 때만 한꺼번에 소비한다.
    /// 하나라도 맞지 않으면 보드와 슬롯은 그대로다. 해금 확인은 호출자 몫이다.
    mutating func startKitchen(
        _ outputID: String, at positions: [BoardPosition], board: inout Board, at now: Date,
        duration: TimeInterval = Self.kitchenDuration
    ) -> Bool {
        guard job == nil, now.timeIntervalSinceReferenceDate.isFinite,
              let inputs = KitchenInputs.consume(outputID: outputID, at: positions, from: &board)
        else { return false }
        job = Job(kitchen: inputs, remaining: duration, observedAt: now)
        return true
    }

    // The caller has already matched these board cells against the recipe.
    mutating func start(
        _ output: ProcessedItem, _ first: BoardPosition, _ second: BoardPosition, board: inout Board, at now: Date,
        standardDuration: TimeInterval = Self.standardDuration
    ) -> Bool {
        guard startPrepared(output, at: now, standardDuration: standardDuration) else { return false }
        board[first] = .empty
        board[second] = .empty
        return true
    }

    mutating func startPrepared(_ output: ProcessedItem, at now: Date, standardDuration: TimeInterval = Self.standardDuration) -> Bool {
        guard job == nil, now.timeIntervalSinceReferenceDate.isFinite else { return false }
        job = Job(output: output, remaining: nextDuration(for: output.machine, standardDuration: standardDuration), observedAt: now)
        return true
    }

    mutating func startPrepared(_ inputs: KitchenInputs, at now: Date, duration: TimeInterval = Self.kitchenDuration) -> Bool {
        guard job == nil, now.timeIntervalSinceReferenceDate.isFinite else { return false }
        job = Job(kitchen: inputs, remaining: duration, observedAt: now)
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
        if job.remaining == 0, job.item == .tomatoBerryJuice { hasCompletedFirstBatch = true }
    }

    /// Restore both ingredients as one operation, filling board cells before storage.
    @discardableResult
    public mutating func cancel(
        board: inout Board, storage: inout [Item], freeStorageSlots: Int, at now: Date
    ) -> Bool {
        update(at: now)
        guard let job, job.remaining > 0 else { return false }
        if let kitchen = job.kitchen {
            guard kitchen.restore(board: &board, storage: &storage, freeStorageSlots: freeStorageSlots) else { return false }
            self.job = nil
            return true
        }
        guard let ingredients = committedIngredients else { return false }
        let destinations = BoardLayout.allPositions.filter { board[$0] == .empty }.prefix(ingredients.count)
        guard max(0, freeStorageSlots) >= ingredients.count - destinations.count else { return false }

        for (position, item) in zip(destinations, ingredients) {
            board[position] = .item(item)
        }
        storage.append(contentsOf: ingredients.dropFirst(destinations.count))
        self.job = nil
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
        guard let job, job.remaining <= 0 else { return .notReady }
        let cell: Cell
        if let kitchen = job.kitchen {
            guard let output = Cell(ingredientID: kitchen.outputID) else { return .notReady }
            cell = output
        } else if let item = job.item {
            cell = .processed(item)
        } else {
            return .notReady
        }
        guard let position = BoardLayout.allPositions.first(where: { board[$0] == .empty }) else {
            return .boardFull
        }
        board[position] = cell
        self.job = nil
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
                  (0...(job.item.map { nextDuration(for: $0.machine) } ?? Self.kitchenDuration)).contains(job.remaining),
                  job.remaining > 0 || job.item != .tomatoBerryJuice || hasCompletedFirstBatch
            else {
                throw DecodingError.dataCorruptedError(forKey: .job, in: values, debugDescription: "Invalid processing job")
            }
        }
    }
}
