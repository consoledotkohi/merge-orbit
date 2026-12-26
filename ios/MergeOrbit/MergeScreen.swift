import SwiftUI
import UIKit
import MergeOrbitCore

private let saleInvalidatedMessage = "정보가 바뀌어 판매를 취소했어요"

private enum EnergyReturnFocus: Hashable { case hud, summary }

private struct EnergyFocusReturn: Equatable {
    let session: UUID
    let revision: Int
    let origin: EnergyReturnFocus?

    func target(summaryVisible: Bool, hudVisible: Bool) -> EnergyReturnFocus? {
        if origin == .hud, hudVisible { return .hud }
        if summaryVisible { return .summary }
        if hudVisible { return .hud }
        return nil
    }
}

private struct StarlightPresentation {
    let id = UUID()
    let revision: Int
    let position: BoardPosition
    let pieceID: Int?
    var returnsFocus: Bool
}

private struct FirstGuideFocusReturn: Equatable {
    let id = UUID()
    let revision: Int
}

enum ShopEntryFocus: Hashable { case shop, diamonds }

enum CooldownFocus: Hashable { case info, sale, undoSale, saleConfirmation, energyHUD }

/** S1 머지 화면: 위 줄 → 주문 줄 → 보드 → 아래 줄 */
struct MergeScreen: View {
    private struct SaleConfirmation {
        let id = UUID()
        let value: ItemSaleQuote
        let restoreRevision: Int
    }

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var cooldownFocus: CooldownFocus?
    @State private var catalogOriginRevision: Int?
    @AccessibilityFocusState private var creditsFocus: CreditsFocus?
    @State private var energySession = UUID()
    @State private var energyNotice: String?
    @State private var energyOrigin: EnergyReturnFocus?
    @State private var energyFocusReturn: EnergyFocusReturn?
    @State private var showsCredits = false
    @State private var didPresentSaveWarning = false
    private var saveWarning: String {
        store.isSaveBlocked ? "저장 기록을 읽지 못해 임시 판을 열었어요. 원본은 그대로예요."
            : "저장 기록이 없어 새 판을 열었어요."
    }
    private let writeWarning = "진행을 저장하지 못했어요. 다시 시도하고 있어요."
    @State private var saleConfirmation: SaleConfirmation?
    @State private var lastSaleTap: (point: CGPoint, expires: ContinuousClock.Instant)?
    @GestureState private var isSaleConfirmPressed = false
    private let store: GameStore
    @State private var boardFrame = CGRect.zero
    @State private var discoverySurfaceAppeared = false
    @State private var guideInfoFrame = CGRect.zero
    @State private var guideSkippedRevision: Int?
    @State private var firstGuideFocusReturn: FirstGuideFocusReturn?
    @State private var boardInputGeneration = UUID()
    @State private var receipt: Receipt?
    @State private var recalledRevision: Int?
    @State private var firstDeliveryMemory: FirstDeliveryMemory?
    @State private var memoryFooterVisible = false
    @State private var creditsCenter: CGPoint?
    @State private var experienceCenter: CGPoint?
    @State private var matterCenter: CGPoint?
    @State private var batchBonus: OrderBatchCompletion?
    @AccessibilityFocusState private var boardCellFocus: BoardPosition?
    @State private var starlightPresentation: StarlightPresentation?
    @State private var starlightRestoreFocusRevision: Int?
    @State private var storageOriginRevision: Int?
    @AccessibilityFocusState(for: .voiceOver) private var storageEntryFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var profileFocused: Bool
    @State private var page: StationPage?
    @State private var presentedRestoreRevision: Int
    @State private var isRestoredVillageCover = false
    @State private var shopOrigin: (entry: ShopEntryFocus, revision: Int)?
    @AccessibilityFocusState(for: .voiceOver) private var shopEntryFocus: ShopEntryFocus?
    @State private var showsRestoredVillage: Bool
    @State private var dockingOrder: DockingOrderReveal?
    @State private var revealedDockingOrder: DockingOrderReveal?
    @State private var storageFrame: CGRect = .zero
    @State private var dragLocation: CGPoint?
    @State private var itemRecipeOpen = false
    @State private var machineMenuOpen = false
    private var isRecipeOpen: Bool { itemRecipeOpen || machineMenuOpen }
    @State private var orderModalOpen = false
    @State private var affinityFocusReturn: Int?
    @State private var villageAffinityEntryRevision: Int?
    @AccessibilityFocusState private var orderHeadingFocused: Bool

    init(store: GameStore) {
        self.store = store
        _presentedRestoreRevision = State(initialValue: store.restoreRevision)
        let restoresVillage = store.playLocation == .village
        _page = State(initialValue: restoresVillage ? .village : nil)
        _showsRestoredVillage = State(initialValue: restoresVillage)
    }

    private var boardLayer: some View {
        GeometryReader { proxy in
            let layout = StationLayout(size: proxy.size, displayScale: displayScale,
                                       safeBottom: proxy.safeAreaInsets.bottom,
                                       hasPendingReward: !store.game.pendingItemRewards.isEmpty)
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
        .coordinateSpace(name: "mergeViewport")
        .statusBarHidden()
        .onAppear {
            discoverySurfaceAppeared = true
            reconcileDiscoveryExposure()
        }
        .onChange(of: store.game.energy.current) { before, after in
            guard !store.isEnergyPanelOpen else { return }
            energyNotice = EnergyPanelNotice.transition(from: before, to: after)
        }
        .onChange(of: visibleDiscovery) { _, _ in
            reconcileDiscoveryExposure()
        }
        .onChange(of: canReadFirstDeliveryMemory) { updateFirstDeliveryMemory() }
        .onChange(of: store.game.station.deliveries) { _, count in
            if count != 1 { firstDeliveryMemory = nil }
        }
        .task(id: firstDeliveryMemory?.deadline) {
            guard let deadline = firstDeliveryMemory?.deadline else { return }
            do {
                try await ContinuousClock().sleep(until: deadline)
                try Task.checkCancellation()
                guard canReadFirstDeliveryMemory, firstDeliveryMemory?.deadline == deadline,
                      firstDeliveryMemory?.revision == store.restoreRevision else { return }
                firstDeliveryMemory = nil
            } catch {}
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
        .opacity(hidesBoardForVillageRestore ? 0 : 1)
        .allowsHitTesting(!blocksBoardForRestorePresentation)
        .accessibilityHidden(blocksBoardForRestorePresentation)
        .overlay {
            if awaitsRestoredLocation {
                ZStack {
                    ModalBackdrop()
                    Text("저장 기록을 복원하는 중…")
                        .font(.headline.bold()).foregroundStyle(Color(red: 0.39, green: 0.22, blue: 0.15))
                        .padding(.horizontal, 18).padding(.vertical, 13)
                        .background(Color(red: 1, green: 0.94, blue: 0.81), in: RoundedRectangle(cornerRadius: 16))
                        .offset(y: -14)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isModal)
            }
        }
        .onChange(of: canInspectCredits) { _, available in
            if !available { showsCredits = false }
        }
        // 모달·비활성·이탈 중에는 더블 터치 첫 탭 기록을 이어 가지 않는다.
        .onChange(of: boardInputPaused) { _, paused in
            if paused {
                revealedDockingOrder = nil
                firstGuideFocusReturn = nil
                invalidateBoardInput()
            }
        }
        .onChange(of: starlightFocusObscured) { _, obscured in
            if obscured { invalidateStarlightFocus() }
        }
        .onChange(of: store.restoreRevision) {
            if page == .profile || showsRestoredVillage {
                showsRestoredVillage = false
                page = nil
                presentRestoredLocation()
            } else if page == .village {
                // Wait for the village cover to leave before presenting the intro.
                page = nil
            }
            prepareStarlightRestoreFocus()
            boardCellFocus = nil
            storageOriginRevision = nil
            storageEntryFocused = false
            shopOrigin = nil
            shopEntryFocus = nil
            firstGuideFocusReturn = nil
            recalledRevision = nil
            firstDeliveryMemory = nil
            receipt = nil
            batchBonus = nil
            saleConfirmation = nil
            lastSaleTap = nil
            showsCredits = false
            dockingOrder = nil
            revealedDockingOrder = nil
            dragLocation = nil
            itemRecipeOpen = false
            machineMenuOpen = false
            orderModalOpen = false
            orderHeadingFocused = false
            energyFocusReturn = nil
            energyOrigin = nil
            energyNotice = nil
            invalidateBoardInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            invalidateStarlightFocus()
            shopOrigin = nil
            firstGuideFocusReturn = nil
            invalidateBoardInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            invalidateStarlightFocus()
            shopOrigin = nil
            firstGuideFocusReturn = nil
            invalidateBoardInput()
        }
        .onDisappear {
            discoverySurfaceAppeared = false
            reconcileDiscoveryExposure()
            invalidateStarlightFocus()
            storageOriginRevision = nil
            firstGuideFocusReturn = nil
            invalidateBoardInput()
        }
        .onChange(of: showsCredits) { _, visible in
            if !visible { creditsFocus = canInspectCredits ? .chip : nil }
        }
        .background { MoonlightSky() }
    }

    @ViewBuilder private var energyLayer: some View {
        if store.isEnergyPanelOpen {
            let session = energySession
            let revision = store.restoreRevision
            ZStack {
                ModalBackdrop()
                GeometryReader { proxy in
                    EnergyPanel(store: store, isCurrent: {
                        isEnergyPanelCurrent(session: session, revision: revision)
                    }, onClose: {
                        closeEnergy(session: session, revision: revision)
                    }, compact: proxy.size.width < 390, openingNotice: energyNotice)
                    .id(session)
                    .id(revision)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    var body: some View {
        boardLayer
        .overlay { energyLayer }
        .overlay {
            if let confirmation = visibleSaleConfirmation {
                GeometryReader { proxy in
                    let metrics = SalePanelMetrics(size: proxy.size)
                    saleConfirmationCard(confirmation, metrics: metrics)
                        .id(confirmation.id)
                }
            }
        }
        .preferredColorScheme(.dark)
        .allowsHitTesting(page != .profile)
        .accessibilityHidden(page == .profile)
        .overlay {
            if page == .profile {
                let revision = store.restoreRevision
                ProfilePopup(store: store) {
                    guard page == .profile, store.restoreRevision == revision else { return }
                    page = nil
                    Task { @MainActor in
                        await Task.yield()
                        if revision == store.restoreRevision && !boardInputPaused { profileFocused = true }
                    }
                }
            }
        }
        .opacity(showsRestoredVillage ? 0 : 1)
        .allowsHitTesting(!showsRestoredVillage)
        .accessibilityHidden(showsRestoredVillage)
        .overlay {
            if showsRestoredVillage {
                // Restore directly in the root hierarchy before exposing any board controls.
                VillageScreen(store: store, onFirstDockingRepair: reserveDockingOrder) {
                    store.setPlayLocation(.board)
                    page = nil
                    showsRestoredVillage = false
                    revealDockingOrder()
                }
                .environment(\.colorScheme, .light)
            }
        }
    }

    private func orderNavigation(_ layout: StationLayout) -> some View {
        let available = store.game.buildableBuildingCount(displayedCredits: displayedCredits)
        let side = layout.navigationSide
        return HStack(spacing: layout.controlGap) {
            OrderNavigationButton(asset: "toy-planet-hud-shop-bag", label: "상점", side: side) {
                openShop(from: .shop)
            }
            .accessibilityFocused($shopEntryFocus, equals: .shop)
            .frame(width: side, height: layout.orderPanelHeight)
            OrderNavigationButton(asset: "toy-planet-village", label: "마을", side: side,
                                  badge: available > 0 ? available : nil) {
                openVillage()
            }
            .frame(width: side, height: layout.orderPanelHeight)
        }
        .environment(\.mergeConsoleOrderPanelHeight, layout.orderPanelHeight)
        .padding(.top, layout.orderHeight - layout.orderPanelHeight)
    }

    private var firstSteps: FooterGuide? {
        let game = store.game
        guard game.guidesGate || game.guidesGreenhouse else { return nil }
        if game.guidesGreenhouse {
            guard let cost = game.buildings.first(where: { $0.id == 12 })?.cost else { return nil }
            let missing = cost - game.station.credits
            return .plain(missing > 0 ? "다음은 온실이에요! 손님에게 납품해 금화 \(missing)개를 더 모아요."
                : "마을에서 온실을 업그레이드해 보세요.")
        }
        if let gate = game.buildings.first, game.canBuild(gate) {
            return .plain("왼쪽 마을 버튼을 눌러 금화 18개로 도킹 게이트를 완성해요.")
        }
        let orders = game.displayOrders
        if let ready = orders.first(where: { $0.isReady(on: game.board) }) {
            return .delivery(guest: ready.guestName)
        }
        if game.board.emptyCount == 0 { return .plain("같은 그림을 겹쳐 합치면 빈칸이 생겨요.") }
        let ore = game.board.count(of: Item(chain: .miner, level: 2))
        let rocks = game.board.count(of: Item(chain: .miner, level: 1))
        if ore >= 2 && orders.contains(where: { $0.id == 2 }) {
            return .plain("철광석 두 개를 겹쳐 금속판을 만들어요.")
        }
        if orders.contains(where: FirstLight.isOreRequest) {
            if let step = FirstBoardStep.next(in: game) { return .plain(instruction(for: step)) }
            if game.energy.current < game.multiplier.energyCost {
                return .plain("에너지가 부족해요. 회복 후 채굴해요.")
            }
            return .plain("채굴기를 눌러 돌조각을 꺼내요.")
        }
        if rocks >= 2 { return .plain("돌조각을 다른 돌조각 위로 끌어요.") }
        if let next = orders.first(where: { $0.id == 2 && $0.requiredCells.count == 1 }),
           case .item(let product)? = next.requiredCells.first, product.level > 1 {
            let ingredient = Item(chain: product.chain, level: product.level - 1)
            return .mergeRecipe(ingredient: ingredient.name, product: product.name)
        }
        return .plain("수경 농장에서 씨앗을 꺼내 합쳐요. 주문 그림을 눌러 제작법을 확인해요.")
    }

    private func instruction(for step: FirstBoardStep) -> String {
        switch step {
        case .produce: "비보 · 철광석 주문이 왔어요. 채굴기를 눌러요."
        case .unlock: "돌조각을 잠긴 돌조각 위로 끌어요."
        }
    }

    private func invalidateBoardInput() {
        boardInputGeneration = UUID()
        store.resetDoubleTouch()
    }

    private func focusedStep(_ layout: StationLayout) -> FirstBoardStep? {
        let grid = BoardGrid(side: layout.cellSide, displayScale: displayScale)
        let tolerance = 0.5 / max(1, displayScale)
        guard !boardInputPaused, guideSkippedRevision != store.restoreRevision,
              !layout.needsScroll, grid.artSide >= StationLayout.minimumTouch,
              guideInfoFrame.width >= 128, guideInfoFrame.height >= StationLayout.minimumTouch,
              abs(boardFrame.width - grid.size.width) < tolerance,
              abs(boardFrame.height - grid.size.height) < tolerance,
              store.game.displayOrders.contains(where: FirstLight.isOreRequest),
              !store.game.buildings.contains(where: { $0.id == 11 && store.game.canBuild($0) }),
              !store.isSorting else { return nil }
        return FirstBoardStep.next(in: store.game)
    }

    private func guideHeader(_ step: FirstBoardStep) -> some View {
        let positions = BoardLayout.allPositions
        let opened = positions.filter {
            let cell = store.game.board[$0]
            return cell != .sealed && cell.lockRequirement == nil && cell != .scrap
        }.count
        return HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(step.target == nil ? "채굴기를 눌러 주세요" : "돌조각을 합쳐 보세요")
                    .font(.headline.weight(.heavy))
                Text(step.target == nil ? "돌조각을 만들어 첫 칸을 열어요" : "위쪽 돌조각으로 옮겨 보세요")
                    .font(.subheadline.weight(.semibold))
            }
            Spacer(minLength: 4)
            Text("\(opened) / \(positions.count)").font(.headline.weight(.black))
                .accessibilityLabel("전체 \(positions.count)칸 중 \(opened)칸 열림")
        }
        .lineLimit(1).minimumScaleFactor(0.72)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Moonlight.ink)
        .background(Moonlight.panel, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private func guideActions(_ step: FirstBoardStep, layout: StationLayout, skip: @escaping () -> Void,
                              complete: @escaping () -> Void) -> some View {
        let revision = store.restoreRevision
        let generation = boardInputGeneration
        let valid = { revision == store.restoreRevision && generation == boardInputGeneration && focusedStep(layout) == step }
        return HStack(spacing: 8) {
            BoundedButton(actionID: step, style: ClayPressStyle(), isCurrent: valid,
                          shieldsRepeat: true, action: skip) {
                Text("건너뛰기").frame(maxWidth: .infinity, minHeight: 44)
                    .background { MoonlightKey() }
            }
            .accessibilityLabel("첫 안내 건너뛰기")
            BoundedButton(actionID: step, style: ClayPressStyle(), isCurrent: valid,
                          requiresSingleContact: true, shieldsRepeat: true) {
                guard valid() else { return }
                switch step {
                case .produce(let position):
                    store.tap(position, revision: revision, doubleTouch: false)
                case .unlock(let source, let target):
                    if store.drag(from: source, to: target) { complete() }
                }
            } label: {
                Text("확인").frame(maxWidth: .infinity, minHeight: 44)
                    .background(Moonlight.gold, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityHint(step.target == nil ? "에너지 1개로 돌조각 만들기" : "돌조각을 합쳐 잠금 해제")
        }
        .font(.headline.bold())
        .foregroundStyle(Moonlight.ink)
        .accessibilityAction(.escape, skip)
    }

    private func station(_ layout: StationLayout) -> some View {
        let revision = store.restoreRevision
        let affinityPresentation = stationAffinityPresentation
        let affinityFocusRevision = canReturnAffinityFocus ? affinityFocusReturn : nil
        let generation = boardInputGeneration
        let step = focusedStep(layout)
        let inputFrame = boardFrame
        let infoFrame = guideInfoFrame
        let sourcePiece = step.flatMap { store.pieceID(at: $0.source) }
        let sourceCell = step.map { store.game.board[$0.source] }
        let restoreAfterGuide = {
            guard revision == store.restoreRevision, !boardInputPaused,
                  UIAccessibility.isVoiceOverRunning else { return }
            firstGuideFocusReturn = FirstGuideFocusReturn(revision: revision)
        }
        let skipGuide = {
            guard step != nil, step == focusedStep(layout),
                  revision == store.restoreRevision, generation == boardInputGeneration else { return }
            guideSkippedRevision = revision
            restoreAfterGuide()
            invalidateBoardInput()
        }
        let hideStation = page != nil || showsRestoredVillage || awaitsRestoredLocation
            || store.cutscene != nil || store.isStorageOpen || store.isEnergyPanelOpen
            || store.starlightLensPosition != nil || showsCredits || visibleSaleConfirmation != nil
            || isRecipeOpen || orderModalOpen || store.levelUp != nil || stationAffinityPresentation != nil
        let controls = VStack(spacing: 0) {
            StationHUD(store: store, width: layout.boardWidth, spacing: layout.controlGap, showsMultiplier: true,
                       usesMergeConsole: true,
                       profileOnly: step != nil, profileFocus: $profileFocused,
                       onProfile: {
                           guard revision == store.restoreRevision, !boardInputPaused else { return }
                           profileFocused = false
                           openStationPage(.profile)
                       },
                       onEnergy: { openEnergy(from: .hud) },
                       onMatter: { openShop(from: .diamonds) },
                       isNavigationCurrent: {
                           page == nil && saleConfirmation == nil
                       },
                       creditsOverride: displayedCredits,
                       onCreditsCenterChange: { creditsCenter = $0 },
                       onExperienceCenterChange: { experienceCenter = $0 },
                       onMatterCenterChange: { matterCenter = $0 },
                       matterOverride: displayedMatter,
                       profileProgressOverride: reduced ? nil : receipt?.previousProgress,
                       onCredits: {
                           invalidateStarlightFocus()
                           showsCredits = true
                       },
                       isCreditsCurrent: { canInspectCredits && !showsCredits },
                       creditsFocus: $creditsFocus, energyReturnFocus: $cooldownFocus,
                       shopEntryFocus: $shopEntryFocus)
                .id(revision)
                .frame(width: layout.boardWidth, height: StationLayout.minimumTouch)
                .stationDecoration(hideStation)

            HStack(alignment: .top, spacing: layout.controlGap) {
                orderNavigation(layout)
                    .stationDecoration(hideStation)
                ZStack {
                    OrderStrip(store: store, panelHeight: layout.orderPanelHeight, shortcutSide: layout.navigationSide,
                               ticketWidth: layout.orderTicketWidth, orderToReveal: dockingOrderBinding,
                               promotionSuspended: step != nil || dragLocation != nil || showsCredits || !canInspectCredits,
                               deliveryVisible: deliveryVisible, covered: hideStation,
                               isStationInputCurrent: { focusedStep(layout) == nil },
                               onModalVisibility: { visible in
                                   guard revision == store.restoreRevision else { return }
                                   orderModalOpen = visible
                                   if visible {
                                       invalidateStarlightFocus()
                                       orderHeadingFocused = false
                                   }
                               },
                               focusOrderHeading: {
                                   guard revision == store.restoreRevision else { return }
                                   orderHeadingFocused = true
                               }) {
                        guard revision == store.restoreRevision else { return }
                        presentDelivery($0, layout: layout)
                    }
                    .id(revision)
                    .padding(.top, layout.orderTopInset)
                    if store.game.displayOrders.isEmpty && store.game.pendingItemRewards.isEmpty {
                        StationHeader(store: store)
                            .frame(height: layout.orderHeight)
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel("주문")
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($orderHeadingFocused)
                    }
                }
            }
            .frame(width: layout.boardWidth, height: layout.orderHeight, alignment: .top)
            .allowsHitTesting(step == nil)
            .accessibilityHidden(step != nil)
            .opacity(step == nil ? 1 : 0)
            .overlay { if let step { guideHeader(step).padding(.top, OrderCounterLayout.headroom) } }
            .padding(.top, layout.rowGap)
            BoardView(
                store: store,
                cellSide: layout.cellSide,
                boardFrame: $boardFrame,
                onDropOutside: { position, point in
                    guard !boardInputPaused, revision == store.restoreRevision,
                          generation == boardInputGeneration, focusedStep(layout) == nil else { return }
                    if isOverStorage(point) { store.store(from: position) }
                },
                onDragMove: { dragLocation = $0 },
                ignoresTap: { point, bounds in
                    guard let lastSaleTap, ContinuousClock.now < lastSaleTap.expires else { return false }
                    // At a tile edge SwiftUI can send the exact same contact to its neighbour.
                    let distance = hypot(point.x - lastSaleTap.point.x, point.y - lastSaleTap.point.y)
                    return distance <= 1 || (distance <= 10 && bounds.contains(lastSaleTap.point))
                },
                firstStep: step,
                inputAllowed: !boardInputPaused,
                inputGeneration: generation,
                isInputCurrent: {
                    guard !boardInputPaused, revision == store.restoreRevision,
                          generation == boardInputGeneration, step == focusedStep(layout) else { return false }
                    guard let step else { return true }
                    return inputFrame == boardFrame && infoFrame == guideInfoFrame
                        && sourcePiece == store.pieceID(at: step.source)
                        && sourceCell == store.game.board[step.source]
                },
                onFirstGuideCompleted: restoreAfterGuide,
                cellFocus: $boardCellFocus
            )
            .id(revision)
            .frame(width: layout.boardWidth, height: layout.boardHeight)
            .anchorPreference(key: DiscoveryBoardBounds.self, value: .bounds) { $0 }
            .padding(.top, layout.boardGap)
            .task(id: batchBonus?.number) {
                guard batchBonus != nil else { return }
                try? await Task.sleep(for: .milliseconds(1_200))
                guard !Task.isCancelled, revision == store.restoreRevision else { return }
                batchBonus = nil
            }
            BottomBar(openCatalog: {
                          guard revision == store.restoreRevision, page == nil else { return }
                          catalogOriginRevision = revision
                          cooldownFocus = nil
                          openStationPage(.catalog)
                      }, store: store, layout: layout,
                      covered: hideStation,
                      isStorageHighlighted: dragLocation.map(isOverStorage) ?? false,
                      storageEntryFocused: $storageEntryFocused,
                      onStorageOpen: {
                          invalidateStarlightFocus()
                          storageOriginRevision = store.restoreRevision
                          storageEntryFocused = false
                      },
                      canSort: {
                          revision == store.restoreRevision && dragLocation == nil && focusedStep(layout) == nil
                      },
                      sortBoard: {
                          guard revision == store.restoreRevision,
                                dragLocation == nil, focusedStep(layout) == nil else { return }
                          store.sortBoard()
                      },
                      machineVisibility: { visible in
                          guard revision == store.restoreRevision else { return }
                          machineMenuOpen = visible
                          if visible {
                              boardCellFocus = nil
                          } else if !boardInputPaused, UIAccessibility.isVoiceOverRunning,
                                    let position = store.selected,
                                    case .processingMachine = store.game.board[position] {
                              boardCellFocus = position
                          }
                      },
                      canUseProcessingControls: {
                          revision == store.restoreRevision && !processingObscured
                              && dragLocation == nil && focusedStep(layout) == nil
                      },
                      focusGuide: step != nil,
                      showsFirstDeliveryMemory: showsFirstDeliveryMemory,
                      discovery: footerDiscovery,
                      guideMessage: boardInputPaused || (step == nil && store.selected != nil) ? nil
                          : step.map { .plain(instruction(for: $0)) } ?? firstSteps,
                      guideInfoFrame: $guideInfoFrame,
                      cooldownFocus: $cooldownFocus,
                      undoSale: { sale in
                          guard revision == store.restoreRevision, acceptsSaleInput,
                                saleConfirmation == nil, !boardInputPaused, store.undoSale(sale) else { return }
                          cooldownFocus = .sale
                          AccessibilityNotification.Announcement("\(sale.cell.saleName) 복원, 금화 \(sale.price)개 회수").post()
                      },
                      openSaleConfirmation: openSaleConfirmation,
                      openEnergy: { openEnergy(from: .summary) },
                      onRecipeVisibility: { visible in
                          guard revision == store.restoreRevision else { return }
                          if visible { invalidateStarlightFocus() }
                          itemRecipeOpen = visible
                      })
                .id(revision)
                .frame(width: layout.boardWidth, height: layout.footerHeight)
                .opacity(step == nil ? 1 : 0)
                .allowsHitTesting(step == nil)
                .accessibilityHidden(step != nil)
                .overlay {
                    if let step { guideActions(step, layout: layout, skip: skipGuide, complete: restoreAfterGuide) }
                }
                .onGeometryChange(for: Bool.self) { proxy in
                    guard let viewport = proxy.bounds(of: .named("mergeViewport")) else { return false }
                    return viewport.insetBy(dx: -0.5, dy: -0.5)
                        .contains(CGRect(origin: .zero, size: proxy.size))
                } action: { memoryFooterVisible = $0 }
                .background {
                    LinearGradient(colors: [Color(red: 0.39, green: 0.30, blue: 0.61), Moonlight.ink],
                                   startPoint: .top, endPoint: .bottom)
                        .padding(.horizontal, -60).padding(.top, -min(14, layout.footerGap / 2)).padding(.bottom, -100)
                        .allowsHitTesting(false)
                }
                .padding(.top, layout.footerGap)
        }
        let guidedControls = controls
        .onChange(of: step) { _, next in
            if next != nil { firstGuideFocusReturn = nil }
            invalidateBoardInput()
        }
        .onChange(of: boardFrame) { invalidateBoardInput() }
        .onChange(of: guideInfoFrame) { invalidateBoardInput() }
        .overlay {
            if let receipt, !reduced, deliveryVisible {
                RewardFlight(receipt: receipt, creditsCenter: creditsCenter,
                             experienceCenter: experienceCenter, matterCenter: matterCenter)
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
        let stationContent = guidedControls.coordinateSpace(name: "station")
        .allowsHitTesting(!hideStation)
        .accessibilityElement(children: .contain)
        .accessibilityHidden(hideStation)
        .overlayPreferenceValue(DiscoveryBoardBounds.self) { boardAnchor in
            ZStack {
                if let message = displayedToast {
                    let saveNotice = message == saveWarning || message == writeWarning
                    Text(message)
                        .font(saveNotice ? .headline.bold() : .system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: saveNotice ? 376 : nil, minHeight: saveNotice ? 52 : nil)
                        .background((saveNotice ? Color(red: 0.19, green: 0.13, blue: 0.29) : Moonlight.ink).opacity(0.96),
                                    in: RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 12)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, layout.footerHeight + layout.footerGap + (saveNotice ? (layout.width < 350 ? 45 : 26) : 16))
                        .id(message)
                        .transition(reduced ? .opacity : .offset(y: 12).combined(with: .opacity))
                        .allowsHitTesting(false)
                } else if footerDiscovery == nil, let notice = visibleDiscovery {
                    GeometryReader { proxy in
                        let board = boardAnchor.map { proxy[$0] }
                        let result = board.flatMap { bounds -> CGRect? in
                            guard let position = store.discoveryOutputPosition(for: notice) else { return nil }
                            let origin = CGPoint(x: bounds.minX + BoardGrid.rim, y: bounds.minY + BoardGrid.rim)
                            let grid = BoardGrid(origin: origin, side: layout.cellSide, displayScale: displayScale)
                            return grid.touchBounds(at: position)
                        }
                        DiscoveryBannerLayout(result: result,
                                              topLimit: (board?.minY ?? 0) - layout.boardGap,
                                              bottomLimit: (board?.maxY ?? proxy.size.height) + layout.footerGap) {
                            DiscoveryBanner(notice: notice)
                                .padding(.horizontal, Theme.Inset.small)
                        }
                    }
                    .allowsHitTesting(false)
                    .transition(reduced ? .opacity : .offset(y: 12).combined(with: .opacity))
                }
            }
            .animation(reduced ? nil : .smooth(duration: 0.24), value: displayedToast)
            .animation(reduced ? nil : .smooth(duration: 0.24), value: store.discoveryNotice)
        }
        .onChange(of: energyFocusObscured) { _, obscured in
            if obscured { energyFocusReturn = nil }
        }
        .task(id: starlightRestoreFocusRevision) { [starlightRestoreFocusRevision] in
            guard let starlightRestoreFocusRevision else { return }
            await restoreStarlightFallback(revision: starlightRestoreFocusRevision, layout: layout)
        }
        .task(id: firstGuideFocusReturn) { [firstGuideFocusReturn] in
            guard let firstGuideFocusReturn else { return }
            await restoreFirstGuideFocus(firstGuideFocusReturn, layout: layout)
        }
        .task(id: energyFocusReturn) { [energyFocusReturn] in
            guard let energyFocusReturn else { return }
            await restoreEnergyFocus(energyFocusReturn, layout: layout)
        }
        .onChange(of: store.isRetryingLocalSave, initial: true) { _, retrying in
            if retrying { AccessibilityNotification.Announcement(writeWarning).post() }
        }
        .onChange(of: store.toast) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .task(id: canPresentSaveWarning) {
            guard !Task.isCancelled, canPresentSaveWarning else { return }
            AccessibilityNotification.Announcement(saveWarning).post()
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, canPresentSaveWarning else { return }
            didPresentSaveWarning = true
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
            case "energy": openEnergy(from: nil)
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
        let stationWithSheets = stationContent.fullScreenCover(item: sheetPage, onDismiss: presentRestoredLocation) { _ in
            GuestDirectory(store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: coverPage, onDismiss: {
            let catalogOrigin = catalogOriginRevision
            catalogOriginRevision = nil
            if awaitsRestoredLocation { presentRestoredLocation(); return }
            guard revision == store.restoreRevision else { return }
            revealDockingOrder()
            restoreShopFocus(layout: layout)
            if catalogOrigin == revision, page == nil, !boardInputPaused,
               UIApplication.shared.applicationState == .active,
               UIAccessibility.isVoiceOverRunning, focusedStep(layout) == nil {
                cooldownFocus = .info
            }
        }) { page in
            StationCover(store: store, page: page) { orderID in
                guard revision == store.restoreRevision else { return }
                reserveDockingOrder(orderID)
            }
                .environment(\.villageAffinityEntryRevision, villageAffinityEntryRevision)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(isPresented: Binding(get: { store.isStorageOpen }, set: { store.isStorageOpen = $0 }),
                         onDismiss: { restoreStorageFocus(layout: layout) }) {
            StoragePopup(store: store) { store.isStorageOpen = false }
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
        .onChange(of: store.starlightLensPosition, initial: true) { _, position in
            if let position { beginStarlightPresentation(at: position) }
        }
        .background {
            if let presentation = starlightPresentation {
                starlightCover(presentation, layout: layout)
                    .id(presentation.id)
            }
        }
        // 마을이 열려 있으면 마을 화면이 컷신을 띄운다
        .fullScreenCover(item: Binding(
            get: { page == nil && !awaitsRestoredLocation ? store.cutscene : nil },
            set: { if revision == store.restoreRevision { store.cutscene = $0 } }
        )) { scene in
            CutscenePlayer(scene: scene) {
                guard revision == store.restoreRevision else { return }
                store.finishCutscene(scene)
            }
                .id(revision)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        return stationWithSheets
        .accessibilityHidden(store.levelUp != nil)
        .overlay {
            if let notice = store.levelUp {
                LevelUpOverlay(notice: notice) {
                    store.levelUp = nil
                    if store.affinityNotice == nil { creditsFocus = .chip }
                }
                .transition(.opacity)
            }
        }
        .disabled(affinityPresentation != nil)
        .allowsHitTesting(affinityPresentation == nil)
        .accessibilityHidden(affinityPresentation != nil)
        .overlay {
            if let presentation = affinityPresentation, let notice = store.affinityNotice {
                let isCurrent = {
                    scenePhase == .active && UIApplication.shared.applicationState == .active
                        && stationAffinityPresentation == presentation
                }
                AffinityOverlay(notice: notice, goToVillage: {
                    guard notice.movedIn, isCurrent(), store.dismissAffinityNotice(presentation) else { return }
                    openVillage(affinityRevision: presentation.revision)
                }, isCurrent: isCurrent) {
                    guard isCurrent(), store.dismissAffinityNotice(presentation) else { return }
                    if store.affinityNotice == nil { affinityFocusReturn = presentation.revision }
                }
                .id(presentation)
                .transition(.opacity)
            }
        }
        .onChange(of: affinityPresentation) { previous, current in
            if current != nil {
                affinityFocusReturn = nil
                cooldownFocus = nil
            } else if let previous, previous.revision != store.restoreRevision {
                affinityFocusReturn = store.restoreRevision
            }
        }
        .task(id: affinityFocusRevision) {
            guard let affinityFocusRevision else { return }
            await Task.yield()
            guard !Task.isCancelled, affinityFocusReturn == affinityFocusRevision,
                  affinityFocusRevision == store.restoreRevision, canReturnAffinityFocus else { return }
            affinityFocusReturn = nil
            if UIAccessibility.isVoiceOverRunning { cooldownFocus = .info }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.affinityNotice)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.levelUp)
        .allowsHitTesting(visibleSaleConfirmation == nil)
        .accessibilityHidden(visibleSaleConfirmation != nil)
        .onChange(of: saleConfirmation != nil && visibleSaleConfirmation == nil) { _, invalid in
            if invalid, let confirmation = saleConfirmation {
                if confirmation.restoreRevision == store.restoreRevision,
                   store.selectedSaleQuote != confirmation.value {
                    invalidateSaleQuote()
                }
                dismissSaleConfirmation()
            }
        }
        .onDisappear { saleConfirmation = nil }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            dismissSaleConfirmation()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            dismissSaleConfirmation()
        }
        .transaction { if reduced { $0.animation = nil; $0.disablesAnimations = true } }
    }

    private var stationAffinityPresentation: GameStore.AffinityPresentation? {
        guard page == nil, !showsCredits, !store.isStorageOpen, starlightPresentation == nil,
              store.starlightLensPosition == nil, store.cutscene == nil, !isRecipeOpen, !orderModalOpen else { return nil }
        return store.affinityPresentation(at: .board)
    }

    private var canReturnAffinityFocus: Bool {
        !boardInputPaused && store.playLocation == .board && starlightPresentation == nil
            && UIApplication.shared.applicationState == .active
    }

    private var acceptsBoardSheetInput: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active
            && page == nil && !store.isEnergyPanelOpen && !store.isStorageOpen
            && store.starlightLensPosition == nil && store.cutscene == nil
            && store.levelUp == nil && store.affinityNotice == nil
    }

    private var energyFocusObscured: Bool {
        scenePhase != .active || showsCredits || page != nil || store.isStorageOpen
            || store.starlightLensPosition != nil || store.cutscene != nil
            || store.levelUp != nil || store.affinityNotice != nil
            || saleConfirmation != nil || isRecipeOpen || orderModalOpen
    }

    private func openEnergy(from origin: EnergyReturnFocus?) {
        guard !store.isEnergyPanelOpen else { return }
        invalidateStarlightFocus()
        energyFocusReturn = nil
        cooldownFocus = nil
        energySession = UUID()
        energyOrigin = origin
        store.isEnergyPanelOpen = true
    }

    private func isEnergyPanelCurrent(session: UUID, revision: Int) -> Bool {
        session == energySession && revision == store.restoreRevision && store.isEnergyPanelOpen
            && !energyFocusObscured && UIApplication.shared.applicationState == .active
    }

    private func closeEnergy(session: UUID, revision: Int) {
        guard isEnergyPanelCurrent(session: session, revision: revision) else { return }
        if store.pendingEnergyRefill != nil { store.cancelEnergyRefill() }
        store.isEnergyPanelOpen = false
        energyNotice = nil
        energyFocusReturn = EnergyFocusReturn(session: session, revision: revision, origin: energyOrigin)
        energyOrigin = nil
    }

    private func restoreEnergyFocus(_ request: EnergyFocusReturn, layout: StationLayout) async {
        // The station's accessibility-hidden state is removed before requesting focus.
        await Task.yield()
        guard !Task.isCancelled, energyFocusReturn == request else { return }
        energyFocusReturn = nil
        guard request.session == energySession, request.revision == store.restoreRevision,
              !store.isEnergyPanelOpen, !energyFocusObscured,
              UIApplication.shared.applicationState == .active else { return }
        let guideActive = focusedStep(layout) != nil
        switch request.target(summaryVisible: true, hudVisible: !guideActive) {
        case .summary: cooldownFocus = .info
        case .hud: cooldownFocus = .energyHUD
        case nil: break
        }
    }

    private func beginStarlightPresentation(at position: BoardPosition) {
        starlightRestoreFocusRevision = nil
        let active = scenePhase == .active && UIApplication.shared.applicationState == .active
        starlightPresentation = StarlightPresentation(
            revision: store.restoreRevision, position: position, pieceID: store.pieceID(at: position),
            returnsFocus: active && !starlightFocusObscured
        )
        guard active else { return }
        boardCellFocus = nil
        storageEntryFocused = false
        cooldownFocus = nil
    }

    private func prepareStarlightRestoreFocus() {
        // A lens already opened in the restored game owns its normal return.
        guard starlightPresentation?.revision != store.restoreRevision else { return }
        let needsFallback = starlightPresentation?.returnsFocus == true || starlightRestoreFocusRevision != nil
        invalidateStarlightFocus()
        if needsFallback { starlightRestoreFocusRevision = store.restoreRevision }
    }

    private func starlightCover(_ presentation: StarlightPresentation, layout: StationLayout) -> some View {
        // Key the presenter so a delayed dismissal keeps the identity of its own lens.
        Color.clear.fullScreenCover(isPresented: Binding(
            get: { isCurrentStarlightPresentation(presentation) && store.starlightLensPosition == presentation.position },
            set: { if !$0 { closeStarlight(presentation) } }
        ), onDismiss: { restoreStarlightFocus(presentation, layout: layout) }) {
            StarlightLensPopup(
                store: store, lens: presentation.position, revision: presentation.revision,
                isPresentationCurrent: { isCurrentStarlightPresentation(presentation) },
                close: { closeStarlight(presentation) }
            )
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
    }

    private func isCurrentStarlightPresentation(_ presentation: StarlightPresentation) -> Bool {
        presentation.id == starlightPresentation?.id && presentation.revision == store.restoreRevision
    }

    private func closeStarlight(_ presentation: StarlightPresentation) {
        guard isCurrentStarlightPresentation(presentation),
              store.starlightLensPosition == presentation.position else { return }
        store.starlightLensPosition = nil
    }

    private func invalidateStarlightFocus() {
        starlightPresentation?.returnsFocus = false
        starlightRestoreFocusRevision = nil
    }

    private func restoreStarlightFocus(_ presentation: StarlightPresentation, layout: StationLayout) {
        guard isCurrentStarlightPresentation(presentation), store.starlightLensPosition == nil,
              let current = starlightPresentation else { return }
        starlightPresentation = nil
        guard current.returnsFocus, canReturnStarlightFocus(layout) else { return }

        if let id = current.pieceID, let piece = store.pieceList.first(where: { $0.id == id }),
           case .special(let source) = store.game.board[piece.position], source.kind == .starlightLens {
            boardCellFocus = piece.position
        } else {
            focusStarlightFallback()
        }
    }

    private func restoreStarlightFallback(revision: Int, layout: StationLayout) async {
        // Resolve the fallback from the restored board after its accessibility state updates.
        await Task.yield()
        guard !Task.isCancelled, starlightRestoreFocusRevision == revision,
              revision == store.restoreRevision else { return }
        starlightRestoreFocusRevision = nil
        guard canReturnStarlightFocus(layout) else { return }
        focusStarlightFallback()
    }

    private func canReturnStarlightFocus(_ layout: StationLayout) -> Bool {
        !starlightFocusObscured && store.starlightLensPosition == nil && focusedStep(layout) == nil
            && UIApplication.shared.applicationState == .active && UIAccessibility.isVoiceOverRunning
    }

    private func focusStarlightFallback() {
        if storageFrame.isEmpty || store.game.pendingSpecials.contains(where: { $0.kind == .starlightLens }) {
            cooldownFocus = .info
        } else {
            storageEntryFocused = true
        }
    }

    private func restoreFirstGuideFocus(_ request: FirstGuideFocusReturn, layout: StationLayout) async {
        // Let the guide's accessibility restrictions lift before moving focus.
        await Task.yield()
        guard !Task.isCancelled, firstGuideFocusReturn == request else { return }
        firstGuideFocusReturn = nil
        guard request.revision == store.restoreRevision, !boardInputPaused,
              UIApplication.shared.applicationState == .active, UIAccessibility.isVoiceOverRunning,
              focusedStep(layout) == nil, energyFocusReturn == nil else { return }
        cooldownFocus = .info
    }

    private var awaitsRestoredLocation: Bool {
        presentedRestoreRevision != store.restoreRevision
    }

    private var hidesBoardForVillageRestore: Bool {
        store.playLocation == .village && (awaitsRestoredLocation || (isRestoredVillageCover && page == .village))
    }

    private var blocksBoardForRestorePresentation: Bool {
        awaitsRestoredLocation || hidesBoardForVillageRestore || (page == nil && store.cutscene != nil)
    }

    private func reserveDockingOrder(_ id: Int?) {
        guard store.playLocation == .village, let id, let request = store.dockingOrderReveal(),
              request.id == id else { return }
        dockingOrder = request
    }

    private func revealDockingOrder() {
        defer { dockingOrder = nil }
        guard let dockingOrder, dockingOrder == store.dockingOrderReveal(),
              canRevealDockingOrder else { return }
        revealedDockingOrder = dockingOrder
    }

    private var canRevealDockingOrder: Bool {
        !showsRestoredVillage && !boardInputPaused && store.playLocation == .board
            && UIApplication.shared.applicationState == .active
    }

    private var dockingOrderBinding: Binding<Int?> {
        Binding(get: {
            guard let request = revealedDockingOrder, canRevealDockingOrder,
                  request == store.dockingOrderReveal() else { return nil }
            return request.id
        }, set: { value in
            if value == nil { revealedDockingOrder = nil }
        })
    }

    private var boardInputPaused: Bool {
        boardObscured || store.starlightLensPosition != nil
    }

    private var starlightFocusObscured: Bool {
        boardObscured || store.playLocation != .board
    }

    private var deliveryVisible: Bool {
        !boardObscured && store.starlightLensPosition == nil
    }

    private var boardObscured: Bool { machineMenuOpen || otherPresentationOpen }

    // The machine menu must validate its own contact even while the board is paused.
    private var processingObscured: Bool { otherPresentationOpen || store.starlightLensPosition != nil }

    private var otherPresentationOpen: Bool {
        awaitsRestoredLocation || scenePhase != .active || showsCredits
            || page != nil || store.isEnergyPanelOpen || store.isStorageOpen
            || store.cutscene != nil
            || store.levelUp != nil || store.affinityNotice != nil
            || batchBonus != nil || saleConfirmation != nil
            || itemRecipeOpen || orderModalOpen
    }

    private var canPresentSaveWarning: Bool {
        (store.isSaveBlocked || store.openedWithoutPriorSave) && !didPresentSaveWarning && !boardInputPaused
            && !showsRestoredVillage && store.playLocation == .board && store.toast == nil
    }

    private func reconcileDiscoveryExposure() {
        let notice = discoverySurfaceAppeared ? visibleDiscovery : nil
        if let announcement = store.updateDiscoveryVisibility(notice), UIAccessibility.isVoiceOverRunning {
            AccessibilityNotification.Announcement(announcement).post()
        }
    }

    // A selected item or an active transaction keeps its controls during discovery.
    private var footerDiscovery: GameStore.DiscoveryNotice? {
        guard store.selected == nil, store.game.lastSale == nil, !showsFirstDeliveryMemory,
              firstSteps == nil else { return nil }
        return visibleDiscovery
    }

    private var visibleDiscovery: GameStore.DiscoveryNotice? {
        // The lens still covers the board until its matching dismissal finishes.
        let lensIsDismissing = starlightPresentation?.revision == store.restoreRevision
        return DiscoveryBanner.presentedNotice(store.discoveryNotice,
                                               obscured: boardInputPaused || lensIsDismissing || hidesBoardForVillageRestore,
                                               toast: displayedToast)
    }

    private var displayedToast: String? {
        if store.isRetryingLocalSave && !boardInputPaused { return writeWarning }
        if canPresentSaveWarning { return saveWarning }
        if store.toast == saleInvalidatedMessage, store.selected == nil { return nil }
        return store.isEnergyPanelOpen ? nil : store.toast
    }

    private var canPresentRanchPlacement: Bool {
        store.hasRanchPlacementNotice && store.toast == nil && !boardInputPaused
            && !showsCredits && dragLocation == nil
    }

    private var acceptsSaleInput: Bool {
        acceptsBoardSheetInput
            && receipt == nil && batchBonus == nil && !showsCredits && !isRecipeOpen && dragLocation == nil
    }

    private var visibleSaleConfirmation: SaleConfirmation? {
        guard let confirmation = saleConfirmation, confirmation.restoreRevision == store.restoreRevision, acceptsSaleInput,
              store.selectedSaleQuote == confirmation.value else { return nil }
        return confirmation
    }

    private func openSaleConfirmation(_ quote: ItemSaleQuote) {
        guard saleConfirmation == nil, acceptsSaleInput, store.selectedSaleQuote == quote else { return }
        saleConfirmation = SaleConfirmation(value: quote, restoreRevision: store.restoreRevision)
    }

    private func isCurrentSaleCard(_ confirmation: SaleConfirmation) -> Bool {
        confirmation.restoreRevision == store.restoreRevision
            && visibleSaleConfirmation?.id == confirmation.id
    }

    private func dismissSaleConfirmation() {
        guard saleConfirmation != nil else { return }
        saleConfirmation = nil
        cooldownFocus = acceptsSaleInput && store.selectedSaleQuote != nil ? .sale : nil
    }

    private func confirmSale(_ confirmation: SaleConfirmation, at point: CGPoint? = nil) {
        guard saleConfirmation?.id == confirmation.id,
              confirmation.restoreRevision == store.restoreRevision else { return }
        saleConfirmation = nil
        guard acceptsSaleInput else { return }
        if store.sellSelected(confirmation.value) {
            lastSaleTap = point.map { ($0, ContinuousClock.now.advanced(by: .milliseconds(350))) }
            cooldownFocus = store.game.lastSale == nil ? .info : .undoSale
            AccessibilityNotification.Announcement("판매 완료, 금화 \(confirmation.value.price)개 획득").post()
        } else {
            invalidateSaleQuote()
        }
    }

    private func invalidateSaleQuote() {
        store.selected = nil
        let message = saleInvalidatedMessage
        store.showToast(message)
        AccessibilityNotification.Announcement(message).post()
    }

    private func saleConfirmationCard(_ confirmation: SaleConfirmation, metrics: SalePanelMetrics) -> some View {
        let quote = confirmation.value
        return OverlayCard(title: "판매할까요?", metrics: metrics, dismiss: {
            if isCurrentSaleCard(confirmation) { dismissSaleConfirmation() }
        }) {
            VStack(spacing: metrics.rowGap) {
                HStack(spacing: 14) {
                    OrderProductArt(cell: quote.cell).frame(width: metrics.art, height: metrics.art)
                        .background(Moonlight.violet.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text(quote.cell.saleName).font(.system(size: metrics.compact ? 20 : 23, weight: .black))
                        Text("1개").font(.subheadline.bold())
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityFocused($cooldownFocus, equals: .saleConfirmation)
                HStack {
                    Text("받을 금화").font(.headline.weight(.black))
                    Spacer()
                    CurrencyIcon(currency: .credits, size: 30)
                    Text("+\(quote.price)").font(.system(size: metrics.compact ? 24 : 29, weight: .black, design: .rounded))
                }
                .foregroundStyle(Color(red: 0.46, green: 0.23, blue: 0.12))
                .padding(.horizontal, 16).frame(minHeight: metrics.priceHeight)
                .background(Color(red: 1, green: 0.93, blue: 0.77), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("판매 금액 금화 \(quote.price)개")
                if quote.neededForOrder {
                    Label("현재 주문에 필요한 아이템이에요.", systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(Color(red: 0.65, green: 0.12, blue: 0.15))
                }
            }
        } actions: {
            HStack(spacing: 9) {
                BoundedClayAction(actionID: confirmation.id, style: ClayActionStyle(tone: .grey, height: metrics.button, labelFont: Moonlight.action),
                                  isCurrent: { visibleSaleConfirmation?.id == confirmation.id },
                                  action: dismissSaleConfirmation) {
                    Text("취소")
                }
                .keyboardShortcut(.cancelAction)

                Button("판매") { confirmSale(confirmation) }
                    .buttonStyle(ClayActionStyle(tone: .gold, height: metrics.button, labelFont: Moonlight.action, pointerPressed: isSaleConfirmPressed))
                    .allowsHitTesting(false)
                    .overlay {
                        GeometryReader { proxy in
                            let bounds = proxy.frame(in: .global)
                            Color.clear
                                .contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                    .updating($isSaleConfirmPressed) { value, pressed, _ in
                                        pressed = bounds.contains(value.location)
                                    }
                                    .onEnded { value in
                                        guard bounds.contains(value.startLocation),
                                              bounds.contains(value.location) else { return }
                                        confirmSale(confirmation, at: value.location)
                                    })
                        }
                        .accessibilityHidden(true)
                    }
            }
        }
        .accessibilityAction(.escape) {
            guard isCurrentSaleCard(confirmation) else { return }
            dismissSaleConfirmation()
        }
        .onKeyPress(.escape) {
            guard isCurrentSaleCard(confirmation) else { return .ignored }
            dismissSaleConfirmation()
            return .handled
        }
        .onAppear {
            guard isCurrentSaleCard(confirmation) else { return }
            cooldownFocus = .saleConfirmation
        }
    }

    private var displayedCredits: Int? {
        guard !reduced else { return nil }
        let hold = store.capsuleHUDHold.credits
        return hold > 0 ? max(0, store.game.station.credits - hold) : nil
    }

    private var displayedMatter: Int? {
        guard !reduced, let receipt else { return nil }
        return max(0, store.game.station.darkMatter - receipt.matterIncrease)
    }

    private var canInspectCredits: Bool {
        scenePhase == .active && page == nil && receipt == nil && batchBonus == nil
            && !store.isEnergyPanelOpen && !store.isStorageOpen && store.starlightLensPosition == nil
            && saleConfirmation == nil
            && store.cutscene == nil && store.levelUp == nil && store.affinityNotice == nil
    }

    private func dismissCredits() {
        showsCredits = false
    }

    private func presentDelivery(_ phase: DeliveryPresentation, layout: StationLayout) {
        switch phase {
        case .started(let delivery, let items, let targets, let payout, let previous, let start):
            let grid = BoardGrid(origin: boardFrame.origin, side: layout.cellSide, displayScale: displayScale)
            let pieces = delivery.positions.compactMap { position -> Receipt.Piece? in
                guard let cell = items[position], let target = targets[cell] else { return nil }
                return Receipt.Piece(id: position, cell: cell, start: grid.center(of: position), target: target)
            }
            receipt = Receipt(delivery: delivery, pieces: pieces, payout: payout, pieceSide: grid.artSide,
                              creditIncrease: store.game.station.credits - previous.credits,
                              matterIncrease: store.game.station.darkMatter - previous.matter,
                              previousProgress: previous.profileProgress, start: start)
        case .coinStarted(let start):
            receipt?.coinStart = start
        case .finished(let delivery):
            finishDelivery(delivery)
        case .cancelled(let complete):
            if complete, let delivery = receipt?.delivery {
                finishDelivery(delivery, showsBatchBonus: reduced && deliveryVisible)
            } else {
                if let delivery = receipt?.delivery, !delivery.leveledUp {
                    _ = rememberFirstDelivery(delivery)
                }
                receipt = nil
            }
        }
    }

    private var canReadFirstDeliveryMemory: Bool {
        memoryFooterVisible && deliveryVisible && receipt == nil && store.playLocation == .board
            && store.game.guidesGate && store.game.station.deliveries == 1
            && store.selected == nil && dragLocation == nil && !store.isSorting
            && energyFocusReturn == nil && cooldownFocus != .info
            && store.game.board.emptyCount > 0 && store.game.energy.current >= store.game.multiplier.energyCost
    }

    private var showsFirstDeliveryMemory: Bool {
        canReadFirstDeliveryMemory && firstDeliveryMemory?.revision == store.restoreRevision
            && firstDeliveryMemory?.deadline != nil
    }

    private func updateFirstDeliveryMemory(announcementPrefix: String? = nil) {
        guard var memory = firstDeliveryMemory, memory.revision == store.restoreRevision else { return }
        let now = ContinuousClock().now
        let announcesMemory = memory.update(isVisible: canReadFirstDeliveryMemory, now: now)
        firstDeliveryMemory = memory.remaining > .zero ? memory : nil
        if announcesMemory {
            let announcement = announcementPrefix.map { $0 + ". " } ?? ""
            AccessibilityNotification.Announcement(announcement + FirstLight.memory).post()
        }
    }

    private func finishDelivery(_ delivery: Delivery, showsBatchBonus: Bool = true) {
        receipt = nil
        if showsBatchBonus, let bonus = delivery.completedOrderBatch { batchBonus = bonus }
        guard !delivery.leveledUp else { return }
        let summary = delivery.orderAccessibilitySummary
        if rememberFirstDelivery(delivery), canReadFirstDeliveryMemory {
            updateFirstDeliveryMemory(announcementPrefix: summary)
        } else {
            AccessibilityNotification.Announcement(summary).post()
        }
    }

    private func rememberFirstDelivery(_ delivery: Delivery) -> Bool {
        let revision = store.restoreRevision
        guard recalledRevision != revision, FirstLight.recallsGrandmother(delivery.order, after: store.game) else {
            return false
        }
        recalledRevision = revision
        firstDeliveryMemory = FirstDeliveryMemory(revision: revision)
        return true
    }

    private func openShop(from entry: ShopEntryFocus) {
        guard !showsRestoredVillage, page == nil, shopOrigin == nil else { return }
        shopOrigin = (entry, store.restoreRevision)
        shopEntryFocus = nil
        openStationPage(entry == .shop ? .shop : .matter)
    }

    private func restoreShopFocus(layout: StationLayout) {
        guard let origin = shopOrigin else { return }
        let shopPage: StationPage = origin.entry == .shop ? .shop : .matter
        guard page != shopPage else { return }
        shopOrigin = nil
        guard origin.revision == store.restoreRevision, !boardInputPaused,
              !showsRestoredVillage, UIApplication.shared.applicationState == .active,
              UIAccessibility.isVoiceOverRunning, focusedStep(layout) == nil else { return }
        shopEntryFocus = origin.entry
    }

    private func restoreStorageFocus(layout: StationLayout) {
        guard !store.isStorageOpen, let revision = storageOriginRevision else { return }
        storageOriginRevision = nil
        guard revision == store.restoreRevision, store.playLocation == .board,
              !boardInputPaused, shopOrigin == nil,
              energyFocusReturn == nil, firstGuideFocusReturn == nil,
              UIApplication.shared.applicationState == .active, UIAccessibility.isVoiceOverRunning,
              focusedStep(layout) == nil else { return }
        storageEntryFocused = true
    }

    private func presentRestoredLocation() {
        guard awaitsRestoredLocation else { return }
        // Route the latest successful restore
        // without saving its location again or presenting a cutscene from the board first.
        let restoresVillage = store.playLocation == .village
        var transaction = Transaction()
        transaction.disablesAnimations = reduced
        withTransaction(transaction) {
            isRestoredVillageCover = restoresVillage
            page = restoresVillage ? .village : nil
            presentedRestoreRevision = store.restoreRevision
        }
    }

    private func openVillage(affinityRevision: Int? = nil) {
        isRestoredVillageCover = false
        villageAffinityEntryRevision = affinityRevision
        store.setPlayLocation(.village)
        openStationPage(.village)
    }

    private func openStationPage(_ destination: StationPage) {
        invalidateStarlightFocus()
        affinityFocusReturn = nil
        page = destination
    }

    /** 상점처럼 화면 전체를 덮는 곳과, 아래에서 올라오는 시트를 나눈다 */
    private var coverPage: Binding<StationPage?> {
        Binding(get: { !showsRestoredVillage && page?.isFullScreen == true ? page : nil }, set: { next in
            if page == .village && next == nil { store.setPlayLocation(.board) }
            page = next
        })
    }

    private var sheetPage: Binding<StationPage?> {
        Binding(get: { page == .guests ? page : nil }, set: { page = $0 })
    }

    private func isOverStorage(_ point: CGPoint) -> Bool {
        storageFrame.insetBy(dx: -8, dy: -8).contains(point)
    }
}

private struct FirstDeliveryMemory {
    let revision: Int
    private(set) var remaining: Duration = .seconds(6)
    private(set) var deadline: ContinuousClock.Instant?
    private var announced = false

    init(revision: Int) { self.revision = revision }

    /// Returns true only on the first visible presentation, even after an interruption.
    mutating func update(isVisible: Bool, now: ContinuousClock.Instant) -> Bool {
        if !isVisible {
            if let deadline { remaining = max(.zero, now.duration(to: deadline)) }
            deadline = nil
            return false
        }
        guard deadline == nil, remaining > .zero else { return false }
        deadline = now + remaining
        guard !announced else { return false }
        announced = true
        return true
    }
}

struct SalePanelMetrics {
    let compact: Bool
    let width: CGFloat
    let topInset: CGFloat
    private var middle: Bool { !compact && width < 350 }
    var art: CGFloat { compact ? 58 : middle ? 60 : 66 }
    var button: CGFloat { compact ? 48 : middle ? 53 : 56 }
    var rowGap: CGFloat { compact ? 13 : middle ? 15 : 17 }
    var priceHeight: CGFloat { compact ? 46 : middle ? 50 : 52 }
    var titleGap: CGFloat { compact ? 1 : middle ? 3 : 7 }

    init(size: CGSize) {
        compact = size.height < 720
        let target = compact ? 321 : min(372, (size.width * 0.85).rounded())
        width = min(target, size.width - (size.width < 360 ? 32 : 40))
        // Align the warning above the action bar without pushing actions below the safe area.
        topInset = min(!compact && width < 350 ? 65 : 74, max(0, (size.height - 540) * 0.59))
    }
}

struct SaleLayout {
    let useLargeOrderText: Bool
    let undo, height, icon, action, amount, title, detail, sell: CGFloat

    init(width: CGFloat, height: CGFloat) {
        useLargeOrderText = width >= 420 && height >= 58
        let spec: (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
        switch width {
        case 420...: spec = (100, 58, 34, 15, 14, 17, 14.5, 56)
        case 390...: spec = (91, 54, 30, 14, 13, 15, 13.5, 50)
        case 375...: spec = (88, 44, 28, 13.5, 12.5, 14, 13, 49)
        default: spec = (80, 44, 25, 12.5, 12, 13, 12.5, 44)
        }
        (undo, self.height, icon, action, amount, title, detail, sell) =
            (spec.0, min(height, spec.1), spec.2, spec.3, spec.4, spec.5, spec.6, spec.7)
    }
}

/// Reserve reachable controls, then give the proposed space to the largest square-cell board.
struct StationLayout {
    static let minimumTouch = Theme.Touch.minimum
    static let edgeInset: CGFloat = 2
    static let footerControlGap = Theme.Spacing.small

    let boardWidth: CGFloat
    let cellSide: CGFloat
    let boardHeight: CGFloat
    let navigationSide: CGFloat
    let orderPanelHeight: CGFloat
    let orderTopInset: CGFloat
    let orderTicketWidth: CGFloat
    let footerHeight: CGFloat
    let saleLayout: SaleLayout
    let infoHeight: CGFloat
    let rowGap: CGFloat
    let boardGap: CGFloat
    let footerGap: CGFloat
    let bottomInset: CGFloat
    let needsScroll: Bool
    let origin: CGPoint

    var compact: Bool { cellSide < 52 }
    var width: CGFloat { boardWidth }
    var orderHeight: CGFloat { orderTopInset + orderPanelHeight + OrderCounterLayout.headroom }
    var height: CGFloat {
        Self.minimumTouch + rowGap + orderHeight + boardGap + boardHeight + footerGap + footerHeight
    }
    var controlGap: CGFloat { OrderCounterLayout.spacing }
    var actionSide: CGFloat { infoHeight }

    init(size: CGSize, displayScale: CGFloat, safeBottom: CGFloat, hasPendingReward: Bool = false) {
        let scale = max(1, displayScale)
        func pixels(_ value: CGFloat) -> CGFloat { floor(value * scale) / scale }

        let tight = size.height < 600
        let short = size.height < 720
        let rim = 2 * BoardGrid.rim
        let columns = CGFloat(BoardLayout.columns)
        let targetPitch = tight ? 44 : short ? 46 : min(66, size.width * 0.1341)
        let side = max(Self.minimumTouch, pixels(min(targetPitch, (size.width - rim) / columns)))
        let board = BoardGrid(side: side, displayScale: scale).size
        let boardH = board.height + rim
        let stationWidth = board.width + rim
        let info: CGFloat = tight ? 44 : short ? 56 : min(76, pixels(size.width * 0.17))
        let footer = info + (tight ? 0 : 6)
        let shortDisplay = short && !tight && safeBottom == 0
        let topReserve: CGFloat = shortDisplay ? 18 : Self.edgeInset
        let bottom: CGFloat = tight ? 0 : (shortDisplay ? 11 : max(8, 49 - safeBottom))
        let panel: CGFloat = tight ? 55 : short ? 56 : min(76, pixels(66 + (size.width - 390) * 0.2))
        let otherHeight = Self.minimumTouch + OrderCounterLayout.headroom + footer + boardH
        let spare = max(0, size.height - otherHeight - panel - bottom - topReserve)
        let topGap = pixels(spare * (shortDisplay ? 0.49 : short ? 0.39 : 0.45))
        let middleGap = pixels((spare - topGap) * 0.48)
        let bottomGap = spare - topGap - middleGap
        let total = otherHeight + panel + topGap + middleGap + bottomGap

        boardWidth = stationWidth
        cellSide = side
        boardHeight = boardH
        let spacing = OrderCounterLayout.spacing
        let firstTwoItemTicket: CGFloat = 135
        let heightViewport = firstTwoItemTicket + (size.width >= 375 ? Self.minimumTouch + spacing : 0)
        let heightLimit = pixels((stationWidth - 2 * spacing - heightViewport) / 2)
        let chromeHeight = max(OrderCounterLayout.minimumPanelHeight, min(panel, heightLimit))
        orderPanelHeight = chromeHeight
        orderTopInset = panel - chromeHeight

        // Keep space for the optional reward when sizing all three shortcuts, even after it is claimed.
        let availableSide = pixels((stationWidth - firstTwoItemTicket - 3 * spacing) / 3)
        let proportionalLimit = pixels(stationWidth * 0.18)
        let shortcutLimit = size.width <= 320 ? Self.minimumTouch : proportionalLimit
        let shortcutSide = max(Self.minimumTouch, min(chromeHeight, availableSide, shortcutLimit))
        navigationSide = shortcutSide
        let shortcuts = hasPendingReward ? 3 : 2
        let ticketSpace = stationWidth - CGFloat(shortcuts) * (shortcutSide + spacing)
        // On multi-card rows let the guest cover the old reward width before the delivery pane.
        let ticketForStableDelivery = shortcutSide + 1 + 2 * Self.minimumTouch + spacing
        let preferredTicket = max(OrderCounterLayout.preferredTicketWidth, ticketForStableDelivery, min(190, stationWidth * (shortDisplay ? 0.53 : 0.455)))
        orderTicketWidth = max(OrderCounterLayout.minimumTicketWidth, min(preferredTicket, pixels(ticketSpace)))
        saleLayout = SaleLayout(width: size.width, height: info)
        infoHeight = info
        footerHeight = footer
        rowGap = topGap
        boardGap = middleGap
        footerGap = bottomGap
        bottomInset = bottom
        needsScroll = total + bottom + Self.edgeInset > size.height + 0.0001
        origin = CGPoint(x: pixels(max(0, (size.width - stationWidth) / 2)),
                         y: pixels(max(Self.edgeInset, size.height - total - bottom + 0.0001)))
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
    @Environment(\.displayScale) private var displayScale
    let openCatalog: () -> Void
    let store: GameStore
    let layout: StationLayout
    let covered: Bool
    let isStorageHighlighted: Bool
    let storageEntryFocused: AccessibilityFocusState<Bool>.Binding
    let onStorageOpen: () -> Void
    let canSort: () -> Bool
    let sortBoard: () -> Void
    let machineVisibility: (Bool) -> Void
    let canUseProcessingControls: () -> Bool
    let focusGuide: Bool
    let showsFirstDeliveryMemory: Bool
    let discovery: GameStore.DiscoveryNotice?
    let guideMessage: FooterGuide?
    @Binding var guideInfoFrame: CGRect
    let cooldownFocus: AccessibilityFocusState<CooldownFocus?>.Binding
    let undoSale: (MergeGame.SaleReceipt) -> Void
    let openSaleConfirmation: (ItemSaleQuote) -> Void
    let openEnergy: () -> Void
    let onRecipeVisibility: (Bool) -> Void
    @State private var recipe: RecipeDestination?

    private enum RecipeDestination: Hashable, Identifiable {
        case product(Cell)

        var id: Self { self }
    }

    var body: some View {
        let side = layout.actionSide
        HStack(spacing: StationLayout.footerControlGap) {
            storage.frame(width: side, height: side).background { MoonlightKey() }
                .allowsHitTesting(!focusGuide)
                .accessibilityHidden(focusGuide)
                .stationDecoration(covered)
            info
                .frame(maxWidth: .infinity)
                .frame(height: layout.infoHeight)
                .background(Moonlight.ink.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
                .background {
                    if let position = store.selected,
                       case .processingMachine = store.game.board[position], !focusGuide {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Moonlight.ink)
                            .padding(.vertical, 2)
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("station")) } action: {
                    guideInfoFrame = $0
                }
            tidy.frame(width: side, height: side).background { MoonlightKey() }
                .allowsHitTesting(!focusGuide)
                .accessibilityHidden(focusGuide)
                .stationDecoration(covered)
        }
        .onChange(of: recipe != nil) { _, open in
            if open {
                store.resetDoubleTouch()
                onRecipeVisibility(true)
            }
        }
        .fullScreenCover(item: $recipe, onDismiss: { onRecipeVisibility(false) }) { destination in
            Group {
                switch destination {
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
        let count = store.game.storage.count
        let capacity = store.game.storageCapacity
        return shortcut(.storage, asset: "MoonR4-warehouse",
                        badge: "\(count)/\(capacity)", highlighted: isStorageHighlighted) {
            guard !store.isStorageOpen else { return }
            onStorageOpen()
            store.isStorageOpen = true
        }
        .accessibilityValue("보관 \(count)개, 용량 \(capacity)칸")
        .accessibilityIdentifier("merge-storage")
        .accessibilityFocused(storageEntryFocused)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: StorageFrameKey.self, value: proxy.frame(in: .global))
            }
        }
    }

    private var tidy: some View {
        shortcut(.tidy, asset: "MoonR4-tidy", isCurrent: canSort, action: sortBoard)
    }

    private func shortcut(_ kind: ToyPlanetButton.Kind, asset: String,
                          badge: String? = nil, highlighted: Bool = false,
                          isCurrent: @escaping () -> Bool = { true }, action: @escaping () -> Void) -> some View {
        let side = layout.actionSide
        let radius: CGFloat = 10
        let artSide = side * 0.76
        let sourceSide: CGFloat = displayScale >= 3 ? 222 : displayScale >= 2 ? 148 : 74
        let verticalOffset: CGFloat = switch kind {
        case .storage: -artSide * 0.5 / sourceSide
        case .tidy: artSide * 0.014
        default: 2
        }
        return BoundedButton(actionID: kind, style: ClayPressStyle(depth: 0, shade: 0.08),
                             isCurrent: isCurrent, action: action) {
            Image(decorative: asset)
                .resizable().scaledToFit()
                .frame(width: artSide, height: artSide)
                .offset(x: kind == .tidy ? -2 : 2,
                        y: verticalOffset - (kind == .storage ? side * 0.1 : 0))
                .frame(width: side, height: side)
                .overlay {
                    if highlighted {
                        RoundedRectangle(cornerRadius: radius)
                            .strokeBorder(MergeConsoleFrame.mint, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let badge {
                        Text(badge).font(.system(size: side * 0.22, weight: .black, design: .rounded))
                            .foregroundStyle(Moonlight.ink).padding(.bottom, 2)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(kind.title)
    }

    @ViewBuilder
    private var info: some View {
        if focusGuide {
            // Keep the measured slot without creating controls behind guideActions.
            Color.clear
        } else if store.toast == saleInvalidatedMessage, store.selected == nil {
            Text(saleInvalidatedMessage)
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 6)
                .stationDecoration(covered)
        } else if let discovery {
            Label("도감에 추가!", systemImage: "sparkles")
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white)
                .accessibilityLabel(discovery.name + " 도감에 추가")
        } else if showsFirstDeliveryMemory {
            Text(FirstLight.memory)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(MergeConsoleFrame.cream)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, Theme.Inset.compact)
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else if !focusGuide, let position = store.selected,
           case .processingMachine(let machine) = store.game.board[position],
           let contact = store.processingContact(for: machine) {
            ProcessingControls(store: store, machine: machine, covered: covered, onVisibility: machineVisibility, isCurrent: {
                canUseProcessingControls() && store.isCurrentProcessingContact(contact)
                    && store.selected == position
            })
        } else {
            standardInfo.stationDecoration(covered)
        }
    }

    private var standardInfo: some View {
        InfoBar(store: store, guideMessage: guideMessage,
                saleLayout: layout.saleLayout, compactSaleDetails: layout.infoHeight == Theme.Touch.minimum,
                cooldownFocus: cooldownFocus,
                undoSale: undoSale, openSaleConfirmation: openSaleConfirmation,
                openEnergy: openEnergy,
                openOrderRecipe: { cell in
                    guard canUseProcessingControls(), store.selected == nil else { return }
                    recipe = .product(cell)
                }) {
            let cell = store.selected.map { store.game.board[$0] }
            if let cell, OrderRecipePopup.opensRecipe(cell, store: store) {
                recipe = .product(cell)
            } else {
                openCatalog()
            }
        }
    }
}

private enum FooterGuide {
    case plain(String)
    case delivery(guest: String)
    case mergeRecipe(ingredient: String, product: String)

    struct Lines {
        let first: String
        let second: String
    }

    var preferredLines: Lines? {
        switch self {
        case .plain: nil
        case .delivery(let guest):
            Lines(first: "\(guest)의 체크를 눌러", second: "납품하고 금화를 받아요.")
        case .mergeRecipe(let ingredient, let product):
            Lines(first: "\(ingredient) 두 개를 합치면 \(product)!", second: "주문 그림을 누르면 제작법이 열려요.")
        }
    }

    var compactLines: Lines? {
        switch self {
        case .plain: nil
        case .delivery(let guest):
            Lines(first: "\(guest) 체크로 납품해요.", second: "금화를 받아요.")
        case .mergeRecipe(let ingredient, let product):
            Lines(first: "\(ingredient) 두 개 합쳐 \(product)", second: "주문 그림 눌러 제작법 보기")
        }
    }

    var message: String {
        switch self {
        case .plain(let text): text
        case .delivery, .mergeRecipe:
            preferredLines.map { $0.first + " " + $0.second } ?? ""
        }
    }
}

private struct InfoBar: View {
    private enum ActionID: Hashable {
        case info(BoardPosition?)
        case orderRecipe(revision: Int, item: Item)
        case energy
    }

    let store: GameStore
    let guideMessage: FooterGuide?
    let saleLayout: SaleLayout
    let compactSaleDetails: Bool
    let cooldownFocus: AccessibilityFocusState<CooldownFocus?>.Binding
    let undoSale: (MergeGame.SaleReceipt) -> Void
    let openSaleConfirmation: (ItemSaleQuote) -> Void
    let openEnergy: () -> Void
    let openOrderRecipe: (Cell) -> Void
    let openInfo: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var saleTextSize: CGFloat = 13
    @ScaledMetric(relativeTo: .footnote) private var groupedSaleTextSize: CGFloat = 12


    private func isStandardGenerator(_ cell: Cell?) -> Bool {
        switch cell {
        case .generator, .ranch, .mill: true
        default: false
        }
    }

    private enum BoardGuidance: String {
        case ready = "손님에게 건네요"
        case merge = "같은 아이템을 합쳐요"
        case boardFull = "보드가 꽉 찼어요"
        case storageFull = "보드·창고가 꽉 찼어요"
        case energy = "에너지가 부족해요"
        case tidy = "정리로 모아 보세요"
        case empty = "주문 아이템이 없어요"
    }

    private var guidance: BoardGuidance {
        let game = store.game
        if game.displayOrders.contains(where: { $0.isReady(on: game.board) }) { return .ready }
        var candidates: [Cell] = []
        var hasItem = false
        for position in BoardLayout.allPositions {
            let cell = game.board[position]
            guard cell.isMovable else { continue }
            if candidates.contains(where: { MergeGame.merge($0, cell) != nil }) { return .merge }
            candidates.append(cell)
            if case .item = cell { hasItem = true }
        }
        if game.board.emptyCount == 0 {
            let hasRoom = game.storage.count < game.storageCapacity
            return hasRoom ? .boardFull : .storageFull
        }
        if game.energy.current < game.multiplier.energyCost { return .energy }
        return hasItem ? .tidy : .empty
    }

    private func missingRecipe() -> Item? {
        let game = store.game
        guard store.selected == nil, guideMessage == nil, game.board.emptyCount > 0,
              game.energy.current >= game.multiplier.energyCost else { return nil }
        let installed = game.board.generatorChains
        for order in game.displayOrders {
            var quantities: [Cell: Int] = [:]
            for cell in order.requiredCells {
                quantities[cell, default: 0] += 1
                guard case .item(let item) = cell, store.boardCount(of: cell) < quantities[cell, default: 0],
                      installed.contains(item.chain), game.chapter >= item.chain.unlockChapter,
                      item.chain != .starlight, item.level >= game.multiplier.baseLevel else { continue }
                // Mixed-output generators may use a legacy cell only when the production catalog maps it.
                switch item.chain {
                case .hydrofarm, .cometTank, .sporeFarm:
                    guard ProductionCatalog.id(forLegacy: item) != nil else { continue }
                default: break
                }
                return item
            }
        }
        return nil
    }

    var body: some View {
        if let sale = store.game.lastSale {
            HStack(spacing: 4) {
                undoButton(sale)
                if let quote = store.selectedSaleQuote {
                    BoundedButton(actionID: quote.pieceID, style: ClayPressStyle(depth: 0),
                                  isCurrent: { store.selectedSaleQuote == quote }, action: openInfo) {
                        saleSummary(quote.cell.saleName, "\(quote.cell.saleStage) · 판에 \(quote.boardCount)개")
                    }
                    saleButton(quote)
                } else if store.selected == nil {
                    saleSummary(sale.cell.saleName, "1개 판매 · 금화 +\(sale.price)")
                } else {
                    standardInfo
                }
            }
        } else if let quote = store.selectedSaleQuote {
            HStack(spacing: Theme.Spacing.tight) {
                let side = min(saleLayout.height, saleLayout.icon * 1.44)
                OrderProductArt(cell: quote.cell)
                    .frame(width: side, height: side)
                    .accessibilityHidden(true)
                let details = saleDetails(quote)
                ViewThatFits(in: .vertical) {
                    saleDetails(quote, compact: compactSaleDetails)
                        .fixedSize(horizontal: false, vertical: true)
                    saleDetails(quote, compact: compactSaleDetails, groupsOwnership: true)
                        .fixedSize(horizontal: false, vertical: true)
                    details.fixedSize(horizontal: false, vertical: true)
                    ScrollView { details }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .id(quote.pieceID)

                saleButton(quote)
            }
        } else {
            standardInfo
        }
    }

    private func saleButton(_ quote: ItemSaleQuote) -> some View {
        BoundedButton(actionID: quote.pieceID, style: ClayPressStyle(depth: 0),
                      isCurrent: { store.selectedSaleQuote == quote },
                      action: { openSaleConfirmation(quote) }) {
            let priceSize = max(10, min(saleTextSize, 18))
            VStack(spacing: Theme.Spacing.hairline) {
                Text("판매")
                    .font(.system(size: 11, weight: .bold))
                HStack(spacing: 3) {
                    Image(decorative: "toy-planet-hud-coin")
                        .resizable().scaledToFit()
                        .frame(width: 16, height: 16)
                    Text("+\(quote.price)")
                        .font(.system(size: priceSize, weight: .bold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(10 / priceSize)
                }
            }
            .foregroundStyle(Color(red: 0.32, green: 0.17, blue: 0.04))
            .frame(width: saleLayout.sell, height: saleLayout.height)
            .background(Moonlight.gold,
                        in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("판매")
        .accessibilityValue("금화 \(quote.price)개")
        .accessibilityHint("판매 확인 열기")
        .accessibilityFocused(cooldownFocus, equals: .sale)
        .layoutPriority(1)
    }

    private func saleSummary(_ name: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.system(size: saleLayout.title, weight: .bold))
            Text(detail).font(.system(size: saleLayout.detail, weight: .semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .foregroundStyle(MergeConsoleFrame.cream)
        .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func undoButton(_ sale: MergeGame.SaleReceipt) -> some View {
        BoundedButton(actionID: sale.id, style: ClayPressStyle(depth: 0),
                      isCurrent: { store.game.lastSale == sale },
                      requiresSingleContact: true, shieldsRepeat: true, action: { undoSale(sale) }) {
            HStack(spacing: 2) {
                OrderProductArt(cell: sale.cell)
                    .frame(width: saleLayout.icon, height: saleLayout.icon)
                    .accessibilityHidden(true)
                VStack(spacing: 1) {
                    Text("되돌리기").font(.system(size: saleLayout.action, weight: .bold))
                    Text("금화 −\(sale.price)").font(.system(size: saleLayout.amount, weight: .semibold))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .frame(width: saleLayout.undo, height: saleLayout.height)
            .foregroundStyle(Color(red: 0.04, green: 0.26, blue: 0.25))
            .background(.linearGradient(colors: [Color(red: 0.87, green: 1, blue: 0.98), MergeConsoleFrame.mint],
                                        startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(sale.cell.saleName) 1개 판매 되돌리기, 금화 \(sale.price)개 회수")
        .accessibilityFocused(cooldownFocus, equals: .undoSale)
        .layoutPriority(1)
    }

    @ViewBuilder
    private func guidanceContent(_ guide: FooterGuide) -> some View {
        if let preferred = guide.preferredLines, let compact = guide.compactLines {
            ViewThatFits {
                guidanceLines(preferred)
                guidanceLines(compact)
                scrollableGuidance(guide.message)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(guide.message)
        } else {
            scrollableGuidance(guide.message)
        }
    }

    private func guidanceLines(_ lines: FooterGuide.Lines) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(lines.first)
            Text(lines.second)
        }
        .font(.system(.subheadline, weight: .semibold))
        .foregroundStyle(MergeConsoleFrame.cream)
        .fixedSize(horizontal: true, vertical: true)
    }

    private func scrollableGuidance(_ message: String) -> some View {
        let text = Text(message)
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(MergeConsoleFrame.cream)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        return ViewThatFits(in: .vertical) {
            text
            ScrollView { text }.scrollBounceBehavior(.basedOnSize)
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

    private func saleDetails(_ quote: ItemSaleQuote, compact: Bool = false,
                             groupsOwnership: Bool = false) -> some View {
        let forOrder = store.game.requestedBoardMaterials.contains(quote.cell)
        let mergeDetail = switch quote.cell {
        case .item(let item): itemMergeDetail(item)
        case .processed(let item): item.machine.displayName
        case .converted: quote.cell.selfMergeResultName.map { "합치면 \($0)" } ?? "가공 재료"
        case .kitchen(let item): kitchenDetail(item)
        default: ""
        }
        let detail = forOrder ? "주문에 쓸 수 있어요" : mergeDetail
        let pending = pendingProducers
        let largeOrderLabel = saleLayout.useLargeOrderText && forOrder && quote.cell.isProcessedSale
        let spokenDetail = spokenBoardDetail(detail, for: quote.cell)
        let compactResult = !forOrder && compact && !dynamicTypeSize.isAccessibilitySize && pending == nil
            ? quote.cell.selfMergeResultName : nil
        let usesOwnershipGroup = if case .kitchen = quote.cell {
            groupsOwnership && compactResult != nil
        } else {
            false
        }
        return BoundedButton(actionID: quote.pieceID, style: ClayPressStyle(depth: 0),
                             isCurrent: { store.selectedSaleQuote == quote }, action: openInfo) {
            VStack(alignment: .leading, spacing: usesOwnershipGroup ? -Theme.Spacing.hairline : 0) {
                if case .kitchen(let item) = quote.cell, let result = compactResult {
                    let quantity = store.game.board.count(of: item)
                    if groupsOwnership {
                        // Keep the selected item and its board count on adjacent baselines.
                        VStack(alignment: .leading, spacing: -Theme.Spacing.hairline) {
                            Text(quote.cell.saleDisplayName)
                            Text("보유 \(quantity)개")
                                .foregroundStyle(MergeConsoleFrame.mint)
                        }
                        .padding(.leading, Theme.Spacing.hairline)
                        Text("→ \(result)")
                    } else {
                        Text("\(quote.cell.saleDisplayName) · 보유 \(quantity)개")
                        Text("→ \(result)")
                    }
                } else {
                    Text(quote.cell.saleName)
                        .font(.system(size: max(largeOrderLabel ? 19.5 : saleLayout.title, saleTextSize), weight: .heavy))
                        .lineLimit(1).minimumScaleFactor(0.65)
                    if let pending {
                        Text(pending.visible)
                    } else {
                        Text(forOrder && quote.cell.isProcessedSale ? detail
                             : "\(quote.cell.saleStage) · 판에 \(quote.boardCount)개")
                            .font(.system(size: max(largeOrderLabel ? 17 : saleLayout.detail, saleTextSize), weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                }
            }
            .font(.system(size: usesOwnershipGroup ? groupedSaleTextSize : saleTextSize, weight: .semibold)
                .monospacedDigit())
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, usesOwnershipGroup ? 0 : Theme.Inset.compact)
            .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
            .foregroundStyle(MergeConsoleFrame.cream)
            .contentShape(Rectangle())
        }
        .accessibilityLabel([quote.cell.saleDisplayName, "판에 \(quote.boardCount)개", spokenDetail, pending?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityHint("정보 열기")
        .accessibilityFocused(cooldownFocus, equals: .info)
    }

    @ViewBuilder
    private var standardInfo: some View {
        let selection = store.selected.map { store.game.board[$0] }
        let hint: BoardGuidance? = switch selection {
        case .item, .processed, .converted, .kitchen, .generator, .ranch, .mill, .special, .energyBox, .energyPiece: nil
        default: guidance
        }
        let opensEnergy = if selection == .mill && !store.game.isMillUnlocked {
            false
        } else if isStandardGenerator(selection) {
            store.game.board.emptyCount > 0 && store.game.energy.current < store.game.multiplier.energyCost
        } else {
            hint == .energy
        }
        let recipe = (hint == .tidy || hint == .empty) ? missingRecipe() : nil
        let revision = store.restoreRevision
        let actionID = if opensEnergy {
            ActionID.energy
        } else if let recipe {
            ActionID.orderRecipe(revision: revision, item: recipe)
        } else {
            ActionID.info(store.selected)
        }
        let showsCatalogReward = !opensEnergy && recipe == nil && guideMessage == nil
            && !(selection.map { OrderRecipePopup.opensRecipe($0, store: store) } ?? false)
            && store.game.catalogCollection.hasPending
        if selection == nil, hint == .empty, guideMessage == nil, recipe == nil,
           pendingProducers == nil, !showsCatalogReward {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, maxHeight: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            BoundedButton(actionID: actionID, style: ClayPressStyle(depth: 0), action: {
                if opensEnergy {
                    openEnergy()
                } else if let recipe {
                    guard revision == store.restoreRevision,
                          guidance == .tidy || guidance == .empty, missingRecipe() == recipe else { return }
                    openOrderRecipe(.item(recipe))
                } else {
                    openInfo()
                }
            }) {
                if let guideMessage {
                    guidanceContent(guideMessage).padding(.horizontal, Theme.Inset.compact)
                } else if let recipe {
                    Text("\(recipe.name) 제작법")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(MergeConsoleFrame.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, Theme.Inset.panel)
                        .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
                        .contentShape(Rectangle())
                } else {
                    content(selection, hint: hint, opensEnergy: opensEnergy)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsCatalogReward { CatalogPendingDot().padding(4) }
            }
            .accessibilityHint(showsCatalogReward ? "도감에서 받을 보상이 있어요" : "")
            .accessibilityFocused(cooldownFocus, equals: .info)
        }
    }

    private func content(_ selection: Cell?, hint: BoardGuidance?, opensEnergy: Bool) -> some View {
        let summary = switch selection {
        case .item(let item):
            ("\(item.name) \(item.level)단계", itemMergeDetail(item))
        case .processed(let item):
            (item.displayName, item.machine.displayName)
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
            ("별가루 제분소 1단계", store.game.isMillUnlocked ? generatorDetail : "빛버섯 정원 완공 필요")
        case .special(let source):
            (source.name, specialDetail(source))
        case .energyBox(let box):
            ("에너지 상자 · \(box.remainingDrops)회", "탭해서 조각 꺼내기")
        case .energyPiece(let piece):
            ("에너지 +\(piece.amount)", energyPieceDetail(amount: piece.amount))
        default:
            ((hint ?? .empty).rawValue, "")
        }
        let pending = pendingProducers
        let title = pending != nil && isStandardGenerator(selection)
            ? summary.0 : visibleTitle(selection, title: summary.0, opensEnergy: opensEnergy)
        let details = [summary.0, spokenBoardDetail(summary.1, for: selection), pending?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ". ")
        let statusIcon: String? = opensEnergy ? "toy-planet-hud-bolt" : nil
        return HStack(spacing: Theme.Spacing.tight) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .lineLimit(pending != nil ? 1 : 2)
                if let pending {
                    Text(pending.visible)
                        .lineLimit(1)
                }
            }
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

            if let statusIcon {
                Image(decorative: statusIcon)
                    .resizable().scaledToFit()
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Theme.Inset.panel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(details)
        .accessibilityHint(opensEnergy ? "에너지 충전 열기"
                           : hint != nil ? "도감 열기" : "정보 열기")
        .foregroundStyle(MergeConsoleFrame.cream)
        .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private func spokenBoardDetail(_ detail: String, for cell: Cell?) -> String {
        guard let cell, let entry = HydroFarmStages.entry(of: cell),
              entry.line == .vegetable, entry.isMaxLevel else { return detail }
        return detail + ". 최고 단계예요"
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
        return "남은 \(source.totalRemaining)회"
    }

    private func visibleTitle(_ cell: Cell?, title: String, opensEnergy: Bool) -> String {
        if isStandardGenerator(cell), opensEnergy || store.game.board.emptyCount == 0 {
            return (opensEnergy ? BoardGuidance.energy : .boardFull).rawValue
        }
        if case .special(let source) = cell, source.kind != .starlightLens {
            return "\(source.name) · \(source.totalRemaining)회"
        }
        return title
    }

}

private extension Cell {
    var saleName: String {
        if case .item(let item) = self { return item.name }
        return saleDisplayName
    }

    var isProcessedSale: Bool {
        if case .processed = self { return true }
        return false
    }

    var saleStage: String {
        switch self {
        case .item(let item): return "\(item.level)단계"
        case .kitchen(let item): return item.production.map { "\($0.level)단계" } ?? "가공품"
        case .converted: return "가공 재료"
        default: return "가공품"
        }
    }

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

enum EnergyPanelNotice {
    static func transition(from before: Int, to after: Int) -> String? {
        if after > Energy.maximum && after > before {
            return "에너지 \(HUDBalanceFormat.energy(after - before))개를 받았어요."
        }
        if before >= Energy.maximum && after < Energy.maximum {
            return "에너지 \(HUDBalanceFormat.energy(before - after))개를 써서 자연 회복을 다시 시작했어요."
        }
        return nil
    }

    static func reset(previous: EnergyPurchaseQuote?, latest: EnergyPurchaseQuote?) -> String? {
        guard let previous, let latest, previous.nextReset != latest.nextReset else { return nil }
        return previous.cost != latest.cost
            ? "오전 5시에 가격이 바뀌었어요. 새 가격을 확인해 주세요."
            : "오전 5시가 지나 횟수가 갱신됐어요. 다시 확인해 주세요."
    }
}

struct EnergyPanel: View {
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: Focus?
    let store: GameStore
    let isCurrent: () -> Bool
    let onClose: () -> Void
    var compact = false
    var openingNotice: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsConvenience = false
    @State private var confirmation: ClayConfirmation<(status: EnergyRefillStatus, revision: Int)>?
    @State private var inputSuspended = false
    @State private var inputRevision = 0
    @State private var refillFocus: EnergyRefillSource?
    @State private var request: UUID?
    @State private var feedback: String?
    @State private var rewarded = false

    private enum Focus: Hashable { case panel, refill(EnergyRefillSource), confirmation }

    private enum ActionID: Hashable {
        case offer(EnergyRefillSource, cost: Int, usedToday: Int?, reset: Date?, remaining: Int)
        case cancelAd(UUID)
    }

    private var acceptsInput: Bool { !showsConvenience && !inputSuspended && scenePhase == .active && isCurrent() }

    var body: some View {
        Group {
            if let confirmation {
                confirmationContent(confirmation)
            } else {
                panelContent.task(id: acceptsInput) {
                    await Task.yield()
                    guard !Task.isCancelled, acceptsInput, confirmation == nil else { return }
                    if let source = refillFocus, isRefillEnabled(store.energyRefillStatus(source)) {
                        focus = .refill(source)
                    } else {
                        focus = .panel
                    }
                    refillFocus = nil
                }
            }
        }
        .foregroundStyle(ConsoleModalPlate.ink)
        .padding(.horizontal, confirmation == nil ? 12 : 20)
        .padding(.top, compact ? 4 : 10)
        .padding(.bottom, compact ? 12 : 20)
        .frame(maxWidth: confirmation == nil ? 404 : 340)
        .background { ConsoleModalPlate() }
        .padding(.horizontal, compact ? 15 : 18)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .fullScreenCover(isPresented: $showsConvenience) {
            ShopScreen(store: store, tab: .convenience)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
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
        .onAppear {
            if acceptsInput, let openingNotice {
                rewarded = true
                feedback = openingNotice
            }
        }
        .onChange(of: store.game.energy) { previous, latest in
            guard acceptsInput, request == nil, confirmation == nil,
                  !previous.isFull, latest.current == Energy.maximum,
                  previous.regenerated(now: store.now).isFull else { return }
            rewarded = true
            feedback = "자연 회복으로 \(Energy.maximum)에 도달했어요."
        }
        .onChange(of: store.energyRefillStatus(.darkMatter).quote) { previous, latest in
            guard acceptsInput, request == nil,
                  let message = EnergyPanelNotice.reset(previous: previous, latest: latest) else { return }
            if confirmation != nil { dismissConfirmation() }
            rewarded = false
            feedback = message
        }
        .onChange(of: store.energyRefillStatus(confirmation?.value.status.source ?? .darkMatter)) { _, latest in
            guard let confirmation, !matches(confirmation.value.status, latest) else { return }
            dismissConfirmation()
            showRefillBlock(latest, previous: confirmation.value.status)
        }
        .onChange(of: acceptsInput) { _, acceptsInput in
            if !acceptsInput { clearFeedback() }
        }
        .task(id: feedback) { [feedback] in
            guard let feedback, !Task.isCancelled, acceptsInput, self.feedback == feedback else { return }
            AccessibilityNotification.Announcement(feedback).post()
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled, self.feedback == feedback { clearFeedback() }
        }
    }

    private var panelContent: some View {
        return VStack(spacing: Theme.Spacing.small) {
            ConsoleModalTitle(title: "에너지", emblem: "topbar-energy",
                              closeLabel: "에너지 패널 닫기", headingSize: compact ? 22 : 26, close: close) { heading in
                heading
                    .accessibilityLabel("에너지 충전, 에너지 \(HUDBalanceFormat.energy(store.game.energy.current))")
                    .accessibilityFocused($focus, equals: .panel)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            ViewThatFits(in: .vertical) {
                options.fixedSize(horizontal: false, vertical: true)
                ScrollView { options }
            }
        }
    }

    private func confirmationContent(_ current: ClayConfirmation<(status: EnergyRefillStatus, revision: Int)>) -> some View {
        let status = current.value.status
        let balance = store.game.energy.current
        let sum = balance.addingReportingOverflow(status.amount)
        let reason = switch status.source {
        case .darkMatter: "다이아 \(status.cost)개 사용 · 오늘 \((status.quote?.usedToday ?? 0) + 1)번째"
        case .ad: "광고 시청 완료 후 지급"
        case .supply: "정기 보급 1회 사용"
        }
        return VStack(spacing: 14) {
            confirmationTitle(status.amount)
            VStack(spacing: 8) {
                Image(decorative: "MoonR4-energy").resizable().scaledToFit().frame(width: 70, height: 70)
                Text("\(HUDBalanceFormat.energy(balance)) → \(HUDBalanceFormat.energy(sum.overflow ? Int.max : sum.partialValue))")
                    .font(.title3.weight(.black)).lineLimit(1).minimumScaleFactor(0.55)
            }
            .padding(14).frame(maxWidth: .infinity)
            .background(Moonlight.feature, in: RoundedRectangle(cornerRadius: 16))
            Text(reason)
                .font(.subheadline.bold().monospacedDigit())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Moonlight.gold.opacity(0.48), in: RoundedRectangle(cornerRadius: 14))
            ClayConfirmationActions(
                id: current.id,
                cancelStyle: confirmationButtonStyle,
                confirmStyle: confirmationButtonStyle,
                isCurrent: { acceptsInput && confirmation?.id == current.id },
                cancel: dismissConfirmation,
                confirm: {
                    dismissConfirmation()
                    submit(status, revision: current.value.revision)
                }
            ) {
                confirmationButtonLabel("취소", cancel: true)
            } confirmLabel: {
                switch status.source {
                case .ad: confirmationButtonLabel("광고 보기", cancel: false)
                case .supply: confirmationButtonLabel("받기", cancel: false)
                case .darkMatter: confirmationButtonLabel("충전 · 다이아 −\(status.cost)", cancel: false)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .task(id: acceptsInput) {
            await Task.yield()
            guard !Task.isCancelled, acceptsInput, confirmation?.id == current.id else { return }
            focus = .confirmation
        }
    }

    private func confirmationTitle(_ amount: Int) -> some View {
        ConsoleModalTitle(title: "충전할까요?", emblem: "MoonR4-energy",
                          closeLabel: "충전 확인 닫기", close: dismissConfirmation) { title in
            title.accessibilityLabel("에너지 \(amount)개 충전 확인")
                .accessibilityFocused($focus, equals: .confirmation)
        }
    }

    private var confirmationButtonStyle: ClayActionStyle {
        ClayActionStyle(tone: .action, height: Theme.Touch.minimum,
                        insets: EdgeInsets(), surfaceTone: .custom(top: .clear, bottom: .clear),
                        labelFont: .subheadline, elevation: .low)
    }

    private func confirmationButtonLabel(_ title: String, cancel: Bool) -> some View {
        Text(title).font(Moonlight.action).foregroundStyle(Moonlight.ink)
            .lineLimit(1).minimumScaleFactor(0.62).padding(.horizontal, 4)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 55)
            .background {
                if cancel { MoonlightKey() }
                else { RoundedRectangle(cornerRadius: 14).fill(Moonlight.gold) }
            }
    }

    private var options: some View {
        let energy = store.game.energy
        return VStack(spacing: compact ? 7 : 12) {
            balance(energy)
            if let feedback {
                Text(feedback)
                    .font(.footnote.bold().monospacedDigit())
                    .foregroundStyle(rewarded ? ConsoleModalPlate.ink : Color(red: 0.6, green: 0.12, blue: 0.09))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(rewarded ? Color(red: 1, green: 0.93, blue: 0.77) : Color.red.opacity(0.1),
                                in: RoundedRectangle(cornerRadius: 12))
            }
            option(store.energyRefillStatus(.darkMatter))
            boxOffer
            option(store.energyRefillStatus(.ad))
            option(store.energyRefillStatus(.supply))
            Text("매일 오전 \(StationProgress.resetHour)시에 횟수와 가격이 갱신돼요.")
                .foregroundStyle(ConsoleModalPlate.ink)
                .font(.footnote.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
    }

    private func balance(_ energy: Energy) -> some View {
        VStack(spacing: compact ? 4 : 8) {
            HStack(spacing: 10) {
                EnergyIcon(size: compact ? 42 : 50).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("보유 에너지").font(.footnote.bold())
                    Text(HUDBalanceFormat.energy(energy.current))
                        .font(.system(size: compact ? 26 : 32, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.39, green: 0.22, blue: 0.15))
                        .lineLimit(1).minimumScaleFactor(0.48)
                        .frame(maxWidth: .infinity, minHeight: compact ? 32 : 39, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            if let next = energy.timeUntilNext(now: store.now) {
                Text("다음 자연 회복 \(stationEnergyTime(next)) · \(Energy.maximum)까지 \(stationEnergyTime(energy.timeUntilFull(now: store.now)))")
            } else {
                Text("\(Energy.maximum)부터 자연 회복만 멈춰요. 보상은 계속 받아요.")
            }
        }
        .font(.footnote.bold().monospacedDigit())
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 8 : 14)
        .frame(minHeight: compact ? 92 : 124)
        .background(LinearGradient(colors: [Color(red: 1, green: 0.98, blue: 0.91), Color(red: 1, green: 0.9, blue: 0.72)],
                                   startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
    }

    private var boxOffer: some View {
        let quote = store.energyBoxQuote
        let reason = quote.block.map { $0 == .boardFull ? "판에 빈칸 필요" : message($0, .darkMatter) }
        let detail = ["오늘 \(quote.usedToday)회", reason].compactMap { $0 }.joined(separator: " · ")
        return Button(action: {
            guard acceptsInput, confirmation == nil, request == nil, store.pendingEnergyRefill == nil else { return }
            showsConvenience = true
        }) {
            offerLabel("에너지 상자", asset: "toy-planet-energy-crate") {
                offerAction("상점", enabled: true)
            } detail: {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    diamondPrice(quote.cost, secondary: true)
                    Text("· \(detail)")
                        .font(.footnote.bold().monospacedDigit())
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, compact ? 4 : 6)
            .frame(minHeight: compact ? 56 : 72)
            .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(ClayPressStyle())
        .disabled(request != nil || store.pendingEnergyRefill != nil)
        .accessibilityHint("상점 편의 탭 열기")
    }

    private func diamondPrice(_ cost: Int, secondary: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Image(decorative: "toy-planet-hud-darkmatter").resizable().scaledToFit()
                .frame(width: secondary ? 12 : 16, height: secondary ? 12 : 16)
                .accessibilityHidden(true)
            Text("\(cost)개")
                .font(.footnote.weight(secondary ? .medium : .bold).monospacedDigit())
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("다이아 \(cost)개")
    }

    private func offerAction(_ title: String, enabled: Bool) -> some View {
        Text(title).font(.subheadline.weight(.heavy))
            .lineLimit(1).minimumScaleFactor(0.65)
            .frame(minWidth: 66, minHeight: 44)
            .background { ClaySurface(radius: 12, tone: enabled ? .gold : .locked) }
    }

    private func offerLabel<Value: View, Detail: View>(_ title: String, asset: String?,
                                                       @ViewBuilder value: () -> Value,
                                                       @ViewBuilder detail: () -> Detail) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 7))
        return layout {
            Group {
                if let asset {
                    Image(decorative: asset).resizable().scaledToFit()
                } else {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(ConsoleModalPlate.navy)
                }
            }
            .frame(width: compact ? 34 : 40, height: compact ? 34 : 40)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline.weight(.black).monospacedDigit())
                    .lineLimit(2).minimumScaleFactor(0.74)
                detail()
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        let enabled = isRefillEnabled(status)
        let actionID = pending.map(ActionID.cancelAd)
            ?? .offer(source, cost: status.cost, usedToday: status.quote?.usedToday,
                      reset: status.quote?.nextReset, remaining: status.remaining)
        let remaining = if source == .darkMatter {
            "보유 다이아 \(store.game.station.darkMatter.formatted())"
        } else {
            "오늘 \(status.remaining)회 남음"
        }
        let reason = if waiting {
            "보상 대기 중 · 취소"
        } else if let block = status.block {
            message(block, source)
        } else {
            enabled ? nil : message(.inProgress, source)
        }
        let subtitle = [remaining, reason].compactMap { $0 }.joined(separator: " · ")
        let label = switch source {
        case .darkMatter: "즉시 충전 +\(status.amount)"
        case .ad: "선택 광고 +\(status.amount)"
        case .supply: "정기 보급 +\(status.amount)"
        }
        let asset: String? = switch source {
        case .darkMatter: "MoonR4-gem"
        case .ad: "clay-gift"
        case .supply: "bonus-capsule-s"
        }
        let value = source == .darkMatter ? "다이아 \(status.cost)개" : "\(status.remaining)/\(source.dailyLimit)회"
        let style = ClayActionStyle(tone: .action, height: compact ? 56 : 72, radius: 12,
                                    insets: EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8),
                                    alignment: .leading,
                                    surfaceTone: .custom(top: ToyPlanetPanels.lavender, bottom: ToyPlanetPanels.lavender),
                                    disabledTone: .custom(top: ToyPlanetPanels.lavender,
                                                          bottom: ToyPlanetPanels.lavender),
                                    labelFont: .subheadline, labelColor: ConsoleModalPlate.ink,
                                    disabledLabelColor: ConsoleModalPlate.ink,
                                    elevation: .low, disabledElevation: .low)
        let button = BoundedClayAction(actionID: actionID, style: style, isCurrent: {
            acceptsInput && confirmation == nil && optionIsCurrent(status, pending: pending)
        }) {
            if pending != nil {
                cancel()
            } else {
                confirmation = ClayConfirmation(value: (status: status, revision: store.restoreRevision))
            }
        } label: {
            offerLabel(label, asset: asset) {
                if source == .darkMatter {
                    diamondPrice(status.cost)
                        .frame(minWidth: 66, minHeight: 44)
                        .background { ClaySurface(radius: 12, tone: enabled ? .gold : .locked) }
                } else {
                    offerAction(waiting ? "취소" : (source == .ad ? "시청" : "충전"), enabled: enabled || waiting)
                }
            } detail: {
                Text(subtitle)
                    .font(.footnote.bold().monospacedDigit())
                    .multilineTextAlignment(.leading)
            }
        }
        .disabled(!enabled && !waiting)
        .accessibilityLabel(source == .darkMatter
            ? "\(title), 에너지 +\(status.amount), \(subtitle)"
            : "\(title), 에너지 +\(status.amount), 오늘 \(value) 남음. \(reason ?? "")")
        return button.accessibilityFocused($focus, equals: .refill(source))
    }

    private func isRefillEnabled(_ status: EnergyRefillStatus) -> Bool {
        status.isAvailable && request == nil && store.pendingEnergyRefill == nil
    }

    private func optionIsCurrent(_ status: EnergyRefillStatus, pending: UUID?) -> Bool {
        if let pending {
            return store.pendingEnergyRefill == status.source && store.pendingRefillID == pending
        }
        return request == nil && store.pendingEnergyRefill == nil
            && status.isAvailable && store.energyRefillStatus(status.source) == status
    }

    private func matches(_ status: EnergyRefillStatus, _ latest: EnergyRefillStatus) -> Bool {
        latest.isAvailable && latest == status
    }

    private func clearFeedback() {
        feedback = nil
        rewarded = false
    }

    private func showRefillBlock(_ latest: EnergyRefillStatus, previous: EnergyRefillStatus) {
        guard acceptsInput else { return }
        rewarded = false
        feedback = EnergyPanelNotice.reset(previous: previous.quote, latest: latest.quote)
            ?? message(latest.block ?? .costChanged, latest.source)
    }

    private func dismissConfirmation() {
        refillFocus = confirmation?.value.status.source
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

    private func submit(_ status: EnergyRefillStatus, revision restoreRevision: Int) {
        guard acceptsInput, request == nil, store.pendingEnergyRefill == nil else { return }
        let source = status.source
        let id = UUID()
        request = id
        let revision = inputRevision
        Task { @MainActor in
            guard request == id, store.restoreRevision == restoreRevision else { return }
            guard acceptsInput, inputRevision == revision, store.pendingEnergyRefill == nil else {
                request = nil
                return
            }
            let latest = store.energyRefillStatus(source)
            guard matches(status, latest) else {
                request = nil
                showRefillBlock(latest, previous: status)
                return
            }
            clearFeedback()
            let result = await store.refillEnergy(source, quote: status.quote, revision: restoreRevision)
            guard request == id, store.restoreRevision == restoreRevision else { return }
            request = nil
            guard acceptsInput else { return }
            switch result {
            case .success(let receipt):
                rewarded = true
                feedback = "에너지 +\(receipt.amount) · 현재 \(HUDBalanceFormat.energy(receipt.energyAfter))"
            case .failure(let block):
                feedback = message(block, source)
            }
        }
    }

    private func cancel() {
        request = nil
        store.cancelEnergyRefill()
        rewarded = false
        feedback = message(.cancelled, .ad)
    }

    private func close() {
        guard acceptsInput else { return }
        request = nil
        onClose()
    }

    private func message(_ block: EnergyRefillBlock, _ source: EnergyRefillSource) -> String {
        switch block {
        case .energyTooHigh: "에너지를 지급할 수 없어요"
        case .limitReached: "오늘 횟수 소진"
        case .notEnoughDarkMatter: "다이아 부족"
        case .costChanged: "가격이 변경됐어요"
        case .adUnavailable: "광고 보상 미연동"
        case .notEligible: "보급 자격 미확인"
        case .inProgress: "충전 진행 중"
        case .cancelled: source == .ad ? "광고가 중단됐어요. 남은 횟수는 그대로예요." : "충전 취소"
        case .duplicateReward: "이미 받은 광고 보상"
        case .boardFull: "보드에 빈칸이 필요해요"
        }
    }
}

// MARK: - O9 새 아이템 발견

private struct DiscoveryBoardBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let bounds = nextValue() { value = bounds }
    }
}

private struct DiscoveryBannerLayout: Layout {
    let result: CGRect?
    let topLimit: CGFloat
    let bottomLimit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let banner = subviews.first else { return }
        let bannerProposal = ProposedViewSize(width: bounds.width, height: nil)
        let size = banner.sizeThatFits(bannerProposal)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let face = CGRect(x: (bounds.width - size.width) / 2 + Theme.Inset.small,
                          y: (bounds.height - size.height) / 2,
                          width: size.width - 2 * Theme.Inset.small, height: size.height)
        let offset = verticalOffset(for: face)
        banner.place(at: CGPoint(x: center.x, y: center.y + offset), anchor: .center, proposal: bannerProposal)
    }

    private func verticalOffset(for face: CGRect) -> CGFloat {
        // Reserve the visible shadow as well as the surface and keep relocated banners out of the controls.
        let shadowTop: CGFloat = 8
        let shadowBottom: CGFloat = 18
        let shadowSide: CGFloat = 12
        let clearance: CGFloat = 2
        let footprint = CGRect(x: face.minX - shadowSide, y: face.minY - shadowTop,
                               width: face.width + shadowSide * 2, height: face.height + shadowTop + shadowBottom)
        guard let result, footprint.intersects(result) else { return 0 }

        let up = result.minY - clearance - footprint.maxY
        if footprint.minY + up >= topLimit { return up }
        let down = result.maxY + clearance - footprint.minY
        if footprint.maxY + down <= bottomLimit { return down }
        return 0
    }
}

private struct DiscoveryBanner: View {
    let notice: GameStore.DiscoveryNotice

    static func presentedNotice(_ notice: GameStore.DiscoveryNotice?, obscured: Bool,
                                toast: String?) -> GameStore.DiscoveryNotice? {
        obscured || toast != nil ? nil : notice
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.medium) {
            ItemArt(name: notice.artKey).frame(width: 46, height: 46)
                .background(ToyPlanetPanels.lavender, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("도감에 추가!").font(Theme.Typography.captionSmall)
                Text(notice.name).font(Theme.Typography.detailHeading)
            }
            Spacer(minLength: 8)
            if let level = notice.level {
                Text("Lv\(level)").font(.system(size: 12, weight: .heavy, design: .rounded))
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(ToyPlanetPanels.lavender, in: Capsule())
            }
        }
        .padding(.horizontal, Theme.Inset.card)
        .padding(.vertical, Theme.Inset.small)
        .frame(maxWidth: 320)
        .foregroundStyle(ToyPlanetSurface.ink)
        .background { ClaySurface(radius: 18) }
        .shadow(color: ToyPlanetSurface.ink.opacity(0.23), radius: 8, y: 4)
        .accessibilityHidden(true)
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
        HStack(spacing: Theme.Spacing.medium) {
            if hintVisible {
                let hint = scraps == 0 ? "고철을 모두 치웠어요!" : "고철 옆에서 합치면 칸이 열려요"
                Button {
                    hintVisible = false
                } label: {
                    HStack(spacing: Theme.Spacing.compact) {
                        BiboPortrait().frame(width: 36, height: 36).accessibilityHidden(true)
                        Text(hint).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                        ClayCloseGlyph()
                    }
                    .frame(minHeight: Theme.Touch.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle(depth: 0))
                .accessibilityLabel("비보: \(hint)")
                .accessibilityHint("탭하여 닫기")
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            } else {
                Text("오빗 7호").font(.system(.headline, weight: .bold).monospacedDigit())
            }
            Spacer(minLength: 0)
            Image("cell-scrap").resizable().frame(width: 30, height: 30)
                .accessibilityHidden(true)
            Text("\(scraps)").font(.headline.monospacedDigit())
                .contentTransition(.numericText())
                .accessibilityLabel("남은 고철 \(scraps)개")
        }
        .padding(.horizontal, Theme.Inset.small)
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

extension View {
    // Keep only the artwork under a translucent cover. Apply at the control,
    // never around its sheet presenter or its navigation state.
    @ViewBuilder func stationDecoration(_ covered: Bool) -> some View {
        if covered {
            self.accessibilityRepresentation { EmptyView() }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        } else {
            self
        }
    }
}
