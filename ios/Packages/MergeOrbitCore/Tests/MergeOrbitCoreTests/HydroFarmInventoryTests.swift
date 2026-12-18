import Foundation
import Testing
@testable import MergeOrbitCore

/// 주문 후보 재고 계산이 실제 합치기(과일 4×2 → 달빛 베리)를 따르는지 확인한다.
struct HydroFarmInventoryTests {
    private typealias Cost = OrderCandidateInventory.Cost

    private let berry = Item(chain: .hydrofarm, level: 5)

    private func kitchen(_ id: String) -> Cell {
        guard let item = KitchenBoardItem(id: id) else { preconditionFailure("알 수 없는 품목 \(id)") }
        return .kitchen(item)
    }

    private func inventory(_ cells: [Cell], committed: [Item] = []) -> OrderCandidateInventory {
        var board = Board()
        for (position, cell) in zip(BoardLayout.allPositions, cells) {
            board[position] = cell
        }
        return OrderCandidateInventory(board: board, committed: committed)
    }

    private func hydro(_ level: Int) -> Cell { .item(Item(chain: .hydrofarm, level: level)) }

    @Test func tomatoStockDoesNotBuildMoonlightBerry() {
        let fresh = inventory([]).cost(of: [berry])
        #expect(fresh == Cost(production: 16, merges: 15, consecutiveMerges: 4))
        #expect(inventory([hydro(4), hydro(4)]).cost(of: [berry]) == fresh)
    }

    @Test func twoGrapesMakeBerryWithOneMerge() {
        let grapes = [kitchen("fruit-4"), kitchen("fruit-4")]
        #expect(inventory(grapes).cost(of: [berry]) == Cost(production: 0, merges: 1, consecutiveMerges: 1))
    }

    @Test func singleGrapeRecursesIntoLowerFruits() {
        #expect(inventory([kitchen("fruit-4")]).cost(of: [berry])
                == Cost(production: 8, merges: 8, consecutiveMerges: 4))
    }

    @Test func applesAndPartialStockCountAtTheirOwnLevel() {
        let apples = Array(repeating: kitchen("fruit-3"), count: 4)
        #expect(inventory(apples).cost(of: [berry]) == Cost(production: 0, merges: 3, consecutiveMerges: 2))
        let mixed = inventory([kitchen("fruit-4"), kitchen("fruit-3")]).cost(of: [berry])
        #expect(mixed == Cost(production: 4, merges: 5, consecutiveMerges: 4))
        let strawberries = Array(repeating: kitchen("fruit-1"), count: 16)
        #expect(inventory(strawberries).cost(of: [berry]) == Cost(production: 0, merges: 15, consecutiveMerges: 4))
    }

    @Test func committedBerryReservesStockBeforeFruitIsUsed() {
        let grapes = [kitchen("fruit-4"), kitchen("fruit-4")]
        // 보드에 완제품이 있고 이미 주문에 예약됐다면 포도는 다음 요구를 위해 남는다.
        let spare = inventory([hydro(5)] + grapes, committed: [berry])
        #expect(spare.cost(of: [berry]) == Cost(production: 0, merges: 1, consecutiveMerges: 1))
        // 완제품이 없으면 예약이 포도를 먼저 써서 두 번째 요구는 처음부터 만든다.
        let consumed = inventory(grapes, committed: [berry])
        #expect(consumed.cost(of: [berry]) == Cost(production: 16, merges: 15, consecutiveMerges: 4))
    }

    @Test func eachRequirementReservesGrapesOnlyOnce() {
        let grapes = [kitchen("fruit-4"), kitchen("fruit-4")]
        let twice = inventory(grapes).cost(of: [berry, berry])
        #expect(twice == Cost(production: 16, merges: 16, consecutiveMerges: 4))
        // 완제품(exact)이 우선이라 포도는 두 번째 요구에만 쓰인다.
        let exact = inventory([hydro(5)] + grapes).cost(of: [berry, berry])
        #expect(exact == Cost(production: 0, merges: 1, consecutiveMerges: 1))
    }

    @Test func existingLowerStagesKeepVegetableRecipe() {
        let tomato = Item(chain: .hydrofarm, level: 4)
        let fruit = Array(repeating: kitchen("fruit-1"), count: 8)
        #expect(inventory(fruit).cost(of: [tomato]) == Cost(production: 8, merges: 7, consecutiveMerges: 3))
        #expect(inventory([hydro(3), hydro(3)]).cost(of: [tomato])
                == Cost(production: 0, merges: 1, consecutiveMerges: 1))
        #expect(inventory([]).cost(of: [Item(chain: .hydrofarm, level: 2)])
                == Cost(production: 2, merges: 1, consecutiveMerges: 1))
    }

    @Test func legacyUpperStagesBuildOnTheFruitBerry() {
        let basket = Item(chain: .hydrofarm, level: 6)
        let grapes = [kitchen("fruit-4"), kitchen("fruit-4")]
        #expect(inventory([]).cost(of: [basket]) == Cost(production: 32, merges: 31, consecutiveMerges: 5))
        #expect(inventory([hydro(5)] + grapes).cost(of: [basket])
                == Cost(production: 0, merges: 2, consecutiveMerges: 2))
        #expect(inventory([hydro(5), hydro(5)]).cost(of: [basket])
                == Cost(production: 0, merges: 1, consecutiveMerges: 1))
    }

    @Test func stagesSevenAndEightFollowLegacyMergesFromBelow() {
        let seven = Item(chain: .hydrofarm, level: 7)
        let eight = Item(chain: .hydrofarm, level: 8)
        #expect(inventory([]).cost(of: [seven]) == Cost(production: 64, merges: 63, consecutiveMerges: 6))
        #expect(inventory([]).cost(of: [eight]) == Cost(production: 128, merges: 127, consecutiveMerges: 7))
        #expect(inventory([hydro(6), hydro(6)]).cost(of: [seven])
                == Cost(production: 0, merges: 1, consecutiveMerges: 1))
        #expect(inventory([hydro(7), hydro(7)]).cost(of: [eight])
                == Cost(production: 0, merges: 1, consecutiveMerges: 1))
    }

    @Test func eightRequirementAndReservedSevenDoNotShareStock() {
        let eight = Item(chain: .hydrofarm, level: 8)
        let seven = Item(chain: .hydrofarm, level: 7)
        // 보유 7단계 2개 중 1개는 예약이 쓰고, 8단계는 나머지 1개 + 새로 만든 7단계 1개로 만든다.
        let shared = inventory([hydro(7), hydro(7)], committed: [seven]).cost(of: [eight])
        #expect(shared == Cost(production: 64, merges: 64, consecutiveMerges: 7))
        // 보유 7단계가 예약 하나뿐이면 8단계는 처음부터 만든다.
        let single = inventory([hydro(7)], committed: [seven]).cost(of: [eight])
        #expect(single == Cost(production: 128, merges: 127, consecutiveMerges: 7))
    }

    @Test func otherChainsAndOtherKitchenStockAreUnaffected() {
        let stock: [Cell] = [kitchen("fruit-4"), kitchen("fruit-4"), kitchen("vegetable-5")]
        let spore = Item(chain: .sporeFarm, level: 2)
        #expect(inventory(stock).cost(of: [spore]) == Cost(production: 2, merges: 1, consecutiveMerges: 1))
        // 채소 5(옥수수)는 수경 5의 재료가 아니다.
        #expect(inventory([kitchen("vegetable-5"), kitchen("vegetable-5")]).cost(of: [berry])
                == Cost(production: 16, merges: 15, consecutiveMerges: 4))
    }
}
