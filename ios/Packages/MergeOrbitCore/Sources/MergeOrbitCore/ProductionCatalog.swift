import Foundation

/**
 생산기 8종 · 13계열 · 계열당 12단계(총 156개) 품목 카탈로그.

 - 새 품목 ID는 원화 키(`poultry-1`, `drink-2` …)이며 한 번 정하면 바꾸지 않는다.
 - 기존 `Item`(체인 + 단계)과는 숫자 기준이 아니라 `legacyItems` 표로만 명시 대응한다.
   표에 없는 기존 아이템은 `id(forLegacy:)`가 nil이라 저장을 그대로 유지한다.
 - 기존 진행·해금·`ItemChain`·`ItemCatalog`는 건드리지 않는다.
 출처: 옵시디언 「생산기 12단계와 가공 조합 제안」, 「생산기 원화 대조표 12단계」.
 */
public enum ProductionLine: String, CaseIterable, Codable, Sendable {
    case poultry = "poultry"
    case meat = "meat"
    case vegetable = "vegetable"
    case fruit = "fruit"
    case drink = "drink"
    case iceCream = "icecream"
    case mushroom = "mushroom"
    case dumpling = "dumpling"
    case dough = "dough"
    case noodle = "noodle"
    case cargoDock = "cargo-dock"
    case plasma = "plasma"
    case relic = "relic"

    /// 한 계열의 단계 수(최종 상한).
    public static let maximumLevel = 12

    public var generatorName: String {
        switch self {
        case .poultry: "별빛 목장"
        case .meat: "별빛 목장"
        case .vegetable: "수경 농장"
        case .fruit: "수경 농장"
        case .drink: "얼음 혜성 탱크"
        case .iceCream: "얼음 혜성 탱크"
        case .mushroom: "포자 농장"
        case .dumpling: "포자 농장"
        case .dough: "별가루 제분소"
        case .noodle: "별가루 제분소"
        case .cargoDock: "화물 도크"
        case .plasma: "플라즈마 발전기"
        case .relic: "유물 발굴기"
        }
    }

    public var lineName: String {
        switch self {
        case .poultry: "조류"
        case .meat: "육류"
        case .vegetable: "채소"
        case .fruit: "과일"
        case .drink: "음료"
        case .iceCream: "아이스크림"
        case .mushroom: "버섯"
        case .dumpling: "만두"
        case .dough: "빵 반죽"
        case .noodle: "생면"
        case .cargoDock: "물류"
        case .plasma: "전력"
        case .relic: "유물"
        }
    }

    /// 단계별 품목 이름 (인덱스 0 = 1단계).
    public var itemNames: [String] {
        switch self {
        case .poultry: ["계란", "닭다리", "칠면조", "칠면조 다리", "왕관새 가슴살", "불사조 날개", "설원새 다리", "천둥새 날개", "불새 안심", "별깃새 가슴살", "익룡 다리", "익룡 고기"]
        case .meat: ["베이컨", "삼겹살", "소고기", "티본", "왕갈비", "우주 들소 갈빗살", "운석 멧돼지 목살", "설원 들소 안심", "용뿔소 갈비", "성운 야수 채끝", "외계 야수 등심", "외계 괴물 고기"]
        case .vegetable: ["씨앗", "새싹", "우주 상추", "별 토마토", "황금 옥수수", "오로라 호박", "당근", "케일", "보라 양배추", "태양 파프리카", "달빛 아스파라거스", "별송이 브로콜리"]
        case .fruit: ["딸기", "복숭아", "사과", "포도", "달빛 베리", "망고", "고리별 멜론", "별빛 파인애플", "황금 배", "오로라 키위", "유성 자두", "은하 용과"]
        case .drink: ["얼음조각", "물병", "우유", "혜성 주스", "오로라 소다", "무지개 에이드", "성운 펀치", "은하수 칵테일", "달빛 밀크티", "고리별 라테", "극광 소다수", "초신성 펀치"]
        case .iceCream: ["우유 아이스바", "딸기 아이스콘", "더블콘", "소프트 아이스크림", "삼색 아이스크림", "별빛 선데", "혜성 파르페", "은하 아이스크림 케이크", "달토끼 모나카", "별고리 아이스 샌드", "오로라 빙산", "초신성 아이스 돔"]
        case .mushroom: ["포자", "꼬마 버섯", "점박이 버섯", "빛버섯", "버섯 묶음", "버섯 수프", "포자 랜턴", "거대 버섯 나무", "달빛 송이", "황금 살구버섯", "오로라 곰보버섯", "은하 트러플"]
        case .dumpling: ["포자 만두", "딤섬", "라비올리", "새우만두", "왕만두", "오색 찐만두", "달토끼 만두", "삼색 꽃만두", "별고리 만두", "은하 용만두", "달빛 만두찜", "거대 별빛 만두"]
        case .dough: ["밀가루 덩어리", "식빵 반죽", "햄버거빵 반죽", "바게트 반죽", "피자 도우", "크루아상 반죽", "케이크 반죽", "별빛 브리오슈 반죽", "프레첼 반죽", "별고리 베이글 반죽", "달빛 파이 반죽", "은하 파네토네 반죽"]
        case .noodle: ["가는 생면", "중화면", "우동면", "스파게티면", "넓적면", "리본 파스타", "라자냐 시트", "은하 오색면", "옥수수면", "달빛 메밀면", "오징어 먹물면", "오로라 나선면"]
        case .cargoDock: ["포장지", "작은 상자", "보급품", "공구함", "우주복", "탐사 배낭", "탐사 장비 세트", "미니 셔틀", "궤도 화물선", "행성 착륙선", "은하 수송선", "이동식 우주항"]
        case .plasma: ["스파크", "전선", "배터리", "전지 팩", "플라즈마 구슬", "발전 코일", "플라즈마 코어", "별 동력로", "광자 전지", "핵융합 고리", "소형 인공 태양", "초신성 동력로"]
        case .relic: ["먼지 덩어리", "깨진 도자기", "고대 동전", "메아리 조개", "문양 석판", "유물 상자", "고대 나침반", "퓨전 코어 조각", "별자리 원판", "고대 관측경", "항성 지도석", "최초의 워프 열쇠"]
        }
    }
}

/** 카탈로그 한 칸. `id`는 안정적인 새 품목 ID이자 원화 키다. */
public struct ProductionEntry: Hashable, Sendable {
    public let line: ProductionLine
    public let level: Int
    public let name: String

    public var id: String { "\(line.rawValue)-\(level)" }
    public var isMaxLevel: Bool { level == ProductionLine.maximumLevel }
    /// 합치면 나오는 품목 ID. 12단계면 nil.
    public var mergedID: String? { isMaxLevel ? nil : "\(line.rawValue)-\(level + 1)" }
    /// 기존 아이템과 명시 대응되면 그 기존 아이템.
    public var legacyItem: Item? { ProductionCatalog.legacyItem(forID: id) }
    /// 이미지 에셋 이름. 기존 아트를 재사용하는 품목은 기존 에셋 이름, 나머지는 원화 키.
    public var artKey: String { legacyItem?.assetName ?? id }
}

public enum ProductionCatalog {
    /** 기존 아이템 → 새 품목 ID 명시 대응표. 음료는 저장된 단계를 기준으로 대응한다. */
    public static let legacyItems: [Item: String] = [
        Item(chain: .hydrofarm, level: 1): "vegetable-1",
        Item(chain: .hydrofarm, level: 2): "vegetable-2",
        Item(chain: .hydrofarm, level: 3): "vegetable-3",
        Item(chain: .hydrofarm, level: 4): "vegetable-4",
        Item(chain: .hydrofarm, level: 5): "fruit-5",
        Item(chain: .hydrofarm, level: 6): "fruit-6",
        Item(chain: .hydrofarm, level: 7): "fruit-7",
        Item(chain: .hydrofarm, level: 8): "fruit-8",
        Item(chain: .cometTank, level: 1): "drink-1",
        Item(chain: .cometTank, level: 2): "drink-2",
        Item(chain: .cometTank, level: 3): "drink-3",
        Item(chain: .cometTank, level: 4): "drink-4",
        Item(chain: .cometTank, level: 5): "drink-5",
        Item(chain: .cometTank, level: 6): "drink-6",
        Item(chain: .cometTank, level: 7): "drink-7",
        Item(chain: .cometTank, level: 8): "drink-8",
        Item(chain: .sporeFarm, level: 1): "mushroom-1",
        Item(chain: .sporeFarm, level: 2): "mushroom-2",
        Item(chain: .sporeFarm, level: 3): "mushroom-3",
        Item(chain: .sporeFarm, level: 4): "mushroom-4",
        Item(chain: .sporeFarm, level: 5): "mushroom-5",
        Item(chain: .sporeFarm, level: 6): "mushroom-6",
        Item(chain: .sporeFarm, level: 7): "mushroom-7",
        Item(chain: .sporeFarm, level: 8): "mushroom-8",
        Item(chain: .cargoDock, level: 1): "cargo-dock-1",
        Item(chain: .cargoDock, level: 2): "cargo-dock-2",
        Item(chain: .cargoDock, level: 3): "cargo-dock-3",
        Item(chain: .cargoDock, level: 4): "cargo-dock-4",
        Item(chain: .cargoDock, level: 5): "cargo-dock-5",
        Item(chain: .cargoDock, level: 6): "cargo-dock-6",
        Item(chain: .cargoDock, level: 7): "cargo-dock-7",
        Item(chain: .cargoDock, level: 8): "cargo-dock-8",
        Item(chain: .plasma, level: 1): "plasma-1",
        Item(chain: .plasma, level: 2): "plasma-2",
        Item(chain: .plasma, level: 3): "plasma-3",
        Item(chain: .plasma, level: 4): "plasma-4",
        Item(chain: .plasma, level: 5): "plasma-5",
        Item(chain: .plasma, level: 6): "plasma-6",
        Item(chain: .plasma, level: 7): "plasma-7",
        Item(chain: .plasma, level: 8): "plasma-8",
        Item(chain: .relic, level: 1): "relic-1",
        Item(chain: .relic, level: 2): "relic-2",
        Item(chain: .relic, level: 3): "relic-3",
        Item(chain: .relic, level: 4): "relic-4",
        Item(chain: .relic, level: 5): "relic-5",
        Item(chain: .relic, level: 6): "relic-6",
        Item(chain: .relic, level: 7): "relic-7",
        Item(chain: .relic, level: 8): "relic-8",
    ]

    /// 13계열 × 12단계, 계열 순서는 기획서 표 순서.
    public static let entries: [ProductionEntry] = ProductionLine.allCases.flatMap { line in
        line.itemNames.enumerated().map { ProductionEntry(line: line, level: $0.offset + 1, name: $0.element) }
    }

    public static let entriesByID: [String: ProductionEntry] =
        Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })

    /// 새 품목 ID → 이름.
    public static let namesByID: [String: String] =
        Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0.name) })

    private static let legacyItemsByID: [String: Item] =
        Dictionary(uniqueKeysWithValues: legacyItems.map { ($0.value, $0.key) })

    /// 기존 아이템에 대응하는 새 품목 ID. 대응이 없으면 nil이며 기존 저장은 그대로 둔다.
    public static func id(forLegacy item: Item) -> String? { legacyItems[item] }

    public static func legacyItem(forID id: String) -> Item? { legacyItemsByID[id] }

    public static func entry(id: String) -> ProductionEntry? { entriesByID[id] }
}
