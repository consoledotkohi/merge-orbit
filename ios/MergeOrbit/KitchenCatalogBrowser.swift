import Foundation
import MergeOrbitCore

/// 도감의 가공품 열람 모델. 목록·이름·재료·기기·그림 키는 모두 `KitchenCatalog`/`KitchenBoardItem`에서 읽는다.
/// 화면과 무관한 순수 로직이라 별도 scratch로 전수 검증한다. 발견·보상 상태는 다루지 않는다.
enum KitchenCatalogMachineFilter: Hashable, Sendable {
    case all
    case machine(KitchenMachine)

    /// 칩 표시 순서. 기기 목록은 `KitchenMachine.allCases`를 따른다.
    static let options: [KitchenCatalogMachineFilter] = [.all] + KitchenMachine.allCases.map(Self.machine)

    var title: String {
        switch self {
        case .all: "전체"
        case .machine(let machine): KitchenCatalogBrowser.machineName(machine)
        }
    }
}

struct KitchenCatalogIngredient: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let artKey: String
    let quantity: Int
}

struct KitchenCatalogEntry: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let artKey: String
    let machine: KitchenMachine
    let ingredients: [KitchenCatalogIngredient]

    var machineName: String { KitchenCatalogBrowser.machineName(machine) }
    var totalQuantity: Int { ingredients.reduce(0) { $0 + $1.quantity } }

    /// "딸기 1 + 얼음 2" 형태의 한 줄 제작법. 음성 안내와 목록 보조 문구에 쓴다.
    var recipeLine: String {
        ingredients.map { "\($0.name) \($0.quantity)개" }.joined(separator: " + ")
    }
}

enum KitchenCatalogBrowser {
    static func machineName(_ machine: KitchenMachine) -> String {
        switch machine {
        case .mixer: "믹서기"
        case .oven: "오븐"
        case .freezer: "냉동기"
        case .pan: "프라이팬"
        case .counter: "조리대"
        }
    }

    /// 전체 가공품(KitchenCatalog.recipes 순서 그대로). 전체 공개이므로 발견 여부와 무관하다.
    static let entries: [KitchenCatalogEntry] = KitchenCatalog.recipes.map(entry(for:))

    private static let byID: [String: KitchenCatalogEntry] =
        Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    private static let searchKeys: [String: String] =
        Dictionary(entries.map { ($0.id, normalize($0.name)) }, uniquingKeysWith: { first, _ in first })

    static func entry(id: String) -> KitchenCatalogEntry? { byID[id] }

    static func entry(for recipe: KitchenRecipe) -> KitchenCatalogEntry {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for id in recipe.inputIDs {
            if counts[id] == nil { order.append(id) }
            counts[id, default: 0] += 1
        }
        let ingredients = order.map { id in
            KitchenCatalogIngredient(id: id,
                                     name: KitchenCatalog.displayName(for: id) ?? id,
                                     artKey: artKey(for: id),
                                     quantity: counts[id] ?? 1)
        }
        return KitchenCatalogEntry(id: recipe.outputID,
                                   name: recipe.outputName,
                                   artKey: artKey(for: recipe.outputID),
                                   machine: recipe.machine,
                                   ingredients: ingredients)
    }

    /// 생산품·가공 재료는 원화 키(`BoardIngredient.artKey`), 조합 결과와 기존 가공품은 ID 그대로다.
    static func artKey(for id: String) -> String {
        BoardIngredient(key: id)?.artKey ?? KitchenBoardItem(id: id)?.artKey ?? id
    }

    static func count(for filter: KitchenCatalogMachineFilter) -> Int {
        switch filter {
        case .all: entries.count
        case .machine(let machine): entries.count { $0.machine == machine }
        }
    }

    /// 검색어가 있으면 기기 필터와 무관하게 전체 가공품 이름에서 공백·대소문자를 무시하고 부분 일치한다.
    /// 검색어가 없으면 기기 필터만 적용한다.
    static func filtered(machine: KitchenCatalogMachineFilter, query: String) -> [KitchenCatalogEntry] {
        let needle = normalize(query)
        if !needle.isEmpty { return entries.filter { (searchKeys[$0.id] ?? "").contains(needle) } }
        guard case .machine(let wanted) = machine else { return entries }
        return entries.filter { $0.machine == wanted }
    }

    static func normalize(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { !$0.properties.isWhitespace })
    }
}
