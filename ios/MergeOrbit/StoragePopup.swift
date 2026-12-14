import SwiftUI
import MergeOrbitCore

struct StoragePopup: View {
    let store: GameStore
    let close: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @AccessibilityFocusState private var titleFocused: Bool
    @ScaledMetric(relativeTo: .caption2) private var priceSize: CGFloat = 12
    @State private var quote: ExpansionQuote?
    @State private var confirmsExpansion = false
    @State private var showsBoardFull = false

    private struct ExpansionQuote {
        let capacity: Int
        let cost: Int
    }

    private static let ink = Color(red: 0.23, green: 0.12, blue: 0.33)
    private static let cream = Color(red: 1, green: 0.96, blue: 0.91)
    private static let rim = Color(red: 0.92, green: 0.57, blue: 0.81)
    private static let spacing: CGFloat = 8
    private static let panelInset: CGFloat = 18

    private var game: MergeGame { store.game }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width * 0.88, 340)
            let insets = geometry.safeAreaInsets
            let top = max(0, insets.bottom - insets.top)
            let bottom = max(0, insets.top - insets.bottom)
            ScrollView {
                panel(width: width)
                    .frame(minHeight: max(0, geometry.size.height - top - bottom))
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipped()
            .padding(.top, top)
            .padding(.bottom, bottom)
        }
        .background { Color.black.opacity(0.64).ignoresSafeArea() }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .onAppear { titleFocused = true }
        .alert("창고 확장", isPresented: $confirmsExpansion, presenting: quote) { quote in
            Button("취소", role: .cancel) { self.quote = nil }
            Button("구매") {
                self.quote = nil
                if store.expandStorage(quotedCapacity: quote.capacity) {
                    AccessibilityNotification.Announcement("창고가 \(quote.capacity + 1)칸으로 확장됐어요").post()
                }
            }
        } message: { quote in
            Text("금화 \(quote.cost.formatted())으로 창고를 \(quote.capacity + 1)칸으로 확장할까요?")
        }
        .alert("보드가 꽉 찼어요", isPresented: $showsBoardFull) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("보드에 빈 칸을 만든 다음 화물을 꺼내세요.")
        }
    }

    private func panel(width: CGFloat) -> some View {
        let columnCount = textSize.isAccessibilitySize ? 2 : 5
        let slot = textSize.isAccessibilitySize ? 64
            : max(44, floor((width - 2 * Self.panelInset - 4 * Self.spacing) / 5))
        return VStack(spacing: 12) {
            VStack(spacing: 3) {
                Text("화물 창고")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Text("\(game.storage.count)/\(game.storageCapacity)칸 사용 중")
                    .font(.subheadline)
                    .accessibilityLabel("\(game.storageCapacity)칸 중 \(game.storage.count)칸 사용 중")
                    .accessibilityIdentifier("storage.usage")
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(slot), spacing: Self.spacing), count: columnCount),
                      spacing: Self.spacing) {
                ForEach(0..<MergeGame.maximumStorageCapacity, id: \.self) { index in
                    cell(at: index, side: slot)
                }
            }

            if let cost = game.storageExpansionCost {
                let balance = game.station.credits
                VStack(spacing: 3) {
                    Text("보유 금화 \(balance.formatted())")
                        .accessibilityIdentifier("storage.balance")
                    if !game.canExpandStorage {
                        Text("금화 \((cost - balance).formatted()) 부족").bold()
                            .accessibilityIdentifier("storage.shortage")
                    }
                }
                .font(.footnote)
                .multilineTextAlignment(.center)
            }

            if let position = store.selected, case .item(let item) = game.board[position] {
                Button {
                    store.store(from: position)
                } label: {
                    Label("\(item.name) 넣기", systemImage: "tray.and.arrow.down")
                        .font(.subheadline.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .disabled(game.storage.count >= game.storageCapacity)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Self.ink)
        .padding(.horizontal, Self.panelInset)
        .padding(.vertical, Self.panelInset)
        .frame(width: width)
        .background {
            let shape = RoundedRectangle(cornerRadius: 28)
            shape.fill(Self.cream)
                .overlay { shape.strokeBorder(Self.rim.gradient, lineWidth: 8) }
                .shadow(color: .black.opacity(0.32), radius: 14, y: 8)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .topTrailing) {
            closeButton.offset(x: 4, y: -18)
        }
        .padding(.vertical, 24)
    }

    @ViewBuilder
    private func cell(at index: Int, side: CGFloat) -> some View {
        if game.storage.indices.contains(index) {
            let item = game.storage[index]
            Button {
                if game.board.emptyCount == 0 {
                    showsBoardFull = true
                } else {
                    store.retrieve(slot: index)
                }
            } label: {
                ItemArt(name: item.assetName)
                    .frame(width: side - 12, height: side - 12)
                    .frame(width: side, height: side)
                    .background { tile() }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(index + 1)번 칸, \(item.name) \(item.level)단계 꺼내기")
            .accessibilityIdentifier("storage.item.\(index)")
        } else if index < game.storageCapacity {
            tile()
                .frame(width: side, height: side)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(index + 1)번 칸, 비어 있음")
                .accessibilityIdentifier("storage.empty.\(index)")
        } else if index == game.storageCapacity, let cost = game.storageExpansionCost {
            Button {
                quote = ExpansionQuote(capacity: index, cost: cost)
                confirmsExpansion = true
            } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 3) {
                        Image(decorative: "clay-plus").resizable().scaledToFit()
                            .frame(width: 13, height: 13)
                        Image(decorative: "toy-planet-hud-coin").resizable().scaledToFit()
                            .frame(width: 16, height: 16)
                    }
                    Text(cost.formatted())
                        .font(.system(size: min(priceSize, side * 0.26), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 3)
                }
                .frame(width: side, height: side)
                .background { tile(selected: true) }
                .contentShape(Rectangle())
            }
            .disabled(!game.canExpandStorage)
            .accessibilityLabel("\(index + 1)번 칸 확장, 금화 \(cost.formatted())")
            .accessibilityIdentifier("storage.expand")
        } else {
            Image(decorative: "clay-lock")
                .resizable().scaledToFit()
                .frame(width: side * 0.54, height: side * 0.54)
                .frame(width: side, height: side)
                .background { tile() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(index + 1)번 칸, 잠김")
                .accessibilityIdentifier("storage.locked.\(index)")
        }
    }

    private func tile(selected: Bool = false) -> some View {
        Image(decorative: selected ? "clay-board-selected" : "clay-board-cell").resizable()
    }

    private var closeButton: some View {
        CloseButton(label: "창고 닫기", action: close)
            .accessibilityIdentifier("storage.close")
    }
}
