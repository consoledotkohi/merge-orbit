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
    @State private var initialPiece: Int?
    @State private var lastRetrieved: Int?

    private func finish() {
        guard acceptsCargoInput else { return }
        openingRevision = nil
        store.selected = [initialPiece, lastRetrieved].compactMap { id in
            id.flatMap { store.pieces[$0]?.position }
        }.first
        close()
    }

    private enum Focus: Hashable {
        case title, expansion, openedSlot(Int), cargo(Int)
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

    private var isStorageFull: Bool { game.storage.count >= game.storageCapacity }

    private var game: MergeGame { store.game }

    var body: some View {
        GeometryReader { geometry in
            let metrics = StoragePanelMetrics(screenWidth: geometry.size.width)
            let insets = geometry.safeAreaInsets
            let top = max(0, insets.bottom - insets.top)
            let bottom = max(0, insets.top - insets.bottom)
            if expansion.pending == nil && !showsBoardFull {
                panel(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, top)
                    .padding(.bottom, bottom)
            } else {
                Color.clear.accessibilityHidden(true)
            }
        }
        .background { ModalBackdrop() }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, finish)
        .onAppear {
            openingRevision = store.restoreRevision
            initialPiece = store.selected.flatMap { store.pieceID(at: $0) }
            lastRetrieved = nil
            focus = .title
        }
        .onDisappear { openingRevision = nil }
        .modifier(StorageExpansionModal(store: store, confirmation: expansion, purchaseTitle: "열기", usesConsoleFrame: true,
            routeIsCurrent: { isCurrent && !showsBoardFull }, restoreFocus: restoreExpansionFocus,
            onPurchase: { quote in
                AccessibilityNotification.Announcement("창고가 \(quote.capacity + 1)칸으로 확장됐어요").post()
            }))
        .disabled(showsBoardFull)
        .accessibilityHidden(showsBoardFull)
        .overlay {
            if showsBoardFull, let request = boardFullReturn {
                let dismiss = {
                    guard isCurrent, boardFullReturn == request, showsBoardFull else { return }
                    showsBoardFull = false
                }
                GeometryReader { proxy in
                    let metrics = StoragePanelMetrics(screenWidth: proxy.size.width)
                    ZStack {
                        VStack(spacing: 0) {
                            ConsoleModalTitle(title: "판이 가득 찼어요", emblem: "",
                                              closeLabel: "판이 가득 찼어요 닫기",
                                              closeSide: metrics.closeSide, close: dismiss) { $0 }
                                .padding(.horizontal, metrics.titleInset)
                                .frame(height: 76)
                            VStack(spacing: 9) {
                                ItemArt(name: request.target.item.assetName)
                                    .frame(width: 74, height: 74)
                                    .accessibilityLabel(request.target.item.name)
                                Text("물건은 창고에 그대로 있어요.\n판에 한 칸을 비운 뒤 꺼내세요.")
                                    .font(.headline.bold())
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 211)
                            BoundedButton(actionID: request.id, style: ClayPressStyle(), shieldsRepeat: true,
                                          action: dismiss) {
                                consoleBoardFullAction
                            }
                            .padding(.horizontal, 18)
                        }
                        .foregroundStyle(ConsoleModalPlate.ink)
                        .padding(.bottom, 19)
                        .frame(width: min(316, metrics.width))
                        .fixedSize(horizontal: false, vertical: true)
                        .background { ConsoleModalPlate() }
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: -min(30, max(0, (proxy.size.height - 600) * 0.12)))
                }
                .accessibilityAction(.escape, dismiss)
            }
        }
        .task(id: acceptsCargoInput ? boardFullReturn : nil) {
            guard acceptsCargoInput, let request = boardFullReturn else { return }
            await Task.yield()
            guard !Task.isCancelled, acceptsCargoInput, boardFullReturn == request,
                  UIApplication.shared.applicationState == .active else { return }
            boardFullReturn = nil
            focus = isCurrentCargo(request.target) ? .cargo(request.target.index) : .title
        }
    }

    private var consoleBoardFullAction: some View {
        Text("확인").font(.title3.weight(.heavy))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background { ClaySurface(radius: 14, tone: .gold) }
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
                  game.storageExpansionPrice == origin.price {
            focus = .expansion
        } else {
            focus = .title
        }
    }

    private func panel(_ metrics: StoragePanelMetrics) -> some View {
        let width = metrics.width
        let gap = metrics.gap
        let slot = metrics.slot
        let columnCount = Self.columnCount
        return VStack(spacing: 20) {
            ConsoleModalTitle(title: "창고", emblem: "MoonR4-warehouse", closeLabel: "창고 닫기",
                              closeIdentifier: "storage.close", closeSide: metrics.closeSide, close: finish) {
                $0.accessibilityValue(storageStatus).accessibilityFocused($focus, equals: .title)
            }
            .padding(.horizontal, metrics.titleInset)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(slot), spacing: gap), count: columnCount),
                      spacing: gap) {
                ForEach(0..<MergeGame.maximumStorageCapacity, id: \.self) { index in
                    cell(at: index, side: slot)
                }
            }
        }
        .foregroundStyle(ConsoleModalPlate.ink)
        .padding(.top, metrics.titleInset)
        .padding(.bottom, 21)
        .frame(width: width)
        .background { ConsoleModalPlate() }
        .padding(.vertical, Theme.Inset.small)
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
                    if let id = store.retrieve(slot: index) { lastRetrieved = id }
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
            let formattedCost = cost.formatted()
            let canExpand = game.canExpandStorage
            let shortage = canExpand ? "" : ", 금화 \((cost - game.station.credits).formatted()) 부족"
            let offer = StorageExpansionConfirmation.Offer(
                revision: store.restoreRevision, capacity: index, price: price)
            BoundedButton(actionID: offer, style: ClayPressStyle(depth: 0, shade: 0.08), isCurrent: {
                isCurrent && !showsBoardFull && scenePhase == .active && offer.matchesSlot(in: store)
            }, contact: ButtonContact(begin: { point in
                expansion.pricePoint = point
                return true
            })) {
                guard isCurrent, !showsBoardFull, scenePhase == .active,
                      let quote = expansion.present(offer, in: store) else { return }
                expansionOrigin = quote
                boardFullReturn = nil
                focus = nil
            } label: {
                VStack(spacing: Theme.Spacing.hairline) {
                    CurrencyIcon(currency: .credits, size: min(27, side * 0.49))
                        .accessibilityHidden(true)
                    Text(formattedCost)
                        .font(.system(size: min(max(priceSize, 13), side * 0.27), weight: .bold))
                        .monospacedDigit()
                        .fontWidth(side < 48 && formattedCost.count >= 6 ? .condensed : .standard)
                        .foregroundStyle(canExpand ? ConsoleModalPlate.ink : Color(red: 0.54, green: 0.24, blue: 0.16))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 2)
                }
                .frame(width: side, height: side)
                .background { tile(expansionAvailable: canExpand) }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("\(index + 1)번 칸 확장, 금화 \(formattedCost)\(shortage)")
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
                Image(systemName: "lock.fill")
                    .font(.system(size: side * 0.36, weight: .bold))
                    .foregroundStyle(Moonlight.violet.opacity(0.55))
                    .shadow(color: .white.opacity(0.7), radius: 0, y: 1)
                    .accessibilityHidden(true)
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
        let shape = RoundedRectangle(cornerRadius: 10)
        let colors: [Color] = if expansionAvailable != nil {
            [Color(red: 1, green: 0.97, blue: 0.82), Color(red: 1, green: 0.87, blue: 0.59)]
        } else if locked {
            [Color(red: 0.89, green: 0.86, blue: 0.96), Color(red: 0.82, green: 0.77, blue: 0.91)]
        } else {
            [Color(red: 0.96, green: 0.94, blue: 1), Color(red: 0.90, green: 0.86, blue: 0.98)]
        }
        return shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [ConsoleModalPlate.ink.opacity(0.21), .white.opacity(0.36)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
            }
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
        func matchesSlot(in store: GameStore) -> Bool {
            revision == store.restoreRevision &&
                store.game.storageCapacity == capacity && store.game.storageExpansionPrice == price &&
                price.currency == .credits
        }

        @MainActor
        func isAvailable(in store: GameStore) -> Bool {
            matchesSlot(in: store) && store.game.station.credits >= price.amount
        }
    }

    struct Quote {
        let id = UUID()
        let offer: Offer
        let affordableAtPresentation: Bool

        var capacity: Int { offer.capacity }
        var price: StoragePrice { offer.price }
    }

    private(set) var pending: Quote?
    private weak var scene: UIWindowScene?
    @ObservationIgnored var pricePoint: CGPoint?
    private var gate = StoragePurchaseGate()
    var purchaseAvailableAt: ContinuousClock.Instant? { gate.availableAt }

    func contact(_ quote: Quote) -> ButtonContact {
        ButtonContact(begin: { [weak self] point in
            guard let self, pending?.id == quote.id else { return false }
            return gate.begin(at: .now, point: point)
        }, end: { [weak self] in
            guard let self, pending?.id == quote.id else { return }
            gate.end()
        })
    }

    func appeared(_ quote: Quote) {
        guard pending?.id == quote.id else { return }
        gate.present(at: .now, pricePoint: pricePoint)
        pricePoint = nil
    }

    func permitsPurchase(_ quote: Quote) -> Bool {
        pending?.id == quote.id && gate.accepts(at: .now)
    }

    @discardableResult
    func present(_ offer: Offer, in store: GameStore) -> Quote? {
        guard offer.matchesSlot(in: store), pending == nil, UIApplication.shared.applicationState == .active,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: {
                  $0.activationState == .foregroundActive && $0.windows.contains(where: \.isKeyWindow)
              }) else { return nil }
        let quote = Quote(offer: offer, affordableAtPresentation: offer.isAvailable(in: store))
        self.scene = scene
        pending = quote
        return quote
    }

    func invalidate(in deactivatingScene: UIScene) {
        if scene === deactivatingScene { invalidate() }
    }

    func invalidate() {
        pending = nil
        gate.invalidate()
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
        guard quote.affordableAtPresentation, permitsPurchase(quote) else { return false }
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
    var usesConsoleFrame = false
    let routeIsCurrent: () -> Bool
    let restoreFocus: (Int?) -> Void
    let onPurchase: (StorageExpansionConfirmation.Quote) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var appIsActive = true
    @State private var deactivatedSceneID: String?
    @State private var needsFocusRestoration = false
    @State private var purchaseReady = false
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
                        if usesConsoleFrame { consolePopup(quote) } else { popup(quote) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { confirmation.appeared(quote) }
                    .task(id: confirmation.purchaseAvailableAt) {
                        purchaseReady = false
                        guard let deadline = confirmation.purchaseAvailableAt else { return }
                        try? await Task.sleep(until: deadline, clock: .continuous)
                        guard !Task.isCancelled, confirmation.pending?.id == quote.id else { return }
                        purchaseReady = true
                    }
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

    private func consolePopup(_ quote: StorageExpansionConfirmation.Quote) -> some View {
        GeometryReader { proxy in
            let metrics = StoragePanelMetrics(screenWidth: proxy.size.width)
            let width = min(316, metrics.width, max(272, proxy.size.width * 0.72))
            let inset = width * 0.057
            VStack(spacing: 12) {
                ConsoleModalTitle(title: "창고 한 칸 열기", emblem: "toy-planet-storage",
                                  closeLabel: "창고 확장 닫기", closeSide: metrics.closeSide, close: { cancel(quote) }) {
                    $0.accessibilityFocused($titleFocused)
                }
                .padding(.horizontal, metrics.titleInset)

                Image(decorative: "MoonR4-warehouse").resizable().scaledToFit()
                    .frame(width: width * 0.25, height: width * 0.25)
                    .overlay(alignment: .topTrailing) {
                        Text("+1").font(.system(size: 25, weight: .black, design: .rounded))
                            .foregroundStyle(Moonlight.mint).offset(x: 15)
                    }
                    .padding(.top, 12)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("\(quote.capacity + 1)번째 칸을 열까요?")
                    HStack(spacing: 5) {
                        CurrencyIcon(currency: .credits, size: 26)
                        Text(quote.price.amount, format: .number).font(.title2.weight(.black))
                            .foregroundStyle(Color(red: 0.46, green: 0.23, blue: 0.12))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(quote.price.label)
                    if !quote.affordableAtPresentation || !quote.offer.isAvailable(in: store) {
                        Text("금화가 부족해요").foregroundStyle(Color(red: 0.66, green: 0.14, blue: 0.21))
                    }
                }
                .font(.headline.bold())
                .multilineTextAlignment(.center)
                .padding(.bottom, 8)
                .accessibilityElement(children: .combine)

                consoleActions(quote)
                    .padding(.horizontal, inset)
            }
            .padding(.top, metrics.titleInset)
            .padding(.bottom, 21)
            .frame(width: width)
            .foregroundStyle(ConsoleModalPlate.ink)
            .background { ConsoleModalPlate() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(y: (proxy.safeAreaInsets.bottom - proxy.safeAreaInsets.top) / 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { cancel(quote) }
        .onKeyPress(.escape) {
            guard acceptsInput, confirmation.isCurrent(quote, in: store) else { return .ignored }
            cancel(quote)
            return .handled
        }
    }

    private func popup(_ quote: StorageExpansionConfirmation.Quote) -> some View {
        VStack(spacing: 16) {
            ConsoleModalTitle(title: "구매할까요?", emblem: "", closeLabel: "창고 확장 닫기",
                              close: {
                guard acceptsInput, confirmation.isCurrent(quote, in: store) else { return }
                cancel(quote)
            }) {
                $0.accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
            }
            .padding(.horizontal, -11).padding(.bottom, 10)
            VStack(spacing: 6) {
                Image(decorative: "MoonR4-warehouse").resizable().scaledToFit()
                    .frame(width: 115, height: 115)
                Text("창고 한 칸 확장").font(.headline.bold())
                    .accessibilityLabel("창고를 \(quote.capacity + 1)칸으로 확장")
            }
            .padding(.vertical, 11).frame(maxWidth: .infinity)
            .background { VillageMoonHero() }
            ShopQuotePrice(currency: quote.price.currencyKind, amount: quote.price.amount)
            confirmationActions(quote)
        }
        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
        .frame(maxWidth: 374)
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .background { ConsoleModalPlate() }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { cancel(quote) }
        .onKeyPress(.escape) {
            guard acceptsInput, confirmation.isCurrent(quote, in: store) else { return .ignored }
            cancel(quote)
            return .handled
        }
    }

    private func confirmationActions(_ quote: StorageExpansionConfirmation.Quote) -> some View {
        ClayConfirmationActions(
            id: quote.id, confirmStyle: VillageMoonSurface.action,
            isCurrent: { acceptsInput && confirmation.isCurrent(quote, in: store) },
            confirmContact: confirmation.contact(quote),
            cancel: { cancel(quote) },
            confirm: { purchase(quote) }
        ) {
            Text("취소")
        } confirmLabel: {
            Text(purchaseTitle)
        }
    }

    private enum ConsoleAction: Hashable {
        case cancel(UUID), purchase(UUID)
    }

    private func consoleActions(_ quote: StorageExpansionConfirmation.Quote) -> some View {
        let isCurrent = { acceptsInput && confirmation.isCurrent(quote, in: store) }
        let unavailable = !quote.affordableAtPresentation || !quote.offer.isAvailable(in: store)
        return HStack(spacing: 9) {
            BoundedButton(actionID: ConsoleAction.cancel(quote.id), style: ClayPressStyle(),
                          isCurrent: isCurrent, shieldsRepeat: true, action: { cancel(quote) }) {
                consoleActionLabel("취소", cancel: true)
            }
            .keyboardShortcut(.cancelAction)
            BoundedButton(actionID: ConsoleAction.purchase(quote.id), style: ClayPressStyle(),
                          isCurrent: isCurrent, requiresSingleContact: true, shieldsRepeat: true,
                          contact: confirmation.contact(quote), action: { purchase(quote) }) {
                consoleActionLabel(purchaseTitle, cancel: false, unavailable: unavailable)
            }
            .disabled(unavailable)
            .accessibilityValue(unavailable ? "금화 부족" : (purchaseReady && confirmation.permitsPurchase(quote) ? "" : "잠시 후 열기 가능"))
        }
    }

    private func consoleActionLabel(_ title: String, cancel: Bool, unavailable: Bool = false) -> some View {
        Text(title).lineLimit(1).minimumScaleFactor(0.6)
            .font(.title3.weight(.heavy))
            .foregroundStyle(Moonlight.ink.opacity(unavailable ? 0.62 : 1))
            .frame(minWidth: Theme.Touch.minimum, maxWidth: .infinity, minHeight: 56)
            .background {
                if unavailable { RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.86, green: 0.82, blue: 0.94)) }
                else if cancel { MoonlightKey() }
                else { RoundedRectangle(cornerRadius: 14).fill(Moonlight.gold).shadow(color: .orange, radius: 0, y: 2) }
            }
            .contentShape(Rectangle())
    }

    private func purchase(_ quote: StorageExpansionConfirmation.Quote) {
        guard confirmation.pending?.id == quote.id else { return }
        needsFocusRestoration = true
        if confirmation.purchase(quote, in: store, routeIsCurrent: acceptsInput) {
            purchasedQuote = quote
            onPurchase(quote)
        }
    }

    private func cancel(_ quote: StorageExpansionConfirmation.Quote) {
        guard acceptsInput, confirmation.isCurrent(quote, in: store) else { return }
        needsFocusRestoration = true
        confirmation.cancel(quote)
    }
}

/// Opt-in console trim, measured independently of its shadow.
struct ConsoleModalPlate: View {
    var headerHeight: CGFloat = 72
    static let navy = Color(red: 0.23, green: 0.19, blue: 0.46)
    static let ink = Color(red: 0.19, green: 0.13, blue: 0.34)
    static let teal = Color(red: 0.32, green: 0.72, blue: 0.73)
    static let metal = Color(red: 0.90, green: 0.77, blue: 0.71)

    static func bodyInset(for width: CGFloat) -> CGFloat { (width * 0.035).rounded() }

    static func actionStyle(cancel: Bool = false) -> ClayActionStyle {
        ClayActionStyle(tone: .action, height: Theme.Touch.minimum,
                        surfaceTone: cancel ? .custom(top: navy, bottom: ink)
                        : .custom(top: Color(red: 1, green: 0.71, blue: 0.28),
                                  bottom: Color(red: 0.96, green: 0.47, blue: 0.08)),
                        labelFont: .subheadline.weight(.heavy),
                        labelColor: cancel ? .white : ink)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        shape.fill(Moonlight.panel)
            .overlay(alignment: .top) {
                Moonlight.header.frame(height: headerHeight)
            }
            .clipShape(shape)
            .shadow(color: Color(red: 0.69, green: 0.60, blue: 0.85), radius: 0, y: 4)
            .shadow(color: Self.ink.opacity(0.28), radius: 10, y: 8)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct ConsoleModalTitle<Heading: View>: View {
    let title: String
    let emblem: String
    let closeLabel: String
    var closeIdentifier: String? = nil
    var closeSide = Theme.Touch.minimum
    var headingSize: CGFloat = 26
    let close: () -> Void
    @ViewBuilder let heading: (Text) -> Heading

    private let medal: CGFloat = 52

    var body: some View {
        HStack(spacing: 4) {
            Group {
                if emblem == "MoonR4-warehouse" {
                    Image(decorative: emblem).resizable().scaledToFit()
                        .scaleEffect(1.38, anchor: .leading)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "sparkle").foregroundStyle(.white)
                                .offset(x: 34, y: 4)
                        }
                } else {
                    Color.clear
                }
            }
            .frame(width: medal, height: medal)
            .accessibilityHidden(true)
            heading(Text(title))
                .font(.system(size: headingSize, weight: .black, design: .rounded))
                .overlay(alignment: .trailing) {
                    if emblem == "MoonR4-warehouse" {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.94, blue: 0.65))
                            .offset(x: 66, y: -6)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                }
                .foregroundStyle(Moonlight.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            ModalCloseControl(label: closeLabel, identifier: closeIdentifier ?? closeLabel, action: close)
                .frame(width: closeSide, height: closeSide)
                .background { MoonlightClosePlate() }
                .frame(width: medal)
        }
    }
}
