import Foundation

/**
 수경 농장 한 대의 계열 선택 규칙(순수 계산). 저장·노출·생성 흐름은 건드리지 않는다.

 - 첫 주문 묶음에서는 기존대로 채소만 만들며 난수를 소비하지 않는다.
 - 그 뒤에는 생산할 때마다 독립적으로 채소·과일을 50:50으로 고른다(앞선 결과를 기억하지 않는다).
 - 단계(1~12)는 기존 생산 로직이 계산해 넘긴다. 이 타입은 계열만 정해 같은 단계의 품목을 찾는다.
 - 결과 칸은 `Cell(ingredientID:)`로 만들어 기존 표현과 중복되지 않는다
   (채소 2단계 새싹, 과일 5단계 달빛 베리는 기존 `.item`).
 출처: 옵시디언 「생산기 12단계와 가공 조합 제안」, 「생산기 원화 대조표 12단계」.
 */
public enum HydroFarmProduction {
    /// 수경 농장이 고를 수 있는 계열.
    public static let lines: [ProductionLine] = [.vegetable, .fruit]

    /// 한 번의 생산 결과.
    public struct Result: Hashable, Sendable {
        public let entry: ProductionEntry
        /// 보드에 놓을 칸.
        public let cell: Cell
        /// 같은 품목 둘을 합쳤을 때 놓일 칸. 12단계면 nil.
        public let mergedCell: Cell?

        public var line: ProductionLine { entry.line }
    }

    /// 이번 생산의 계열. 첫 묶음은 채소 고정(난수 미사용), 이후는 매번 독립 50:50.
    public static func chooseLine<R: RandomNumberGenerator>(
        isFirstBatch: Bool,
        using rng: inout R
    ) -> ProductionLine {
        if isFirstBatch { return .vegetable }
        return Bool.random(using: &rng) ? .fruit : .vegetable
    }

    /// 계열 선택과 단계 적용을 한 번에. 단계가 1...12 밖이거나 칸을 만들 수 없으면 nil.
    /// 단계가 잘못되면 난수를 소비하지 않는다.
    public static func produce<R: RandomNumberGenerator>(
        stage: Int,
        isFirstBatch: Bool,
        using rng: inout R
    ) -> Result? {
        guard (1...ProductionLine.maximumLevel).contains(stage) else { return nil }
        return result(line: chooseLine(isFirstBatch: isFirstBatch, using: &rng), stage: stage)
    }

    /// 정해진 계열·단계의 결과. 난수를 쓰지 않는다.
    public static func result(line: ProductionLine, stage: Int) -> Result? {
        guard lines.contains(line), (1...ProductionLine.maximumLevel).contains(stage),
              let entry = ProductionCatalog.entry(id: "\(line.rawValue)-\(stage)"),
              let cell = Cell(ingredientID: entry.id) else { return nil }
        let merged = entry.mergedID.flatMap { Cell(ingredientID: $0) }
        guard entry.mergedID == nil || merged != nil else { return nil }
        return Result(entry: entry, cell: cell, mergedCell: merged)
    }
}
