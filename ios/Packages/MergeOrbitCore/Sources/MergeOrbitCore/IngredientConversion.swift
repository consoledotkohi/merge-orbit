import Foundation

/// 더블터치로 가공할 수 있는 기획 재료 5종. 보드에 아직 등록되지 않은 계열(drink, meat, vegetable, fruit)도
/// 저장 없이 에셋 이름 키로만 식별한다.
public enum DoubleTouchIngredient: String, CaseIterable, Sendable {
    case milk
    case sprout
    case beef
    case goldenCorn = "golden-corn"
    case apple

    /// 안정적 키(에셋 이름). 새싹은 구버전 `hydrofarm-2`와 신규 `vegetable-2`를 같은 재료로 본다.
    public var assetNames: [String] {
        switch self {
        case .milk: ["drink-3"]
        case .sprout: ["hydrofarm-2", "vegetable-2"]
        case .beef: ["meat-3"]
        case .goldenCorn: ["vegetable-5"]
        case .apple: ["fruit-3"]
        }
    }

    public init?(assetName: String) {
        guard let match = Self.allCases.first(where: { $0.assetNames.contains(assetName) }) else { return nil }
        self = match
    }

    /// 더블터치 결과물
    public var result: ConvertedIngredient {
        switch self {
        case .milk: .whippedCream
        case .sprout: .beetSprout
        case .beef: .groundBeef
        case .goldenCorn: .cornKernels
        case .apple: .appleSlices
        }
    }
}

/// 더블터치나 합치기로 얻는 가공 재료. rawValue가 안정적 키다.
public enum ConvertedIngredient: String, CaseIterable, Codable, Sendable {
    case whippedCream = "whipped-cream"
    case beetSprout = "beet-sprout"
    case groundBeef = "ground-beef"
    case cornKernels = "corn-kernels"
    case appleSlices = "apple-slices"
    case freshCream = "fresh-cream"
    case cheese
    case butter
    case beet

    public var displayName: String {
        switch self {
        case .whippedCream: "휘핑크림"
        case .beetSprout: "비트 새싹"
        case .groundBeef: "다진 소고기"
        case .cornKernels: "옥수수알"
        case .appleSlices: "사과 슬라이스"
        case .freshCream: "생크림"
        case .cheese: "치즈"
        case .butter: "버터"
        case .beet: "비트"
        }
    }

    /// 같은 재료 2개를 합친 결과. 합치기 대상이 아니면 nil.
    public var merged: Self? {
        switch self {
        case .whippedCream: .freshCream
        case .freshCream: .cheese
        case .cheese: .butter
        case .beetSprout: .beet
        case .groundBeef, .cornKernels, .appleSlices, .butter, .beet: nil
        }
    }
}

public enum IngredientConversion {
    /// 번개 배지를 붙이는 재료 키 전체. 더블터치 판정과 같은 목록을 쓴다.
    public static let badgeAssetNames: Set<String> =
        Set(DoubleTouchIngredient.allCases.flatMap(\.assetNames))

    public static func doubleTouch(assetName: String) -> ConvertedIngredient? {
        DoubleTouchIngredient(assetName: assetName)?.result
    }

    public static func hasDoubleTouch(assetName: String) -> Bool {
        doubleTouch(assetName: assetName) != nil
    }

    /// 동일한 재료 2개만 합친다. 서로 다른 재료나 합치기 대상이 아닌 재료는 nil.
    public static func merge(_ first: ConvertedIngredient, _ second: ConvertedIngredient) -> ConvertedIngredient? {
        first == second ? first.merged : nil
    }
}

/// 보드 칸의 더블터치 판정. 기존 `Item`은 `ProductionCatalog.legacyItems` 대응표로만 새 품목에 연결한다.
/// 물병의 원화는 `comet-tank-3`을 재사용하며 변환 여부는 품목 ID `drink-2`로 판정한다.
extension Cell {
    /// 이 칸이 더블터치로 바뀔 가공 재료. 대상이 아니거나 이미 가공된 칸이면 nil.
    public var doubleTouchResult: ConvertedIngredient? {
        switch self {
        case .item(let item):
            guard let id = ProductionCatalog.id(forLegacy: item),
                  case .converted(let result)? = BoardIngredient(key: id)?.doubleTouchResult
            else { return nil }
            return result
        case .kitchen(let item):
            return item.doubleTouchResult
        case .empty, .scrap, .sealed, .locked, .lockedKitchen, .processed, .processingMachine, .generator, .ranch, .mill, .special, .energyBox, .energyPiece, .converted:
            return nil
        }
    }
}

/// `MergeGame.doubleTouch` 결과. 성공이 아니면 보드·에너지·저장은 그대로다.
public enum DoubleTouchConversionResult: Equatable, Sendable {
    case converted(from: Cell, to: ConvertedIngredient, at: BoardPosition)
    case invalidPosition
    /// 입력이 가리킨 원본과 지금 칸이 다르다. 두 번째 호출과 오래된 입력이 여기에 속한다.
    case staleInput
    case alreadyConverted
    case notConvertible
    case notEnoughEnergy
}

public enum DoubleTouchConversion {
    /// 성공 1회당 고정 에너지. 곱하기 배수와 무관하다.
    public static let energyCost = 1
}
