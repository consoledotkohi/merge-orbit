import SwiftUI
import UIKit
import MergeOrbitCore

private enum EnergyReturnFocus: Hashable { case hud, summary, title }

private struct EnergyFocusReturn: Equatable {
    let session: UUID
    let revision: Int
    let origin: EnergyReturnFocus?

    func target(summaryVisible: Bool, hudVisible: Bool, titleVisible: Bool) -> EnergyReturnFocus? {
        if origin == .hud, hudVisible { return .hud }
        if summaryVisible { return .summary }
        if hudVisible { return .hud }
        return titleVisible ? .title : nil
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

enum CooldownFocus: Hashable { case info, overlay, confirmation, sale, saleConfirmation, energyHUD, energyTitle }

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
    @State private var energyOrigin: EnergyReturnFocus?
    @State private var energyFocusReturn: EnergyFocusReturn?
    @State private var showsCredits = false
    @State private var cooldownConfirmation: ClayConfirmation<CooldownSkipQuote>?
    @State private var saleConfirmation: SaleConfirmation?
    @State private var lastSaleTap: (point: CGPoint, expires: ContinuousClock.Instant)?
    @GestureState private var isSaleConfirmPressed = false
    private let store: GameStore
    @State private var boardFrame = CGRect.zero
    @State private var guideInfoFrame = CGRect.zero
    @State private var guideSkippedRevision: Int?
    @State private var firstGuideFocusReturn: FirstGuideFocusReturn?
    @State private var boardInputGeneration = UUID()
    @State private var receipt: Receipt?
    @State private var memoryRevision: Int?
    @State private var recalledRevision: Int?
    @State private var creditsCenter: CGPoint?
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
    @State private var isRecipeOpen = false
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

    var body: some View {
        GeometryReader { proxy in
            let goal = FirstLight.goal(in: store.game, displayedCredits: displayedCredits)
            let layout = StationLayout(size: proxy.size, displayScale: displayScale,
                                       safeBottom: proxy.safeAreaInsets.bottom, goal: goal)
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
        .opacity(hidesBoardForVillageRestore ? 0 : 1)
        .allowsHitTesting(!blocksBoardForRestorePresentation)
        .accessibilityHidden(blocksBoardForRestorePresentation)
        .onChange(of: canInspectCredits) { _, available in
            if !available { showsCredits = false }
        }
        // 모달·비활성·이탈 중에는 더블 터치 첫 탭 기록을 이어 가지 않는다.
        .onChange(of: boardInputPaused) { _, paused in
            if paused {
                revealedDockingOrder = nil
                firstGuideFocusReturn = nil
                memoryRevision = nil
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
            memoryRevision = nil
            recalledRevision = nil
            receipt = nil
            batchBonus = nil
            cooldownConfirmation = nil
            saleConfirmation = nil
            lastSaleTap = nil
            showsCredits = false
            dockingOrder = nil
            revealedDockingOrder = nil
            dragLocation = nil
            isRecipeOpen = false
            orderModalOpen = false
            orderHeadingFocused = false
            energyFocusReturn = nil
            energyOrigin = nil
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
            invalidateStarlightFocus()
            storageOriginRevision = nil
            firstGuideFocusReturn = nil
            memoryRevision = nil
            invalidateBoardInput()
        }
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
            OrderNavigationButton(asset: "toy-planet-village", label: "마을", side: side,
                                  badge: available > 0 ? available : nil,
                                  highlighted: BoardGuidance.next(store.game, now: store.now).village) {
                openVillage()
            }
        }
        .padding(.top, OrderCounterLayout.headroom)
    }

    private var firstSteps: String? {
        let game = store.game
        if game.board.emptyCount == 0 { return BoardGuidance.space(game, now: store.now).message }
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
        let orders = game.displayOrders
        if let ready = orders.first(where: { $0.isReady(on: game.board) }) {
            return "\(ready.guestName)의 체크를 눌러 납품하고 금화를 받아요."
        }
        let ore = game.board.count(of: Item(chain: .miner, level: 2))
        let rocks = game.board.count(of: Item(chain: .miner, level: 1))
        if ore >= 2 && orders.contains(where: { $0.id == 2 }) {
            return "철광석 두 개를 겹쳐 금속판을 만들어요."
        }
        if orders.contains(where: FirstLight.isOreRequest) {
            if let step = FirstBoardStep.next(in: game) { return instruction(for: step) }
            if game.energy.current < game.multiplier.energyCost {
                return "에너지가 부족해요. 회복 후 채굴해요."
            }
            return "채굴기를 눌러 돌조각을 꺼내요."
        }
        if rocks >= 2 { return "돌조각을 다른 돌조각 위로 끌어요." }
        if orders.contains(where: { $0.id == 2 }) {
            return "철광석 두 개를 합치면 금속판! 주문 그림을 누르면 제작법이 열려요."
        }
        return "수경 농장에서 씨앗을 꺼내 합쳐요. 주문 그림을 눌러 제작법을 확인해요."
    }

    private func gateLabel(_ line: FirstLight.GateProgress.Line) -> some View {
        // Measure each candidate at its natural width. Only the last resort may shrink.
        ViewThatFits(in: .horizontal) {
            Text(line.preferred).fixedSize(horizontal: true, vertical: false)
            Text(line.shorter).fixedSize(horizontal: true, vertical: false)
            Text(line.narrow).fixedSize(horizontal: true, vertical: false)
            Text(line.fallback).minimumScaleFactor(0.75)
        }
        .font(.jua(.footnote))
        .lineLimit(1)
    }

    @ViewBuilder
    private func goalRow(_ layout: StationLayout, revision: Int) -> some View {
        if let goal = layout.goal {
            // Reserve space even during settlement so the receipt and drag coordinates stay fixed.
            let discovery = receipt == nil && !store.isEnergyPanelOpen
                ? store.discoveryBanner : nil
            let memory = memoryRevision == revision
            let detail = memory ? FirstLight.memory : discovery.map { "도감에 추가 · \($0.name) Lv\($0.level)" }
            VStack(spacing: 1) {
                if let gate = FirstLight.GateProgress(in: store.game, displayedCredits: displayedCredits) {
                    let singleRow = layout.goalHeight < 40
                    gateLabel(gate.line(memory: singleRow && memory, discovery: singleRow ? discovery : nil))
                    if !singleRow, let detail {
                        Text(detail).font(.jua(.footnote)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                } else {
                    VStack(spacing: 1) {
                        if layout.goalHeight < 40, let discovery,
                           let shortGoal = FirstLight.goal(in: store.game, displayedCredits: displayedCredits, compact: true) {
                            Text("\(shortGoal) · 도감 +\(discovery.name) Lv\(discovery.level)").font(.caption.bold())
                        } else {
                            Text(goal).font(.jua(.footnote))
                            if let detail { Text(detail).font(.caption.bold()) }
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .padding(.horizontal, 5)
            .frame(width: layout.width, height: layout.goalHeight)
            .background(ToyPlanetSurface.cream, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(memory ? goal : [goal, detail].compactMap { $0 }.joined(separator: ". "))
            .accessibilityFocused($cooldownFocus, equals: .energyTitle)
            .task(id: memoryRevision) {
                guard memoryRevision == revision else { return }
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, store.restoreRevision == revision else { return }
                memoryRevision = nil
            }
        }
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

    private func guidanceDim(_ step: FirstBoardStep, layout: StationLayout) -> some View {
        let grid = BoardGrid(origin: boardFrame.origin, side: layout.cellSide, displayScale: displayScale)
        return ModalBackdrop()
            .mask {
                GeometryReader { geometry in
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: geometry.size))
                        for position in [step.source, step.target].compactMap({ $0 }) {
                            path.addRect(grid.touchBounds(at: position))
                        }
                        if layout.goalHeight > 0 {
                            path.addRect(CGRect(x: 0, y: StationLayout.minimumTouch,
                                                width: layout.width, height: layout.goalHeight))
                        }
                        path.addRect(CGRect(x: 0, y: 0, width: StationLayout.minimumTouch, height: StationLayout.minimumTouch))
                        path.addRect(guideInfoFrame)
                    }
                    .fill(style: FillStyle(eoFill: true))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func station(_ layout: StationLayout) -> some View {
        let revision = store.restoreRevision
        let energySession = self.energySession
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
        let controls = VStack(spacing: 0) {
            StationHUD(store: store, width: layout.width, spacing: layout.controlGap, showsMultiplier: true,
                       profileOnly: step != nil, profileFocus: $profileFocused,
                       onProfile: {
                           guard revision == store.restoreRevision, !boardInputPaused else { return }
                           profileFocused = false
                           openStationPage(.profile)
                       },
                       onEnergy: { openEnergy(from: .hud) },
                       onMatter: { openShop(from: .diamonds) },
                       isNavigationCurrent: {
                           page == nil && store.cooldownPosition == nil
                               && cooldownConfirmation == nil
                               && saleConfirmation == nil
                       },
                       creditsOverride: displayedCredits,
                       onCreditsCenterChange: { creditsCenter = $0 },
                       onCredits: {
                           invalidateStarlightFocus()
                           showsCredits = true
                       },
                       isCreditsCurrent: { canInspectCredits && !showsCredits },
                       creditsFocus: $creditsFocus, energyReturnFocus: $cooldownFocus,
                       shopEntryFocus: $shopEntryFocus)
                .id(revision)
                .frame(width: layout.width, height: StationLayout.minimumTouch)
            if layout.goal != nil {
                goalRow(layout, revision: revision)
            } else {
                Color.clear.frame(height: layout.goalHeight)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .top, spacing: layout.controlGap) {
                orderNavigation(layout)
                ZStack {
                    OrderStrip(store: store, panelHeight: layout.navigationSide, orderToReveal: dockingOrderBinding,
                               promotionSuspended: step != nil || dragLocation != nil || showsCredits || !canInspectCredits,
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
            .frame(width: layout.width)
            .allowsHitTesting(step == nil)
            .accessibilityHidden(step != nil)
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
                      canUseProcessingControls: {
                          revision == store.restoreRevision && !boardInputPaused
                              && dragLocation == nil && focusedStep(layout) == nil
                      },
                      focusGuide: step != nil,
                      guideMessage: boardInputPaused || (step == nil && store.selected != nil) ? nil
                          : step.map(instruction(for:)) ?? firstSteps,
                      skipGuide: skipGuide, guideInfoFrame: $guideInfoFrame,
                      cooldownFocus: $cooldownFocus, openCooldownConfirmation: openCooldownConfirmation,
                      openSaleConfirmation: openSaleConfirmation,
                      openEnergy: { openEnergy(from: .summary) },
                      onRecipeVisibility: { visible in
                          guard revision == store.restoreRevision else { return }
                          if visible { invalidateStarlightFocus() }
                          isRecipeOpen = visible
                      })
                .id(revision)
                .frame(width: layout.width, height: layout.footerHeight)
                .padding(.top, layout.footerGap)
        }
        let guidedControls = controls.overlay {
            if let step { guidanceDim(step, layout: layout) }
        }
        .onChange(of: step) { _, next in
            if next != nil { firstGuideFocusReturn = nil }
            invalidateBoardInput()
        }
        .onChange(of: boardFrame) { invalidateBoardInput() }
        .onChange(of: guideInfoFrame) { invalidateBoardInput() }
        .overlay {
            if let receipt, !reduced {
                RewardFlight(receipt: receipt, creditsCenter: creditsCenter ?? receipt.guest)
                    .id(receipt.delivery.order.id)
                    .mask {
                        VStack(spacing: 0) {
                            Color.white.frame(height: StationLayout.minimumTouch)
                            Color.clear.frame(height: layout.goalHeight)
                            Color.white
                        }
                    }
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
        .overlay(alignment: .top) {
            ZStack {
                if layout.goal == nil, let item = store.discoveryBanner, !store.isEnergyPanelOpen {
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
                    EnergyPanel(store: store, isCurrent: {
                        isEnergyPanelCurrent(session: energySession, revision: revision)
                    }, onClose: {
                        closeEnergy(session: energySession, revision: revision)
                    })
                        .id(energySession)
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
        return stationWithSheets.overlay {
            if let position = store.cooldownPosition {
                CooldownOverlay(store: store, position: position, focus: $cooldownFocus,
                                openConfirmation: openCooldownConfirmation) { store.cooldownPosition = nil }
                    .transition(.opacity)
            }
        }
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

    private var stationAffinityPresentation: GameStore.AffinityPresentation? {
        guard page == nil, !showsCredits, !store.isStorageOpen, starlightPresentation == nil,
              store.starlightLensPosition == nil, store.cutscene == nil, !isRecipeOpen, !orderModalOpen else { return nil }
        return store.affinityPresentation(at: .board)
    }

    private var canReturnAffinityFocus: Bool {
        !boardInputPaused && store.playLocation == .board && starlightPresentation == nil
            && UIApplication.shared.applicationState == .active
    }

    private var acceptsCooldownInput: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active
            && page == nil && !store.isEnergyPanelOpen && !store.isStorageOpen
            && store.starlightLensPosition == nil && store.cutscene == nil
            && store.levelUp == nil && store.affinityNotice == nil
    }

    private var energyFocusObscured: Bool {
        scenePhase != .active || showsCredits || page != nil || store.isStorageOpen
            || store.starlightLensPosition != nil || store.cooldownPosition != nil || store.cutscene != nil
            || store.levelUp != nil || store.affinityNotice != nil || cooldownConfirmation != nil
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
        switch request.target(summaryVisible: !guideActive, hudVisible: !guideActive,
                              titleVisible: layout.goal != nil) {
        case .summary: cooldownFocus = .info
        case .hud: cooldownFocus = .energyHUD
        case .title: cooldownFocus = .energyTitle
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
        let hasGoal = FirstLight.goal(in: store.game, displayedCredits: displayedCredits) != nil
        cooldownFocus = hasGoal ? .energyTitle : .info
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

    private var boardObscured: Bool {
        awaitsRestoredLocation || scenePhase != .active || showsCredits
            || page != nil || store.isEnergyPanelOpen || store.isStorageOpen
            || store.cooldownPosition != nil || store.cutscene != nil
            || store.levelUp != nil || store.affinityNotice != nil
            || receipt != nil || batchBonus != nil || cooldownConfirmation != nil || saleConfirmation != nil
            || isRecipeOpen || orderModalOpen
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
            VStack(spacing: Theme.Spacing.small) {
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

    private var visibleSaleConfirmation: SaleConfirmation? {
        guard let confirmation = saleConfirmation, acceptsSaleInput,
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
        guard visibleSaleConfirmation?.id == confirmation.id else { return }
        saleConfirmation = nil
        if store.sellSelected(confirmation.value) {
            lastSaleTap = point.map { ($0, ContinuousClock.now.advanced(by: .milliseconds(350))) }
            cooldownFocus = .info
            AccessibilityNotification.Announcement("판매 완료, 금화 \(confirmation.value.price)개 획득").post()
        }
    }

    private func saleConfirmationCard(_ confirmation: SaleConfirmation) -> some View {
        let quote = confirmation.value
        return OverlayCard(dismiss: nil) {
            VStack(spacing: Theme.Spacing.small) {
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
            HStack(spacing: 9) {
                BoundedClayAction(actionID: confirmation.id, style: ClayActionStyle(tone: .grey),
                                  isCurrent: { visibleSaleConfirmation?.id == confirmation.id },
                                  action: dismissSaleConfirmation) {
                    Text("취소")
                }
                .keyboardShortcut(.cancelAction)

                Button("판매") { confirmSale(confirmation) }
                    .buttonStyle(ClayActionStyle(tone: .action, pointerPressed: isSaleConfirmPressed))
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
        if let bonus = delivery.completedOrderBatch { batchBonus = bonus }
        guard !delivery.leveledUp else { return }
        var summary = delivery.orderAccessibilitySummary
        let revision = store.restoreRevision
        if recalledRevision != revision, FirstLight.recallsGrandmother(delivery.order, after: store.game) {
            recalledRevision = revision
            if scenePhase == .active, page == nil {
                memoryRevision = revision
                summary += ". " + FirstLight.memory
            }
        }
        AccessibilityNotification.Announcement(summary).post()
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

/// Reserve reachable controls, then give the proposed space to the largest square-cell board.
struct StationLayout {
    static let minimumTouch = Theme.Touch.minimum
    static let edgeInset: CGFloat = 2
    static let footerControlGap = Theme.Spacing.small

    let width: CGFloat
    let boardWidth: CGFloat
    let cellSide: CGFloat
    let boardHeight: CGFloat
    let navigationSide: CGFloat
    let goal: String?
    let goalHeight: CGFloat
    let footerHeight: CGFloat
    let infoHeight: CGFloat
    let rowGap: CGFloat
    let boardGap: CGFloat
    let footerGap: CGFloat
    let bottomInset: CGFloat
    let needsScroll: Bool
    let origin: CGPoint

    var compact: Bool { cellSide < 52 }
    var orderHeight: CGFloat { navigationSide + OrderCounterLayout.headroom }
    var height: CGFloat {
        Self.minimumTouch + goalHeight + rowGap + orderHeight + boardGap + boardHeight + footerGap + footerHeight
    }
    var controlGap: CGFloat { 4 }
    var actionSide: CGFloat { infoHeight }

    init(size: CGSize, displayScale: CGFloat, safeBottom: CGFloat, goal: String?) {
        self.goal = goal
        let scale = max(1, displayScale)
        func pixels(_ value: CGFloat) -> CGFloat { floor(value * scale) / scale }

        // Size the original 7 × 9 board before budgeting any of the redesigned controls.
        // Reserve the old goal line in the sizing formula even after that goal goes away.
        let legacyGoal: CGFloat = size.height < 680 ? 19 : 40
        let legacyBottom = max(0, 7.5 - safeBottom)
        let legacyWidth = min(480, max(0, size.width - 22))
        let rim = 2 * BoardGrid.rim
        let legacyControlHeight = legacyGoal + 2 * Self.minimumTouch + 45 + 6 + 8 + 9 + Self.edgeInset
        let room = size.height - legacyControlHeight - legacyBottom - rim
        let rows = CGFloat(BoardLayout.rows)
        let gridGaps = BoardGrid.gap(displayScale: scale) * (rows - 1)
        let fitting = min(
            BoardGrid.fittingSide(in: CGSize(width: legacyWidth - rim, height: room - Self.minimumTouch),
                                  displayScale: scale),
            pixels((room - gridGaps) / (rows + 1))
        )
        let minimum = BoardGrid.fittingSide(
            in: CGSize(width: min(282, legacyWidth) - rim, height: .greatestFiniteMagnitude),
            displayScale: scale
        )
        let side = max(fitting, minimum)
        let board = BoardGrid(side: side, displayScale: scale).size
        let boardH = board.height + rim
        let stationWidth = board.width + rim

        // On the shortest display the controls give back space to the fixed board.
        let tight = size.height < 600
        let goalLine: CGFloat = size.height < 680 ? 19 : 32
        let info: CGFloat = size.width < 375 ? 44 : (size.height < 720 ? 50 : 60)
        let footer = info + (tight ? 4 : 6)
        let bottom = max(0, (tight ? 2 : (size.height < 680 ? 6 : 8)) - safeBottom)
        let minimumGap: CGFloat = tight ? 3 : 4
        let minimumFooterGap: CGFloat = tight ? 3 : 7
        let desiredPanel = min(89, max(75, 75 + (size.width - 390) * 14 / 50))
        let otherHeight = Self.minimumTouch + goalLine + OrderCounterLayout.headroom + footer + boardH
        let roomForPanel = size.height - otherHeight - 2 * minimumGap - minimumFooterGap - Self.edgeInset - bottom
        let panel = pixels(max(Self.minimumTouch, min(desiredPanel, roomForPanel)))
        let spare = max(0, roomForPanel - panel)
        let gap = pixels(spare / 3)
        let topGap = minimumGap + gap
        let middleGap = minimumGap + gap
        let bottomGap = minimumFooterGap + gap
        let total = otherHeight + panel + topGap + middleGap + bottomGap

        width = stationWidth
        boardWidth = board.width + rim
        cellSide = side
        boardHeight = boardH
        navigationSide = panel
        goalHeight = goalLine
        infoHeight = info
        footerHeight = footer
        rowGap = topGap
        boardGap = middleGap
        footerGap = bottomGap
        bottomInset = bottom
        needsScroll = total + bottom + Self.edgeInset > size.height + 0.0001
        origin = CGPoint(x: pixels(max(0, (size.width - stationWidth) / 2)),
                         y: pixels(max(Self.edgeInset, size.height - total - bottom)))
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
    let isStorageHighlighted: Bool
    let storageEntryFocused: AccessibilityFocusState<Bool>.Binding
    let onStorageOpen: () -> Void
    let canSort: () -> Bool
    let sortBoard: () -> Void
    let canUseProcessingControls: () -> Bool
    let focusGuide: Bool
    let guideMessage: String?
    let skipGuide: () -> Void
    @Binding var guideInfoFrame: CGRect
    let cooldownFocus: AccessibilityFocusState<CooldownFocus?>.Binding
    let openCooldownConfirmation: (CooldownSkipQuote) -> Void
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
            storage.frame(width: side, height: side)
                .allowsHitTesting(!focusGuide)
                .accessibilityHidden(focusGuide)
            info
                .frame(maxWidth: .infinity)
                .frame(height: layout.infoHeight)
                .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 19))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("station")) } action: {
                    guideInfoFrame = $0
                }
            tidy.frame(width: side, height: side)
                .allowsHitTesting(!focusGuide)
                .accessibilityHidden(focusGuide)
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
        return shortcut(.storage, asset: "toy-planet-storage", tone: .mint,
                        badge: "\(count)/\(capacity)", highlighted: isStorageHighlighted) {
            if !store.isStorageOpen { onStorageOpen() }
            store.isStorageOpen.toggle()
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
        shortcut(.tidy, asset: "toy-planet-tidy", tone: .gold, isCurrent: canSort, action: sortBoard)
    }

    private func shortcut(_ kind: ToyPlanetButton.Kind, asset: String, tone: ClaySurface.Tone,
                          badge: String? = nil, highlighted: Bool = false,
                          isCurrent: @escaping () -> Bool = { true }, action: @escaping () -> Void) -> some View {
        let side = layout.actionSide
        let radius: CGFloat = layout.compact ? 19 : 22
        let artSide = side * 0.90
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
                .offset(x: kind == .tidy ? artSide * 0.01 : 0,
                        y: verticalOffset)
                .frame(width: side, height: side)
                .background {
                    ClaySurface(radius: radius, tone: tone)
                        .overlay {
                            if highlighted {
                                RoundedRectangle(cornerRadius: radius)
                                    .strokeBorder(ToyPlanetSurface.ink, lineWidth: 2)
                            }
                        }
                }
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        ClayBadge(content: .quantity(badge), raised: true)
                            .padding(.trailing, 1)
                            .offset(y: -4)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(kind.title)
    }

    @ViewBuilder
    private var info: some View {
        if !focusGuide, let position = store.selected,
           case .processingMachine(let machine) = store.game.board[position],
           let contact = store.processingContact(for: machine) {
            ProcessingControls(store: store, machine: machine, isCurrent: {
                canUseProcessingControls() && store.isCurrentProcessingContact(contact)
                    && store.selected == position
            })
        } else {
            standardInfo
        }
    }

    private var standardInfo: some View {
        InfoBar(store: store, guideMessage: guideMessage,
                skipGuide: focusGuide ? skipGuide : nil, cooldownFocus: cooldownFocus,
                openCooldownConfirmation: openCooldownConfirmation, openSaleConfirmation: openSaleConfirmation,
                openEnergy: openEnergy) {
            let cell = store.selected.map { store.game.board[$0] }
            if let cell, OrderRecipePopup.opensRecipe(cell, store: store) {
                recipe = .product(cell)
            } else {
                openCatalog()
            }
        }
    }
}

private struct InfoBar: View {
    private enum ActionID: Hashable {
        case info(BoardPosition?)
        case energy
        case cooldown(Int, SpecialGenerator)
    }

    let store: GameStore
    let guideMessage: String?
    let skipGuide: (() -> Void)?
    let cooldownFocus: AccessibilityFocusState<CooldownFocus?>.Binding
    let openCooldownConfirmation: (CooldownSkipQuote) -> Void
    let openSaleConfirmation: (ItemSaleQuote) -> Void
    let openEnergy: () -> Void
    let openInfo: () -> Void

    private var offer: CooldownSkipQuote? { store.cooldownSkipQuote(for: .info, at: store.now) }

    private func isStandardGenerator(_ cell: Cell?) -> Bool {
        switch cell {
        case .generator, .ranch, .mill: true
        default: false
        }
    }

    private enum BoardGuidance: String {
        case ready = "손님에게 건네요"
        case merge = "같은 아이템을 합쳐요"
        case store = "창고로 옮겨요"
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
            if hasRoom && hasItem { return .store }
            return hasRoom ? .boardFull : .storageFull
        }
        if game.energy.current < game.multiplier.energyCost { return .energy }
        return hasItem ? .tidy : .empty
    }

    var body: some View {
        if let guideMessage, let skipGuide {
            HStack(spacing: Theme.Spacing.tight) {
                guidanceContent(guideMessage)
                Button(action: skipGuide) {
                    Text("건너뛰기")
                        .font(.jua(.caption))
                        .foregroundStyle(ToyPlanetSurface.ink)
                        .frame(minWidth: StationLayout.minimumTouch, minHeight: StationLayout.minimumTouch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("첫 안내 건너뛰기")
                .accessibilityFocused(cooldownFocus, equals: .info)
            }
            .padding(.horizontal, Theme.Inset.compact)
            .accessibilityAction(.escape) { skipGuide() }
        } else if let quote = store.selectedSaleQuote {
            HStack(spacing: Theme.Spacing.small) {
                let details = saleDetails(quote)
                ViewThatFits(in: .vertical) {
                    details.fixedSize(horizontal: false, vertical: true)
                    ScrollView { details }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .id(quote.pieceID)

                BoundedButton(actionID: quote.pieceID, style: ClayPressStyle(depth: 0),
                              isCurrent: { store.selectedSaleQuote == quote },
                              action: { openSaleConfirmation(quote) }) {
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
                    .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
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

    private func guidanceContent(_ message: String) -> some View {
        let text = Text(message)
            .font(.jua(.subheadline))
            .foregroundStyle(ToyPlanetSurface.ink)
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

    private func saleDetails(_ quote: ItemSaleQuote) -> some View {
        let detail = switch quote.cell {
        case .item(let item): itemMergeDetail(item)
        case .processed(let item): item.machine.displayName
        case .converted: quote.cell.selfMergeResultName.map { "합치면 \($0)" } ?? "가공 재료"
        case .kitchen(let item): kitchenDetail(item)
        default: ""
        }
        let pending = pendingProducers
        let spokenDetail = spokenBoardDetail(detail, for: quote.cell)
        return BoundedButton(actionID: quote.pieceID, style: ClayPressStyle(depth: 0),
                             isCurrent: { store.selectedSaleQuote == quote }, action: openInfo) {
            VStack(alignment: .leading, spacing: 0) {
                Text(quote.cell.saleDisplayName)
                if let pending {
                    Text(pending.visible)
                } else if !detail.isEmpty {
                    Text(detail)
                }
            }
            .font(.jua(13))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, Theme.Inset.compact)
            .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
            .foregroundStyle(ToyPlanetSurface.ink)
            .contentShape(Rectangle())
        }
        .accessibilityLabel([quote.cell.saleDisplayName, spokenDetail, pending?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityHint("정보 열기")
        .accessibilityFocused(cooldownFocus, equals: .info)
    }

    private var standardInfo: some View {
        let current = offer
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
        let actionID = if let current {
            ActionID.cooldown(current.pieceID, current.source)
        } else if opensEnergy {
            ActionID.energy
        } else {
            ActionID.info(store.selected)
        }
        let showsCatalogReward = current == nil && !opensEnergy && guideMessage == nil
            && !(selection.map { OrderRecipePopup.opensRecipe($0, store: store) } ?? false)
            && store.game.catalogCollection.hasPending
        return BoundedButton(actionID: actionID, style: ClayPressStyle(depth: 0), action: {
            if let current {
                openCooldownConfirmation(current)
            } else if opensEnergy {
                openEnergy()
            } else {
                openInfo()
            }
        }) {
            if let guideMessage {
                guidanceContent(guideMessage).padding(.horizontal, Theme.Inset.compact)
            } else {
                content(selection, hint: hint, opensEnergy: opensEnergy)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsCatalogReward { CatalogPendingDot().padding(4) }
        }
        .accessibilityHint(showsCatalogReward ? "도감에서 받을 보상이 있어요" : "")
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
        let title = pending != nil && isStandardGenerator(selection) && offer == nil
            ? summary.0 : visibleTitle(selection, title: summary.0, opensEnergy: opensEnergy)
        let details = [summary.0, spokenBoardDetail(summary.1, for: selection), pending?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ". ")
        let statusIcon: String? = offer != nil ? "clay-timer" : opensEnergy ? "toy-planet-hud-bolt" : nil
        return HStack(spacing: Theme.Spacing.tight) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .lineLimit(pending != nil ? 1 : 2)
                if let pending {
                    Text(pending.visible)
                        .lineLimit(1)
                }
            }
            .font(.jua(13))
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
        .accessibilityHint(offer != nil ? "대기 건너뛰기" : opensEnergy ? "에너지 충전 열기"
                           : hint != nil ? "도감 열기" : "정보 열기")
        .foregroundStyle(ToyPlanetSurface.ink)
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
        let remaining = "남은 \(source.totalRemaining)회"
        guard let offer else { return remaining }
        let seconds = Int(ceil((source.cooldownUntil ?? store.now).timeIntervalSince(store.now)))
        return "\(remaining). \(seconds)초 남음. 다이아 \(offer.cost)개로 건너뛰기"
    }

    private func visibleTitle(_ cell: Cell?, title: String, opensEnergy: Bool) -> String {
        if isStandardGenerator(cell), opensEnergy || store.game.board.emptyCount == 0 {
            return (opensEnergy ? BoardGuidance.energy : .boardFull).rawValue
        }
        if let offer, let until = offer.source.cooldownUntil {
            let seconds = Int(ceil(until.timeIntervalSince(store.now)))
            let remaining = String(format: "%02d:%02d", seconds / 60, seconds % 60)
            return "남은 \(offer.source.totalRemaining)회 · \(remaining) · 다이아 \(offer.cost)"
        }
        if case .special(let source) = cell, source.kind != .starlightLens {
            return "\(source.name) · \(source.totalRemaining)회"
        }
        return title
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



struct EnergyPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: Focus?
    let store: GameStore
    let isCurrent: () -> Bool
    let onClose: () -> Void
    @State private var confirmation: ClayConfirmation<(status: EnergyRefillStatus, revision: Int)>?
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

    private var acceptsInput: Bool { !inputSuspended && scenePhase == .active && isCurrent() }

    var body: some View {
        Group {
            if let confirmation {
                confirmationContent(confirmation)
            } else {
                panelContent.task(id: acceptsInput) {
                    await Task.yield()
                    guard !Task.isCancelled, acceptsInput, confirmation == nil else { return }
                    let status = store.energyRefillStatus(.darkMatter)
                    focus = restoresRefillFocus && isRefillEnabled(status) ? .refill : .panel
                    restoresRefillFocus = false
                }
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
            guard let confirmation, !matches(confirmation.value.status, latest) else { return }
            dismissConfirmation()
            showRefillBlock(latest)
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
        let energy = store.game.energy
        return VStack(spacing: Theme.Spacing.small) {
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

    private func confirmationContent(_ current: ClayConfirmation<(status: EnergyRefillStatus, revision: Int)>) -> some View {
        let status = current.value.status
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
                    submit(status, revision: current.value.revision)
                }
            ) {
                Text("취소")
            } confirmLabel: {
                Text("충전")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .task(id: acceptsInput) {
            await Task.yield()
            guard !Task.isCancelled, acceptsInput, confirmation?.id == current.id else { return }
            focus = .confirmation
        }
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
        let enabled = isRefillEnabled(status)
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
                confirmation = ClayConfirmation(value: (status: status, revision: store.restoreRevision))
            } else {
                submit(status, revision: store.restoreRevision)
            }
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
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
        latest.isAvailable && latest.quote == status.quote && latest.remaining == status.remaining
    }

    private func clearFeedback() {
        feedback = nil
        rewarded = false
    }

    private func showRefillBlock(_ latest: EnergyRefillStatus) {
        guard acceptsInput else { return }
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
                showRefillBlock(latest)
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
        request = nil
        onClose()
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
        HStack(spacing: Theme.Spacing.medium) {
            ItemArt(name: item.assetName).frame(width: 46, height: 46)
                .background(ToyPlanetPanels.lavender, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("도감에 추가!").font(Theme.Typography.captionSmall)
                Text(item.name).font(Theme.Typography.detailHeading)
            }
            Spacer(minLength: 8)
            Text("Lv\(item.level)").font(.system(size: 12, weight: .heavy, design: .rounded))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(ToyPlanetPanels.lavender, in: Capsule())
        }
        .padding(.horizontal, Theme.Inset.card)
        .padding(.vertical, Theme.Inset.small)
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
                Text("오빗 7호").font(.jua(.headline))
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
