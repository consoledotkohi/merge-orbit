import Foundation
import Testing
@testable import MergeOrbitCore

private struct HydroBoardMix: RandomNumberGenerator {
    var state: UInt64
    private(set) var draws = 0
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        draws += 1
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private let generatorPosition = BoardPosition(column: 3, row: 4)

private func makeBoard(_ chain: ItemChain, extra: (inout Board) -> Void = { _ in }) -> Board {
    var board = Board()
    board[generatorPosition] = .generator(Generator(chain: chain))
    extra(&board)
    return board
}

/// 저장 형식을 바꾸지 않고, 첫 주문 묶음을 마친 상태(두 번째 묶음)를 저장 왕복으로 만든다.
private func laterBatchGame(_ board: Board, energy: Energy = Energy(now: t0)) throws -> MergeGame {
    let game = MergeGame(board: board, energy: energy)
    var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
    var station = try #require(json["station"] as? [String: Any])
    station["lastCompletedOrderBatch"] = ["number": 1, "total": 5, "earnedCredits": 0, "bonusCredits": 1]
    json["station"] = station
    let restored = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(restored.station.orderBatch.number == 2)
    return restored
}

/// 게임이 쓰는 난수 순서(추가 단계 판정 → 계열 선택)를 그대로 따라 한 기대값.
private func expectedLaterProduction(seed: UInt64) -> (result: HydroFarmProduction.Result, draws: Int) {
    var probe = HydroBoardMix(seed: seed)
    let bonus = Double.random(in: 0..<1, using: &probe) < 0.10
    let result = HydroFarmProduction.produce(stage: bonus ? 2 : 1, isFirstBatch: false, using: &probe)!
    return (result, probe.draws)
}

struct HydroFarmBoardTests {
    @Test func firstBatchMatchesLegacyTapExactly() {
        for seed in UInt64(0)..<20 {
            var legacy = MergeGame(board: makeBoard(.hydrofarm), energy: Energy(now: t0))
            var cell = legacy
            var legacyRng = HydroBoardMix(seed: seed)
            var cellRng = HydroBoardMix(seed: seed)
            let old = legacy.tapGenerator(at: generatorPosition, now: t0, using: &legacyRng)
            let new = cell.tapGeneratorCell(at: generatorPosition, now: t0, using: &cellRng)
            guard case .produced(let item, let oldAt) = old else { Issue.record("생산돼야 함"); return }
            #expect(new == .produced(.item(item), at: oldAt))
            #expect(cell.board == legacy.board)
            #expect(cell.discovered == legacy.discovered)
            #expect(cell.energy == legacy.energy)
            #expect(cellRng.draws == legacyRng.draws)
        }
    }

    @Test func nonHydroFarmGeneratorsMatchLegacyEvenInLaterBatches() throws {
        for seed in UInt64(0)..<20 {
            var legacy = try laterBatchGame(makeBoard(.miner))
            var cell = legacy
            var legacyRng = HydroBoardMix(seed: seed)
            var cellRng = HydroBoardMix(seed: seed)
            let old = legacy.tapGenerator(at: generatorPosition, now: t0, using: &legacyRng)
            let new = cell.tapGeneratorCell(at: generatorPosition, now: t0, using: &cellRng)
            guard case .produced(let item, let oldAt) = old else { Issue.record("생산돼야 함"); return }
            #expect(new == .produced(.item(item), at: oldAt))
            #expect(cell.board == legacy.board)
            #expect(cellRng.draws == legacyRng.draws)
        }
    }

    @Test func legacyTapGeneratorIgnoresHydroFarmLinesInLaterBatches() throws {
        for seed in UInt64(0)..<20 {
            var game = try laterBatchGame(makeBoard(.hydrofarm))
            var rng = HydroBoardMix(seed: seed)
            guard case .produced(let item, _) = game.tapGenerator(at: generatorPosition, now: t0, using: &rng) else {
                Issue.record("생산돼야 함"); return
            }
            #expect(item.chain == .hydrofarm)
            #expect(rng.draws == 1)
        }
    }

    @Test func laterBatchUsesHydroFarmProductionWithBothLines() throws {
        var lines: Set<ProductionLine> = []
        for seed in UInt64(0)..<60 {
            var game = try laterBatchGame(makeBoard(.hydrofarm))
            var rng = HydroBoardMix(seed: seed)
            let expected = expectedLaterProduction(seed: seed)
            let result = game.tapGeneratorCell(at: generatorPosition, now: t0, using: &rng)
            guard case .produced(let cell, let target) = result else { Issue.record("생산돼야 함"); return }
            #expect(cell == expected.result.cell)
            #expect(game.board[target] == cell)
            #expect(rng.draws == expected.draws)
            #expect(game.energy.current == 99)
            lines.insert(expected.result.line)
        }
        #expect(lines == [.vegetable, .fruit])
    }

    @Test func discoveredOnlyRecordsLegacyItems() throws {
        for seed in UInt64(0)..<60 {
            var game = try laterBatchGame(makeBoard(.hydrofarm))
            var rng = HydroBoardMix(seed: seed)
            guard case .produced(let cell, _) = game.tapGeneratorCell(at: generatorPosition, now: t0, using: &rng) else {
                Issue.record("생산돼야 함"); return
            }
            if case .item(let item) = cell {
                #expect(game.discovered == [item])
            } else {
                #expect(game.discovered.isEmpty)
            }
        }
    }

    @Test func prefersEmptyCellNextToSameCell() throws {
        let seed: UInt64 = 5
        let expected = expectedLaterProduction(seed: seed).result.cell
        let anchor = BoardPosition(column: 0, row: 0)
        var game = try laterBatchGame(makeBoard(.hydrofarm) { $0[anchor] = expected })
        var rng = HydroBoardMix(seed: seed)
        guard case .produced(let cell, let target) = game.tapGeneratorCell(at: generatorPosition, now: t0, using: &rng) else {
            Issue.record("생산돼야 함"); return
        }
        #expect(cell == expected)
        #expect(Board.neighbors(of: anchor).contains(target))
    }

    @Test func tutorialDropsStillSkipBonusRolls() {
        // 새 게임(첫 묶음)의 수경 농장은 처음 4회 동안 난수를 쓰지 않는다.
        var game = MergeGame.newGame(now: t0)
        let farm = BoardPosition(column: 4, row: 7)
        var rng = HydroBoardMix(seed: 9)
        for _ in 0..<4 {
            guard case .produced(.item(let item), _) = game.tapGeneratorCell(at: farm, now: t0, using: &rng) else {
                Issue.record("생산돼야 함"); return
            }
            #expect(item == Item(chain: .hydrofarm, level: 1))
        }
        #expect(rng.draws == 0)
        _ = game.tapGeneratorCell(at: farm, now: t0, using: &rng)
        #expect(rng.draws == 1)
    }

    @Test func failuresConsumeNeitherRandomnessNorEnergy() throws {
        // 보드가 가득 참
        var full = try laterBatchGame(makeBoard(.hydrofarm) { board in
            for position in BoardLayout.allPositions where position != generatorPosition { board[position] = .scrap }
        })
        var rng = HydroBoardMix(seed: 1)
        #expect(full.tapGeneratorCell(at: generatorPosition, now: t0, using: &rng) == .boardFull)
        #expect(full.energy.current == 100)
        #expect(rng.draws == 0)

        // 에너지 부족
        var board = makeBoard(.hydrofarm)
        var tired = try laterBatchGame(board, energy: Energy(current: 0, now: t0))
        let before = tired.board
        #expect(tired.tapGeneratorCell(at: generatorPosition, now: t0, using: &rng) == .notEnoughEnergy)
        #expect(tired.board == before)
        #expect(rng.draws == 0)

        // 생성기가 아님
        board[BoardPosition(column: 0, row: 0)] = .item(Item(chain: .miner, level: 1))
        var game = try laterBatchGame(board)
        #expect(game.tapGeneratorCell(at: BoardPosition(column: 0, row: 0), now: t0, using: &rng) == .notAGenerator)
        #expect(rng.draws == 0)
    }

    @Test func chapterAfterOneIsNotTreatedAsFirstBatch() {
        // 장 진행과 묶음 번호를 함께 본다: 1장의 첫 묶음만 기존 생산을 쓴다.
        var game = MergeGame(board: makeBoard(.hydrofarm), energy: Energy(now: t0), chapter: 2)
        var rng = HydroBoardMix(seed: 3)
        _ = game.tapGeneratorCell(at: generatorPosition, now: t0, using: &rng)
        #expect(rng.draws == expectedLaterProduction(seed: 3).draws)
    }
}
