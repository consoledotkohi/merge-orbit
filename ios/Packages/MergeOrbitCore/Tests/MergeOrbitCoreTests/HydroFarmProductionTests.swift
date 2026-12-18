import Foundation
import Testing
@testable import MergeOrbitCore

private struct HydroSplitMix: RandomNumberGenerator {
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

struct HydroFarmProductionTests {
    @Test func firstBatchIsVegetableAndConsumesNoRandomness() {
        var rng = HydroSplitMix(seed: 1)
        for stage in 1...12 {
            let result = HydroFarmProduction.produce(stage: stage, isFirstBatch: true, using: &rng)
            #expect(result?.line == .vegetable)
            #expect(result?.entry.level == stage)
        }
        #expect(rng.draws == 0)
    }

    @Test func laterBatchesConsumeRandomnessAndPickBothLines() {
        var rng = HydroSplitMix(seed: 42)
        var vegetables = 0
        var fruits = 0
        let trials = 2000
        for _ in 0..<trials {
            let before = rng.draws
            let line = HydroFarmProduction.chooseLine(isFirstBatch: false, using: &rng)
            #expect(rng.draws > before)
            if line == .vegetable { vegetables += 1 } else { fruits += 1 }
        }
        #expect(vegetables + fruits == trials)
        #expect((trials * 4 / 10)...(trials * 6 / 10) ~= vegetables)
        #expect((trials * 4 / 10)...(trials * 6 / 10) ~= fruits)
    }

    @Test func eachDrawIsIndependentOfThePreviousResult() {
        var rng = HydroSplitMix(seed: 7)
        var sequence: [ProductionLine] = []
        for _ in 0..<400 { sequence.append(HydroFarmProduction.chooseLine(isFirstBatch: false, using: &rng)) }
        // 번갈아 나오게 강제하지 않으므로 같은 계열이 연속으로 나오는 구간이 있다.
        let repeated = zip(sequence, sequence.dropFirst()).filter { $0 == $1 }.count
        #expect(repeated > 100)
        #expect(repeated < 300)
        // 같은 시드의 같은 순서는 재현된다.
        var again = HydroSplitMix(seed: 7)
        let replay = (0..<400).map { _ in HydroFarmProduction.chooseLine(isFirstBatch: false, using: &again) }
        #expect(replay == sequence)
    }

    @Test func invalidStageReturnsNilWithoutConsumingRandomness() {
        var rng = HydroSplitMix(seed: 3)
        #expect(HydroFarmProduction.produce(stage: 0, isFirstBatch: false, using: &rng) == nil)
        #expect(HydroFarmProduction.produce(stage: 13, isFirstBatch: false, using: &rng) == nil)
        #expect(rng.draws == 0)
        #expect(HydroFarmProduction.result(line: .meat, stage: 1) == nil)
    }

    @Test func everyStageOfBothLinesBuildsExistingCellsAndMergesInSameLine() {
        for line in HydroFarmProduction.lines {
            for stage in 1...12 {
                let result = HydroFarmProduction.result(line: line, stage: stage)
                #expect(result != nil)
                #expect(result?.cell == Cell(ingredientID: "\(line.rawValue)-\(stage)"))
                if stage < 12 {
                    #expect(result?.mergedCell == Cell(ingredientID: "\(line.rawValue)-\(stage + 1)"))
                    #expect(result?.entry.mergedID?.hasPrefix(line.rawValue + "-") == true)
                } else {
                    #expect(result?.mergedCell == nil)
                }
            }
        }
    }

    @Test func legacySproutAndMoonlightBerryUseOnlyTheExistingRepresentation() {
        #expect(HydroFarmProduction.result(line: .vegetable, stage: 2)?.cell
                == .item(Item(chain: .hydrofarm, level: 2)))
        #expect(HydroFarmProduction.result(line: .fruit, stage: 5)?.cell
                == .item(Item(chain: .hydrofarm, level: 5)))
        for result in HydroFarmProduction.lines.flatMap({ line in
            (1...12).compactMap { HydroFarmProduction.result(line: line, stage: $0) }
        }) {
            if result.entry.legacyItem != nil {
                guard case .item = result.cell else { Issue.record("\(result.entry.id) 이중 표현"); continue }
            } else {
                guard case .kitchen = result.cell else { Issue.record("\(result.entry.id) 이중 표현"); continue }
            }
        }
    }

    @Test func boundaryMergesTomatoToCornGrapeToMoonlightBerryPumpkinToCarrot() {
        let tomato = HydroFarmProduction.result(line: .vegetable, stage: 4)
        #expect(tomato?.entry.name == "별 토마토")
        #expect(tomato?.mergedCell == Cell(ingredientID: "vegetable-5"))
        #expect(ProductionCatalog.entry(id: "vegetable-5")?.name == "황금 옥수수")

        let grape = HydroFarmProduction.result(line: .fruit, stage: 4)
        #expect(grape?.entry.name == "포도")
        #expect(grape?.mergedCell == .item(Item(chain: .hydrofarm, level: 5)))
        #expect(ProductionCatalog.entry(id: "fruit-5")?.name == "달빛 베리")

        let pumpkin = HydroFarmProduction.result(line: .vegetable, stage: 6)
        #expect(pumpkin?.entry.name == "오로라 호박")
        #expect(pumpkin?.mergedCell == Cell(ingredientID: "vegetable-7"))
        #expect(ProductionCatalog.entry(id: "vegetable-7")?.name == "당근")
    }

    @Test func fruitAndVegetableNeverMergeAcrossLines() {
        for stage in 1..<12 {
            let veg = HydroFarmProduction.result(line: .vegetable, stage: stage)
            let fruit = HydroFarmProduction.result(line: .fruit, stage: stage)
            #expect(veg?.cell != fruit?.cell)
            #expect(veg?.mergedCell != fruit?.mergedCell)
        }
    }
}
