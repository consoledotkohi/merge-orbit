import Foundation
import Testing
@testable import MergeOrbitCore

/// 제분소 지급(mill.patch) 이후, 만석 저장에서 생성기 지급과 특수 보상이 동시에 대기하는 경계를 검증한다.
struct MillPendingSpecialsTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let positions = [
        BoardPosition(column: 0, row: 0), BoardPosition(column: 1, row: 0),
        BoardPosition(column: 2, row: 0), BoardPosition(column: 3, row: 0),
        BoardPosition(column: 0, row: 1), BoardPosition(column: 1, row: 1),
        BoardPosition(column: 2, row: 1),
    ]

    /// 저장 순서가 곧 배치 순서다. 별빛 렌즈는 허용 플래그가 있을 때만 놓이므로 마지막에 둔다.
    private let specials = [
        SpecialGenerator(kind: .crate, level: 1),
        SpecialGenerator(kind: .capsule, level: 1),
        SpecialGenerator(kind: .starlightLens, level: 1),
    ]

    private func savedGame(board: Board, pending: [SpecialGenerator]) throws -> MergeGame {
        let original = MergeGame(board: board, energy: Energy(current: 100, now: now), chapter: 4)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        var station = try #require(json["station"] as? [String: Any])
        let stages = [21, 23, 31, Building.garden].map { (String($0), 3) }
        station["construction"] = ["stages": Dictionary(uniqueKeysWithValues: stages)]
        station["credits"] = 100_000
        json["station"] = station
        json["pendingSpecials"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pending))
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func reload(_ game: MergeGame) throws -> MergeGame {
        var reloaded = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        reloaded.resume(now: now)
        return reloaded
    }

    private func count(_ cell: Cell, in game: MergeGame) -> Int {
        BoardLayout.allPositions.filter { game.board[$0] == cell }.count
    }

    private func specialCount(in game: MergeGame) -> Int {
        BoardLayout.allPositions.filter {
            if case .special = game.board[$0] { true } else { false }
        }.count
    }

    @Test func fullSaveKeepsProducersAndPendingSpecialsInOrderAcrossEveryReload() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        let item = Item(chain: .miner, level: 1)
        for position in positions { board[position] = .item(item) }
        var game = try savedGame(board: board, pending: specials)
        game = try reload(game)
        #expect(game.board == board)
        #expect(game.pendingSpecials == specials)
        #expect(game.isMillPending)
        #expect(game.pendingGeneratorChains == [.sporeFarm, .cargoDock])
        // 복원 직후에는 칸이 없으므로 같은 호출을 반복해도 아무것도 놓이지 않는다.
        #expect(game.placePendingSpecials(allowStarlightLens: true).isEmpty)
        #expect(game.board == board)

        let grants: [Cell] = [
            .generator(Generator(chain: .sporeFarm)), .generator(Generator(chain: .cargoDock)), .ranch, .mill,
        ]
        let credits = game.station.credits
        for (index, position) in positions.enumerated() {
            let outcome70 = game.sell(at: position, expected: .item(item))
            try #require(outcome70)
            #expect(game.station.credits == credits + index + 1)
            if index < grants.count {
                // 같은 판매에서 생성기가 기존 우선순위로 먼저 칸을 차지하고 특수 보상은 기다린다.
                board[position] = grants[index]
                #expect(game.board == board)
                #expect(game.pendingSpecials == specials)
                #expect(game.placePendingSpecials(allowStarlightLens: true).isEmpty)
            } else {
                let next = index - grants.count
                #expect(game.board[position] == .empty)
                #expect(game.pendingSpecials == Array(specials[next...]))
                if specials[next].kind == .starlightLens {
                    // GameStore.save의 허용 플래그 없이 렌즈가 칸을 쓰면 안 된다.
                    #expect(game.placePendingSpecials().isEmpty)
                    #expect(game.board[position] == .empty)
                    #expect(game.pendingSpecials == [specials[next]])
                }
                #expect(game.placePendingSpecials(allowStarlightLens: true) == [position])
                board[position] = .special(specials[next])
                #expect(game.board == board)
                #expect(game.pendingSpecials == Array(specials[(next + 1)...]))
            }
            for _ in 0..<2 {
                game = try reload(game)
                #expect(game.board == board)
                #expect(game.pendingSpecials == Array(specials.dropFirst(max(0, index + 1 - grants.count))))
                #expect(game.station.credits == credits + index + 1)
                #expect(game.isRanchPending == (index < 2))
                #expect(game.isMillPending == (index < 3))
            }
            #expect(specialCount(in: game) + game.pendingSpecials.count == specials.count)
            #expect(count(.mill, in: game) == (index < 3 ? 0 : 1))
            #expect(count(.ranch, in: game) == (index < 2 ? 0 : 1))
        }

        #expect(game.pendingSpecials.isEmpty)
        #expect(game.pendingGeneratorChains.isEmpty)
        #expect(game.placePendingSpecials(allowStarlightLens: true).isEmpty)
        #expect(count(.generator(Generator(chain: .sporeFarm)), in: game) == 1)
        #expect(count(.generator(Generator(chain: .cargoDock)), in: game) == 1)
        #expect(positions.compactMap { game.board[$0] } == grants + specials.map { Cell.special($0) })
        #expect(game.board.emptyCount == 0)
        #expect(try reload(game).board == game.board)
    }
}
