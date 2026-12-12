import SwiftUI
import MergeOrbitCore

/** S1 머지 화면: 위 줄 → (주문 줄: 다음 작업) → 보드 → 아래 줄 */
struct MergeScreen: View {
    @State private var store = GameStore()
    @State private var storageFrame: CGRect = .zero
    @State private var drawerFrame: CGRect = .zero
    @State private var dragLocation: CGPoint?

    var body: some View {
        VStack(spacing: 6) {
            TopBar(store: store)
            BoardView(
                store: store,
                onDropOutside: { position, point in
                    if isOverStorage(point) { store.store(from: position) }
                },
                onDragMove: { dragLocation = $0 }
            )
            BottomBar(store: store, isStorageHighlighted: dragLocation.map(isOverStorage) ?? false)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if store.isStorageOpen {
                StorageDrawer(store: store)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drawerFrame = $0 }
                    .padding(.bottom, 62)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            VStack(spacing: 6) {
                if store.isEnergyPanelOpen {
                    EnergyPanel(store: store)
                        .padding(.top, 50)
                        .transition(.opacity)
                }
                if let item = store.discoveryBanner {
                    DiscoveryBanner(item: item)
                        .padding(.top, store.isEnergyPanelOpen ? 0 : 50)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .overlay {
            if let message = store.toast {
                Text(message)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.75), in: Capsule())
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .onPreferenceChange(StorageFrameKey.self) { storageFrame = $0 }
        .animation(.easeOut(duration: 0.2), value: store.toast)
        .animation(.spring(duration: 0.3), value: store.discoveryBanner)
        .animation(.spring(duration: 0.3), value: store.isStorageOpen)
        .animation(.easeOut(duration: 0.2), value: store.isEnergyPanelOpen)
        .task {
            while !Task.isCancelled {
                store.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .preferredColorScheme(.dark)
    }

    private func isOverStorage(_ point: CGPoint) -> Bool {
        storageFrame.insetBy(dx: -8, dy: -8).contains(point)
            || (store.isStorageOpen && drawerFrame.contains(point))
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

private struct TopBar: View {
    let store: GameStore

    var body: some View {
        HStack(spacing: 5) {
            // M1 레벨 칸 (레벨/경험치 시스템은 다음 작업)
            Chip(icon: "star.fill", tint: Theme.selection, text: "1")

            // M2 에너지 칸 + M2a 배수 토글
            HStack(spacing: 0) {
                Button { store.isEnergyPanelOpen.toggle() } label: {
                    Chip(
                        icon: "bolt.fill",
                        tint: Theme.energy,
                        text: store.game.energy.isFull ? "가득" : "\(store.game.energy.current)",
                        dimmed: store.game.energy.current == 0
                    )
                    .pulse(store.energyBumpToken)
                }
                if EnergyMultiplier.unlocked(chapter: store.game.chapter).count > 1 {
                    Button { store.cycleMultiplier() } label: {
                        Text("x\(store.game.multiplier.rawValue)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(store.game.multiplier == .x1 ? .gray : Theme.energy)
                            .frame(width: 34, height: 36)
                    }
                }
            }

            // M3 크레딧, M4 다크 매터 (재화는 주문 작업 때 연결)
            Chip(icon: "star.circle.fill", tint: Theme.credit, text: "0")
            Chip(icon: "circle.hexagongrid.fill", tint: Theme.darkMatter, text: "0")

            // M5 상점
            Image(systemName: "bag.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 36)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

private struct Chip: View {
    let icon: String
    let tint: Color
    let text: String
    var dimmed = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(.black.opacity(0.35), in: Circle())
                .opacity(dimmed ? 0.4 : 1)
            Text(text)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.leading, 5)
        .padding(.trailing, 6)
        .frame(height: 36)
        .frame(maxWidth: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.panelEdge, lineWidth: 1))
    }
}

// MARK: - 아래 줄 (M8~M10)

private struct BottomBar: View {
    let store: GameStore
    let isStorageHighlighted: Bool

    var body: some View {
        HStack(spacing: 6) {
            // M8 창고
            Button { store.isStorageOpen.toggle() } label: {
                VStack(spacing: 1) {
                    Image(systemName: "archivebox.fill").font(.system(size: 18, weight: .bold))
                    Text("\(store.game.storage.count)/\(store.game.storageCapacity)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .pulse(store.storageBumpToken)
                .background(isStorageHighlighted ? Theme.energy.opacity(0.45) : Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(isStorageHighlighted ? Theme.energy : Theme.panelEdge, lineWidth: 1.5))
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: StorageFrameKey.self, value: proxy.frame(in: .global))
                }
            }

            // M9 정보 바
            InfoBar(store: store)

            // M9a 정리
            Button { store.sortBoard() } label: {
                Image(systemName: "wand.and.stars")
                    .pulse(store.sortToken)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 52)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            }

            // M10 마을 (S2는 다음 작업)
            Image(systemName: "house.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white.opacity(0.5))
                .frame(width: 52, height: 52)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct InfoBar: View {
    let store: GameStore

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch store.selected.map({ store.game.board[$0] }) {
            case .item(let item):
                Text("\(item.name) · Lv\(item.level)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                Text(item.merged.map { "합치면 → \($0.name)" } ?? "최고 단계예요!")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            case .generator(let generator):
                Text("\(generator.name) · Lv\(generator.level)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                Text("탭하면 ⚡\(store.game.multiplier.energyCost)로 생산")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            default:
                Text("비보")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.selection)
                Text("같은 걸 두 개 겹치면 퓨전 코어가 합쳐 줘.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 창고 서랍

private struct StorageDrawer: View {
    let store: GameStore

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<store.game.storageCapacity, id: \.self) { slot in
                Button { store.retrieve(slot: slot) } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8).fill(Theme.cell)
                        if slot < store.game.storage.count {
                            Image(store.game.storage[slot].assetName)
                                .resizable()
                                .scaledToFit()
                                .padding(4)
                        }
                    }
                    .frame(width: 52, height: 52)
                }
                .disabled(slot >= store.game.storage.count)
            }
        }
        .buttonStyle(.plain)
        .padding(8)
        .background(Theme.boardFrame, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.panelEdge, lineWidth: 1.5))
        .overlay(alignment: .topLeading) {
            Text("탭해서 꺼내기 · 보드에서 끌어다 넣기")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .offset(x: 4, y: -18)
        }
    }
}

// MARK: - O1 에너지 패널

private struct EnergyPanel: View {
    let store: GameStore

    var body: some View {
        let energy = store.game.energy
        VStack(alignment: .leading, spacing: 6) {
            Label("에너지 \(energy.current)/\(Energy.maximum)", systemImage: "bolt.fill")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.energy)
            if let next = energy.timeUntilNext(now: store.now) {
                row("다음 회복까지", format(next))
                row("가득 차기까지", format(energy.timeUntilFull(now: store.now)))
            } else {
                Text("가득 찼어요").font(.system(size: 13, weight: .semibold, design: .rounded))
            }
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(width: 230, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.panelEdge, lineWidth: 1.5))
        .onTapGesture { store.isEnergyPanelOpen = false }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
    }

    private func format(_ interval: TimeInterval) -> String {
        let total = Int(interval.rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - O9 새 아이템 발견

private struct DiscoveryBanner: View {
    let item: Item

    var body: some View {
        HStack(spacing: 8) {
            Image(item.assetName).resizable().scaledToFit().frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text("도감에 추가!").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Theme.credit)
                Text(item.name).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.panel, in: Capsule())
        .overlay(Capsule().stroke(Theme.credit.opacity(0.7), lineWidth: 1.5))
        .allowsHitTesting(false)
    }
}

#Preview {
    MergeScreen()
}
