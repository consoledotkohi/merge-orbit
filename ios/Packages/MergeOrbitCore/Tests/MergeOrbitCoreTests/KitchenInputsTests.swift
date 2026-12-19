import Foundation
import Testing
@testable import MergeOrbitCore

struct KitchenInputsTests {
    private func pos(_ column: Int, _ row: Int) -> BoardPosition { BoardPosition(column: column, row: row) }

    private func cell(_ id: String) throws -> Cell { try #require(Cell(ingredientID: id), "\(id)") }

    private func cells(_ ids: [String]) throws -> [Cell] { try ids.map(cell) }

    private let juiceIDs = ["fruit-3", "beet", "vegetable-7"]
    private let smoothieIDs = ["fruit-3", "beet", "vegetable-7", "drink-1"]

    private func board(_ placed: [(BoardPosition, Cell)]) -> Board {
        var board = Board()
        for (position, cell) in placed { board[position] = cell }
        return board
    }

    private func filled(except keep: [BoardPosition]) -> Board {
        var board = Board()
        for position in BoardLayout.allPositions where !keep.contains(position) { board[position] = .scrap }
        return board
    }

    // MARK: 구성

    @Test func requiredCellsMatchCatalogRecipes() throws {
        #expect(KitchenInputs.requiredCells(for: "dish-mixer-021") == (try cells(juiceIDs)))
        #expect(KitchenInputs.requiredCells(for: "dish-mixer-022") == (try cells(smoothieIDs)))
        #expect(try cell("drink-1") == .item(Item(chain: .cometTank, level: 1)))
        #expect(try cell("beet") == .converted(.beet))
        #expect(KitchenInputs.supportedOutputIDs.count == 298)
        #expect(Set(KitchenInputs.supportedOutputIDs).count == 298)
        for recipe in KitchenCatalog.recipes {
            #expect(ProcessingMachine.kitchenMachine(for: recipe.outputID)?.rawValue == recipe.machine.rawValue)
            if ProcessedItem(rawValue: recipe.outputID) == nil {
                #expect(KitchenInputs.requiredCells(for: recipe.outputID) == (try cells(recipe.inputIDs)))
            } else {
                #expect(KitchenInputs.requiredCells(for: recipe.outputID) == nil)
            }
        }
    }

    @Test func rejectsUnsupportedOutputs() {
        #expect(KitchenInputs(outputID: "dish-mixer-000") == nil)
        #expect(KitchenInputs(outputID: "tomato-berry-juice") == nil)
        #expect(KitchenInputs(outputID: "") == nil)
        #expect(KitchenInputs(outputID: "dish-oven-000") == nil)
    }

    @Test func acceptsAnyOrderAndKeepsCanonicalOrder() throws {
        let shuffled = try cells(["drink-1", "vegetable-7", "fruit-3", "beet"])
        let inputs = try #require(KitchenInputs(outputID: "dish-mixer-022", cells: shuffled))
        #expect(inputs == KitchenInputs(outputID: "dish-mixer-022"))
        #expect(inputs.cells == (try cells(smoothieIDs)))
    }

    @Test func rejectsWrongCountsOrIngredients() throws {
        let juice = "dish-mixer-021"
        #expect(KitchenInputs(outputID: juice, cells: try cells(["fruit-3", "beet"])) == nil)
        #expect(KitchenInputs(outputID: juice, cells: try cells(smoothieIDs)) == nil)
        #expect(KitchenInputs(outputID: juice, cells: try cells(["fruit-3", "fruit-3", "beet"])) == nil)
        #expect(KitchenInputs(outputID: juice, cells: try cells(["fruit-3", "beet", "vegetable-6"])) == nil)
        #expect(KitchenInputs(outputID: juice, cells: [.empty, .empty, .empty]) == nil)
        #expect(KitchenInputs(outputID: "dish-mixer-022", cells: try cells(juiceIDs)) == nil)
    }

    // MARK: 시작

    @Test func consumesValidPositionsAtomically() throws {
        let positions = [pos(0, 0), pos(3, 4), pos(6, 8)]
        var b = board(zip(positions, try cells(["vegetable-7", "fruit-3", "beet"])).map { ($0, $1) })
        let inputs = try #require(KitchenInputs.consume(outputID: "dish-mixer-021", at: positions, from: &b))
        #expect(inputs == KitchenInputs(outputID: "dish-mixer-021"))
        #expect(b == Board())
    }

    @Test func consumesSmoothieWithFourDistinctPositions() throws {
        let positions = [pos(1, 1), pos(2, 1), pos(1, 2), pos(2, 2)]
        var b = board(zip(positions, try cells(smoothieIDs)).map { ($0, $1) })
        let extra = pos(5, 5)
        b[extra] = .scrap
        let inputs = try #require(KitchenInputs.consume(outputID: "dish-mixer-022", at: positions, from: &b))
        #expect(inputs.outputID == "dish-mixer-022")
        #expect(b[extra] == .scrap)
        #expect(positions.allSatisfy { b[$0] == .empty })
    }

    @Test func invalidStartLeavesBoardUntouched() throws {
        let positions = [pos(0, 0), pos(1, 0), pos(2, 0)]
        let good = try cells(juiceIDs)
        let base = board(zip(positions, good).map { ($0, $1) })

        func attempt(_ id: String, _ at: [BoardPosition], _ source: Board) -> Bool {
            var b = source
            let result = KitchenInputs.consume(outputID: id, at: at, from: &b)
            return result == nil && b == source
        }
        #expect(attempt("dish-mixer-021", [pos(0, 0), pos(1, 0)], base))               // 개수 부족
        #expect(attempt("dish-mixer-021", positions + [pos(3, 0)], base))              // 개수 초과
        #expect(attempt("dish-mixer-021", [pos(0, 0), pos(0, 0), pos(1, 0)], base))    // 중복 위치
        #expect(attempt("dish-mixer-021", [pos(0, 0), pos(1, 0), pos(7, 0)], base))    // 범위 밖
        #expect(attempt("dish-mixer-021", [pos(0, 0), pos(1, 0), pos(0, -1)], base))
        #expect(attempt("dish-mixer-021", [pos(0, 0), pos(1, 0), pos(0, 9)], base))
        #expect(attempt("dish-mixer-021", [pos(0, 0), pos(1, 0), pos(3, 3)], base))    // 빈칸
        #expect(attempt("dish-mixer-022", positions, base))                            // 결과와 구성 불일치
        #expect(attempt("dish-mixer-000", positions, base))                            // 지원하지 않는 결과

        var wrong = base
        wrong[pos(2, 0)] = .item(Item(chain: .hydrofarm, level: 1))
        #expect(attempt("dish-mixer-021", positions, wrong))                           // 다른 재료
        var duplicate = base
        duplicate[pos(2, 0)] = try cell("fruit-3")
        #expect(attempt("dish-mixer-021", positions, duplicate))                       // 같은 재료 중복
    }

    // MARK: 취소

    @Test func restoreJuicePutsEveryCellOnBoardWithoutStorage() throws {
        let inputs = try #require(KitchenInputs(outputID: "dish-mixer-021"))
        var b = filled(except: [pos(0, 0), pos(1, 0), pos(2, 0)])
        var storage: [Item] = []
        #expect(inputs.restore(board: &b, storage: &storage, freeStorageSlots: 0))
        #expect(storage.isEmpty)
        let restored = [pos(0, 0), pos(1, 0), pos(2, 0)].map { b[$0] }
        #expect(restored == (try cells(juiceIDs)))
    }

    @Test func restoreSmoothieSendsOnlyItemToStorage() throws {
        let inputs = try #require(KitchenInputs(outputID: "dish-mixer-022"))
        var b = filled(except: [pos(0, 0), pos(1, 0), pos(2, 0)])
        var storage = [Item(chain: .hydrofarm, level: 1)]
        #expect(inputs.restore(board: &b, storage: &storage, freeStorageSlots: 1))
        #expect(storage == [Item(chain: .hydrofarm, level: 1), Item(chain: .cometTank, level: 1)])
        let onBoard = [pos(0, 0), pos(1, 0), pos(2, 0)].map { b[$0] }
        #expect(onBoard == (try cells(["fruit-3", "beet", "vegetable-7"])))
    }

    @Test func restorePutsItemOnBoardBeforeStorageWhenRoomExists() throws {
        let inputs = try #require(KitchenInputs(outputID: "dish-mixer-022"))
        var b = Board()
        var storage: [Item] = []
        #expect(inputs.restore(board: &b, storage: &storage, freeStorageSlots: 0))
        #expect(storage.isEmpty)
        #expect(BoardLayout.allPositions.filter { b[$0] != .empty }.count == 4)
    }

    @Test func restoreFailsWithoutChangesWhenSpaceIsShort() throws {
        let inputs = try #require(KitchenInputs(outputID: "dish-mixer-022"))

        // 비Item 3칸에 빈칸이 2칸뿐: 창고가 넉넉해도 불가
        var tight = filled(except: [pos(0, 0), pos(1, 0)])
        var storage = [Item(chain: .plasma, level: 1)]
        let tightBefore = tight
        #expect(!inputs.restore(board: &tight, storage: &storage, freeStorageSlots: 10))
        #expect(tight == tightBefore)
        #expect(storage == [Item(chain: .plasma, level: 1)])

        // 빈칸 3칸, Item은 창고 여유가 없으면 불가
        var noStorage = filled(except: [pos(0, 0), pos(1, 0), pos(2, 0)])
        let before = noStorage
        #expect(!inputs.restore(board: &noStorage, storage: &storage, freeStorageSlots: 0))
        #expect(!inputs.restore(board: &noStorage, storage: &storage, freeStorageSlots: -3))
        #expect(noStorage == before)
        #expect(storage == [Item(chain: .plasma, level: 1)])

        var full = filled(except: [])
        #expect(!inputs.restore(board: &full, storage: &storage, freeStorageSlots: 4))
        #expect(full == filled(except: []))
    }

    @Test func startThenRestoreRoundTripsOriginalBoard() throws {
        let positions = [pos(0, 0), pos(6, 0), pos(3, 4), pos(0, 8)]
        let original = board(zip(positions, try cells(smoothieIDs)).map { ($0, $1) })
        var b = original
        let inputs = try #require(KitchenInputs.consume(outputID: "dish-mixer-022", at: positions, from: &b))
        var storage: [Item] = []
        #expect(inputs.restore(board: &b, storage: &storage, freeStorageSlots: 0))
        #expect(storage.isEmpty)
        #expect(BoardLayout.allPositions.filter { b[$0] != .empty }.count == 4)
        for id in smoothieIDs {
            let target = try cell(id)
            #expect(BoardLayout.allPositions.filter { b[$0] == target }.count == 1, "\(id)")
        }
    }

    // MARK: 저장

    @Test func codableRoundTrips() throws {
        for id in KitchenInputs.supportedOutputIDs {
            let inputs = try #require(KitchenInputs(outputID: id))
            let data = try JSONEncoder().encode(inputs)
            #expect(try JSONDecoder().decode(KitchenInputs.self, from: data) == inputs)
        }
    }

    @Test func decodeAcceptsPermutedCellsAndNormalizes() throws {
        let permuted = try JSONEncoder().encode(
            RawInputs(outputID: "dish-mixer-021", cells: try cells(["vegetable-7", "fruit-3", "beet"])))
        let decoded = try JSONDecoder().decode(KitchenInputs.self, from: permuted)
        #expect(decoded == KitchenInputs(outputID: "dish-mixer-021"))
    }

    @Test func decodeRejectsCorruptedData() throws {
        func decode(_ raw: RawInputs) throws -> KitchenInputs {
            try JSONDecoder().decode(KitchenInputs.self, from: JSONEncoder().encode(raw))
        }
        let bad: [RawInputs] = [
            RawInputs(outputID: "dish-mixer-000", cells: try cells(["fruit-3", "drink-1"])),   // 지원 밖 결과
            RawInputs(outputID: "nope", cells: try cells(juiceIDs)),                          // 모르는 ID
            RawInputs(outputID: "dish-mixer-021", cells: try cells(["fruit-3", "beet"])),     // 개수 부족
            RawInputs(outputID: "dish-mixer-021", cells: try cells(smoothieIDs)),             // 개수 초과
            RawInputs(outputID: "dish-mixer-022", cells: try cells(juiceIDs)),                // 결과·구성 불일치
            RawInputs(outputID: "dish-mixer-021", cells: try cells(["fruit-3", "beet", "vegetable-6"])),
            RawInputs(outputID: "dish-mixer-021", cells: try cells(["fruit-3", "fruit-3", "beet"])),
            RawInputs(outputID: "dish-mixer-021", cells: []),
        ]
        for raw in bad { #expect(throws: DecodingError.self) { try decode(raw) } }

        for json in [
            #"{"outputID":"dish-mixer-021"}"#,
            #"{"cells":[]}"#,
            #"{"outputID":7,"cells":[]}"#,
            #"{"outputID":"dish-mixer-021","cells":"x"}"#,
            #"{"outputID":"dish-mixer-021","cells":[{"kitchen":{"_0":"zzz"}}]}"#,
            "[]",
        ] {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(KitchenInputs.self, from: Data(json.utf8))
            }
        }
    }

    private struct RawInputs: Codable {
        let outputID: String
        let cells: [Cell]
    }
}
