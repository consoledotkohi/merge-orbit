import SwiftUI
import MergeOrbitCore

struct ProcessedItemArt: View {
    let item: ProcessedItem

    var body: some View {
        Image(decorative: item.rawValue)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct KitchenOutputArt: View {
    let item: KitchenBoardItem

    var body: some View {
        Image(decorative: item.artKey)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// 기기 하나의 현재 작업. 믹서기는 ABC > 기존 작업 > 대기 순서로 판정한다.
enum ProcessingJob: Equatable {
    case kitchen(KitchenBoardItem, Processing.KitchenPhase)
    case legacy(ProcessedItem, Processing.Phase)
    case idle

    var displayName: String? {
        switch self {
        case .kitchen(let item, _): item.displayName
        case .legacy(let item, _): item.displayName
        case .idle: nil
        }
    }

    var phaseText: String {
        switch self {
        case .kitchen(_, .running(_, let remaining)): ProcessingPresentation.remainingText(remaining)
        case .kitchen(_, .ready): "수령 가능"
        case .legacy(_, let phase): ProcessingPresentation.phaseText(phase)
        case .idle: "작업 대기"
        }
    }

    /// 읽어 주는 값은 초 단위로 바뀌지 않게 진행 중을 "작업 중"으로 줄인다.
    var spokenPhaseText: String {
        switch self {
        case .kitchen(_, .running), .legacy(_, .running): "작업 중"
        default: phaseText
        }
    }
}

struct ProcessingMachineGrid: View {
    let store: GameStore
    let open: (ProcessingMachine) -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top),
              count: textSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { clock in
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(ProcessingMachine.allCases, id: \.self) { machine in
                    let job = store.processingJob(for: machine, at: clock.date)
                    let isUnlocked = ProcessedItem.allCases.contains {
                        $0.machine == machine && store.game.isProcessingUnlocked($0)
                    }
                    let idleStatus = isUnlocked ? "작업 대기" : "\(machine.unlockBuildingName) 완공 시 해금"
                    let status = job.displayName.map {
                        (visible: "\($0) · \(job.phaseText)", spoken: "\($0) · \(job.spokenPhaseText)")
                    } ?? (visible: idleStatus, spoken: idleStatus)

                    BoundedButton(actionID: machine, style: ClayPressStyle(depth: 0), action: { open(machine) }) {
                        VStack(spacing: 8) {
                            jobArt(job, machine: machine)
                                .frame(width: 66, height: 66)
                            Text(machine.displayName)
                                .font(.jua(.headline))
                            Text(status.visible)
                                .font(.footnote.monospacedDigit())
                                .accessibilityHidden(true)
                        }
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(6)
                        .frame(maxWidth: .infinity)
                        .background {
                            ClaySurface(radius: 14, tone: isUnlocked ? .mint : .locked, elevation: .low)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(machine.displayName)
                    .accessibilityValue(status.spoken)
                    .accessibilityHint("레시피 보기")
                }
            }
        }
    }

    @ViewBuilder
    private func jobArt(_ job: ProcessingJob, machine: ProcessingMachine) -> some View {
        switch job {
        case .kitchen(let item, _): KitchenOutputArt(item: item)
        case .legacy(let item, _): ProcessedItemArt(item: item)
        case .idle: ProcessedItemArt(item: representative(for: machine))
        }
    }

    private func representative(for machine: ProcessingMachine) -> ProcessedItem {
        switch machine {
        case .mixer: .tomatoBerryJuice
        case .oven: .roastedTomato
        case .freezer: .cometSorbet
        case .pan: .mushroomSaute
        }
    }
}

enum ProcessingPresentation {
    /// 양수인 남은 시간은 최소 1초로 보이고, 0이면 호출하지 않고 곧바로 수령 가능으로 본다.
    static func remainingText(_ remaining: TimeInterval) -> String {
        "\(max(1, Int(ceil(remaining))))초 남음"
    }

    static func phaseText(_ phase: Processing.Phase) -> String {
        switch phase {
        case .idle: "작업 대기"
        case .running(let remaining): remainingText(remaining)
        case .ready: "수령 가능"
        }
    }

    static func unlockText(for item: ProcessedItem) -> String {
        let building = item.machine.unlockBuildingName
        if item == .mushroomGratin {
            return "\(building) 및 \(ProcessingMachine.pan.unlockBuildingName) 완공 시 해금"
        }
        return "\(building) 완공 시 해금"
    }
}

/// Shared by the processing station, orders and the board.
struct GreenhouseProcessingView: View {
    let store: GameStore
    let item: ProcessedItem
    let openIngredient: (Item) -> Void
    let openActiveRecipe: (ProcessedItem) -> Void
    let openKitchenRecipe: (KitchenBoardItem) -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var failure: ActionPhase?

    private var quantities: [Item: Int] {
        Dictionary(item.ingredients.map { ($0, 1) }, uniquingKeysWith: +)
    }

    private var hasIngredients: Bool {
        quantities.allSatisfy { store.game.board.count(of: $0.key) >= $0.value }
    }

    var body: some View {
        VStack(spacing: 8) {
            RecipeMaterialCard(title: item.machine.displayName) {
                ProcessedItemArt(item: item)
            }

            ForEach(item.ingredients.indices, id: \.self) { index in
                let ingredient = item.ingredients[index]
                if !item.ingredients.prefix(index).contains(ingredient) {
                    ingredientButton(ingredient)
                }
            }

            TimelineView(.periodic(from: .now, by: 1)) { clock in
                let job = store.processingJob(for: item.machine, at: clock.date)
                let phase = store.processingPhase(for: item.machine, at: clock.date)
                let actionPhase = ActionPhase(phase)
                let isUnlocked = store.game.isProcessingUnlocked(item)
                if !isUnlocked {
                    Text(ProcessingPresentation.unlockText(for: item))
                }
                if case .kitchen(let active, _) = job {
                    // ABC 작업이 먼저다. 이 기기의 기존 레시피에서는 시작·취소·수령을 숨긴다.
                    Text("\(active.displayName) · \(job.phaseText)")
                        .accessibilityAddTraits(.updatesFrequently)
                    Button("\(active.displayName) 작업 보기") { openKitchenRecipe(active) }
                        .buttonStyle(ClayActionStyle(tone: .action, height: 44))
                } else if case .legacy(let activeItem, _) = job, activeItem != item {
                    Text("\(activeItem.displayName) · \(job.phaseText)")
                        .accessibilityAddTraits(.updatesFrequently)
                    Button("\(activeItem.displayName) 작업 보기") { openActiveRecipe(activeItem) }
                        .buttonStyle(ClayActionStyle(tone: .action, height: 44))
                } else if isUnlocked {
                    Text(phase == .idle
                         ? "가공 시간 \(Int(store.game.processingDuration(for: item.machine)))초"
                         : ProcessingPresentation.phaseText(phase))
                        .font(.footnote.monospacedDigit())
                        .accessibilityAddTraits(.updatesFrequently)
                    controls(for: actionPhase)
                        .onChange(of: actionPhase) { _, _ in failure = nil }
                    if failure == actionPhase {
                        Text(actionPhase.failureText)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
            }
            .font(.footnote)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ingredientButton(_ ingredient: Item) -> some View {
        let required = quantities[ingredient, default: 0]
        let owned = store.game.board.count(of: ingredient)
        let missing = max(0, required - owned)
        let detail = "보드 \(owned) / 필요 \(required)" + (missing > 0 ? " · \(missing)개 부족" : " · 준비 완료")

        return Button { openIngredient(ingredient) } label: {
            RecipeMaterialCard(title: ingredient.name, detail: detail,
                               symbol: textSize.isAccessibilitySize ? nil : "chevron.right",
                               artSize: textSize.isAccessibilitySize ? 32 : 44) {
                ItemArt(name: ingredient.assetName)
            }
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(ingredient.name)
        .accessibilityValue(detail)
        .accessibilityHint("재료 제작법 보기")
    }

    @ViewBuilder
    private func controls(for phase: ActionPhase) -> some View {
        switch phase {
        case .idle:
            action("가공 시작", phase: phase) {
                failure = store.startProcessing(item) ? nil : .idle
            }
            .disabled(!hasIngredients)
        case .running:
            action("가공 취소", phase: phase) {
                if store.cancelProcessing(item) {
                    failure = nil
                } else if case .running = store.processingPhase(for: item.machine, at: .now) {
                    failure = .running
                } else {
                    failure = nil
                }
            }
        case .ready:
            action("받기", phase: phase) {
                switch store.claimProcessing(item) {
                case .claimed, .notReady: failure = nil
                case .boardFull: failure = .ready
                }
            }
        }
    }

    private enum ActionPhase: Hashable {
        case idle, running, ready

        var failureText: String {
            switch self {
            case .idle: "보드의 재료를 다시 확인해 주세요."
            case .running: "재료를 돌려받으려면 보드나 창고에 두 칸이 필요해요."
            case .ready: "보드에 빈 칸을 만들면 받을 수 있어요."
            }
        }

        init(_ phase: Processing.Phase) {
            switch phase {
            case .idle: self = .idle
            case .running: self = .running
            case .ready: self = .ready
            }
        }
    }

    private struct ActionID: Hashable {
        let item: ProcessedItem
        let phase: ActionPhase
    }

    private func action(_ title: LocalizedStringKey, phase: ActionPhase, perform: @escaping () -> Void) -> some View {
        BoundedClayAction(actionID: ActionID(item: item, phase: phase),
                          style: ClayActionStyle(tone: .action, height: 44, surfaceTone: .mint),
                          isCurrent: {
            guard ActionPhase(store.processingPhase(for: item.machine, at: .now)) == phase else { return false }
            if phase == .idle {
                return store.game.isProcessingUnlocked(item) && hasIngredients
            }
            return store.game.processingItem(for: item.machine) == item
        }, action: perform) {
            Text(title)
        }
    }
}

/// 믹서기 ABC 주스·스무디 상세. 재료 3~4종 수량과 부족분을 모두 보여 주고, 같은 기기의 작업 판정은 `processingJob`을 따른다.
struct KitchenMixerRecipeView: View {
    let store: GameStore
    let item: KitchenBoardItem
    let openIngredient: (Cell) -> Void
    let openActiveRecipe: (Cell) -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var failure: ActionPhase?

    private var requirements: [(cell: Cell, quantity: Int)] { store.kitchenRequirements(for: item) }

    private var hasIngredients: Bool {
        requirements.allSatisfy { store.boardCount(of: $0.cell) >= $0.quantity }
    }

    var body: some View {
        VStack(spacing: 8) {
            RecipeMaterialCard(title: ProcessingMachine.mixer.displayName) {
                KitchenOutputArt(item: item)
            }

            ForEach(requirements.indices, id: \.self) { index in
                ingredientRow(requirements[index].cell, required: requirements[index].quantity)
            }

            TimelineView(.periodic(from: .now, by: 1)) { clock in
                let job = store.processingJob(for: .mixer, at: clock.date)
                switch job {
                case .kitchen(let active, let phase) where active == item:
                    let actionPhase = ActionPhase(phase)
                    Text(job.phaseText)
                        .font(.footnote.monospacedDigit())
                        .accessibilityAddTraits(.updatesFrequently)
                    controls(for: actionPhase)
                        .onChange(of: actionPhase) { _, _ in failure = nil }
                    if failure == actionPhase {
                        Text(actionPhase.failureText)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                case .kitchen(let active, _):
                    activeJob(job, name: active.displayName) { openActiveRecipe(.kitchen(active)) }
                case .legacy(let active, _):
                    activeJob(job, name: active.displayName) { openActiveRecipe(.processed(active)) }
                case .idle:
                    if store.game.isKitchenProcessingUnlocked(item.id) {
                        Text("가공 시간 \(Int(MergeGame.kitchenProcessingDuration))초")
                            .font(.footnote.monospacedDigit())
                        controls(for: .idle)
                            .onChange(of: job) { _, _ in failure = nil }
                        if failure == .idle {
                            Text(ActionPhase.idle.failureText)
                                .accessibilityAddTraits(.updatesFrequently)
                        }
                    } else {
                        Text("\(ProcessingMachine.mixer.unlockBuildingName) 완공 시 해금")
                    }
                }
            }
            .font(.footnote)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func activeJob(_ job: ProcessingJob, name: String, open: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Text("\(name) · \(job.phaseText)")
                .accessibilityAddTraits(.updatesFrequently)
            Button("\(name) 작업 보기", action: open)
                .buttonStyle(ClayActionStyle(tone: .action, height: 44))
        }
    }

    @ViewBuilder
    private func ingredientRow(_ cell: Cell, required: Int) -> some View {
        let owned = store.boardCount(of: cell)
        let missing = max(0, required - owned)
        let detail = "보드 \(owned) / 필요 \(required)" + (missing > 0 ? " · \(missing)개 부족" : " · 준비 완료")
        let name = cell.ingredientName
        let card = RecipeMaterialCard(title: name, detail: detail,
                                      symbol: opensRecipe(cell) && !textSize.isAccessibilitySize ? "chevron.right" : nil,
                                      artSize: textSize.isAccessibilitySize ? 32 : 44) {
            OrderProductArt(cell: cell)
        }
        if opensRecipe(cell) {
            Button { openIngredient(cell) } label: { card }
                .buttonStyle(ClayPressStyle(depth: 0))
                .accessibilityLabel(name)
                .accessibilityValue(detail)
                .accessibilityHint("재료 제작법 보기")
        } else {
            card
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue(detail)
        }
    }

    /// 기존 팝업 path로 제작법을 열 수 있는 재료: 기존 아이템(얼음), 수경 채소·과일(사과·당근), 비트.
    private func opensRecipe(_ cell: Cell) -> Bool {
        switch cell {
        case .item: true
        case .kitchen: HydroFarmStages.entry(of: cell) != nil
        case .converted(let ingredient): ingredient == .beet
        default: false
        }
    }

    @ViewBuilder
    private func controls(for phase: ActionPhase) -> some View {
        switch phase {
        case .idle:
            action("가공 시작", phase: phase) {
                failure = store.startKitchenProcessing(item) ? nil : .idle
            }
            .disabled(!hasIngredients)
        case .running:
            action("가공 취소", phase: phase) {
                if store.cancelKitchenProcessing(item) {
                    failure = nil
                } else if case .kitchen(let active, .running) = store.processingJob(for: .mixer, at: .now), active == item {
                    failure = .running
                } else {
                    failure = nil
                }
            }
        case .ready:
            action("받기", phase: phase) {
                switch store.claimKitchenProcessing(item) {
                case .claimed, .notReady: failure = nil
                case .boardFull: failure = .ready
                }
            }
        }
    }

    private enum ActionPhase: Hashable {
        case idle, running, ready

        var failureText: String {
            switch self {
            case .idle: "보드의 재료를 다시 확인해 주세요."
            case .running: "재료를 돌려받을 보드 빈 칸이나 창고 자리가 부족해요."
            case .ready: "보드에 빈 칸을 만들면 받을 수 있어요."
            }
        }

        init(_ phase: Processing.KitchenPhase) {
            switch phase {
            case .running: self = .running
            case .ready: self = .ready
            }
        }
    }

    private struct ActionID: Hashable {
        let item: KitchenBoardItem
        let phase: ActionPhase
    }

    private func action(_ title: LocalizedStringKey, phase: ActionPhase, perform: @escaping () -> Void) -> some View {
        BoundedClayAction(actionID: ActionID(item: item, phase: phase),
                          style: ClayActionStyle(tone: .action, height: 44, surfaceTone: .mint),
                          isCurrent: {
            switch (phase, store.processingJob(for: .mixer, at: .now)) {
            case (.idle, .idle): store.isKitchenRecipeAvailable(item) && hasIngredients
            case (.running, .kitchen(let active, .running)), (.ready, .kitchen(let active, .ready)): active == item
            default: false
            }
        }, action: perform) {
            Text(title)
        }
    }
}

/// 수경 농장 채소·과일 재료 제작법. 선택한 계열의 열린 단계만 보여 주고 현재 단계를 표시한다.
struct HydroFarmIngredientRecipeView: View {
    let entry: ProductionEntry
    /// 기존 수경 6~8처럼 이 계열 안에 없는 칸을 볼 때는 현재 표시를 끈다.
    var marksCurrent = true

    @Environment(\.dynamicTypeSize) private var textSize

    private var stages: [ProductionEntry] {
        HydroFarmStages.entries(line: entry.line, availableArtKeys: HydroFarmStages.bundledArtKeys)
    }

    private var columnCount: Int { textSize.isAccessibilitySize ? 2 : 4 }
    private var tile: CGFloat { 64 }

    var body: some View {
        VStack(spacing: 8) {
            Text("\(entry.line.generatorName) · 첫 묶음 이후 채소·과일 무작위")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnCount)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(stages, id: \.id) { stage in
                    let current = marksCurrent && stage == entry
                    Color.clear.aspectRatio(1, contentMode: .fit)
                        .overlay { ItemArt(name: stage.artKey).frame(width: 44, height: 44) }
                        .clayTile(fill: ToyPlanetPanels.lavender, border: ToyPlanetPanels.panelGold,
                                  borderWidth: current ? 3 : 0)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(stage.line.lineName) \(stage.level)단계 \(stage.name)")
                        .accessibilityValue(current ? "현재 단계" : "")
                        .accessibilityAddTraits(current ? .isSelected : [])
                }
            }
            .frame(maxWidth: CGFloat(columnCount) * tile + CGFloat(columnCount - 1) * 8)
        }
    }
}

/// 기존 수경 농장 아이템(1~8) 제작법: 1~4는 채소 단계, 5~8은 과일 경로 뒤에 기존 6~8이 이어진다.
/// 합치기 안내는 `MergeGame.merge`를 기준으로 하므로 단계 목록은 `HydroFarmStages`와 기존 6~8 카탈로그만 쓴다.
struct HydroFarmLegacyRecipeView: View {
    private let entry: ProductionEntry?
    private let legacy: Item?

    /// 기존 수경 아이템 1~8.
    init(item: Item) {
        legacy = item
        entry = ProductionCatalog.id(forLegacy: item).flatMap(ProductionCatalog.entry(id:))
    }

    /// 신규 수경 채소·과일 칸. 과일은 기존 수경과 같은 단계 목록(과일 1~5 + 기존 6~8)을 본다.
    init(entry: ProductionEntry) {
        legacy = nil
        self.entry = entry
    }

    @Environment(\.dynamicTypeSize) private var textSize

    /// 기존 6~8단계(수경 대응표에 없는 이어지는 단계). 5단계(달빛 베리)까지는 과일 경로가 맡는다.
    private var tail: [Item] {
        let isFruitPath = entry?.line == .fruit || (legacy?.level ?? 0) >= 6
        guard isFruitPath else { return [] }
        return (6...ItemChain.hydrofarm.maximumLevel).map { Item(chain: .hydrofarm, level: $0) }
    }

    private var columnCount: Int { textSize.isAccessibilitySize ? 2 : 4 }

    var body: some View {
        VStack(spacing: 12) {
            if let entry {
                HydroFarmIngredientRecipeView(entry: entry)
            } else if let fruit = HydroFarmStages.entries(line: .fruit, availableArtKeys: HydroFarmStages.bundledArtKeys).last {
                // 기존 6~8단계: 과일 경로는 현재 표시 없이 보여 주고 아래 이어지는 단계에서 표시한다.
                HydroFarmIngredientRecipeView(entry: fruit, marksCurrent: false)
            }
            if !tail.isEmpty {
                Text("달빛 베리 다음 단계")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnCount)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(tail, id: \.level) { stage in
                        let current = stage == legacy
                        Color.clear.aspectRatio(1, contentMode: .fit)
                            .overlay { ItemArt(name: stage.assetName).frame(width: 44, height: 44) }
                            .clayTile(fill: ToyPlanetPanels.lavender, border: ToyPlanetPanels.panelGold,
                                      borderWidth: current ? 3 : 0)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("과일 \(stage.level)단계 \(stage.name)")
                            .accessibilityValue(current ? "현재 단계" : "")
                            .accessibilityAddTraits(current ? .isSelected : [])
                    }
                }
                .frame(maxWidth: CGFloat(columnCount) * 64 + CGFloat(columnCount - 1) * 8)
            }
        }
    }
}

/// 비트 제작법 안내: 새싹 더블 터치(에너지 1개) → 비트 새싹 둘 합치기 → 비트.
struct BeetRecipeView: View {
    @Environment(\.dynamicTypeSize) private var textSize

    private var sprout: Cell { Cell(ingredientID: "vegetable-2") ?? .empty }

    var body: some View {
        VStack(spacing: 10) {
            step(sprout, title: "새싹을 더블 터치",
                 detail: "에너지 \(DoubleTouchConversion.energyCost)개로 비트 새싹")
            arrow
            step(.converted(.beetSprout), title: "비트 새싹 둘 합치기", detail: "같은 재료 2개 필요")
            arrow
            step(.converted(.beet), title: ConvertedIngredient.beet.displayName, detail: "결과")
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.down")
            .foregroundStyle(ToyPlanetPanels.panelInk)
            .accessibilityHidden(true)
    }

    private func step(_ cell: Cell, title: String, detail: String) -> some View {
        RecipeMaterialCard(title: title, detail: detail, artSize: textSize.isAccessibilitySize ? 32 : 44) {
            OrderProductArt(cell: cell)
        }
    }
}

private extension Cell {
    var ingredientName: String {
        switch self {
        case .item(let item): item.name
        case .converted(let item): BoardIngredient.converted(item).displayName
        case .kitchen(let item): item.displayName
        case .processed(let item): item.displayName
        default: ""
        }
    }
}
