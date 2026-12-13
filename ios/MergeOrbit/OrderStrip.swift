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

struct OrderStrip: View {
    let store: GameStore
    let height: CGFloat
    let delivered: (Delivery, CGPoint) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var presented: OrderSheet?
    /** 화면에 그리는 카드 순서. 떠나는 카드는 스냅샷을 들고 빈자리를 지킨다. */
    @State private var slots: [Slot]
    @State private var windingUp: Set<Int> = []
    @State private var launched: Set<Int> = []
    @State private var fresh: Set<Int> = []
    @State private var tasks: [Int: Task<Void, Never>] = [:]

    init(store: GameStore, height: CGFloat, delivered: @escaping (Delivery, CGPoint) -> Void) {
        self.store = store
        self.height = height
        self.delivered = delivered
        _slots = State(initialValue: store.game.station.displayOrders.map { Slot(id: $0.id) })
    }

    private struct Slot: Identifiable, Equatable {
        let id: Int
        var leaving: SupplyOrder?
    }

    private enum OrderSheet: Identifiable {
        case recipe(Item)
        case replacement(SupplyOrder)

        var id: String {
            switch self {
            case .recipe(let item): item.assetName
            case .replacement(let order): "replacement-\(order.id)"
            }
        }
    }

    private var orders: [SupplyOrder] { store.game.station.displayOrders }

    private var icon: CGFloat { min(54, max(34, height - 56)) }

    private struct Requirement: Identifiable {
        let item: Item
        var quantity: Int
        var id: Item { item }
        var title: String { quantity == 1 ? item.name : "\(item.name) ×\(quantity)" }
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

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(slots) { slot in
                        if let order = slot.leaving ?? orders.first(where: { $0.id == slot.id }) {
                            cell(order, departing: slot.leaving != nil, width: proxy.size.width)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            // 위로 날아가는 카드가 줄 밖으로 보이도록 세로로만 잘라내지 않는다
            .scrollClipDisabled()
            .clipShape(HorizontalClip())
        }
        .frame(height: height)
        .onChange(of: orders.map(\.id)) { flushArrivals() }
        .onAppear { settleImmediately() }
        .onDisappear { settleImmediately() }
        .sheet(item: $presented) { sheet in
            switch sheet {
            case .recipe(let item):
                OrderRecipeSheet(item: item, isOnBoard: boardPosition(of: item) != nil) {
                    if let position = boardPosition(of: item), store.selected != position {
                        store.tap(position)
                    }
                }
            case .replacement(let order):
                replacementSheet(order)
            }
        }
    }

    private func replacementSheet(_ order: SupplyOrder) -> some View {
        let waiting = order.replacementCost(at: store.now) > 0
        // 막힌 보드에서는 결제를 권하지 않는다: 무료 대기만 보여 준다
        let stuck = store.game.board.isStuck
        let paid = SupplyOrder.paidReplacementCost
        let left = Int(ceil(order.freeReplacementAt.timeIntervalSince(store.now)))
        return VStack(spacing: 14) {
            let summary = requirements(order).map(\.title).joined(separator: ", ")
            Text("\(order.guestName) · \(summary)").font(.headline)
                .multilineTextAlignment(.center).padding(.horizontal)
            if waiting {
                Text("무료 교체까지 \(left / 60):\(String(format: "%02d", left % 60))")
                    .font(stuck ? .title2.bold().monospacedDigit() : .body.monospacedDigit())
                    .accessibilityLabel("무료 교체까지 \(left)초")
                if !stuck {
                    Text("보유 스타 크레딧 \(store.game.station.credits)").font(.subheadline)
                    Button("스타 크레딧 \(paid)으로 바로 교체") {
                        if store.replaceOrder(id: order.id, maxCost: paid) { presented = nil }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(paid > store.game.station.credits)
                }
            } else {
                Button("무료 교체") {
                    if store.replaceOrder(id: order.id, maxCost: 0) { presented = nil }
                }
                .buttonStyle(.borderedProminent)
            }
            Button("취소") { presented = nil }
        }
        .presentationDetents([.height(260)])
    }

    private func cell(_ order: SupplyOrder, departing: Bool, width: CGFloat) -> some View {
        let groups = requirements(order)
        // 빈자리를 지키는 동안과 새 카드를 기다리는 동안 카드 폭이 출렁이지 않게 큰 쪽 개수로 잰다
        let count = max(orders.count, slots.count)
        let base = (width - (count > 3 ? 30 : 12)) / 3
        let minimum: CGFloat = order.isDaily ? 118 : 94
        let content = min(44, icon) + CGFloat(groups.count) * (icon + 6) + 10
        let winding = windingUp.contains(order.id)
        let gone = launched.contains(order.id)
        let isFresh = fresh.contains(order.id)
        let motion = !reduced
        return card(order, groups: groups, departing: departing)
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Theme.energy, lineWidth: 3)
                    .shadow(color: Theme.energy, radius: 8)
                    .opacity(isFresh ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .frame(width: max(base, content, minimum))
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
            .simultaneousGesture(LongPressGesture().onEnded { _ in
                if !departing, presented == nil { presented = .replacement(order) }
            })
            .accessibilityAction(named: "주문 교체") {
                if !departing, presented == nil { presented = .replacement(order) }
            }
            .accessibilityHidden(departing)
    }

    // MARK: 납품 연출

    /** 납품은 탭 즉시 한 번만 처리하고, 화면은 떠나는 카드 스냅샷으로 연출한다. */
    private func deliver(_ order: SupplyOrder, buttonFrame: CGRect) {
        guard presented == nil, tasks[order.id] == nil,
              let index = slots.firstIndex(where: { $0.id == order.id && $0.leaving == nil }),
              let result = store.deliver(orderID: order.id) else { return }
        slots[index].leaving = order
        // 보상은 카드 한가운데로 날아와 줄 위로 떠오른다
        delivered(result, CGPoint(x: buttonFrame.midX, y: buttonFrame.maxY - height / 2))
        let leveledUp = result.leveledUp
        tasks[order.id] = Task { await depart(order.id, leveledUp: leveledUp) }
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

    /** 모든 빈자리가 정리된 뒤에만 새 카드를 맨 뒤에서 등장시킨다. */
    private func flushArrivals() {
        guard tasks.isEmpty else { return }
        let next = orders.map { Slot(id: $0.id) }
        guard next != slots else { return }
        let added = next.map(\.id).filter { id in !slots.contains { $0.id == id } }
        withAnimation(reduced ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.38)) {
            slots = next
        }
        highlight(added)
    }

    private func highlight(_ ids: [Int]) {
        guard !ids.isEmpty else { return }
        fresh.formUnion(ids)
        if !reduced { Haptics.land() }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeOut(duration: 0.5)) { fresh.subtract(ids) }
        }
    }

    /** 화면을 떠나거나 돌아오면 남은 연출을 버리고 모델 상태로 맞춘다. */
    private func settleImmediately() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        windingUp = []
        launched = []
        fresh = []
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { slots = orders.map { Slot(id: $0.id) } }
    }

    private func requirementButton(_ group: Requirement, showCount: Bool, departing: Bool) -> some View {
        let item = group.item
        // 떠나는 카드는 이미 납품한 상태 그대로 보여 준다
        let owned = departing ? group.quantity : store.game.board.count(of: item)
        let fulfilled = owned >= group.quantity
        return Button {
            guard presented == nil, !departing else { return }
            presented = .recipe(item)
        } label: {
            ItemArt(name: item.assetName).frame(width: icon, height: icon)
                .background(Theme.boardFrame, in: RoundedRectangle(cornerRadius: 9))
                .overlay(alignment: .bottomTrailing) {
                    if showCount {
                        Text("\(owned)/\(group.quantity)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(fulfilled ? Theme.energy : Color.white)
                            .padding(.horizontal, 3).background(.black.opacity(0.85), in: Capsule())
                    }
                }
                .overlay(alignment: showCount ? .topTrailing : .bottomTrailing) {
                    if fulfilled {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.black, Theme.energy)
                    }
                }
        }
        .accessibilityLabel(item.name)
        .accessibilityValue("필요 \(group.quantity)개, 보유 \(owned)개")
        .accessibilityHint("만드는 방법 보기")
    }

    private func boardPosition(of item: Item) -> BoardPosition? {
        BoardLayout.allPositions.first { store.game.board[$0] == .item(item) }
    }

    private func card(_ order: SupplyOrder, groups: [Requirement], departing: Bool) -> some View {
        let now = store.now
        let reward = store.game.station.reward(for: order, at: now)
        let ready = departing || order.isReady(on: store.game.board)
        let edge = ready ? Theme.energy : order.isDaily ? Theme.credit : Theme.panelEdge
        let daily = order.isDaily ? "일일 " : ""
        let title = groups.count == 1 ? groups[0].title : order.isMixed ? "혼합 주문" : "묶음 주문"
        let status: String
        if departing {
            status = daily + "납품 완료!"
        } else if order.isExpress(at: now), let until = order.expressUntil {
            let seconds = Int(ceil(until.timeIntervalSince(now)))
            status = daily + String(format: "급행 %d:%02d", seconds / 60, seconds % 60) + (ready ? " 완료" : "")
        } else {
            status = ready ? daily + "완료" : daily + title
        }
        return VStack(spacing: height < 98 ? 1 : 3) {
            HStack(spacing: 6) {
                GuestPortrait(name: order.guestName).frame(width: min(44, icon), height: min(44, icon))
                ForEach(groups) { group in
                    requirementButton(group, showCount: order.items.count > 1, departing: departing)
                }
            }
            HStack(spacing: 3) {
                Image("topbar-credit").resizable().frame(width: 15, height: 15).clipShape(Circle())
                    .accessibilityHidden(true)
                Text(String(reward.credits))
                    .accessibilityLabel("스타 크레딧 \(reward.credits)")
                Image(systemName: "hexagon.fill").foregroundStyle(Theme.selection)
                    .accessibilityHidden(true)
                Text(String(reward.cores))
                    .accessibilityLabel("에너지 코어 \(reward.cores)")
                if reward.darkMatter > 0 {
                    Image("topbar-darkmatter").resizable().frame(width: 14, height: 14).clipShape(Circle())
                        .accessibilityHidden(true)
                    Text(String(reward.darkMatter))
                        .accessibilityLabel("다크 매터 \(reward.darkMatter)")
                }
            }
            .frame(height: 16)
            GeometryReader { geo in
                if ready {
                    Button {
                        deliver(order, buttonFrame: geo.frame(in: .named("station")))
                    } label: {
                        Text(status).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.energy, in: Capsule()).foregroundStyle(Theme.boardFrame)
                    }
                    .accessibilityIdentifier("deliver-\(order.id)")
                } else {
                    Text(status)
                        .foregroundStyle(order.isDaily ? Theme.credit : Theme.selection)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: height < 98 ? 20 : 26)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .font(.system(size: 12, weight: .heavy, design: .rounded))
        .buttonStyle(.plain)
        .padding(.horizontal, 5)
        .frame(height: height)
        .background(LinearGradient(colors: [edge.opacity(0.55), Theme.panel], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(edge, lineWidth: 2))
    }
}

private struct OrderRecipeSheet: View {
    let item: Item
    let isOnBoard: Bool
    let showOnBoard: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if item.level > 1 {
                        let material = Item(chain: item.chain, level: item.level - 1)
                        HStack(spacing: 8) {
                            art(material.assetName)
                            Image(systemName: "plus")
                            art(material.assetName)
                            Image(systemName: "arrow.right")
                            art(item.assetName)
                        }
                        .accessibilityHidden(true)
                        Text("Lv\(material.level) \(material.name) 2개를 합치면 Lv\(item.level) \(item.name) 완성")
                            .font(.headline)
                    } else {
                        art(item.assetName)
                            .accessibilityHidden(true)
                        Text("Lv1 \(item.name) · 생성기에서 얻어요")
                            .font(.headline)
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            generatorArt
                            source.fixedSize()
                        }
                        VStack(spacing: 8) {
                            generatorArt
                            source
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))

                    if isOnBoard {
                        Button("보드에서 보기") {
                            showOnBoard()
                            dismiss()
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.selection)
                        .controlSize(.large)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .foregroundStyle(.white)
            .navigationTitle("만드는 방법")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                        .tint(Theme.selection)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
    }

    private var generatorArt: some View {
        art("base-\(item.chain.rawValue)")
            .accessibilityHidden(true)
    }

    private var source: some View {
        VStack(spacing: 4) {
            Text("출발 생성기 · \(item.chain.generatorName)")
                .font(.headline)
            if let building = item.chain.generatorUnlockBuildingName {
                Text("\(item.chain.unlockChapter)장 \(building) 완공 시 획득")
                    .font(.subheadline)
            } else {
                Text("처음부터 사용 가능")
                    .font(.subheadline)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func art(_ name: String) -> some View {
        ItemArt(name: name)
            .frame(width: 64, height: 64)
            .background(Theme.boardFrame, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Receipt: Identifiable {
    let delivery: Delivery
    let start: CGPoint
    let target: CGPoint
    var id: Int { delivery.order.id }
}

/// 새 카드가 맨 뒤에서 미끄러져 들어오며 통 튄다.
private struct Arrival: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(0.55 + 0.45 * progress, anchor: .bottom)
            .offset(x: 46 * (1 - progress), y: 10 * (1 - progress))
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
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var progress: CGFloat = 0
    @State private var arrived = false
    @State private var risen = false
    @State private var fading = false

    var body: some View {
        let result = receipt.delivery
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
                    if result.leveledUp { Text("레벨업!") }
                    Text("+\(result.credits) 스타 크레딧")
                    Text("+\(result.cores) 에너지 코어")
                    if result.darkMatter > 0 { Text("+\(result.darkMatter) 다크 매터") }
                }
                .font(.caption.bold()).foregroundStyle(Theme.credit)
                .padding(8).background(Theme.boardFrame, in: RoundedRectangle(cornerRadius: 10))
                .position(x: receipt.target.x,
                          y: receipt.target.y - (risen && !reduced ? DeliveryTiming.rewardRise : 0))
                .opacity(fading ? 0 : 1)
                .transition(reduced ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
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
