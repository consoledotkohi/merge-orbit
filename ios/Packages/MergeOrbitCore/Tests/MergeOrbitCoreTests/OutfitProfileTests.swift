import Foundation
import Testing
@testable import MergeOrbitCore

struct OutfitProfileTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    @Test func confirmedPurchaseUnlocksWithoutChangingEquippedOutfitOrPortrait() throws {
        let outfit = try #require(CosmeticCatalog.item("outfit-picnic"))
        let portrait = ProfilePortrait.outfit(outfit)
        var game = try edited(MergeGame(energy: Energy(now: now))) { _, station in
            station["darkMatter"] = 300
        }
        // Reading the shop preview or leaving confirmation does not buy the outfit.
        #expect(game.station.canBuy(outfit))
        let selectedBeforePurchase = game.selectProfilePortrait(portrait)
        #expect(!selectedBeforePurchase)
        let staleQuote = game.buyCosmetic(id: outfit.id, quoted: .darkMatter(299))
        #expect(staleQuote == .priceChanged)
        #expect(!game.station.canSelectProfilePortrait(portrait))
        let purchase = game.buyCosmetic(id: outfit.id, quoted: .darkMatter(300))
        #expect(purchase == .purchased)
        #expect(game.station.profilePortrait == .yuri)
        let selected = game.selectProfilePortrait(portrait)
        #expect(selected)
        #expect(game.station.wardrobe.equipped(.outfit)?.id == "outfit-basic")
        let equippedOutfit = game.equipCosmetic(id: outfit.id)
        #expect(equippedOutfit)
        let equippedBasic = game.equipCosmetic(id: "outfit-basic")
        #expect(equippedBasic)
        #expect(game.station.profilePortrait == portrait)
        #expect(try edited(game) { _, _ in }.station.profilePortrait == portrait)
    }

    @Test func insufficientFundsKeepPortraitLocked() throws {
        let outfit = try #require(CosmeticCatalog.item("outfit-picnic"))
        var game = try edited(MergeGame(energy: Energy(now: now))) { _, station in
            station["darkMatter"] = 299
        }
        let purchase = game.buyCosmetic(id: outfit.id, quoted: .darkMatter(300))
        #expect(purchase == .notEnough)
        let selected = game.selectProfilePortrait(.outfit(outfit))
        #expect(!selected)
    }

    @Test func olderOwnershipAndSeasonGrantsUseTheSameUnlockRule() throws {
        let winter = try #require(CosmeticCatalog.item("outfit-winter"))
        let blossom = try #require(CosmeticCatalog.item("outfit-blossom"))
        let basic = try #require(CosmeticCatalog.item("outfit-basic"))
        let paint = try #require(CosmeticCatalog.item("paint-basic"))
        let game = try edited(MergeGame(energy: Energy(now: now))) { _, station in
            station.removeValue(forKey: "profilePortraitID")
            station["wardrobeState"] = ["owned": [winter.id], "equipped": [:]]
        }
        var station = game.station
        #expect(station.profilePortrait == .yuri)
        #expect(station.canSelectProfilePortrait(.outfit(winter)))
        let selectedBasic = station.selectProfilePortrait(.outfit(basic))
        #expect(!selectedBasic)
        let selectedPaint = station.selectProfilePortrait(.outfit(paint))
        #expect(!selectedPaint)
        #expect(!station.canSelectProfilePortrait(.outfit(blossom)))
        #expect(!ProfilePortrait.all.contains(.outfit(basic)))
        // Season claims use this ownership grant.
        station.grantCosmetic(blossom.id)
        let selectedSeasonOutfit = station.selectProfilePortrait(.outfit(blossom))
        #expect(selectedSeasonOutfit)
    }

    @Test func anInvalidUnownedSavedSelectionStaysClearedAfterUnlock() throws {
        let outfit = try #require(CosmeticCatalog.item("outfit-winter"))
        let restored = try edited(MergeGame(energy: Energy(now: now))) { _, station in
            station["profilePortraitID"] = outfit.id
        }
        var station = restored.station
        #expect(station.profilePortrait == .yuri)
        station.grantCosmetic(outfit.id)
        #expect(station.profilePortrait == .yuri)
        let selectedAfterGrant = station.selectProfilePortrait(.outfit(outfit))
        #expect(selectedAfterGrant)
    }
}
