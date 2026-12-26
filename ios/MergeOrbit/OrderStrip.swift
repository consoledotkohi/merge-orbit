import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import MergeOrbitCore

private enum DeliveryTiming {
    static let itemMilliseconds = 220
    static let staggerMilliseconds = 45
    static let guestMilliseconds = 150
    static let coinMilliseconds = 250
    static let settleMilliseconds = 250

    static func itemArrival(count: Int) -> Duration {
        .milliseconds(itemMilliseconds + max(0, count - 1) * staggerMilliseconds)
    }
}

struct DeliveryPayout {
    let credits: Int
    let matter: Int
    let profileProgress: StationHUD.ProfileProgress
}

enum PayoutIcon: Hashable {
    case credits, experience, matter
}

struct DeliveryPayoutOrigin {
    let card: CGRect
    let localPayout: CGRect
    let iconCenters: [PayoutIcon: CGPoint]

    func center(for icon: PayoutIcon, column: Int, columns: Int) -> CGPoint {
        if let center = iconCenters[icon], localPayout.contains(center) {
            return CGPoint(x: card.minX + center.x, y: card.minY + center.y)
        }

        let inset = Theme.Inset.chip
        let spacing = Theme.Spacing.tight
        let width = (localPayout.width - 2 * inset - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        return CGPoint(x: card.minX + localPayout.minX + inset + CGFloat(column) * (width + spacing) + 7,
                       y: card.minY + localPayout.midY)
    }
}

private struct PayoutIconCenters: PreferenceKey {
    static let defaultValue: [PayoutIcon: CGPoint] = [:]

    static func reduce(value: inout [PayoutIcon: CGPoint], nextValue: () -> [PayoutIcon: CGPoint]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

private struct OrderPayoutGroupBounds: PreferenceKey {
    static let defaultValue: [Anchor<CGRect>] = []

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }

    static func clearsLeadingEdge(_ x: CGFloat) -> Bool {
        // Ignore geometry conversion noise, without treating a clipped raster pixel as visible.
        x >= -0.001
    }

    static func isFullyVisible(_ frame: CGRect, in viewportWidth: CGFloat) -> Bool {
        clearsLeadingEdge(frame.minX) && frame.maxX <= viewportWidth + 0.5
    }
}

private struct OrderPayoutMeasurement<Content: View>: View {
    @ViewBuilder let content: ([PayoutIcon: CGPoint], Namespace.ID) -> Content
    @Namespace private var cardSpace
    @State private var centers: [PayoutIcon: CGPoint] = [:]

    var body: some View {
        content(centers, cardSpace)
            .coordinateSpace(name: cardSpace)
            .onPreferenceChange(PayoutIconCenters.self) { centers = $0 }
    }
}

enum DeliveryPresentation {
    case started(Delivery, items: [BoardPosition: Cell], targets: [Cell: CGPoint], payout: DeliveryPayoutOrigin, previous: DeliveryPayout, at: ContinuousClock.Instant)
    case coinStarted(at: ContinuousClock.Instant)
    case finished(Delivery)
    case cancelled(complete: Bool)
}

struct OrderCounterLayout {
    static let spacing: CGFloat = 7
    static let touch = Theme.Touch.minimum
    static let headroom = Theme.Spacing.regular
    static let payout: CGFloat = 27
    static let minimumPanelHeight: CGFloat = 55
    static let minimumTicketWidth: CGFloat = 128
    static let preferredTicketWidth: CGFloat = 150

    let width: CGFloat
    let panelHeight: CGFloat
    let ticketWidth: CGFloat
    var referenceTicketWidth: CGFloat? = nil
    // 44pt guest + 1pt separator + two 44pt recipes + a compact 2pt trailing rail.
    static let twoRecipeTicketWidth: CGFloat = 135

    static func ticket(proposed: CGFloat, viewport: CGFloat, leading: CGFloat,
                       shortcutSide: CGFloat = touch, requirementCounts: [Int] = []) -> CGFloat {
        let available = max(touch, viewport - leading)
        if requirementCounts == [1, 1], leading == 0 {
            // Allow two genuine single-item orders to share the rail. Keep room
            // for the guest, divider, recipe, both payout values and checkmark.
            let half = floor((available - spacing) / 2)
            if half >= 2 * touch + 9 { return min(half, proposed) }
        }
        let rail: CGFloat = shortcutSide <= touch ? 2 : 4
        let required = max(twoRecipeTicketWidth, shortcutSide + 2 * touch + 1 + rail)
        let preview = requirementCounts.count > 1 && leading == 0 ? touch + spacing + 3 : 0
        return min(available, max(min(proposed, available - preview), required))
    }

    var height: CGFloat { panelHeight + Self.headroom }
    var trailingInset: CGFloat { ticketWidth < Self.twoRecipeTicketWidth + 2 ? 2 : 4 }
    var guestWidth: CGFloat { guestWidth(for: ticketWidth) }
    var guestArtworkWidth: CGFloat { guestWidth - 4 }

    private func guestWidth(for ticket: CGFloat) -> CGFloat {
        let inset: CGFloat = ticket < Self.twoRecipeTicketWidth + 2 ? 2 : 4
        let pane = ticket < Self.twoRecipeTicketWidth ? 52 : 2 * Self.touch
        return max(Self.touch, min(panelHeight, ticket - inset - 1 - pane))
    }
    var paneLeft: CGFloat { guestWidth + 1 }
    var paneWidth: CGFloat { max(Self.touch, ticketWidth - paneLeft - trailingInset) }
    var payoutFrame: CGRect {
        let bandHeight = min(21, max(15, panelHeight * 0.28))
        return CGRect(x: paneLeft, y: height - bandHeight,
                      width: paneWidth, height: bandHeight)
    }
    var itemWidth: CGFloat { min(88, paneWidth) }
    var itemX: CGFloat { payoutFrame.midX }
    var itemY: CGFloat { payoutFrame.minY - max(22, (panelHeight - payoutFrame.height) / 2) }
    var upperSurfaceHeight: CGFloat { min(30, max(22, 2 * (itemY - Self.headroom - 6))) }
    var requirementPlateHeight: CGFloat { min(35, max(22, payoutFrame.minY - Self.headroom - 10)) }
    var requirementArtOffset: CGFloat { 0 }

}

struct OrderStrip: View {
    let store: GameStore
    let panelHeight: CGFloat
    let shortcutSide: CGFloat
    let ticketWidth: CGFloat
    @Binding var orderToReveal: Int?
    let promotionSuspended: Bool
    let deliveryVisible: Bool
    let covered: Bool
    let onModalVisibility: (Bool) -> Void
    let isStationInputCurrent: () -> Bool
    let focusOrderHeading: () -> Void
    let presentDelivery: (DeliveryPresentation) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.locale) private var locale
    @State private var detailPresentation: DetailPresentation?
    @State private var recipePresentation: RecipePresentation?
    @State private var recipeOrigin: RecipeRequest?
    @State private var modalOrigin: ModalOrigin?
    @State private var returnOrigin: ModalOrigin?
    @AccessibilityFocusState private var focusedRequirement: RecipeRequest?
    @AccessibilityFocusState private var focusedGuest: Int?
    @AccessibilityFocusState private var focusedPendingReward: Bool
    @State private var rewardFocusReturn: RewardFocusReturn?
    /** 화면에 그리는 카드 순서. 떠나는 카드는 스냅샷을 들고 빈자리를 지킨다. */
    @State private var slots: [Slot]
    @State private var displayedBatch: Int
    @State private var canonicalIDs: [Int]
    @State private var guestResponding = false
    @State private var itemsArrived = false
    @State private var deliveryTask: Task<Void, Never>?
    @State private var pendingPromotion: Set<Int> = []
    @State private var promotedIDs: Set<Int> = []
    @State private var promotionPhase: CGFloat = 0
    @State private var promotionInProgress = false
    @State private var scrollInProgress = false
    @State private var revealInProgress = false
    @GestureState private var legacyScrollDrag = false
    @State private var contentMinX: CGFloat = 0
    @State private var modalInProgress = false

    private static let promotionAnimation = Animation.timingCurve(0.36, 0, 0.22, 1, duration: 0.57)

    init(store: GameStore, panelHeight: CGFloat, shortcutSide: CGFloat, ticketWidth: CGFloat,
         orderToReveal: Binding<Int?>,
         promotionSuspended: Bool, deliveryVisible: Bool = true, covered: Bool = false,
         isStationInputCurrent: @escaping () -> Bool = { true },
         onModalVisibility: @escaping (Bool) -> Void = { _ in },
         focusOrderHeading: @escaping () -> Void, presentDelivery: @escaping (DeliveryPresentation) -> Void) {
        self.store = store
        self.panelHeight = panelHeight
        self.shortcutSide = shortcutSide
        self.ticketWidth = ticketWidth
        self.promotionSuspended = promotionSuspended
        self.deliveryVisible = deliveryVisible
        self.covered = covered
        self.onModalVisibility = onModalVisibility
        self.isStationInputCurrent = isStationInputCurrent
        self.focusOrderHeading = focusOrderHeading
        self.presentDelivery = presentDelivery
        _orderToReveal = orderToReveal
        let ids = store.game.displayOrders.map(\.id)
        _slots = State(initialValue: ids.map { Slot(id: $0) })
        _canonicalIDs = State(initialValue: ids)
        _displayedBatch = State(initialValue: store.game.station.orderBatch.number)
    }

    private struct Slot: Identifiable, Equatable {
        let id: Int
        var leaving: Departure?
    }

    private struct Departure: Equatable {
        let order: SupplyOrder
        let settledAt: Date
    }

    private struct DetailPresentation: Identifiable {
        let id = UUID()
        let order: SupplyOrder
    }

    private struct RecipeRequest: Hashable {
        let orderID: Int
        let cell: Cell?
    }

    private struct ModalOrigin: Equatable {
        let orderID: Int
        let revision: Int
        let slotIndex: Int
        let contentMinX: CGFloat
        let leadingWidth: CGFloat
        let requirement: RecipeRequest?
    }

    private struct RewardFocusReturn {
        let id = UUID()
        let revision: Int
        let batch: Int
        let source: AnyObject?
    }

    private struct RecipePresentation: Identifiable {
        let id: RecipeRequest
        let root: Cell
        let groups: [Requirement]
    }

    private var cardInputLocked: Bool { deliveryInProgress || promotionInProgress || modalInProgress || !isStationInputCurrent() }
    private var canActivateCard: Bool { !cardInputLocked && returnOrigin == nil && store.affinityNotice == nil }
    private var promotionBlocked: Bool {
        cardInputLocked || returnOrigin != nil || scrollInProgress || revealInProgress || promotionSuspended || orderToReveal != nil
    }

    private var readiness: [Int: Bool] {
        Dictionary(uniqueKeysWithValues: orders.map { ($0.id, $0.isReady(on: store.game.board)) })
    }

    private var orders: [SupplyOrder] { store.game.displayOrders }

    private struct Requirement: Identifiable {
        let cell: Cell
        var quantity: Int
        var id: Cell { cell }
    }

    private func requirements(_ order: SupplyOrder) -> [Requirement] {
        var groups: [Requirement] = []
        for cell in order.requiredCells {
            if let index = groups.firstIndex(where: { $0.cell == cell }) {
                groups[index].quantity += 1
            } else {
                groups.append(Requirement(cell: cell, quantity: 1))
            }
        }
        return groups
    }

    private func finaleShortages(afterDelivering order: SupplyOrder) -> [Requirement] {
        guard !order.isFinale, let finale = orders.first(where: \.isFinale) else { return [] }
        let board = store.game.board
        guard let positions = order.positions(on: board) else { return [] }
        return requirements(finale).compactMap { group in
            guard case .item(let item) = group.cell, item != .lighthouseEmber else { return nil }
            let consumed = positions.count { board[$0] == group.cell }
            guard consumed > 0 else { return nil }
            let owned = board.count(of: item)
            guard owned >= group.quantity, owned - consumed < group.quantity else { return nil }
            return group
        }
    }

    private func finaleShortageNotice(_ names: [String]) -> String {
        "건네면 피날레에 부족 · \(names.joined(separator: ", "))"
    }

    private func finaleWarehouseCount(_ group: Requirement, for order: SupplyOrder,
                                      shortages: [Requirement] = []) -> Int? {
        guard case .item(let item) = group.cell, item != .lighthouseEmber else { return nil }
        let relevant = order.isFinale
            ? ownedCount(group) < group.quantity
            : shortages.contains { $0.cell == group.cell }
        guard relevant else { return nil }
        let count = store.game.storage.count { $0 == item }
        return count > 0 ? count : nil
    }

    private func finaleWarehouseNotice(_ count: Int) -> String {
        "창고 보유 \(count)개 · 화물 창고에서 판으로 꺼내세요"
    }

    private func finaleWarehouseStatus(_ group: Requirement, count: Int) -> String {
        "판 보유 \(ownedCount(group))개, 필요 \(group.quantity)개, \(finaleWarehouseNotice(count))"
    }

    private func ownedCount(_ group: Requirement) -> Int {
        switch group.cell {
        case .item(let item): store.game.board.count(of: item)
        case .processed(let item): store.game.board.count(of: item)
        case .converted(let item): store.game.board.count(of: item)
        case .kitchen(let item): store.game.board.count(of: item)
        default: 0
        }
    }

    private struct FinaleEmberStock {
        let required: Int
        let onBoard: Int
        let inStorage: Int
        let hasBoardSpace: Bool

        var nextStep: String? {
            guard onBoard < required else { return nil }
            return hasBoardSpace
                ? "창고에서 불씨를 꺼내세요."
                : "판에 빈칸을 만든 뒤 창고에서 불씨를 꺼내세요."
        }

        var status: String {
            "필요 \(required)개, 판 보유 \(onBoard)개, 창고 보유 \(inStorage)개"
                + (nextStep.map { ". \($0)" } ?? ", 준비 완료")
        }
    }

    private func finaleEmberStock(_ group: Requirement, in order: SupplyOrder, onBoard: Int) -> FinaleEmberStock? {
        guard order.isFinale, group.cell == .item(.lighthouseEmber) else { return nil }
        let count = store.game.storage.count { $0 == .lighthouseEmber }
        guard count > 0 else { return nil }
        return FinaleEmberStock(required: group.quantity, onBoard: onBoard, inStorage: count,
                               hasBoardSpace: store.game.board.emptyCount > 0)
    }

    private func isUndiscovered(_ group: Requirement) -> Bool {
        guard case .item(let item) = group.cell else { return false }
        return !store.game.discovered.contains(item)
    }

    private var leadingRewardWidth: CGFloat {
        store.game.pendingItemRewards.isEmpty ? 0 : shortcutSide + OrderCounterLayout.spacing
    }

    private var deliveryInProgress: Bool { deliveryTask != nil }

    private var height: CGFloat { panelHeight + OrderCounterLayout.headroom }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let fixed = slots.count <= 1 && (slots.isEmpty || width - leadingRewardWidth >= OrderCounterLayout.touch)
            let requirementCounts = slots.compactMap { slot in
                (slot.leaving?.order ?? orders.first { $0.id == slot.id }).map { requirements($0).count }
            }
            let card = OrderCounterLayout.ticket(proposed: ticketWidth, viewport: width, leading: leadingRewardWidth,
                                                 shortcutSide: shortcutSide, requirementCounts: requirementCounts)
            let reference = OrderCounterLayout.ticket(proposed: ticketWidth, viewport: width,
                                                      leading: shortcutSide + OrderCounterLayout.spacing,
                                                      shortcutSide: shortcutSide)
            let layout = OrderCounterLayout(width: width, panelHeight: panelHeight, ticketWidth: card,
                                            referenceTicketWidth: reference)
            let revealTarget = scrollInProgress || cardInputLocked || returnOrigin != nil ? nil : orderToReveal
            ScrollViewReader { scrollProxy in
                Group {
                    if fixed {
                        counterRow(layout: layout, revealTarget: revealTarget, scrollProxy: nil)
                    } else {
                        observeScroll(ScrollView(.horizontal) {
                            counterRow(layout: layout, revealTarget: revealTarget, scrollProxy: scrollProxy)
                        }
                        .scrollDisabled(deliveryInProgress || promotionInProgress)
                        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                        .scrollIndicators(.hidden)
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollClipDisabled())
                    }
                }
                .frame(width: width, height: height, alignment: .leading)
                .clipShape(HorizontalClip())
                .coordinateSpace(name: "orderViewport")
                .id(displayedBatch)
                .onChange(of: fixed) { _, isFixed in
                    if isFixed {
                        scrollInProgress = false
                        contentMinX = 0
                    }
                }
                .task(id: returnOrigin) {
                    guard let origin = returnOrigin else { return }
                    await restoreModalOrigin(origin, layout: layout, scrollProxy: fixed ? nil : scrollProxy)
                }
            }
        }
        .frame(height: height)
        .onChange(of: orders.map(\.id)) { _, ids in
            if let target = orderToReveal, !ids.contains(target) { orderToReveal = nil }
            flushArrivals()
        }
        .onChange(of: orderToReveal, initial: true) { _, target in
            if let target, !orders.contains(where: { $0.id == target }) { orderToReveal = nil }
        }
        .onChange(of: readiness) { before, after in
            pendingPromotion = pendingPromotion.filter { after[$0] == true }
            for (id, ready) in after where ready && before[id] == false {
                pendingPromotion.insert(id)
            }
            promoteReadyOrders()
        }
        .onChange(of: promotionBlocked) { _, blocked in
            if !blocked { promoteReadyOrders() }
        }
        .onAppear { settleImmediately() }
        .onDisappear { settleImmediately() }
        .onChange(of: deliveryVisible) { _, visible in
            if !visible { rewardFocusReturn = nil }
            // The batch banner also changes visibility after the receipt has finished.
            if !visible && deliveryInProgress && slots.contains(where: { $0.leaving != nil }) {
                settleImmediately(complete: true)
            }
        }
        .onChange(of: promotionSuspended) { _, suspended in
            if suspended { rewardFocusReturn = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.elementFocusedNotification)) { _ in
            cancelMovedRewardFocus()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            rewardFocusReturn = nil
            if deliveryInProgress { settleImmediately(complete: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            rewardFocusReturn = nil
            if deliveryInProgress { settleImmediately(complete: true) }
        }
        .onChange(of: reduced) { _, isReduced in
            if isReduced && deliveryInProgress { settleImmediately(complete: true) }
        }
        .sheet(item: $detailPresentation, onDismiss: endOrderModal) {
            detailSheet($0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $recipePresentation, onDismiss: endOrderModal) { presentation in
            OrderRecipePopup(
                root: presentation.root,
                store: store,
                close: { recipePresentation = nil },
                choices: presentation.groups.map { group in
                    OrderRecipePopup.Choice(cell: group.cell, required: group.quantity,
                                            undiscovered: isUndiscovered(group))
                },
                fromOrder: true
            )
            .presentationBackground(.clear)
            .interactiveDismissDisabled()
        }
    }

    @ViewBuilder
    private func observeScroll<Content: View>(_ content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase in
                scrollInProgress = phase != .idle
            }
        } else {
            content.simultaneousGesture(
                DragGesture().updating($legacyScrollDrag) { _, tracking, _ in tracking = true }
            )
            .task(id: LegacyScrollState(dragging: legacyScrollDrag, offset: contentMinX)) {
                if legacyScrollDrag {
                    scrollInProgress = true
                } else if scrollInProgress {
                    try? await Task.sleep(for: .milliseconds(120))
                    if !Task.isCancelled { scrollInProgress = false }
                }
            }
        }
    }

    private struct LegacyScrollState: Equatable {
        let dragging: Bool
        let offset: CGFloat
    }

    private func promoteReadyOrders() {
        guard !promotionBlocked, !pendingPromotion.isEmpty else { return }
        let ready = readiness
        let promoted = slots.filter { pendingPromotion.contains($0.id) && ready[$0.id] == true }
        pendingPromotion.removeAll()
        let ids = Set(promoted.map(\.id))
        let destination = promoted + slots.filter { !ids.contains($0.id) }
        guard destination != slots else {
            finishRewardFocusReturn()
            return
        }
        if reduced {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { slots = destination }
            finishRewardFocusReturn()
            return
        }

        promotedIDs = ids
        promotionInProgress = true
        withAnimation(Self.promotionAnimation, completionCriteria: .removed) {
            slots = destination
            promotionPhase = 1 - promotionPhase
        } completion: {
            promotedIDs.removeAll()
            promotionInProgress = false
            finishRewardFocusReturn()
        }
    }

    private func detailSheet(_ presentation: DetailPresentation) -> some View {
        let currentOrder = orders.first { $0.id == presentation.order.id }
        let order = currentOrder ?? presentation.order
        let now = store.now
        let station = store.game.station
        let reward = station.reward(for: order, at: now)
        let name = GuestPortrait(name: order.guestName).displayName
        let shortages = currentOrder.map { finaleShortages(afterDelivering: $0) } ?? []

        return OrderPopup(usesConsole: true, title: Text("주문 상세"), close: { detailPresentation = nil }) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 2) {
                    OrderGuestArtwork(guestID: order.guestID, orderID: order.id, width: 70, height: 74,
                                      centeredInPanel: false, responding: false)
                        .accessibilityHidden(true)
                    Text(name).font(.headline.weight(.heavy))
                    Text(orderStatus(order, ready: order.isReady(on: store.game.board), separator: " · "))
                        .font(.footnote.bold())
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Moonlight.feature, in: RoundedRectangle(cornerRadius: 17))
                if !shortages.isEmpty {
                    Label(finaleShortageNotice(shortages.map { $0.cell.orderName }), systemImage: "exclamationmark.triangle.fill")
                }
                if station.affinityUnlocked {
                    GuestAffinity(name: order.guestName,
                                  stage: station.affinity.hearts(order.guest),
                                  isResident: station.isResident(order.guest))
                }
                ForEach(requirements(order)) { group in
                    let owned = ownedCount(group)
                    let discovery = !isUndiscovered(group) ? "" : " · 미발견"
                    let itemName = Text(group.cell.recipeName).bold()
                    if let ember = finaleEmberStock(group, in: order, onBoard: owned) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                            itemName
                            let locations = "판 보유 \(ember.onBoard)개 · 창고 보유 \(ember.inStorage)개"
                            let needed = "필요 \(ember.required)개"
                            ViewThatFits(in: .horizontal) {
                                Text("\(locations) · \(needed)").fixedSize(horizontal: true, vertical: false)
                                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                                    Text(locations)
                                    Text(needed)
                                }
                            }
                            .monospacedDigit()
                            if let next = ember.nextStep {
                                Text(next)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(group.cell.recipeName)
                        .accessibilityValue(ember.status)
                    } else if currentOrder != nil,
                              let count = finaleWarehouseCount(group, for: order, shortages: shortages) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                            itemName
                            Text("판 보유 \(owned)개 / 필요 \(group.quantity)개\(discovery)")
                            Text(finaleWarehouseNotice(count))
                        }
                        .monospacedDigit()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(group.cell.recipeName)
                        .accessibilityValue(finaleWarehouseStatus(group, count: count)
                            + (isUndiscovered(group) ? ", 미발견" : ""))
                    } else {
                        HStack(spacing: 12) {
                            OrderProductArt(cell: group.cell)
                                .frame(width: 44, height: 44)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                itemName
                                Text("\(owned) / \(group.quantity)\(discovery)").font(.subheadline.bold())
                            }
                        }
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Moonlight.violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(group.cell.recipeName)
                        .accessibilityValue("판 보유 \(owned)개, 필요 \(group.quantity)개\(discovery)")
                    }
                }
                HStack(spacing: 5) {
                    Text("주문 보상")
                    CurrencyIcon(currency: .credits, size: 22)
                    Text(reward.credits.formatted())
                    if reward.experience > 0 { Text("· 경험치 \(reward.experience)") }
                    if reward.darkMatter > 0 { Text("· 다이아 \(reward.darkMatter)") }
                }
                .font(.headline.bold()).monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Color(red: 1, green: 0.93, blue: 0.77), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .combine)
                BoundedClayAction(actionID: order.id, style: ClayActionStyle(tone: .gold, height: 54),
                                  isCurrent: { detailPresentation?.order.id == order.id }, shieldsRepeat: true,
                                  action: { detailPresentation = nil }) {
                    Text("확인")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background { ModalBackdrop() }
        .presentationBackground(.clear)
        .presentationDetents([.large])
    }

    private func counterRow(layout: OrderCounterLayout, revealTarget: Int?, scrollProxy: ScrollViewProxy?) -> some View {
        HStack(spacing: OrderCounterLayout.spacing) {
            if let entry = store.game.pendingItemRewards.first {
                pendingReward(entry)
                    .stationDecoration(covered)
                    .id("pending-item-reward")
            }
            ForEach(slots) { slot in
                if let order = slot.leaving?.order ?? orders.first(where: { $0.id == slot.id }) {
                    cell(order, settledAt: slot.leaving?.settledAt, layout: layout)
                        .stationDecoration(covered)
                        .modifier(OrderPromotionLift(progress: promotionPhase,
                                                     lifted: promotedIDs.contains(slot.id) && !reduced))
                        .zIndex(promotedIDs.contains(slot.id) ? 1 : 0)
                        .onGeometryChange(for: CGRect?.self) { geometry in
                            guard slot.leaving == nil, slot.id == revealTarget else { return nil }
                            return geometry.frame(in: .named("orderViewport"))
                        } action: { frame in
                            guard let frame, frame.width > 0, orderToReveal == slot.id else { return }
                            orderToReveal = nil
                            if let scrollProxy, frame.minX < -0.5 || frame.maxX > layout.width + 0.5 {
                                revealInProgress = true
                                withAnimation(reduced ? nil : .easeInOut(duration: 0.22), completionCriteria: .removed) {
                                    scrollProxy.scrollTo(slot.id, anchor: .leading)
                                } completion: {
                                    revealInProgress = false
                                }
                            }
                        }
                        .id(slot.id)
                }
            }
        }
        .scrollTargetLayout()
        .frame(minWidth: layout.width, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.frame(in: .named("orderViewport")).minX
        } action: { contentMinX = scrollProxy == nil ? 0 : $0 }
    }

    private func orderStatus(_ order: SupplyOrder, ready: Bool, separator: String = ", ") -> String {
        var status = [order.isFinale ? "피날레 주문" : order.isDaily ? "일일 주문" : "주문"]
        if order.isExpress(at: store.now), let until = order.expressUntil {
            let seconds = Int(ceil(until.timeIntervalSince(store.now)))
            status.append("급행 \(seconds / 60)분 \(seconds % 60)초 남음")
        }
        status.append(ready ? "건네기 가능" : "품목 준비 중")
        return status.joined(separator: separator)
    }

    private func pendingReward(_ entry: PendingItemReward) -> some View {
        let revision = store.restoreRevision
        let count = store.game.pendingItemRewards.count
        let side = shortcutSide * 0.76
        let label: String
        switch entry.reward {
        case .item(let item): label = item.name
        case .special(let item): label = item.name
        case .processingMachine(let machine): label = machine.displayName
        }
        return BoundedButton(actionID: entry.id, style: ClayPressStyle(depth: 0), isCurrent: {
            canActivateCard && store.restoreRevision == revision
                && store.game.pendingItemRewards.first?.id == entry.id
        }, requiresSingleContact: true) {
            guard canActivateCard else { return }
            let wasFocused = focusedPendingReward
            let previousReadiness = wasFocused ? readiness : [:]
            let source = wasFocused ? voiceOverElement() : nil
            let received = store.claimItemReward(expectedID: entry.id, revision: revision)
            if case .placed = received, wasFocused, focusedPendingReward, store.game.pendingItemRewards.isEmpty {
                restoreRewardFocus(from: source, previousReadiness: previousReadiness, revision: revision)
            }
        } label: {
            Group {
                switch entry.reward {
                case .item(let item):
                    ItemArt(name: item.assetName).frame(width: side, height: side)
                case .special(let item):
                    if let art = OrderArtwork.pending(item.assetName) {
                        art.image(width: side, height: side)
                    } else {
                        ItemArt(name: item.assetName).frame(width: side, height: side)
                    }
                case .processingMachine(.mixer):
                    if let art = OrderArtwork.pending("greenhouse-blender") {
                        art.image(width: side, height: side)
                    }
                case .processingMachine(let machine):
                    ProcessingMachineArt(machine: machine).frame(width: side, height: side)
                }
            }
            .frame(width: shortcutSide, height: panelHeight)
            .background { MoonlightKey() }
            .overlay(alignment: .topTrailing) {
                Text(count, format: .number)
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 21, minHeight: 21)
                    .background(Color(red: 0.77, green: 0.18, blue: 0.26), in: Capsule())
                    .padding(3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(label) 받기")
        .accessibilityValue("대기 아이템 \(count)개")
        .accessibilityFocused($focusedPendingReward)
        .padding(.top, OrderCounterLayout.headroom)
    }

    private func restoreRewardFocus(from source: AnyObject?, previousReadiness: [Int: Bool], revision: Int) {
        guard let first = visibleLeadingOrderID else {
            focusOrderHeading()
            return
        }
        let ready = readiness
        let promotionLeader = slots.first {
            ready[$0.id] == true && (previousReadiness[$0.id] == false || pendingPromotion.contains($0.id))
        }
        if let promotionLeader, promotionLeader.id != first {
            guard !promotionBlocked, deliveryVisible else { return }
            rewardFocusReturn = RewardFocusReturn(revision: revision, batch: displayedBatch, source: source)
        } else {
            focusedGuest = first
        }
    }

    private var visibleLeadingOrderID: Int? {
        let active = Set(orders.map(\.id))
        return slots.first { $0.leaving == nil && active.contains($0.id) }?.id ?? orders.first?.id
    }

    private func voiceOverElement() -> AnyObject? {
        UIAccessibility.focusedElement(using: .notificationVoiceOver) as AnyObject?
    }

    private func cancelMovedRewardFocus() {
        if let request = rewardFocusReturn, rewardFocusMoved(from: request) {
            rewardFocusReturn = nil
        }
    }

    private func rewardFocusMoved(from request: RewardFocusReturn) -> Bool {
        if let current = voiceOverElement() { return current !== request.source }
        return false
    }

    private func finishRewardFocusReturn() {
        guard let request = rewardFocusReturn else { return }
        Task { @MainActor in
            // The leading card becomes accessible after the promotion transaction settles.
            await Task.yield()
            guard !Task.isCancelled, rewardFocusReturn?.id == request.id else { return }
            rewardFocusReturn = nil
            guard request.revision == store.restoreRevision,
                  request.batch == displayedBatch, request.batch == store.game.station.orderBatch.number,
                  deliveryVisible, !promotionBlocked, canActivateCard, store.game.pendingItemRewards.isEmpty,
                  focusedGuest == nil, focusedRequirement == nil, !rewardFocusMoved(from: request),
                  let first = visibleLeadingOrderID else { return }
            focusedGuest = first
        }
    }

    private func cell(_ order: SupplyOrder, settledAt: Date?, layout: OrderCounterLayout) -> some View {
        let departing = settledAt != nil
        let groups = requirements(order)
        let ready = departing || order.isReady(on: store.game.board)
        let badgeTime = settledAt ?? store.now
        let revision = store.restoreRevision
        let row = RequirementRow(layout: layout, count: groups.count)
        return GeometryReader { proxy in
            OrderPayoutMeasurement { centers, cardSpace in
                card(order, groups: groups, ready: ready, departing: departing,
                     badgeTime: badgeTime, layout: layout, row: row, cardSpace: cardSpace) {
                    guard revision == store.restoreRevision else { return }
                    deliver(order, groups: groups, row: row, layout: layout,
                            frame: proxy.frame(in: .named("station")), iconCenters: centers)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .frame(width: layout.ticketWidth, height: height)
        .transition(reduced ? .opacity : .asymmetric(
            insertion: .modifier(active: Arrival(progress: 0), identity: Arrival(progress: 1)),
            removal: .opacity
        ))
        .accessibilityHidden(departing)
    }

    private func deliver(_ order: SupplyOrder, groups: [Requirement], row: RequirementRow,
                         layout: OrderCounterLayout, frame: CGRect, iconCenters: [PayoutIcon: CGPoint]) {
        guard canActivateCard, order.isReady(on: store.game.board),
              let index = slots.firstIndex(where: { $0.id == order.id && $0.leaving == nil }) else { return }
        let boardBefore = store.game.board
        let station = store.game.station
        let previous = DeliveryPayout(credits: station.credits, matter: station.darkMatter,
                                      profileProgress: .init(station: station))
        let hadOrderFocus = focusedGuest == order.id || focusedRequirement?.orderID == order.id
        guard let (result, settledAt) = store.deliver(order) else { return }
        let survivor = hadOrderFocus && orders.count == 1 ? orders.first?.id : nil

        if reduced || !deliveryVisible {
            presentDelivery(.finished(result))
            flushArrivals()
            deliveryTask = Task { await unlockAfterReflow(focus: survivor, replacing: order.id) }
            return
        }

        let targets = Dictionary(uniqueKeysWithValues: groups.enumerated().map { index, group in
            (group.cell, row.artworkCenter(index: index, in: frame))
        })
        let payout = DeliveryPayoutOrigin(card: frame, localPayout: layout.payoutFrame, iconCenters: iconCenters)
        let items = Dictionary(uniqueKeysWithValues: result.positions.map { ($0, boardBefore[$0]) })
        let clock = ContinuousClock()
        let start = clock.now
        slots[index].leaving = Departure(order: result.order, settledAt: settledAt)
        presentDelivery(.started(result, items: items, targets: targets, payout: payout, previous: previous, at: start))
        let revision = store.restoreRevision
        deliveryTask = Task {
            do {
                try await clock.sleep(until: start + DeliveryTiming.itemArrival(count: result.positions.count))
                try Task.checkCancellation()
                guard revision == store.restoreRevision else { return }
                Haptics.land()
                withAnimation(.easeOut(duration: 0.075)) {
                    itemsArrived = true
                    guestResponding = true
                }
                try await Task.sleep(for: .milliseconds(DeliveryTiming.guestMilliseconds / 2))
                guard revision == store.restoreRevision else { return }
                withAnimation(.easeInOut(duration: 0.075)) { guestResponding = false }
                try await Task.sleep(for: .milliseconds(DeliveryTiming.guestMilliseconds / 2))
                try Task.checkCancellation()
                guard revision == store.restoreRevision else { return }
                let coinStart = clock.now
                presentDelivery(.coinStarted(at: coinStart))
                try await clock.sleep(until: coinStart + .milliseconds(DeliveryTiming.coinMilliseconds))
                try Task.checkCancellation()
                guard revision == store.restoreRevision else { return }
                presentDelivery(.finished(result))
                flushArrivals(afterDelivery: true)
                itemsArrived = false
                await unlockAfterReflow(focus: survivor, replacing: order.id)
            } catch {
                return
            }
        }
    }

    // A rapid second tap at the same position must not deliver the next card.
    private func unlockAfterReflow(focus orderID: Int?, replacing oldID: Int) async {
        let revision = store.restoreRevision
        try? await Task.sleep(for: .milliseconds(DeliveryTiming.settleMilliseconds))
        guard !Task.isCancelled, revision == store.restoreRevision else { return }
        deliveryTask = nil
        flushArrivals()
        if let orderID, orders.count == 1, orders.first?.id == orderID,
           deliveryVisible, !promotionSuspended, canActivateCard, !focusedPendingReward,
           focusedGuest == nil || focusedGuest == oldID,
           focusedRequirement == nil || focusedRequirement?.orderID == oldID {
            focusedGuest = orderID
        }
    }

    private func flushArrivals(afterDelivery: Bool = false) {
        guard !deliveryInProgress || afterDelivery else { return }
        let batch = store.game.station.orderBatch.number
        let ids = orders.map(\.id)
        let next = reconciledSlots(batch: batch, ids: ids)
        canonicalIDs = ids
        if batch != displayedBatch { pendingPromotion.removeAll() }
        guard next != slots || batch != displayedBatch else { return }
        let hasNewOrders = next.contains { new in !slots.contains { $0.id == new.id } }
        withAnimation(reduced ? nil : .easeInOut(duration: Double(DeliveryTiming.settleMilliseconds) / 1_000)) {
            slots = next
            displayedBatch = batch
        }
        if hasNewOrders, !reduced { Haptics.land() }
    }

    private func reconciledSlots(batch: Int, ids: [Int]) -> [Slot] {
        guard batch == displayedBatch else { return ids.map { Slot(id: $0) } }
        let currentIDs = Set(ids)
        // Same-size updates replace a canonical slot. Keep the replacement in the
        // corresponding visual slot even if a different card moved to the front.
        var replacements: [Int: Int] = [:]
        if canonicalIDs.count == ids.count {
            let previousIDs = Set(canonicalIDs)
            for (oldID, newID) in zip(canonicalIDs, ids)
                where !currentIDs.contains(oldID) && !previousIDs.contains(newID) {
                replacements[oldID] = newID
            }
        }
        let retained: [Slot] = slots.compactMap { slot in
            guard slot.leaving == nil else { return nil }
            if currentIDs.contains(slot.id) { return slot }
            return replacements[slot.id].map { Slot(id: $0) }
        }
        let retainedIDs = Set(retained.map(\.id))
        return retained + ids.filter { !retainedIDs.contains($0) }.map { Slot(id: $0) }
    }

    private func settleImmediately(complete: Bool = false) {
        rewardFocusReturn = nil
        if let deliveryTask {
            deliveryTask.cancel()
            presentDelivery(.cancelled(complete: complete))
        }
        deliveryTask = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            guestResponding = false
            itemsArrived = false
            let batch = store.game.station.orderBatch.number
            let ids = orders.map(\.id)
            slots = reconciledSlots(batch: batch, ids: ids)
            canonicalIDs = ids
            displayedBatch = batch
            pendingPromotion.removeAll()
        }
    }

    private func beginOrderModal(orderID: Int, requirement: RecipeRequest? = nil) {
        guard let index = slots.firstIndex(where: { $0.id == orderID && $0.leaving == nil }) else { return }
        rewardFocusReturn = nil
        modalOrigin = ModalOrigin(orderID: orderID, revision: store.restoreRevision, slotIndex: index,
                                  contentMinX: contentMinX, leadingWidth: leadingRewardWidth, requirement: requirement)
        focusedGuest = nil
        focusedRequirement = nil
        modalInProgress = true
        onModalVisibility(true)
    }

    private func endOrderModal() {
        modalInProgress = false
        onModalVisibility(false)
        recipeOrigin = nil
        returnOrigin = modalOrigin
        modalOrigin = nil
    }

    private func canRestoreModalOrigin(_ origin: ModalOrigin) -> Bool {
        returnOrigin == origin && origin.revision == store.restoreRevision && store.affinityNotice == nil
    }

    private func restoreModalOrigin(_ origin: ModalOrigin, layout: OrderCounterLayout,
                                    scrollProxy: ScrollViewProxy?) async {
        defer { if returnOrigin == origin { returnOrigin = nil } }
        await Task.yield()
        guard !Task.isCancelled, canRestoreModalOrigin(origin) else { return }
        let ids = Set(orders.map(\.id))
        let currentIDs = slots.compactMap { $0.leaving == nil && ids.contains($0.id) ? $0.id : nil }
        guard !currentIDs.isEmpty else {
            if ids.isEmpty {
                if leadingRewardWidth > 0 { focusedPendingReward = true }
                else { focusOrderHeading() }
            }
            return
        }

        let originalIndex = currentIDs.firstIndex(of: origin.orderID)
        let index = originalIndex ?? min(origin.slotIndex, currentIDs.count - 1)
        let target = currentIDs[index]
        let stride = layout.ticketWidth + OrderCounterLayout.spacing
        let shiftedOffset = origin.contentMinX - CGFloat(index - origin.slotIndex) * stride
            + origin.leadingWidth - leadingRewardWidth
        let maxOffset = max(0, leadingRewardWidth + CGFloat(currentIDs.count - 1) * stride + layout.ticketWidth - layout.width)
        let offset = min(0, max(-maxOffset, shiftedOffset))
        let alignmentWidth = layout.width - layout.ticketWidth
        if let scrollProxy, alignmentWidth > 0, offset < 0 || contentMinX != 0 {
            // Align the card and viewport at the same proportional anchor.
            let x = (offset + leadingRewardWidth + CGFloat(index) * stride) / alignmentWidth
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                scrollProxy.scrollTo(target, anchor: UnitPoint(x: x, y: 0))
            }
        }

        await Task.yield()
        guard !Task.isCancelled, canRestoreModalOrigin(origin) else { return }
        guard let order = orders.first(where: { $0.id == target }) else {
            if orders.isEmpty { focusOrderHeading() }
            return
        }
        if originalIndex != nil, let requirement = origin.requirement {
            let groups = requirements(order)
            let row = RequirementRow(layout: layout, count: groups.count)
            if !order.isReady(on: store.game.board), row.direct, let cell = requirement.cell, groups.contains(where: { $0.cell == cell }) {
                focusedRequirement = requirement
                return
            }
            if !order.isReady(on: store.game.board), !row.direct {
                focusedRequirement = RecipeRequest(orderID: target, cell: nil)
                return
            }
        }
        focusedGuest = target
    }

    private func opensOrderRecipe(_ cell: Cell) -> Bool {
        OrderRecipePopup.opensRecipe(cell, store: store, fromOrder: true)
    }

    private func openRecipe(_ request: RecipeRequest, origin: RecipeRequest, groups: [Requirement] = []) {
        guard canActivateCard else { return }
        let available = groups.filter { opensOrderRecipe($0.cell) }
        guard let root = request.cell ?? available.first?.cell,
              opensOrderRecipe(root),
              let order = orders.first(where: { $0.id == request.orderID }),
              order.requiredCells.contains(root) else { return }
        beginOrderModal(orderID: request.orderID, requirement: origin)
        guard modalInProgress else { return }
        recipeOrigin = origin
        recipePresentation = RecipePresentation(id: request, root: root, groups: available)
    }

    private func requirementStatus(_ group: Requirement, order: SupplyOrder, departing: Bool = false) -> String {
        let owned = departing ? group.quantity : ownedCount(group)
        if !departing, let ember = finaleEmberStock(group, in: order, onBoard: owned) {
            return ember.status
        }
        let availability = owned >= group.quantity ? ", 준비 완료" : ""
        let discovery = !isUndiscovered(group) ? "" : ", 미발견"
        if !departing, let count = finaleWarehouseCount(group, for: order) {
            return finaleWarehouseStatus(group, count: count) + discovery
        }
        return "필요 \(group.quantity)개, 보유 \(owned)개" + availability + discovery
    }

    private struct RequirementRow {
        let layout: OrderCounterLayout
        let count: Int

        var direct: Bool { count == 1 || (count == 2 && layout.itemWidth >= 2 * OrderCounterLayout.touch) }
        var readySlotWidth: CGFloat { min(OrderCounterLayout.touch, layout.itemWidth / CGFloat(max(1, count))) }
        var pickerSlotWidth: CGFloat { min(26, layout.itemWidth / CGFloat(max(1, count))) }

        func artworkCenter(index: Int, in frame: CGRect) -> CGPoint {
            let offset = CGFloat(index) - CGFloat(count - 1) / 2
            return CGPoint(x: frame.minX + layout.itemX + offset * readySlotWidth, y: frame.minY + layout.itemY - 5)
        }
    }

    private func requirementArtwork(_ group: Requirement, departing: Bool, highlightHeight: CGFloat) -> some View {
        let asset = OrderArtwork.requirement(group.cell)
        let owned = departing ? group.quantity : ownedCount(group)
        let fulfilled = owned >= group.quantity
        let artSize = min(32, max(25, highlightHeight))
        return VStack(spacing: 0) {
            if let asset {
                asset.image(width: artSize, height: artSize - 2)
            } else {
                OrderProductArt(cell: group.cell)
                    .frame(width: artSize, height: artSize - 2)
            }
            Text("\(owned)/\(group.quantity)")
                .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(fulfilled ? Color(red: 0.05, green: 0.35, blue: 0.28) : Moonlight.ink)
        }
        .frame(width: 40, height: 44)
        .background(fulfilled ? Color.white.opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    private func requirementButton(_ group: Requirement, order: SupplyOrder, departing: Bool, layout: OrderCounterLayout) -> some View {
        let request = RecipeRequest(orderID: order.id, cell: group.cell)
        let canOpen = opensOrderRecipe(group.cell)
        return Button {
            openRecipe(request, origin: request)
        } label: {
            requirementArtwork(group, departing: departing, highlightHeight: layout.requirementPlateHeight)
                .offset(y: layout.requirementArtOffset)
                .frame(width: OrderCounterLayout.touch, height: OrderCounterLayout.touch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(group.cell.orderName)
        .accessibilityValue(requirementStatus(group, order: order, departing: departing))
        .accessibilityHint(canOpen ? "만드는 방법 보기" : "")
        .disabled(!canOpen)
        .accessibilityFocused($focusedRequirement, equals: request)
    }

    private func recipePickerButton(_ groups: [Requirement], order: SupplyOrder, row: RequirementRow,
                                    departing: Bool) -> some View {
        let picker = RecipeRequest(orderID: order.id, cell: nil)
        let available = groups.filter { opensOrderRecipe($0.cell) }
        return Button {
            openRecipe(picker, origin: picker, groups: groups)
        } label: {
            HStack(spacing: 0) {
                ForEach(groups) { group in
                    requirementArtwork(group, departing: departing, highlightHeight: row.layout.requirementPlateHeight)
                        .scaleEffect(row.pickerSlotWidth / 38)
                        .frame(width: row.pickerSlotWidth)
                }
            }
            .offset(y: row.layout.requirementArtOffset)
            .frame(width: row.layout.itemWidth, height: OrderCounterLayout.touch)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("주문 품목 제작법")
        .accessibilityValue(groups.map { "\($0.cell.orderName), \(requirementStatus($0, order: order, departing: departing))" }
            .joined(separator: ". "))
        .accessibilityHint(available.isEmpty ? "" : "품목 선택")
        .disabled(available.isEmpty)
        .accessibilityActions {
            ForEach(available) { group in
                Button("\(group.cell.orderName) 제작법") {
                    let request = RecipeRequest(orderID: order.id, cell: group.cell)
                    openRecipe(request, origin: picker, groups: groups)
                }
            }
        }
        .accessibilityFocused($focusedRequirement, equals: picker)
    }

    private func orderControlName(_ order: SupplyOrder, ready: Bool) -> String {
        if ready {
            return order.isFinale ? "\(order.guestName)에게 피날레 주문 건네기" : "\(order.guestName)에게 건네기"
        }
        return "\(order.guestName) 주문 상세"
    }

    private func orderControlValue(_ order: SupplyOrder, ready: Bool, finaleShortages: [Requirement]) -> String {
        var value = orderStatus(order, ready: ready)
        if store.game.station.affinityUnlocked {
            value += ", 호감도 \(store.game.station.affinity.hearts(order.guest))단계"
        }
        let groups = requirements(order)
        if !finaleShortages.isEmpty {
            let items = finaleShortages.map { shortage in
                let name = shortage.cell.orderName
                guard let group = groups.first(where: { $0.cell == shortage.cell }),
                      let count = finaleWarehouseCount(group, for: order, shortages: finaleShortages) else { return name }
                return "\(name), \(finaleWarehouseStatus(group, count: count))"
            }
            value += ", " + finaleShortageNotice(items)
        } else if order.isFinale {
            for group in groups {
                if let count = finaleWarehouseCount(group, for: order) {
                    value += ", \(group.cell.orderName), \(finaleWarehouseStatus(group, count: count))"
                }
            }
        }
        return value
    }

    private func orderControl(_ order: SupplyOrder, ready: Bool, width: CGFloat, height: CGFloat,
                              finaleShortages: [Requirement] = [], deliver: @escaping () -> Void) -> some View {
        let activation = OrderGuestActivation(order: order, ready: ready, enabled: !cardInputLocked)
        let isCurrent = {
            canActivateCard && orders.first(where: { $0.id == order.id }) == order
                && order.isReady(on: store.game.board) == ready
        }
        let details = { if isCurrent() { openDetails(order) } }
        let tap = {
            guard isCurrent() else { return }
            if ready { deliver() }
            else { openDetails(order) }
        }
        return OrderGuestTouch(store: store, activation: activation, tap: tap, details: details)
            .frame(width: width, height: height)
            .accessibilityRepresentation {
                Button(action: tap) { Color.clear.frame(width: width, height: height) }
                    .accessibilityLabel(orderControlName(order, ready: ready))
                    .accessibilityAction(named: Text("주문 상세"), details)
                    .accessibilityActions {
                        if ready {
                            ForEach(requirements(order)) { group in
                                Button("\(group.cell.orderName) 제작법") {
                                    let request = RecipeRequest(orderID: order.id, cell: group.cell)
                                    openRecipe(request, origin: request)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier(ready ? "deliver-\(order.id)" : "guest-\(order.id)")
                    .accessibilityValue(orderControlValue(order, ready: ready, finaleShortages: finaleShortages))
                    .accessibilityFocused($focusedGuest, equals: order.id)
                    .disabled(!activation.enabled)
            }
    }

    private func openDetails(_ order: SupplyOrder) {
        guard canActivateCard, orders.contains(where: { $0.id == order.id }) else { return }
        beginOrderModal(orderID: order.id)
        guard modalInProgress else { return }
        detailPresentation = DetailPresentation(order: order)
    }

    private func card(_ order: SupplyOrder, groups: [Requirement], ready: Bool, departing: Bool,
                      badgeTime: Date, layout: OrderCounterLayout, row: RequirementRow, cardSpace: Namespace.ID,
                      deliver: @escaping () -> Void) -> some View {
        let claimable = ready && !departing
        let shortages = claimable ? finaleShortages(afterDelivering: order) : []
        let centersCompactGuest = shortcutSide == OrderCounterLayout.touch
            && layout.referenceTicketWidth == OrderCounterLayout.twoRecipeTicketWidth
        let reward = store.game.station.reward(for: order, at: badgeTime)
        let controlShape = RoundedRectangle(cornerRadius: 9)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 15)
                .fill(.linearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.84),
                                              Color(red: 0.93, green: 0.89, blue: 1)],
                                      startPoint: .leading, endPoint: .trailing))
                .frame(height: layout.panelHeight)
                .overlay {
                    if order.isDaily {
                        RoundedRectangle(cornerRadius: 15)
                            .inset(by: 2.5)
                            .strokeBorder(Theme.Palette.gold, lineWidth: 1.5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .offset(y: OrderCounterLayout.headroom)
                .accessibilityHidden(true)
            OrderGuestArtwork(guestID: order.guestID, orderID: order.id,
                              width: layout.guestArtworkWidth + (centersCompactGuest ? 4 : 0),
                              height: layout.height - 6,
                              centeredInPanel: centersCompactGuest,
                              responding: departing && guestResponding)
                .offset(x: centersCompactGuest ? 4 : 3, y: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if ready {
                if !departing || !itemsArrived {
                    let checkHeight = min(27, layout.panelHeight * 0.36)
                    HStack(spacing: 2) {
                        ForEach(groups) { group in
                            OrderProductArt(cell: group.cell)
                                .frame(width: min(43, row.readySlotWidth), height: checkHeight + 4)
                                .scaleEffect(layout.panelHeight >= 70 ? 1.27 : 1, anchor: .bottom)
                        }
                    }
                    .position(x: layout.itemX, y: layout.payoutFrame.minY - checkHeight * 1.56)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    OrderCushion()
                        .frame(width: layout.payoutFrame.width - 6, height: checkHeight)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .position(x: layout.itemX, y: layout.payoutFrame.minY - checkHeight / 2 - 2)
                }
                if claimable {
                    orderControl(order, ready: true, width: layout.paneWidth, height: layout.panelHeight,
                                 finaleShortages: shortages, deliver: deliver)
                        .position(x: layout.itemX, y: layout.height - layout.panelHeight / 2)
                    if !shortages.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(ConsoleModalPlate.ink)
                            .frame(width: 18, height: 18)
                            .background(Theme.Palette.gold, in: Circle())
                            .position(x: layout.payoutFrame.minX + 14, y: layout.itemY)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            } else {
                orderControl(order, ready: false, width: layout.guestWidth, height: layout.panelHeight,
                             deliver: deliver)
                    .offset(y: OrderCounterLayout.headroom)
                controlShape.fill(.white.opacity(0.50))
                    .overlay { controlShape.strokeBorder(.white.opacity(0.76), lineWidth: 1) }
                    .frame(width: layout.payoutFrame.width, height: max(44, layout.panelHeight - layout.payoutFrame.height))
                    .position(x: layout.itemX, y: layout.itemY + layout.requirementArtOffset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                Group {
                    if row.direct {
                        HStack(spacing: 0) {
                            ForEach(groups) { group in
                                requirementButton(group, order: order, departing: departing, layout: layout)
                            }
                        }
                    } else {
                        recipePickerButton(groups, order: order, row: row, departing: departing)
                    }
                }
                .position(x: layout.itemX, y: layout.itemY)
            }
            payoutValues(reward, width: layout.payoutFrame.width, cardSpace: cardSpace)
                .frame(width: layout.payoutFrame.width, height: layout.payoutFrame.height)
                .overlayPreferenceValue(OrderPayoutGroupBounds.self) { groups in
                    GeometryReader { geometry in
                        let band = geometry.frame(in: .named("orderViewport"))
                        Path { path in
                            for group in groups {
                                let frame = geometry[group]
                                let leading = band.minX + frame.minX
                                if !OrderPayoutGroupBounds.clearsLeadingEdge(leading) && band.minX + frame.maxX > 0 {
                                    path.addRect(frame)
                                }
                            }
                        }
                        .fill(.black)
                        .blendMode(.destinationOut)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .compositingGroup()
                .backgroundPreferenceValue(OrderPayoutGroupBounds.self) { groups in
                    GeometryReader { geometry in
                        let band = geometry.frame(in: .named("orderViewport"))
                        // Keep the original background except for an empty leading fragment.
                        if OrderPayoutGroupBounds.clearsLeadingEdge(band.minX) || groups.contains(where: {
                            let frame = geometry[$0].offsetBy(dx: band.minX, dy: 0)
                            return OrderPayoutGroupBounds.isFullyVisible(frame, in: layout.width)
                        }) {
                            UnevenRoundedRectangle(bottomTrailingRadius: 14)
                                .fill(Color(red: 1, green: 0.91, blue: 0.69))
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .position(x: layout.payoutFrame.midX, y: layout.payoutFrame.midY)
                .accessibilityElement(children: .combine)
        }
        .overlay(alignment: .topLeading) {
            if order.isFinale {
                Text("피날레")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(ConsoleModalPlate.ink, in: Capsule())
                    .padding(.leading, layout.payoutFrame.minX + 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            if order.isExpress(at: badgeTime), let deadline = order.expressUntil {
                expressTimer(deadline: deadline, at: badgeTime)
                    .padding(.trailing, 4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .disabled(deliveryInProgress || promotionInProgress || (modalInProgress && recipeOrigin == nil))
        .allowsHitTesting(!modalInProgress || recipeOrigin == nil)
        .accessibilityElement(children: .contain)
    }

    private func expressTimer(deadline: Date, at time: Date) -> some View {
        let remaining = deadline.timeIntervalSince(time)
        let fraction = CGFloat(min(1, max(0, remaining / StationProgress.expressWindow)))
        return Image(decorative: "clay-timer")
            .resizable()
            .scaledToFit()
            .frame(width: 16, height: 16)
            .overlay {
                Circle().trim(from: 0, to: fraction)
                    .stroke(ToyPlanetSurface.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
    }

    private func payoutValues(_ reward: OrderReward, width: CGFloat, cardSpace: Namespace.ID) -> some View {
        var values: [(asset: String, label: String, amount: Int, icon: PayoutIcon)] = [
            ("toy-planet-hud-coin", "금화", reward.credits, .credits),
            ("toy-planet-hud-star", "경험치", reward.experience, .experience)
        ]
        let hasMatter = reward.darkMatter > 0
        if hasMatter {
            values.append(("toy-planet-hud-darkmatter", "다이아", reward.darkMatter, .matter))
        }
        let baseSize: CGFloat = 12
        let targetSize: CGFloat = 9
        let referenceFont = UIFont.monospacedDigitSystemFont(ofSize: baseSize, weight: .bold)
        func textWidths(_ strings: [String], font: UIFont) -> [CGFloat] {
            strings.map { ($0 as NSString).size(withAttributes: [.font: font]).width }
        }
        func availableTextWidth(iconSide: CGFloat, iconGap: CGFloat, spacing: CGFloat, inset: CGFloat) -> CGFloat {
            // Leave one point for rounding when the labels are laid out.
            max(1, width - 2 * inset - CGFloat(values.count - 1) * spacing
                - CGFloat(values.count) * (iconSide + iconGap) - 1)
        }

        let full = values.map { $0.amount.formatted(.number.locale(locale)) }
        let fullWidth = textWidths(full, font: referenceFont).reduce(0, +)
        let roomyWidth = availableTextWidth(iconSide: 14, iconGap: Theme.Spacing.hairline,
                                            spacing: Theme.Spacing.tight, inset: Theme.Inset.chip)
        let roomyDaily = hasMatter && fullWidth <= roomyWidth
        let compactDaily = (hasMatter && !roomyDaily) || width < 68
        let inset = compactDaily ? 1.5 : Theme.Inset.chip
        let iconGap = compactDaily ? 0.5 : Theme.Spacing.hairline
        let regularIconSide: CGFloat = compactDaily ? 10 : 14
        // Share the spare width between the group gaps and the two outer margins.
        let roomySpacing = Theme.Spacing.tight + (roomyWidth - fullWidth) / CGFloat(values.count)
        let regularSpacing: CGFloat = roomyDaily ? roomySpacing : (compactDaily ? 3 : Theme.Spacing.tight)
        let regularWidth = availableTextWidth(iconSide: regularIconSide, iconGap: iconGap,
                                              spacing: regularSpacing, inset: inset)
        let dense = (hasMatter || width < 68) && fullWidth * targetSize / baseSize > regularWidth
        let iconSide: CGFloat = dense ? 9 : regularIconSide
        let spacing: CGFloat = dense ? 2.75 : regularSpacing
        let textWidth = availableTextWidth(iconSide: iconSide, iconGap: iconGap, spacing: spacing, inset: inset)

        // Keep digit height in the dense tier by using a narrower form of the same monospaced digits.
        let widthFactor: CGFloat = dense ? 0.8 : 1
        let limit = dense ? textWidth / widthFactor * baseSize / targetSize : textWidth
        let exact = dense && fullWidth > limit
            ? values.map { $0.amount.formatted(.number.grouping(.never).locale(locale)) }
            : full
        let exactWidth = textWidths(exact, font: referenceFont).reduce(0, +)
        let compact = zip(values, exact).map { value, text in
            dense && value.amount < 10_000 ? text : HUDBalanceFormat.narrowDisplay(value.amount)
        }
        let compactWidth = textWidths(compact, font: referenceFont).reduce(0, +)
        let useCompact = exactWidth > limit && compactWidth < exactWidth
        let texts = useCompact ? compact : exact
        let measured = useCompact ? compactWidth : exactWidth
        let fittedSize = min(dense ? targetSize : baseSize, baseSize * textWidth / max(1, measured * widthFactor))
        let targetFont = UIFont.monospacedDigitSystemFont(ofSize: targetSize, weight: .bold)
        let targetWidth = dense ? textWidths(texts, font: targetFont).reduce(0, +) : 0
        // Prefer the 9pt baseline if the amounts can stay legible at the available width.
        let pointSize = dense && targetWidth * 0.68 <= textWidth ? targetSize : fittedSize
        let font = UIFont.monospacedDigitSystemFont(ofSize: pointSize, weight: .bold)
        let labelWidths = textWidths(texts, font: font)
        let horizontalScale = dense ? min(1, textWidth / labelWidths.reduce(0, +)) : 1

        return HStack(alignment: .firstTextBaseline, spacing: spacing) {
            ForEach(values.indices, id: \.self) { index in
                let value = values[index]
                payout(value.asset, value.label, value.amount, text: texts[index], pointSize: pointSize,
                       labelWidth: dense ? labelWidths[index] * horizontalScale : nil,
                       horizontalScale: horizontalScale, icon: value.icon, iconSide: iconSide, iconGap: iconGap,
                       cardSpace: cardSpace)
            }
        }
        .padding(.horizontal, inset)
    }

    private func payout(_ asset: String, _ label: String, _ amount: Int, text: String, pointSize: CGFloat,
                        labelWidth: CGFloat?, horizontalScale: CGFloat, icon: PayoutIcon,
                        iconSide: CGFloat, iconGap: CGFloat, cardSpace: Namespace.ID) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: iconGap) {
            Image(decorative: asset).resizable().scaledToFit().frame(width: iconSide, height: iconSide)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + iconSide * (4 / 14) }
                .background {
                    GeometryReader { proxy in
                        let frame = proxy.frame(in: .named(cardSpace))
                        Color.clear.preference(key: PayoutIconCenters.self,
                                               value: [icon: CGPoint(x: frame.midX, y: frame.midY)])
                    }
                }
            Text(text)
                .font(.system(size: pointSize, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .scaleEffect(x: horizontalScale, anchor: .leading)
                .frame(width: labelWidth, alignment: .leading)
        }
        .anchorPreference(key: OrderPayoutGroupBounds.self, value: .bounds) { [$0] }
        .foregroundStyle(Color(red: 0.44, green: 0.22, blue: 0.09))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(amount)")
    }

}


private struct OrderPromotionLift: ViewModifier, Animatable {
    var progress: CGFloat
    let lifted: Bool

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.offset(y: lifted ? -6 * sin(.pi * progress) : 0)
    }
}

private struct OrderGuestActivation: Equatable {
    let order: SupplyOrder
    let ready: Bool
    let enabled: Bool
}

private struct OrderGuestTouch: UIViewRepresentable {
    let store: GameStore
    let activation: OrderGuestActivation
    let tap: () -> Void
    let details: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isAccessibilityElement = false
        let recognizer = context.coordinator
        recognizer.addTarget(recognizer, action: #selector(OrderGuestRecognizer.activate))
        view.addGestureRecognizer(recognizer)
        return view
    }

    func makeCoordinator() -> OrderGuestRecognizer {
        let recognizer = OrderGuestRecognizer()
        recognizer.observeInputCancellation(for: store)
        return recognizer
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let recognizer = context.coordinator
        recognizer.configure(activation: activation, tap: tap, details: details)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: OrderGuestRecognizer) {
        coordinator.stopObservingInputCancellation()
        uiView.removeGestureRecognizer(coordinator)
    }
}

private final class OrderGuestRecognizer: UIGestureRecognizer {
    private static let holdDuration: TimeInterval = 0.4
    private static let movementLimit: CGFloat = 10

    private weak var store: GameStore?
    private var activation: OrderGuestActivation?
    private var tap: (() -> Void)?
    private var details: (() -> Void)?
    private var activationAtTouch: OrderGuestActivation?
    private var touch: UITouch?
    private var start = CGPoint.zero
    private var downAt: TimeInterval = 0
    private var hold: Task<Void, Never>?
    private var held = false

    private var isInputActive: Bool {
        guard let store, store.affinityNotice == nil,
              UIApplication.shared.applicationState == .active,
              let window = view?.window else { return false }
        return window.windowScene.map { $0.activationState == .foregroundActive } ?? true
    }

    func observeInputCancellation(for store: GameStore) {
        self.store = store
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(affinityNoticeDidOpen(_:)),
                           name: GameStore.affinityNoticeDidOpen, object: nil)
        center.addObserver(self, selector: #selector(appWillDeactivate(_:)),
                           name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneWillDeactivate(_:)),
                           name: UIScene.willDeactivateNotification, object: nil)
    }

    func stopObservingInputCancellation() {
        NotificationCenter.default.removeObserver(self)
        invalidateContact()
    }

    @objc private func affinityNoticeDidOpen(_ notification: Notification) {
        guard let store, notification.object as? GameStore === store else { return }
        invalidateContact()
    }

    @objc private func appWillDeactivate(_ notification: Notification) {
        invalidateContact()
    }

    @objc private func sceneWillDeactivate(_ notification: Notification) {
        guard let scene = view?.window?.windowScene, notification.object as? UIScene === scene else { return }
        invalidateContact()
    }

    func configure(activation: OrderGuestActivation, tap: @escaping () -> Void, details: @escaping () -> Void) {
        if self.activation != activation { invalidateContact() }
        self.activation = activation
        self.tap = tap
        self.details = details
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard isInputActive, activation?.enabled == true,
              touch == nil, touches.count == 1, let first = touches.first else {
            clearContact()
            state = .failed
            return
        }
        touch = first
        activationAtTouch = activation
        start = first.location(in: nil)
        downAt = first.timestamp
        hold = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.holdDuration))
            guard !Task.isCancelled else { return }
            self?.recognize(held: true)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch, touches.contains(touch), !withinLimit(touch) { invalidateContact() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard isInputActive, let touch, touches.contains(touch), withinLimit(touch) else {
            invalidateContact()
            return
        }
        recognize(held: touch.timestamp - downAt >= Self.holdDuration)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { invalidateContact() }

    override func reset() {
        clearContact()
        super.reset()
    }

    private func invalidateContact() {
        let wasTracking = touch != nil
        clearContact()
        if wasTracking, state == .possible { state = .failed }
    }

    private func clearContact() {
        hold?.cancel()
        hold = nil
        touch = nil
        activationAtTouch = nil
        held = false
    }

    private func withinLimit(_ touch: UITouch) -> Bool {
        let point = touch.location(in: nil)
        return hypot(point.x - start.x, point.y - start.y) <= Self.movementLimit
    }

    private func recognize(held: Bool) {
        guard isInputActive else {
            invalidateContact()
            return
        }
        guard state == .possible, let touch, withinLimit(touch) else { return }
        self.held = held
        state = .recognized
    }

    @objc func activate() {
        guard isInputActive, state == .recognized, let activationAtTouch,
              activationAtTouch == activation else { return }
        let action = held ? details : tap
        clearContact()
        action?()
    }
}

enum OrderRecipe {
    case catalog
    case processing(machine: String, inputs: [Input], duration: Duration)

    struct Input {
        let item: Item
        let quantity: Int
    }
}

private struct OrderPopup<Content: View>: View {
    var scrollID: AnyHashable = 0
    var back: (() -> Void)?
    var titleLineLimit: Int? = nil
    var usesConsole = false
    let title: Text
    var titleFocus: AccessibilityFocusState<AnyHashable?>.Binding?
    let close: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var contentHeight: CGFloat?

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                content()
                    .padding(Theme.Inset.popupBody)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        contentHeight = $0
                    }
            }
            .id(scrollID)
            .frame(maxHeight: contentHeight ?? .infinity)
            .scrollBounceBehavior(.basedOnSize)
        }
        .font(.body)
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .background {
            if usesConsole { ConsoleModalPlate() }
            else { ClayPopupSurface(radius: 28) }
        }
        .frame(maxWidth: usesConsole ? 372 : 330)
        .padding(.horizontal, usesConsole ? 18 : Theme.Inset.card)
        .padding(.top, Theme.Inset.card)
        .padding(.bottom, Theme.Inset.panel)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
    }

    @ViewBuilder private var header: some View {
        if usesConsole {
            HStack(spacing: 4) {
                if let back {
                    consoleControl("뒤로", symbol: "chevron.backward", action: back)
                } else {
                    headerSpacer
                }
                focusedHeading
                consoleControl("닫기", symbol: "xmark", action: close)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 5)
            .padding([.top, .horizontal], 8)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            ClayPopupHeader(spacing: Theme.Spacing.small, pushesClose: false, close: CloseButton(size: .compact, action: close)) {
                if let back {
                    control("뒤로", symbol: "chevron.backward", fill: ToyPlanetPanels.lavender, action: back)
                } else {
                    headerSpacer
                }
                focusedHeading
            }
            .padding(.horizontal, Theme.Inset.card)
            .padding(.top, Theme.Inset.small)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var headerSpacer: some View {
        Color.clear.frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var focusedHeading: some View {
        if let titleFocus {
            heading.accessibilityFocused(titleFocus, equals: scrollID).id(scrollID)
        } else {
            heading
        }
    }

    private var heading: some View {
        title.font(usesConsole ? Moonlight.heading : .jua(.title3))
            .foregroundStyle(usesConsole ? Moonlight.ink : ToyPlanetPanels.panelInk)
            .lineLimit(titleLineLimit)
            .fixedSize(horizontal: false, vertical: usesConsole || titleLineLimit != nil)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }

    private func consoleControl(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        BoundedButton(actionID: title, style: ClayPressStyle(), shieldsRepeat: true, action: action) {
            MoonlightCloseFace(symbol: symbol)
        }
        .accessibilityLabel(title)
    }

    private func control(_ title: String, symbol: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .frame(width: Theme.Touch.closeFace, height: Theme.Touch.closeFace)
                .background(fill, in: Circle())
                .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(title)
    }
}

private struct BoardRecipeQuantity {
    let onBoard: Int
    let required: Int
    var staged: Int? = 0

    var isShort: Bool {
        guard let staged else { return false }
        return onBoard < max(0, required - staged)
    }

    var detail: String { detail(beforeBoardStock: " · ") }

    var wrappedDetail: String? {
        guard let staged, staged > 0 else { return nil }
        return detail(beforeBoardStock: "\n")
    }

    private func detail(beforeBoardStock separator: String) -> String {
        guard let staged else { return "판 보유 \(onBoard) / 필요 \(required)" }
        let status = isShort ? "부족" : "충족"
        if staged > 0 {
            return "\(status) · 투입 \(staged) / 필요 \(required)\(separator)판 보유 \(onBoard)"
        }
        return "\(status) · 판 보유 \(onBoard) / 필요 \(required)"
    }
}

struct OrderRecipePopup: View {
    let root: Cell
    let generatorChains: Set<ItemChain>
    let close: () -> Void
    let recipe: (Item) -> OrderRecipe
    let choices: [Choice]
    private let store: GameStore?
    private let catalog: CatalogNavigation?
    private let fromOrder: Bool

    struct CatalogNavigation {
        let outputID: String?
        let isActive: Bool
        let returnFocus: Cell?
        let back: (() -> Void)?
        let open: (Cell) -> Void
    }

    private enum Destination: Hashable {
        case product(Cell)
        case ingredient(Cell)
        case stage(Cell)
    }

    init(root: Item, generatorChains: Set<ItemChain>, close: @escaping () -> Void,
         recipe: @escaping (Item) -> OrderRecipe = { _ in .catalog }) {
        self.root = .item(root)
        self.generatorChains = generatorChains
        self.close = close
        self.recipe = recipe
        choices = []
        store = nil
        catalog = nil
        fromOrder = false
    }

    init(root: Cell, store: GameStore, close: @escaping () -> Void, choices: [Choice] = [],
         catalog: CatalogNavigation? = nil, fromOrder: Bool = false) {
        self.root = root
        generatorChains = store.game.board.generatorChains
        self.close = close
        self.choices = choices
        self.catalog = catalog
        self.fromOrder = fromOrder
        self.store = store
        recipe = { _ in .catalog }
    }

    // A supply order can reveal how to make its unlocked output before it is owned.
    static func opensRecipe(_ cell: Cell, store: GameStore? = nil, fromOrder: Bool = false) -> Bool {
        switch cell {
        case .item, .converted:
            return true
        case .processed(let item):
            return store?.game.isProcessingUnlocked(item) == true
                && (fromOrder || (store?.boardCount(of: cell) ?? 0) > 0)
        case .kitchen(let item):
            if item.production != nil { return true }
            return store?.game.isKitchenProcessingUnlocked(item.id) == true
                && (fromOrder || (store?.boardCount(of: cell) ?? 0) > 0)
        default:
            return false
        }
    }

    private func canOpenRecipe(_ cell: Cell) -> Bool {
        Self.opensRecipe(cell, store: store, fromOrder: fromOrder)
    }

    private func canOpenProcessingIngredient(_ cell: Cell) -> Bool {
        Self.opensRecipe(cell, store: store, fromOrder: catalog == nil)
    }

    private var canOpenProduct: Bool {
        if case .ingredient = path.last { return canOpenProcessingIngredient(product) }
        return canOpenRecipe(product)
    }

    private enum StageSource {
        case chain(ItemChain)
        case mill
    }

    private static func stageGridSource(for line: ProductionLine) -> StageSource? {
        switch line {
        case .drink, .iceCream: .chain(.cometTank)
        case .mushroom, .dumpling: .chain(.sporeFarm)
        case .cargoDock: .chain(.cargoDock)
        case .plasma: .chain(.plasma)
        case .relic: .chain(.relic)
        case .dough, .noodle: .mill
        default: nil
        }
    }

    struct Choice: Identifiable {
        let cell: Cell
        let required: Int
        let undiscovered: Bool
        var id: Cell { cell }
    }

    @AccessibilityFocusState private var focusedTitle: AnyHashable?
    @AccessibilityFocusState private var focusedIngredient: Cell?
    @State private var path: [Destination] = []
    @State private var returningStage: Cell?
    @Environment(\.dynamicTypeSize) private var textSize

    private var product: Cell {
        switch path.last {
        case .product(let cell), .ingredient(let cell), .stage(let cell): cell
        default: root
        }
    }
    private var choosing: Bool { !choices.isEmpty && path.isEmpty }

    private var title: String {
        if choosing { return "제작법을 볼 품목" }
        guard canOpenProduct else { return "아이템 정보" }
        if let outputID = catalog?.outputID, let cell = Cell(ingredientID: outputID),
           Self.opensRecipe(cell, store: store) {
            return cell.orderName
        }
        if catalog == nil {
            if case .converted(.beet) = product { return "제작법" }
            if case .item(let item) = product, item.chain == .starlight { return "제작법" }
        }
        if case .item(let item) = product { return catalog == nil ? item.name : itemTitle(item) }
        return product.orderName
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            popup
            .task(id: path) {
                guard catalog == nil else { return }
                let stage = returningStage
                returningStage = nil
                if let stage {
                    scrollProxy.scrollTo(stage, anchor: .center)
                    await Task.yield()
                }
                guard !Task.isCancelled else { return }
                focusedTitle = stage == nil ? AnyHashable(path) : nil
                focusedIngredient = stage
            }
        }
        .task(id: catalog?.isActive) {
            guard let catalog, catalog.isActive else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            if let ingredient = catalog.returnFocus {
                focusedTitle = nil
                focusedIngredient = ingredient
            } else {
                focusedIngredient = nil
                focusedTitle = AnyHashable(path)
            }
        }
    }

    private var popup: some View {
        OrderPopup(scrollID: AnyHashable(path), back: catalog?.back ?? (path.isEmpty ? nil : { goBack() }),
                   titleLineLimit: catalog == nil ? nil : 2, usesConsole: catalog == nil,
                   title: Text(title), titleFocus: $focusedTitle, close: close) {
            LazyVStack(spacing: Theme.Spacing.regular) {
                if choosing {
                    ForEach(choices.filter { canOpenRecipe($0.cell) }) { choice in
                        let quantity = BoardRecipeQuantity(onBoard: store?.boardCount(of: choice.cell) ?? 0,
                                                           required: choice.required)
                        let discovery = choice.undiscovered ? " · 미발견" : ""
                        countedProductButton(choice.cell, quantity: quantity, suffix: discovery)
                    }
                } else if canOpenProduct {
                    recipeContent
                }
            }
        }
        .background { ModalBackdrop(dismiss: close) }
    }

    @ViewBuilder private var recipeContent: some View {
        switch product {
        case .item(let item):
            switch recipe(item) {
            case .catalog:
                if catalog?.outputID != nil {
                    EmptyView()
                } else if item.chain == .hydrofarm, let entry = HydroFarmStages.entry(of: product) {
                    hydroFarmRecipe(entry)
                } else if let id = ProductionCatalog.id(forLegacy: item),
                          let entry = ProductionCatalog.entry(id: id),
                          let origin = Self.stageGridSource(for: entry.line) {
                    stageSource(origin, entry: entry)
                    productionStages(currentEntry: entry)
                } else {
                    if item.chain == .starlight, catalog == nil {
                        lensRecipe(item)
                    } else {
                        if item.chain == .starlight {
                            starlightSource(for: item)
                        } else {
                            source(for: item.chain, legacyItem: item)
                        }
                        stages(for: item)
                    }
                }
            case .processing(_, let inputs, let duration):
                recipePanel(result: item) {
                    Text("가공 시간 \(duration.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))")
                    ForEach(inputs.indices, id: \.self) { index in
                        let input = inputs[index]
                        productButton(.item(input.item), detail: "필요 \(input.quantity)개")
                    }
                }
            }
        case .processed(let item):
            processingIngredients(for: item.rawValue)
        case .kitchen(let item):
            if let entry = item.production, let origin = Self.stageGridSource(for: entry.line) {
                stageSource(origin, entry: entry)
                productionStages(currentEntry: entry)
            } else if let entry = HydroFarmStages.entry(of: product) {
                hydroFarmRecipe(entry, ownedCount: catalog == nil ? store?.game.board.count(of: item) : nil)
            } else if let entry = item.production {
                productionSource(name: entry.line.generatorName, art: "base-star-ranch") {
                    Text("\(entry.line.lineName) 계열")
                }
                productionStages(currentEntry: entry)
            } else {
                processingIngredients(for: item.id)
            }
        case .converted(.beet):
            BeetRecipeView()
        case .converted(let ingredient):
            conversionRecipe(ingredient)
        default:
            EmptyView()
        }
    }

    private func recipeStagedInputs(for outputID: String, store: GameStore) -> [Cell: Int]? {
        guard let machine = ProcessingMachine.kitchenMachine(for: outputID),
              store.processingJob(for: machine, at: store.gameplayTime) == .idle else { return nil }
        let staged = store.game.preparedProcessingIngredients(for: machine)
        guard !staged.isEmpty else { return [:] }
        // Only the idle machine's displayed recipe can claim its staged inputs.
        guard let selected = store.processingSelectedRecipe(for: machine) else { return nil }
        guard selected == outputID else { return [:] }
        return Dictionary(grouping: staged, by: { $0 }).mapValues(\.count)
    }

    @ViewBuilder
    private func processingIngredients(for outputID: String) -> some View {
        if let store, let ingredients = store.game.processingIngredients(for: outputID) {
            let staged = catalog == nil ? recipeStagedInputs(for: outputID, store: store) : nil
            if catalog == nil, let machine = ProcessingMachine.kitchenMachine(for: outputID) {
                let duration = ProcessedItem(rawValue: outputID) == nil
                    ? store.game.kitchenProcessingDuration(for: machine) : store.game.processingDuration(for: machine)
                RecipeMaterialCard(title: machine.displayName, detail: ProcessingPresentation.durationText(duration),
                                   artSize: 58) { ProcessingMachineArt(machine: machine) }
                Text("필요한 재료").font(.headline.bold())
            }
            let unique = ingredients.indices.filter { index in
                let cell = ingredients[index]
                return canOpenProcessingIngredient(cell) && !ingredients.prefix(index).contains(cell)
            }
            let paired = catalog == nil && unique.count == 2 && !textSize.isAccessibilitySize
            let layout = paired ? AnyLayout(HStackLayout(alignment: .top, spacing: 10))
                                : AnyLayout(VStackLayout(spacing: 10))
            layout {
                ForEach(unique, id: \.self) { index in
                    let cell = ingredients[index]
                    let required = ingredients.filter { $0 == cell }.count
                    if catalog == nil {
                        let quantity = BoardRecipeQuantity(onBoard: store.boardCount(of: cell), required: required,
                                                           staged: staged.map { $0[cell, default: 0] })
                        if paired {
                            ingredientCard(cell, quantity: quantity)
                        } else {
                            countedProductButton(cell, quantity: quantity, asIngredient: true)
                        }
                    } else {
                        productButton(cell, detail: "필요 \(required)개")
                    }
                }
            }
            if catalog == nil {
                RecipeMaterialCard(title: product.orderName, detail: "완성품", fill: ToyPlanetPanels.panelMint,
                                   artSize: 58) { OrderProductArt(cell: product) }
            }
        }
    }

    @ViewBuilder
    private func conversionRecipe(_ ingredient: ConvertedIngredient) -> some View {
        if let previous = ConvertedIngredient.allCases.first(where: { $0.merged == ingredient }) {
            productButton(.converted(previous), detail: "같은 재료 2개 합치기")
        } else if let source = DoubleTouchIngredient.allCases.first(where: { $0.result == ingredient }),
                  let cell = source.assetNames.lazy.compactMap(Cell.init(ingredientID:)).first {
            productButton(cell, detail: "더블 터치 · 에너지 \(DoubleTouchConversion.energyCost)개")
        }
    }

    private func goBack() {
        if case .stage(let cell) = path.popLast() {
            returningStage = cell
        } else {
            returningStage = nil
        }
    }

    private func openStage(_ cell: Cell) {
        guard cell != product else { return }
        if let catalog {
            catalog.open(cell)
        } else {
            path.append(.stage(cell))
        }
    }

    /// 같은 화면을 연속으로 쌓지 않는다.
    private func open(_ cell: Cell, asIngredient: Bool) {
        let canOpen = asIngredient ? canOpenProcessingIngredient(cell) : canOpenRecipe(cell)
        guard canOpen else { return }
        if let catalog {
            catalog.open(cell)
            return
        }
        let destination: Destination = asIngredient ? .ingredient(cell) : .product(cell)
        guard path.last != destination else { return }
        path.append(destination)
    }

    private func recipePanel<Inputs: View>(
        result: Item, @ViewBuilder inputs: () -> Inputs
    ) -> some View {
        VStack(spacing: Theme.Spacing.medium) {
            inputs()
            Image(systemName: "arrow.down")
                .foregroundStyle(ToyPlanetPanels.panelInk)
                .accessibilityHidden(true)
            productRow(.item(result), detail: "결과", symbol: nil)
        }
    }

    @ViewBuilder private func stageSource(_ origin: StageSource, entry: ProductionEntry) -> some View {
        switch origin {
        case .chain(let chain): source(for: chain, legacyItem: entry.legacyItem, line: entry.line)
        case .mill: millSource(line: entry.line)
        }
    }

    private func productionSource<Details: View>(
        name: String, art: String, @ViewBuilder details: () -> Details
    ) -> some View {
        HStack(spacing: 12) {
            ItemArt(name: art)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline.weight(.heavy))
                Text("생산원")
                details()
            }
        }
        .padding(12).frame(maxWidth: .infinity)
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 16))
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func millSource(line: ProductionLine) -> some View {
        let game = store?.game
        let percent = line == .dough ? MillProduction.doughPercent : MillProduction.noodlePercent
        return productionSource(name: line.generatorName, art: "base-stardust-mill") {
            if game?.isMillPending == true {
                Text("완공, 보드 빈칸 대기")
            } else if let game, !game.isMillUnlocked {
                Text("잠김 · 3장 빛버섯 정원 완공")
            }
            if game?.isMillUnlocked == true && game?.millPosition != nil {
                Text("\(line.lineName) 계열 선택 확률 \(percent)%")
            } else {
                Text("\(line.lineName) 계열")
            }
        }
    }

    private func hydroFarmRecipe(_ entry: ProductionEntry, ownedCount: Int? = nil) -> some View {
        VStack(spacing: Theme.Spacing.small) {
            source(for: .hydrofarm, legacyItem: entry.legacyItem, line: entry.line, currentStage: entry.level)
            HydroFarmIngredientRecipeView(entry: entry, ownedCount: ownedCount, focus: $focusedIngredient, openStage: openStage)
        }
    }

    private func source(
        for chain: ItemChain, legacyItem: Item?, line: ProductionLine? = nil, currentStage: Int? = nil
    ) -> some View {
        let ownedChains = store?.game.board.generatorChains ?? generatorChains
        let availability: String?
        if store?.game.pendingGeneratorChains.contains(chain) == true {
            availability = "완공, 보드 빈칸 대기"
        } else if let building = chain.generatorUnlockBuildingName, !ownedChains.contains(chain) {
            availability = "잠김 · \(chain.unlockChapter)장 \(building) 완공"
        } else {
            availability = nil
        }
        let percent: Int? = if chain == .cometTank, availability == nil,
                               let store, store.game.chapter >= chain.unlockChapter, ownedChains.contains(chain) {
            switch line {
            case .drink: CometTankProduction.drinkPercent
            case .iceCream: CometTankProduction.iceCreamPercent
            default: nil
            }
        } else {
            nil
        }
        let supplyLevel = legacyItem.flatMap { crateLevel(for: $0) }
        return productionSource(name: chain.generatorName, art: "base-\(chain.rawValue)") {
            if let availability {
                Text(availability)
            }
            if let line, let percent {
                Text("\(line.lineName) 계열 선택 확률 \(percent)%")
            } else if let currentStage, let line {
                Text("\(line.lineName) 계열 · 첫 묶음 이후 채소·과일 무작위 · 현재 \(currentStage)단계")
                    .accessibilityLabel("\(line.lineName) 계열 · 첫 묶음 이후 채소·과일 무작위")
            } else if let line {
                Text("\(line.lineName) 계열")
            }
            if let supplyLevel {
                Text("보급 상자 \(supplyLevel)단계에서도 나올 수 있어요")
            }
        }
    }

    private func crateLevel(for item: Item) -> Int? {
        guard let board = store?.game.board else { return nil }
        let chains = board.generatorChains
        for position in BoardLayout.allPositions {
            if case .special(let source) = board[position], source.totalRemaining > 0,
               source.canDrop(item, chains: chains) {
                return source.level
            }
        }
        return nil
    }

    private func starlightSource(for item: Item) -> some View {
        let lens = SpecialGenerator(kind: .starlightLens, level: 1)
        let game = store?.game
        let installed = game.map { game in
            BoardLayout.allPositions.contains { position in
                if case .special(let source) = game.board[position] { return source.kind == .starlightLens }
                return false
            }
        } ?? false
        let pending = game?.pendingSpecials.contains { $0.kind == .starlightLens } == true
        return productionSource(name: lens.name, art: lens.assetName) {
            if installed || pending {
                if pending && !installed {
                    Text("완공, 보드 빈칸 대기")
                }
                if let duration = StarlightFusion.duration(for: item) {
                    Text("별빛 외 서로 다른 계열의 \(item.level + 2)단계 재료 2개 · \(Int(duration / 60))분")
                }
            } else {
                Text("7장 렌즈 공방 완공 시 해금")
            }
        }
    }

    private func productionStages(currentEntry: ProductionEntry) -> some View {
        let stages = ProductionCatalog.entries.filter { $0.line == currentEntry.line }
        return ProductionStageGrid(stages: stages.map(ProductionStageGrid.Stage.init),
                                   currentID: currentEntry.id, focus: $focusedIngredient, openStage: openStage)
    }

    private func stages(for item: Item) -> some View {
        let stages = item.chain.itemNames.indices.map { Item(chain: item.chain, level: $0 + 1) }
        return VStack(spacing: 12) {
            if item.chain == .miner && catalog == nil { Text("광물 단계").font(.headline.bold()) }
            ProductionStageGrid(stages: stages.map(ProductionStageGrid.Stage.init),
                                currentID: item.assetName, focus: $focusedIngredient, openStage: openStage)
            if item.chain == .miner && catalog == nil {
                RecipeStageSummary(name: item.name, line: "광물", level: item.level,
                                   previous: stages.first { $0.level == item.level - 1 }?.name,
                                   generator: "소행성 채굴기")
            }
        }
    }

    private func ingredientCard(_ cell: Cell, quantity: BoardRecipeQuantity) -> some View {
        Button { open(cell, asIngredient: true) } label: {
            VStack(spacing: 4) {
                OrderProductArt(cell: cell).frame(width: 72, height: 72)
                Text("\(cell.orderName) ×\(quantity.required)").font(.headline.bold())
                if let entry = HydroFarmStages.entry(of: cell) {
                    Text("\(entry.line.lineName) \(entry.level)단계").font(.subheadline.bold())
                }
                if let staged = quantity.staged, staged > 0 {
                    Text("투입 \(staged)개")
                }
                Text("판 보유 \(quantity.onBoard) / 필요 \(quantity.required)")
            }
            .font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(productTitle(cell))
        .accessibilityValue(quantity.detail)
        .accessibilityHint("만드는 방법 보기")
        .recipeIngredientFocus($focusedIngredient, cell: cell)
    }

    private func lensRecipe(_ item: Item) -> some View {
        let lens = SpecialGenerator(kind: .starlightLens, level: 1)
        return VStack(spacing: 10) {
            RecipeHero(name: lens.name) { ItemArt(name: lens.assetName) }
            ForEach(item.chain.itemNames.indices, id: \.self) { index in
                let stage = Item(chain: item.chain, level: index + 1)
                let selected = stage.level == item.level
                let row = RecipeMaterialCard(title: stage.name, detail: "\(stage.level)단계",
                                             fill: selected ? ToyPlanetPanels.panelMint : ToyPlanetPanels.lavender) {
                    OrderProductArt(cell: .item(stage))
                }
                if selected {
                    row.accessibilityElement(children: .combine).accessibilityAddTraits(.isSelected)
                } else {
                    Button { openStage(.item(stage)) } label: { row }
                        .buttonStyle(ClayPressStyle(depth: 0))
                        .recipeIngredientFocus($focusedIngredient, cell: .item(stage))
                }
            }
            starlightSource(for: item)
        }
    }

    private func productButton(_ cell: Cell, detail: String? = nil) -> some View {
        let button = Button { open(cell, asIngredient: false) } label: {
            productRow(cell, detail: detail, symbol: "chevron.right")
                .frame(minHeight: catalog == nil ? nil : Theme.Touch.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityHint("만드는 방법 보기")
        return button.recipeIngredientFocus(catalog == nil ? nil : $focusedIngredient, cell: cell)
    }

    @ViewBuilder
    private func countedProductButton(_ cell: Cell, quantity: BoardRecipeQuantity, suffix: String = "",
                                      asIngredient: Bool = false) -> some View {
        let canOpen = asIngredient ? canOpenProcessingIngredient(cell) : canOpenRecipe(cell)
        let detail = quantity.detail + suffix
        let row = countedProductRow(cell, quantity: quantity, suffix: suffix, canOpen: canOpen)
        if canOpen {
            Button { open(cell, asIngredient: asIngredient) } label: {
                row.frame(minHeight: Theme.Touch.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ClayPressStyle(depth: 0))
            .accessibilityLabel(productTitle(cell))
            .accessibilityValue(detail)
            .accessibilityHint("만드는 방법 보기")
            .recipeIngredientFocus($focusedIngredient, cell: cell)
        } else {
            row.accessibilityElement(children: .ignore)
                .accessibilityLabel(productTitle(cell))
                .accessibilityValue(detail)
        }
    }

    private func countedDetailText(_ detail: String, isShort: Bool) -> Text {
        let visibleDetail = detail
            .replacingOccurrences(of: "판 보유 ", with: "판\u{00a0}보유\u{00a0}")
            .replacingOccurrences(of: "투입 ", with: "투입\u{00a0}")
            .replacingOccurrences(of: "필요 ", with: "필요\u{00a0}")
        var styledDetail = AttributedString(visibleDetail)
        if isShort, let shortage = styledDetail.range(of: "부족") {
            styledDetail[shortage].font = .subheadline.bold().monospacedDigit()
        }
        return Text(styledDetail).font(.subheadline.monospacedDigit())
    }

    private func countedProductRow(_ cell: Cell, quantity: BoardRecipeQuantity, suffix: String,
                                   canOpen: Bool) -> some View {
        let detail = countedDetailText(quantity.detail + suffix, isShort: quantity.isShort)
        let artSize: CGFloat = textSize.isAccessibilitySize ? 32 : 44
        return HStack(spacing: 10) {
            OrderProductArt(cell: cell).frame(width: artSize, height: artSize).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                if let wrapped = quantity.wrappedDetail {
                    ViewThatFits(in: .horizontal) {
                        detail.fixedSize(horizontal: true, vertical: false)
                        countedDetailText(wrapped + suffix, isShort: quantity.isShort)
                    }
                } else {
                    detail
                }
                Text(productTitle(cell)).font(.body.bold())
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if canOpen {
                Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true)
            }
        }
        .padding(Theme.Inset.compact)
        .clayTile(fill: ToyPlanetPanels.lavender)
        .contentShape(Rectangle())
    }

    private func productRow(_ cell: Cell, detail: String?, symbol: String?) -> some View {
        RecipeMaterialCard(title: productTitle(cell), detail: detail,
                           symbol: textSize.isAccessibilitySize ? nil : symbol,
                           artSize: textSize.isAccessibilitySize ? 32 : 44) {
            OrderProductArt(cell: cell)
        }
    }

    private func productTitle(_ cell: Cell) -> String { cell.recipeName }

    private func itemTitle(_ item: Item) -> String { "Lv\(item.level) \(item.name)" }
}

#if DEBUG
#Preview("잠긴 생성기 · 소형") {
    OrderRecipePopup(
        root: Item(chain: .relic, level: 1),
        generatorChains: [.miner],
        close: {}
    )
    .frame(width: 320, height: 500)
}

#Preview("최고 단계 · 대형 · 큰 글씨") {
    OrderRecipePopup(
        root: Item(chain: .miner, level: ItemChain.miner.maximumLevel),
        generatorChains: [.miner],
        close: {}
    )
    .environment(\.dynamicTypeSize, .accessibility3)
    .frame(width: 430, height: 820)
}

#Preview("가공 레시피 탐색") {
    let result = Item(chain: .plasma, level: 4)
    let intermediate = Item(chain: .plasma, level: 3)
    let catalogItem = Item(chain: .miner, level: 2)
    let generated = Item(chain: .cometTank, level: 1)
    let recipes: [Item: OrderRecipe] = [
        result: .processing(
            machine: "가공기 미리보기",
            inputs: [.init(item: intermediate, quantity: 2), .init(item: catalogItem, quantity: 1)],
            duration: .seconds(95)
        ),
        intermediate: .processing(
            machine: "가공기 미리보기",
            inputs: [.init(item: catalogItem, quantity: 1), .init(item: generated, quantity: 1)],
            duration: .seconds(30)
        )
    ]
    OrderRecipePopup(
        root: result,
        generatorChains: [.miner],
        close: {},
        recipe: { recipes[$0] ?? .catalog }
    )
}
#endif

private extension Cell {
    var recipeName: String {
        if case .item(let item) = self { return "Lv\(item.level) \(item.name)" }
        return orderName
    }

    var orderName: String {
        switch self {
        case .item(let item): item.name
        case .processed(let item): item.displayName
        case .converted(let item): BoardIngredient.converted(item).displayName
        case .kitchen(let item): item.displayName
        default: ""
        }
    }
}

struct OrderProductArt: View {
    let cell: Cell

    var body: some View {
        switch cell {
        case .item(let item): ItemArt(name: item.assetName)
        case .processed(let item): ProcessedItemArt(item: item)
        case .converted(let item): ItemArt(name: BoardIngredient.converted(item).artKey)
        case .kitchen(let item): ItemArt(name: item.artKey)
        default: EmptyView()
        }
    }
}

struct Receipt {
    struct Piece: Identifiable {
        let id: BoardPosition
        let cell: Cell
        let start: CGPoint
        let target: CGPoint
    }

    let delivery: Delivery
    let pieces: [Piece]
    let payout: DeliveryPayoutOrigin
    let pieceSide: CGFloat
    let creditIncrease: Int
    let matterIncrease: Int
    let previousProgress: StationHUD.ProfileProgress
    let start: ContinuousClock.Instant
    var coinStart: ContinuousClock.Instant?
}

/// 새 카드가 오른쪽에서 미끄러져 들어온다.
private struct Arrival: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(x: 46 * (1 - progress))
            .opacity(Double(progress))
    }
}

/// 가로 스크롤 밖은 자르고 위아래로는 카드가 날아갈 여유를 둔다.
private struct HorizontalClip: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: 0, dy: -400))
    }
}

/// 보드에서 카드 자리까지 포물선으로 날아간다.
private struct ArcFlight: ViewModifier {
    let progress: CGFloat
    let start: CGPoint
    let end: CGPoint

    let lift: CGFloat
    let startScale: CGFloat
    let endScale: CGFloat

    func body(content: Content) -> some View {
        let t = min(max(progress, 0), 1)
        let point = CGPoint(x: start.x + (end.x - start.x) * t,
                            y: start.y + (end.y - start.y) * t - lift * 4 * t * (1 - t))
        content
            .scaleEffect(startScale + (endScale - startScale) * t)
            .position(point)
    }
}

struct RewardFlight: View {
    let receipt: Receipt
    let creditsCenter: CGPoint?
    let experienceCenter: CGPoint?
    let matterCenter: CGPoint?

    var body: some View {
        TimelineView(.animation) { _ in
            let now = ContinuousClock().now
            ZStack {
                ForEach(Array(receipt.pieces.enumerated()), id: \.element.id) { index, piece in
                    let start = receipt.start + .milliseconds(index * DeliveryTiming.staggerMilliseconds)
                    let progress = progress(from: start, to: now, milliseconds: DeliveryTiming.itemMilliseconds)
                    if now >= start, progress < 1 {
                        CellContent(cell: piece.cell)
                            .frame(width: receipt.pieceSide, height: receipt.pieceSide)
                            .modifier(ArcFlight(progress: progress, start: piece.start, end: piece.target,
                                                lift: 26, startScale: 1, endScale: 0.64))
                            .opacity(Double(min(1, (1 - progress) * 12)))
                    }
                }
                if let start = receipt.coinStart {
                    let hasMatter = receipt.delivery.reward.darkMatter > 0
                    let columns = hasMatter ? 3 : 2
                    if receipt.creditIncrease > 0, let creditsCenter {
                        payout("toy-planet-hud-coin", icon: .credits, column: 0, columns: columns, target: creditsCenter,
                               start: start, now: now)
                    }
                    if receipt.delivery.reward.experience > 0, let experienceCenter {
                        payout("toy-planet-hud-star", icon: .experience, column: 1, columns: columns, target: experienceCenter,
                               start: start, now: now)
                    }
                    if hasMatter, let matterCenter {
                        payout("toy-planet-hud-darkmatter", icon: .matter, column: 2, columns: columns, target: matterCenter,
                               start: start, now: now)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func payout(_ asset: String, icon: PayoutIcon, column: Int, columns: Int, target: CGPoint,
                        start: ContinuousClock.Instant, now: ContinuousClock.Instant) -> some View {
        let origin = receipt.payout.center(for: icon, column: column, columns: columns)
        let rise: CGFloat = 13
        let riseMilliseconds = 65
        let lifted = CGPoint(x: origin.x, y: origin.y - rise)
        let rising = now < start + .milliseconds(riseMilliseconds)
        let t = rising
            ? progress(from: start, to: now, milliseconds: riseMilliseconds)
            : progress(from: start + .milliseconds(riseMilliseconds), to: now,
                       milliseconds: DeliveryTiming.coinMilliseconds - riseMilliseconds)
        return Image(decorative: asset)
            .resizable().scaledToFit()
            .frame(width: 23, height: 23)
            .modifier(ArcFlight(progress: t, start: rising ? origin : lifted, end: rising ? lifted : target,
                                lift: rising ? 0 : 12, startScale: rising ? 0.61 : 1,
                                endScale: rising ? 1 : 0.67))
    }

    private func progress(from start: ContinuousClock.Instant, to now: ContinuousClock.Instant,
                          milliseconds: Int) -> CGFloat {
        let fraction = start.duration(to: now) / .milliseconds(milliseconds)
        let unit = min(max(fraction, 0), 1)
        return CGFloat((1 - cos(.pi * unit)) / 2)
    }
}

// Source canvases include transparent margins. Fit the painted bounds before positioning.
struct OrderArtwork {
    let name: String
    let canvas: CGSize
    let bounds: CGRect

    private init(_ name: String, _ w: CGFloat, _ h: CGFloat, _ x: CGFloat, _ y: CGFloat,
                 _ inkWidth: CGFloat, _ inkHeight: CGFloat) {
        self.name = name
        canvas = CGSize(width: w, height: h)
        bounds = CGRect(x: x, y: y, width: inkWidth, height: inkHeight)
    }

    func fittedHeight(width: CGFloat, height: CGFloat) -> CGFloat {
        min(height, width * bounds.height / bounds.width)
    }

    func image(width: CGFloat, height: CGFloat) -> some View {
        let scale = min(width / bounds.width, height / bounds.height)
        return Image(decorative: name).resizable()
            .frame(width: canvas.width * scale, height: canvas.height * scale)
            .offset(x: (canvas.width / 2 - bounds.midX) * scale,
                    y: (canvas.height / 2 - bounds.midY) * scale)
            .frame(width: bounds.width * scale, height: bounds.height * scale)
    }

    static func navigation(_ name: String) -> Self {
        name == "toy-planet-hud-shop-bag"
            ? Self(name, 120, 120, 12, 10, 95, 97)
            : Self(name, 222, 222, 29, 24, 162, 169)
    }

    static func requirement(_ cell: Cell) -> Self? {
        switch cell {
        case .item(let item) where item.assetName == "hydrofarm-4":
            Self("hydrofarm-4", 120, 120, 9, 11, 102, 96)
        case .item(let item) where item.assetName == "miner-3":
            Self("MoonR4-plate", 288, 288, 30, 66, 228, 158)
        case .processed(.sproutSmoothie):
            Self("sprout-smoothie", 1254, 1254, 332, 83, 575, 1056)
        default:
            nil
        }
    }

    static func pending(_ name: String) -> Self? {
        switch name {
        case "greenhouse-blender": Self(name, 222, 222, 42, 23, 140, 175)
        case "supply-crate-lv1": Self(name, 150, 150, 9, 20, 133, 110)
        case "supply-crate-lv2": Self(name, 150, 150, 8, 20, 134, 110)
        case "supply-crate-lv3": Self(name, 150, 150, 8, 11, 133, 128)
        case "bonus-capsule-s", "bonus-capsule-l": Self(name, 150, 150, 10, 8, 131, 133)
        case "bonus-capsule-m": Self(name, 150, 150, 9, 8, 132, 133)
        default: nil
        }
    }

    static func guest(_ id: String) -> Self {
        let name = "resident-\(id)-idle"
        switch id {
        case "echoling": return Self(name, 192, 192, 21, 16, 149, 168)
        case "fros": return Self(name, 192, 192, 31, 48, 129, 136)
        case "kkumul": return Self(name, 192, 192, 48, 90, 95, 94)
        case "lepto": return Self(name, 192, 192, 17, 26, 157, 158)
        case "lumiwhale": return Self(name, 384, 192, 111, 34, 161, 150)
        case "murimuri": return Self(name, 192, 192, 16, 16, 160, 168)
        case "nova": return Self(name, 192, 192, 38, 79, 115, 105)
        case "octo": return Self(name, 192, 192, 9, 16, 174, 168)
        case "oldlumen": return Self(name, 192, 192, 16, 26, 160, 158)
        case "owlprof": return Self(name, 192, 192, 19, 16, 153, 168)
        case "pengla": return Self(name, 192, 192, 20, 16, 152, 168)
        case "porong": return Self(name, 192, 192, 47, 79, 97, 105)
        case "sparky": return Self(name, 192, 192, 49, 79, 93, 105)
        case "tinkerbot": return Self(name, 192, 192, 27, 26, 137, 158)
        default: return Self("resident-tinkerbot-idle", 192, 192, 27, 26, 137, 158)
        }
    }
}

struct OrderNavigationButton: View {
    let asset: String
    let label: String
    let side: CGFloat
    var badge: Int?
    let action: () -> Void
    @Environment(\.mergeConsoleOrderPanelHeight) private var panelHeight

    var body: some View {
        Button(action: action) {
            Image(decorative: asset == "toy-planet-village" ? "MoonR4-home" : "MoonR4-shop")
                .resizable().scaledToFit()
                .frame(width: side * 0.8, height: side * 0.8)
                .frame(width: side, height: panelHeight ?? side)
                .background { MoonlightKey() }
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Text(badge, format: .number)
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color(red: 0.38, green: 0.22, blue: 0.54), in: Capsule())
                            .padding(3)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(label)
        .accessibilityValue(badge.map { "건설 \($0)개 가능" } ?? "")
    }
}

private struct OrderGuestArtwork: View {
    let guestID: String
    let orderID: Int
    let width: CGFloat
    let height: CGFloat
    let centeredInPanel: Bool
    let responding: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduced)) { frame in
            let time = frame.date.timeIntervalSinceReferenceDate + Double(orderID % 7)
            let phase = time.truncatingRemainder(dividingBy: 6.8) / 6.8
            let lift = reduced ? 0 : max(0, sin(phase * Double.pi * 2)) * 0.55
            let art = OrderArtwork.guest(guestID)
            let inkHeight = art.fittedHeight(width: width, height: height)
            let centeredTop = (height - inkHeight) / 2
            let top = centeredInPanel
                ? centeredTop + OrderCounterLayout.headroom / 2
                : min(centeredTop, OrderCounterLayout.headroom - 6)
            Group {
                if guestID == "tinkerbot" || guestID == "porong" {
                    Image(decorative: guestID == "tinkerbot" ? "MoonR4-tinker" : "MoonR4-guest")
                        .resizable().scaledToFit()
                        .frame(width: width, height: height)
                        .scaleEffect(guestID == "tinkerbot" ? 1.36 : 1.1, anchor: .bottom)
                        .offset(y: -height * 0.07)
                } else {
                    art.image(width: width, height: height)
                }
            }
                .rotationEffect(.degrees(responding ? 3 : lift * 0.7), anchor: .bottom)
                .offset(y: top - lift)
                .frame(width: width, height: height, alignment: .top)
        }
    }
}

private struct OrderCushion: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var appeared = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduced)) { frame in
            let elapsed = max(0, frame.date.timeIntervalSince(appeared))
            let pop = reduced || elapsed >= 0.42 ? 0 : sin(elapsed / 0.42 * Double.pi)
            let phase = elapsed.truncatingRemainder(dividingBy: 4.8)
            let wiggle = reduced || phase < 2.9 || phase > 3.4
                ? 0 : sin((phase - 2.9) / 0.5 * Double.pi * 2)
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [Color(red: 0.86, green: 1, blue: 0.75),
                                              Color(red: 0.58, green: 0.87, blue: 0.35)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(Color(red: 0.78, green: 0.94, blue: 0.59), lineWidth: 1)
                }
                .overlay {
                    Path { path in
                        path.move(to: CGPoint(x: 2, y: 8))
                        path.addLine(to: CGPoint(x: 8, y: 14))
                        path.addLine(to: CGPoint(x: 20, y: 2))
                    }
                        .stroke(Color(red: 0.04, green: 0.29, blue: 0.19),
                                style: StrokeStyle(lineWidth: 4.6, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 16)
                        .shadow(color: Color(red: 0.20, green: 0.43, blue: 0.12).opacity(0.66), radius: 1, y: 1)
                        .scaleEffect(1 + 0.12 * pop)
                        .rotationEffect(.degrees(wiggle * 1.8))
                }
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
        }
    }
}
