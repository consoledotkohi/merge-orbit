import SwiftUI
import MergeOrbitCore

struct StoragePopup: View {
    let store: GameStore
    let close: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: Focus?
    @ScaledMetric(relativeTo: .caption2) private var priceSize: CGFloat = 12
    @State private var expansion = StorageExpansionConfirmation()
    @State private var showsBoardFull = false
    @State private var boardFullReturn: BoardFullReturn?
    @State private var expansionOrigin: StorageExpansionConfirmation.Quote?
    @State private var openingRevision: Int?

    private enum Focus: Hashable {
        case title, expansion, openedSlot(Int), cargo(Int)
    }

    private struct DepositTarget: Hashable {
        let restoreRevision: Int
        let selectionRevision: Int
        let storageRevision: Int
        let pieceID: Int
        let position: BoardPosition
        let item: Item
    }

    private struct RetrievalTarget: Hashable {
        let restoreRevision: Int
        let storageRevision: Int
        let index: Int
        let item: Item
    }

    private struct BoardFullReturn: Equatable {
        let id = UUID()
        let target: RetrievalTarget
    }

    private var isCurrent: Bool {
        store.isStorageOpen && openingRevision == store.restoreRevision
    }

    private var acceptsCargoInput: Bool {
        isCurrent && scenePhase == .active && !showsBoardFull && expansion.pending == nil
    }

    private static let columnCount = 5
    private static let spacing: CGFloat = 4
    private static let panelInset = Theme.Inset.card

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
        .onAppear {
            openingRevision = store.restoreRevision
            focus = .title
        }
        .onDisappear { openingRevision = nil }
        .modifier(StorageExpansionModal(store: store, confirmation: expansion, purchaseTitle: "구매",
            routeIsCurrent: { isCurrent && !showsBoardFull }, restoreFocus: restoreExpansionFocus,
            onPurchase: { quote in
                AccessibilityNotification.Announcement("창고가 \(quote.capacity + 1)칸으로 확장됐어요").post()
            }))
        .alert("보드가 꽉 찼어요", isPresented: $showsBoardFull) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("보드에 빈 칸을 만든 다음 화물을 꺼내세요.")
        }
        .task(id: acceptsCargoInput ? boardFullReturn : nil) {
            guard acceptsCargoInput, let request = boardFullReturn else { return }
            // SwiftUI alerts expose no dismissal completion. Let the system alert animate out.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, acceptsCargoInput, boardFullReturn == request,
                  UIApplication.shared.applicationState == .active else { return }
            boardFullReturn = nil
            focus = isCurrentCargo(request.target) ? .cargo(request.target.index) : .title
        }
    }

    private func isCurrentCargo(_ target: RetrievalTarget) -> Bool {
        store.restoreRevision == target.restoreRevision && store.storageBumpToken == target.storageRevision &&
            game.storage.indices.contains(target.index) && game.storage[target.index] == target.item
    }

    private func restoreExpansionFocus(openedSlot: Int?) {
        let origin = expansionOrigin
        expansionOrigin = nil
        guard isCurrent, !showsBoardFull, boardFullReturn == nil else { return }
        if let openedSlot, openedSlot < game.storageCapacity, !game.storage.indices.contains(openedSlot) {
            focus = .openedSlot(openedSlot)
        } else if openedSlot == nil, let origin, game.storageCapacity == origin.capacity,
                  game.storageExpansionPrice == origin.price, game.canExpandStorage {
            focus = .expansion
        } else {
            focus = .title
        }
    }

    private func panel(width: CGFloat) -> some View {
        let columnCount = Self.columnCount
        let availableWidth = max(0, width - 2 * Self.panelInset - CGFloat(columnCount - 1) * Self.spacing)
        let slot = min(60, floor(availableWidth / CGFloat(columnCount)))
        return VStack(spacing: Theme.Spacing.small) {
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
        .background { ClayPopupSurface(radius: Theme.Radius.card) }
        .padding(.vertical, Theme.Inset.small)
    }

    private var depositTarget: DepositTarget? {
        guard acceptsCargoInput, !isStorageFull, let position = store.selected, let id = store.pieceID(at: position),
              case .item(let item) = game.board[position] else { return nil }
        return DepositTarget(restoreRevision: store.restoreRevision, selectionRevision: store.selectionRevision,
                             storageRevision: store.storageBumpToken,
                             pieceID: id, position: position, item: item)
    }

    private var depositButton: some View {
        let target = depositTarget
        return BoundedClayAction(actionID: target, style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum),
                                 isCurrent: { target != nil && depositTarget == target }) {
            guard let target else { return }
            store.store(from: target.position)
            if acceptsCargoInput, UIApplication.shared.applicationState == .active,
               store.storageBumpToken != target.storageRevision {
                focus = .title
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
        HStack(spacing: Theme.Spacing.tight) {
            Color.clear.frame(width: Theme.Touch.minimum, height: 1)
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
            let target = RetrievalTarget(restoreRevision: store.restoreRevision, storageRevision: store.storageBumpToken,
                                         index: index, item: item)
            BoundedButton(actionID: target, style: ClayPressStyle(depth: 0, shade: 0.08), isCurrent: {
                acceptsCargoInput && isCurrentCargo(target)
            }) {
                if game.board.emptyCount == 0 {
                    boardFullReturn = BoardFullReturn(target: target)
                    focus = nil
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
            .accessibilityFocused($focus, equals: .cargo(index))
        } else if index < game.storageCapacity {
            inactiveCell(at: index, side: side, locked: false)
        } else if index == game.storageCapacity, let price = game.storageExpansionPrice {
            let cost = price.amount
            let canExpand = game.canExpandStorage
            let shortage = canExpand ? "" : ", 금화 \((cost - game.station.credits).formatted()) 부족"
            let offer = StorageExpansionConfirmation.Offer(
                revision: store.restoreRevision, capacity: index, price: price)
            BoundedButton(actionID: offer, style: ClayPressStyle(depth: 0, shade: 0.08), isCurrent: {
                isCurrent && !showsBoardFull && scenePhase == .active && offer.isAvailable(in: store)
            }) {
                guard isCurrent, !showsBoardFull, scenePhase == .active,
                      let quote = expansion.present(offer, in: store) else { return }
                expansionOrigin = quote
                boardFullReturn = nil
                focus = nil
            } label: {
                VStack(spacing: Theme.Spacing.hairline) {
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
        CloseButton(label: "창고 닫기", size: .glyph, action: close)
            .accessibilityIdentifier("storage.close")
    }
}

@MainActor
@Observable
final class StorageExpansionConfirmation {
    struct Offer: Hashable {
        let revision: Int
        let capacity: Int
        let price: StoragePrice

        @MainActor
        func isAvailable(in store: GameStore) -> Bool {
            revision == store.restoreRevision &&
                store.game.storageCapacity == capacity && store.game.storageExpansionPrice == price &&
                price.currency == .credits && store.game.station.credits >= price.amount
        }
    }

    struct Quote {
        let id = UUID()
        let offer: Offer

        var capacity: Int { offer.capacity }
        var price: StoragePrice { offer.price }
    }

    private(set) var pending: Quote?
    private weak var scene: UIWindowScene?

    @discardableResult
    func present(_ offer: Offer, in store: GameStore) -> Quote? {
        guard offer.isAvailable(in: store), pending == nil, UIApplication.shared.applicationState == .active,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: {
                  $0.activationState == .foregroundActive && $0.windows.contains(where: \.isKeyWindow)
              }) else { return nil }
        let quote = Quote(offer: offer)
        self.scene = scene
        pending = quote
        return quote
    }

    func invalidate(in deactivatingScene: UIScene) {
        if scene === deactivatingScene { invalidate() }
    }

    func invalidate() {
        pending = nil
        scene = nil
    }

    func discardBeforeRestoreRevision(_ revision: Int) -> Bool {
        guard let pending, pending.offer.revision < revision else { return false }
        invalidate()
        return true
    }

    func cancel(_ quote: Quote) {
        if pending?.id == quote.id { invalidate() }
    }

    func purchase(_ quote: Quote, in store: GameStore, routeIsCurrent: Bool) -> Bool {
        guard pending?.id == quote.id else { return false }
        defer { invalidate() }
        guard routeIsCurrent, isCurrent(quote, in: store), quote.offer.isAvailable(in: store) else { return false }
        return store.expandStorage(quotedCapacity: quote.capacity)
    }

    func isCurrent(_ quote: Quote, in store: GameStore) -> Bool {
        pending?.id == quote.id && quote.offer.revision == store.restoreRevision &&
            UIApplication.shared.applicationState == .active && scene?.activationState == .foregroundActive
    }
}

struct StorageExpansionModal: ViewModifier {
    let store: GameStore
    let confirmation: StorageExpansionConfirmation
    let purchaseTitle: String
    let routeIsCurrent: () -> Bool
    let restoreFocus: (Int?) -> Void
    let onPurchase: (StorageExpansionConfirmation.Quote) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var appIsActive = true
    @State private var deactivatedSceneID: String?
    @State private var needsFocusRestoration = false
    @State private var purchasedQuote: StorageExpansionConfirmation.Quote?

    private struct FocusUpdate: Equatable {
        let quoteID: UUID?
        let revision: Int
        let canRestore: Bool
    }

    private var focusUpdate: FocusUpdate {
        FocusUpdate(quoteID: confirmation.pending?.id, revision: store.restoreRevision,
                    canRestore: appIsActive && scenePhase == .active && deactivatedSceneID == nil)
    }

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
            .task(id: focusUpdate) { [update = focusUpdate] in
                guard !Task.isCancelled, focusUpdate == update else { return }
                if confirmation.pending != nil {
                    needsFocusRestoration = true
                    titleFocused = routeIsCurrent() && confirmation.pending?.offer.revision == store.restoreRevision
                } else if needsFocusRestoration {
                    titleFocused = false
                    await Task.yield()
                    guard !Task.isCancelled, focusUpdate == update, update.canRestore,
                          UIApplication.shared.applicationState == .active else { return }
                    needsFocusRestoration = false
                    let openedSlot = purchasedQuote?.offer.revision == update.revision ? purchasedQuote?.capacity : nil
                    purchasedQuote = nil
                    if routeIsCurrent() { restoreFocus(openedSlot) }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                appIsActive = false
                if confirmation.pending != nil { needsFocusRestoration = true }
                confirmation.invalidate()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                appIsActive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { notification in
                guard let scene = notification.object as? UIScene else { return }
                let wasPending = confirmation.pending != nil
                confirmation.invalidate(in: scene)
                if wasPending && confirmation.pending == nil {
                    deactivatedSceneID = scene.session.persistentIdentifier
                    needsFocusRestoration = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { notification in
                if let scene = notification.object as? UIScene,
                   deactivatedSceneID == scene.session.persistentIdentifier {
                    deactivatedSceneID = nil
                }
            }
            .onChange(of: store.restoreRevision) {
                if confirmation.discardBeforeRestoreRevision(store.restoreRevision) {
                    needsFocusRestoration = true
                }
            }
            .onChange(of: routeIsCurrent()) {
                if !routeIsCurrent() { confirmation.invalidate() }
            }
            .onDisappear { confirmation.invalidate() }
    }

    private var acceptsInput: Bool { routeIsCurrent() && focusUpdate.canRestore }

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
                id: quote.id, isCurrent: { acceptsInput && confirmation.isCurrent(quote, in: store) },
                cancel: { cancel(quote) },
                confirm: {
                    guard confirmation.pending?.id == quote.id else { return }
                    needsFocusRestoration = true
                    if confirmation.purchase(quote, in: store, routeIsCurrent: acceptsInput) {
                        purchasedQuote = quote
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
        .background { ClayPopupSurface(radius: Theme.Radius.framedPopup) }
        .padding(.horizontal, Theme.Inset.card)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { cancel(quote) }
        .onKeyPress(.escape) {
            guard acceptsInput, confirmation.isCurrent(quote, in: store) else { return .ignored }
            cancel(quote)
            return .handled
        }
    }

    private func cancel(_ quote: StorageExpansionConfirmation.Quote) {
        guard acceptsInput, confirmation.isCurrent(quote, in: store) else { return }
        needsFocusRestoration = true
        confirmation.cancel(quote)
    }
}
