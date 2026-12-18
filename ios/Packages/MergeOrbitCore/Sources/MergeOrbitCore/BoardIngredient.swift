import Foundation

/**
 보드 재료 165종(생산품 156 + 가공 결과 9)을 한 타입으로 조회한다.

 - 규칙·이름은 `ProductionCatalog`와 `IngredientConversion`을 그대로 쓰고 복제하지 않는다.
 - 입력 키는 정식 ID(`drink-3`, `whipped-cream` …)만 받는다. 기존 키가 대응 ID와 같은 경우
   (`cargo-dock-1`, `plasma-1`, `relic-1` … 24개)는 그 자체가 정식 ID라 그대로 조회된다.
   기존 키와 대응 ID가 다른 경우 새싹 `hydrofarm-2`만 `RecipePlanner.canonicalID`로 `vegetable-2`에 정규화하고,
   나머지(`hydrofarm-1`, `comet-tank-3` …)는 신규 ID로 오인하지 않고 nil이다.
 - 기존 `Item`·`Cell`·저장·화면·에너지는 건드리지 않는다.
 */
public enum BoardIngredient: Hashable, Sendable {
    case production(ProductionEntry)
    case converted(ConvertedIngredient)

    /// 156 생산품 다음에 9 가공 결과 순서.
    public static let all: [BoardIngredient] =
        ProductionCatalog.entries.map(BoardIngredient.production)
        + ConvertedIngredient.allCases.map(BoardIngredient.converted)

    private static let byID: [String: BoardIngredient] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// 정식 ID 또는 새싹 별칭 `hydrofarm-2`로 조회. 그 밖의 키(이름이 다른 구버전 원화 키 포함)는 nil.
    public init?(key: String) {
        guard let found = Self.byID[RecipePlanner.canonicalID(key)] else { return nil }
        self = found
    }

    /// 안정 ID. 생산품은 원화 키, 가공 결과는 rawValue.
    public var id: String {
        switch self {
        case .production(let entry): entry.id
        case .converted(let item): item.rawValue
        }
    }

    public var displayName: String {
        switch self {
        case .production(let entry): entry.name
        case .converted(let item): item.displayName
        }
    }

    /// 이미지 에셋 이름. 생산품은 `ProductionEntry.artKey`, 가공 결과는 rawValue.
    public var artKey: String {
        switch self {
        case .production(let entry): entry.artKey
        case .converted(let item): item.rawValue
        }
    }

    /// 동일 품목 두 개를 합친 결과. 최고 단계·최종 가공품은 nil.
    public var mergedResult: BoardIngredient? {
        switch self {
        case .production(let entry):
            entry.mergedID.flatMap { Self.byID[$0] }
        case .converted(let item):
            IngredientConversion.merge(item, item).map(BoardIngredient.converted)
        }
    }

    /// 서로 다른 품목은 합치지 못한다.
    public func merged(with other: BoardIngredient) -> BoardIngredient? {
        self == other ? mergedResult : nil
    }

    /// 더블 터치 결과. 가공 결과물은 다시 더블 터치하지 않는다.
    public var doubleTouchResult: BoardIngredient? {
        switch self {
        case .production(let entry):
            IngredientConversion.doubleTouch(assetName: entry.id).map(BoardIngredient.converted)
        case .converted:
            nil
        }
    }
}
