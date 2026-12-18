import Foundation
import Testing
@testable import MergeOrbitCore

struct ItemChainBoundaryTests {
    @Test func maximumLevelMatchesCatalogNames() {
        for chain in ItemChain.catalogChains {
            #expect(chain.maximumLevel == chain.itemNames.count)
            for level in 1...chain.maximumLevel {
                #expect(!Item(chain: chain, level: level).name.isEmpty)
            }
        }
    }

    @Test func publicMaxLevelIsLargestRegularChain() {
        #expect(ItemChain.maxLevel == ItemChain.allCases.map(\.maximumLevel).max())
        #expect(!ItemChain.allCases.contains(.starlight))
    }

    @Test func lastLevelDoesNotMerge() {
        for chain in ItemChain.catalogChains {
            let last = Item(chain: chain, level: chain.maximumLevel)
            #expect(last.isMaxLevel)
            #expect(last.merged == nil)
            if chain.maximumLevel > 1 {
                let previous = Item(chain: chain, level: chain.maximumLevel - 1)
                #expect(!previous.isMaxLevel)
                #expect(previous.merged == last)
            }
        }
    }

    @Test func starlightStaysFive() {
        #expect(ItemChain.starlight.maximumLevel == 5)
        #expect(Item.lighthouseEmber == Item(chain: .starlight, level: 5))
        #expect(Item.lighthouseEmber.name == "등대의 불씨")
    }

    @Test func existingSaveRoundTrips() throws {
        let json = #"{"chain":"miner","level":8}"#
        let item = try JSONDecoder().decode(Item.self, from: Data(json.utf8))
        #expect(item == Item(chain: .miner, level: 8))
        let encoded = try JSONEncoder().encode(item)
        #expect(try JSONDecoder().decode(Item.self, from: encoded) == item)

        var board = Board()
        board[BoardPosition(column: 0, row: 0)] = .item(Item(chain: .starlight, level: 5))
        let game = MergeGame(board: board, energy: Energy(now: Date(timeIntervalSince1970: 1_780_000_000)))
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(restored.board == board)
    }
}
