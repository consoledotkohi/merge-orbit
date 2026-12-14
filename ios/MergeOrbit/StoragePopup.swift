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
    private static let lockInk = Color(red: 91.0 / 255, green: 74.0 / 255, blue: 133.0 / 255)
    private static let cream = Color(red: 1, green: 0.96, blue: 0.91)
    private static let rim = Color(red: 0.92, green: 0.57, blue: 0.81)
    private static let gold = Color(red: 0.82, green: 0.46, blue: 0.06)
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
                    .background(tile(Self.cream, edge: Self.ink.opacity(0.14)))
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(index + 1)번 칸, \(item.name) \(item.level)단계 꺼내기")
            .accessibilityIdentifier("storage.item.\(index)")
        } else if index < game.storageCapacity {
            tile(Self.cream, edge: Self.ink.opacity(0.14))
                .frame(width: side, height: side)
                .accessibilityLabel("\(index + 1)번 칸, 비어 있음")
                .accessibilityIdentifier("storage.empty.\(index)")
        } else if index == game.storageCapacity, let cost = game.storageExpansionCost {
            Button {
                quote = ExpansionQuote(capacity: index, cost: cost)
                confirmsExpansion = true
            } label: {
                VStack(spacing: 2) {
                    Image("topbar-credit").resizable().scaledToFit()
                        .frame(width: 16, height: 16)
                        .clipShape(Circle())
                    Text(cost.formatted())
                        .font(.system(size: min(priceSize, side * 0.26), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 3)
                }
                .frame(width: side, height: side)
                .background(tile(Color(red: 1, green: 0.90, blue: 0.68), edge: Self.gold, lineWidth: 2))
                .contentShape(Rectangle())
            }
            .disabled(!game.canExpandStorage)
            .accessibilityLabel("\(index + 1)번 칸 확장, 금화 \(cost.formatted())")
            .accessibilityIdentifier("storage.expand")
        } else {
            Image(systemName: "lock.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Self.lockInk)
                .frame(width: side, height: side)
                .background(tile(Color(red: 0.84, green: 0.77, blue: 0.91), edge: Self.lockInk.opacity(0.27)))
                .accessibilityLabel("\(index + 1)번 칸, 잠김")
                .accessibilityIdentifier("storage.locked.\(index)")
        }
    }

    private func tile(_ color: Color, edge: Color, lineWidth: CGFloat = 1) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return shape.fill(color.gradient)
            .overlay { shape.strokeBorder(edge, lineWidth: lineWidth) }
            .shadow(color: edge.opacity(0.28), radius: 1, y: 2)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color(red: 0.66, green: 0.18, blue: 0.43).gradient, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("창고 닫기")
        .accessibilityIdentifier("storage.close")
    }
}
