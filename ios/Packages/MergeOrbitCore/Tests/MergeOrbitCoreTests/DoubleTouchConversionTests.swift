import Foundation
import Testing
@testable import MergeOrbitCore

struct DoubleTouchConversionTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let sprout = Cell.item(Item(chain: .hydrofarm, level: 2))
    private let spot = BoardPosition(column: 3, row: 4)

    private func game(energy: Int = 50, cell: Cell? = nil, multiplier: Int = 1) throws -> MergeGame {
        var board = Board.chapterOneStart()
        board[spot] = cell ?? sprout
        let base = MergeGame(board: board, energy: Energy(current: energy, now: now))
        guard multiplier != 1 else { return base }
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(base)) as? [String: Any])
        try setCompletedMultiplierBuildings(in: &json)
        json["multiplier"] = multiplier
        return try JSONDecoder().decode(MergeGame.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func sproutConvertsInPlaceForOneEnergy() throws {
        var g = try game()
        let result = g.doubleTouch(at: spot, expected: sprout, now: now)
        #expect(result == .converted(from: sprout, to: .beetSprout, at: spot))
        #expect(g.board[spot] == .converted(.beetSprout))
        #expect(g.energy.current == 49)
    }

    @Test func costIsOneRegardlessOfMultiplier() throws {
        for multiplier in [2, 4, 8] {
            var g = try game(multiplier: multiplier)
            #expect(g.multiplier.rawValue == multiplier)
            #expect(g.doubleTouch(at: spot, expected: sprout, now: now) == .converted(from: sprout, to: .beetSprout, at: spot))
            #expect(g.energy.current == 49, "x\(multiplier)")
        }
    }

    @Test func secondCallIsStaleAndCostsNothing() throws {
        var g = try game()
        _ = g.doubleTouch(at: spot, expected: sprout, now: now)
        #expect(g.doubleTouch(at: spot, expected: sprout, now: now) == .staleInput)
        #expect(g.energy.current == 49)
        #expect(g.board[spot] == .converted(.beetSprout))
    }

    @Test func alreadyConvertedCellIsNotConvertedAgain() throws {
        var g = try game(cell: .converted(.beetSprout))
        #expect(g.doubleTouch(at: spot, expected: .converted(.beetSprout), now: now) == .alreadyConverted)
        #expect(g.board[spot] == .converted(.beetSprout))
        #expect(g.energy.current == 50)
    }

    @Test func notEnoughEnergyKeepsEverything() throws {
        var g = try game(energy: 0)
        #expect(g.doubleTouch(at: spot, expected: sprout, now: now) == .notEnoughEnergy)
        #expect(g.board[spot] == sprout)
        #expect(g.energy.current == 0)
    }

    @Test func naturalRegenerationCountsBeforeSpending() throws {
        var g = try game(energy: 0)
        let later = now.addingTimeInterval(Energy.regenInterval * 3)
        #expect(g.doubleTouch(at: spot, expected: sprout, now: later) == .converted(from: sprout, to: .beetSprout, at: spot))
        #expect(g.energy.current == 2)
    }

    @Test func staleExpectedOriginalKeepsEverything() throws {
        var g = try game()
        let other = Cell.item(Item(chain: .hydrofarm, level: 3))
        #expect(g.doubleTouch(at: spot, expected: other, now: now) == .staleInput)
        #expect(g.doubleTouch(at: spot, expected: .empty, now: now) == .staleInput)
        #expect(g.board[spot] == sprout)
        #expect(g.energy.current == 50)
    }

    @Test func invalidPositionsAreRejectedWithoutTrapping() throws {
        var g = try game()
        let before = g.board
        for position in [
            BoardPosition(column: -1, row: 0), BoardPosition(column: 0, row: -1),
            BoardPosition(column: BoardLayout.columns, row: 0), BoardPosition(column: 0, row: BoardLayout.rows),
        ] {
            #expect(g.doubleTouch(at: position, expected: sprout, now: now) == .invalidPosition)
        }
        #expect(g.board == before)
        #expect(g.energy.current == 50)
    }

    @Test func nonTargetsAreRejected() throws {
        let bottle = Cell.item(Item(chain: .cometTank, level: 2))
        let nonTargets: [Cell] = [
            bottle, .item(Item(chain: .cometTank, level: 8)), .item(Item(chain: .hydrofarm, level: 1)),
            .item(Item(chain: .hydrofarm, level: 5)), .item(Item(chain: .miner, level: 2)),
            .scrap, .empty, .generator(Generator(chain: .hydrofarm)), .converted(.cheese),
        ]
        for cell in nonTargets {
            var g = try game(cell: cell)
            let result = g.doubleTouch(at: spot, expected: cell, now: now)
            if case .converted = cell { #expect(result == .alreadyConverted) } else { #expect(result == .notConvertible, "\(cell)") }
            #expect(g.board[spot] == cell)
            #expect(g.energy.current == 50)
        }
    }

    @Test func onlySproutAndMilkMapToConversions() {
        let converting = ItemChain.catalogChains.flatMap { chain in
            (1...chain.maximumLevel).map { Item(chain: chain, level: $0) }
        }.filter { Cell.item($0).doubleTouchResult != nil }
        #expect(converting == [Item(chain: .hydrofarm, level: 2), Item(chain: .cometTank, level: 3)])
    }

    @Test func worksOnAFullBoard() throws {
        var board = Board()
        for position in BoardLayout.allPositions { board[position] = .scrap }
        board[spot] = sprout
        var g = MergeGame(board: board, energy: Energy(current: 5, now: now))
        #expect(BoardLayout.allPositions.allSatisfy { g.board[$0] != .empty })
        #expect(g.doubleTouch(at: spot, expected: sprout, now: now) == .converted(from: sprout, to: .beetSprout, at: spot))
        #expect(g.board[spot] == .converted(.beetSprout))
        #expect(BoardLayout.allPositions.filter { $0 != spot }.allSatisfy { g.board[$0] == .scrap })
        #expect(g.energy.current == 4)
    }

    @Test func savedStateRoundTripsBeforeAndAfter() throws {
        var g = try game()
        let before = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(g))
        #expect(before.board[spot] == sprout)
        _ = g.doubleTouch(at: spot, expected: sprout, now: now)
        var restored = try JSONDecoder().decode(MergeGame.self, from: JSONEncoder().encode(g))
        #expect(restored.board[spot] == .converted(.beetSprout))
        #expect(restored.energy.current == 49)
        #expect(restored.doubleTouch(at: spot, expected: sprout, now: now) == .staleInput)
        #expect(restored.energy.current == 49)
    }

    @Test func convertedSproutStillMerges() throws {
        var g = try game(cell: .converted(.beetSprout))
        #expect(MergeGame.merge(g.board[spot], .converted(.beetSprout)) == .converted(.beet))
        #expect(g.doubleTouch(at: spot, expected: g.board[spot], now: now) == .alreadyConverted)
    }
}
