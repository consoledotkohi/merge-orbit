import Foundation

/**
 수경 농장(채소·과일) 단계 열림 규칙(순수 계산). 저장·생산·보드 동작은 건드리지 않는다.

 - 호출자가 "사용 가능한 원화 키" 집합을 넘긴다. 키는 `ProductionEntry.artKey`(기존 에셋은 기존 이름, 신규는 `vegetable-5` 등)다.
 - 한 계열은 1단계부터 연속으로 원화가 있는 단계까지만 열린다. 중간이 비면 그 앞에서 멈추고, 그 뒤 원화는 무시한다.
 - 상한은 하드코딩하지 않는다. 열린 단계 수는 키 집합이 정하며 최대는 `ProductionLine.maximumLevel`이다.
 - 칸 판정은 `Cell.item`(기존 수경 1~5)과 `Cell.kitchen`(신규 채소·과일)만 대상이다.
   기존 수경 6~8은 과일 6~8로 대응돼 새 판정 대상이다. 수경 외 칸은 새 판정 비대상이라 `.notTarget`으로 돌려 기존 합치기에 위임한다.
 - 앱 제작법과 실제 합치기가 같은 규칙을 쓰도록 `entries`·`mergeOutcome`을 공유한다.
 출처: 옵시디언 「생산기 12단계와 가공 조합 제안」, 「생산기 원화 대조표 12단계」.
 */
public enum HydroFarmStages {
    /// 새 판정 대상 계열.
    public static let lines: [ProductionLine] = HydroFarmProduction.lines

    /// 앱에 실제 원화가 들어 있는 키. 제작법 화면과 후속 실제 합치기가 같은 집합을 쓰도록 여기에만 선언한다.
    /// 채소 1~4단계는 기존 `hydrofarm-1~4`, 과일 5단계는 `hydrofarm-5`, 과일 6~8은 기존 `Item` 수경 6~8에 대응해 `fruit-6~8`(`ProductionEntry.artKey`).
    public static let bundledArtKeys: Set<String> = [
        "hydrofarm-1", "hydrofarm-2", "hydrofarm-3", "hydrofarm-4", "hydrofarm-5",
        "fruit-1", "fruit-2", "fruit-3", "fruit-4",
        "fruit-6", "fruit-7", "fruit-8", "fruit-9", "fruit-10", "fruit-11", "fruit-12",
        "vegetable-5", "vegetable-6", "vegetable-7", "vegetable-8", "vegetable-9",
        "vegetable-10", "vegetable-11", "vegetable-12",
    ]

    /// 칸을 수경 농장 기준으로 분류한 결과.
    public enum Classification: Hashable, Sendable {
        /// 수경 채소·과일 품목. 새 판정 대상.
        case stage(ProductionEntry)
        /// 대응표에 없는 기존 수경 아이템. 현재 6~8단계가 모두 과일 6~8에 대응돼 실제로는 나오지 않는다. 기존 합치기에 위임.
        case legacyUnmapped(Item)
        /// 수경 외 칸. 기존 합치기에 위임.
        case notTarget

        public var entry: ProductionEntry? {
            if case .stage(let entry) = self { return entry }
            return nil
        }

        /// 새 판정이 아니라 기존 합치기가 맡아야 하는지.
        public var delegatesToLegacy: Bool {
            if case .stage = self { return false }
            return true
        }
    }

    /// 두 칸 합치기 판정.
    public enum MergeOutcome: Hashable, Sendable {
        /// 합쳐져 이 칸이 된다.
        case merged(Cell)
        /// 같은 수경 품목이지만 다음 단계가 열려 있지 않아(또는 12단계라) 합칠 수 없다. 기존 합치기로 우회하지 않는다.
        case blocked
        /// 새 판정 대상이 아니거나 서로 다른 품목. 기존 합치기에 위임.
        case notApplicable
    }

    /// 계열별 검증 결과.
    public struct Validation: Hashable, Sendable {
        public let line: ProductionLine
        /// 1단계부터 연속으로 열린 단계 수.
        public let openCount: Int
        /// 원화 키가 없는 단계(1...12 중).
        public let missingLevels: [Int]
        /// 연속 구간 뒤에 원화는 있지만 중간 구멍 때문에 닫힌 단계.
        public let strandedLevels: [Int]

        public var isComplete: Bool { openCount == ProductionLine.maximumLevel }
        public var hasGap: Bool { !strandedLevels.isEmpty }
    }

    // MARK: 칸 분류

    public static func classify(_ cell: Cell) -> Classification {
        switch cell {
        case .item(let item):
            guard item.chain == .hydrofarm else { return .notTarget }
            if let id = ProductionCatalog.id(forLegacy: item),
               let entry = ProductionCatalog.entry(id: id), lines.contains(entry.line) {
                return .stage(entry)
            }
            return .legacyUnmapped(item)
        case .kitchen(let kitchen):
            if let entry = kitchen.production, lines.contains(entry.line) { return .stage(entry) }
            return .notTarget
        default:
            return .notTarget
        }
    }

    /// 수경 채소·과일 품목이면 그 항목. 아니면 nil.
    public static func entry(of cell: Cell) -> ProductionEntry? { classify(cell).entry }

    // MARK: 열린 단계

    /// 1단계부터 연속으로 원화 키가 있는 단계 수. 수경 외 계열도 같은 규칙으로 계산한다.
    public static func openCount(line: ProductionLine, availableArtKeys: Set<String>) -> Int {
        var count = 0
        for entry in ProductionCatalog.entries where entry.line == line {
            guard availableArtKeys.contains(entry.artKey) else { break }
            count = entry.level
        }
        return count
    }

    /// 선택한 계열만의 열린 단계 목록(1단계부터, 연속). 수경 계열이 아니면 빈 배열.
    public static func entries(line: ProductionLine, availableArtKeys: Set<String>) -> [ProductionEntry] {
        guard lines.contains(line) else { return [] }
        let open = openCount(line: line, availableArtKeys: availableArtKeys)
        return ProductionCatalog.entries.filter { $0.line == line && $0.level <= open }
    }

    /// 해당 품목이 열려 있는지.
    public static func isOpen(_ entry: ProductionEntry, availableArtKeys: Set<String>) -> Bool {
        lines.contains(entry.line)
            && entry.level <= openCount(line: entry.line, availableArtKeys: availableArtKeys)
    }

    // MARK: 합치기

    /// 같은 수경 품목 둘을 합친 결과 칸. 다음 단계가 열려 있지 않거나 12단계면 nil.
    public static func mergedCell(of entry: ProductionEntry, availableArtKeys: Set<String>) -> Cell? {
        guard isOpen(entry, availableArtKeys: availableArtKeys),
              let nextID = entry.mergedID,
              let next = ProductionCatalog.entry(id: nextID),
              isOpen(next, availableArtKeys: availableArtKeys) else { return nil }
        return Cell(ingredientID: nextID)
    }

    /// 칸 하나 기준의 합치기 결과. 새 판정 대상이 아니면 nil.
    public static func mergedCell(of cell: Cell, availableArtKeys: Set<String>) -> Cell? {
        entry(of: cell).flatMap { mergedCell(of: $0, availableArtKeys: availableArtKeys) }
    }

    /// 두 칸 합치기 판정. 같은 품목 둘이어야 하고, 열리지 않은 칸이 끼면 합치지 않는다.
    public static func mergeOutcome(_ a: Cell, _ b: Cell, availableArtKeys: Set<String>) -> MergeOutcome {
        guard let first = entry(of: a), let second = entry(of: b), first == second else {
            return .notApplicable
        }
        guard let result = mergedCell(of: first, availableArtKeys: availableArtKeys) else { return .blocked }
        return .merged(result)
    }

    // MARK: 검증

    public static func validation(line: ProductionLine, availableArtKeys: Set<String>) -> Validation {
        let open = openCount(line: line, availableArtKeys: availableArtKeys)
        let all = ProductionCatalog.entries.filter { $0.line == line }
        let missing = all.filter { !availableArtKeys.contains($0.artKey) }.map(\.level)
        let stranded = all.filter { $0.level > open && availableArtKeys.contains($0.artKey) }.map(\.level)
        return Validation(line: line, openCount: open, missingLevels: missing, strandedLevels: stranded)
    }

    /// 수경 계열(채소·과일) 전체 검증. 계열 순서는 `lines`.
    public static func validations(availableArtKeys: Set<String>) -> [Validation] {
        lines.map { validation(line: $0, availableArtKeys: availableArtKeys) }
    }
}
