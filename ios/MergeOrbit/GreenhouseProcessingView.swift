import SwiftUI
import MergeOrbitCore

extension ProcessedItem {
    var displayName: String {
        switch self {
        case .tomatoBerryJuice: "토마토 베리 주스"
        }
    }
}

struct ProcessedItemArt: View {
    let item: ProcessedItem

    var body: some View {
        switch item {
        case .tomatoBerryJuice:
            Image(decorative: "tomato-berry-juice")
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

/// Shared content for the greenhouse device and the processed-item recipe.
struct GreenhouseProcessingView: View {
    let store: GameStore
    let item: ProcessedItem
    let openIngredient: (Item) -> Void

    @State private var message: String?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(item.ingredients, id: \.self) { ingredient in
                    Button {
                        openIngredient(ingredient)
                    } label: {
                        RecipeMaterialCard(title: ingredient.name, axis: .vertical, height: 78) {
                            ItemArt(name: ingredient.assetName)
                        }
                    }
                    .buttonStyle(ClayPressStyle(depth: 0))
                    .accessibilityLabel("\(ingredient.name) 한 개")
                    .accessibilityHint("제작법 열기")
                }

                RecipeMaterialCard(axis: .vertical, height: 78) {
                    ProcessedItemArt(item: item)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("결과, \(item.displayName) 한 개")
            }

            if store.game.isProcessingUnlocked {
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    let phase = store.greenhousePhase(at: clock.date)
                    status(for: phase)
                    controls(for: phase)
                    feedback(for: phase)
                }
            } else {
                status(for: .idle)
                Text("온실을 완공하면 가공할 수 있어요.")
                    .font(.footnote)
                    .frame(minHeight: 44)
                feedback(for: .idle, locked: true)
            }
        }
    }

    private var hasIngredients: Bool {
        store.greenhouseInputs(for: item).count == item.ingredients.count
    }

    private func feedback(for phase: Processing.Phase, locked: Bool = false) -> some View {
        let text = message ?? (phase == .idle && !locked && !hasIngredients
                               ? "보드에 재료를 한 개씩 준비해 주세요." : nil)
        return Text(text ?? "")
            .font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .top)
            .accessibilityHidden(text == nil)
            .accessibilityAddTraits(.updatesFrequently)
    }

    private func status(for phase: Processing.Phase) -> some View {
        let label: String = switch phase {
        case .idle: "\(Int(store.game.processingDuration))초"
        case .running(let remaining): "\(Int(ceil(remaining)))초 남음"
        case .ready: "가공 완료"
        }
        return Text(label)
            .font(.footnote.monospacedDigit())
            .frame(maxWidth: .infinity, minHeight: 18)
            .accessibilityAddTraits(.updatesFrequently)
    }

    @ViewBuilder
    private func controls(for phase: Processing.Phase) -> some View {
        switch phase {
        case .idle:
            action("가공 시작", phase: .idle) {
                message = store.startGreenhouseProcessing(item) ? nil : "보드의 재료를 다시 확인해 주세요."
            }
            .disabled(!hasIngredients)
        case .running:
            action("가공 취소", phase: .running) {
                if store.cancelGreenhouseProcessing() {
                    message = nil
                } else if case .running = store.greenhousePhase(at: .now) {
                    message = "재료를 돌려받으려면 보드나 창고에 두 칸이 필요해요."
                } else {
                    message = nil
                }
            }
        case .ready:
            action("수령", phase: .ready) {
                switch store.claimGreenhouseProcessing() {
                case .claimed: message = nil
                case .boardFull: message = "보드에 빈 칸을 만들면 수령할 수 있어요."
                case .notReady: message = nil
                }
            }
        }
    }

    private enum ActionPhase: Hashable {
        case idle, running, ready
    }

    private func action(_ title: LocalizedStringKey, phase: ActionPhase, perform: @escaping () -> Void) -> some View {
        BoundedClayAction(actionID: phase,
                          style: ClayActionStyle(tone: .action, height: 44, surfaceTone: .mint),
                          action: perform) {
            Text(title)
        }
    }
}
