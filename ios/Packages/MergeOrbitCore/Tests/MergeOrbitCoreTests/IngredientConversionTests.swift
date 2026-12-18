import Testing
@testable import MergeOrbitCore

struct IngredientConversionTests {
    @Test func doubleTouchConvertsFiveIngredients() {
        let expected: [(String, ConvertedIngredient)] = [
            ("drink-3", .whippedCream), ("hydrofarm-2", .beetSprout), ("vegetable-2", .beetSprout),
            ("meat-3", .groundBeef), ("vegetable-5", .cornKernels), ("fruit-3", .appleSlices),
        ]
        for (key, result) in expected {
            #expect(IngredientConversion.doubleTouch(assetName: key) == result)
        }
    }

    @Test func resultKeysAreStable() {
        #expect(ConvertedIngredient.allCases.map(\.rawValue) == [
            "whipped-cream", "beet-sprout", "ground-beef", "corn-kernels", "apple-slices",
            "fresh-cream", "cheese", "butter", "beet",
        ])
    }

    @Test func legacyAndUnrelatedKeysDoNotConvert() {
        for key in ["comet-tank-3", "hydrofarm-5", "hydrofarm-1", "vegetable-1", "drink-2", "meat-2",
                    "fruit-4", "", "Drink-3", " drink-3", "drink-3 ", "base-hydrofarm"] {
            #expect(IngredientConversion.doubleTouch(assetName: key) == nil)
            #expect(!IngredientConversion.hasDoubleTouch(assetName: key))
        }
    }

    @Test func mergeProducesFourResults() {
        #expect(IngredientConversion.merge(.whippedCream, .whippedCream) == .freshCream)
        #expect(IngredientConversion.merge(.freshCream, .freshCream) == .cheese)
        #expect(IngredientConversion.merge(.cheese, .cheese) == .butter)
        #expect(IngredientConversion.merge(.beetSprout, .beetSprout) == .beet)
        #expect(ConvertedIngredient.allCases.compactMap(\.merged).count == 4)
    }

    @Test func mergeRejectsMixedAndTerminalIngredients() {
        #expect(IngredientConversion.merge(.whippedCream, .freshCream) == nil)
        #expect(IngredientConversion.merge(.beetSprout, .whippedCream) == nil)
        for terminal in [ConvertedIngredient.groundBeef, .cornKernels, .appleSlices, .butter, .beet] {
            #expect(IngredientConversion.merge(terminal, terminal) == nil)
        }
    }

    @Test func badgeKeysMatchDoubleTouchKeys() {
        #expect(IngredientConversion.badgeAssetNames ==
            ["drink-3", "hydrofarm-2", "vegetable-2", "meat-3", "vegetable-5", "fruit-3"])
        for key in IngredientConversion.badgeAssetNames {
            #expect(IngredientConversion.hasDoubleTouch(assetName: key))
        }
        #expect(!IngredientConversion.badgeAssetNames.contains("comet-tank-3"))
        #expect(!IngredientConversion.badgeAssetNames.contains("hydrofarm-5"))
    }

    @Test func sproutOldAndNewKeysShareIngredient() {
        #expect(DoubleTouchIngredient(assetName: "hydrofarm-2") == DoubleTouchIngredient(assetName: "vegetable-2"))
        #expect(DoubleTouchIngredient(assetName: "hydrofarm-2") == .sprout)
    }
}
