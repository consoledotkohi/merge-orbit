import SwiftUI
import MergeOrbitCore

/** S1 머지 화면: 위 줄 → 주문 줄 → 보드 → 아래 줄 */
struct MergeScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var store = GameStore()
    @State private var boardFrame = CGRect.zero
    @State private var receipts: [Receipt] = []
    @State private var batchBonus: OrderBatchCompletion?
    @ScaledMetric(relativeTo: .caption) private var batchGaugeHeight: CGFloat = 24
    @State private var page: StationPage?
    @State private var storageFrame: CGRect = .zero
    @State private var drawerFrame: CGRect = .zero
    @State private var dragLocation: CGPoint?
    @State private var bottomBarHeight: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let hasOrders = !store.game.station.orders.isEmpty
            let base = StationLayout(size: proxy.size, hasOrders: hasOrders, batchGaugeHeight: batchGaugeHeight)
            let layout = bottomBarHeight > base.controls
                ? StationLayout(size: proxy.size, hasOrders: hasOrders, batchGaugeHeight: batchGaugeHeight,
                                bottomBarHeight: bottomBarHeight)
                : base
            station(layout, bottomBarWidth: base.width)
                .frame(width: layout.width)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(StarField().ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func station(_ layout: StationLayout, bottomBarWidth: CGFloat) -> some View {
        VStack(spacing: layout.gap) {
            TopBar(page: $page, store: store, narrow: layout.width < 390)
            if store.game.station.orders.isEmpty {
                StationHeader(store: store)
            } else {
                VStack(spacing: 0) {
                    OrderBatchGauge(progress: store.game.station.orderBatch)
                        .frame(height: batchGaugeHeight)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    OrderStrip(store: store, height: layout.header) { delivery, target in
                        let start = BoardView.center(of: delivery.position, in: boardFrame)
                        receipts.append(Receipt(delivery: delivery, start: start, target: target))
                        if let bonus = delivery.completedOrderBatch {
                            batchBonus = bonus
                            AccessibilityNotification.Announcement("주문 묶음 완료, 보너스 금화 \(bonus.bonusCredits)개").post()
                        }
                    }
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
            .overlay(alignment: .top) {
                if let batchBonus {
                    OrderBatchCelebration(bonus: batchBonus.bonusCredits)
                        .id(batchBonus.number)
                        .padding(.top, 8)
                }
            }
            .task(id: batchBonus?.number) {
                guard batchBonus != nil else { return }
                try? await Task.sleep(for: .milliseconds(1_200))
                guard !Task.isCancelled else { return }
                batchBonus = nil
            }
            BottomBar(page: $page, store: store, size: layout.controls,
                      isStorageHighlighted: dragLocation.map(isOverStorage) ?? false)
                .frame(width: bottomBarWidth)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomBarHeight = $0 }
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
            ZStack {
                if store.isStorageOpen {
                    StorageDrawer(store: store)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drawerFrame = $0 }
                        .padding(.bottom, max(layout.controls, bottomBarHeight))
                        .transition(reduced ? .opacity : .scale(scale: 0.96, anchor: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduced ? nil : .smooth(duration: 0.24), value: store.isStorageOpen)
        }
        .overlay(alignment: .top) {
            ZStack {
                if let item = store.discoveryBanner, !store.isEnergyPanelOpen {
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
                    Color.black.opacity(0.56).ignoresSafeArea()
                        .accessibilityHidden(true)
                    EnergyPanel(store: store)
                        .padding(.top, 42)
                        .padding(.bottom, layout.controls)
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
        .onChange(of: store.toast) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .onPreferenceChange(StorageFrameKey.self) { storageFrame = $0 }
        #if DEBUG
        // 스크린샷용: xcrun simctl launch ... -screen shop
        .task {
            guard let name = UserDefaults.standard.string(forKey: "screen") else { return }
            try? await Task.sleep(for: .milliseconds(600))
            page = StationPage.allCases.first { "\($0)" == name }
            switch name {
            case "intro": store.cutscene = .intro
            case "story": store.cutscene = Cutscene.chapter(UserDefaults.standard.integer(forKey: "chapter"))
            case "levelup": store.levelUp = LevelUpNotice(level: 13, energy: 100, energyFilled: true)
            case "energy": store.isEnergyPanelOpen = true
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
        .sheet(item: sheetPage) { StationSheet(store: store, page: $0) }
        .fullScreenCover(item: coverPage) { StationCover(store: store, page: $0) }
        // 마을이 열려 있으면 마을 화면이 컷신을 띄운다
        .fullScreenCover(item: Binding(get: { page == nil ? store.cutscene : nil }, set: { store.cutscene = $0 })) { scene in
            CutscenePlayer(scene: scene) { store.finishCutscene(scene) }
        }
        .overlay {
            if let position = store.cooldownPosition {
                CooldownOverlay(store: store, position: position) { store.cooldownPosition = nil }
                    .transition(.opacity)
            }
        }
        .overlay {
            if let notice = store.levelUp {
                LevelUpOverlay(notice: notice) { store.levelUp = nil }
                    .transition(.opacity)
            }
        }
        .overlay {
            // 마을, 상점처럼 화면을 덮는 곳이 열려 있으면 그 화면이 띄운다
            if page == nil, let notice = store.affinityNotice {
                AffinityOverlay(notice: notice, goToVillage: {
                    store.dismissAffinityNotice()
                    page = .village
                }, close: { store.dismissAffinityNotice() })
                .transition(.opacity)
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.affinityNotice)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.cooldownPosition)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.levelUp)
        .transaction { if reduced { $0.animation = nil; $0.disablesAnimations = true } }
    }

    /** 상점처럼 화면 전체를 덮는 곳과, 아래에서 올라오는 시트를 나눈다 */
    private var coverPage: Binding<StationPage?> {
        Binding(get: { page?.isFullScreen == true ? page : nil }, set: { page = $0 })
    }

    private var sheetPage: Binding<StationPage?> {
        Binding(get: { page?.isFullScreen == false ? page : nil }, set: { page = $0 })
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

    init(size: CGSize, hasOrders: Bool, batchGaugeHeight: CGFloat, bottomBarHeight: CGFloat = 0) {
        let columns = CGFloat(BoardLayout.columns)
        let rows = CGFloat(BoardLayout.rows)
        // BoardView adds a 4pt rim on both sides and 2.5pt between cells.
        let inset: CGFloat = 2 * 4 - 2.5
        let fullHeight = (size.width - inset) * rows / columns + inset
        let spare = size.height - fullHeight - 36
        gap = min(5, max(3, spare / 45))
        controls = min(70, max(52, spare * 0.32))
        let gaugeHeight = hasOrders ? batchGaugeHeight : 0
        let available = size.height - 36 - max(controls, bottomBarHeight) - gap * 3 - gaugeHeight
        header = hasOrders ? min(132, max(80, available - fullHeight)) : 56
        boardHeight = min(fullHeight, available - header)
        width = (boardHeight - inset) * columns / rows + inset
    }
}

private struct OrderBatchGauge: View {
    let progress: OrderBatchProgress

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(0..<progress.total, id: \.self) { index in
                    let filled = index < progress.completed
                    Image(systemName: filled ? "star.fill" : "star")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(filled ? Theme.credit : .white.opacity(0.62))
                }
            }
            Text("\(progress.completed)/\(progress.total)")
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(Theme.boardFrame, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("주문 묶음 진행")
        .accessibilityValue("\(progress.total)건 중 \(progress.completed)건 완료")
        .accessibilityIdentifier("order-batch-progress")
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
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Binding var page: StationPage?
    let store: GameStore
    let narrow: Bool

    var body: some View {
        HStack(spacing: narrow ? 2 : 5) {
            Button { page = .profile } label: {
                Chip(narrow: narrow, icon: "star.fill", tint: Theme.selection, value: store.game.station.level)
                    .overlay(alignment: .bottom) {
                        ProgressView(value: Double(store.game.station.experience),
                                     total: Double(store.game.station.experiencePerLevel))
                            .tint(Theme.selection).padding(.horizontal, 12)
                    }
            }
            .frame(width: narrow ? 52 : 64)
            .accessibilityLabel("레벨 \(store.game.station.level)")

            // M2 에너지 칸 + M2a 배수 토글
            HStack(spacing: 0) {
                Button { store.isEnergyPanelOpen.toggle() } label: {
                    Chip(
                        narrow: narrow,
                        icon: "topbar-energy",
                        tint: Theme.energy,
                        value: store.game.energy.current,
                        dimmed: store.game.energy.current == 0,
                        next: store.game.energy.timeUntilNext(now: store.now)
                    )
                    .pulse(reduced ? 0 : store.energyBumpToken)
                }
                .frame(minWidth: narrow ? 61 : 70)
                .accessibilityLabel("에너지 \(store.game.energy.current), 최대 \(Energy.capacity)")
                .accessibilityHint("에너지 충전 열기")
                if store.game.availableMultipliers.count > 1 {
                    Button { store.cycleMultiplier() } label: {
                        Text("x\(store.game.multiplier.rawValue)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(store.game.multiplier == .x1 ? .gray : Theme.energy)
                            .frame(width: narrow ? 28 : 34, height: 36)
                    }
                }
            }

            Chip(narrow: narrow, icon: "topbar-credit", tint: Theme.credit, value: store.game.station.credits)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("금화 \(store.game.station.credits)")
            Button { page = .matter } label: {
                Chip(narrow: narrow, icon: "topbar-darkmatter", tint: Theme.darkMatter, value: store.game.station.darkMatter)
            }
            .accessibilityLabel("다크 매터 \(store.game.station.darkMatter)")
            Button { page = .shop } label: {
                Image("btn-shop").resizable().frame(width: 36, height: 36).accessibilityLabel("상점")
            }
        }
        .buttonStyle(.plain)
    }
}

private struct Chip: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let narrow: Bool
    let icon: String
    let tint: Color
    let value: Int
    var dimmed = false
    var next: TimeInterval?

    private var displayValue: String {
        if value >= 100_000_000 { return "\(value / 100_000_000)억" }
        if value >= 10_000 { return "\(value / 10_000)만" }
        return String(value)
    }

    var body: some View {
        let size: CGFloat = narrow ? 24 : 30
        HStack(spacing: narrow ? 1 : 3) {
            Group {
                if icon == "star.fill" {
                    Image(systemName: icon).foregroundStyle(tint)
                        .frame(width: size, height: size)
                        .background(.blue.opacity(0.45), in: Circle())
                } else {
                    Image(icon).resizable().frame(width: size, height: size)
                }
            }
            .clipShape(Circle()).opacity(dimmed ? 0.4 : 1)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                Text(displayValue)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
                    .animation(reduced ? nil : .smooth(duration: 0.26), value: value)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let next {
                    Text(energyTime(next))
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.energy)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 1)
        .padding(.trailing, narrow ? 2 : 4)
        .frame(height: 36)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.4), in: Capsule())
        .overlay(Capsule().stroke(Theme.panelEdge))
    }
}

// MARK: - 아래 줄 (M8~M10)

private struct BottomBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var page: StationPage?
    let store: GameStore
    let size: CGFloat
    let isStorageHighlighted: Bool
    @State private var recipeItem: RecipeItem?

    private struct RecipeItem: Identifiable { let item: Item; var id: Item { item } }

    private var hasSelection: Bool {
        switch store.selected.map({ store.game.board[$0] }) {
        case .item, .generator, .special: true
        default: false
        }
    }

    var body: some View {
        let artworkWidth: CGFloat = textSize.isAccessibilitySize ? 64 : size
        BottomBarLayout(artworkWidth: artworkWidth, minimumHeight: size,
                        minimumHit: textSize.isAccessibilitySize ? 56 : 44) {
            // M8 창고
            Button { store.isStorageOpen.toggle() } label: {
                BottomBarArt("btn-storage", nominalHeight: size, artworkWidth: artworkWidth, stretchRow: 144)
                    .overlay {
                        GeometryReader { proxy in
                            Text("\(store.game.storage.count)/\(store.game.storageCapacity)")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .contentTransition(reduced ? .identity : .numericText(value: Double(store.game.storage.count)))
                                .animation(reduced ? nil : .smooth(duration: 0.22), value: store.game.storage.count)
                                .position(x: proxy.size.width / 2, y: proxy.size.height - 0.24 * (proxy.size.height > size
                                              ? artworkWidth * 225 / 240 : proxy.size.height))
                        }
                        .allowsHitTesting(false)
                    }
                    .pulse(reduced ? 0 : store.storageBumpToken)
                    .scaleEffect(isStorageHighlighted ? 1.1 : 1)
                    .shadow(color: isStorageHighlighted ? Theme.energy : .clear, radius: 6)
                    .accessibilityHidden(true)
            }
            .accessibilityLabel("창고 \(store.game.storage.count)/\(store.game.storageCapacity)")
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: StorageFrameKey.self, value: proxy.frame(in: .global))
                }
            }

            // M9 정보 바
            InfoBar(store: store) { page = .catalog }

            // M9a 정리 ↔ 선택 아이템 정보. 같은 자리·같은 크기로만 바뀐다.
            if hasSelection {
                Button {
                    if case .item(let item) = store.selected.map({ store.game.board[$0] }) {
                        recipeItem = RecipeItem(item: item)
                    } else {
                        page = .catalog
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "info.circle.fill").font(.system(size: 20, weight: .bold))
                        Text("정보").font(.system(size: 12, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Color(red: 0.42, green: 0.55, blue: 0.98), Theme.panelEdge],
                                               startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.selection, lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("선택한 아이템 정보")
            } else {
                Button { store.sortBoard() } label: {
                    BottomBarArt("btn-merge-tidy", nominalHeight: size, artworkWidth: artworkWidth, stretchRow: 153)
                        .pulse(reduced ? 0 : store.sortToken).accessibilityLabel("정리")
                }
            }

            let available = store.game.buildings.filter {
                $0.isUnlocked && ($0.cost.map { $0 <= store.game.station.credits } ?? false)
            }.count
            Button { page = .village } label: {
                BottomBarArt("btn-village", nominalHeight: size, artworkWidth: artworkWidth, stretchRow: 176).accessibilityLabel("마을")
                    .overlay(alignment: .topTrailing) {
                        if available > 0 {
                            Text(String(available)).font(.caption.bold()).foregroundStyle(Theme.boardFrame)
                                .frame(width: 20, height: 20).background(Theme.energy, in: Circle())
                        }
                    }
            }
        }
        .buttonStyle(.plain)
        .fullScreenCover(item: $recipeItem) { request in
            OrderRecipePopup(root: request.item, generatorChains: store.game.board.generatorChains,
                             close: { recipeItem = nil })
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
    }
}

private struct BottomBarLayout: Layout {
    let artworkWidth: CGFloat
    let minimumHeight: CGFloat
    var minimumHit: CGFloat = 44

    private var bodyWidth: CGFloat { artworkWidth * 210 / 240 }
    private var hitWidth: CGFloat { max(minimumHit, bodyWidth) }
    private var artInset: CGFloat { (hitWidth - bodyWidth) / 2 }
    // Align the three visible gaps, including when the artwork is narrower
    // than the minimum hit area at accessibility sizes.
    private var visibleGap: CGFloat { max(4, 2 * artInset) }
    private var infoGap: CGFloat { visibleGap - artInset }
    private var iconGap: CGFloat { visibleGap - 2 * artInset }
    private var fixedWidth: CGFloat { 3 * hitWidth + 2 * infoGap + iconGap }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? fixedWidth + 144
        let infoWidth = max(44, width - fixedWidth)
        let infoHeight = subviews[1].sizeThatFits(.init(width: infoWidth, height: nil)).height
        return CGSize(width: fixedWidth + infoWidth, height: max(minimumHeight, infoHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = [hitWidth, bounds.width - fixedWidth, hitWidth, hitWidth]
        let gaps = [infoGap, infoGap, iconGap, 0]
        var x = bounds.minX
        for index in subviews.indices {
            subviews[index].place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                                  proposal: .init(width: widths[index], height: bounds.height))
            x += widths[index] + gaps[index]
        }
    }
}

private struct BottomBarArt: View {
    let name: String
    let nominalHeight: CGFloat
    let artworkWidth: CGFloat
    let stretchRow: CGFloat

    // The 3× assets share a 240px canvas and 225px opaque height.
    init(_ name: String, nominalHeight: CGFloat, artworkWidth: CGFloat, stretchRow: CGFloat) {
        self.name = name
        self.nominalHeight = nominalHeight
        self.artworkWidth = artworkWidth
        self.stretchRow = stretchRow
    }

    var body: some View {
        GeometryReader { proxy in
            let x = (proxy.size.width - artworkWidth) / 2
            if proxy.size.height > nominalHeight {
                // Extend a clear strip of the face to preserve the artwork
                // when the text needs an unusually tall row.
                let scale = artworkWidth / 80
                Image(name).resizable(capInsets: EdgeInsets(
                    top: stretchRow / 3, leading: 0, bottom: (239 - stretchRow) / 3, trailing: 0
                ))
                .frame(width: 80, height: proxy.size.height / scale + 5)
                .scaleEffect(scale, anchor: .topLeading)
                .offset(x: x, y: -2 * scale)
            } else {
                let pointsPerPixel = proxy.size.height / 225
                Image(name).resizable()
                    .frame(width: artworkWidth, height: 240 * pointsPerPixel)
                    .offset(x: x, y: -6 * pointsPerPixel)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct InfoBar: View {
    @Environment(\.dynamicTypeSize) private var textSize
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

    private static let energyHint = "에너지 칸을 눌러 봐!"
    private static let firstOrderHint = "납품하면 수리에 쓸 금화를 받아요."

    private var isBeforeFirstDelivery: Bool {
        store.game.chapter == 1 && store.game.station.deliveries == 0
    }

    private var hint: String {
        guidance.text
    }

    private var guidance: (text: String, compact: String) {
        let game = store.game
        if game.station.orders.contains(where: { $0.isReady(on: game.board) }) {
            return (isBeforeFirstDelivery ? Self.firstOrderHint : "완료를 눌러 납품해 봐!", "납품하기")
        }
        var seen = Set<Cell>()
        for piece in store.pieceList {
            if !seen.insert(piece.cell).inserted, MergeGame.merge(piece.cell, piece.cell) != nil {
                return ("같은 물건을 겹쳐 봐!", "같은 물건 합치기")
            }
        }
        if game.board.emptyCount == 0 {
            return game.storage.count < game.storageCapacity
                ? ("창고로 물건을 옮겨 봐!", "창고로 옮기기")
                : ("보드와 창고가 꽉 찼어.", "보드·창고 가득 참")
        }
        if game.energy.current < game.multiplier.energyCost { return (Self.energyHint, "에너지 누르기") }
        if isBeforeFirstDelivery && game.discovered.isEmpty {
            return ("할머님 정거장이에요. 채굴기부터!", "채굴기 누르기")
        }
        if game.chapter == 1, game.station.deliveries > 0,
           let gate = game.buildings.first(where: { $0.id == 11 && $0.stage == 0 }), let cost = gate.cost {
            return game.station.credits >= cost
                ? ("마을에서 도킹 게이트에 불을 켜요!", "게이트 켜기")
                : ("금화를 더 모아 게이트에 불을 켜요!", "금화 더 모으기")
        }
        if let selected = store.selected, case .generator = game.board[selected] {
            let productionHint = "탭하면 ⚡\(game.multiplier.energyCost)로 생산"
            return (productionHint, productionHint)
        }
        return ("번개 표시 생성기를 눌러 봐!", "생성기 누르기")
    }

    var body: some View {
        let current = offer
        Button {
            if let current {
                if pending == nil && offer == current { pending = current }
            } else if hint == Self.energyHint, showsHint {
                store.isEnergyPanelOpen = true
            } else {
                openCatalog()
            }
        } label: {
            content.dynamicTypeSize(...DynamicTypeSize.accessibility1)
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

    private var showsHint: Bool {
        switch store.selected.map({ store.game.board[$0] }) {
        case .item, .special: false
        default: true
        }
    }

    private static let defaultGuide = "흩어진 물건은 정리로 모아요."

    private var content: some View {
        let selection = store.selected.map { store.game.board[$0] }
        let large = textSize.isAccessibilitySize
        return HStack(spacing: 6) {
            if !large, !isActionable(selection) {
                BiboPortrait().frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 1) {
                if large {
                    // 큰 글씨: 이름 우선, 힌트는 생략. 두 줄 높이를 항상 확보한다.
                    ZStack(alignment: .leading) {
                        Text(" \n ").hidden()
                        title(selection).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                } else {
                    title(selection).font(.system(.subheadline, design: .rounded, weight: .heavy)).lineLimit(1)
                        .minimumScaleFactor(0.8)
                    ZStack(alignment: .topLeading) {
                        // 줄 수를 고정해 상태가 바뀌어도 하단 높이가 같다.
                        Text(" \n ").hidden()
                        detail(selection)
                    }
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.panelEdge)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary(selection))
        .foregroundStyle(Theme.boardFrame)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background(LinearGradient(colors: [.white, Color(red: 0.77, green: 0.81, blue: 0.99)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
    }

    private func isActionable(_ cell: Cell?) -> Bool {
        switch cell {
        case .item, .generator, .special: true
        default: false
        }
    }

    private func title(_ cell: Cell?) -> Text {
        switch cell {
        case .item(let item): return Text("\(item.name) · Lv\(item.level)")
        case .generator(let generator): return Text("\(generator.name) · Lv\(generator.level)")
        case .special(let source): return Text(source.name)
        default:
            let message = guidance
            let isDefault = message.text == "번개 표시 생성기를 눌러 봐!"
            return Text(textSize.isAccessibilitySize && !isDefault ? message.compact : "보드 정리")
        }
    }

    private func accessibilitySummary(_ cell: Cell?) -> String {
        switch cell {
        case .item(let item): "\(item.name) \(item.level)단계. \(item.merged.map { "합치면 \($0.name)" } ?? "최고 단계")"
        case .generator(let generator): "\(generator.name) \(generator.level)단계. \(hint)"
        case .special(let source): "\(source.name). 남은 \(source.remaining(at: store.now))회"
        default: guidance.text
        }
    }

    @ViewBuilder
    private func detail(_ cell: Cell?) -> some View {
        switch cell {
        case .item(let item):
            Text(isBeforeFirstDelivery && store.game.station.orders.contains { $0.isReady(on: store.game.board) }
                 ? Self.firstOrderHint : (item.merged.map { "합치면 → \($0.name)" } ?? "최고 단계예요!"))
        case .generator:
            Text(hint)
        case .special(let source):
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text("남은 \(source.remaining(at: store.now))회")
                    if let until = source.cooldownUntil, until > store.now {
                        let seconds = Int(ceil(until.timeIntervalSince(store.now)))
                        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
                    }
                }
                if let offer {
                    HStack(spacing: 3) {
                        Text("건너뛰기")
                        Image("topbar-darkmatter").resizable().frame(width: 13, height: 13)
                            .clipShape(Circle()).accessibilityLabel("다크 매터")
                        Text("\(offer.cost)")
                    }
                    .foregroundStyle(Theme.boardFrame)
                }
            }
        default:
            let message = guidance
            let isDefault = message.text == "번개 표시 생성기를 눌러 봐!"
            let text = isDefault ? Self.defaultGuide : message.text
            Text(textSize.isAccessibilitySize ? (isDefault ? text : message.compact) : text)
                .accessibilityLabel(text)
        }
    }
}

// MARK: - 창고 서랍

private struct StorageDrawer: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let store: GameStore

    var body: some View {
        VStack {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5)) {
                ForEach(0..<store.game.storageCapacity, id: \.self) { slot in
                    let item = slot < store.game.storage.count ? store.game.storage[slot] : nil
                    Button { store.retrieve(slot: slot) } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8).fill(Theme.cell)
                            if let item {
                                ItemArt(name: item.assetName)
                                    .id(item)
                                    .transition(reduced ? .opacity : .scale(scale: 0.76).combined(with: .opacity))
                                    .allowsHitTesting(false)
                            }
                        }
                        .frame(width: 52, height: 52)
                        .animation(reduced ? nil : .smooth(duration: 0.2), value: item)
                        .accessibilityHidden(true)
                    }
                    .accessibilityLabel(item.map { "\($0.name) \($0.level)단계" } ?? "빈 칸")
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

private func energyTime(_ interval: TimeInterval) -> String {
    let seconds = Int(interval.rounded(.up))
    let hours = seconds / 3600
    let minutes = seconds / 60 % 60
    return hours > 0
        ? String(format: "%d:%02d:%02d", hours, minutes, seconds % 60)
        : String(format: "%02d:%02d", minutes, seconds % 60)
}

private struct EnergyPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let store: GameStore
    @State private var quote: EnergyRefillStatus?
    @State private var confirming = false
    @State private var request: UUID?
    @State private var feedback: String?
    @State private var rewarded = false

    var body: some View {
        let energy = store.game.energy
        VStack(spacing: 8) {
            HStack {
                Label("에너지 \(energy.current) / \(Energy.capacity)", systemImage: "bolt.fill")
                    .font(.headline.bold())
                    .foregroundStyle(Theme.energy)
                    .accessibilityLabel("에너지 \(energy.current), 최대 \(Energy.capacity)")
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("에너지 패널 닫기")
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            ViewThatFits(in: .vertical) {
                options.fixedSize(horizontal: false, vertical: true)
                ScrollView { options }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: 368)
        .background(Theme.panel.gradient, in: RoundedRectangle(cornerRadius: 21))
        .overlay(RoundedRectangle(cornerRadius: 21).stroke(rewarded ? Theme.energy : Theme.panelEdge, lineWidth: 2))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .alert("에너지 +\(quote?.amount ?? 0)", isPresented: $confirming, presenting: quote) { status in
            Button("취소", role: .cancel) { quote = nil }
            Button("충전") {
                guard quote == status else { return }
                quote = nil
                submit(status)
            }
        } message: { status in
            Text("다크 매터 \(status.cost)개로 에너지 +\(status.amount)을 받을까요?")
        }
        .task(id: feedback) {
            guard let feedback else { return }
            AccessibilityNotification.Announcement(feedback).post()
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                self.feedback = nil
                rewarded = false
            }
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
                Image("topbar-darkmatter").resizable().frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text("보유 다크 매터 \(store.game.station.darkMatter)")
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
                .foregroundStyle(rewarded ? Theme.energy : .white)
                .transition(reduced ? .identity : .opacity)
            } else {
                Text("매일 현지 시각 \(String(format: "%02d:00", StationProgress.resetHour)) 횟수 갱신")
                    .foregroundStyle(.white.opacity(0.8))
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
            Text(energyTime(interval)).monospacedDigit().bold().fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private func option(_ status: EnergyRefillStatus) -> some View {
        let source = status.source
        let title = switch source {
        case .darkMatter: "다크 매터 \(status.cost)개"
        case .ad: "선택 광고 시청"
        case .supply: "정기 보급"
        }
        let waiting = store.pendingEnergyRefill == source
        let busy = request != nil || store.pendingEnergyRefill != nil
        let enabled = status.isAvailable && !busy
        let remaining = "오늘 \(status.remaining)/\(source.dailyLimit)회 남음"
        let reason = waiting ? "보상 대기 중 · 취소" : status.block.map { message($0, source) }
        let subtitle = [remaining, reason].compactMap { $0 }.joined(separator: " · ")
        return Button {
            if waiting {
                cancel()
            } else if !busy && !confirming && quote == nil {
                if source == .darkMatter {
                    quote = status
                    confirming = true
                } else {
                    submit(status)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).bold()
                    Spacer(minLength: 4)
                    Text("⚡ +\(status.amount)").bold().fixedSize()
                }
                Text(subtitle).font(.footnote).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(enabled || waiting ? Theme.boardFrame : .white.opacity(0.85))
            .background((enabled || waiting ? Theme.energy : Theme.boardFrame).gradient,
                        in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.22)))
        }
        .buttonStyle(RefillButtonStyle())
        .disabled(!enabled && !waiting)
        .accessibilityLabel("\(title), 에너지 +\(status.amount), \(subtitle)")
    }

    private struct RefillButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.72 : 1)
        }
    }

    private func submit(_ status: EnergyRefillStatus) {
        guard request == nil, store.pendingEnergyRefill == nil, store.isEnergyPanelOpen else { return }
        let source = status.source
        let latest = store.energyRefillStatus(source)
        rewarded = false
        feedback = nil
        guard latest.isAvailable, latest.cost == status.cost else {
            feedback = message(latest.block ?? .costChanged, source)
            return
        }
        let id = UUID()
        request = id
        Task { @MainActor in
            guard request == id else { return }
            let result = await store.refillEnergy(source, quotedCost: status.cost)
            guard request == id else { return }
            request = nil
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
        if request != nil { cancel() }
        store.isEnergyPanelOpen = false
    }

    private func message(_ block: EnergyRefillBlock, _ source: EnergyRefillSource) -> String {
        switch block {
        case .energyTooHigh: "에너지 \(source.allowedEnergy.upperBound) 이하만 가능"
        case .limitReached: "오늘 횟수 소진"
        case .notEnoughDarkMatter: "다크 매터 부족"
        case .costChanged: "가격이 변경됐어요"
        case .adUnavailable: "광고 보상 미연동"
        case .notEligible: "보급 자격 미확인"
        case .inProgress: "충전 진행 중"
        case .cancelled: "충전 취소"
        case .duplicateReward: "이미 받은 광고 보상"
        }
    }
}

// MARK: - O9 새 아이템 발견

private struct DiscoveryBanner: View {
    let item: Item

    var body: some View {
        HStack(spacing: 10) {
            ItemArt(name: item.assetName).frame(width: 46, height: 46)
                .background(.white.opacity(0.25), in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("도감에 추가!").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Theme.credit)
                Text(item.name).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            }
            Spacer(minLength: 8)
            Text("Lv\(item.level)").font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(red: 0.36, green: 0.25, blue: 0.70))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(.white, in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: 320)
        .background(LinearGradient(colors: [Color(red: 0.66, green: 0.50, blue: 1.0), Color(red: 0.45, green: 0.32, blue: 0.86)],
                                   startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.7), lineWidth: 2))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("도감에 추가, \(item.name), 레벨 \(item.level)")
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
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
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
                    Image(credits ? "topbar-credit" : "topbar-darkmatter").resizable().clipShape(Circle()).frame(width: 24, height: 24)
                    Text("한 칸 확장 · \(credits ? "금화" : "다크 매터") \(price.amount)")
                    Text("보유 \(balance)").foregroundStyle(.secondary)
                }
                .font(.caption.bold()).frame(height: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!store.game.canExpandStorage)
            .alert(
                "창고 확장", isPresented: $confirmsDarkMatterExpansion, presenting: pendingDarkMatterCapacity
            ) { quotedCapacity in
                Button("확장") { store.expandStorage(quotedCapacity: quotedCapacity) }
                Button("취소", role: .cancel) {}
            } message: { quotedCapacity in
                Text("다크 매터 \(price.amount)으로 창고를 \(quotedCapacity + 1)칸으로 확장할까요?")
            }
        } else {
            Text("최대 용량").font(.caption.bold())
        }
    }
}
