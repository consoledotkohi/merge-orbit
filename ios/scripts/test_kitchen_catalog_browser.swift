import Foundation
import MergeOrbitCore

// swiftc -parse-as-library -swift-version 5 Packages/MergeOrbitCore/Sources/MergeOrbitCore/*.swift \
//   MergeOrbit/KitchenCatalogBrowser.swift scripts/test_kitchen_catalog_browser.swift -o /tmp/kcb-test
@main
enum KitchenCatalogBrowserTests {
    nonisolated(unsafe) static var failures = 0

    static func check(_ condition: Bool, _ message: @autoclosure () -> String) {
        if !condition { failures += 1; print("FAIL: \(message())") }
    }

    /// 앱 에셋 카탈로그에 같은 이름의 imageset이 있는지 확인한다(저장소 루트 기준, 실행 위치는 ios/).
    static func assetExists(_ name: String) -> Bool {
        let root = ProcessInfo.processInfo.environment["ASSET_ROOT"] ?? "MergeOrbit/Assets.xcassets"
        guard let walker = FileManager.default.enumerator(atPath: root) else { return false }
        return assets(walker).contains(name)
    }

    nonisolated(unsafe) static var cache: Set<String>?
    static func assets(_ walker: FileManager.DirectoryEnumerator) -> Set<String> {
        if let cache { return cache }
        var names = Set<String>()
        for case let path as String in walker where path.hasSuffix(".imageset") {
            names.insert(((path as NSString).lastPathComponent as NSString).deletingPathExtension)
        }
        cache = names
        return names
    }

    static func main() {
        var missingIngredientArt = Set<String>()
        let entries = KitchenCatalogBrowser.entries
        check(entries.count == 306, "합계 306 != \(entries.count)")
        check(entries.count == KitchenCatalog.recipes.count, "recipes 개수")
        let expected: [(KitchenMachine, Int)] = [(.oven, 60), (.pan, 54), (.mixer, 47), (.freezer, 38), (.counter, 107)]
        for (machine, count) in expected {
            check(KitchenCatalogBrowser.count(for: .machine(machine)) == count, "\(machine) 개수")
            check(KitchenCatalogBrowser.filtered(machine: .machine(machine), query: "").count == count, "\(machine) 필터")
        }
        check(KitchenCatalogBrowser.count(for: .all) == 306, "전체 칩")
        check(KitchenCatalogBrowser.count(for: .all) == expected.map(\.1).reduce(0, +), "기기 합 == 전체")
        check(KitchenCatalogMachineFilter.options.count == 6, "칩 수")

        check(Set(entries.map(\.id)).count == 306, "결과 ID 중복")
        let names = Dictionary(grouping: entries, by: \.name).filter { $0.value.count > 1 }
        check(names.isEmpty, "이름 중복 \(names.keys)")
        check(KitchenCatalogBrowser.filtered(machine: .all, query: "").map(\.id) == KitchenCatalog.recipes.map(\.outputID), "순서 보존")

        for (entry, recipe) in zip(entries, KitchenCatalog.recipes) {
            check(entry.id == recipe.outputID && entry.machine == recipe.machine, "매핑 \(recipe.outputID)")
            check(!entry.name.isEmpty && entry.name == recipe.outputName, "이름 \(entry.id): \(entry.name)")
            check(entry.artKey == KitchenCatalogBrowser.artKey(for: entry.id), "artKey \(entry.id)")
            check(assetExists(entry.artKey), "결과 그림 에셋 없음 \(entry.id) -> \(entry.artKey)")
            check(!entry.ingredients.isEmpty, "재료 없음 \(entry.id)")
            check(entry.ingredients.map(\.quantity).reduce(0, +) == recipe.inputIDs.count, "수량 합 \(entry.id)")
            check(Set(entry.ingredients.map(\.id)) == Set(recipe.inputIDs), "재료 종류 \(entry.id)")
            check(entry.ingredients.count == Set(recipe.inputIDs).count, "재료 중복행 \(entry.id)")
            for ing in entry.ingredients {
                check(ing.quantity == recipe.inputIDs.filter { $0 == ing.id }.count, "수량 \(entry.id)/\(ing.id)")
                check(ing.name != ing.id, "재료 이름 미해결 \(entry.id)/\(ing.id)")
                check(KitchenCatalog.displayName(for: ing.id) == ing.name, "재료 이름 원천 \(ing.id)")
                if !assetExists(ing.artKey) { missingIngredientArt.insert(ing.artKey) }
            }
            check(KitchenCatalogBrowser.entry(id: entry.id) == entry, "id 조회 \(entry.id)")
            check(entry.recipeLine.contains(entry.ingredients[0].name), "제작법 \(entry.id)")
            check(KitchenCatalog.recipe(machine: recipe.machine, ingredientIDs: recipe.inputIDs)?.outputID == entry.id,
                  "조합 역조회 \(entry.id)")
        }
        // 현재 조합표에는 중복 재료가 없다. 수량 합산 로직은 합성 조합으로 검증한다(순서 보존).
        let synthetic = KitchenCatalogBrowser.entry(for: KitchenRecipe(.pan, "dish-pan-001", "합성", ["fruit-1", "drink-1", "fruit-1"]))
        check(synthetic.ingredients.map(\.id) == ["fruit-1", "drink-1"] && synthetic.ingredients.map(\.quantity) == [2, 1], "합성 수량")
        check(synthetic.recipeLine.contains("2개"), "합성 제작법 수량")
        // 알려진 공백: 재료 원화가 아직 없는 생산품(다른 담당). 결과물 그림은 전수 필수이고 재료는 보고만 한다.
        print("재료 원화 누락: \(missingIngredientArt.sorted())")

        // 검색: 모든 306종이 자기 이름으로 검색되고, 기기 필터와 무관
        for entry in entries {
            let hit = KitchenCatalogBrowser.filtered(machine: .machine(.mixer), query: entry.name)
            check(hit.contains { $0.id == entry.id }, "이름 검색 \(entry.name)")
            let spaced = KitchenCatalogBrowser.filtered(machine: .all, query: "  " + entry.name.replacingOccurrences(of: " ", with: "") + " ")
            check(spaced.contains { $0.id == entry.id }, "공백 무시 검색 \(entry.name)")
        }
        check(KitchenCatalogBrowser.filtered(machine: .all, query: "없는이름zzz").isEmpty, "빈 결과")
        check(KitchenCatalogBrowser.filtered(machine: .all, query: "   ").count == 306, "공백만 = 전체")
        check(KitchenCatalogBrowser.filtered(machine: .all, query: "abc").count == 2, "ABC 대소문자 무시")
        check(KitchenCatalogBrowser.filtered(machine: .all, query: "주스").allSatisfy { $0.name.contains("주스") }, "부분일치 정확")
        check(KitchenCatalogBrowser.entry(id: "nope") == nil, "없는 ID")

        // 기본 도감 회귀: 기존 61종과 보상 상수가 가공품 도입으로 바뀌지 않았다.
        let basic = ItemChain.catalogChains.flatMap { chain in (1...chain.maximumLevel).map { Item(chain: chain, level: $0) } }
        check(basic.count == 61, "기본 도감 61종 != \(basic.count)")
        let basicEnergy = basic.filter { $0.chain != .starlight }.map(CatalogRewards.itemEnergy)
            .reduce(CatalogRewards.completionEnergy + ItemChain.allCases.count * CatalogRewards.sectionEnergy, +)
        let starEnergy = basic.filter { $0.chain == .starlight }.map(CatalogRewards.itemEnergy)
            .reduce(CatalogRewards.sectionEnergy, +)
        print("basic=\(basic.count) basicEnergy=\(basicEnergy) starlightEnergy=\(starEnergy)")
        let now = Date(timeIntervalSince1970: 0)
        let game = MergeGame.newGame(now: now)
        let before = game.catalogRewards(now: now)
        // 가공품 열람은 MergeGame을 건드리지 않는다: 열람 전후 보상 동일.
        _ = KitchenCatalogBrowser.filtered(machine: .all, query: "주스")
        check(game.catalogRewards(now: now).pendingTotal == before.pendingTotal, "열람이 보상 불변")
        let full = CatalogRewards(discovered: Set(basic), claims: CatalogRewardClaims(), remainingCapacity: 100_000)
        check(full.pendingTotal == basicEnergy + starEnergy, "전체 발견 시 보상 합 \(full.pendingTotal) != \(basicEnergy + starEnergy)")

        print(failures == 0 ? "ALL PASS" : "FAILURES: \(failures)")
        if failures != 0 { exit(1) }
    }
}
