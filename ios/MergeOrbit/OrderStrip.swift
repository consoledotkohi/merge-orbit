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

private struct OrderCounterLayout {
    static let spacing: CGFloat = 6
    // Allow for pixel rounding in the accessibility frame.
    static let touch: CGFloat = 45
    static let itemGap: CGFloat = 8
    static let artwork: CGFloat = 32

    let width: CGFloat
    let portraitHeight: CGFloat
    let ticketHeight: CGFloat
    var portraitDiameter: CGFloat { min(portraitHeight, ticketWidth) }
    var ticketWidth: CGFloat { Self.ticketWidth(in: width) }
    static func ticketWidth(in width: CGFloat) -> CGFloat {
        max(touch, (width - 2 * spacing) / 3)
    }

    var artworkHeight: CGFloat { ticketHeight + 4 }
    // The opaque tip and base are inset two rows in the 220px ticket artwork.
    static func artworkEdgeInset(ticketHeight: CGFloat) -> CGFloat {
        (ticketHeight + 4) * 2 / 220
    }
    var artworkOverlap: CGFloat { 0.5 + Self.artworkEdgeInset(ticketHeight: ticketHeight) }
    var artworkOffset: CGFloat { 2 - artworkOverlap }
    // The opaque body is centered near row 130 of the 220px source.
    var itemOffsetY: CGFloat {
        min((Self.touch - Self.artwork) / 2, 2 + artworkHeight * 20 / 220) - artworkOverlap
    }
    // Visible ticket body in the approved artwork, excluding the tail and cast shadow.
    var singleItemOffset: CGSize {
        let body = CGRect(x: ticketWidth * 1.5 / 106.333, y: artworkHeight * 10.6 / 66,
                          width: ticketWidth * 100 / 106.333, height: artworkHeight * 51 / 66)
        return CGSize(width: body.minX + body.width * 0.483 - ticketWidth / 2,
                      height: body.minY + body.height * 0.547 - artworkOverlap - ticketHeight / 2)
    }

    var readyBadgeSize: CGFloat { portraitHeight < 64 ? 32 : 36 }
}

struct OrderStrip: View {
    nonisolated static var minimumTicketHeight: CGFloat { OrderCounterLayout.touch }

    nonisolated static func maximumPortraitHeight(in width: CGFloat) -> CGFloat {
        min(90, OrderCounterLayout.ticketWidth(in: width))
    }

    static func ticketBottomBleed(ticketHeight: CGFloat) -> CGFloat {
        3.5 - 2 * OrderCounterLayout.artworkEdgeInset(ticketHeight: ticketHeight)
    }

    let store: GameStore
    let portraitHeight: CGFloat
    let ticketHeight: CGFloat
    @Binding var orderToReveal: Int?
    let promotionSuspended: Bool
    let presentDelivery: (DeliveryPresentation) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var replacement: ReplacementPresentation?
    @State private var recipePresentation: RecipePresentation?
    @State private var recipeOrigin: RecipeRequest?
    @AccessibilityFocusState private var focusedRequirement: RecipeRequest?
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
    @State private var legacyScrollOffset: CGFloat = 0
    @State private var modalInProgress = false

    private static let promotionAnimation = Animation.timingCurve(0.36, 0, 0.22, 1, duration: 0.57)

    init(store: GameStore, portraitHeight: CGFloat, ticketHeight: CGFloat, orderToReveal: Binding<Int?>,
         promotionSuspended: Bool, presentDelivery: @escaping (DeliveryPresentation) -> Void) {
        self.store = store
        self.portraitHeight = portraitHeight
        self.ticketHeight = ticketHeight
        self.promotionSuspended = promotionSuspended
        self.presentDelivery = presentDelivery
        _orderToReveal = orderToReveal
        let ids = store.game.station.displayOrders.map(\.id)
        _slots = State(initialValue: ids.map { Slot(id: $0) })
        _canonicalIDs = State(initialValue: ids)
        _displayedBatch = State(initialValue: store.game.station.orderBatch.number)
    }

    private struct Slot: Identifiable, Equatable {
        let id: Int
        var leaving: SupplyOrder?
    }

    private struct ReplacementPresentation: Identifiable {
        let id = UUID()
        let order: SupplyOrder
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

    private struct RecipePresentation: Identifiable {
        let id: RecipeRequest
        let root: Cell
        let groups: [Requirement]
    }

    private var cardInputLocked: Bool { deliveryInProgress || promotionInProgress || modalInProgress }
    private var promotionBlocked: Bool {
        cardInputLocked || scrollInProgress || revealInProgress || promotionSuspended || orderToReveal != nil
    }

    private var readiness: [Int: Bool] {
        Dictionary(uniqueKeysWithValues: orders.map { ($0.id, $0.isReady(on: store.game.board)) })
    }

    private var orders: [SupplyOrder] { store.game.station.displayOrders }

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

    private var deliveryInProgress: Bool { deliveryTask != nil }

    private var height: CGFloat { portraitHeight + ticketHeight }

    var body: some View {
        GeometryReader { proxy in
            let layout = OrderCounterLayout(width: proxy.size.width, portraitHeight: portraitHeight, ticketHeight: ticketHeight)
            let revealTarget = scrollInProgress || cardInputLocked ? nil : orderToReveal
            ScrollViewReader { scrollProxy in
                observeScroll(ScrollView(.horizontal) {
                    HStack(spacing: OrderCounterLayout.spacing) {
                        ForEach(slots) { slot in
                            if let order = slot.leaving ?? orders.first(where: { $0.id == slot.id }) {
                                cell(order, departing: slot.leaving != nil, layout: layout)
                                    .modifier(OrderPromotionLift(progress: promotionPhase,
                                                                 lifted: promotedIDs.contains(slot.id) && !reduced))
                                    .zIndex(promotedIDs.contains(slot.id) ? 1 : 0)
                                    .onGeometryChange(for: CGRect?.self) { geometry in
                                        guard slot.leaving == nil, slot.id == revealTarget else { return nil }
                                        return geometry.frame(in: .named("orderViewport"))
                                    } action: { frame in
                                        guard let frame, frame.width > 0, orderToReveal == slot.id else { return }
                                        orderToReveal = nil
                                        if frame.maxX <= 0 || frame.minX >= layout.width {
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
                    .onGeometryChange(for: CGFloat?.self) { geometry in
                        if #available(iOS 18, *) { return nil }
                        return geometry.frame(in: .named("orderViewport")).minX
                    } action: { offset in
                        if let offset { legacyScrollOffset = offset }
                    }
                }
                .scrollDisabled(deliveryInProgress || promotionInProgress)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .scrollClipDisabled()
                .clipShape(HorizontalClip())
                .coordinateSpace(name: "orderViewport")
                .id(displayedBatch))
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
        .sheet(item: $replacement, onDismiss: { modalInProgress = false }) {
            replacementSheet($0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $recipePresentation, onDismiss: {
            modalInProgress = false
            focusedRequirement = recipeOrigin
            recipeOrigin = nil
        }) { presentation in
            OrderRecipePopup(
                root: presentation.root,
                store: store,
                close: { recipePresentation = nil },
                choices: presentation.groups.map { group in
                    OrderRecipePopup.Choice(cell: group.cell, detail: requirementStatus(group))
                }
            )
            .dynamicTypeSize(MergeOrbitApp.gameTextSize)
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
            .task(id: LegacyScrollState(dragging: legacyScrollDrag, offset: legacyScrollOffset)) {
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
                ForEach(requirements(order)) { group in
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
                && store.canReplaceOrder(quote.order, cost: quote.cost, now: store.gameplayTime)
        }) {
            if replacement?.id == quote.presentationID, store.replaceOrder(quote.order, cost: quote.cost) {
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

    private func cell(_ order: SupplyOrder, departing: Bool, layout: OrderCounterLayout) -> some View {
        let groups = requirements(order)
        let ready = departing || order.isReady(on: store.game.board)
        let displayedExpress = order.isExpress(at: store.now)
        let revision = store.restoreRevision
        let row = RequirementRow(layout: layout, count: groups.count)
        return GeometryReader { proxy in
            card(order, groups: groups, ready: ready, departing: departing, layout: layout, row: row) {
                guard revision == store.restoreRevision else { return }
                deliver(order, displayedExpress: displayedExpress, groups: groups, row: row,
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

    private func deliver(_ order: SupplyOrder, displayedExpress: Bool, groups: [Requirement], row: RequirementRow,
                         layout: OrderCounterLayout, frame: CGRect) {
        guard !cardInputLocked, order.isReady(on: store.game.board),
              let index = slots.firstIndex(where: { $0.id == order.id && $0.leaving == nil }) else { return }
        let previousCredits = store.game.station.credits
        guard let result = store.deliver(order, displayedExpress: displayedExpress) else { return }

        if reduced {
            presentDelivery(.finished(result))
            flushArrivals()
            deliveryTask = Task { await unlockAfterReflow() }
            return
        }

        let targets = Dictionary(uniqueKeysWithValues: groups.enumerated().map { index, group in
            (group.cell, row.artworkCenter(index: index, in: frame, portraitHeight: portraitHeight))
        })
        let guest = CGPoint(x: frame.midX,
                            y: frame.minY + layout.portraitHeight - layout.portraitDiameter / 2)
        let clock = ContinuousClock()
        let start = clock.now
        slots[index].leaving = order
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

    private func openRecipe(_ request: RecipeRequest, origin: RecipeRequest, groups: [Requirement] = []) {
        guard !cardInputLocked, let root = request.cell ?? groups.first?.cell else { return }
        modalInProgress = true
        recipeOrigin = origin
        recipePresentation = RecipePresentation(id: request, root: root, groups: groups)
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

        var direct: Bool {
            count == 1 || layout.ticketWidth >= 2 * OrderCounterLayout.touch + 4
        }

        var buttonGap: CGFloat { min(OrderCounterLayout.itemGap, layout.ticketWidth - 2 * OrderCounterLayout.touch) }

        var artworkGap: CGFloat {
            // At icon height, the opaque body occupies about 90% of the canvas width.
            max(4, (layout.ticketWidth * 0.9 - 2 * OrderCounterLayout.artwork) / 3)
        }

        private func alignment(index: Int) -> CGFloat { CGFloat(index) - CGFloat(count - 1) / 2 }

        func artworkOffset(index: Int) -> CGFloat {
            alignment(index: index) * (OrderCounterLayout.artwork + artworkGap)
        }

        func buttonArtworkOffset(index: Int) -> CGSize {
            if count == 1 { return layout.singleItemOffset }
            return CGSize(width: artworkOffset(index: index) - alignment(index: index) * (OrderCounterLayout.touch + buttonGap),
                          height: layout.itemOffsetY)
        }

        func artworkCenter(index: Int, in frame: CGRect, portraitHeight: CGFloat) -> CGPoint {
            let offset = count == 1 ? layout.singleItemOffset
                : CGSize(width: artworkOffset(index: index), height: layout.itemOffsetY)
            let x = frame.midX + offset.width
            let y = frame.minY + portraitHeight + layout.ticketHeight / 2 + offset.height
            return CGPoint(x: x, y: y)
        }
    }

    private func requirementArtwork(_ group: Requirement, departing: Bool) -> some View {
        let owned = ownedCount(group)
        return OrderProductArt(cell: group.cell)
            .frame(width: OrderCounterLayout.artwork, height: OrderCounterLayout.artwork)
            .opacity(departing || owned < group.quantity ? 0.38 : 1)
            .overlay(alignment: .bottom) {
                let count = departing ? group.quantity : min(owned, group.quantity)
                Text("\(count)/\(group.quantity)")
                    .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .frame(height: 13)
                    .background(count == group.quantity ? Color(red: 0.02, green: 0.47, blue: 0.32) : ToyPlanetSurface.ink, in: Capsule())
                    .offset(y: -2)
            }
            .accessibilityHidden(true)
    }

    private func requirementButton(_ group: Requirement, orderID: Int, departing: Bool, artworkOffset: CGSize) -> some View {
        let request = RecipeRequest(orderID: orderID, cell: group.cell)
        return Button {
            openRecipe(request, origin: request)
        } label: {
            requirementArtwork(group, departing: departing)
                .offset(artworkOffset)
                .frame(width: OrderCounterLayout.touch, height: OrderCounterLayout.touch)
                .clipped()
                .contentShape(Rectangle())
        }
        .accessibilityLabel(group.cell.orderName)
        .accessibilityValue(requirementStatus(group, departing: departing))
        .accessibilityHint("만드는 방법 보기")
        .accessibilityFocused($focusedRequirement, equals: request)
    }

    private func recipePickerButton(_ groups: [Requirement], orderID: Int, row: RequirementRow,
                                    departing: Bool) -> some View {
        let picker = RecipeRequest(orderID: orderID, cell: nil)
        return Button {
            openRecipe(picker, origin: picker, groups: groups)
        } label: {
            HStack(spacing: row.artworkGap) {
                ForEach(groups) { group in
                    requirementArtwork(group, departing: departing)
                }
            }
            .offset(y: row.layout.itemOffsetY)
            .frame(width: row.layout.ticketWidth, height: OrderCounterLayout.touch)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
        }
        .accessibilityLabel("주문 품목 제작법")
        .accessibilityValue(groups.map { "\($0.cell.orderName), \(requirementStatus($0, departing: departing))" }
            .joined(separator: ". "))
        .accessibilityHint("품목 선택")
        .accessibilityActions {
            ForEach(groups) { group in
                Button("\(group.cell.orderName) 제작법") {
                    let request = RecipeRequest(orderID: orderID, cell: group.cell)
                    openRecipe(request, origin: picker)
                }
            }
        }
        .accessibilityFocused($focusedRequirement, equals: picker)
    }

    private func guestButton(_ order: SupplyOrder, ready: Bool, departing: Bool,
                             layout: OrderCounterLayout, deliver: @escaping () -> Void) -> some View {
        let portrait = GuestPortrait(name: order.guestName)
        let responding = departing && guestResponding
        let station = store.game.station
        // 손님과 체크를 한 번의 터치로 처리하고 아래 제작법 영역은 그대로 둔다.
        let touchWidth = ready ? layout.ticketWidth : max(OrderCounterLayout.touch, layout.portraitDiameter)
        let touchHeight = max(OrderCounterLayout.touch, layout.portraitHeight)
        let activation = OrderGuestActivation(order: order, ready: ready,
                                              enabled: !cardInputLocked)
        let isCurrent = {
            orders.first(where: { $0.id == order.id }) == order
                && order.isReady(on: store.game.board) == ready
        }
        let details = {
            if isCurrent() { openDetails(order) }
        }
        let tap = {
            guard isCurrent() else { return }
            if ready { deliver() }
            else { openDetails(order) }
        }
        return portrait
            .frame(width: layout.portraitDiameter, height: layout.portraitDiameter)
            .overlay(alignment: .topTrailing) { guestBadge(order) }
            .overlay {
                Circle()
                    .strokeBorder(ToyPlanetPanels.panelMint.opacity(ready ? 1 : 0.55), lineWidth: ready ? 4 : 1)
                    .allowsHitTesting(false)
            }
            .rotationEffect(.degrees(responding ? 7 : 0))
            .offset(y: responding ? 3 : 0)
            .frame(width: touchWidth, height: layout.portraitHeight, alignment: .bottom)
            .overlay(alignment: .bottomTrailing) {
                if ready && !departing {
                    ClayCheckBadge(size: layout.readyBadgeSize)
                        .padding([.trailing, .bottom], 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.identity)
                }
            }
            .accessibilityHidden(true)
            .overlay(alignment: .bottom) {
                OrderGuestTouch(activation: activation, tap: tap, details: details)
                    .frame(width: touchWidth, height: touchHeight)
                    .accessibilityRepresentation {
                        Button(action: tap) {
                            Color.clear.frame(width: touchWidth, height: touchHeight)
                        }
                        .accessibilityLabel(ready ? "\(portrait.displayName)에게 건네기" : "\(portrait.displayName) 주문 상세")
                        .accessibilityAction(named: Text("주문 상세"), details)
                        .accessibilityHint(ready ? "길게 눌러 주문 상세 열기" : "주문 상세 열기")
                        .accessibilityIdentifier(ready ? "deliver-\(order.id)" : "guest-\(order.id)")
                        .accessibilityValue(orderStatus(order, ready: ready)
                                            + (station.affinityUnlocked ? ", 호감도 \(station.affinity.hearts(order.guest))단계" : ""))
                        .disabled(!activation.enabled)
                    }
            }
    }

    private func guestBadge(_ order: SupplyOrder) -> some View {
        let express = order.isExpress(at: store.now)
        let remaining = order.expressUntil?.timeIntervalSince(store.now) ?? 0
        let fraction = CGFloat(min(1, max(0, remaining / StationProgress.expressWindow)))
        let badge: String? = order.isFinale ? "sparkles" : express ? "timer" : order.isDaily ? "calendar" : nil
        return Group {
            if express {
                Image(decorative: "clay-timer").resizable().scaledToFit()
            } else if let badge {
                Image(systemName: badge)
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(order.isDaily ? ToyPlanetPanels.panelGold : ToyPlanetSurface.cream, in: Circle())
            }
        }
        .frame(width: 16, height: 16)
        .overlay {
            if express {
                Circle().trim(from: 0, to: fraction)
                    .stroke(ToyPlanetSurface.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }

    private func openDetails(_ order: SupplyOrder) {
        guard !cardInputLocked, orders.contains(where: { $0.id == order.id }) else { return }
        modalInProgress = true
        replacement = ReplacementPresentation(order: order)
    }

    private func card(_ order: SupplyOrder, groups: [Requirement], ready: Bool, departing: Bool,
                      layout: OrderCounterLayout, row: RequirementRow, deliver: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            guestButton(order, ready: ready, departing: departing,
                        layout: layout, deliver: deliver)
            Group {
                if row.direct {
                    HStack(spacing: row.buttonGap) {
                        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                            requirementButton(group, orderID: order.id, departing: departing,
                                              artworkOffset: row.buttonArtworkOffset(index: index))
                        }
                    }
                } else {
                    recipePickerButton(groups, orderID: order.id, row: row, departing: departing)
                }
            }
            .frame(width: layout.ticketWidth, height: layout.ticketHeight)
            .background {
                let ticket = Image(decorative: "clay-order-ticket").resizable()
                ticket
                    .overlay {
                        if ready && !departing {
                            ticket
                                .overlay {
                                    LinearGradient(colors: [
                                        Color(red: 193 / 255, green: 1, blue: 228 / 255),
                                        Color(red: 128 / 255, green: 237 / 255, blue: 193 / 255)
                                    ], startPoint: .top, endPoint: .bottom)
                                    .blendMode(.multiply)
                                }
                                .compositingGroup()
                                .mask { ticket }
                                .opacity(0.73)
                                .transition(.identity)
                        }
                    }
                    .frame(width: layout.ticketWidth, height: layout.artworkHeight)
                    .offset(y: layout.artworkOffset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .disabled(cardInputLocked)
        .accessibilityElement(children: .contain)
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
        recognizer.observeDeactivation()
        return recognizer
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let recognizer = context.coordinator
        recognizer.configure(activation: activation, tap: tap, details: details)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: OrderGuestRecognizer) {
        coordinator.stopObservingDeactivation()
        uiView.removeGestureRecognizer(coordinator)
    }
}

private final class OrderGuestRecognizer: UIGestureRecognizer {
    private static let holdDuration: TimeInterval = 0.4
    private static let movementLimit: CGFloat = 10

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
        guard UIApplication.shared.applicationState == .active,
              let window = view?.window else { return false }
        return window.windowScene.map { $0.activationState == .foregroundActive } ?? true
    }

    func observeDeactivation() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(appWillDeactivate(_:)),
                           name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneWillDeactivate(_:)),
                           name: UIScene.willDeactivateNotification, object: nil)
    }

    func stopObservingDeactivation() {
        NotificationCenter.default.removeObserver(self)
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
    let title: Text
    var titleFocus: AccessibilityFocusState<Bool>.Binding?
    let close: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var contentHeight: CGFloat?

    var body: some View {
        VStack(spacing: 0) {
            ClayPopupHeader(spacing: 8, pushesClose: false, close: CloseButton(size: .compact, action: close)) {
                if let back {
                    control("뒤로", symbol: "chevron.backward", fill: ToyPlanetPanels.lavender, action: back)
                } else {
                    Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                }
                if let titleFocus {
                    heading.accessibilityFocused(titleFocus)
                } else {
                    heading
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                content()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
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
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
    }

    private var heading: some View {
        title.font(.jua(.title3))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }

    private func control(_ title: String, symbol: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .frame(width: 44, height: 44)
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
    private let opensMachines: Bool

    private enum Destination: Hashable {
        case machine(ProcessingMachine)
        case product(Cell)
    }

    init(root: Item, generatorChains: Set<ItemChain>, close: @escaping () -> Void,
         recipe: @escaping (Item) -> OrderRecipe = { _ in .catalog }) {
        self.root = .item(root)
        self.generatorChains = generatorChains
        self.close = close
        self.recipe = recipe
        choices = []
        store = nil
        opensMachines = false
    }

    init(root: Cell, store: GameStore, close: @escaping () -> Void, choices: [Choice] = []) {
        self.root = root
        generatorChains = store.game.board.generatorChains
        self.close = close
        self.choices = choices
        self.store = store
        recipe = { _ in .catalog }
        opensMachines = false
    }

    init(processing store: GameStore, close: @escaping () -> Void) {
        root = .empty
        generatorChains = store.game.board.generatorChains
        self.close = close
        recipe = { _ in .catalog }
        choices = []
        self.store = store
        opensMachines = true
    }

    static func opensRecipe(_ cell: Cell) -> Bool {
        switch cell {
        case .item, .processed: true
        case .kitchen(let item):
            item.production != nil || item.recipe != nil
        case .converted: true
        default: false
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

    @AccessibilityFocusState private var titleFocused: Bool
    @State private var path: [Destination] = []
    @State private var machineQuery = ""
    @FocusState private var searchFocused: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    private var product: Cell {
        if case .product(let cell) = path.last { return cell }
        return root
    }
    private var choosing: Bool { !choices.isEmpty && path.isEmpty }

    private var title: String {
        if choosing { return "제작법을 볼 품목" }
        if case .machine(let machine) = path.last { return machine.displayName }
        if opensMachines && path.isEmpty { return "가공 기기" }
        if case .item(let item) = product {
            if case .processing(let machine, _, _) = recipe(item) { return machine }
            return itemTitle(item)
        }
        return product.orderName
    }

    var body: some View {
        OrderPopup(scrollID: AnyHashable(path), back: path.isEmpty ? nil : { path.removeLast() },
                   title: Text(title), titleFocus: $titleFocused, close: close) {
            LazyVStack(spacing: 12) {
                if choosing {
                    ForEach(choices) { choice in
                        productButton(choice.cell, detail: choice.detail)
                    }
                } else if let store, opensMachines, path.isEmpty {
                    ProcessingMachineGrid(store: store) {
                        machineQuery = ""
                        path.append(.machine($0))
                    }
                } else if let store, case .machine(let machine) = path.last {
                    machineRecipes(machine, store: store)
                } else {
                    recipeContent
                }
            }
        }
        .background { ModalBackdrop(dismiss: close) }
        .onAppear { titleFocused = true }
        .onChange(of: path) { titleFocused = true }
    }

    @ViewBuilder private var recipeContent: some View {
        switch product {
        case .item(let item):
            switch recipe(item) {
            case .catalog:
                if let store, let outputID = ProductionCatalog.id(forLegacy: item),
                   let machine = ProcessingMachine.kitchenMachine(for: outputID) {
                    kitchenRecipe(outputID, machine: machine, store: store)
                }
                if item.chain == .hydrofarm, let entry = HydroFarmStages.entry(of: product) {
                    source(for: item.chain)
                    HydroFarmIngredientRecipeView(entry: entry)
                } else if let id = ProductionCatalog.id(forLegacy: item),
                          let entry = ProductionCatalog.entry(id: id),
                          let origin = Self.stageGridSource(for: entry.line) {
                    stageSource(origin, line: entry.line)
                    productionStages(currentEntry: entry)
                } else {
                    source(for: item.chain)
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
            if let store {
                GreenhouseProcessingView(
                    store: store, item: item,
                    openIngredient: { path.append(.product(.item($0))) },
                    openActiveRecipe: { path.append(.product(.processed($0))) },
                    openKitchenRecipe: { open($0) }
                )
                .id(item)
            }
        case .kitchen(let item):
            if let entry = item.production, let origin = Self.stageGridSource(for: entry.line) {
                stageSource(origin, line: entry.line)
                productionStages(currentEntry: entry)
            } else if let entry = HydroFarmStages.entry(of: product) {
                HydroFarmIngredientRecipeView(entry: entry)
            } else if let entry = item.production {
                Text("생산원 · \(entry.line.generatorName) · \(entry.line.lineName) 계열")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                productionStages(currentEntry: entry)
            } else if let store, let machine = ProcessingMachine.kitchenMachine(for: item.id) {
                kitchenRecipe(item.id, machine: machine, store: store)
            }
        case .converted(.beet):
            BeetRecipeView()
        case .converted(let ingredient):
            conversionRecipe(ingredient)
        default:
            EmptyView()
        }
    }

    private func kitchenRecipe(_ outputID: String, machine: ProcessingMachine, store: GameStore) -> some View {
        KitchenRecipeView(
            store: store, outputID: outputID, output: product, machine: machine,
            openIngredient: { open($0) },
            openActiveRecipe: { open($0) }
        )
        .id(outputID)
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

    /// 같은 화면을 연속으로 쌓지 않는다.
    private func open(_ cell: Cell) {
        guard path.last != .product(cell) else { return }
        searchFocused = false
        path.append(.product(cell))
    }

    private func machineRecipes(_ machine: ProcessingMachine, store: GameStore) -> some View {
        let query = KitchenCatalogBrowser.normalize(machineQuery)
        let recipes = KitchenCatalogBrowser.entries.filter {
            ProcessingMachine.kitchenMachine(for: $0.id) == machine
                && (query.isEmpty || KitchenCatalogBrowser.normalize($0.name).contains(query))
        }
        let kitchenID = store.game.kitchenProcessingOutputID(for: machine)
        let activeID = kitchenID ?? store.game.processingItem(for: machine)?.rawValue

        return LazyVStack(spacing: 8) {
            machineSearchField
            if recipes.isEmpty {
                Text("검색 결과가 없어요.")
                    .font(.footnote)
            }
            ForEach(recipes) { entry in
                if let cell = Cell(ingredientID: entry.id) {
                    if entry.id == activeID {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            let job = store.processingJob(for: machine, at: store.gameplayTime)
                            productButton(cell, detail: job.phaseText)
                                .accessibilityLabel(entry.name)
                                .accessibilityValue(job.spokenPhaseText)
                        }
                    } else if case .processed(let item) = cell {
                        productButton(cell, detail: store.game.isProcessingUnlocked(item)
                                      ? nil : ProcessingPresentation.unlockText(for: item))
                    } else {
                        productButton(cell, detail: store.game.isKitchenProcessingUnlocked(entry.id)
                                      ? nil : "\(machine.unlockBuildingName) 완공 시 해금")
                    }
                }
            }
        }
    }

    private var machineSearchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .accessibilityHidden(true)
            TextField("가공품 이름 검색", text: $machineQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
            if !machineQuery.isEmpty {
                Button {
                    machineQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 44)
        .background { ClaySurface(radius: 14, tone: .mint, elevation: .low) }
    }

    private func recipePanel<Inputs: View>(
        result: Item, @ViewBuilder inputs: () -> Inputs
    ) -> some View {
        VStack(spacing: 10) {
            inputs()
            Image(systemName: "arrow.down")
                .foregroundStyle(ToyPlanetPanels.panelInk)
                .accessibilityHidden(true)
            productRow(.item(result), detail: "결과", symbol: nil)
        }
    }

    @ViewBuilder private func stageSource(_ origin: StageSource, line: ProductionLine) -> some View {
        switch origin {
        case .chain(let chain): source(for: chain, line: line)
        case .mill: millSource(line: line)
        }
    }

    private func millSource(line: ProductionLine) -> some View {
        let name = Text(line.generatorName).font(.jua(.subheadline))
        let game = store?.game
        let availability: String
        if game?.isMillPending == true {
            availability = " · 완공, 보드 빈칸 대기"
        } else if let game, game.millPosition == nil {
            availability = " · 잠김 (3장 빛버섯 정원 완공)"
        } else {
            availability = ""
        }
        let percent = line == .dough ? MillProduction.doughPercent : MillProduction.noodlePercent
        let probability = game?.millPosition != nil ? " · 생산 확률 \(percent)%" : ""
        return Text("생산원 · \(name)\(availability)\n\(line.lineName) 계열\(probability)")
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func source(for chain: ItemChain, line: ProductionLine? = nil) -> some View {
        let name = Text(chain.generatorName).font(.jua(.subheadline))
        let ownedChains = store?.game.board.generatorChains ?? generatorChains
        let availability: String
        if store?.game.pendingGeneratorChains.contains(chain) == true {
            availability = " · 완공, 보드 빈칸 대기"
        } else if let building = chain.generatorUnlockBuildingName, !ownedChains.contains(chain) {
            availability = " · 잠김 (\(chain.unlockChapter)장 \(building) 완공)"
        } else {
            availability = ""
        }
        let detail: String
        if chain == .cometTank, let line {
            let percent: Int? = switch line {
            case .drink: CometTankProduction.drinkPercent
            case .iceCream: CometTankProduction.iceCreamPercent
            default: nil
            }
            let probability: String
            if let percent, let store, store.game.chapter >= chain.unlockChapter,
               ownedChains.contains(chain) {
                probability = " · 생산 확률 \(percent)%"
            } else {
                probability = ""
            }
            detail = "\(availability)\n\(line.lineName) 계열\(probability)"
        } else if let line {
            detail = " · \(line.lineName) 계열" + availability
        } else {
            detail = availability
        }
        return Text("생산원 · \(name)\(detail)")
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func productionStages(currentEntry: ProductionEntry) -> some View {
        ProductionStageGrid(stages: ProductionCatalog.entries.filter { $0.line == currentEntry.line },
                            currentEntry: currentEntry)
    }

    private func stages(for item: Item) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(item.chain.itemNames.indices, id: \.self) { index in
                let stage = Item(chain: item.chain, level: index + 1)
                let required = stage == item
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay { art(stage.assetName) }
                    .clayTile(fill: ToyPlanetPanels.lavender, border: ToyPlanetPanels.panelGold,
                              borderWidth: required ? 3 : 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(itemTitle(stage))
                    .accessibilityAddTraits(required ? .isSelected : [])
            }
        }
        .frame(maxWidth: 4 * 64 + 3 * 8)
    }

    private func productButton(_ cell: Cell, detail: String? = nil) -> some View {
        Button { open(cell) } label: {
            productRow(cell, detail: detail, symbol: "chevron.right")
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityHint("만드는 방법 보기")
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

    private func art(_ name: String) -> some View {
        ItemArt(name: name)
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
    }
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
