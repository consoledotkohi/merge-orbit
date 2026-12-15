import SwiftUI
import MergeOrbitCore

/// 납품 연출 순서. 보상 비행(RewardFlight)과 카드 당김이 같은 시계를 쓴다.
private enum DeliveryTiming {
    /** 완료 카드가 살짝 부풀며 기우는 준비 동작 */
    static let windUp: Duration = .milliseconds(90)
    /** 카드가 위로 날아가는 시간 */
    static let launch: Double = 0.3
    /** 탭부터 빈자리를 당기기까지. 보상 문구가 카드 줄 위로 올라간 뒤에 당긴다. */
    static func hold(reduced: Bool, leveledUp: Bool) -> Duration {
        reduced ? .milliseconds(leveledUp ? 1_850 : 1_150) : .milliseconds(750)
    }
    /** 당김이 자리 잡은 뒤 새 카드를 붙인다 */
    static func settle(reduced: Bool) -> Duration { .milliseconds(reduced ? 120 : 300) }
    /** 보상 아이템이 보드에서 카드 자리로 날아오는 시간 (카드가 떠난 뒤 도착) */
    static let rewardFlight: Double = 0.4
    /** 보상 문구가 카드 줄 위로 떠오르는 거리 */
    static let rewardRise: CGFloat = 84
}

private struct OrderCounterLayout {
    static let spacing: CGFloat = 6
    // Allow for pixel rounding in the accessibility frame.
    static let touch: CGFloat = 45
    static let itemGap: CGFloat = 3
    static let compactArtwork: CGFloat = 28
    static let roomyArtwork: CGFloat = 32
    static let roomyPickerWidth: CGFloat = roomyArtwork * 3 + itemGap * 2 + 12

    let width: CGFloat
    let portraitHeight: CGFloat
    let ticketHeight: CGFloat
    var minimumTicketWidth = 2 * Self.touch

    var portraitDiameter: CGFloat { min(portraitHeight + 10, ticketWidth * 0.94) }
    var ticketWidth: CGFloat { max(minimumTicketWidth, (width - 2 * Self.spacing) / 3) }
}

private enum OrderCounterColor {
    static let ink = Color(red: 0.28, green: 0.16, blue: 0.40)
    static let cream = Color(red: 1, green: 0.97, blue: 0.90)
    static let rose = Color(red: 0.93, green: 0.79, blue: 0.89)
    static let gold = Color(red: 1, green: 201.0 / 255, blue: 77.0 / 255)
}

struct OrderStrip: View {
    static var minimumTicketHeight: CGFloat { OrderCounterLayout.touch }

    let store: GameStore
    let portraitHeight: CGFloat
    let ticketHeight: CGFloat
    let delivered: (Delivery, CGPoint) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var replacement: SupplyOrder?
    @State private var recipePresentation: RecipePresentation?
    @State private var recipeOrigin: RecipeRequest?
    @AccessibilityFocusState private var focusedRequirement: RecipeRequest?
    /** 화면에 그리는 카드 순서. 떠나는 카드는 스냅샷을 들고 빈자리를 지킨다. */
    @State private var slots: [Slot]
    @State private var windingUp: Set<Int> = []
    @State private var launched: Set<Int> = []
    @State private var tasks: [Int: Task<Void, Never>] = [:]

    init(store: GameStore, portraitHeight: CGFloat, ticketHeight: CGFloat, delivered: @escaping (Delivery, CGPoint) -> Void) {
        self.store = store
        self.portraitHeight = portraitHeight
        self.ticketHeight = ticketHeight
        self.delivered = delivered
        _slots = State(initialValue: store.game.station.displayOrders.map { Slot(id: $0.id) })
    }

    private struct Slot: Identifiable, Equatable {
        let id: Int
        var leaving: SupplyOrder?
    }

    private struct RecipeRequest: Hashable {
        let orderID: Int
        let item: Item?
    }

    private struct RecipePresentation: Identifiable {
        let id: RecipeRequest
        let root: Item
        let groups: [Requirement]
    }

    private var hasModal: Bool { recipePresentation != nil || replacement != nil }

    private var orders: [SupplyOrder] { store.game.station.displayOrders }

    @ScaledMetric(relativeTo: .caption2) private var badgeSize: CGFloat = 11

    private struct Requirement: Identifiable {
        let item: Item
        var quantity: Int
        var id: Item { item }
    }

    private func requirements(_ order: SupplyOrder) -> [Requirement] {
        var groups: [Requirement] = []
        for item in order.items {
            if let index = groups.firstIndex(where: { $0.item == item }) {
                groups[index].quantity += 1
            } else {
                groups.append(Requirement(item: item, quantity: 1))
            }
        }
        return groups
    }

    private var height: CGFloat { portraitHeight + ticketHeight }

    var body: some View {
        GeometryReader { proxy in
            let layout = OrderCounterLayout(width: proxy.size.width, portraitHeight: portraitHeight, ticketHeight: ticketHeight)
            ScrollView(.horizontal) {
                HStack(spacing: OrderCounterLayout.spacing) {
                    ForEach(slots) { slot in
                        if let order = slot.leaving ?? orders.first(where: { $0.id == slot.id }) {
                            let cardLayout = order.isFinale
                                ? OrderCounterLayout(width: layout.width, portraitHeight: portraitHeight,
                                                     ticketHeight: ticketHeight, minimumTicketWidth: 158)
                                : layout
                            cell(order, departing: slot.leaving != nil, layout: cardLayout)
                        }
                    }
                }
                .scrollTargetLayout()
                .frame(minWidth: layout.width)
            }
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollClipDisabled()
            .clipShape(HorizontalClip())
            .id(store.game.station.orderBatch.number)
        }
        .frame(height: height)
        .onChange(of: orders.map(\.id)) { flushArrivals() }
        .onAppear { settleImmediately() }
        .onDisappear { settleImmediately() }
        .sheet(item: $replacement) {
            replacementSheet($0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $recipePresentation, onDismiss: {
            focusedRequirement = recipeOrigin
            recipeOrigin = nil
        }) { presentation in
            OrderRecipePopup(
                root: presentation.root,
                generatorChains: store.game.board.generatorChains,
                close: { recipePresentation = nil },
                choices: presentation.groups.map { group in
                    OrderRecipePopup.Choice(item: group.item, detail: requirementStatus(group))
                }
            )
            .dynamicTypeSize(MergeOrbitApp.gameTextSize)
            .presentationBackground(.clear)
            .interactiveDismissDisabled()
        }
    }

    private func replacementSheet(_ order: SupplyOrder) -> some View {
        let now = store.now
        let station = store.game.station
        let reward = station.reward(for: order, at: now)
        let waiting = order.replacementCost(at: now) > 0
        let paid = SupplyOrder.paidReplacementCost
        let left = max(0, Int(ceil(order.freeReplacementAt.timeIntervalSince(now))))
        let name = GuestPortrait(name: order.guestName).displayName
        let managedOrder = orders.contains { $0.id == order.id }

        return OrderPopup(close: { replacement = nil }) {
            VStack(alignment: .leading, spacing: 14) {
                Text(name).font(.jua(.title3)).accessibilityAddTraits(.isHeader)
                Text(orderStatus(order, ready: order.isReady(on: store.game.board)))
                if station.affinityUnlocked {
                    GuestAffinity(name: order.guestName,
                                  stage: station.affinity.hearts(order.guest),
                                  isResident: station.isResident(order.guest))
                }
                ForEach(requirements(order)) { group in
                    let owned = store.game.board.count(of: group.item)
                    let discovery = store.game.discovered.contains(group.item) ? "" : " · 미발견"
                    let itemName = Text(group.item.name).font(.jua(.body))
                    let quantity = group.quantity == 1 ? "" : " ×\(group.quantity)"
                    Text("\(itemName)\(quantity) · 보유 \(owned)개\(discovery)")
                }
                Text("금화 \(reward.credits) · 경험치 \(reward.experience)")
                if reward.darkMatter > 0 {
                    Text("다이아 \(reward.darkMatter)개")
                }
                if managedOrder && !order.isFinale {
                    if waiting {
                        Text("무료 교체까지 \(left / 60):\(String(format: "%02d", left % 60))")
                            .monospacedDigit()
                            .accessibilityLabel("무료 교체까지 \(left)초")
                        if !store.game.board.isStuck {
                            Text("보유 금화 \(station.credits)")
                            OrderPopupAction(title: "금화 \(paid)개로 바로 교체", includesPrice: true, fill: OrderCounterColor.gold) {
                                if store.replaceOrder(id: order.id, maxCost: paid) { replacement = nil }
                            }
                            .disabled(paid > station.credits)
                        }
                    } else {
                        OrderPopupAction(title: "무료 교체", fill: OrderPopupStyle.mint) {
                            if store.replaceOrder(id: order.id, maxCost: 0) { replacement = nil }
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background { Color.black.opacity(0.42).ignoresSafeArea() }
        .presentationBackground(.clear)
        .presentationDetents([.large])
    }

    private func orderStatus(_ order: SupplyOrder, ready: Bool) -> String {
        var status = [order.isFinale ? "피날레 주문" : order.isDaily ? "일일 주문" : "주문"]
        if order.isExpress(at: store.now), let until = order.expressUntil {
            let seconds = Int(ceil(until.timeIntervalSince(store.now)))
            status.append("급행 \(seconds / 60)분 \(seconds % 60)초 남음")
        }
        status.append(ready ? "납품 가능" : "품목 준비 중")
        return status.joined(separator: ", ")
    }

    private func cell(_ order: SupplyOrder, departing: Bool, layout: OrderCounterLayout) -> some View {
        let groups = requirements(order)
        let ready = departing || order.isReady(on: store.game.board)
        let winding = windingUp.contains(order.id)
        let gone = launched.contains(order.id)
        let motion = !reduced
        return GeometryReader { proxy in
            card(order, groups: groups, ready: ready, departing: departing, layout: layout) {
                deliver(order, frame: proxy.frame(in: .named("station")))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
            .frame(width: layout.ticketWidth, height: height)
            .contentShape(Rectangle())
            .scaleEffect(motion ? (gone ? 0.82 : winding ? 1.07 : 1) : 1, anchor: .bottom)
            .rotationEffect(.degrees(motion ? (gone ? -10 : winding ? -3 : 0) : 0), anchor: .bottom)
            .offset(y: motion ? (gone ? -height * 1.2 : winding ? -5 : 0) : 0)
            .brightness(motion && winding && !gone ? 0.18 : 0)
            .opacity(gone ? 0 : 1)
            .zIndex(departing ? 1 : 0)
            .allowsHitTesting(!departing)
            .transition(reduced ? .opacity : .asymmetric(
                insertion: .modifier(active: Arrival(progress: 0), identity: Arrival(progress: 1)),
                removal: .opacity
            ))
            .accessibilityHidden(departing)
    }

    // MARK: 납품 연출

    /** 납품은 탭 즉시 한 번만 처리하고, 화면은 떠나는 카드 스냅샷으로 연출한다. */
    private func deliver(_ order: SupplyOrder, frame: CGRect) {
        guard !hasModal, tasks[order.id] == nil,
              let index = slots.firstIndex(where: { $0.id == order.id && $0.leaving == nil }),
              let result = store.deliver(orderID: order.id) else { return }
        delivered(result, CGPoint(x: frame.midX, y: frame.midY))
        if result.completedOrderBatch != nil {
            clearDepartures()
            flushArrivals(newBatch: true)
        } else if reduced {
            flushArrivals()
        } else {
            slots[index].leaving = order
            tasks[order.id] = Task { await depart(order.id, leveledUp: result.leveledUp) }
        }
    }

    private func depart(_ id: Int, leveledUp: Bool) async {
        if reduced {
            withAnimation(.easeOut(duration: 0.2)) { _ = launched.insert(id) }
        } else {
            withAnimation(.spring(duration: 0.14, bounce: 0.5)) { _ = windingUp.insert(id) }
            try? await Task.sleep(for: DeliveryTiming.windUp)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: DeliveryTiming.launch)) { _ = launched.insert(id) }
        }
        try? await Task.sleep(for: DeliveryTiming.hold(reduced: reduced, leveledUp: leveledUp) - DeliveryTiming.windUp)
        guard !Task.isCancelled else { return }

        withAnimation(reduced ? nil : .spring(duration: 0.42, bounce: 0.22)) {
            slots.removeAll { $0.id == id }
        }
        windingUp.remove(id)
        launched.remove(id)
        try? await Task.sleep(for: DeliveryTiming.settle(reduced: reduced))
        guard !Task.isCancelled else { return }
        tasks[id] = nil
        flushArrivals()
    }

    private func flushArrivals(newBatch: Bool = false) {
        guard tasks.isEmpty else { return }
        let next = orders.map { Slot(id: $0.id) }
        guard next != slots else { return }
        let animation: Animation? = reduced ? nil
            : newBatch ? .easeOut(duration: 0.22) : .spring(duration: 0.5, bounce: 0.38)
        let hasNewOrders = next.contains { new in !slots.contains { $0.id == new.id } }
        withAnimation(animation) { slots = next }
        if hasNewOrders, !reduced { Haptics.land() }
    }

    private func clearDepartures() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        windingUp = []
        launched = []
    }

    /** 화면을 떠나거나 돌아오면 남은 연출을 버리고 모델 상태로 맞춘다. */
    private func settleImmediately() {
        clearDepartures()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { slots = orders.map { Slot(id: $0.id) } }
    }

    private func openRecipe(_ request: RecipeRequest, origin: RecipeRequest, groups: [Requirement] = []) {
        guard !hasModal, let root = request.item ?? groups.first?.item else { return }
        recipeOrigin = origin
        recipePresentation = RecipePresentation(id: request, root: root, groups: groups)
    }

    private func requirementStatus(_ group: Requirement, departing: Bool = false) -> String {
        let owned = departing ? group.quantity : store.game.board.count(of: group.item)
        let availability = owned >= group.quantity ? ", 준비 완료" : ""
        let discovery = store.game.discovered.contains(group.item) ? "" : ", 미발견"
        return "필요 \(group.quantity)개, 보유 \(owned)개" + availability + discovery
    }

    private func requirementArtwork(_ group: Requirement, size: CGFloat, departing: Bool) -> some View {
        let owned = departing ? group.quantity : store.game.board.count(of: group.item)
        return ItemArt(name: group.item.assetName)
            .frame(width: size, height: size)
            .shadow(color: OrderCounterColor.ink.opacity(0.5), radius: 0.7, y: 1)
            .overlay(alignment: .top) {
                if group.quantity > 1 {
                    Text("×\(group.quantity)")
                        .font(.system(size: min(badgeSize, 15), weight: .heavy, design: .rounded))
                        .fixedSize()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 3)
                        .background(OrderCounterColor.ink, in: Capsule())
                }
            }
            .frame(height: OrderCounterLayout.touch)
            .overlay(alignment: .bottomTrailing) {
                if owned >= group.quantity {
                    Image(decorative: "clay-check")
                        .resizable().scaledToFit()
                        .frame(width: min(16, size * 0.7), height: min(16, size * 0.7))
                        .padding(.bottom, 1)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityHidden(true)
    }

    private func requirementButton(_ group: Requirement, orderID: Int, size: CGFloat, departing: Bool) -> some View {
        let request = RecipeRequest(orderID: orderID, item: group.item)
        return Button {
            guard !departing else { return }
            openRecipe(request, origin: request)
        } label: {
            requirementArtwork(group, size: size, departing: departing)
                .frame(width: OrderCounterLayout.touch, height: OrderCounterLayout.touch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(group.item.name)
        .accessibilityValue(requirementStatus(group, departing: departing))
        .accessibilityHint("만드는 방법 보기")
        .accessibilityFocused($focusedRequirement, equals: request)
    }

    private func recipePickerButton(_ groups: [Requirement], orderID: Int, width: CGFloat,
                                    departing: Bool, showsAll: Bool) -> some View {
        let picker = RecipeRequest(orderID: orderID, item: nil)
        let visible = showsAll ? groups[...] : groups.prefix(groups.count > 3 ? 2 : 3)
        let more = groups.count - visible.count
        let target = width >= OrderCounterLayout.roomyPickerWidth
            ? OrderCounterLayout.roomyArtwork : OrderCounterLayout.compactArtwork
        let columns = CGFloat(visible.count + (more > 0 ? 1 : 0))
        let gap = OrderCounterLayout.itemGap
        let artwork = max(0, min(target, (width - 4 - gap * (columns - 1)) / columns))
        return Button {
            guard !departing else { return }
            openRecipe(picker, origin: picker, groups: groups)
        } label: {
            HStack(spacing: gap) {
                ForEach(visible) { group in
                    requirementArtwork(group, size: artwork, departing: departing)
                }
                if more > 0 {
                    Text("+\(more)")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(OrderCounterColor.ink)
                        .frame(width: artwork)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: OrderCounterLayout.touch)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
        }
        .accessibilityLabel("주문 품목 제작법")
        .accessibilityValue(groups.map { "\($0.item.name), \(requirementStatus($0, departing: departing))" }
            .joined(separator: ". "))
        .accessibilityHint("품목 선택")
        .accessibilityActions {
            ForEach(groups) { group in
                Button("\(group.item.name) 제작법") {
                    guard !departing else { return }
                    let request = RecipeRequest(orderID: orderID, item: group.item)
                    openRecipe(request, origin: picker)
                }
            }
        }
        .accessibilityFocused($focusedRequirement, equals: picker)
    }

    private func guestButton(_ order: SupplyOrder, ready: Bool, layout: OrderCounterLayout) -> some View {
        let portrait = GuestPortrait(name: order.guestName)
        let express = order.isExpress(at: store.now)
        let remaining = order.expressUntil?.timeIntervalSince(store.now) ?? 0
        let fraction = CGFloat(min(1, max(0, remaining / StationProgress.expressWindow)))
        let badge = order.isFinale ? "sparkles" : express ? "timer" : order.isDaily ? "calendar" : "arrow.clockwise"
        let station = store.game.station
        return Button {
            if !hasModal { replacement = order }
        } label: {
            portrait
                .frame(width: layout.portraitDiameter, height: layout.portraitDiameter)
                .overlay(alignment: .topTrailing) {
                    Group {
                        if express {
                            Image(decorative: "clay-timer").resizable().scaledToFit()
                        } else {
                            Image(systemName: badge)
                                .font(.system(size: 8, weight: .black))
                                .foregroundStyle(OrderCounterColor.ink)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(order.isDaily ? OrderCounterColor.gold : OrderCounterColor.cream,
                                            in: Circle())
                        }
                    }
                        .frame(width: 16, height: 16)
                        .overlay {
                            if express {
                                Circle().trim(from: 0, to: fraction)
                                    .stroke(OrderCounterColor.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            }
                        }
                }
                .frame(width: layout.ticketWidth, height: layout.portraitHeight, alignment: .top)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .accessibilityLabel(order.isFinale ? "\(portrait.displayName) 피날레 주문 상세" : "\(portrait.displayName) 주문 상세 및 교체")
        .accessibilityValue(orderStatus(order, ready: ready)
                            + (station.affinityUnlocked ? ", 호감도 \(station.affinity.hearts(order.guest))단계" : ""))
    }

    private func deliveryButton(_ order: SupplyOrder, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(decorative: "clay-check")
                .resizable().scaledToFit()
                .frame(width: 34, height: 34)
                .frame(width: OrderCounterLayout.touch, height: OrderCounterLayout.touch)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .accessibilityLabel("\(GuestPortrait(name: order.guestName).displayName)에게 납품")
        .accessibilityIdentifier("deliver-\(order.id)")
    }

    private func card(_ order: SupplyOrder, groups: [Requirement], ready: Bool, departing: Bool,
                      layout: OrderCounterLayout, deliver: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            guestButton(order, ready: ready, layout: layout)
            HStack(spacing: 0) {
                let itemWidth = layout.ticketWidth - (ready ? OrderCounterLayout.touch : 0)
                ticket(order, groups: groups, departing: departing, width: itemWidth)
                if ready {
                    deliveryButton(order, action: deliver)
                }
            }
            .frame(height: layout.ticketHeight)
            .background {
                Image(decorative: ready ? "clay-order-ready" : "clay-order-ticket")
                    .resizable()
                    .frame(height: layout.ticketHeight + 4)
                    .offset(y: 1)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func ticket(_ order: SupplyOrder, groups: [Requirement], departing: Bool,
                        width: CGFloat) -> some View {
        let directWidth = CGFloat(groups.count) * (OrderCounterLayout.touch + OrderCounterLayout.itemGap)
            - OrderCounterLayout.itemGap
        if groups.count <= 3, directWidth <= width {
            HStack(spacing: OrderCounterLayout.itemGap) {
                ForEach(groups) { group in
                    requirementButton(group, orderID: order.id,
                                      size: groups.count == 1 ? 34 : OrderCounterLayout.roomyArtwork,
                                      departing: departing)
                }
            }
            .frame(width: width, height: OrderCounterLayout.touch)
        } else {
            recipePickerButton(groups, orderID: order.id, width: width, departing: departing, showsAll: order.isFinale)
                .frame(width: width, height: OrderCounterLayout.touch)
        }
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

private enum OrderPopupStyle {
    static let ink = Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255)
    static let cream = Color(red: 255 / 255, green: 246 / 255, blue: 232 / 255)
    static let edge = Color(red: 228 / 255, green: 211 / 255, blue: 243 / 255)
    static let tile = Color(red: 241 / 255, green: 232 / 255, blue: 251 / 255)
    static let mint = Color(red: 170 / 255, green: 231 / 255, blue: 202 / 255)
}

private struct OrderPopup<Content: View>: View {
    var scrollID: [Item] = []
    var back: (() -> Void)?
    let close: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var contentHeight: CGFloat?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let back {
                    control("뒤로", symbol: "chevron.backward", fill: OrderPopupStyle.tile, action: back)
                }
                Spacer(minLength: 8)
                CloseButton(size: .compact, action: close)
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
        .foregroundStyle(OrderPopupStyle.ink)
        .background { ClaySurface(radius: 28) }
        .frame(maxWidth: 330)
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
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

private struct OrderPopupAction: View {
    let title: String
    var includesPrice = false
    let fill: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(includesPrice ? .body.bold() : .jua(.body))
        }
        .buttonStyle(ClayActionStyle(tone: includesPrice ? .currencyPrice : .action, height: 56,
                                     surfaceTone: .custom(top: fill, bottom: fill)))
    }

}

struct OrderRecipePopup: View {
    let root: Item
    let generatorChains: Set<ItemChain>
    let close: () -> Void
    var recipe: (Item) -> OrderRecipe = { _ in .catalog }
    var choices: [Choice] = []

    struct Choice: Identifiable {
        let item: Item
        let detail: String
        var id: Item { item }
    }

    @AccessibilityFocusState private var titleFocused: Bool
    @State private var path: [Item] = []

    private var item: Item { path.last ?? root }
    private var choosing: Bool { !choices.isEmpty && path.isEmpty }

    var body: some View {
        OrderPopup(scrollID: path, back: path.isEmpty ? nil : { path.removeLast() }, close: close) {
            VStack(spacing: 12) {
                Text(choosing ? "제작법을 볼 품목" : itemTitle(item)).font(.jua(.title3))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)

                if choosing {
                    ForEach(choices) { choice in
                        itemButton(choice.item, detail: choice.detail)
                    }
                } else {
                    switch recipe(item) {
                    case .catalog:
                        source(for: item.chain)
                        stages(for: item)
                    case .processing(let machine, let inputs, let duration):
                        recipePanel(title: machine, result: item) {
                            Text("가공 시간 \(duration.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))")
                            ForEach(inputs.indices, id: \.self) { index in
                                let input = inputs[index]
                                itemButton(input.item, detail: "필요 \(input.quantity)개")
                            }
                        }
                    }
                }
            }
        }
        .background {
            Color.black.opacity(0.72).ignoresSafeArea()
                .contentShape(Rectangle())
                // 딤이 바깥 탭을 소비해 뒤 화면의 납품·보드 버튼은 눌리지 않는다.
                .onTapGesture { close() }
                .accessibilityHidden(true)
        }
        .onAppear { titleFocused = true }
        .onChange(of: path) { titleFocused = true }
    }

    private func recipePanel<Inputs: View>(
        title: String, result: Item, @ViewBuilder inputs: () -> Inputs
    ) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.jua(.headline)).accessibilityAddTraits(.isHeader)
            inputs()
            Image(systemName: "arrow.down")
                .foregroundStyle(OrderPopupStyle.ink)
                .accessibilityHidden(true)
            itemRow(result, detail: "결과", symbol: nil)
        }
    }

    private func source(for chain: ItemChain) -> some View {
        let name = Text(chain.generatorName).font(.jua(.subheadline))
        let availability: String
        if let building = chain.generatorUnlockBuildingName, !generatorChains.contains(chain) {
            availability = " · 잠김 (\(chain.unlockChapter)장 \(building) 완공)"
        } else {
            availability = ""
        }
        return Text("생산원 · \(name)\(availability)")
            .font(.subheadline)
            .multilineTextAlignment(.center)
    }

    private func stages(for item: Item) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(item.chain.itemNames.indices, id: \.self) { index in
                let stage = Item(chain: item.chain, level: index + 1)
                let required = stage == item
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay { art(stage.assetName) }
                    .background(OrderPopupStyle.tile, in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        if required {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(OrderCounterColor.gold, lineWidth: 3)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(itemTitle(stage))
                    .accessibilityAddTraits(required ? .isSelected : [])
            }
        }
        .frame(maxWidth: 4 * 64 + 3 * 8)
    }

    private func itemButton(_ item: Item, detail: String? = nil) -> some View {
        Button { path.append(item) } label: {
            itemRow(item, detail: detail, symbol: "chevron.right")
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityHint("만드는 방법 보기")
    }

    private func itemRow(_ item: Item, detail: String?, symbol: String?) -> some View {
        HStack(spacing: 8) {
            art(item.assetName)
            VStack(alignment: .leading, spacing: 2) {
                if let detail { Text(detail) }
                Text(itemTitle(item)).font(.jua(.body))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption.bold())
                    .foregroundStyle(OrderPopupStyle.ink)
                    .accessibilityHidden(true)
            }
        }
        .padding(6)
        .background(OrderPopupStyle.tile, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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
        root: Item(chain: .miner, level: ItemChain.maxLevel),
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

struct Receipt: Identifiable {
    let delivery: Delivery
    let start: CGPoint
    let target: CGPoint
    var id: Int { delivery.order.id }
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
    let rewardBottom: CGFloat?
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var progress: CGFloat = 0
    @State private var arrived = false
    @State private var risen = false
    @State private var fading = false

    var body: some View {
        let result = receipt.delivery
        let credits = result.credits - (result.completedOrderBatch?.bonusCredits ?? 0)
        let rewardY = receipt.target.y - (risen && !reduced ? DeliveryTiming.rewardRise : 0)
        ZStack {
            if !reduced && !arrived {
                ItemArt(name: result.order.item.assetName).frame(width: 44, height: 44)
                    .shadow(color: Theme.credit.opacity(0.8), radius: 6)
                    .modifier(ArcFlight(progress: progress, start: receipt.start, end: receipt.target))
            }
            if arrived && !reduced {
                // 도착 순간의 고리 파동
                Circle().strokeBorder(Theme.credit, lineWidth: 3)
                    .frame(width: 34, height: 34)
                    .scaleEffect(risen ? 2.8 : 0.4)
                    .opacity(risen ? 0 : 0.9)
                    .position(receipt.target)
            }
            if arrived {
                VStack {
                    if result.leveledUp { Text("레벨업!").font(.jua(.caption)) }
                    Label {
                        Text("+\(credits) 금화")
                    } icon: {
                        Image(decorative: "toy-planet-hud-coin").resizable().scaledToFit()
                            .frame(width: 16, height: 16)
                    }
                    if result.darkMatter > 0 {
                        Label {
                            Text("다이아 +\(result.darkMatter)")
                        } icon: {
                            Image(decorative: "toy-planet-hud-darkmatter").resizable().scaledToFit()
                                .frame(width: 16, height: 16)
                        }
                    }
                }
                .font(.caption.bold()).foregroundStyle(ToyPlanetSurface.ink)
                .padding(8).background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ToyPlanetSurface.edge))
                .transition(reduced ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                .visualEffect { content, geometry in
                    let halfHeight = geometry.size.height / 2
                    // Keep the whole message above the batch bonus at any text size.
                    let center = rewardBottom.map { max(halfHeight, min(rewardY, $0 - halfHeight)) } ?? rewardY
                    return content.offset(y: center - rewardY)
                }
                .position(x: receipt.target.x, y: rewardY)
                .opacity(fading ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .task {
            if !reduced {
                withAnimation(.easeInOut(duration: DeliveryTiming.rewardFlight)) { progress = 1 }
                try? await Task.sleep(for: .seconds(DeliveryTiming.rewardFlight))
                guard !Task.isCancelled else { return finish() }
                Haptics.land()
            }
            withAnimation(reduced ? .easeOut(duration: 0.15) : .spring(duration: 0.25, bounce: 0.45)) {
                arrived = true
            }
            if !reduced {
                withAnimation(.easeOut(duration: 0.5)) { risen = true }
            }
            try? await Task.sleep(for: .seconds(result.leveledUp ? 1.4 : (reduced ? 0.9 : 0.7)))
            withAnimation(.easeIn(duration: 0.25)) { fading = true }
            try? await Task.sleep(for: .milliseconds(250))
            finish()
        }
    }
}
