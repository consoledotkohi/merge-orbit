import SwiftUI
import MergeOrbitCore

struct OrderStrip: View {
    let store: GameStore
    let height: CGFloat
    let delivered: (Delivery, CGPoint) -> Void
    @State private var replacing: SupplyOrder?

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
                    ForEach(store.game.station.orders) { order in
                        let groups = requirements(order)
                        let base = (proxy.size.width - (store.game.station.orders.count > 3 ? 30 : 12)) / 3
                        let minimum: CGFloat = order.isDaily ? 118 : 94
                        let content = min(44, icon) + CGFloat(groups.count) * (icon + 6) + 10
                        card(order, groups: groups)
                            .frame(width: max(base, content, minimum))
                            .contentShape(Rectangle())
                            .simultaneousGesture(LongPressGesture().onEnded { _ in
                                replacing = order
                            })
                            .accessibilityAction(named: "주문 교체") { replacing = order }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(height: height)
        .sheet(item: $replacing) { order in
            let price = order.replacementCost(at: store.now)
            VStack(spacing: 14) {
                let summary = requirements(order).map(\.title).joined(separator: ", ")
                Text("\(order.guestName) · \(summary)").font(.headline)
                    .multilineTextAlignment(.center).padding(.horizontal)
                Text("보유 \(store.game.station.credits) 크레딧")
                if price > 0 {
                    Text("무료 교체까지 \(Int(ceil(order.freeReplacementAt.timeIntervalSince(store.now))))초")
                }
                Button(price == 0 ? "무료 교체" : "\(price) 크레딧으로 교체") {
                    if store.replaceOrder(id: order.id, maxCost: price) { replacing = nil }
                }
                .buttonStyle(.borderedProminent)
                .disabled(price > store.game.station.credits)
                Button("취소") { replacing = nil }
            }
            .presentationDetents([.height(260)])
        }
    }

    private func requirementButton(_ group: Requirement, showCount: Bool) -> some View {
        let item = group.item
        let owned = store.game.board.count(of: item)
        let fulfilled = owned >= group.quantity
        return Button {
            guard replacing == nil else { return }
            if let position = BoardLayout.allPositions.first(where: { store.game.board[$0] == .item(item) }) {
                store.tap(position)
            }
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
    }

    private func card(_ order: SupplyOrder, groups: [Requirement]) -> some View {
        let now = store.now
        let reward = order.reward(at: now)
        let ready = order.isReady(on: store.game.board)
        let edge = ready ? Theme.energy : order.isDaily ? Theme.credit : Theme.panelEdge
        let daily = order.isDaily ? "일일 " : ""
        let title = groups.count == 1 ? groups[0].title : order.isMixed ? "혼합 주문" : "묶음 주문"
        let status: String
        if order.isExpress(at: now), let until = order.expressUntil {
            let seconds = Int(ceil(until.timeIntervalSince(now)))
            status = daily + String(format: "급행 %d:%02d", seconds / 60, seconds % 60) + (ready ? " 완료" : "")
        } else {
            status = ready ? daily + "완료" : daily + title
        }
        return VStack(spacing: height < 98 ? 1 : 3) {
            HStack(spacing: 6) {
                GuestPortrait(name: order.guestName).frame(width: min(44, icon), height: min(44, icon))
                ForEach(groups) { group in
                    requirementButton(group, showCount: order.items.count > 1)
                }
            }
            HStack(spacing: 3) {
                Image("topbar-credit").resizable().frame(width: 15, height: 15).clipShape(Circle())
                Text(String(reward.credits))
                Image(systemName: "hexagon.fill").foregroundStyle(Theme.selection)
                Text(String(reward.cores))
                if reward.darkMatter > 0 {
                    Image("topbar-darkmatter").resizable().frame(width: 14, height: 14).clipShape(Circle())
                    Text(String(reward.darkMatter))
                }
            }
            .frame(height: 16)
            GeometryReader { geo in
                if ready {
                    Button {
                        guard replacing == nil else { return }
                        let frame = geo.frame(in: .named("station"))
                        if let result = store.deliver(orderID: order.id) {
                            delivered(result, CGPoint(x: frame.midX, y: frame.minY))
                        }
                    } label: {
                        Text(status).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.energy, in: Capsule()).foregroundStyle(Theme.boardFrame)
                    }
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

struct Receipt: Identifiable {
    let delivery: Delivery
    let start: CGPoint
    let target: CGPoint
    var id: Int { delivery.order.id }
}

struct RewardFlight: View {
    let receipt: Receipt
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var arrived = false
    @State private var flying = false

    var body: some View {
        let result = receipt.delivery
        ZStack {
            ItemArt(name: result.order.item.assetName).frame(width: 44, height: 44)
                .opacity(arrived ? 0 : 1)
                .position(flying || reduced ? receipt.target : receipt.start)
            if arrived {
                VStack {
                    if result.leveledUp { Text("레벨 업!") }
                    Text("+\(result.credits) 크레딧")
                    Text("+\(result.cores) 코어")
                    if result.darkMatter > 0 { Text("+\(result.darkMatter) 다크 매터") }
                }
                .font(.caption.bold()).foregroundStyle(Theme.credit)
                .padding(8).background(Theme.boardFrame, in: RoundedRectangle(cornerRadius: 10))
                .position(receipt.target)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
        .task {
            if !reduced {
                withAnimation(.easeOut(duration: 0.22)) { flying = true }
                try? await Task.sleep(for: .milliseconds(220))
            }
            withAnimation(reduced ? nil : .spring(duration: 0.18)) { arrived = true }
            try? await Task.sleep(for: .seconds(result.leveledUp ? 1.6 : 0.9))
            finish()
        }
    }
}
