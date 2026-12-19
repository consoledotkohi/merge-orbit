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

enum ProcessingJob: Equatable {
    case kitchen(String, Processing.KitchenPhase)
    case legacy(ProcessedItem, Processing.Phase)
    case idle

    var displayName: String? {
        switch self {
        case .kitchen(let outputID, _): KitchenCatalog.displayName(for: outputID) ?? outputID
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
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let timestamp = store.gameplayTime
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(ProcessingMachine.allCases, id: \.self) { machine in
                    let job = store.processingJob(for: machine, at: timestamp)
                    let isUnlocked = ProcessedItem.allCases.contains {
                        $0.machine == machine && store.game.isProcessingUnlocked($0)
                    } || KitchenCatalogBrowser.entries.contains {
                        ProcessingMachine.kitchenMachine(for: $0.id) == machine
                            && store.game.isKitchenProcessingUnlocked($0.id)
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
        case .kitchen(let outputID, _):
            if let cell = Cell(ingredientID: outputID) {
                OrderProductArt(cell: cell)
            }
        case .legacy(let item, _): ProcessedItemArt(item: item)
        case .idle:
            switch machine {
            case .mixer: ProcessedItemArt(item: .tomatoBerryJuice)
            case .oven: ProcessedItemArt(item: .roastedTomato)
            case .freezer: ProcessedItemArt(item: .cometSorbet)
            case .pan: ProcessedItemArt(item: .mushroomSaute)
            case .counter: Image(systemName: "fork.knife").font(.title2)
            }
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
    let openKitchenRecipe: (Cell) -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var failure: ActionPhase?

    private var hasIngredients: Bool {
        let quantities = Dictionary(item.ingredients.map { ($0, 1) }, uniquingKeysWith: +)
        return quantities.allSatisfy { store.game.board.count(of: $0.key) >= $0.value }
    }

    var body: some View {
        VStack(spacing: 8) {
            RecipeMaterialCard(title: item.machine.displayName) {
                ProcessedItemArt(item: item)
            }

            let committed = item == .cometSorbet ? store.game.committedProcessingIngredients(for: item) : nil
            let ingredients = committed ?? item.ingredients
            let quantities = Dictionary(ingredients.map { ($0, 1) }, uniquingKeysWith: +)
            ForEach(ingredients.indices, id: \.self) { index in
                let ingredient = ingredients[index]
                if !ingredients.prefix(index).contains(ingredient) {
                    ingredientButton(
                        ingredient, required: quantities[ingredient, default: 0], isCommitted: committed != nil
                    )
                }
            }

            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let timestamp = store.gameplayTime
                let job = store.processingJob(for: item.machine, at: timestamp)
                let phase = store.processingPhase(for: item.machine, at: timestamp)
                let actionPhase = ActionPhase(phase)
                let isUnlocked = store.game.isProcessingUnlocked(item)
                if !isUnlocked {
                    Text(ProcessingPresentation.unlockText(for: item))
                }
                if case .kitchen(let outputID, _) = job,
                   let active = Cell(ingredientID: outputID), let name = job.displayName {
                    Text("\(name) · \(job.phaseText)")
                        .accessibilityAddTraits(.updatesFrequently)
                    Button("\(name) 작업 보기") { openKitchenRecipe(active) }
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

    private func ingredientButton(_ ingredient: Item, required: Int, isCommitted: Bool) -> some View {
        let detail: String
        if isCommitted {
            detail = "넣은 재료 \(required)개"
        } else {
            let owned = store.game.board.count(of: ingredient)
            let missing = max(0, required - owned)
            detail = "보드 \(owned) / 필요 \(required)" + (missing > 0 ? " · \(missing)개 부족" : " · 준비 완료")
        }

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
                } else if case .running = store.processingPhase(for: item.machine, at: store.gameplayTime) {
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
            guard ActionPhase(store.processingPhase(for: item.machine, at: store.gameplayTime)) == phase else { return false }
            if phase == .idle {
                return store.game.isProcessingUnlocked(item) && hasIngredients
            }
            return store.game.processingItem(for: item.machine) == item
        }, action: perform) {
            Text(title)
        }
    }
}

struct KitchenRecipeView: View {
    let store: GameStore
    let outputID: String
    let output: Cell
    let machine: ProcessingMachine
    let openIngredient: (Cell) -> Void
    let openActiveRecipe: (Cell) -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var failure: Failure?

    private var requirements: [KitchenRequirement] { store.kitchenRequirements(for: outputID) }

    private var hasIngredients: Bool {
        !requirements.isEmpty && requirements.allSatisfy { store.boardCount(of: $0.cell) >= $0.quantity }
    }

    var body: some View {
        VStack(spacing: 8) {
            RecipeMaterialCard(title: machine.displayName) {
                OrderProductArt(cell: output)
            }

            ForEach(requirements) { requirement in
                ingredientRow(requirement.cell, required: requirement.quantity)
            }

            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let timestamp = store.gameplayTime
                let job = store.processingJob(for: machine, at: timestamp)
                let unlocked = store.game.isKitchenProcessingUnlocked(outputID)
                if !unlocked {
                    Text("\(machine.unlockBuildingName) 완공 시 해금")
                }
                switch job {
                case .kitchen(let active, let phase) where active == outputID:
                    let actionPhase = ActionPhase(phase)
                    Text(job.phaseText)
                        .font(.footnote.monospacedDigit())
                        .accessibilityAddTraits(.updatesFrequently)
                    controls(for: actionPhase)
                        .onChange(of: actionPhase) { _, _ in failure = nil }
                    if case .cancellation(let message) = failure, actionPhase == .running {
                        Text(message)
                    } else if case .ready = failure, actionPhase == .ready {
                        Text("보드에 빈 칸을 만들면 받을 수 있어요.")
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                case .kitchen(let active, _):
                    if let cell = Cell(ingredientID: active), let name = job.displayName {
                        activeJob(job, name: name) { openActiveRecipe(cell) }
                    }
                case .legacy(let active, _):
                    activeJob(job, name: active.displayName) { openActiveRecipe(.processed(active)) }
                case .idle:
                    if unlocked {
                        Text("가공 시간 \(Int(MergeGame.kitchenProcessingDuration))초")
                            .font(.footnote.monospacedDigit())
                        controls(for: .idle)
                            .onChange(of: job) { _, _ in failure = nil }
                        if case .idle = failure {
                            Text("보드의 재료를 다시 확인해 주세요.")
                                .accessibilityAddTraits(.updatesFrequently)
                        }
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
                                      symbol: OrderRecipePopup.opensRecipe(cell) && !textSize.isAccessibilitySize ? "chevron.right" : nil,
                                      artSize: textSize.isAccessibilitySize ? 32 : 44) {
            OrderProductArt(cell: cell)
        }
        if OrderRecipePopup.opensRecipe(cell) {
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

    @ViewBuilder
    private func controls(for phase: ActionPhase) -> some View {
        switch phase {
        case .idle:
            action("가공 시작", phase: phase) {
                failure = store.startKitchenProcessing(outputID) ? nil : .idle
            }
            .disabled(!hasIngredients)
        case .running:
            action("가공 취소", phase: phase) {
                if store.cancelKitchenProcessing(outputID) {
                    failure = nil
                } else if case .kitchen(let active, .running) = store.processingJob(for: machine, at: store.gameplayTime), active == outputID {
                    let reserved = requirements.reduce(0) { count, requirement in
                        if case .item = requirement.cell { return count }
                        return count + requirement.quantity
                    }
                    let message = store.game.board.emptyCount < reserved
                        ? "재료를 돌려받으려면 보드에 빈 칸 \(reserved)개가 필요해요."
                        : "돌려받을 재료를 놓을 보드나 창고 공간이 부족해요."
                    failure = .cancellation(message)
                    AccessibilityNotification.Announcement(message).post()
                } else {
                    failure = nil
                }
            }
        case .ready:
            action("받기", phase: phase) {
                switch store.claimKitchenProcessing(outputID) {
                case .claimed, .notReady: failure = nil
                case .boardFull: failure = .ready
                }
            }
        }
    }

    private enum Failure {
        case idle, cancellation(String), ready
    }

    private enum ActionPhase: Hashable {
        case idle, running, ready

        init(_ phase: Processing.KitchenPhase) {
            switch phase {
            case .running: self = .running
            case .ready: self = .ready
            }
        }
    }

    private struct ActionID: Hashable {
        let outputID: String
        let phase: ActionPhase
    }

    private func action(_ title: LocalizedStringKey, phase: ActionPhase, perform: @escaping () -> Void) -> some View {
        BoundedClayAction(actionID: ActionID(outputID: outputID, phase: phase),
                          style: ClayActionStyle(tone: .action, height: 44, surfaceTone: .mint),
                          isCurrent: {
            switch (phase, store.processingJob(for: machine, at: store.gameplayTime)) {
            case (.idle, .idle): store.game.isKitchenProcessingUnlocked(outputID) && hasIngredients
            case (.running, .kitchen(let active, .running)), (.ready, .kitchen(let active, .ready)): active == outputID
            default: false
            }
        }, action: perform) {
            Text(title)
        }
    }
}

/// 수경 농장 채소·과일 재료 제작법. 기존 수경 아이템(1~8)과 신규 채소·과일 모두 `HydroFarmStages.entry`로 같은 화면을 쓴다.
/// 선택한 계열의 열린 단계만 보여 주고 현재 단계를 표시한다.
struct HydroFarmIngredientRecipeView: View {
    let entry: ProductionEntry

    private var stages: [ProductionEntry] {
        HydroFarmStages.entries(line: entry.line, availableArtKeys: HydroFarmStages.bundledArtKeys)
    }

    var body: some View {
        VStack(spacing: 8) {
            // 현재 단계 숫자는 눈에 보이는 문구에만 붙인다. VoiceOver의 현재 단계는 아래 칸 하나만 읽는다.
            Text("\(entry.line.generatorName) · 첫 묶음 이후 채소·과일 무작위 · 현재 \(entry.level)단계")
                .accessibilityLabel("\(entry.line.generatorName) · 첫 묶음 이후 채소·과일 무작위")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ProductionStageGrid(stages: stages, currentEntry: entry)
        }
    }
}

struct ProductionStageGrid: View {
    let stages: [ProductionEntry]
    let currentEntry: ProductionEntry

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let columnCount = textSize.isAccessibilitySize ? 2 : 4
        let spacing: CGFloat = 8
        let columns = Array(repeating: GridItem(.flexible(), spacing: spacing), count: columnCount)
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(stages, id: \.id) { stage in
                let current = stage.id == currentEntry.id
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
        .frame(maxWidth: CGFloat(columnCount) * 64 + CGFloat(columnCount - 1) * spacing)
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
