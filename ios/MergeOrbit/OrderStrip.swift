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

enum DeliveryPresentation {
    case started(Delivery, targets: [Cell: CGPoint], guest: CGPoint, creditIncrease: Int, at: ContinuousClock.Instant)
    case coinStarted(at: ContinuousClock.Instant)
    case finished(Delivery)
    case cancelled(complete: Bool)
}

struct OrderCounterLayout {
    static let spacing: CGFloat = 4
    static let touch: CGFloat = 44
    static let headroom: CGFloat = 12
    static let payout: CGFloat = 27

    let width: CGFloat
    let panelHeight: CGFloat
    var height: CGFloat { panelHeight + Self.headroom }
    var ticketWidth: CGFloat {
        let available = width >= panelHeight + Self.spacing + 146 ? width - panelHeight - Self.spacing : width
        return min(150, available)
    }
    var itemWidth: CGFloat { min(88, max(44, ticketWidth - 58)) }
    var itemX: CGFloat { ticketWidth - itemWidth / 2 }
    var itemY: CGFloat { (Self.headroom + height - Self.payout) / 2 - max(0, 61 - panelHeight) / 2 }
}

struct OrderStrip: View {
    let store: GameStore
    let panelHeight: CGFloat
    @Binding var orderToReveal: Int?
    let promotionSuspended: Bool
    let onModalVisibility: (Bool) -> Void
    let isStationInputCurrent: () -> Bool
    let focusOrderHeading: () -> Void
    let presentDelivery: (DeliveryPresentation) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var replacement: ReplacementPresentation?
    @State private var recipePresentation: RecipePresentation?
    @State private var recipeOrigin: RecipeRequest?
    @State private var modalOrigin: ModalOrigin?
    @State private var returnOrigin: ModalOrigin?
    @AccessibilityFocusState private var focusedRequirement: RecipeRequest?
    @AccessibilityFocusState private var focusedGuest: Int?
    @AccessibilityFocusState private var focusedPendingReward: Bool
    /** 화면에 그리는 카드 순서. 떠나는 카드는 스냅샷을 들고 빈자리를 지킨다. */
    @State private var slots: [Slot]
    @State private var displayedBatch: Int
    @State private var canonicalIDs: [Int]
    @State private var guestResponding = false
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

    init(store: GameStore, panelHeight: CGFloat, orderToReveal: Binding<Int?>,
         promotionSuspended: Bool, isStationInputCurrent: @escaping () -> Bool = { true },
         onModalVisibility: @escaping (Bool) -> Void = { _ in },
         focusOrderHeading: @escaping () -> Void, presentDelivery: @escaping (DeliveryPresentation) -> Void) {
        self.store = store
        self.panelHeight = panelHeight
        self.promotionSuspended = promotionSuspended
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

    private struct ReplacementPresentation: Identifiable {
        let id = UUID()
        let order: SupplyOrder
        let revision: Int
    }

    private struct ReplacementQuote: Hashable {
        let presentationID: UUID
        let order: SupplyOrder
        let cost: Int

        func hash(into hasher: inout Hasher) {
            hasher.combine(presentationID)
            hasher.combine(order.id)
            hasher.combine(cost)
        }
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

    private func ownedCount(_ group: Requirement) -> Int {
        switch group.cell {
        case .item(let item): store.game.board.count(of: item)
        case .processed(let item): store.game.board.count(of: item)
        case .converted(let item): store.game.board.count(of: item)
        case .kitchen(let item): store.game.board.count(of: item)
        default: 0
        }
    }

    private func isUndiscovered(_ group: Requirement) -> Bool {
        guard case .item(let item) = group.cell else { return false }
        return !store.game.discovered.contains(item)
    }

    private var leadingRewardWidth: CGFloat {
        store.game.pendingItemRewards.isEmpty ? 0 : panelHeight + OrderCounterLayout.spacing
    }

    private var deliveryInProgress: Bool { deliveryTask != nil }

    private var height: CGFloat { panelHeight + OrderCounterLayout.headroom }

    var body: some View {
        GeometryReader { proxy in
            let layout = OrderCounterLayout(width: proxy.size.width, panelHeight: panelHeight)
            let revealTarget = scrollInProgress || cardInputLocked || returnOrigin != nil ? nil : orderToReveal
            ScrollViewReader { scrollProxy in
                observeScroll(ScrollView(.horizontal) {
                    HStack(spacing: OrderCounterLayout.spacing) {
                        if let entry = store.game.pendingItemRewards.first {
                            pendingReward(entry)
                                .id("pending-item-reward")
                        }
                        ForEach(slots) { slot in
                            if let order = slot.leaving?.order ?? orders.first(where: { $0.id == slot.id }) {
                                cell(order, settledAt: slot.leaving?.settledAt, layout: layout)
                                    .modifier(OrderPromotionLift(progress: promotionPhase,
                                                                 lifted: promotedIDs.contains(slot.id) && !reduced))
                                    .zIndex(promotedIDs.contains(slot.id) ? 1 : 0)
                                    .onGeometryChange(for: CGRect?.self) { geometry in
                                        guard slot.leaving == nil, slot.id == revealTarget else { return nil }
                                        return geometry.frame(in: .named("orderViewport"))
                                    } action: { frame in
                                        guard let frame, frame.width > 0, orderToReveal == slot.id else { return }
                                        orderToReveal = nil
                                        if frame.minX < -0.5 || frame.maxX > layout.width + 0.5 {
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
                    } action: { contentMinX = $0 }
                }
                .scrollDisabled(deliveryInProgress || promotionInProgress)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .scrollClipDisabled()
                .clipShape(HorizontalClip())
                .coordinateSpace(name: "orderViewport")
                .id(displayedBatch))
                .task(id: returnOrigin) {
                    guard let origin = returnOrigin else { return }
                    await restoreModalOrigin(origin, layout: layout, scrollProxy: scrollProxy)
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
        .onChange(of: reduced) { _, isReduced in
            if isReduced && deliveryInProgress { settleImmediately(complete: true) }
        }
        .sheet(item: $replacement, onDismiss: endOrderModal) {
            replacementSheet($0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $recipePresentation, onDismiss: endOrderModal) { presentation in
            OrderRecipePopup(
                root: presentation.root,
                store: store,
                close: { recipePresentation = nil },
                choices: presentation.groups.map { group in
                    OrderRecipePopup.Choice(cell: group.cell, detail: requirementStatus(group))
                }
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
        guard destination != slots else { return }
        if reduced {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { slots = destination }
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
        }
    }

    private func replacementSheet(_ presentation: ReplacementPresentation) -> some View {
        let currentOrder = orders.first { $0.id == presentation.order.id }
        let order = currentOrder ?? presentation.order
        let now = store.now
        let station = store.game.station
        let reward = station.reward(for: order, at: now)
        let replacementCost = currentOrder.flatMap { store.game.orderReplacementCost(id: $0.id, now: now) }
        let left = max(0, Int(ceil(order.freeReplacementAt.timeIntervalSince(now))))
        let name = GuestPortrait(name: order.guestName).displayName

        return OrderPopup(title: Text(name), close: { replacement = nil }) {
            VStack(alignment: .leading, spacing: 14) {
                Text(orderStatus(order, ready: order.isReady(on: store.game.board)))
                if station.affinityUnlocked {
                    GuestAffinity(name: order.guestName,
                                  stage: station.affinity.hearts(order.guest),
                                  isResident: station.isResident(order.guest))
                }
                ForEach(requirements(order).filter { OrderRecipePopup.opensRecipe($0.cell, store: store) }) { group in
                    let owned = ownedCount(group)
                    let discovery = !isUndiscovered(group) ? "" : " · 미발견"
                    let itemName = Text(group.cell.orderName).font(.jua(.body))
                    let quantity = group.quantity == 1 ? "" : " ×\(group.quantity)"
                    Text("\(itemName)\(quantity) · 보유 \(owned)개\(discovery)")
                }
                Text("금화 \(reward.credits) · 경험치 \(reward.experience)")
                if reward.darkMatter > 0 {
                    Text("다이아 \(reward.darkMatter)개")
                }
                if let replacementCost {
                    if replacementCost > 0 {
                        Text("무료 교체까지 \(left / 60):\(String(format: "%02d", left % 60))")
                            .monospacedDigit()
                            .accessibilityLabel("무료 교체까지 \(left)초")
                        if !store.game.board.isStuck {
                            Text("보유 금화 \(station.credits)")
                            replacementButton(presentation, order: order, cost: replacementCost)
                        }
                    } else {
                        replacementButton(presentation, order: order, cost: replacementCost)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background { ModalBackdrop() }
        .presentationBackground(.clear)
        .presentationDetents([.large])
    }

    private func replacementButton(_ presentation: ReplacementPresentation, order: SupplyOrder, cost: Int) -> some View {
        let quote = ReplacementQuote(presentationID: presentation.id, order: order, cost: cost)
        let paid = cost > 0
        let fill = paid ? ToyPlanetPanels.panelGold : ToyPlanetPanels.panelMint
        let style = ClayActionStyle(tone: paid ? .currencyPrice : .action, height: 56,
                                    surfaceTone: .custom(top: fill, bottom: fill))
        return BoundedClayAction(actionID: quote, style: style, isCurrent: {
            replacement?.id == quote.presentationID
                && store.canReplaceOrder(quote.order, cost: quote.cost, now: store.gameplayTime,
                                         revision: presentation.revision)
        }) {
            if replacement?.id == quote.presentationID,
               store.replaceOrder(quote.order, cost: quote.cost, revision: presentation.revision) {
                replacement = nil
            }
        } label: {
            Text(paid ? "금화 \(cost)개로 바로 교체" : "무료 교체")
                .font(paid ? .body.bold() : .jua(.body))
        }
        .disabled(cost > store.game.station.credits)
    }

    private func orderStatus(_ order: SupplyOrder, ready: Bool) -> String {
        var status = [order.isFinale ? "피날레 주문" : order.isDaily ? "일일 주문" : "주문"]
        if order.isExpress(at: store.now), let until = order.expressUntil {
            let seconds = Int(ceil(until.timeIntervalSince(store.now)))
            status.append("급행 \(seconds / 60)분 \(seconds % 60)초 남음")
        }
        status.append(ready ? "건네기 가능" : "품목 준비 중")
        return status.joined(separator: ", ")
    }

    private func pendingReward(_ entry: PendingItemReward) -> some View {
        let revision = store.restoreRevision
        let count = store.game.pendingItemRewards.count
        let side = panelHeight * 0.76
        let label: String
        switch entry.reward {
        case .special(let item): label = item.name
        case .processingMachine(let machine): label = machine.displayName
        }
        return BoundedButton(actionID: entry.id, style: ClayPressStyle(depth: 0), isCurrent: {
            canActivateCard && store.restoreRevision == revision
                && store.game.pendingItemRewards.first?.id == entry.id
        }, requiresSingleContact: true) {
            guard canActivateCard else { return }
            let received = store.claimItemReward(expectedID: entry.id, revision: revision)
            if case .placed = received, focusedPendingReward, store.game.pendingItemRewards.isEmpty {
                if let order = orders.first { focusedGuest = order.id }
                else { focusOrderHeading() }
            }
        } label: {
            Group {
                switch entry.reward {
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
            .frame(width: panelHeight, height: panelHeight)
            .background { ClaySurface(radius: 16, tone: .cream) }
            .overlay(alignment: .topTrailing) {
                Text(count, format: .number)
                    .font(.jua(14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 21, minHeight: 21)
                    .background(Color(red: 0.77, green: 0.18, blue: 0.26), in: Capsule())
                    .offset(x: 1, y: -5)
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

    private func cell(_ order: SupplyOrder, settledAt: Date?, layout: OrderCounterLayout) -> some View {
        let departing = settledAt != nil
        let groups = requirements(order)
        let ready = departing || order.isReady(on: store.game.board)
        let badgeTime = settledAt ?? store.now
        let revision = store.restoreRevision
        let row = RequirementRow(layout: layout, count: groups.count)
        return GeometryReader { proxy in
            card(order, groups: groups, ready: ready, departing: departing,
                 badgeTime: badgeTime, layout: layout, row: row) {
                guard revision == store.restoreRevision else { return }
                deliver(order, groups: groups, row: row,
                        layout: layout, frame: proxy.frame(in: .named("station")))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(width: layout.ticketWidth, height: height)
        .transition(reduced ? .opacity : .asymmetric(
            insertion: .modifier(active: Arrival(progress: 0), identity: Arrival(progress: 1)),
            removal: .opacity
        ))
        .accessibilityHidden(departing)
    }

    private func deliver(_ order: SupplyOrder, groups: [Requirement], row: RequirementRow,
                         layout: OrderCounterLayout, frame: CGRect) {
        guard canActivateCard, order.isReady(on: store.game.board),
              let index = slots.firstIndex(where: { $0.id == order.id && $0.leaving == nil }) else { return }
        let previousCredits = store.game.station.credits
        guard let (result, settledAt) = store.deliver(order) else { return }

        if reduced {
            presentDelivery(.finished(result))
            flushArrivals()
            deliveryTask = Task { await unlockAfterReflow() }
            return
        }

        let targets = Dictionary(uniqueKeysWithValues: groups.enumerated().map { index, group in
            (group.cell, row.artworkCenter(index: index, in: frame))
        })
        let guest = CGPoint(x: frame.minX + 31, y: frame.minY + layout.itemY)
        let clock = ContinuousClock()
        let start = clock.now
        slots[index].leaving = Departure(order: result.order, settledAt: settledAt)
        let creditIncrease = store.game.station.credits - previousCredits
        presentDelivery(.started(result, targets: targets, guest: guest, creditIncrease: creditIncrease, at: start))
        let revision = store.restoreRevision
        deliveryTask = Task {
            do {
                try await clock.sleep(until: start + DeliveryTiming.itemArrival(count: result.positions.count))
                try Task.checkCancellation()
                guard revision == store.restoreRevision else { return }
                Haptics.land()
                withAnimation(.easeOut(duration: 0.075)) { guestResponding = true }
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
                await unlockAfterReflow()
            } catch {
                return
            }
        }
    }

    // A rapid second tap at the same position must not deliver the next card.
    private func unlockAfterReflow() async {
        let revision = store.restoreRevision
        try? await Task.sleep(for: .milliseconds(DeliveryTiming.settleMilliseconds))
        guard !Task.isCancelled, revision == store.restoreRevision else { return }
        deliveryTask = nil
        flushArrivals()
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
        if let deliveryTask {
            deliveryTask.cancel()
            presentDelivery(.cancelled(complete: complete))
        }
        deliveryTask = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            guestResponding = false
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
                                    scrollProxy: ScrollViewProxy) async {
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
        if alignmentWidth > 0, offset < 0 || contentMinX != 0 {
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

    private func openRecipe(_ request: RecipeRequest, origin: RecipeRequest, groups: [Requirement] = []) {
        guard canActivateCard else { return }
        let available = groups.filter { OrderRecipePopup.opensRecipe($0.cell, store: store) }
        guard let root = request.cell ?? available.first?.cell,
              OrderRecipePopup.opensRecipe(root, store: store),
              let order = orders.first(where: { $0.id == request.orderID }),
              order.requiredCells.contains(root) else { return }
        beginOrderModal(orderID: request.orderID, requirement: origin)
        guard modalInProgress else { return }
        recipeOrigin = origin
        recipePresentation = RecipePresentation(id: request, root: root, groups: available)
    }

    private func requirementStatus(_ group: Requirement, departing: Bool = false) -> String {
        let owned = departing ? group.quantity : ownedCount(group)
        let availability = owned >= group.quantity ? ", 준비 완료" : ""
        let discovery = !isUndiscovered(group) ? "" : ", 미발견"
        return "필요 \(group.quantity)개, 보유 \(owned)개" + availability + discovery
    }

    private struct RequirementRow {
        let layout: OrderCounterLayout
        let count: Int

        var direct: Bool { count == 1 || (count == 2 && layout.itemWidth >= 88) }

        func artworkCenter(index: Int, in frame: CGRect) -> CGPoint {
            let offset = CGFloat(index) - CGFloat(count - 1) / 2
            let spacing: CGFloat = direct ? OrderCounterLayout.touch : min(26, layout.itemWidth / CGFloat(max(1, count)))
            return CGPoint(x: frame.minX + layout.itemX + offset * spacing, y: frame.minY + layout.itemY - 5)
        }
    }

    private func requirementArtwork(_ group: Requirement, departing: Bool) -> some View {
        let asset = OrderArtwork.requirement(group.cell)
        return Group {
            if let asset {
                asset.image(width: 38, height: asset.name == "sprout-smoothie" ? 40 : 27)
                    .offset(y: asset.name == "sprout-smoothie" ? -3.4 : 0)
            } else {
                OrderProductArt(cell: group.cell)
                    .frame(width: 30, height: 30)
            }
        }
        .frame(width: 38, height: 40)
        .opacity(departing || ownedCount(group) < group.quantity ? 0.60 : 1)
        .overlay(alignment: .bottomTrailing) {
            if group.quantity > 1 {
                Text("×\(group.quantity)")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(ToyPlanetSurface.cream)
                    .padding(2)
                    .background(ToyPlanetSurface.ink, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .accessibilityHidden(true)
    }

    private func requirementButton(_ group: Requirement, orderID: Int, departing: Bool) -> some View {
        let request = RecipeRequest(orderID: orderID, cell: group.cell)
        let canOpen = OrderRecipePopup.opensRecipe(group.cell, store: store)
        return Button {
            openRecipe(request, origin: request)
        } label: {
            requirementArtwork(group, departing: departing)
                .frame(width: OrderCounterLayout.touch, height: OrderCounterLayout.touch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(group.cell.orderName)
        .accessibilityValue(requirementStatus(group, departing: departing))
        .accessibilityHint(canOpen ? "만드는 방법 보기" : "")
        .disabled(!canOpen)
        .accessibilityFocused($focusedRequirement, equals: request)
    }

    private func recipePickerButton(_ groups: [Requirement], orderID: Int, row: RequirementRow,
                                    departing: Bool) -> some View {
        let picker = RecipeRequest(orderID: orderID, cell: nil)
        let available = groups.filter { OrderRecipePopup.opensRecipe($0.cell, store: store) }
        return Button {
            openRecipe(picker, origin: picker, groups: groups)
        } label: {
            HStack(spacing: 2) {
                ForEach(groups) { group in
                    requirementArtwork(group, departing: departing)
                        .scaleEffect(0.76)
                        .frame(width: min(26, row.layout.itemWidth / CGFloat(max(1, groups.count))))
                }
            }
            .frame(width: row.layout.itemWidth, height: OrderCounterLayout.touch)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("주문 품목 제작법")
        .accessibilityValue(groups.map { "\($0.cell.orderName), \(requirementStatus($0, departing: departing))" }
            .joined(separator: ". "))
        .accessibilityHint(available.isEmpty ? "" : "품목 선택")
        .disabled(available.isEmpty)
        .accessibilityActions {
            ForEach(available) { group in
                Button("\(group.cell.orderName) 제작법") {
                    let request = RecipeRequest(orderID: orderID, cell: group.cell)
                    openRecipe(request, origin: picker, groups: groups)
                }
            }
        }
        .accessibilityFocused($focusedRequirement, equals: picker)
    }

    private func orderControl(_ order: SupplyOrder, ready: Bool, width: CGFloat, height: CGFloat,
                              deliver: @escaping () -> Void) -> some View {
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
                    .accessibilityLabel(ready ? "\(order.guestName)에게 건네기" : "\(order.guestName) 주문 상세")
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
                    .accessibilityValue(orderStatus(order, ready: ready)
                        + (store.game.station.affinityUnlocked ? ", 호감도 \(store.game.station.affinity.hearts(order.guest))단계" : ""))
                    .accessibilityFocused($focusedGuest, equals: order.id)
                    .disabled(!activation.enabled)
            }
    }

    private func openDetails(_ order: SupplyOrder) {
        guard canActivateCard, orders.contains(where: { $0.id == order.id }) else { return }
        beginOrderModal(orderID: order.id)
        guard modalInProgress else { return }
        replacement = ReplacementPresentation(order: order, revision: store.restoreRevision)
    }

    private func card(_ order: SupplyOrder, groups: [Requirement], ready: Bool, departing: Bool,
                      badgeTime: Date, layout: OrderCounterLayout, row: RequirementRow,
                      deliver: @escaping () -> Void) -> some View {
        let claimable = ready && !departing
        let reward = store.game.station.reward(for: order, at: badgeTime)
        let panel = RoundedRectangle(cornerRadius: 16)
        let peach = Color(red: 0.97, green: 0.87, blue: 0.77)
        let rose = Color(red: 0.97, green: 0.85, blue: 0.89)
        let finishWidth = max(OrderCounterLayout.touch, layout.ticketWidth - 70)
        return ZStack(alignment: .topLeading) {
            panel.fill(order.id.isMultiple(of: 2) ? Color(red: 1, green: 0.94, blue: 0.96)
                       : Color(red: 1, green: 0.96, blue: 0.89))
                .overlay { panel.strokeBorder(.white.opacity(0.72), lineWidth: 1) }
                .frame(height: layout.panelHeight)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 2)
                .offset(y: OrderCounterLayout.headroom)
                .accessibilityHidden(true)
            OrderGuestArtwork(guestID: order.guestID, orderID: order.id,
                              height: layout.height - OrderCounterLayout.payout - 6.5,
                              responding: departing && guestResponding)
                .frame(width: 59, height: layout.height - OrderCounterLayout.payout - 6.5, alignment: .bottomLeading)
                .offset(x: 2, y: 4)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if !ready {
                orderControl(order, ready: false, width: 54, height: max(44, layout.panelHeight - 27), deliver: deliver)
                    .offset(y: OrderCounterLayout.headroom)
            }
            if ready {
                HStack(spacing: 0) {
                    ForEach(groups) { group in
                        requirementArtwork(group, departing: departing)
                            .frame(width: min(44, layout.itemWidth / CGFloat(max(1, groups.count))))
                    }
                }
                .frame(width: layout.itemWidth, height: 44)
                .offset(y: -5)
                .mask(alignment: .top) { Rectangle().frame(height: 32) }
                .position(x: layout.itemX, y: layout.itemY)
                .allowsHitTesting(false)
            } else {
                Group {
                    if row.direct {
                        HStack(spacing: 0) {
                            ForEach(groups) { group in
                                requirementButton(group, orderID: order.id, departing: departing)
                            }
                        }
                    } else {
                        recipePickerButton(groups, orderID: order.id, row: row, departing: departing)
                    }
                }
                .position(x: layout.itemX, y: layout.itemY)
            }
            if claimable {
                OrderCushion()
                    .frame(width: finishWidth - 6, height: 30)
                    .frame(width: finishWidth, height: 44, alignment: .bottom)
                    .padding(.bottom, 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .position(x: layout.ticketWidth - 2 - finishWidth / 2, y: layout.height - 50.5)
                orderControl(order, ready: true, width: finishWidth, height: 44, deliver: deliver)
                    .position(x: layout.ticketWidth - 2 - finishWidth / 2, y: layout.height - 49)
            }
            HStack(spacing: 10) {
                payout("toy-planet-hud-coin", "금화", reward.credits)
                payout("toy-planet-hud-star", "경험치", reward.experience)
                if reward.darkMatter > 0 {
                    payout("toy-planet-hud-darkmatter", "다이아", reward.darkMatter)
                }
            }
            .frame(width: layout.ticketWidth - 2, height: OrderCounterLayout.payout)
            .background(order.id.isMultiple(of: 2) ? rose : peach)
            .clipShape(.rect(bottomLeadingRadius: 16, bottomTrailingRadius: 16))
            .position(x: layout.ticketWidth / 2, y: layout.height - OrderCounterLayout.payout / 2)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .disabled(deliveryInProgress || promotionInProgress || (modalInProgress && recipeOrigin == nil))
        .allowsHitTesting(!modalInProgress || recipeOrigin == nil)
        .accessibilityElement(children: .contain)
    }

    private func payout(_ asset: String, _ label: String, _ amount: Int) -> some View {
        HStack(spacing: 3) {
            Image(decorative: asset).resizable().scaledToFit().frame(width: 17, height: 17)
            Text(amount, format: .number).font(.jua(13)).monospacedDigit()
        }
        .foregroundStyle(ToyPlanetSurface.ink)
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
    let title: Text
    var titleFocus: AccessibilityFocusState<AnyHashable?>.Binding?
    let close: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var contentHeight: CGFloat?

    var body: some View {
        VStack(spacing: 0) {
            ClayPopupHeader(spacing: Theme.Spacing.small, pushesClose: false, close: CloseButton(size: .compact, action: close)) {
                if let back {
                    control("뒤로", symbol: "chevron.backward", fill: ToyPlanetPanels.lavender, action: back)
                } else {
                    Color.clear.frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum).accessibilityHidden(true)
                }
                if let titleFocus {
                    heading.accessibilityFocused(titleFocus, equals: scrollID).id(scrollID)
                } else {
                    heading
                }
            }
            .padding(.horizontal, Theme.Inset.card)
            .padding(.top, Theme.Inset.small)
            .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                content()
                    .padding(.horizontal, Theme.Inset.card)
                    .padding(.vertical, Theme.Inset.card)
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
        .background { ClayPopupSurface(radius: 28) }
        .frame(maxWidth: 330)
        .padding(.horizontal, Theme.Inset.card)
        .padding(.top, Theme.Inset.card)
        .padding(.bottom, Theme.Inset.panel)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
    }

    private var heading: some View {
        title.font(.jua(.title3))
            .lineLimit(titleLineLimit)
            .fixedSize(horizontal: false, vertical: titleLineLimit != nil)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }

    private func control(_ title: String, symbol: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                .background(fill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(title)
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

    struct CatalogNavigation {
        let outputID: String?
        let isActive: Bool
        let returnFocus: Cell?
        let back: (() -> Void)?
        let open: (Cell) -> Void
    }

    private enum Destination: Hashable {
        case product(Cell)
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
    }

    init(root: Cell, store: GameStore, close: @escaping () -> Void, choices: [Choice] = [],
         catalog: CatalogNavigation? = nil) {
        self.root = root
        generatorChains = store.game.board.generatorChains
        self.close = close
        self.choices = choices
        self.catalog = catalog
        self.store = store
        recipe = { _ in .catalog }
    }

    static func opensRecipe(_ cell: Cell, store: GameStore? = nil) -> Bool {
        switch cell {
        case .item, .converted:
            return true
        case .processed(let item):
            return store?.game.isProcessingUnlocked(item) == true && (store?.boardCount(of: cell) ?? 0) > 0
        case .kitchen(let item):
            if item.production != nil { return true }
            return store?.game.isKitchenProcessingUnlocked(item.id) == true
                && (store?.boardCount(of: cell) ?? 0) > 0
        default:
            return false
        }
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
        let detail: String
        var id: Cell { cell }
    }

    @AccessibilityFocusState private var focusedTitle: AnyHashable?
    @AccessibilityFocusState private var focusedIngredient: Cell?
    @State private var path: [Destination] = []
    @State private var returningStage: Cell?
    @Environment(\.dynamicTypeSize) private var textSize

    private var product: Cell {
        switch path.last {
        case .product(let cell), .stage(let cell): cell
        default: root
        }
    }
    private var choosing: Bool { !choices.isEmpty && path.isEmpty }

    private var title: String {
        if choosing { return "제작법을 볼 품목" }
        guard Self.opensRecipe(product, store: store) else { return "아이템 정보" }
        if let outputID = catalog?.outputID, let cell = Cell(ingredientID: outputID),
           Self.opensRecipe(cell, store: store) {
            return cell.orderName
        }
        if case .item(let item) = product { return itemTitle(item) }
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
                   titleLineLimit: catalog == nil ? nil : 2,
                   title: Text(title), titleFocus: $focusedTitle, close: close) {
            LazyVStack(spacing: Theme.Spacing.regular) {
                if choosing {
                    ForEach(choices.filter { Self.opensRecipe($0.cell, store: store) }) { choice in
                        productButton(choice.cell, detail: choice.detail)
                    }
                } else if Self.opensRecipe(product, store: store) {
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
                    if item.chain == .starlight {
                        starlightSource(for: item)
                    } else {
                        source(for: item.chain, legacyItem: item)
                    }
                    stages(for: item)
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

    @ViewBuilder
    private func processingIngredients(for outputID: String) -> some View {
        if let store, let ingredients = store.game.processingIngredients(for: outputID) {
            ForEach(ingredients.indices.filter { index in
                let cell = ingredients[index]
                return Self.opensRecipe(cell, store: store) && !ingredients.prefix(index).contains(cell)
            }, id: \.self) { index in
                let cell = ingredients[index]
                productButton(cell, detail: "필요 \(ingredients.filter { $0 == cell }.count)개")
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
    private func open(_ cell: Cell) {
        guard Self.opensRecipe(cell, store: store) else { return }
        if let catalog {
            catalog.open(cell)
            return
        }
        guard path.last != .product(cell) else { return }
        path.append(.product(cell))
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
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                ItemArt(name: art)
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text("생산원 · \(Text(name).font(.jua(.subheadline)))")
            }
            details()
        }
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
        return ProductionStageGrid(stages: stages.map(ProductionStageGrid.Stage.init),
                                   currentID: item.assetName, focus: $focusedIngredient, openStage: openStage)
    }

    private func productButton(_ cell: Cell, detail: String? = nil) -> some View {
        let button = Button { open(cell) } label: {
            productRow(cell, detail: detail, symbol: "chevron.right")
                .frame(minHeight: catalog == nil ? nil : Theme.Touch.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityHint("만드는 방법 보기")
        return button.recipeIngredientFocus(catalog == nil ? nil : $focusedIngredient, cell: cell)
    }

    private func productRow(_ cell: Cell, detail: String?, symbol: String?) -> some View {
        let title = if case .item(let item) = cell { itemTitle(item) } else { cell.orderName }
        return RecipeMaterialCard(title: title, detail: detail,
                                  symbol: textSize.isAccessibilitySize ? nil : symbol,
                                  artSize: textSize.isAccessibilitySize ? 32 : 44) {
            OrderProductArt(cell: cell)
        }
    }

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
    let guest: CGPoint
    let creditIncrease: Int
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
private struct ArcFlight: AnimatableModifier {
    var progress: CGFloat
    let start: CGPoint
    let end: CGPoint

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let t = min(max(progress, 0), 1)
        let control = CGPoint(x: (start.x + end.x) / 2, y: min(start.y, end.y) - 70)
        let u = 1 - t
        let point = CGPoint(
            x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
            y: u * u * start.y + 2 * u * t * control.y + t * t * end.y
        )
        content
            .scaleEffect(1.15 - 0.45 * t)
            .rotationEffect(.degrees(Double(t) * (end.x >= start.x ? 25 : -25)))
            .position(point)
    }
}

struct RewardFlight: View {
    let receipt: Receipt
    let creditsCenter: CGPoint

    var body: some View {
        TimelineView(.animation) { _ in
            let now = ContinuousClock().now
            ZStack {
                ForEach(Array(receipt.pieces.enumerated()), id: \.element.id) { index, piece in
                    let start = receipt.start + .milliseconds(index * DeliveryTiming.staggerMilliseconds)
                    let progress = progress(from: start, to: now, milliseconds: DeliveryTiming.itemMilliseconds)
                    OrderProductArt(cell: piece.cell)
                        .frame(width: 40, height: 40)
                        .modifier(ArcFlight(progress: progress, start: piece.start, end: piece.target))
                        .opacity(now >= start ? 1 : 0)
                }
                if let start = receipt.coinStart {
                    Image(decorative: "toy-planet-hud-coin")
                        .resizable().scaledToFit()
                        .frame(width: 26, height: 26)
                        .modifier(ArcFlight(
                            progress: progress(from: start, to: now, milliseconds: DeliveryTiming.coinMilliseconds),
                            start: receipt.guest, end: creditsCenter
                        ))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
            Self("miner-3", 120, 120, 16, 16, 89, 88)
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
    var highlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            OrderArtwork.navigation(asset).image(width: side * 0.76, height: side * 0.76)
                .frame(width: side, height: side)
                .background { ClaySurface(radius: 16, tone: .selected) }
                .contentShape(Rectangle())
                .overlay {
                    if highlighted {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(ToyPlanetSurface.ink, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        ClayBadge(content: .quantity(String(badge)))
                            .allowsHitTesting(false)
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
    let height: CGFloat
    let responding: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduced)) { frame in
            let time = frame.date.timeIntervalSinceReferenceDate + Double(orderID % 7)
            let phase = time.truncatingRemainder(dividingBy: 6.8) / 6.8
            let lift = reduced ? 0 : max(0, sin(phase * Double.pi * 2)) * 0.55
            OrderArtwork.guest(guestID).image(width: 59, height: height)
                .frame(width: 59, height: height, alignment: .bottomLeading)
                .rotationEffect(.degrees(responding ? 3 : lift * 0.7), anchor: .bottom)
                .offset(y: -lift)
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
            RoundedRectangle(cornerRadius: 15)
                .fill(LinearGradient(colors: [Color(red: 0.91, green: 0.97, blue: 0.82),
                                              Color(red: 0.69, green: 0.83, blue: 0.56)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: 15)
                        .strokeBorder(Color(red: 0.62, green: 0.74, blue: 0.48), lineWidth: 1)
                }
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(Color(red: 1, green: 1, blue: 0.93))
                }
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                .scaleEffect(x: 1 + 0.035 * pop, y: 1 - 0.08 * pop, anchor: .bottom)
                .rotationEffect(.degrees(wiggle * 1.8), anchor: .bottom)
        }
    }
}
