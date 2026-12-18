import Foundation
import Testing
@testable import MergeOrbitCore

struct InvalidItemLevelDecodingTests {
    private func itemJSON(_ chain: String, _ level: String) -> Data {
        Data(#"{"chain":"\#(chain)","level":\#(level)}"#.utf8)
    }

    private func decodeItem(_ chain: ItemChain, _ level: Int) throws -> Item {
        try JSONDecoder().decode(Item.self, from: itemJSON(chain.rawValue, "\(level)"))
    }

    @Test func everyValidItemRoundTripsWithOriginalKeys() throws {
        for chain in ItemChain.catalogChains {
            for level in 1...chain.maximumLevel {
                let item = Item(chain: chain, level: level)
                let data = try JSONEncoder().encode(item)
                let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
                #expect(Set(object.keys) == ["chain", "level"])
                #expect(object["chain"] as? String == chain.rawValue)
                #expect(object["level"] as? Int == level)
                #expect(try JSONDecoder().decode(Item.self, from: data) == item)
                #expect(!item.name.isEmpty)
            }
        }
    }

    @Test func starlightAcceptsLevelFiveAndLighthouseEmberDecodes() throws {
        #expect(ItemChain.starlight.maximumLevel == 5)
        #expect(try decodeItem(.starlight, 5) == .lighthouseEmber)
        #expect(throws: DecodingError.self) { try decodeItem(.starlight, 6) }
    }

    @Test func outOfRangeItemLevelsAreRejected() {
        for chain in ItemChain.catalogChains {
            for level in [Int.min, -1, 0, chain.maximumLevel + 1, 99, Int.max] {
                #expect(throws: DecodingError.self) { try decodeItem(chain, level) }
            }
        }
    }

    @Test func malformedItemPayloadsAreRejected() {
        let bad = [#"{"chain":"miner"}"#, #"{"level":1}"#, #"{"chain":"nope","level":1}"#,
                   #"{"chain":"miner","level":"1"}"#, #"{"chain":"miner","level":1.5}"#,
                   #"{"chain":"miner","level":99999999999999999999}"#]
        for json in bad {
            #expect(throws: DecodingError.self) { try JSONDecoder().decode(Item.self, from: Data(json.utf8)) }
        }
    }

    @Test func containersRejectOneInvalidItem() throws {
        let valid = #"{"chain":"miner","level":1}"#
        let invalid = #"{"chain":"miner","level":0}"#
        #expect(try JSONDecoder().decode([Item].self, from: Data("[\(valid)]".utf8)).count == 1)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([Item].self, from: Data("[\(valid),\(invalid)]".utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Set<Item>.self, from: Data("[\(invalid)]".utf8)) }
    }

    @Test func legacyKeyOrderAndExtraKeysStillDecode() throws {
        let item = try JSONDecoder().decode(Item.self, from: Data(#"{"level":3,"chain":"comet-tank","extra":true}"#.utf8))
        #expect(item == Item(chain: .cometTank, level: 3))
        let generator = try JSONDecoder().decode(Generator.self, from: Data(#"{"level":2,"chain":"relic"}"#.utf8))
        #expect(generator == Generator(chain: .relic, level: 2))
    }

    @Test func generatorBoundariesRoundTripAndInvalidLevelsAreRejected() throws {
        for chain in ItemChain.allCases {
            for level in 1...Generator.maxLevel {
                let generator = Generator(chain: chain, level: level)
                let data = try JSONEncoder().encode(generator)
                #expect(try JSONDecoder().decode(Generator.self, from: data) == generator)
            }
            for level in [Int.min, -1, 0, Generator.maxLevel + 1, Int.max] {
                #expect(throws: DecodingError.self) {
                    try JSONDecoder().decode(Generator.self, from: itemJSON(chain.rawValue, "\(level)"))
                }
            }
        }
    }

    @Test func gameWithInvalidBoardOrStorageItemIsRejectedWithoutTouchingSaves() throws {
        let data = try JSONEncoder().encode(MergeGame.newGame(now: Date(timeIntervalSince1970: 1_700_000_000)))
        var text = try #require(String(data: data, encoding: .utf8))
        #expect(try JSONDecoder().decode(MergeGame.self, from: Data(text.utf8)).storage.isEmpty)
        #expect(text.contains(#""storage":[]"#))
        text = text.replacingOccurrences(of: #""storage":[]"#, with: #""storage":[{"chain":"miner","level":0}]"#)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(MergeGame.self, from: Data(text.utf8)) }
    }
}
