import Foundation
import Testing
@testable import MergeOrbitCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)

private func rich(credits: Int = 0, dark: Int = 0) throws -> MergeGame {
    try edited(MergeGame(energy: Energy(now: start))) { _, station in
        station["credits"] = credits
        station["darkMatter"] = dark
    }
}

private func buy(_ game: inout MergeGame, _ id: String, _ price: StoragePrice) -> CosmeticPurchaseResult {
    game.buyCosmetic(id: id, quoted: price)
}

private func equip(_ game: inout MergeGame, _ id: String) -> Bool {
    game.equipCosmetic(id: id)
}

struct CosmeticTests {
    @Test func startersOwnedAndEquipped() throws {
        let wardrobe = try rich().station.wardrobe
        #expect(wardrobe.owns("outfit-basic"))
        #expect(wardrobe.owns("paint-basic"))
        #expect(wardrobe.equipped(.outfit)?.id == "outfit-basic")
        #expect(wardrobe.equipped(.paint)?.id == "paint-basic")
        #expect(wardrobe.equipped(.board)?.id == "board-basic")
        #expect(wardrobe.equipped(.decor) == nil)
        #expect(!wardrobe.owns("outfit-picnic"))
    }

    @Test func pricesMatchShop() {
        let prices = Dictionary(uniqueKeysWithValues: CosmeticCatalog.all.compactMap { item in item.price.map { (item.id, $0) } })
        #expect(prices == [
            "outfit-picnic": .darkMatter(300), "paint-picnic": .darkMatter(150),
            "board-ice": .darkMatter(150), "board-mushroom": .darkMatter(150),
            "decor-lantern": .credits(1_500), "decor-pot": .credits(500), "decor-flag": .darkMatter(30)
        ])
    }

    @Test func buyWithDarkMatterThenEquip() throws {
        var game = try rich(dark: 320)
        let outfit = try #require(CosmeticCatalog.item("outfit-picnic"))
        #expect(game.station.canBuy(outfit))
        #expect(buy(&game, outfit.id, .darkMatter(300)) == .purchased)
        #expect(game.station.darkMatter == 20)
        #expect(game.station.wardrobe.owns(outfit.id))
        // 사도 바로 착용하지는 않는다
        #expect(game.station.wardrobe.equipped(.outfit)?.id == "outfit-basic")
        #expect(equip(&game, outfit.id))
        #expect(game.station.wardrobe.isEquipped(outfit.id))
        #expect(buy(&game, outfit.id, .darkMatter(300)) == .alreadyOwned)
        #expect(game.station.darkMatter == 20)
        #expect(equip(&game, "outfit-basic"))
        #expect(game.station.wardrobe.equipped(.outfit)?.id == "outfit-basic")
    }

    @Test func buyDecorWithCredits() throws {
        var game = try rich(credits: 600)
        #expect(buy(&game, "decor-pot", .credits(500)) == .purchased)
        #expect(game.station.credits == 100)
        #expect(!equip(&game, "decor-pot"))
    }

    @Test func notEnoughLeavesBalances() throws {
        var game = try rich(credits: 10_000, dark: 299)
        let outfit = try #require(CosmeticCatalog.item("outfit-picnic"))
        #expect(!game.station.canBuy(outfit))
        #expect(buy(&game, outfit.id, .darkMatter(300)) == .notEnough)
        #expect(game.station.darkMatter == 299)
        #expect(game.station.credits == 10_000)
        #expect(!equip(&game, outfit.id))
    }

    @Test func unsellableAndStaleQuotesRejected() throws {
        var game = try rich(credits: 10_000, dark: 1_000)
        #expect(buy(&game, "outfit-winter", .darkMatter(300)) == .notForSale)
        #expect(buy(&game, "decor-picnic", .darkMatter(0)) == .notForSale)
        #expect(buy(&game, "outfit-basic", .darkMatter(0)) == .notForSale)
        #expect(buy(&game, "paint-picnic", .darkMatter(100)) == .priceChanged)
        #expect(buy(&game, "paint-picnic", .credits(150)) == .priceChanged)
        #expect(game.station.darkMatter == 1_000)
    }

    @Test func wardrobeSurvivesSaveAndLegacySaveHasStarters() throws {
        var game = try rich(dark: 500)
        _ = game.buyCosmetic(id: "paint-picnic", quoted: .darkMatter(150))
        _ = game.equipCosmetic(id: "paint-picnic")
        let loaded = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(loaded.station.wardrobe.equipped(.paint)?.id == "paint-picnic")

        let legacy = try edited(game) { _, station in station.removeValue(forKey: "wardrobeState") }
        #expect(legacy.station.wardrobe.equipped(.paint)?.id == "paint-basic")
        #expect(legacy.station.wardrobe.ownedItems.map(\.id) == ["outfit-basic", "paint-basic", "board-basic"])
    }
}
