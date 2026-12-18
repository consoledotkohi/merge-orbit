import Foundation

/**
 보드 칸(`Cell.kitchen`)에 놓이는 12단계 개편 신규 품목. 검증된 안정 ID 한 개만 저장한다.

 표현 대상은 두 가지뿐이다.
 - `ProductionCatalog` 생산품 중 기존 `Item`과 대응되지 않는 신규 품목(`legacyItems` 표에 없는 것).
 - `KitchenCatalog` 조합 결과 중 기존 표현이 없는 신규 결과.

 같은 품목을 두 가지로 표현하지 않는다. 아래는 모두 기존 셀이 맡으므로 이 타입으로 만들 수 없다.
 - `legacyItems`에 대응된 생산품 → `Cell.item` (이중 경로 버섯 수프 `mushroom-6` 포함)
 - `ProcessedItem` 8종 → `Cell.processed`
 - `ConvertedIngredient` 9종 → `Cell.converted`

 저장은 문자열 ID 하나이고, 복원할 때 같은 검증을 다시 거쳐 모르는 ID는 거부한다.
 이 타입은 보드 표현일 뿐 생성·레시피·해금·주문 노출과 무관하다.
 */
public struct KitchenBoardItem: Hashable, Codable, Sendable {
    public let id: String

    /// 허용되는 ID가 아니면 nil.
    public init?(id: String) {
        guard Self.validIDs.contains(id) else { return nil }
        self.id = id
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let id = try container.decode(String.self)
        guard Self.validIDs.contains(id) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "알 수 없는 주방 보드 품목 ID")
        }
        self.id = id
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }

    // MARK: 대상 목록

    /// 기존 셀이 이미 맡고 있어 이 타입으로 만들 수 없는 ID.
    private static let reservedIDs: Set<String> =
        Set(ProductionCatalog.entries.map(\.id))
        .union(ProcessedItem.allCases.map(\.rawValue))
        .union(ConvertedIngredient.allCases.map(\.rawValue))

    /// 기존 `Item`과 대응이 없는 신규 생산품. 카탈로그 순서.
    public static let productionItems: [KitchenBoardItem] = ProductionCatalog.entries
        .filter { $0.legacyItem == nil }
        .map { KitchenBoardItem(unchecked: $0.id) }

    /// 신규 조합 결과. 조합표 순서이며, 기존 셀이 맡는 ID와 `reservedIDs`는 제외한다.
    public static let resultItems: [KitchenBoardItem] = KitchenCatalog.recipes
        .map(\.outputID)
        .filter { !reservedIDs.contains($0) }
        .map { KitchenBoardItem(unchecked: $0) }

    /// 허용되는 모든 품목: 신규 생산품 뒤에 신규 조합 결과.
    public static let all: [KitchenBoardItem] = productionItems + resultItems

    private static let validIDs: Set<String> = Set(all.map(\.id))

    /// 검증 없이 만든다. `all`을 구성하는 용도로만 쓰며 입력은 이미 걸러진 ID다.
    private init(unchecked id: String) { self.id = id }

    // MARK: 조회

    /// 신규 생산품이면 그 카탈로그 항목.
    public var production: ProductionEntry? { ProductionCatalog.entry(id: id) }

    /// 신규 조합 결과이면 그 조합.
    public var recipe: KitchenRecipe? { production == nil ? KitchenCatalog.recipe(forOutputID: id) : nil }

    public var displayName: String {
        BoardIngredient(key: id)?.displayName ?? KitchenCatalog.displayName(for: id) ?? id
    }

    /// 이미지 에셋 이름. 생산품은 원화 키(`ProductionEntry.artKey`), 조합 결과는 결과 ID.
    public var artKey: String { BoardIngredient(key: id)?.artKey ?? id }

    /// 같은 품목 두 개를 합친 결과. 조합 결과이거나 12단계면 nil.
    public var mergedResult: BoardIngredient? {
        production == nil ? nil : BoardIngredient(key: id)?.mergedResult
    }

    /// `mergedResult`가 놓일 보드 칸. 다음 단계가 기존 `Item`과 대응되면 `.item`, 아니면 `.kitchen`.
    public var mergedCell: Cell? { mergedResult.flatMap(Cell.init(ingredient:)) }

    /// 더블 터치 결과. 변환 가능한 생산품만 값이 있고 조합 결과는 nil.
    public var doubleTouchResult: ConvertedIngredient? {
        guard production != nil,
              case .converted(let result)? = BoardIngredient(key: id)?.doubleTouchResult
        else { return nil }
        return result
    }
}

extension Cell {
    /// 한 품목을 놓을 칸. 기존 `Item` 대응(명시 표)이 있으면 `.item`, 가공 재료는 `.converted`, 신규는 `.kitchen`.
    public init?(ingredient: BoardIngredient) {
        switch ingredient {
        case .converted(let item):
            self = .converted(item)
        case .production(let entry):
            if let legacy = entry.legacyItem {
                self = .item(legacy)
            } else if let item = KitchenBoardItem(id: entry.id) {
                self = .kitchen(item)
            } else {
                return nil
            }
        }
    }

    /// 조합표·생산표에서 쓰는 품목 ID를 놓을 칸. 모르는 ID는 nil.
    /// 생산품(`mushroom-6` 포함) → 가공 재료 → 기존 가공품 → 신규 조합 결과 순으로 찾아 중복 표현이 없다.
    public init?(ingredientID id: String) {
        if let entry = ProductionCatalog.entry(id: id) {
            self.init(ingredient: .production(entry))
        } else if let converted = ConvertedIngredient(rawValue: id) {
            self = .converted(converted)
        } else if let processed = ProcessedItem(rawValue: id) {
            self = .processed(processed)
        } else if let item = KitchenBoardItem(id: id) {
            self = .kitchen(item)
        } else {
            return nil
        }
    }
}
