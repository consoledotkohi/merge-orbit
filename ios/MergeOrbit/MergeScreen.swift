import SwiftUI
import UIKit
import MergeOrbitCore

enum CooldownFocus: Hashable { case info, overlay, confirmation, sale, saleConfirmation }

/** S1 머지 화면: 위 줄 → 주문 줄 → 보드 → 아래 줄 */
struct MergeScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var cooldownFocus: CooldownFocus?
    @AccessibilityFocusState private var creditsFocus: CreditsFocus?
    @State private var showsCredits = false
    @State private var cooldownConfirmation: ClayConfirmation<CooldownSkipQuote>?
    @State private var saleConfirmation: ClayConfirmation<ItemSaleQuote>?
    private let store: GameStore
    @State private var boardFrame = CGRect.zero
    @State private var receipt: Receipt?
    @State private var creditsCenter: CGPoint?
    @State private var batchBonus: OrderBatchCompletion?
    @State private var page: StationPage?
    @State private var dockingOrderID: Int?
    @State private var orderToReveal: Int?
    @State private var storageFrame: CGRect = .zero
    @State private var dragLocation: CGPoint?
    @State private var isRecipeOpen = false

    init(store: GameStore) {
        self.store = store
        _page = State(initialValue: store.playLocation == .village ? .village : nil)
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = StationLayout(size: proxy.size, displayScale: displayScale,
                                       safeBottom: proxy.safeAreaInsets.bottom)
            if layout.needsScroll {
                ScrollView {
                    station(layout)
                        .padding(.leading, layout.origin.x)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, StationLayout.edgeInset)
                        .padding(.bottom, layout.bottomInset)
                }
            } else {
                station(layout)
                    .position(x: layout.origin.x + layout.width / 2, y: layout.origin.y + layout.height / 2)
            }
        }
        .allowsHitTesting(!showsCredits)
        .accessibilityHidden(showsCredits)
        .overlayPreferenceValue(CreditsAnchor.self) { anchor in
            if showsCredits, let anchor {
                GeometryReader { proxy in
                    let width = min(276, max(0, proxy.size.width - 24))
                    let chip = proxy[anchor]
                    let leading = min(max(12, chip.midX - width / 2), proxy.size.width - width - 12)
                    ZStack(alignment: .topLeading) {
                        ModalBackdrop(dismiss: dismissCredits)
                        CreditsPopover(balance: store.game.station.credits,
                                       current: store.game.station.orderBatch,
                                       previous: store.game.station.lastCompletedOrderBatch,
                                       focus: $creditsFocus, dismiss: dismissCredits)
                            .frame(width: width)
                            .padding(.leading, leading)
                            .padding(.top, max(0, chip.maxY) + 8)
                    }
                }
            }
        }
        .onChange(of: canInspectCredits) { _, available in
            if !available { showsCredits = false }
        }
        // 모달·비활성·이탈 중에는 더블 터치 첫 탭 기록을 이어 가지 않는다.
        .onChange(of: boardInputPaused) { _, paused in
            if paused { store.resetDoubleTouch() }
        }
        .onChange(of: store.restoreRevision) {
            receipt = nil
            batchBonus = nil
            cooldownConfirmation = nil
            saleConfirmation = nil
            showsCredits = false
            dockingOrderID = nil
            orderToReveal = nil
            dragLocation = nil
            isRecipeOpen = false
        }
        .onDisappear { store.resetDoubleTouch() }
        .onChange(of: showsCredits) { _, visible in
            if !visible { creditsFocus = canInspectCredits ? .chip : nil }
        }
        .background {
            GeometryReader { proxy in
                Image(decorative: "clay-sky")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                    .clipped()
            }
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
    }

    private func orderNavigation(_ layout: StationLayout) -> some View {
        let credits = displayedCredits ?? store.game.station.credits
        let available = store.game.buildings.filter {
            $0.isUnlocked && ($0.cost.map { $0 <= credits } ?? false)
        }.count
        let side = layout.navigationSide
        let faceInset: CGFloat = side < 46 ? 1 : 0
        let ticketBleed = store.game.station.orders.isEmpty ? 0
            : OrderStrip.ticketBottomBleed(ticketHeight: layout.ticketHeight)
        return VStack(spacing: 0) {
            ToyPlanetButton(kind: .shop, compact: layout.compact, iconOnly: true, faceInset: faceInset) {
                page = .shop
            }
            .frame(width: side, height: side)
            Spacer(minLength: 0)
            ToyPlanetButton(kind: .village, compact: layout.compact, iconOnly: true,
                            badge: available > 0 ? String(available) : nil, faceInset: faceInset) {
                openVillage()
            }
            .frame(width: side, height: side)
        }
        .frame(width: side, height: layout.orderHeight + ticketBleed + 2 * faceInset)
        .offset(y: -faceInset)
        .frame(width: layout.navigationWidth, height: layout.orderHeight, alignment: .topLeading)
    }

    private var firstSteps: String? {
        let game = store.game
        guard game.guidesGate || game.guidesGreenhouse else { return nil }
        if game.guidesGreenhouse {
            guard let cost = game.buildings.first(where: { $0.id == 12 })?.cost else { return nil }
            let missing = cost - game.station.credits
            return missing > 0 ? "다음은 온실이에요! 손님에게 납품해 금화 \(missing)개를 더 모아요."
                : "마을에서 온실을 업그레이드해 보세요."
        }
        if let gate = game.buildings.first, game.canBuild(gate) {
            return "왼쪽 마을 버튼을 눌러 금화 18개로 도킹 게이트를 완성해요."
        }
        let orders = game.station.displayOrders
        if let ready = orders.first(where: { $0.isReady(on: game.board) }) {
            return "\(ready.guestName)의 체크를 눌러 납품하고 금화를 받아요."
        }
        if game.board.emptyCount == 0 { return "같은 그림을 겹쳐 합치면 빈칸이 생겨요." }
        let ore = game.board.count(of: Item(chain: .miner, level: 2))
        let rocks = game.board.count(of: Item(chain: .miner, level: 1))
        if ore >= 2 && orders.contains(where: { $0.id == 2 }) {
            return "철광석 두 개를 겹쳐 금속판을 만들어요."
        }
        if rocks >= 2 {
            return "돌조각을 다른 돌조각 위로 끌어요. 잠긴 돌조각에도 합칠 수 있어요!"
        }
        if orders.contains(where: { $0.id == 1 }) {
            return rocks == 0 ? "아래 소행성 채굴기를 눌러 돌조각을 꺼내요. 에너지 1개를 써요."
                : "돌조각을 잠긴 돌조각 위로 끌어요. 옆 자물쇠에 재료가 보여요."
        }
        if orders.contains(where: { $0.id == 2 }) {
            return "철광석 두 개를 합치면 금속판! 주문 그림을 누르면 제작법이 열려요."
        }
        return "수경 농장에서 씨앗을 꺼내 합쳐요. 주문 그림을 눌러 제작법을 확인해요."
    }

    private func station(_ layout: StationLayout) -> some View {
        let revision = store.restoreRevision
        return VStack(spacing: 0) {
            StationHUD(store: store, width: layout.width, spacing: layout.controlGap, showsMultiplier: true,
                       onProfile: { page = .profile },
                       onEnergy: { store.isEnergyPanelOpen.toggle() },
                       onMatter: { page = .matter },
                       isNavigationCurrent: {
                           page == nil && store.cooldownPosition == nil && cooldownConfirmation == nil
                               && saleConfirmation == nil
                       },
                       creditsOverride: displayedCredits,
                       onCreditsCenterChange: { creditsCenter = $0 },
                       onCredits: { showsCredits = true },
                       isCreditsCurrent: { canInspectCredits && !showsCredits },
                       creditsFocus: $creditsFocus)
                .id(revision)
                .frame(width: layout.width, height: StationLayout.minimumTouch)
            HStack(alignment: .top, spacing: layout.controlGap) {
                orderNavigation(layout)
                if store.game.station.orders.isEmpty {
                    StationHeader(store: store)
                        .frame(height: layout.orderHeight)
                } else {
                    OrderStrip(store: store, portraitHeight: layout.portraitHeight,
                               ticketHeight: layout.ticketHeight, orderToReveal: $orderToReveal,
                               promotionSuspended: dragLocation != nil || showsCredits || !canInspectCredits) {
                        guard revision == store.restoreRevision else { return }
                        presentDelivery($0, layout: layout)
                    }
                    .id(revision)
                }
            }
            .frame(width: layout.width)
            .padding(.top, layout.rowGap)
            BoardView(
                store: store,
                cellSide: layout.cellSide,
                boardFrame: $boardFrame,
                onDropOutside: { position, point in
                    if isOverStorage(point) { store.store(from: position) }
                },
                onDragMove: { dragLocation = $0 }
            )
            .id(revision)
            .frame(width: layout.width, height: layout.boardHeight)
            .overlay(alignment: .top) {
                if let message = firstSteps, receipt == nil, batchBonus == nil,
                   BoardLayout.allPositions.filter({ $0.row < 2 }).allSatisfy({ store.game.board[$0] == .sealed }) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles").foregroundStyle(.indigo).accessibilityHidden(true)
                        Text(message).font(.jua(.subheadline)).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Color.indigo)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 15))
                    .shadow(color: .black.opacity(0.14), radius: 3, y: 2)
                    .padding(.horizontal, 10).padding(.top, 6)
                    .allowsHitTesting(false)
                }
            }
            .padding(.top, layout.rowGap)
            .task(id: batchBonus?.number) {
                guard batchBonus != nil else { return }
                try? await Task.sleep(for: .milliseconds(1_200))
                guard !Task.isCancelled, revision == store.restoreRevision else { return }
                batchBonus = nil
            }
            BottomBar(page: $page, store: store, layout: layout,
                      isStorageHighlighted: dragLocation.map(isOverStorage) ?? false,
                      cooldownFocus: $cooldownFocus, openCooldownConfirmation: openCooldownConfirmation,
                      openSaleConfirmation: openSaleConfirmation,
                      onRecipeVisibility: { isRecipeOpen = $0 })
                .id(revision)
                .frame(width: layout.width, height: layout.footerHeight)
                .padding(.top, StationLayout.boardFooterGap)
        }
        .overlay {
            if let receipt, !reduced {
                RewardFlight(receipt: receipt, creditsCenter: creditsCenter ?? receipt.guest)
                    .id(receipt.delivery.order.id)
            }
        }
        .overlay(alignment: .top) {
            if let batchBonus {
                OrderBatchCelebration(bonus: batchBonus.bonusCredits)
                    .id(batchBonus.number)
                    .padding(.top, boardFrame.minY + 4)
            }
        }
        .coordinateSpace(name: "station")
        .overlay(alignment: .top) {
            ZStack {
                if let item = store.discoveryBanner, !store.isEnergyPanelOpen {
                    DiscoveryBanner(item: item).padding(.top, 50)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(reduced ? nil : .spring(duration: 0.3), value: store.discoveryBanner)
        }
        .allowsHitTesting(!store.isEnergyPanelOpen)
        .accessibilityElement(children: store.isEnergyPanelOpen ? .ignore : .contain)
        .accessibilityHidden(store.isEnergyPanelOpen)
        .overlay {
            ZStack {
                if store.isEnergyPanelOpen {
                    ModalBackdrop()
                    EnergyPanel(store: store)
                        .id(revision)
                        .padding(.top, 42)
                        .padding(.bottom, layout.footerHeight)
                        .transition(reduced ? .opacity : .scale(scale: 0.95).combined(with: .opacity))
                }
            }
            .animation(reduced ? nil : .smooth(duration: 0.2), value: store.isEnergyPanelOpen)
        }
        .overlay {
            ZStack {
                if let message = store.toast, !store.isEnergyPanelOpen {
                    Text(message)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.75), in: Capsule())
                        .id(message)
                        .transition(reduced ? .opacity : .offset(y: 12).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(reduced ? nil : .smooth(duration: 0.24), value: store.toast)
        }
        .onChange(of: store.toast) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .onChange(of: canPresentRanchPlacement, initial: true) { _, ready in
            if ready { store.presentRanchPlacementNotice() }
        }
        .onPreferenceChange(StorageFrameKey.self) { storageFrame = $0 }
        #if DEBUG
        // 스크린샷용: xcrun simctl launch ... -screen shop
        .task {
            guard let name = UserDefaults.standard.string(forKey: "screen") else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, revision == store.restoreRevision else { return }
            page = StationPage.allCases.first { "\($0)" == name }
            switch name {
            case "intro": store.cutscene = .intro
            case "story": store.cutscene = Cutscene.chapter(UserDefaults.standard.integer(forKey: "chapter"))
            case "levelup": store.levelUp = LevelUpNotice(level: 13, energy: 100, energyFilled: true)
            case "energy": store.isEnergyPanelOpen = true
            case "affinity": store.showAffinityNotice(AffinityNotice(species: .porong, hearts: 2, movedIn: false))
            case "movein": store.showAffinityNotice(AffinityNotice(species: .tinkerbot, hearts: 5, movedIn: true))
            default: break
            }
        }
        #endif
        .task {
            // 효과음 합성, 진동 엔진 준비를 첫 터치 전에 끝내 둔다
            Haptics.prepare()
            while !Task.isCancelled {
                store.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .sheet(item: sheetPage) {
            StationSheet(store: store, page: $0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: coverPage, onDismiss: {
            guard revision == store.restoreRevision else { return }
            if let dockingOrderID {
                orderToReveal = dockingOrderID
                self.dockingOrderID = nil
            }
        }) { page in
            StationCover(store: store, page: page) { orderID in
                guard revision == store.restoreRevision else { return }
                dockingOrderID = orderID
            }
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(isPresented: Binding(get: { store.isStorageOpen }, set: { store.isStorageOpen = $0 })) {
            StoragePopup(store: store) { store.isStorageOpen = false }
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
        .fullScreenCover(isPresented: Binding(
            get: { store.starlightLensPosition != nil },
            set: { if !$0 { store.starlightLensPosition = nil } }
        )) {
            if let lens = store.starlightLensPosition {
                StarlightLensPopup(store: store, lens: lens) { store.starlightLensPosition = nil }
                    .id(revision)
                    .presentationBackground(.clear)
                    .interactiveDismissDisabled()
            }
        }
        // 마을이 열려 있으면 마을 화면이 컷신을 띄운다
        .fullScreenCover(item: Binding(
            get: { page == nil ? store.cutscene : nil },
            set: { if revision == store.restoreRevision { store.cutscene = $0 } }
        )) { scene in
            CutscenePlayer(scene: scene) {
                guard revision == store.restoreRevision else { return }
                store.finishCutscene(scene)
            }
                .id(revision)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .overlay {
            if let position = store.cooldownPosition {
                CooldownOverlay(store: store, position: position, focus: $cooldownFocus,
                                openConfirmation: openCooldownConfirmation) { store.cooldownPosition = nil }
                    .transition(.opacity)
            }
        }
        .overlay {
            if let notice = store.levelUp {
                LevelUpOverlay(notice: notice) { store.levelUp = nil }
                    .transition(.opacity)
            }
        }
        .overlay {
            // 마을, 상점처럼 화면을 덮는 곳이 열려 있으면 그 화면이 띄운다
            if page == nil, let notice = store.affinityNotice {
                AffinityOverlay(notice: notice, goToVillage: {
                    store.dismissAffinityNotice()
                    openVillage()
                }, close: { store.dismissAffinityNotice() })
                .transition(.opacity)
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.affinityNotice)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.cooldownPosition)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.levelUp)
        .allowsHitTesting(visibleCooldownConfirmation == nil && visibleSaleConfirmation == nil)
        .accessibilityHidden(visibleCooldownConfirmation != nil || visibleSaleConfirmation != nil)
        .overlay {
            if let confirmation = visibleSaleConfirmation {
                saleConfirmationCard(confirmation)
                    .id(confirmation.id)
            } else if let confirmation = visibleCooldownConfirmation {
                cooldownConfirmationCard(confirmation)
                    .id(confirmation.id)
            }
        }
        .onChange(of: currentCooldownQuote) { _, latest in
            if let confirmation = cooldownConfirmation, confirmation.value != latest {
                dismissCooldownConfirmation()
            }
        }
        .onChange(of: saleConfirmation != nil && visibleSaleConfirmation == nil) { _, invalid in
            if invalid { dismissSaleConfirmation() }
        }
        .onDisappear { saleConfirmation = nil }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            dismissCooldownConfirmation()
            dismissSaleConfirmation()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            dismissCooldownConfirmation()
            dismissSaleConfirmation()
        }
        .transaction { if reduced { $0.animation = nil; $0.disablesAnimations = true } }
    }

    private var acceptsCooldownInput: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active
            && page == nil && !store.isEnergyPanelOpen && !store.isStorageOpen
            && store.starlightLensPosition == nil && store.cutscene == nil
            && store.levelUp == nil && store.affinityNotice == nil
    }

    private var boardInputPaused: Bool {
        scenePhase != .active || page != nil || store.isEnergyPanelOpen || store.isStorageOpen
            || store.starlightLensPosition != nil || store.cooldownPosition != nil || store.cutscene != nil
            || store.levelUp != nil || store.affinityNotice != nil
            || receipt != nil || batchBonus != nil || cooldownConfirmation != nil || saleConfirmation != nil
            || isRecipeOpen
    }

    private var canPresentRanchPlacement: Bool {
        store.hasRanchPlacementNotice && store.toast == nil && !boardInputPaused
            && !showsCredits && dragLocation == nil
    }

    private var currentCooldownQuote: CooldownSkipQuote? {
        guard let confirmation = cooldownConfirmation, acceptsCooldownInput else { return nil }
        return store.cooldownSkipQuote(for: confirmation.value.route, at: store.now)
    }

    private var visibleCooldownConfirmation: ClayConfirmation<CooldownSkipQuote>? {
        guard let confirmation = cooldownConfirmation, currentCooldownQuote == confirmation.value else { return nil }
        return confirmation
    }

    private func openCooldownConfirmation(_ quote: CooldownSkipQuote) {
        guard cooldownConfirmation == nil, saleConfirmation == nil, acceptsCooldownInput,
              store.cooldownSkipQuote(for: quote.route, at: store.gameplayTime) == quote else { return }
        cooldownConfirmation = ClayConfirmation(value: quote)
    }

    private func dismissCooldownConfirmation() {
        guard let confirmation = cooldownConfirmation else { return }
        cooldownConfirmation = nil
        cooldownFocus = confirmation.value.route == .overlay && store.cooldownPosition != nil
            && store.cooldownSkipQuote(for: .overlay, at: store.now) != nil ? .overlay : .info
    }

    private func confirmCooldownSkip(_ confirmation: ClayConfirmation<CooldownSkipQuote>) {
        guard cooldownConfirmation?.id == confirmation.id else { return }
        let timestamp = store.gameplayTime
        let quote = confirmation.value
        let accepts = acceptsCooldownInput
        let isCurrent = accepts && store.cooldownSkipQuote(for: quote.route, at: timestamp) == quote
        dismissCooldownConfirmation()
        guard isCurrent else {
            // 입력이 열려 있는데 가격이 바뀌어 닫힌 경우만 안내한다 (지출 경로는 다시 거치지 않는다)
            if accepts, UIApplication.shared.applicationState == .active { store.showCooldownQuoteChanged() }
            return
        }
        guard quote.balance >= quote.cost else {
            store.showCooldownSkipShortfall()
            return
        }
        if store.skipCooldown(quote, at: timestamp), quote.route == .overlay {
            store.cooldownPosition = nil
            cooldownFocus = .info
        }
    }

    private func cooldownConfirmationCard(_ confirmation: ClayConfirmation<CooldownSkipQuote>) -> some View {
        let quote = confirmation.value
        return OverlayCard(dismiss: nil) {
            VStack(spacing: 8) {
                ClayTitle(title: "\(quote.source.name) 대기 건너뛰기")
                    .accessibilityFocused($cooldownFocus, equals: .confirmation)
                Text("다이아 \(quote.cost)개를 사용할까요?")
                    .font(.subheadline)
            }
        } actions: {
            ClayConfirmationActions(
                id: confirmation.id,
                isCurrent: { acceptsCooldownInput && visibleCooldownConfirmation?.id == confirmation.id },
                cancel: dismissCooldownConfirmation,
                confirm: { confirmCooldownSkip(confirmation) }
            ) {
                Text("취소")
            } confirmLabel: {
                Text("사용")
            }
        }
        .accessibilityAction(.escape) { dismissCooldownConfirmation() }
        .onKeyPress(.escape) {
            dismissCooldownConfirmation()
            return .handled
        }
        .onAppear { cooldownFocus = .confirmation }
    }

    private var acceptsSaleInput: Bool {
        acceptsCooldownInput && store.cooldownPosition == nil && cooldownConfirmation == nil
            && receipt == nil && batchBonus == nil && !showsCredits && !isRecipeOpen && dragLocation == nil
    }

    private var visibleSaleConfirmation: ClayConfirmation<ItemSaleQuote>? {
        guard let confirmation = saleConfirmation, acceptsSaleInput,
              store.selectedSaleQuote == confirmation.value else { return nil }
        return confirmation
    }

    private func openSaleConfirmation(_ quote: ItemSaleQuote) {
        guard saleConfirmation == nil, acceptsSaleInput, store.selectedSaleQuote == quote else { return }
        saleConfirmation = ClayConfirmation(value: quote)
    }

    private func dismissSaleConfirmation() {
        guard saleConfirmation != nil else { return }
        saleConfirmation = nil
        cooldownFocus = acceptsSaleInput && store.selectedSaleQuote != nil ? .sale : nil
    }

    private func confirmSale(_ confirmation: ClayConfirmation<ItemSaleQuote>) {
        guard visibleSaleConfirmation?.id == confirmation.id else { return }
        saleConfirmation = nil
        if store.sellSelected(confirmation.value) {
            cooldownFocus = .info
            AccessibilityNotification.Announcement("판매 완료, 금화 \(confirmation.value.price)개 획득").post()
        }
    }

    private func saleConfirmationCard(_ confirmation: ClayConfirmation<ItemSaleQuote>) -> some View {
        let quote = confirmation.value
        return OverlayCard(dismiss: nil) {
            VStack(spacing: 8) {
                ClayTitle(title: "\(quote.cell.saleDisplayName) 판매")
                    .accessibilityFocused($cooldownFocus, equals: .saleConfirmation)
                Text("금화 \(quote.price)개를 받아요.")
                    .font(.subheadline)
                if quote.neededForOrder {
                    Text("현재 주문에 필요한 아이템이에요.")
                        .font(.subheadline)
                }
            }
        } actions: {
            ClayConfirmationActions(
                id: confirmation.id,
                isCurrent: { visibleSaleConfirmation?.id == confirmation.id },
                cancel: dismissSaleConfirmation,
                confirm: { confirmSale(confirmation) }
            ) {
                Text("취소")
            } confirmLabel: {
                Text("판매")
            }
        }
        .accessibilityAction(.escape) { dismissSaleConfirmation() }
        .onKeyPress(.escape) {
            dismissSaleConfirmation()
            return .handled
        }
        .onAppear { cooldownFocus = .saleConfirmation }
    }

    private var displayedCredits: Int? {
        guard let receipt, !reduced else { return nil }
        return max(0, store.game.station.credits - receipt.creditIncrease)
    }

    private var canInspectCredits: Bool {
        scenePhase == .active && page == nil && receipt == nil && batchBonus == nil
            && !store.isEnergyPanelOpen && !store.isStorageOpen && store.starlightLensPosition == nil
            && store.cooldownPosition == nil && cooldownConfirmation == nil && saleConfirmation == nil
            && store.cutscene == nil && store.levelUp == nil && store.affinityNotice == nil
    }

    private func dismissCredits() {
        showsCredits = false
    }

    private func presentDelivery(_ phase: DeliveryPresentation, layout: StationLayout) {
        switch phase {
        case .started(let delivery, let targets, let guest, let creditIncrease, let start):
            let grid = BoardGrid(origin: boardFrame.origin, side: layout.cellSide, displayScale: displayScale)
            let pieces = zip(delivery.positions, delivery.order.requiredCells).compactMap { position, cell in
                targets[cell].map { Receipt.Piece(id: position, cell: cell, start: grid.center(of: position), target: $0) }
            }
            receipt = Receipt(delivery: delivery, pieces: pieces, guest: guest, creditIncrease: creditIncrease, start: start)
        case .coinStarted(let start):
            receipt?.coinStart = start
        case .finished(let delivery):
            finishDelivery(delivery)
        case .cancelled(let complete):
            if complete, let delivery = receipt?.delivery {
                finishDelivery(delivery)
            } else {
                receipt = nil
            }
        }
    }

    private func finishDelivery(_ delivery: Delivery) {
        receipt = nil
        var announcement = "주문 완료, 금화 \(delivery.credits)개"
        if let bonus = delivery.completedOrderBatch {
            batchBonus = bonus
            announcement += ", 주문 묶음 완료, 보너스 금화 \(bonus.bonusCredits)개 포함"
        }
        AccessibilityNotification.Announcement(announcement).post()
    }

    private func openVillage() {
        store.setPlayLocation(.village)
        page = .village
    }

    /** 상점처럼 화면 전체를 덮는 곳과, 아래에서 올라오는 시트를 나눈다 */
    private var coverPage: Binding<StationPage?> {
        Binding(get: { page?.isFullScreen == true ? page : nil }, set: { next in
            if page == .village && next == nil { store.setPlayLocation(.board) }
            page = next
        })
    }

    private var sheetPage: Binding<StationPage?> {
        Binding(get: { page?.isFullScreen == false ? page : nil }, set: { page = $0 })
    }

    private func isOverStorage(_ point: CGPoint) -> Bool {
        storageFrame.insetBy(dx: -8, dy: -8).contains(point)
    }
}

/// Reserve reachable controls, then give the proposed space to the largest square-cell board.
private struct StationLayout {
    static let minimumTouch: CGFloat = 44
    static let edgeInset: CGFloat = 2
    private static let minimumGap: CGFloat = 4
    static let boardFooterGap: CGFloat = 8
    private static let footerInset: CGFloat = 3

    let width: CGFloat
    let cellSide: CGFloat
    let boardHeight: CGFloat
    let portraitHeight: CGFloat
    let ticketHeight: CGFloat
    let navigationWidth: CGFloat
    let navigationSide: CGFloat
    let footerHeight: CGFloat
    let rowGap: CGFloat
    let bottomInset: CGFloat
    let needsScroll: Bool
    let origin: CGPoint

    var compact: Bool { cellSide < 52 }
    var orderHeight: CGFloat { portraitHeight + ticketHeight }
    var height: CGFloat { Self.minimumTouch + orderHeight + boardHeight + footerHeight + 2 * rowGap + Self.boardFooterGap }
    var controlGap: CGFloat { compact ? 4 : 6 }
    var actionSide: CGFloat { max(Self.minimumTouch, cellSide) }
    var infoWidth: CGFloat { width - actionSide - controlGap }

    init(size: CGSize, displayScale: CGFloat, safeBottom: CGFloat) {
        let rim = 2 * BoardGrid.rim
        let maxWidth = min(480, max(0, size.width - 22))
        bottomInset = max(0, 7.5 - safeBottom)
        let chromeMinimum = 2 * Self.minimumTouch + OrderStrip.minimumTicketHeight + 2 * Self.footerInset
            + 2 * Self.minimumGap + Self.boardFooterGap + Self.edgeInset + bottomInset
        let room = size.height - chromeMinimum - rim
        let scale = max(1, displayScale)
        func pixels(_ value: CGFloat) -> CGFloat { floor(value * scale) / scale }

        // The footer consumes one more cell side, or 44pt when the cells are smaller.
        let rows = CGFloat(BoardLayout.rows)
        let gridGaps = BoardGrid.gap(displayScale: scale) * (rows - 1)
        let fitting = min(
            BoardGrid.fittingSide(in: CGSize(width: maxWidth - rim, height: room - Self.minimumTouch),
                                  displayScale: scale),
            pixels((room - gridGaps) / (rows + 1))
        )
        // Keep the controls reachable by scrolling when a very short viewport cannot fit them.
        let minimum = BoardGrid.fittingSide(
            in: CGSize(width: min(282, maxWidth) - rim, height: .greatestFiniteMagnitude),
            displayScale: scale
        )
        let side = max(fitting, minimum)
        cellSide = side
        let boardSize = BoardGrid(side: side, displayScale: scale).size
        width = boardSize.width + rim
        boardHeight = boardSize.height + rim
        let buttonSide = max(Self.minimumTouch, side)
        let spare = size.height - boardHeight - chromeMinimum - buttonSide
        needsScroll = spare < -0.0001
        let extra = max(0, spare)

        let availablePortrait = Self.minimumTouch + pixels(min(72, extra * 0.60))
        let ticket = OrderStrip.minimumTicketHeight + pixels(min(20, extra * 0.15))
        let footer = buttonSide + 2 * Self.footerInset
        let gap = Self.minimumGap + pixels(min(13, extra * 0.25 / 2))
        let navigationColumn = max(Self.minimumTouch, min(80, pixels((availablePortrait + ticket - Self.minimumGap) / 2)))
        let orderWidth = boardSize.width + rim - navigationColumn - (side < 52 ? 4 : 6)
        let portrait = min(availablePortrait, pixels(OrderStrip.maximumPortraitHeight(in: orderWidth)))
        portraitHeight = portrait
        ticketHeight = ticket
        // Keep the order viewport width while fitting two square buttons to the visible row.
        navigationWidth = navigationColumn
        navigationSide = max(Self.minimumTouch, min(navigationColumn, pixels((portrait + ticket - 8) / 2)))
        footerHeight = footer
        rowGap = gap

        let height = Self.minimumTouch + portrait + ticket + boardHeight + footer + 2 * gap + Self.boardFooterGap
        origin = CGPoint(x: pixels(max(0, (size.width - width) / 2)),
                         y: pixels(max(0, size.height - height - bottomInset)))
    }
}

struct StorageFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

// MARK: - 위 줄 (M1~M5)

// MARK: - 아래 줄 (M8~M10)

private struct BottomBar: View {
    @Binding var page: StationPage?
    let store: GameStore
    let layout: StationLayout
    let isStorageHighlighted: Bool
    let cooldownFocus: AccessibilityFocusState<CooldownFocus?>.Binding
    let openCooldownConfirmation: (CooldownSkipQuote) -> Void
    let openSaleConfirmation: (ItemSaleQuote) -> Void
    let onRecipeVisibility: (Bool) -> Void
    @State private var recipe: RecipeDestination?

    private enum RecipeDestination: Hashable, Identifiable {
        case machines
        case product(Cell)

        var id: Self { self }
    }

    var body: some View {
        let side = layout.actionSide
        HStack(spacing: layout.controlGap) {
            storage.frame(width: side, height: side)
            HStack(spacing: 0) {
                info.frame(maxWidth: .infinity, maxHeight: .infinity)
                if store.game.isProcessingUnlocked {
                    greenhouse.frame(width: side, height: side)
                }
                tidy.frame(width: side, height: side)
                    .padding(.trailing, layout.compact ? 3 : 5)
            }
            .frame(width: layout.infoWidth, height: layout.footerHeight)
            .background {
                InfoCardFace()
                    .fill(.linearGradient(colors: [ToyPlanetSurface.cream, Color(red: 1, green: 0.94, blue: 0.87)],
                                          startPoint: .top, endPoint: .bottom))
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.18), radius: 3, y: 3)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .onChange(of: recipe != nil) { _, open in
            if open {
                store.resetDoubleTouch()
                onRecipeVisibility(true)
            }
        }
        .fullScreenCover(item: $recipe, onDismiss: { onRecipeVisibility(false) }) { destination in
            Group {
                switch destination {
                case .machines:
                    OrderRecipePopup(processing: store, close: { recipe = nil })
                case .product(let cell):
                    if case .processed = cell {
                        OrderRecipePopup(root: cell, store: store, close: { recipe = nil })
                    } else {
                        OrderRecipePopup(root: cell, store: store, close: { recipe = nil })
                            .dynamicTypeSize(MergeOrbitApp.gameTextSize)
                    }
                }
            }
            .presentationBackground(.clear)
            .interactiveDismissDisabled()
        }
    }

    private var storage: some View {
        ToyPlanetButton(kind: .storage, compact: layout.compact, iconOnly: true,
                        badge: "\(store.game.storage.count)/\(store.game.storageCapacity)",
                        highlighted: isStorageHighlighted) {
            store.isStorageOpen.toggle()
        }
        .accessibilityIdentifier("merge-storage")
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: StorageFrameKey.self, value: proxy.frame(in: .global))
            }
        }
    }

    private var tidy: some View {
        ToyPlanetButton(kind: .tidy, compact: layout.compact, iconOnly: true, action: store.sortBoard)
    }

    private var greenhouse: some View {
        ToyPlanetButton(kind: .mixer, compact: layout.compact, iconOnly: true) {
            recipe = .machines
        }
        .accessibilityIdentifier("merge-mixer")
    }

    private var info: some View {
        InfoBar(store: store, compact: layout.compact, cooldownFocus: cooldownFocus,
                openCooldownConfirmation: openCooldownConfirmation, openSaleConfirmation: openSaleConfirmation) {
            let cell = store.selected.map { store.game.board[$0] }
            if let cell, OrderRecipePopup.opensRecipe(cell) {
                recipe = .product(cell)
            } else {
                page = .catalog
            }
        }
    }
}

private struct InfoBar: View {
    let store: GameStore
    let compact: Bool
    let cooldownFocus: AccessibilityFocusState<CooldownFocus?>.Binding
    let openCooldownConfirmation: (CooldownSkipQuote) -> Void
    let openSaleConfirmation: (ItemSaleQuote) -> Void
    let openInfo: () -> Void

    private var offer: CooldownSkipQuote? { store.cooldownSkipQuote(for: .info, at: store.now) }

    private func isStandardGenerator(_ cell: Cell?) -> Bool {
        switch cell {
        case .generator, .ranch, .mill: true
        default: false
        }
    }

    var body: some View {
        if let quote = store.selectedSaleQuote {
            HStack(spacing: 8) {
                let details = saleDetails(quote)
                ViewThatFits(in: .vertical) {
                    details.fixedSize(horizontal: false, vertical: true)
                    ScrollView { details }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .id(quote.pieceID)

                Button { openSaleConfirmation(quote) } label: {
                    HStack(spacing: 3) {
                        Image(decorative: "toy-planet-hud-coin")
                            .resizable().scaledToFit()
                            .frame(width: 16, height: 16)
                        Text("+\(quote.price)")
                            .font(.footnote.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .frame(width: StationLayout.minimumTouch, height: StationLayout.minimumTouch)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("판매")
                .accessibilityValue("금화 \(quote.price)개")
                .accessibilityHint("판매 확인 열기")
                .accessibilityFocused(cooldownFocus, equals: .sale)
                .layoutPriority(1)
            }
        } else {
            standardInfo
        }
    }

    private var pendingProducers: (visible: String, spoken: String)? {
        let game = store.game
        let chains = game.pendingGeneratorChains
        var names = chains.map(\.generatorName)
        if game.isRanchPending { names.append("별빛 목장") }
        if game.isMillPending { names.append("별가루 제분소") }
        guard let first = names.first else { return nil }
        let visible: String
        if names.count > 1 {
            visible = "\(names.count)개 · 빈칸 필요"
        } else {
            let shortName = switch chains.first {
            case .sporeFarm: "포자 농장"
            case .cargoDock: "화물 도크"
            case nil: game.isMillPending ? "제분소" : "목장"
            default: first
            }
            visible = "\(shortName) · 빈칸 필요"
        }
        return (visible, "\(names.joined(separator: ", ")) 지급에 보드 빈칸이 필요해요.")
    }

    private func saleDetails(_ quote: ItemSaleQuote) -> some View {
        let detail = switch quote.cell {
        case .item(let item): itemMergeDetail(item)
        case .processed: "온실 믹서기"
        case .converted: quote.cell.selfMergeResultName.map { "합치면 \($0)" } ?? "가공 재료"
        case .kitchen(let item): kitchenDetail(item)
        default: ""
        }
        let pending = pendingProducers
        return Button(action: openInfo) {
            VStack(alignment: .leading, spacing: 0) {
                Text(quote.cell.saleDisplayName)
                    .font(.jua(.footnote))
                if let pending {
                    Text(pending.visible).font(.jua(.caption))
                } else if !detail.isEmpty {
                    Text(detail).font(.jua(.caption))
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 6)
            .frame(maxWidth: .infinity, minHeight: StationLayout.minimumTouch, alignment: .leading)
            .foregroundStyle(ToyPlanetSurface.ink)
            .contentShape(Rectangle())
        }
        .accessibilityLabel([quote.cell.saleDisplayName, detail, pending?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityHint("정보 열기")
        .accessibilityFocused(cooldownFocus, equals: .info)
    }

    private var standardInfo: some View {
        let current = offer
        let selection = store.selected.map { store.game.board[$0] }
        let opensEnergy = canOpenEnergy(for: selection)
        return Button {
            if let current {
                openCooldownConfirmation(current)
            } else if opensEnergy {
                store.isEnergyPanelOpen = true
            } else {
                openInfo()
            }
        } label: {
            content(selection, opensEnergy: opensEnergy)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .contextMenu {
            if current != nil {
                Button("정보", action: openInfo)
            }
        }
        .accessibilityFocused(cooldownFocus, equals: .info)
        .accessibilityActions {
            if current != nil {
                Button("정보", action: openInfo)
            }
        }
    }

    private func content(_ selection: Cell?, opensEnergy: Bool) -> some View {
        let summary = switch selection {
        case .item(let item):
            ("\(item.name) \(item.level)단계", itemMergeDetail(item))
        case .processed(let item):
            (item.displayName, "온실 믹서기")
        case .converted(let item):
            (BoardIngredient.converted(item).displayName,
             selection?.selfMergeResultName.map { "합치면 \($0)" } ?? "가공 재료")
        case .kitchen(let item):
            (item.displayName, kitchenDetail(item))
        case .generator(let generator):
            ("\(generator.name) \(generator.level)단계", generatorDetail)
        case .ranch:
            ("별빛 목장 1단계", generatorDetail)
        case .mill:
            ("별가루 제분소 1단계", generatorDetail)
        case .special(let source):
            (source.name, specialDetail(source))
        case .energyBox(let box):
            ("에너지 상자 · \(box.remainingDrops)회", "탭해서 조각 꺼내기")
        case .energyPiece(let piece):
            ("에너지 +\(piece.amount)", energyPieceDetail(amount: piece.amount))
        default:
            (boardStatus(opensEnergy: opensEnergy), "")
        }
        let pending = pendingProducers
        let title = pending != nil && isStandardGenerator(selection) && offer == nil
            ? summary.0 : visibleTitle(selection, title: summary.0, opensEnergy: opensEnergy)
        let details = [summary.0, summary.1, pending?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ". ")
        let titleFont: Font = switch selection {
        case .item, .processed, .generator, .ranch, .mill, .special, .energyBox, .energyPiece: .jua(.subheadline)
        default: .system(.subheadline, design: .rounded, weight: .heavy)
        }
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .lineLimit(pending != nil ? 1 : 2)
                if let pending {
                    Text(pending.visible)
                        .lineLimit(1)
                }
            }
                .font(titleFont)
                .minimumScaleFactor(0.75)
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(maxWidth: .infinity, alignment: .leading)

            Image(decorative: offer != nil ? "clay-timer" : opensEnergy ? "toy-planet-hud-bolt" : "clay-info")
                .resizable().scaledToFit()
                .frame(width: compact ? 21 : 26, height: compact ? 21 : 26)
                .frame(width: compact ? 29 : 35)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(details)
        .accessibilityHint(offer != nil ? "대기 건너뛰기" : opensEnergy ? "에너지 충전 열기" : "정보 열기")
        .foregroundStyle(ToyPlanetSurface.ink)
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    /** 합치기가 가능할 때만 결과를 보여 준다. 가공 결과와 마지막 단계는 보유 수만 알린다 */
    private func kitchenDetail(_ item: KitchenBoardItem) -> String {
        let owned = "보드에 \(store.game.board.count(of: item))개"
        guard let result = Cell.kitchen(item).selfMergeResultName else { return owned }
        return "\(owned) · 합치면 \(result)"
    }

    /// 합치기 결과는 `MergeGame.merge`만 기준으로 한다. 수경 농장의 막힌 단계는 "더 합칠 수 없어요"로 알린다.
    private func itemMergeDetail(_ item: Item) -> String {
        if let result = Cell.item(item).selfMergeResultName { return "합치면 \(result)" }
        return item.chain == .hydrofarm && item.merged != nil ? "지금은 더 합칠 수 없어요" : "최고 단계"
    }

    private func energyPieceDetail(amount: Int) -> String {
        let claim = store.isEnergyPieceArmed ? "다시 탭해서 받기" : "두 번 탭해서 받기"
        return amount == 100 ? claim : "\(claim) · 같은 조각 합치기"
    }

    private var generatorDetail: String {
        let game = store.game
        if game.board.emptyCount == 0 { return "보드가 꽉 찼어요." }
        let cost = game.multiplier.energyCost
        if game.energy.current < cost { return "에너지가 부족해요." }
        return "탭하면 에너지 \(cost)로 생산"
    }

    private func specialDetail(_ source: SpecialGenerator) -> String {
        if source.kind == .starlightLens { return "탭해서 별빛 융합" }
        let remaining = "남은 \(source.remaining(at: store.now))회"
        guard let offer else { return remaining }
        let seconds = Int(ceil((source.cooldownUntil ?? store.now).timeIntervalSince(store.now)))
        return "\(remaining). \(seconds)초 남음. 다이아 \(offer.cost)개로 건너뛰기"
    }

    private func canOpenEnergy(for selection: Cell?) -> Bool {
        let game = store.game
        guard game.board.emptyCount > 0, game.energy.current < game.multiplier.energyCost else { return false }
        switch selection {
        case .item, .processed, .converted, .kitchen, .special, .energyBox, .energyPiece:
            return false
        case .generator, .ranch, .mill:
            return true
        default:
            guard !game.station.orders.contains(where: { $0.isReady(on: game.board) }) else { return false }
            var candidates: [Cell] = []
            for position in BoardLayout.allPositions {
                let cell = game.board[position]
                guard cell.isMovable else { continue }
                if candidates.contains(where: { MergeGame.merge($0, cell) != nil }) { return false }
                candidates.append(cell)
            }
            return true
        }
    }

    private func boardStatus(opensEnergy: Bool) -> String {
        if store.game.board.emptyCount == 0 { return "보드가 꽉 찼어요" }
        if opensEnergy { return "에너지가 부족해요" }
        return "도감"
    }

    private func visibleTitle(_ cell: Cell?, title: String, opensEnergy: Bool) -> String {
        if isStandardGenerator(cell), opensEnergy || store.game.board.emptyCount == 0 {
            return boardStatus(opensEnergy: opensEnergy)
        }
        if let offer, let until = offer.source.cooldownUntil {
            let seconds = Int(ceil(until.timeIntervalSince(store.now)))
            let remaining = String(format: "%02d:%02d", seconds / 60, seconds % 60)
            return "\(remaining) · 다이아 \(offer.cost)"
        }
        if case .special(let source) = cell, source.kind != .starlightLens {
            return "\(source.name) · \(source.remaining(at: store.now))회"
        }
        return title
    }

}

private struct InfoCardFace: Shape {
    func path(in rect: CGRect) -> Path {
        var path = RoundedRectangle(cornerRadius: 19).path(in: rect)
        let x = rect.midX
        path.move(to: CGPoint(x: x - 7, y: rect.minY + 1))
        path.addQuadCurve(to: CGPoint(x: x, y: rect.minY - 3),
                          control: CGPoint(x: x - 2, y: rect.minY - 3))
        path.addQuadCurve(to: CGPoint(x: x + 7, y: rect.minY + 1),
                          control: CGPoint(x: x + 2, y: rect.minY - 3))
        path.closeSubpath()
        return path
    }
}

private extension Cell {
    var saleDisplayName: String {
        switch self {
        case .item(let item): "\(item.name) \(item.level)단계"
        case .processed(let item): item.displayName
        case .converted(let item): BoardIngredient.converted(item).displayName
        case .kitchen(let item): item.displayName
        default: "아이템"
        }
    }
}

// MARK: - O1 에너지 패널



private struct EnergyPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: Focus?
    let store: GameStore
    @State private var confirmation: ClayConfirmation<EnergyRefillStatus>?
    @State private var inputSuspended = false
    @State private var inputRevision = 0
    @State private var restoresRefillFocus = false
    @State private var request: UUID?
    @State private var feedback: String?
    @State private var rewarded = false

    private enum Focus: Hashable { case panel, refill, confirmation }

    private enum ActionID: Hashable {
        case offer(EnergyRefillSource, cost: Int, usedToday: Int?, reset: Date?, remaining: Int)
        case cancelAd(UUID)
    }

    private var acceptsInput: Bool {
        !inputSuspended && store.isEnergyPanelOpen && scenePhase == .active
            && UIApplication.shared.applicationState == .active
    }

    var body: some View {
        Group {
            if let confirmation {
                confirmationContent(confirmation)
            } else {
                panelContent.onAppear { focus = restoresRefillFocus ? .refill : .panel }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: 368)
        .background { ClayPopupSurface(radius: 26, tone: rewarded ? .gold : .cream) }
        .shadow(color: ToyPlanetSurface.ink.opacity(0.28), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { escape() }
        .onKeyPress(.escape) {
            escape() ? .handled : .ignored
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            suspendInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            suspendInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            inputSuspended = false
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                inputSuspended = false
            } else {
                suspendInput()
            }
        }
        .onChange(of: store.energyRefillStatus(.darkMatter)) { _, latest in
            guard let confirmation, !matches(confirmation.value, latest) else { return }
            dismissConfirmation()
            showRefillBlock(latest)
        }
        .task(id: feedback) {
            guard let feedback else { return }
            AccessibilityNotification.Announcement(feedback).post()
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                self.feedback = nil
                rewarded = false
            }
        }
    }

    private var panelContent: some View {
        let energy = store.game.energy
        return VStack(spacing: 8) {
            ClayPopupHeader(close: CloseButton(label: "에너지 패널 닫기", action: close)) {
                Label {
                    Text("\(Text("에너지").font(.jua(.headline))) \(energy.current) / \(Energy.capacity)")
                } icon: {
                    EnergyIcon(size: 28)
                }
                    .font(.headline.bold())
                    .accessibilityLabel("에너지 \(energy.current), 최대 \(Energy.capacity)")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focus, equals: .panel)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            ViewThatFits(in: .vertical) {
                options.fixedSize(horizontal: false, vertical: true)
                ScrollView { options }
            }
        }
    }

    private func confirmationContent(_ current: ClayConfirmation<EnergyRefillStatus>) -> some View {
        let status = current.value
        return VStack(spacing: 9) {
            Text("\(Text("에너지").font(.jua(.title2))) +\(status.amount)")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: .confirmation)
            Text("다이아 \(status.cost)개로 에너지를 \(status.amount)만큼 충전할까요? 오늘 \((status.quote?.usedToday ?? 0) + 1)번째 충전이에요.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ClayConfirmationActions(
                id: current.id,
                isCurrent: { acceptsInput && confirmation?.id == current.id },
                cancel: dismissConfirmation,
                confirm: {
                    dismissConfirmation()
                    submit(status)
                }
            ) {
                Text("취소")
            } confirmLabel: {
                Text("충전")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .onAppear { focus = .confirmation }
    }

    private var options: some View {
        let energy = store.game.energy
        return VStack(spacing: 9) {
            if let next = energy.timeUntilNext(now: store.now) {
                timer("다음 회복", next)
                timer("자연 회복 \(Energy.maximum)까지", energy.timeUntilFull(now: store.now))
            } else {
                Text("\(Energy.maximum) 이상은 자연 회복 없이 보유량 유지")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Image(decorative: "toy-planet-hud-darkmatter").resizable().frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text("보유 다이아 \(store.game.station.darkMatter)")
                Spacer(minLength: 0)
            }
            .fontWeight(.bold)
            ForEach(EnergyRefillSource.allCases, id: \.self) { source in
                option(store.energyRefillStatus(source))
            }
            if let feedback {
                HStack {
                    if rewarded {
                        BiboPortrait().frame(width: 36, height: 36).accessibilityHidden(true)
                    }
                    Text(feedback).bold()
                }
                .foregroundStyle(ToyPlanetSurface.ink)
                .transition(reduced ? .identity : .opacity)
            } else {
                Text("매일 현지 시각 \(String(format: "%02d:00", StationProgress.resetHour)) 횟수 갱신")
                    .foregroundStyle(ToyPlanetSurface.ink.opacity(0.8))
            }
        }
        .font(.subheadline)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
    }

    private func timer(_ title: String, _ interval: TimeInterval) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(stationEnergyTime(interval)).monospacedDigit().bold().fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private func option(_ status: EnergyRefillStatus) -> some View {
        let source = status.source
        let title = switch source {
        case .darkMatter: "즉시 충전 · 다이아 \(status.cost)개"
        case .ad: "선택 광고 시청"
        case .supply: "정기 보급"
        }
        let pending = store.pendingEnergyRefill == source ? store.pendingRefillID : nil
        let waiting = pending != nil
        let enabled = status.isAvailable && request == nil && store.pendingEnergyRefill == nil
        let actionID = pending.map(ActionID.cancelAd)
            ?? .offer(source, cost: status.cost, usedToday: status.quote?.usedToday,
                      reset: status.quote?.nextReset, remaining: status.remaining)
        let remaining = if source == .darkMatter {
            "오늘 \(status.quote?.usedToday ?? 0)회 구매 · 매일 05:00 초기화"
        } else {
            "오늘 \(status.remaining)/\(source.dailyLimit)회 남음"
        }
        let reason = waiting ? "보상 대기 중 · 취소" : status.block.map { message($0, source) }
        let subtitle = [remaining, reason].compactMap { $0 }.joined(separator: " · ")
        let style = ClayActionStyle(tone: .action, height: 60, radius: 15,
                                    insets: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12),
                                    alignment: .leading, labelFont: .subheadline)
        let button = BoundedClayAction(actionID: actionID, style: style, isCurrent: {
            acceptsInput && confirmation == nil && optionIsCurrent(status, pending: pending)
        }) {
            if pending != nil {
                cancel()
            } else if source == .darkMatter {
                confirmation = ClayConfirmation(value: status)
            } else {
                submit(status)
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(.jua(.subheadline))
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        EnergyIcon(size: 16)
                        Text("+\(status.amount)").bold().fixedSize()
                    }
                }
                Text(subtitle).font(.footnote).multilineTextAlignment(.leading)
            }
        }
        .disabled(!enabled && !waiting)
        .accessibilityLabel("\(title), 에너지 +\(status.amount), \(subtitle)")
        return Group {
            if source == .darkMatter {
                button.accessibilityFocused($focus, equals: .refill)
            } else {
                button
            }
        }
    }

    private func optionIsCurrent(_ status: EnergyRefillStatus, pending: UUID?) -> Bool {
        if let pending {
            return store.pendingEnergyRefill == status.source && store.pendingRefillID == pending
        }
        return request == nil && store.pendingEnergyRefill == nil
            && status.isAvailable && store.energyRefillStatus(status.source) == status
    }

    private func matches(_ status: EnergyRefillStatus, _ latest: EnergyRefillStatus) -> Bool {
        latest.isAvailable && latest.quote == status.quote && latest.remaining == status.remaining
    }

    private func showRefillBlock(_ latest: EnergyRefillStatus) {
        rewarded = false
        feedback = message(latest.block ?? .costChanged, latest.source)
    }

    private func dismissConfirmation() {
        restoresRefillFocus = true
        confirmation = nil
    }

    private func suspendInput() {
        inputSuspended = true
        inputRevision += 1
        if confirmation != nil { dismissConfirmation() }
    }

    @discardableResult
    private func escape() -> Bool {
        guard acceptsInput else { return false }
        if confirmation != nil {
            dismissConfirmation()
        } else {
            close()
        }
        return true
    }

    private func submit(_ status: EnergyRefillStatus) {
        guard acceptsInput, request == nil, store.pendingEnergyRefill == nil else { return }
        let source = status.source
        let id = UUID()
        request = id
        let revision = inputRevision
        let restoreRevision = store.restoreRevision
        Task { @MainActor in
            guard request == id, store.restoreRevision == restoreRevision else { return }
            guard acceptsInput, inputRevision == revision, store.pendingEnergyRefill == nil else {
                request = nil
                return
            }
            let latest = store.energyRefillStatus(source)
            guard matches(status, latest) else {
                request = nil
                showRefillBlock(latest)
                return
            }
            rewarded = false
            feedback = nil
            let result = await store.refillEnergy(source, quote: status.quote)
            guard request == id, store.restoreRevision == restoreRevision else { return }
            request = nil
            switch result {
            case .success(let receipt):
                rewarded = true
                feedback = "에너지 +\(receipt.amount) · 현재 \(receipt.energyAfter)"
            case .failure(let block):
                feedback = message(block, source)
            }
        }
    }

    private func cancel() {
        request = nil
        store.cancelEnergyRefill()
    }

    private func close() {
        guard acceptsInput else { return }
        if request != nil || store.pendingEnergyRefill != nil { cancel() }
        store.isEnergyPanelOpen = false
    }

    private func message(_ block: EnergyRefillBlock, _ source: EnergyRefillSource) -> String {
        switch block {
        case .energyTooHigh: "에너지 \(source.allowedEnergy.upperBound) 이하만 가능"
        case .limitReached: "오늘 횟수 소진"
        case .notEnoughDarkMatter: "다이아 부족"
        case .costChanged: "가격이 변경됐어요"
        case .adUnavailable: "광고 보상 미연동"
        case .notEligible: "보급 자격 미확인"
        case .inProgress: "충전 진행 중"
        case .cancelled: "충전 취소"
        case .duplicateReward: "이미 받은 광고 보상"
        case .boardFull: "보드에 빈칸이 필요해요"
        }
    }
}

// MARK: - O9 새 아이템 발견

private struct DiscoveryBanner: View {
    let item: Item

    var body: some View {
        HStack(spacing: 10) {
            ItemArt(name: item.assetName).frame(width: 46, height: 46)
                .background(ToyPlanetPanels.lavender, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("도감에 추가!").font(.jua(12))
                Text(item.name).font(.jua(18))
            }
            Spacer(minLength: 8)
            Text("Lv\(item.level)").font(.system(size: 12, weight: .heavy, design: .rounded))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(ToyPlanetPanels.lavender, in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: 320)
        .foregroundStyle(ToyPlanetSurface.ink)
        .background { ClaySurface(radius: 18) }
        .shadow(color: ToyPlanetSurface.ink.opacity(0.23), radius: 8, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("도감에 추가, \(item.name), 레벨 \(item.level)")
        .allowsHitTesting(false)
    }
}

#Preview {
    MergeOrbitRoot()
}

private struct StationHeader: View {
    @State private var hintVisible = true
    let store: GameStore

    var body: some View {
        let scraps = BoardLayout.allPositions.filter { store.game.board[$0] == .scrap }.count
        HStack(spacing: 10) {
            if hintVisible {
                let hint = scraps == 0 ? "고철을 모두 치웠어요!" : "고철 옆에서 합치면 칸이 열려요"
                Button {
                    hintVisible = false
                } label: {
                    HStack(spacing: 6) {
                        BiboPortrait().frame(width: 36, height: 36).accessibilityHidden(true)
                        Text(hint).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                        ClayCloseGlyph()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle(depth: 0))
                .accessibilityLabel("비보: \(hint)")
                .accessibilityHint("탭하여 닫기")
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            } else {
                Text("오빗 7호").font(.jua(.headline))
            }
            Spacer(minLength: 0)
            Image("cell-scrap").resizable().frame(width: 30, height: 30)
                .accessibilityHidden(true)
            Text("\(scraps)").font(.headline.monospacedDigit())
                .contentTransition(.numericText())
                .accessibilityLabel("남은 고철 \(scraps)개")
        }
        .padding(.horizontal, 8)
        .frame(height: 56)
        .background { ClaySurface(radius: 18) }
        .foregroundStyle(ToyPlanetSurface.ink)
    }
}


struct StorageExpansion: View {
    let store: GameStore
    @State private var pendingDarkMatterCapacity: Int?
    @State private var confirmsDarkMatterExpansion = false

    var body: some View {
        if let price = store.game.storageExpansionPrice {
            let capacity = store.game.storageCapacity
            let credits = price.currency == .credits
            let balance = credits ? store.game.station.credits : store.game.station.darkMatter
            Button {
                if credits {
                    store.expandStorage(quotedCapacity: capacity)
                } else if !confirmsDarkMatterExpansion {
                    pendingDarkMatterCapacity = capacity
                    confirmsDarkMatterExpansion = true
                }
            } label: {
                HStack {
                    CurrencyIcon(currency: credits ? .credits : .darkMatter, size: 24)
                    Text("\(Text("한 칸 확장").font(.jua(.caption))) · \(credits ? "금화" : "다이아") \(price.amount)")
                    Text("보유 \(balance)").foregroundStyle(.secondary)
                }
                .font(.caption.bold()).frame(height: 44)
            }
            .buttonStyle(ClayActionStyle(tone: .currencyPrice))
            .disabled(!store.game.canExpandStorage)
            .alert(
                "창고 확장", isPresented: $confirmsDarkMatterExpansion, presenting: pendingDarkMatterCapacity
            ) { quotedCapacity in
                Button("확장") { store.expandStorage(quotedCapacity: quotedCapacity) }
                Button("취소", role: .cancel) {}
            } message: { quotedCapacity in
                Text("다이아 \(price.amount)개로 창고를 \(quotedCapacity + 1)칸으로 확장할까요?")
            }
        } else {
            Text("최대 용량").font(.caption.bold())
        }
    }
}
