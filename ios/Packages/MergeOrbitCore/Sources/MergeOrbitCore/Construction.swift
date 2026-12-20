import Foundation

let legacyCoreGoldRate = 12

public struct StoragePrice: Hashable, Sendable {
    public enum Currency: Sendable { case credits, darkMatter }
    public let currency: Currency
    public let amount: Int

    static func next(after capacity: Int) -> Self? {
        switch capacity {
        case 4...6: .credits([1_000, 2_500, 5_000][capacity - 4])
        case 7..<MergeGame.maximumStorageCapacity: .credits(10_000)
        default: nil
        }
    }
}

public struct Building: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let stage: Int
    public let maxStage: Int
    public let isUnlocked: Bool
    public let cost: Int?
    public var isComplete: Bool { stage == maxStage }
    public var requiresFinaleDelivery: Bool { id == Self.lighthouseStairs && finishes }
    public var requiresLighthouseEmber: Bool { id == Self.lighthouseTop && finishes }

    // ID는 챕터 번호 × 10 + 챕터 내 순서(1부터). 세이브에 표시명 대신 ID를 기록한다.
    static let dockingGate = 11
    static let lounge = 14
    static let controlRoom = 15
    static let icePier = 21
    static let auroraSprings = 23
    static let boilerRoom = 24
    static let penguinMarket = 25
    static let mushroomLanding = 31
    static let caravanCamp = 33
    static let treehouse = 34
    static let garden = 35
    static let merchantGuild = 44
    static let turbine = 45
    static let branchOffice = 46
    static let workshop = 53
    static let lightningRail = 54
    static let stormObservatory = 55
    static let library = 63
    static let resonanceTower = 64
    static let plaza = 65
    static let lensWorkshop = 72
    static let lighthouseStairs = 74
    static let lighthouseTop = 76

    var finishes: Bool { stage + 1 == maxStage }
    var generatorUnlock: ItemChain? {
        finishes ? Self.generatorUnlocks[id] : nil
    }

    static let generatorUnlocks: [Int: ItemChain] = [
        12: .hydrofarm, 22: .cometTank, auroraSprings: .sporeFarm,
        mushroomLanding: .cargoDock, 52: .plasma, 62: .relic
    ]
}

extension ItemChain {
    /// 생성기를 받으려면 완공해야 하는 건물. 시작 생성기는 nil.
    public var generatorUnlockBuildingName: String? {
        guard let id = Building.generatorUnlocks.first(where: { $0.value == self })?.key else { return nil }
        return Construction().buildings(chapter: unlockChapter).first { $0.id == id }?.name
    }
}

struct Construction: Codable, Equatable, Sendable {
    private var stages: [Int: Int] = [:]

    private struct Plan: Sendable {
        let costs: ClosedRange<Int>
        let sites: [(String, Int)]
        init(_ costs: ClosedRange<Int>, _ sites: (String, Int)...) {
            self.costs = costs
            self.sites = sites
        }
    }

    private static let plans: [Int: Plan] = [
        1: Plan(3...10, ("도킹 게이트", 3), ("온실", 3), ("창고", 2), ("손님 라운지", 3), ("비보의 관제실", 2), ("할머니의 다락방", 2)),
        2: Plan(8...18, ("얼음 부두", 3), ("혜성 채굴장", 3), ("오로라 온천", 3), ("보일러실", 2), ("펭귄 마켓", 3), ("얼음 동굴", 2)),
        3: Plan(12...24, ("버섯 착륙장", 3), ("포자 농장", 3), ("상단 캠프", 3), ("나무 위 숙소", 3), ("빛버섯 정원", 3), ("할머니의 오두막", 2)),
        4: Plan(15...30, ("구름 부두", 3), ("화물 도킹베이", 3), ("고래 정박지", 3), ("상인 길드", 3), ("터빈 발전탑", 3), ("하이퍼링크 사 지점", 3)),
        5: Plan(20...36, ("피뢰침 착륙장", 3), ("플라즈마 발전소", 3), ("도마뱀 공방", 3), ("번개 레일", 3), ("폭풍 관측소", 3), ("고대 기록 보관소", 3)),
        6: Plan(22...42, ("메아리 계곡 입구", 3), ("유물 발굴 현장", 4), ("부엉이 도서관", 3), ("공명 탑", 3), ("메아리 광장", 3), ("봉인된 문", 3)),
        7: Plan(25...45, ("등대 섬 부두", 3), ("렌즈 공방", 4), ("별의 아이 정원", 3), ("등대 계단", 4), ("할머니의 방", 3), ("등대 꼭대기", 3))
    ]

    func completed(_ id: Int) -> Bool {
        guard let plan = Self.plans[id / 10], plan.sites.indices.contains(id % 10 - 1) else { return false }
        return stages[id] == plan.sites[id % 10 - 1].1
    }

    func buildings(chapter: Int) -> [Building] {
        guard let plan = Self.plans[chapter] else { return [] }
        let total = plan.sites.reduce(0) { $0 + $1.1 }
        let base = chapter * 10 + 1
        let done = plan.sites.indices.reduce(0) { $0 + (stages[base + $1] ?? 0) }
        // 챕터별 최저·최고 비용 사이를 전체 진행 단계에 맞춰 선형 보간한다.
        let span = plan.costs.upperBound - plan.costs.lowerBound
        let nextCost = plan.costs.lowerBound + Int((Double(span * done) / Double(total - 1)).rounded())
        var unfinished = 0
        return plan.sites.enumerated().map { index, site in
            let id = base + index
            let stage = stages[id] ?? 0
            let complete = stage == site.1
            let last = index == plan.sites.count - 1
            let unlocked = complete || (last ? unfinished == 0 : unfinished < 3)
            if !complete { unfinished += 1 }
            let cost = id == Building.dockingGate && stage == 0 ? 18 : nextCost * legacyCoreGoldRate
            return Building(id: id, name: site.0, stage: stage, maxStage: site.1,
                            isUnlocked: unlocked, cost: complete ? nil : cost)
        }
    }

    mutating func advance(_ building: Building, finishTutorialGate: Bool = false) {
        let tutorial = finishTutorialGate && building.id == Building.dockingGate && building.stage == 0
        stages[building.id] = tutorial ? building.maxStage : building.stage + 1
    }
}
