import Foundation
import Testing
@testable import MergeOrbitCore

/** 테스트용 고정 난수 (항상 같은 값) */
struct FixedRandom: RandomNumberGenerator {
    let value: UInt64
    mutating func next() -> UInt64 { value }
}

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private func pos(_ c: Int, _ r: Int) -> BoardPosition { BoardPosition(column: c, row: r) }
private func item(_ chain: ItemChain, _ level: Int) -> Cell { .item(Item(chain: chain, level: level)) }

private func game(_ setup: (inout Board) -> Void = { _ in }) -> MergeGame {
    var board = Board()
    setup(&board)
    return MergeGame(board: board, energy: Energy(now: t0))
}

struct StartBoardTests {
    @Test func chapterOneStartHasTwoGeneratorsAndAbout20Scrap() {
        let board = Board.chapterOneStart()
        #expect(board.scrapCount == 19)
        #expect(board[pos(2, 7)] == .generator(Generator(chain: .miner)))
        #expect(board[pos(4, 7)] == .generator(Generator(chain: .hydrofarm)))
        #expect(board.emptyCount == 63 - 19 - 2)
    }
}

struct DragTests {
    @Test func sameItemsMerge() {
        var g = game { $0[pos(0, 5)] = item(.miner, 1); $0[pos(1, 5)] = item(.miner, 1) }
        let result = g.drag(from: pos(0, 5), to: pos(1, 5))
        #expect(result == .merged(into: item(.miner, 2), at: pos(1, 5), clearedScrap: []))
        #expect(g.board[pos(0, 5)] == .empty)
        #expect(g.board[pos(1, 5)] == item(.miner, 2))
        #expect(g.discovered.contains(Item(chain: .miner, level: 2)))
    }

    @Test func mergeClearsAdjacentScrapOnly() {
        var g = game {
            $0[pos(3, 3)] = item(.miner, 1)
            $0[pos(3, 4)] = item(.miner, 1)
            $0[pos(3, 2)] = .scrap   // 위: 치워짐
            $0[pos(2, 3)] = .scrap   // 왼쪽: 치워짐
            $0[pos(2, 2)] = .scrap   // 대각선: 그대로
        }
        let result = g.drag(from: pos(3, 4), to: pos(3, 3))
        guard case .merged(_, _, let cleared) = result else {
            Issue.record("합쳐져야 함"); return
        }
        #expect(Set(cleared) == [pos(3, 2), pos(2, 3)])
        #expect(g.board[pos(2, 2)] == .scrap)
    }

    @Test func differentItemsSwap() {
        var g = game { $0[pos(0, 0)] = item(.miner, 1); $0[pos(1, 0)] = item(.hydrofarm, 1) }
        #expect(g.drag(from: pos(0, 0), to: pos(1, 0)) == .swapped)
        #expect(g.board[pos(0, 0)] == item(.hydrofarm, 1))
        #expect(g.board[pos(1, 0)] == item(.miner, 1))
    }

    @Test func maxLevelItemsSwapInsteadOfMerge() {
        var g = game { $0[pos(0, 0)] = item(.miner, 8); $0[pos(1, 0)] = item(.miner, 8) }
        #expect(g.drag(from: pos(0, 0), to: pos(1, 0)) == .swapped)
    }

    @Test func moveToEmpty() {
        var g = game { $0[pos(0, 0)] = item(.miner, 3) }
        #expect(g.drag(from: pos(0, 0), to: pos(6, 8)) == .moved)
        #expect(g.board[pos(6, 8)] == item(.miner, 3))
        #expect(g.board[pos(0, 0)] == .empty)
    }

    @Test func cannotDropOnScrapOrDragScrap() {
        var g = game { $0[pos(0, 0)] = item(.miner, 1); $0[pos(1, 0)] = .scrap }
        #expect(g.drag(from: pos(0, 0), to: pos(1, 0)) == .none)
        #expect(g.drag(from: pos(1, 0), to: pos(2, 0)) == .none)
        #expect(g.board[pos(0, 0)] == item(.miner, 1))
    }

    @Test func sameGeneratorsLevelUp() {
        var g = game {
            $0[pos(0, 0)] = .generator(Generator(chain: .miner))
            $0[pos(1, 0)] = .generator(Generator(chain: .miner))
        }
        let result = g.drag(from: pos(0, 0), to: pos(1, 0))
        #expect(result == .merged(into: .generator(Generator(chain: .miner, level: 2)), at: pos(1, 0), clearedScrap: []))
    }
}

struct GeneratorTests {
    // UInt64.max → Double.random ≈ 1.0 → 보너스 없음, 0 → 항상 보너스
    static let noBonus = FixedRandom(value: .max)
    static let alwaysBonus = FixedRandom(value: 0)

    @Test func producesLevel1AtNearestEmptyAndSpendsEnergy() {
        var noBonus = Self.noBonus
        var g = game { $0[pos(3, 4)] = .generator(Generator(chain: .hydrofarm)); $0[pos(3, 3)] = .scrap }
        let result = g.tapGenerator(at: pos(3, 4), now: t0, using: &noBonus)
        // 거리 1인 칸 중 위(고철) 제외 → 다음 우선순위 왼쪽
        #expect(result == .produced(Item(chain: .hydrofarm, level: 1), at: pos(2, 4)))
        #expect(g.energy.current == 99)
    }

    @Test func x1BonusGivesLevel2() {
        var g = game { $0[pos(0, 0)] = .generator(Generator(chain: .miner)) }
        var alwaysBonus = Self.alwaysBonus
        guard case .produced(let produced, _) = g.tapGenerator(at: pos(0, 0), now: t0, using: &alwaysBonus) else {
            Issue.record("생산돼야 함"); return
        }
        #expect(produced.level == 2)
    }

    @Test func multiplierCycleRespectsChapterUnlocks() {
        #expect(EnergyMultiplier.x1.next(chapter: 1) == .x1)
        #expect(EnergyMultiplier.x1.next(chapter: 2) == .x2)
        #expect(EnergyMultiplier.x2.next(chapter: 2) == .x1)
        #expect(EnergyMultiplier.x4.next(chapter: 6) == .x8)
        #expect(EnergyMultiplier.x8.next(chapter: 7) == .x1)
    }

    @Test func fullBoardDoesNotSpendEnergy() {
        var noBonus = Self.noBonus
        var g = game { board in
            for p in BoardLayout.allPositions { board[p] = .scrap }
            board[pos(0, 0)] = .generator(Generator(chain: .miner))
        }
        #expect(g.tapGenerator(at: pos(0, 0), now: t0, using: &noBonus) == .boardFull)
        #expect(g.energy.current == 100)
    }

    @Test func notEnoughEnergy() {
        var noBonus = Self.noBonus
        var board = Board()
        board[pos(0, 0)] = .generator(Generator(chain: .miner))
        var g = MergeGame(board: board, energy: Energy(current: 0, now: t0))
        #expect(g.tapGenerator(at: pos(0, 0), now: t0, using: &noBonus) == .notEnoughEnergy)
        #expect(g.board.emptyCount == 62)
    }

    @Test func tappingItemIsNotAGenerator() {
        var noBonus = Self.noBonus
        var g = game { $0[pos(0, 0)] = item(.miner, 1) }
        #expect(g.tapGenerator(at: pos(0, 0), now: t0, using: &noBonus) == .notAGenerator)
    }
}

struct EnergyTests {
    @Test func regeneratesOnePer90Seconds() {
        var e = Energy(current: 10, now: t0)
        e.regenerate(now: t0.addingTimeInterval(89))
        #expect(e.current == 10)
        e.regenerate(now: t0.addingTimeInterval(90 * 3 + 30))
        #expect(e.current == 13)
        // 남은 30초는 이어서 계산된다
        #expect(e.timeUntilNext(now: t0.addingTimeInterval(90 * 3 + 30)) == 60)
    }

    @Test func capsAtMaximum() {
        var e = Energy(current: 99, now: t0)
        e.regenerate(now: t0.addingTimeInterval(90 * 50))
        #expect(e.current == 100)
        #expect(e.isFull)
    }

    @Test func spendingFromFullStartsTimerNow() {
        var e = Energy(now: t0)
        let later = t0.addingTimeInterval(1000)
        let spent = e.spend(1, now: later)
        #expect(spent)
        #expect(e.timeUntilNext(now: later) == 90)
    }

    @Test func timeUntilFull() {
        let e = Energy(current: 98, now: t0)
        #expect(e.timeUntilFull(now: t0) == 180)
    }
}

func setCompletedMultiplierBuildings(in save: inout [String: Any]) throws {
    var station = try #require(save["station"] as? [String: Any])
    station["construction"] = ["stages": ["24": 2, "45": 3, "64": 3]]
    save["station"] = station
}

struct MultiplierSaveTests {
    @Test func savedSelectionRequiresCompletedBuildingAndKeepsAvailableSelection() throws {
        let original = MergeGame(energy: Energy(now: t0), chapter: 6)
        var save = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        var station = try #require(save["station"] as? [String: Any])
        station["construction"] = ["stages": ["24": 2, "64": 2]]
        save["station"] = station
        save["multiplier"] = EnergyMultiplier.x8.rawValue

        var game = try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: save))
        #expect(game.multiplier == .x1)
        #expect(game.availableMultipliers == [.x1, .x2])
        game.cycleMultiplier()
        #expect(game.multiplier == .x2)
        let restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(game))
        #expect(restored.multiplier == .x2)
        game.cycleMultiplier()
        #expect(game.multiplier == .x1)
    }
}

struct StorageAndSortTests {
    @Test func storeAndRetrieve() {
        var g = game { $0[pos(2, 2)] = item(.plasma, 4) }
        #expect(g.store(from: pos(2, 2)) == .success)
        #expect(g.board[pos(2, 2)] == .empty)
        #expect(g.storage == [Item(chain: .plasma, level: 4)])
        #expect(g.retrieve(slot: 0, to: pos(5, 5)) == .success)
        #expect(g.board[pos(5, 5)] == item(.plasma, 4))
        #expect(g.storage.isEmpty)
    }

    @Test func invalidRetrieveCoordinatesAndSlotsKeepStoredItem() {
        var g = game { $0[pos(2, 2)] = item(.plasma, 4) }
        #expect(g.store(from: pos(2, 2)) == .success)
        let before = g
        for destination in [pos(-1, 1), pos(BoardLayout.columns, 0), pos(0, BoardLayout.rows)] {
            #expect(g.retrieve(slot: 0, to: destination) == .boardFull)
        }
        #expect(g.retrieve(slot: -1) == .invalidSlot)
        #expect(g.retrieve(slot: g.storage.count) == .invalidSlot)
        #expect(g.board == before.board)
        #expect(g.storage == before.storage)
    }

    @Test func storageCapacityAndGeneratorsRejected() {
        var g = game { board in
            for c in 0..<5 { board[pos(c, 0)] = item(.miner, 1) }
            board[pos(0, 1)] = .generator(Generator(chain: .miner))
        }
        for c in 0..<4 { #expect(g.store(from: pos(c, 0)) == .success) }
        #expect(g.store(from: pos(4, 0)) == .storageFull)
        #expect(g.store(from: pos(0, 1)) == .notStorable)
    }

    @Test func sortKeepsGeneratorsAndScrapInPlace() {
        var g = game {
            $0[pos(0, 0)] = .scrap
            $0[pos(1, 0)] = .generator(Generator(chain: .miner))
            $0[pos(6, 8)] = item(.hydrofarm, 1)
            $0[pos(3, 3)] = item(.miner, 1)
            $0[pos(5, 5)] = item(.miner, 3)
        }
        g.sortBoard()
        #expect(g.board[pos(0, 0)] == .scrap)
        #expect(g.board[pos(1, 0)] == .generator(Generator(chain: .miner)))
        #expect(g.board[pos(2, 0)] == item(.miner, 3))
        #expect(g.board[pos(3, 0)] == item(.miner, 1))
        #expect(g.board[pos(4, 0)] == item(.hydrofarm, 1))
        #expect(g.board[pos(6, 8)] == .empty)
    }
}
