import SwiftUI
import MergeOrbitCore

struct ProcessedItemArt: View {
    let item: ProcessedItem

    var body: some View {
        Image(decorative: item == .tomatoBerryJuice ? "MoonR4-juice" : item.rawValue)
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
    private var spokenPhaseText: String {
        switch self {
        case .kitchen(_, .running), .legacy(_, .running): "작업 중"
        default: phaseText
        }
    }

    func status(emptyCount: Int) -> (visible: String, spoken: String, isReady: Bool) {
        switch self {
        case .kitchen(_, .ready), .legacy(_, .ready):
            let text = emptyCount == 0 ? "가공 완료 · 보드 빈칸 필요" : phaseText
            return (text, text, true)
        default:
            return (phaseText, spokenPhaseText, false)
        }
    }
}

struct ProcessingMachineGrid: View {
    let store: GameStore
    let open: (ProcessingMachine) -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.small, alignment: .top),
              count: textSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let timestamp = store.gameplayTime
            LazyVGrid(columns: columns, spacing: Theme.Spacing.small) {
                ForEach(ProcessingMachine.allCases, id: \.self) { machine in
                    let job = store.processingJob(for: machine, at: timestamp)
                    let isUnlocked = ProcessedItem.allCases.contains {
                        $0.machine == machine && store.game.isProcessingUnlocked($0)
                    } || KitchenCatalogBrowser.entries.contains {
                        ProcessingMachine.kitchenMachine(for: $0.id) == machine
                            && store.game.isKitchenProcessingUnlocked($0.id)
                    }
                    let idleStatus = isUnlocked ? "작업 대기" : "\(machine.unlockBuildingName) 완공 시 해금"
                    let phase = job.status(emptyCount: store.game.board.emptyCount)
                    let status = job.displayName.map {
                        (visible: "\($0) · \(phase.visible)", spoken: "\($0) · \(phase.spoken)")
                    } ?? (visible: idleStatus, spoken: idleStatus)

                    BoundedButton(actionID: machine, style: ClayPressStyle(depth: 0), action: { open(machine) }) {
                        VStack(spacing: Theme.Spacing.small) {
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
                        .padding(Theme.Inset.compact)
                        .frame(maxWidth: .infinity)
                        .background {
                            ClaySurface(radius: Theme.Radius.tile, tone: isUnlocked ? .mint : .locked, elevation: .low)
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
    static var boardSpaceHint: LocalizedStringKey { "보드에 빈 칸을 만들면 받을 수 있어요." }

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

    static func durationText(_ duration: TimeInterval) -> String {
        "가공 시간 \(Int(duration))초"
    }

    static func unlockText(for machine: ProcessingMachine) -> String {
        "\(machine.unlockBuildingName) 완공 시 해금"
    }

    static func unlockText(for item: ProcessedItem) -> String {
        let building = item.machine.unlockBuildingName
        if item == .mushroomGratin {
            return "\(building) 및 \(ProcessingMachine.pan.unlockBuildingName) 완공 시 해금"
        }
        return unlockText(for: item.machine)
    }
}

private struct ActiveProcessingJobLink: View {
    let job: ProcessingJob
    let name: String
    let emptyCount: Int
    let open: () -> Void

    var body: some View {
        let status = job.status(emptyCount: emptyCount)
        VStack(spacing: Theme.Spacing.small) {
            Text("\(name) · \(status.visible)")
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityHidden(status.isReady)
            Button("\(name) 작업 보기", action: open)
                .buttonStyle(ClayActionStyle(tone: .action, height: Theme.Touch.minimum))
                .accessibilityValue(status.isReady ? status.spoken : "")
        }
    }
}

private struct RecipeUnlockCondition: View {
    let condition: String
    let unlocked: Bool

    var body: some View {
        Text("\(condition) · \(unlocked ? "해금됨" : "잠김")")
    }
}

extension View {
    @ViewBuilder
    func recipeIngredientFocus(_ focus: AccessibilityFocusState<Cell?>.Binding?, cell: Cell) -> some View {
        if let focus {
            self.accessibilityFocused(focus, equals: cell)
        } else {
            self
        }
    }
}

/// Shared by the processing station, orders and the board.
struct GreenhouseProcessingView: View {
    let store: GameStore
    let item: ProcessedItem
    let openIngredient: (Item) -> Void
    let openActiveRecipe: (ProcessedItem) -> Void
    let openKitchenRecipe: (Cell) -> Void
    var catalogFocus: AccessibilityFocusState<Cell?>.Binding? = nil

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var failure: ActionPhase?

    private var hasIngredients: Bool {
        let quantities = Dictionary(item.ingredients.map { ($0, 1) }, uniquingKeysWith: +)
        return quantities.allSatisfy { store.game.board.count(of: $0.key) >= $0.value }
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.small) {
            RecipeMaterialCard(title: item.machine.displayName) {
                ProcessedItemArt(item: item)
            }

            let committed = catalogFocus == nil && item == .cometSorbet ? store.game.committedProcessingIngredients(for: item) : nil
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

            Group {
                if catalogFocus != nil {
                    Text(ProcessingPresentation.durationText(store.game.processingDuration(for: item.machine)))
                    RecipeUnlockCondition(
                        condition: ProcessingPresentation.unlockText(for: item),
                        unlocked: store.game.isProcessingUnlocked(item)
                    )
                } else {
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
                            ActiveProcessingJobLink(job: job, name: name, emptyCount: store.game.board.emptyCount) {
                                openKitchenRecipe(active)
                            }
                        } else if case .legacy(let activeItem, _) = job, activeItem != item {
                            ActiveProcessingJobLink(job: job, name: activeItem.displayName,
                                                    emptyCount: store.game.board.emptyCount) {
                                openActiveRecipe(activeItem)
                            }
                        } else if isUnlocked {
                            let needsBoardSpace = actionPhase == .ready && store.game.board.emptyCount == 0
                            Text(phase == .idle
                                 ? ProcessingPresentation.durationText(store.game.processingDuration(for: item.machine))
                                 : needsBoardSpace ? "가공 완료" : ProcessingPresentation.phaseText(phase))
                                .font(.footnote.monospacedDigit())
                                .accessibilityAddTraits(.updatesFrequently)
                                .onChange(of: actionPhase) { _, _ in failure = nil }
                            if needsBoardSpace {
                                Text(ProcessingPresentation.boardSpaceHint)
                            } else {
                                controls(for: actionPhase)
                            }
                            if let failure, actionPhase != .ready, failure == actionPhase {
                                Text(failure == .idle
                                     ? "보드의 재료를 다시 확인해 주세요."
                                     : "재료를 돌려받으려면 보드나 창고에 두 칸이 필요해요.")
                                    .accessibilityAddTraits(.updatesFrequently)
                            }
                        }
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
        if catalogFocus != nil {
            detail = "필요 \(required)개"
        } else if isCommitted {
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
            .frame(minHeight: catalogFocus == nil ? nil : Theme.Touch.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(ingredient.name)
        .accessibilityValue(detail)
        .accessibilityHint("재료 제작법 보기")
        .recipeIngredientFocus(catalogFocus, cell: .item(ingredient))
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
            let contact = store.processingJobContact(for: item.machine)
            action("가공 취소", phase: phase, contact: contact) {
                if store.cancelProcessing(item, contact: contact) {
                    failure = nil
                } else if case .running = store.processingPhase(for: item.machine, at: store.gameplayTime) {
                    failure = .running
                } else {
                    failure = nil
                }
            }
        case .ready:
            let contact = store.processingJobContact(for: item.machine)
            action("받기", phase: phase, contact: contact) {
                store.claimProcessing(item, contact: contact)
            }
        }
    }

    private enum ActionPhase: Hashable {
        case idle, running, ready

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
        let startRevision: Int?
        let contact: GameStore.ProcessingJobContact?
    }

    private func action(_ title: LocalizedStringKey, phase: ActionPhase,
                        contact: GameStore.ProcessingJobContact? = nil,
                        perform: @escaping () -> Void) -> some View {
        let startRevision = phase == .idle ? store.restoreRevision : nil
        return BoundedClayAction(actionID: ActionID(item: item, phase: phase, startRevision: startRevision,
                                                    contact: contact),
                          style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: .mint),
                          isCurrent: {
            guard ActionPhase(store.processingPhase(for: item.machine, at: store.gameplayTime)) == phase else { return false }
            if phase == .idle {
                return startRevision == store.restoreRevision
                    && store.game.isProcessingUnlocked(item) && hasIngredients
            }
            return contact == store.processingJobContact(for: item.machine)
                && store.game.processingItem(for: item.machine) == item
                && (phase != .ready || store.game.board.emptyCount > 0)
        }, action: perform) {
            Text(title)
        }
    }
}

@MainActor
final class KitchenRestartGuard {
    private var deadlines: [String: ContinuousClock.Instant] = [:]

    func recordCancellation(of outputID: String) {
        let now = ContinuousClock.now
        deadlines = deadlines.filter { $0.value > now }
        deadlines[outputID] = now.advanced(by: .milliseconds(350))
    }

    func allowsStart(of outputID: String) -> Bool {
        guard let deadline = deadlines[outputID] else { return true }
        return ContinuousClock.now >= deadline
    }
}

struct KitchenRecipeView: View {
    let store: GameStore
    let outputID: String
    let output: Cell
    let machine: ProcessingMachine
    let openIngredient: (Cell) -> Void
    let openActiveRecipe: (Cell) -> Void
    let restartGuard: KitchenRestartGuard
    var catalogFocus: AccessibilityFocusState<Cell?>.Binding? = nil

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var failure: Failure?

    private var requirements: [KitchenRequirement] { store.kitchenRequirements(for: outputID) }

    private var hasIngredients: Bool {
        !requirements.isEmpty && requirements.allSatisfy { store.boardCount(of: $0.cell) >= $0.quantity }
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.small) {
            RecipeMaterialCard(title: machine.displayName) {
                OrderProductArt(cell: output)
            }

            ForEach(requirements) { requirement in
                ingredientRow(requirement.cell, required: requirement.quantity)
            }

            Group {
                if catalogFocus != nil {
                    Text(ProcessingPresentation.durationText(store.game.kitchenProcessingDuration(for: machine)))
                    RecipeUnlockCondition(
                        condition: ProcessingPresentation.unlockText(for: machine),
                        unlocked: store.game.isKitchenProcessingUnlocked(outputID)
                    )
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let timestamp = store.gameplayTime
                        let job = store.processingJob(for: machine, at: timestamp)
                        let unlocked = store.game.isKitchenProcessingUnlocked(outputID)
                        if !unlocked {
                            Text(ProcessingPresentation.unlockText(for: machine))
                        }
                        switch job {
                        case .kitchen(let active, let phase) where active == outputID:
                            let actionPhase = ActionPhase(phase)
                            let needsBoardSpace = actionPhase == .ready && store.game.board.emptyCount == 0
                            Text(needsBoardSpace ? "가공 완료" : job.phaseText)
                                .font(.footnote.monospacedDigit())
                                .accessibilityAddTraits(.updatesFrequently)
                                .onChange(of: actionPhase) { _, _ in failure = nil }
                            if needsBoardSpace {
                                Text(ProcessingPresentation.boardSpaceHint)
                            } else {
                                controls(for: actionPhase)
                            }
                            if case .cancellation(let message) = failure, actionPhase == .running {
                                Text(message)
                            }
                        case .kitchen(let active, _):
                            if let cell = Cell(ingredientID: active), let name = job.displayName {
                                ActiveProcessingJobLink(job: job, name: name, emptyCount: store.game.board.emptyCount) {
                                    openActiveRecipe(cell)
                                }
                            }
                        case .legacy(let active, _):
                            ActiveProcessingJobLink(job: job, name: active.displayName,
                                                    emptyCount: store.game.board.emptyCount) {
                                openActiveRecipe(.processed(active))
                            }
                        case .idle:
                            if unlocked {
                                Text(ProcessingPresentation.durationText(store.game.kitchenProcessingDuration(for: machine)))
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
                }
            }
            .font(.footnote)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ingredientDetail(_ cell: Cell, required: Int) -> String {
        if catalogFocus != nil { return "필요 \(required)개" }
        let owned = store.boardCount(of: cell)
        let missing = max(0, required - owned)
        return "보드 \(owned) / 필요 \(required)" + (missing > 0 ? " · \(missing)개 부족" : " · 준비 완료")
    }

    @ViewBuilder
    private func ingredientRow(_ cell: Cell, required: Int) -> some View {
        let detail = ingredientDetail(cell, required: required)
        let name = cell.ingredientName
        let card = RecipeMaterialCard(title: name, detail: detail,
                                      symbol: OrderRecipePopup.opensRecipe(cell) && !textSize.isAccessibilitySize ? "chevron.right" : nil,
                                      artSize: textSize.isAccessibilitySize ? 32 : 44) {
            OrderProductArt(cell: cell)
        }
        if OrderRecipePopup.opensRecipe(cell) {
            Button { openIngredient(cell) } label: {
                card.frame(minHeight: catalogFocus == nil ? nil : Theme.Touch.minimum)
                    .contentShape(Rectangle())
            }
                .buttonStyle(ClayPressStyle(depth: 0))
                .accessibilityLabel(name)
                .accessibilityValue(detail)
                .accessibilityHint("재료 제작법 보기")
                .recipeIngredientFocus(catalogFocus, cell: cell)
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
            let contact = store.processingJobContact(for: machine)
            action("가공 취소", phase: phase, contact: contact) {
                if store.cancelKitchenProcessing(outputID, contact: contact) {
                    // The start button replaces cancel in the same touch area.
                    restartGuard.recordCancellation(of: outputID)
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
            let contact = store.processingJobContact(for: machine)
            action("받기", phase: phase, contact: contact) {
                store.claimKitchenProcessing(outputID, contact: contact)
            }
        }
    }

    private enum Failure {
        case idle, cancellation(String)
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
        let startRevision: Int?
        let contact: GameStore.ProcessingJobContact?
    }

    private func action(_ title: LocalizedStringKey, phase: ActionPhase,
                        contact: GameStore.ProcessingJobContact? = nil,
                        perform: @escaping () -> Void) -> some View {
        let startRevision = phase == .idle ? store.restoreRevision : nil
        return BoundedClayAction(actionID: ActionID(outputID: outputID, phase: phase, startRevision: startRevision,
                                                    contact: contact),
                          style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: .mint),
                          isCurrent: {
            switch (phase, store.processingJob(for: machine, at: store.gameplayTime)) {
            case (.idle, .idle):
                startRevision == store.restoreRevision
                    && restartGuard.allowsStart(of: outputID)
                    && store.game.isKitchenProcessingUnlocked(outputID) && hasIngredients
            case (.running, .kitchen(let active, .running)):
                active == outputID && contact == store.processingJobContact(for: machine)
            case (.ready, .kitchen(let active, .ready)):
                active == outputID && contact == store.processingJobContact(for: machine)
                    && store.game.board.emptyCount > 0
            default: false
            }
        }, action: perform) {
            Text(title)
        }
    }
}

/// 수경 농장 채소·과일 재료 제작법. 기존 수경 아이템(1~8)과 신규 채소·과일 모두 `HydroFarmStages.entry`로 같은 화면을 쓴다.
/// 두 계열에서 그림이 준비된 단계를 보여 주고 현재 단계를 표시한다.
struct HydroFarmIngredientRecipeView: View {
    let entry: ProductionEntry
    var ownedCount: Int? = nil
    let focus: AccessibilityFocusState<Cell?>.Binding
    let openStage: (Cell) -> Void

    private var currentStageAccessibilityValue: String {
        guard entry.line == .vegetable, entry.isMaxLevel else { return "현재 단계" }
        if let ownedCount {
            return "현재 단계, 보유 \(ownedCount)개, 최고 단계예요"
        }
        return "현재 단계, 최고 단계예요"
    }

    var body: some View {
        VStack(spacing: 12) {
            ForEach([ProductionLine.vegetable, .fruit], id: \.self) { line in
                let entries = HydroFarmStages.entries(line: line, availableArtKeys: HydroFarmStages.bundledArtKeys)
                if !entries.isEmpty {
                    Text("\(line.lineName) 단계").font(.subheadline.bold())
                    ProductionStageGrid(stages: entries.map(ProductionStageGrid.Stage.init),
                                        currentID: entry.id, currentStageAccessibilityValue: currentStageAccessibilityValue,
                                        focus: focus, openStage: openStage)
                }
            }
            let previous = HydroFarmStages.entries(line: entry.line, availableArtKeys: HydroFarmStages.bundledArtKeys)
                .first { $0.level == entry.level - 1 }
            RecipeStageSummary(name: entry.name, line: entry.line.lineName, level: entry.level,
                               previous: previous?.name, generator: "수경 농장")
        }
    }
}

struct ProductionStageGrid: View {
    struct Stage: Identifiable {
        let id: String
        let artKey: String
        let label: String
        let cell: Cell?

        init(_ entry: ProductionEntry) {
            id = entry.id
            artKey = entry.artKey
            label = "\(entry.line.lineName) \(entry.level)단계 \(entry.name)"
            cell = Cell(ingredientID: entry.id)
        }

        init(_ item: Item) {
            id = item.assetName
            artKey = item.assetName
            label = "Lv\(item.level) \(item.name)"
            cell = .item(item)
        }
    }

    let stages: [Stage]
    let currentID: String
    var currentStageAccessibilityValue = "현재 단계"
    let focus: AccessibilityFocusState<Cell?>.Binding
    let openStage: (Cell) -> Void

    var body: some View {
        let minimum = Theme.Touch.minimum
        let spacing: CGFloat = stages.count >= 12 ? 5 : Theme.Spacing.small
        let columns = stages.count >= 12
            ? [GridItem(.adaptive(minimum: minimum, maximum: 55), spacing: spacing)]
            : Array(repeating: GridItem(.flexible(minimum: minimum, maximum: 64), spacing: spacing), count: stages.count == 5 ? 5 : 4)
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(stages) { stage in
                let current = stage.id == currentID
                if !current, let cell = stage.cell {
                    Button { openStage(cell) } label: {
                        tile(stage, current: false)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ClayPressStyle(depth: 0))
                    .accessibilityLabel(stage.label)
                    .accessibilityHint("만드는 방법 보기")
                    .accessibilityFocused(focus, equals: cell)
                    .id(cell)
                } else {
                    tile(stage, current: current)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(stage.label)
                        .accessibilityValue(current ? currentStageAccessibilityValue : "")
                        .accessibilityAddTraits(current ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: stages.count >= 12 ? 328 : (stages.count == 5 ? 5 * 64 + 4 * spacing : 4 * 64 + 3 * spacing))
    }

    private func tile(_ stage: Stage, current: Bool) -> some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .frame(minHeight: Theme.Touch.minimum)
            .overlay {
                ItemArt(name: stage.artKey)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            }
            .clayTile(fill: ToyPlanetPanels.lavender, border: Moonlight.violet,
                      borderWidth: current ? 3 : 0)
    }
}

/// 비트 제작법 안내: 새싹 더블 터치(에너지 1개) → 비트 새싹 둘 합치기 → 비트.
struct BeetRecipeView: View {
    var body: some View {
        VStack(spacing: 10) {
            RecipeHero(name: ConvertedIngredient.beet.displayName) {
                OrderProductArt(cell: .converted(.beet))
            }
            RecipeMaterialCard(title: "새싹", detail: "재료 · 더블 터치 · 에너지 \(DoubleTouchConversion.energyCost)개") {
                OrderProductArt(cell: Cell(ingredientID: "vegetable-2") ?? .empty)
            }
            RecipeMaterialCard(title: ConvertedIngredient.beetSprout.displayName, detail: "변환") {
                OrderProductArt(cell: .converted(.beetSprout))
            }
            RecipeMaterialCard(title: ConvertedIngredient.beet.displayName, detail: "비트 새싹 두 개를 합쳐요") {
                OrderProductArt(cell: .converted(.beet))
            }
        }
    }
}

struct RecipeHero<Art: View>: View {
    let name: String
    @ViewBuilder let art: () -> Art

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 18) {
                Image(systemName: "sparkle").offset(y: 10)
                art().frame(width: 76, height: 76)
                Image(systemName: "sparkles").offset(y: -12)
            }
            .foregroundStyle(.orange)
            .accessibilityHidden(true)
            Text(name).font(.headline.bold())
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Moonlight.feature, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct RecipeStageSummary: View {
    let name: String
    let line: String
    let level: Int
    let previous: String?
    let generator: String

    var body: some View {
        VStack(spacing: 4) {
            Text("\(name) · \(line) \(level)단계").font(.headline.bold())
            if let previous {
                Text("\(previous) 두 개를 합쳐요")
            } else {
                Text("\(generator)에서 얻어요")
            }
        }
        .font(.subheadline.weight(.semibold))
        .multilineTextAlignment(.center)
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.82, green: 0.98, blue: 0.93), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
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
