import SwiftUI
import MergeOrbitCore

struct StoragePopup: View {
    let store: GameStore
    let close: () -> Void

    @AccessibilityFocusState private var focus: Focus?
    @ScaledMetric(relativeTo: .caption2) private var priceSize: CGFloat = 12
    @State private var expansion = StorageExpansionConfirmation()
    @State private var showsBoardFull = false

    private enum Focus: Hashable {
        case title, expansion, openedSlot(Int)
    }

    private struct DepositTarget: Hashable {
        let selectionRevision: Int
        let storageRevision: Int
        let pieceID: Int
        let position: BoardPosition
        let item: Item
    }

    private struct RetrievalTarget: Hashable {
        let storageRevision: Int
        let index: Int
        let item: Item
    }

    private static let columnCount = 5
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
        .background { ModalBackdrop() }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .onAppear { focus = .title }
        .modifier(StorageExpansionModal(store: store, confirmation: expansion, purchaseTitle: "구매",
            restoreFocus: { openedSlot in
                if let openedSlot, openedSlot < game.storageCapacity {
                    focus = .openedSlot(openedSlot)
                } else {
                    focus = game.storageExpansionPrice == nil ? .title : .expansion
                }
            },
            onPurchase: { quote in
                AccessibilityNotification.Announcement("창고가 \(quote.capacity + 1)칸으로 확장됐어요").post()
            }))
        .alert("보드가 꽉 찼어요", isPresented: $showsBoardFull) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("보드에 빈 칸을 만든 다음 화물을 꺼내세요.")
        }
    }

    private func panel(width: CGFloat) -> some View {
        let columnCount = Self.columnCount
        let availableWidth = max(0, width - 2 * Self.panelInset - CGFloat(columnCount - 1) * Self.spacing)
        let slot = min(60, floor(availableWidth / CGFloat(columnCount)))
        return VStack(spacing: 8) {
            header

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(slot), spacing: Self.spacing), count: columnCount),
                      spacing: Self.spacing) {
                ForEach(0..<MergeGame.maximumStorageCapacity, id: \.self) { index in
                    cell(at: index, side: slot)
                }
            }

            depositButton
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .padding(Self.panelInset)
        .frame(width: width)
        .background { ClayPopupSurface(radius: 22) }
        .padding(.vertical, 8)
    }

    private var depositTarget: DepositTarget? {
        guard !isStorageFull, let position = store.selected, let id = store.pieceID(at: position),
              case .item(let item) = game.board[position] else { return nil }
        return DepositTarget(selectionRevision: store.selectionRevision, storageRevision: store.storageBumpToken,
                             pieceID: id, position: position, item: item)
    }

    private var depositButton: some View {
        let target = depositTarget
        return BoundedClayAction(actionID: target, style: ClayActionStyle(tone: .action, height: 44),
                                 isCurrent: { target != nil && depositTarget == target }) {
            if let target {
                store.store(from: target.position)
            }
        } label: {
            Text("보관")
                .font(.jua(.subheadline))
        }
        .disabled(target == nil)
        .accessibilityValue(depositStatus(hasSelection: store.selected != nil, canDeposit: target != nil))
        .accessibilityIdentifier("storage.deposit")
    }

    private func depositStatus(hasSelection: Bool, canDeposit: Bool) -> String {
        if canDeposit { return "" }
        if isStorageFull { return "창고가 가득 찼어요" }
        return hasSelection ? "보관할 수 없는 대상이에요" : "보관할 아이템을 선택하세요"
    }

    private var header: some View {
        HStack(spacing: 4) {
            Color.clear.frame(width: 44, height: 1)
                .accessibilityHidden(true)
            ClayTitle(title: "화물 창고")
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityValue(storageStatus)
                .accessibilityFocused($focus, equals: .title)
            closeButton
        }
    }

    private var storageStatus: String {
        let usage = "\(game.storageCapacity)칸 중 \(game.storage.count)칸 사용 중"
        if isStorageFull { return "\(usage), 창고가 가득 찼어요" }
        if game.storageExpansionPrice == nil { return "\(usage), 최대 용량" }
        return usage
    }

    @ViewBuilder
    private func cell(at index: Int, side: CGFloat) -> some View {
        if game.storage.indices.contains(index) {
            let item = game.storage[index]
            let target = RetrievalTarget(storageRevision: store.storageBumpToken, index: index, item: item)
            BoundedButton(actionID: target, style: ClayPressStyle(depth: 0, shade: 0.08), isCurrent: {
                store.storageBumpToken == target.storageRevision &&
                game.storage.indices.contains(target.index) && game.storage[target.index] == target.item
            }) {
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
        } else if index == game.storageCapacity, let price = game.storageExpansionPrice {
            let cost = price.amount
            let canExpand = game.canExpandStorage
            let shortage = canExpand ? "" : ", 금화 \((cost - game.station.credits).formatted()) 부족"
            BoundedButton(actionID: index, style: ClayPressStyle(depth: 0, shade: 0.08), isCurrent: {
                game.storageCapacity == index && game.storageExpansionPrice == price && game.canExpandStorage
            }) {
                expansion.present(capacity: index, price: price)
            } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 3) {
                        ClayIcon(kind: .plus, size: 17)
                            .saturation(canExpand ? 1 : 0)
                        CurrencyIcon(currency: .credits, size: 19)
                    }
                    Text(cost.formatted())
                        .font(.system(size: min(max(priceSize, 13), side * 0.27), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(canExpand ? ToyPlanetSurface.ink : Color(red: 0.54, green: 0.24, blue: 0.16))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 3)
                }
                .frame(width: side, height: side)
                .background { tile(expansionAvailable: canExpand) }
                .contentShape(Rectangle())
            }
            .disabled(!canExpand)
            .accessibilityLabel("\(index + 1)번 칸 확장, 금화 \(cost.formatted())\(shortage)")
            .accessibilityIdentifier("storage.expand")
            .accessibilityFocused($focus, equals: .expansion)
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
                    .frame(width: side * 0.34, height: side * 0.34)
            }
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(locked ? "\(index + 1)번 칸, 잠김" : "\(index + 1)번 칸, 비어 있음")
                .accessibilityIdentifier(locked ? "storage.locked.\(index)" : "storage.empty.\(index)")
                .accessibilityFocused($focus, equals: .openedSlot(index))
        }
        .frame(width: side, height: side)
    }

    private func tile(locked: Bool = false, expansionAvailable: Bool? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return Image(decorative: "clay-board-cell").resizable()
            .scaleEffect(1.27)
            .saturation(locked ? 0.35 : 0.67)
            .clipShape(shape)
            .overlay {
                if locked {
                    shape.fill(Color(red: 0.74, green: 0.66, blue: 0.85).opacity(0.34))
                        .blendMode(.multiply)
                } else if let expansionAvailable {
                    let tint = expansionAvailable ? Color(red: 0.77, green: 0.94, blue: 0.72)
                        : Color(red: 0.94, green: 0.87, blue: 0.74)
                    let edge = expansionAvailable ? Color(red: 0.37, green: 0.63, blue: 0.36)
                        : Color(red: 0.67, green: 0.57, blue: 0.44)
                    shape.fill(tint.opacity(0.65))
                    shape.strokeBorder(edge.opacity(0.65))
                }
            }
    }

    private var closeButton: some View {
        CloseButton(label: "창고 닫기", size: .glyph, boundsPointerInput: true, action: close)
            .accessibilityIdentifier("storage.close")
    }
}

@MainActor
@Observable
final class StorageExpansionConfirmation {
    struct Quote {
        let id = UUID()
        let capacity: Int
        let price: StoragePrice
    }

    private(set) var pending: Quote?
    private weak var scene: UIWindowScene?

    func present(capacity: Int, price: StoragePrice) {
        guard pending == nil, UIApplication.shared.applicationState == .active,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: {
                  $0.activationState == .foregroundActive && $0.windows.contains(where: \.isKeyWindow)
              }) else { return }
        self.scene = scene
        pending = Quote(capacity: capacity, price: price)
    }

    func invalidate(in deactivatingScene: UIScene) {
        if scene === deactivatingScene { invalidate() }
    }

    func invalidate() {
        pending = nil
        scene = nil
    }

    func cancel(_ quote: Quote) {
        if pending?.id == quote.id { invalidate() }
    }

    func purchase(_ quote: Quote, in store: GameStore) -> Bool {
        guard pending?.id == quote.id else { return false }
        defer { invalidate() }
        guard UIApplication.shared.applicationState == .active, scene?.activationState == .foregroundActive,
              store.game.storageCapacity == quote.capacity, store.game.storageExpansionPrice == quote.price,
              quote.price.currency == .credits, store.game.station.credits >= quote.price.amount else { return false }
        return store.expandStorage(quotedCapacity: quote.capacity)
    }

    func isCurrent(_ quote: Quote) -> Bool {
        pending?.id == quote.id && UIApplication.shared.applicationState == .active &&
            scene?.activationState == .foregroundActive
    }
}

struct StorageExpansionModal: ViewModifier {
    let store: GameStore
    let confirmation: StorageExpansionConfirmation
    let purchaseTitle: String
    let restoreFocus: (Int?) -> Void
    let onPurchase: (StorageExpansionConfirmation.Quote) -> Void
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var needsFocusRestoration = false
    @State private var openedSlot: Int?

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(confirmation.pending != nil)
            .disabled(confirmation.pending != nil)
            .allowsHitTesting(confirmation.pending == nil)
            .overlay {
                if let quote = confirmation.pending {
                    ZStack {
                        ModalBackdrop()
                        popup(quote)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .interactiveDismissDisabled(confirmation.pending != nil)
            .task(id: confirmation.pending?.id) {
                if confirmation.pending != nil {
                    needsFocusRestoration = true
                    titleFocused = true
                } else if needsFocusRestoration {
                    titleFocused = false
                    needsFocusRestoration = false
                    restoreFocus(openedSlot)
                    openedSlot = nil
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                confirmation.invalidate()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { notification in
                if let scene = notification.object as? UIScene { confirmation.invalidate(in: scene) }
            }
            .onDisappear { confirmation.invalidate() }
    }

    private func popup(_ quote: StorageExpansionConfirmation.Quote) -> some View {
        VStack(spacing: 9) {
            ClayTitle(title: "창고 확장", font: .jua(.title3))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            Text("\(quote.price.label)으로 창고를 \(quote.capacity + 1)칸으로 확장할까요?")
                .font(.subheadline.monospacedDigit())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ClayConfirmationActions(
                id: quote.id, isCurrent: { confirmation.isCurrent(quote) },
                cancel: { confirmation.cancel(quote) },
                confirm: {
                    if confirmation.purchase(quote, in: store) {
                        openedSlot = quote.capacity
                        onPurchase(quote)
                    }
                }
            ) {
                Text("취소")
            } confirmLabel: {
                Text(purchaseTitle)
            }
        }
        .padding(14)
        .frame(maxWidth: 368)
        .foregroundStyle(ToyPlanetSurface.ink)
        .background { ClayPopupSurface(radius: 26) }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { confirmation.cancel(quote) }
        .onKeyPress(.escape) {
            guard confirmation.isCurrent(quote) else { return .ignored }
            confirmation.cancel(quote)
            return .handled
        }
    }
}
