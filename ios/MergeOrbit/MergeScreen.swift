import SwiftUI
import MergeOrbitCore

/** S1 머지 화면: 위 줄 → 주문 줄 → 보드 → 아래 줄 */
struct MergeScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var store = GameStore()
    @State private var boardFrame = CGRect.zero
    @State private var receipts: [Receipt] = []
    @State private var page: StationPage?
    @State private var storageFrame: CGRect = .zero
    @State private var drawerFrame: CGRect = .zero
    @State private var dragLocation: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            let layout = StationLayout(size: proxy.size, hasOrders: !store.game.station.orders.isEmpty)
            station(layout)
                .frame(width: layout.width)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(StarField().ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func station(_ layout: StationLayout) -> some View {
        VStack(spacing: layout.gap) {
            TopBar(page: $page, store: store)
            if store.game.station.orders.isEmpty {
                StationHeader(store: store)
            } else {
                OrderStrip(store: store, height: layout.header) { delivery, target in
                    let start = BoardView.center(of: delivery.position, in: boardFrame)
                    receipts.append(Receipt(delivery: delivery, start: start, target: target))
                }
            }
            BoardView(
                store: store,
                boardFrame: $boardFrame,
                onDropOutside: { position, point in
                    if isOverStorage(point) { store.store(from: position) }
                },
                onDragMove: { dragLocation = $0 }
            )
            .frame(height: layout.boardHeight)
            BottomBar(page: $page, store: store, size: layout.controls,
                      isStorageHighlighted: dragLocation.map(isOverStorage) ?? false)
        }
        .overlay {
            ForEach(receipts) { receipt in
                RewardFlight(receipt: receipt) {
                    receipts.removeAll { $0.id == receipt.id }
                }
            }
        }
        .coordinateSpace(name: "station")
        .overlay(alignment: .bottom) {
            if store.isStorageOpen {
                StorageDrawer(store: store)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drawerFrame = $0 }
                    .padding(.bottom, layout.controls)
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
            // 효과음 합성, 진동 엔진 준비를 첫 터치 전에 끝내 둔다
            Haptics.prepare()
            while !Task.isCancelled {
                store.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .sheet(item: $page) { destination in
            StationMenu(store: store, root: destination)
        }
        .transaction { if reduced { $0.animation = nil; $0.disablesAnimations = true } }
    }

    private func isOverStorage(_ point: CGPoint) -> Bool {
        storageFrame.insetBy(dx: -8, dy: -8).contains(point)
            || (store.isStorageOpen && drawerFrame.contains(point))
    }
}

// Reserve the controls first. The limiting axis determines the same width
// for the station, order rail and board, even on a short display.
private struct StationLayout {
    let gap: CGFloat
    let controls: CGFloat
    let width: CGFloat
    let header: CGFloat
    let boardHeight: CGFloat

    init(size: CGSize, hasOrders: Bool) {
        let columns = CGFloat(BoardLayout.columns)
        let rows = CGFloat(BoardLayout.rows)
        // BoardView adds a 4pt rim on both sides and 2.5pt between cells.
        let inset: CGFloat = 2 * 4 - 2.5
        let fullHeight = (size.width - inset) * rows / columns + inset
        let spare = size.height - fullHeight - 36
        gap = min(5, max(3, spare / 45))
        controls = min(70, max(52, spare * 0.32))
        let available = size.height - 36 - controls - gap * 3
        header = hasOrders ? min(132, max(80, available - fullHeight)) : 56
        boardHeight = min(fullHeight, available - header)
        width = (boardHeight - inset) * columns / rows + inset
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
    @Binding var page: StationPage?
    let store: GameStore

    var body: some View {
        HStack(spacing: 5) {
            Button { page = .profile } label: {
                Chip(icon: "star.fill", tint: Theme.selection, text: String(store.game.station.level))
                    .overlay(alignment: .bottom) {
                        ProgressView(value: Double(store.game.station.experience),
                                     total: Double(store.game.station.experiencePerLevel))
                            .tint(Theme.selection).padding(.horizontal, 12)
                    }
            }

            // M2 에너지 칸 + M2a 배수 토글
            HStack(spacing: 0) {
                Button { store.isEnergyPanelOpen.toggle() } label: {
                    Chip(
                        icon: "topbar-energy",
                        tint: Theme.energy,
                        text: "\(store.game.energy.current)",
                        dimmed: store.game.energy.current == 0
                    )
                    .pulse(store.energyBumpToken)
                }
                if store.game.availableMultipliers.count > 1 {
                    Button { store.cycleMultiplier() } label: {
                        Text("x\(store.game.multiplier.rawValue)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(store.game.multiplier == .x1 ? .gray : Theme.energy)
                            .frame(width: 34, height: 36)
                    }
                }
            }

            Chip(icon: "topbar-credit", tint: Theme.credit, text: String(store.game.station.credits))
                .pulse(store.game.station.credits)
            Button { page = .matter } label: {
                Chip(icon: "topbar-darkmatter", tint: Theme.darkMatter, text: String(store.game.station.darkMatter))
            }
            Button { page = .shop } label: {
                Image("btn-shop").resizable().frame(width: 36, height: 36).accessibilityLabel("상점")
            }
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
            Group {
                if icon == "star.fill" {
                    Image(systemName: icon).foregroundStyle(tint)
                        .frame(width: 30, height: 30)
                        .background(.blue.opacity(0.45), in: Circle())
                } else {
                    Image(icon).resizable().frame(width: 30, height: 30)
                }
            }
            .clipShape(Circle()).opacity(dimmed ? 0.4 : 1)
            .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.leading, 1)
        .padding(.trailing, 6)
        .frame(height: 36)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.4), in: Capsule())
        .overlay(Capsule().stroke(Theme.panelEdge))
    }
}

// MARK: - 아래 줄 (M8~M10)

private struct BottomBar: View {
    @Binding var page: StationPage?
    let store: GameStore
    let size: CGFloat
    let isStorageHighlighted: Bool

    var body: some View {
        HStack(spacing: 6) {
            // M8 창고
            Button { store.isStorageOpen.toggle() } label: {
                Image("btn-storage").resizable().frame(width: size, height: size)
                    .overlay {
                        Text("\(store.game.storage.count)/\(store.game.storageCapacity)")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white).offset(y: size * 0.24)
                    }
                    .pulse(store.storageBumpToken)
                    .scaleEffect(isStorageHighlighted ? 1.1 : 1)
                    .shadow(color: isStorageHighlighted ? Theme.energy : .clear, radius: 6)
                    .accessibilityLabel("창고 \(store.game.storage.count)/\(store.game.storageCapacity)")
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: StorageFrameKey.self, value: proxy.frame(in: .global))
                }
            }

            // M9 정보 바
            InfoBar(store: store) { page = .catalog }

            // M9a 정리
            Button { store.sortBoard() } label: {
                Image("btn-tidy").resizable().frame(width: 52, height: 52)
                    .pulse(store.sortToken).accessibilityLabel("정리")
            }

            let available = store.game.buildings.filter {
                $0.isUnlocked && ($0.cost.map { $0 <= store.game.station.cores } ?? false)
            }.count
            Button { page = .village } label: {
                Image("btn-village").resizable().frame(width: size, height: size).accessibilityLabel("마을")
                    .overlay(alignment: .topTrailing) {
                        if available > 0 {
                            Text(String(available)).font(.caption.bold()).foregroundStyle(Theme.boardFrame)
                                .frame(width: 20, height: 20).background(Theme.energy, in: Circle())
                        }
                    }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct InfoBar: View {
    let store: GameStore
    let openCatalog: () -> Void
    @State private var pending: SkipOffer?

    private struct SkipOffer: Identifiable, Hashable {
        let position: BoardPosition
        let pieceID: Int
        let source: SpecialGenerator
        let cost: Int
        var id: Self { self }
    }

    private var offer: SkipOffer? {
        guard let position = store.selected,
              case .special(let source) = store.game.board[position],
              let pieceID = store.pieceID(at: position),
              let until = source.cooldownUntil, until > store.now,
              let cost = source.skipCost(at: store.now) else { return nil }
        return SkipOffer(position: position, pieceID: pieceID, source: source, cost: cost)
    }

    private var hint: String {
        let game = store.game
        if game.station.orders.contains(where: { $0.isReady(on: game.board) }) {
            return "완료를 눌러 납품해 봐!"
        }
        var seen = Set<Cell>()
        for piece in store.pieceList {
            if !seen.insert(piece.cell).inserted, MergeGame.merge(piece.cell, piece.cell) != nil {
                return "같은 물건을 겹쳐 봐!"
            }
        }
        if game.board.emptyCount == 0 {
            return game.storage.count < game.storageCapacity ? "창고로 물건을 옮겨 봐!" : "보드와 창고가 꽉 찼어."
        }
        if game.energy.current < game.multiplier.energyCost { return "에너지 칸을 눌러 봐!" }
        if let selected = store.selected, case .generator = game.board[selected] {
            return "탭하면 ⚡\(game.multiplier.energyCost)로 생산"
        }
        return "번개 표시 생성기를 눌러 봐!"
    }

    var body: some View {
        let current = offer
        Button {
            if let current {
                if pending == nil && offer == current { pending = current }
            } else {
                openCatalog()
            }
        } label: {
            content
        }
        .onChange(of: current) { _, next in
            if pending != next { pending = nil }
        }
        .alert(item: $pending) { request in
            Alert(
                title: Text("\(request.source.name) 대기 건너뛰기"),
                message: Text("다크 매터 \(request.cost)개를 사용할까요?"),
                primaryButton: .default(Text("사용")) {
                    guard offer == request else { return }
                    _ = store.skipCooldown(at: request.position, maxCost: request.cost)
                },
                secondaryButton: .cancel(Text("취소"))
            )
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch store.selected.map({ store.game.board[$0] }) {
            case .item(let item):
                Text("\(item.name) · Lv\(item.level)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                Text(item.merged.map { "합치면 → \($0.name)" } ?? "최고 단계예요!")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.panelEdge)
            case .generator(let generator):
                Text("\(generator.name) · Lv\(generator.level)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                Text(hint)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.panelEdge)
            case .special(let source):
                Text(source.name)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                HStack(spacing: 3) {
                    Text("남은 \(source.remaining(at: store.now))회")
                    if let until = source.cooldownUntil, until > store.now {
                        let seconds = Int(ceil(until.timeIntervalSince(store.now)))
                        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.panelEdge)
                if let offer {
                    HStack(spacing: 3) {
                        Text("건너뛰기")
                        Image("topbar-darkmatter").resizable().frame(width: 13, height: 13)
                            .clipShape(Circle()).accessibilityLabel("다크 매터")
                        Text("\(offer.cost)")
                    }
                    .font(.caption.bold())
                }
            default:
                HStack(spacing: 4) {
                    BiboPortrait().frame(width: 28, height: 28)
                    Text(hint)
                        .font(.caption.bold())
                }
            }
        }
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .foregroundStyle(Theme.boardFrame)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(LinearGradient(colors: [.white, Color(red: 0.77, green: 0.81, blue: 0.99)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 창고 서랍

private struct StorageDrawer: View {
    let store: GameStore

    var body: some View {
        VStack {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5)) {
                ForEach(0..<store.game.storageCapacity, id: \.self) { slot in
                    Button { store.retrieve(slot: slot) } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8).fill(Theme.cell)
                            if slot < store.game.storage.count {
                                ItemArt(name: store.game.storage[slot].assetName)
                            }
                        }
                        .frame(width: 52, height: 52)
                    }
                    .disabled(slot >= store.game.storage.count)
                }
            }
            StorageExpansion(store: store)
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
            ItemArt(name: item.assetName).frame(width: 34, height: 34)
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

private struct StationHeader: View {
    @State private var hintVisible = true
    let store: GameStore

    var body: some View {
        let scraps = BoardLayout.allPositions.filter { store.game.board[$0] == .scrap }.count
        HStack(spacing: 10) {
            if hintVisible {
                BiboHint(text: scraps == 0 ? "고철을 모두 치웠어요!" : "고철 옆에서 합치면 칸이 열려요") {
                    hintVisible = false
                }
            } else {
                Text("오빗 7호").font(.headline.bold())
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
        .background(Theme.panel.opacity(0.8), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.panelEdge))
        .foregroundStyle(.white)
    }
}


struct StorageExpansion: View {
    let store: GameStore

    var body: some View {
        if let price = store.game.storageExpansionPrice {
            let credits = price.currency == .credits
            let balance = credits ? store.game.station.credits : store.game.station.darkMatter
            Button {
                store.expandStorage()
            } label: {
                HStack {
                    Image(credits ? "topbar-credit" : "topbar-darkmatter").resizable().clipShape(Circle()).frame(width: 24, height: 24)
                    Text("한 칸 확장 · \(price.amount) \(credits ? "크레딧" : "다크 매터")")
                    Text("보유 \(balance)").foregroundStyle(.secondary)
                }
                .font(.caption.bold()).frame(height: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!store.game.canExpandStorage)
        } else {
            Text("최대 용량").font(.caption.bold())
        }
    }
}
