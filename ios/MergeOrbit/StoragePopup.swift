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

    private static let spacing: CGFloat = 4
    private static let panelInset: CGFloat = 12

    private var isStorageFull: Bool { game.storage.count >= game.storageCapacity }

    private var game: MergeGame { store.game }

    var body: some View {
        GeometryReader { geometry in
            let width = min(max(0, geometry.size.width - 36), 340)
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
        .background { Color.black.opacity(0.54).ignoresSafeArea() }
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
        let availableWidth = width - 2 * Self.panelInset
        let columnCount = textSize.isAccessibilitySize ? 2 : min(5, max(1, Int((availableWidth + Self.spacing) / (44 + Self.spacing))))
        let slot = min(textSize.isAccessibilitySize ? 72 : 60,
                       floor((availableWidth - CGFloat(columnCount - 1) * Self.spacing) / CGFloat(columnCount)))
        return VStack(spacing: 8) {
            header

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(slot), spacing: Self.spacing), count: columnCount),
                      spacing: Self.spacing) {
                ForEach(0..<MergeGame.maximumStorageCapacity, id: \.self) { index in
                    cell(at: index, side: slot)
                }
            }

            if let cost = game.storageExpansionCost {
                let balance = game.station.credits
                VStack(spacing: 2) {
                    Text("보유 금화 \(balance.formatted())")
                        .accessibilityIdentifier("storage.balance")
                    if !game.canExpandStorage {
                        Text("금화 \((cost - balance).formatted()) 부족")
                            .bold()
                            .foregroundStyle(Color(red: 0.54, green: 0.24, blue: 0.16))
                            .accessibilityIdentifier("storage.shortage")
                    }
                }
                .font(.footnote)
                .monospacedDigit()
                .multilineTextAlignment(.center)
            }

            if let position = store.selected, case .item(let item) = game.board[position] {
                Button {
                    store.store(from: position)
                } label: {
                    HStack(spacing: 6) {
                        ItemArt(name: item.assetName)
                            .frame(width: 30, height: 30)
                            .accessibilityHidden(true)
                        Text("\(item.name) 넣기")
                            .font(.subheadline.bold())
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 14)
                        shape.fill(.linearGradient(
                            colors: isStorageFull ? [ToyPlanetSurface.cream, ToyPlanetSurface.rose]
                                : [Color(red: 0.93, green: 0.99, blue: 0.89), Color(red: 0.75, green: 0.91, blue: 0.73)],
                            startPoint: .top, endPoint: .bottom
                        ))
                        .overlay { shape.strokeBorder(.white.opacity(0.65)) }
                    }
                    .contentShape(Rectangle())
                }
                .disabled(isStorageFull)
                .accessibilityIdentifier("storage.deposit")
            }
        }
        .buttonStyle(StoragePressStyle())
        .foregroundStyle(ToyPlanetSurface.ink)
        .padding(Self.panelInset)
        .frame(width: width)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(.linearGradient(
                    colors: [ToyPlanetSurface.cream, Color(red: 1, green: 0.94, blue: 0.87)],
                    startPoint: .top, endPoint: .bottom
                ))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 4) {
            Color.clear.frame(width: 44, height: 1)
                .accessibilityHidden(true)
            VStack(spacing: 2) {
                Text("화물 창고")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Text("\(game.storage.count)/\(game.storageCapacity)칸 사용 중")
                    .font(.subheadline)
                    .monospacedDigit()
                    .accessibilityLabel("\(game.storageCapacity)칸 중 \(game.storage.count)칸 사용 중")
                    .accessibilityIdentifier("storage.usage")
                if isStorageFull {
                    Text("창고가 가득 찼어요").font(.footnote.bold())
                }
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            closeButton
        }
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
                    .frame(width: side - 2, height: side - 2)
                    .frame(width: side, height: side)
                    .background { tile() }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(index + 1)번 칸, \(item.name) \(item.level)단계 꺼내기")
            .accessibilityIdentifier("storage.item.\(index)")
        } else if index < game.storageCapacity {
            inactiveCell(at: index, side: side, locked: false)
        } else if index == game.storageCapacity, let cost = game.storageExpansionCost {
            Button {
                quote = ExpansionQuote(capacity: index, cost: cost)
                confirmsExpansion = true
            } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 3) {
                        Image(decorative: game.canExpandStorage ? "clay-plus" : "clay-lock").resizable().scaledToFit()
                            .frame(width: 17, height: 17)
                        Image(decorative: "toy-planet-hud-coin").resizable().scaledToFit()
                            .frame(width: 19, height: 19)
                    }
                    Text(cost.formatted())
                        .font(.system(size: min(max(priceSize, 13), side * 0.27), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 3)
                }
                .frame(width: side, height: side)
                .background { tile(expansion: true) }
                .contentShape(Rectangle())
            }
            .disabled(!game.canExpandStorage)
            .accessibilityLabel("\(index + 1)번 칸 확장, 금화 \(cost.formatted())")
            .accessibilityIdentifier("storage.expand")
        } else {
            inactiveCell(at: index, side: side, locked: true)
        }
    }

    private func inactiveCell(at index: Int, side: CGFloat, locked: Bool) -> some View {
        ZStack {
            tile(locked: locked)
                .accessibilityHidden(true)
            if locked {
                Image(decorative: "clay-lock")
                    .resizable().scaledToFit()
                    .frame(width: side * 0.47, height: side * 0.47)
            }
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(locked ? "\(index + 1)번 칸, 잠김" : "\(index + 1)번 칸, 비어 있음")
                .accessibilityIdentifier(locked ? "storage.locked.\(index)" : "storage.empty.\(index)")
        }
        .frame(width: side, height: side)
    }

    private func tile(locked: Bool = false, expansion: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return Image(decorative: "clay-board-cell").resizable()
            .scaleEffect(1.27)
            .saturation(locked ? 0.35 : 0.67)
            .clipShape(shape)
            .overlay {
                if expansion {
                    shape.fill(Color(red: 1, green: 0.91, blue: 0.67).opacity(0.50))
                    shape.strokeBorder(Color(red: 0.76, green: 0.48, blue: 0.16).opacity(0.65))
                }
            }
    }

    private struct StoragePressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.brightness(configuration.isPressed ? -0.08 : 0)
        }
    }

    private var closeButton: some View {
        CloseButton(label: "창고 닫기", action: close)
            .accessibilityIdentifier("storage.close")
    }
}
