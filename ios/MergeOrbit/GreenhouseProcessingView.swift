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
        GeometryReader { proxy in
            Image(systemName: symbol)
                .font(.system(size: min(proxy.size.width, proxy.size.height) * 0.77, weight: .semibold))
                .foregroundStyle(ToyPlanetSurface.ink, ToyPlanetPanels.lavender)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var symbol: String {
        switch item {
        case .tomatoBerryJuice: "takeoutbag.and.cup.and.straw.fill"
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
            Text("온실 믹서기").font(.jua(20))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach(item.ingredients, id: \.self) { ingredient in
                    Button {
                        openIngredient(ingredient)
                    } label: {
                        VStack(spacing: 4) {
                            ItemArt(name: ingredient.assetName)
                                .frame(width: 44, height: 44)
                            Text("\(ingredient.name) ×1")
                                .font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 66)
                    }
                    .buttonStyle(ClayActionStyle(tone: .action, height: 70, surfaceTone: .cream))
                    .accessibilityLabel("\(ingredient.name) 한 개")
                    .accessibilityHint("제작법 열기")
                }

                VStack(spacing: 4) {
                    ProcessedItemArt(item: item)
                        .frame(width: 44, height: 44)
                    Text(item.displayName)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("결과, \(item.displayName) 한 개")
            }

            if store.game.isProcessingUnlocked {
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    controls(at: clock.date)
                }
                if let message {
                    Text(message)
                        .font(.footnote.weight(.semibold))
                        .accessibilityAddTraits(.updatesFrequently)
                }
            } else {
                Text("온실을 완공하면 가공할 수 있어요.")
                    .font(.footnote)
                duration
            }
        }
    }

    @ViewBuilder
    private func controls(at date: Date) -> some View {
        switch store.greenhousePhase(at: date) {
        case .idle:
            duration
            let available = store.greenhouseInputs(for: item).count == item.ingredients.count
            if !available {
                Text("보드에 재료를 한 개씩 준비해 주세요.")
                    .font(.footnote)
            }
            action("가공 시작") {
                message = store.startGreenhouseProcessing(item) ? nil : "보드의 재료를 다시 확인해 주세요."
            }
            .disabled(!available)
        case .running(let remaining):
            Text("가공 중 · \(Int(ceil(remaining)))초 남음")
                .font(.footnote.monospacedDigit())
                .accessibilityAddTraits(.updatesFrequently)
            action("가공 취소") {
                if store.cancelGreenhouseProcessing() {
                    message = nil
                } else if case .running = store.greenhousePhase(at: .now) {
                    message = "재료를 돌려받으려면 보드나 창고에 두 칸이 필요해요."
                } else {
                    message = nil
                }
            }
        case .ready:
            Text("가공 완료").font(.footnote.weight(.semibold))
            action("수령") {
                switch store.claimGreenhouseProcessing() {
                case .claimed: message = nil
                case .boardFull: message = "보드에 빈 칸을 만들면 수령할 수 있어요."
                case .notReady: message = nil
                }
            }
        }
    }

    private var duration: some View {
        Text("첫 가공 15초 · 이후 45초")
            .font(.footnote)
    }

    private func action(_ title: LocalizedStringKey, perform: @escaping () -> Void) -> some View {
        Button(title, action: perform)
            .buttonStyle(ClayActionStyle(tone: .action, height: 44, surfaceTone: .mint))
    }
}
