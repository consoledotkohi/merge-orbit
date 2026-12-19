import Foundation
import Testing
@testable import MergeOrbitCore

struct KitchenCatalogTests {
    private static let productionPrefixes = [
        "poultry", "meat", "vegetable", "fruit", "drink", "icecream", "mushroom",
        "dumpling", "dough", "noodle", "cargo-dock", "plasma", "relic",
    ]

    private static let baseIDs: Set<String> = Set(productionPrefixes.flatMap { prefix in
        (1...12).map { "\(prefix)-\($0)" }
    })

    private static let intermediateIDs: Set<String> = Set(ConvertedIngredient.allCases.map(\.rawValue))

    private var recipes: [KitchenRecipe] { KitchenCatalog.recipes }

    @Test func totalsAndMachineCounts() {
        #expect(recipes.count == 306)
        #expect(KitchenCatalog.recipes(for: .mixer).count == 47)
        #expect(KitchenCatalog.recipes(for: .oven).count == 60)
        #expect(KitchenCatalog.recipes(for: .freezer).count == 38)
        #expect(KitchenCatalog.recipes(for: .pan).count == 54)
        #expect(KitchenCatalog.recipes(for: .counter).count == 107)
    }

    @Test func ingredientKindCounts() {
        var counts: [Int: Int] = [:]
        for recipe in recipes { counts[recipe.inputIDs.count, default: 0] += 1 }
        #expect(counts == [1: 101, 2: 146, 3: 52, 4: 7])
    }

    @Test func noDuplicateRecipesOrOutputs() {
        let keys = recipes.map { KitchenCatalog.Key(machine: $0.machine, ingredientIDs: $0.inputIDs) }
        #expect(Set(keys).count == recipes.count)
        #expect(Set(recipes.map(\.outputID)).count == recipes.count)
        #expect(Set(recipes.map(\.outputName)).count == recipes.count)
    }

    @Test func outputIDsDoNotCollideWithIngredientIDs() {
        let reserved = Self.baseIDs.union(Self.intermediateIDs)
        for recipe in recipes where reserved.contains(recipe.outputID) {
            #expect(recipe.outputID == "mushroom-6")
        }
    }

    @Test func everyInputResolvesToKnownItem() {
        let outputs = Set(recipes.map(\.outputID))
        let known = Self.baseIDs.union(Self.intermediateIDs).union(outputs)
        for recipe in recipes {
            #expect((1...4).contains(recipe.inputIDs.count), "\(recipe.outputID)")
            for id in recipe.inputIDs {
                #expect(known.contains(id), "\(recipe.outputID) 재료 \(id)")
                #expect(KitchenCatalog.displayName(for: id) != nil, "이름 누락 \(id)")
            }
            #expect(KitchenCatalog.displayName(for: recipe.outputID) == recipe.outputName)
        }
    }

    @Test func productionCatalogCoversAllBaseIngredients() {
        for id in Self.baseIDs {
            #expect(ProductionCatalog.namesByID[id] != nil, "기본 이름 누락 \(id)")
        }
    }

    @Test func lookupIgnoresOrderAndPreservesQuantity() {
        for recipe in recipes {
            let forward = KitchenCatalog.recipe(machine: recipe.machine, ingredientIDs: recipe.inputIDs)
            let backward = KitchenCatalog.recipe(machine: recipe.machine, ingredientIDs: Array(recipe.inputIDs.reversed()))
            #expect(forward == recipe)
            #expect(backward == recipe)
            // 수량이 달라지면 같은 조합이 아니다.
            let doubled = recipe.inputIDs + [recipe.inputIDs[0]]
            #expect(KitchenCatalog.recipe(machine: recipe.machine, ingredientIDs: doubled)?.outputID != recipe.outputID)
        }
    }

    @Test func lookupRejectsWrongMachineEmptyAndTooMany() {
        #expect(KitchenCatalog.recipe(machine: .mixer, ingredientIDs: []) == nil)
        #expect(KitchenCatalog.recipe(machine: .oven, ingredientIDs: ["fruit-1"]) == nil)
        #expect(KitchenCatalog.recipe(machine: .mixer, ingredientIDs: ["fruit-1", "fruit-1"]) == nil)
        let five = ["fruit-1", "fruit-2", "fruit-3", "fruit-4", "fruit-5"]
        #expect(KitchenCatalog.recipe(machine: .counter, ingredientIDs: five) == nil)
    }

    @Test func sameIngredientsOnDifferentMachinesStayDistinct() {
        #expect(KitchenCatalog.recipe(machine: .oven, ingredientIDs: ["vegetable-4"])?.outputName == "별 토마토 구이")
        #expect(KitchenCatalog.recipe(machine: .mixer, ingredientIDs: ["vegetable-4"])?.outputName == "토마토 주스")
        #expect(KitchenCatalog.recipe(machine: .oven, ingredientIDs: ["vegetable-5"])?.outputName == "황금 옥수수 구이")
        #expect(KitchenCatalog.recipe(machine: .pan, ingredientIDs: ["vegetable-5"])?.outputName == "팝콘")
    }

    private func bakedID(_ doughID: String) -> String? {
        let baked = KitchenCatalog.recipe(machine: .oven, ingredientIDs: [doughID])
        #expect(baked != nil, "오븐 조회 실패 \(doughID)")
        return baked?.outputID
    }

    @Test func intermediateIngredientsAreWired() {
        let bread = bakedID("dough-2")
        let croissant = bakedID("dough-6")
        #expect(bread == "dish-oven-002")
        #expect(croissant == "dish-oven-006")
        guard let bread, let croissant else { return }

        let expected: [(KitchenMachine, [String], String)] = [
            (.mixer, ["fruit-3", "vegetable-7", "beet"], "ABC 주스"),
            (.oven, ["dough-6", "apple-slices"], "애플파이"),
            (.oven, ["corn-kernels", "cheese"], "콘치즈"),
            (.pan, ["corn-kernels", "butter"], "버터 팝콘"),
            (.counter, [bread, "fresh-cream", "fruit-1"], "딸기 샌드"),
            (.counter, [croissant, "whipped-cream", "fruit-2"], "복숭아 크루아상"),
        ]
        for (machine, ids, name) in expected {
            #expect(KitchenCatalog.recipe(machine: machine, ingredientIDs: ids)?.outputName == name, "\(name)")
        }
        // 생반죽은 조리대 조합에 쓸 수 없다.
        #expect(KitchenCatalog.recipe(machine: .counter, ingredientIDs: ["dough-2", "fresh-cream", "fruit-1"]) == nil)
        #expect(KitchenCatalog.recipe(machine: .counter, ingredientIDs: ["dough-6", "whipped-cream", "fruit-2"]) == nil)
        let used = Set(recipes.flatMap(\.inputIDs))
        for id in ["fresh-cream", "cheese", "butter", "beet", "ground-beef", "corn-kernels", "apple-slices"] {
            #expect(used.contains(id), "\(id) 미사용")
        }
        for id in Self.intermediateIDs {
            #expect(KitchenCatalog.intermediateNames[id] != nil)
        }
    }

    @Test func intermediateIDsMatchRequiredSet() {
        #expect(Self.intermediateIDs == [
            "whipped-cream", "fresh-cream", "cheese", "butter", "beet-sprout",
            "beet", "ground-beef", "corn-kernels", "apple-slices",
        ])
    }

    @Test func idsWithSeparatorsDoNotCollide() {
        let joined = KitchenCatalog.Key(machine: .mixer, ingredientIDs: ["a,b"])
        let split = KitchenCatalog.Key(machine: .mixer, ingredientIDs: ["a", "b"])
        #expect(joined != split)
        #expect(KitchenCatalog.recipe(machine: .mixer, ingredientIDs: ["fruit-1,drink-1"]) == nil)
    }

    @Test func mushroomSoupKeepsChainID() {
        let soup = KitchenCatalog.recipe(machine: .mixer, ingredientIDs: ["mushroom-5", "drink-3"])
        #expect(soup?.outputID == "mushroom-6")
        #expect(soup?.outputName == "버섯 수프")
        // 버섯 수프를 재료로 쓰는 조합도 같은 ID를 쓴다.
        let baguette = bakedID("dough-4")
        #expect(baguette == "dish-oven-004")
        let set = KitchenCatalog.recipe(machine: .counter, ingredientIDs: ["mushroom-6", baguette ?? ""])
        #expect(set?.outputName == "버섯 수프 세트")
        // 생반죽(바게트 반죽)은 거부한다.
        #expect(KitchenCatalog.recipe(machine: .counter, ingredientIDs: ["mushroom-6", "dough-4"]) == nil)
    }

    @Test func existingProcessedItemsKeepRawValues() {
        #expect(ProcessedItem.allCases.count == 8)
        for item in ProcessedItem.allCases {
            let recipe = KitchenCatalog.recipe(forOutputID: item.rawValue)
            #expect(recipe != nil, "\(item.rawValue)")
            #expect(recipe?.outputName == item.displayName)
            #expect(recipe?.machine == Self.kitchenMachine(of: item))
            let legacy = item.ingredients.compactMap { ProductionCatalog.id(forLegacy: $0) }
            #expect(legacy.count == item.ingredients.count)
            #expect(Set(legacy) == Set(recipe?.inputIDs ?? []))
            #expect(KitchenCatalog.recipe(machine: Self.kitchenMachine(of: item), ingredientIDs: Array(legacy.reversed())) == recipe)
        }
    }

    private static func kitchenMachine(of item: ProcessedItem) -> KitchenMachine {
        switch item.machine {
        case .mixer: .mixer
        case .oven: .oven
        case .freezer: .freezer
        case .pan: .pan
        case .counter: .counter
        }
    }
}
