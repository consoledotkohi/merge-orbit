import SwiftUI
import MergeOrbitCore

/** S1 머지 화면: 위 줄 → 주문 줄 → 보드 → 아래 줄 */
struct MergeScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var displayScale
    @State private var store = GameStore()
    @State private var boardFrame = CGRect.zero
    @State private var receipts: [Receipt] = []
    @State private var batchBonus: OrderBatchCompletion?
    @State private var page: StationPage?
    @State private var storageFrame: CGRect = .zero
    @State private var dragLocation: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            let layout = StationLayout(size: proxy.size, displayScale: displayScale)
            if layout.needsScroll {
                ScrollView {
                    station(layout)
                        .padding(.leading, layout.origin.x)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, StationLayout.edgeInset)
                }
            } else {
                station(layout)
                    .position(x: layout.origin.x + layout.width / 2, y: layout.origin.y + layout.height / 2)
            }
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
    }

    private func station(_ layout: StationLayout) -> some View {
        VStack(spacing: 0) {
            TopBar(page: $page, store: store, width: layout.width)
                .frame(width: layout.width, height: StationLayout.minimumTouch)
            Group {
                if store.game.station.orders.isEmpty {
                    StationHeader(store: store)
                        .frame(height: layout.orderHeight)
                } else {
                    OrderStrip(store: store, portraitHeight: layout.portraitHeight,
                               ticketHeight: layout.ticketHeight) { delivery, target in
                        let start = BoardGrid(origin: boardFrame.origin, side: layout.cellSide,
                                              displayScale: displayScale).center(of: delivery.position)
                        if !reduced {
                            receipts.append(Receipt(delivery: delivery, start: start, target: target))
                        }
                        if let bonus = delivery.completedOrderBatch {
                            batchBonus = bonus
                            AccessibilityNotification.Announcement("주문 묶음 완료, 보너스 금화 \(bonus.bonusCredits)개").post()
                        }
                    }
                }
            }
            .frame(width: layout.width)
            .padding(.top, layout.rowGap)
            BoardView(
                store: store,
                cellSide: layout.cellSide,
                boardFrame: $boardFrame,
                onDropOutside: { position, point in
                    if isOverStorage(point) { store.store(from: position) }
                },
                onDragMove: { dragLocation = $0 }
            )
            .frame(width: layout.width, height: layout.boardHeight)
            .overlay(alignment: .top) {
                if !store.game.station.orders.isEmpty {
                    OrderBatchGauge(progress: store.game.station.orderBatch)
                        .frame(height: BoardGrid.rim)
                        .allowsHitTesting(false)
                }
            }
            .padding(.top, layout.rowGap)
            .task(id: batchBonus?.number) {
                guard batchBonus != nil else { return }
                try? await Task.sleep(for: .milliseconds(1_200))
                guard !Task.isCancelled else { return }
                batchBonus = nil
            }
            BottomBar(page: $page, store: store, layout: layout,
                      isStorageHighlighted: dragLocation.map(isOverStorage) ?? false)
                .frame(width: layout.width, height: layout.footerHeight)
                .padding(.top, layout.rowGap)
        }
        .overlay {
            ForEach(receipts) { receipt in
                let showsBonus = batchBonus != nil || receipt.delivery.completedOrderBatch != nil
                RewardFlight(receipt: receipt, rewardBottom: showsBonus ? boardFrame.minY - 4 : nil) {
                    receipts.removeAll { $0.id == receipt.id }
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
        .coordinateSpace(name: "station")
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
        .fullScreenCover(isPresented: Binding(get: { store.isStorageOpen }, set: { store.isStorageOpen = $0 })) {
            StoragePopup(store: store) { store.isStorageOpen = false }
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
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
    }
}

/// Reserve reachable controls, then give the proposed space to the largest square-cell board.
private struct StationLayout {
    static let minimumTouch: CGFloat = 44
    static let edgeInset: CGFloat = 2
    private static let minimumGap: CGFloat = 4
    private static let footerInset: CGFloat = 1

    let width: CGFloat
    let cellSide: CGFloat
    let boardHeight: CGFloat
    let portraitHeight: CGFloat
    let ticketHeight: CGFloat
    let footerHeight: CGFloat
    let rowGap: CGFloat
    let needsScroll: Bool
    let origin: CGPoint

    var compact: Bool { cellSide < 52 }
    var orderHeight: CGFloat { portraitHeight + ticketHeight }
    var height: CGFloat { Self.minimumTouch + orderHeight + boardHeight + footerHeight + 3 * rowGap }
    var footerGap: CGFloat { compact ? 4 : 6 }
    var footerActionSide: CGFloat { max(Self.minimumTouch, cellSide) }
    var infoWidth: CGFloat { width - 2 * (footerActionSide + footerGap) }

    init(size: CGSize, displayScale: CGFloat) {
        let rim = 2 * BoardGrid.rim
        let maxWidth = min(480, max(0, size.width - 22))
        let chromeMinimum = Self.minimumTouch * 3 + 2 * Self.footerInset
            + 3 * Self.minimumGap + 2 * Self.edgeInset
        let room = size.height - chromeMinimum - rim
        let scale = max(1, displayScale)
        func pixels(_ value: CGFloat) -> CGFloat { floor(value * scale) / scale }

        // The footer consumes one more cell side, or 44pt when the cells are smaller.
        let rows = CGFloat(BoardLayout.rows)
        let gridGaps = BoardGrid.gap(displayScale: scale) * (rows - 1)
        let fitting = min(
            BoardGrid.fittingSide(in: CGSize(width: maxWidth - rim, height: room - Self.minimumTouch),
                                  displayScale: scale),
            pixels((room - gridGaps) / (rows + 1))
        )
        // Keep the controls reachable by scrolling when a very short viewport cannot fit them.
        let minimum = BoardGrid.fittingSide(
            in: CGSize(width: min(282, maxWidth) - rim, height: .greatestFiniteMagnitude),
            displayScale: scale
        )
        let side = max(fitting, minimum)
        cellSide = side
        let boardSize = BoardGrid(side: side, displayScale: scale).size
        width = boardSize.width + rim
        boardHeight = boardSize.height + rim
        let buttonSide = max(Self.minimumTouch, side)
        let spare = size.height - boardHeight - chromeMinimum - buttonSide
        needsScroll = spare < -0.0001
        let extra = max(0, spare)

        let portrait = Self.minimumTouch + pixels(min(62, extra * 0.48))
        let ticket = Self.minimumTouch + pixels(min(18, extra * 0.14))
        let footer = buttonSide + 2 * Self.footerInset + pixels(min(10, extra * 0.10))
        let gap = Self.minimumGap + pixels(min(13, extra * 0.28 / 3))
        portraitHeight = portrait
        ticketHeight = ticket
        footerHeight = footer
        rowGap = gap

        let height = Self.minimumTouch + portrait + ticket + boardHeight + footer + 3 * gap
        origin = CGPoint(x: pixels(max(0, (size.width - width) / 2)),
                         y: pixels(max(0, (size.height - height) / 2)))
    }
}

private struct OrderBatchGauge: View {
    let progress: OrderBatchProgress

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<progress.total, id: \.self) { index in
                bead(at: index)
                    .frame(width: 6, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("주문 묶음 진행")
        .accessibilityValue("\(progress.total)건 중 \(progress.completed)건 완료")
        .accessibilityIdentifier("order-batch-progress")
    }

    @ViewBuilder
    private func bead(at index: Int) -> some View {
        let gold = Color(red: 1, green: 0.79, blue: 0.30)
        if index < progress.completed {
            Circle().fill(gold)
                .frame(width: 5, height: 5)
                .overlay {
                    Image(decorative: "clay-check").resizable().scaledToFit()
                }
        } else if index < progress.completed + 3 {
            Circle().fill(ToyPlanetSurface.cream)
                .overlay(Circle().strokeBorder(ToyPlanetSurface.ink, lineWidth: 1))
                .frame(width: 6, height: 6)
        } else {
            Circle().fill(Color(red: 0.86, green: 0.79, blue: 1))
                .overlay(Circle().strokeBorder(ToyPlanetSurface.edge))
                .frame(width: 5, height: 5)
        }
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
    let width: CGFloat

    private var narrow: Bool { width < 390 }
    private var spacing: CGFloat { narrow ? 2 : 5 }
    private var hasMultiplier: Bool { store.game.availableMultipliers.count > 1 }
    private var surplus: CGFloat {
        max(0, width - 4 * spacing - (hasMultiplier ? 264 : 220))
    }
    private var levelWidth: CGFloat { 44 + surplus * 0.19 }
    private var energyWidth: CGFloat { 44 + surplus * 0.19 }
    private var currencyWidth: CGFloat { 44 + surplus * 0.31 }

    var body: some View {
        HStack(spacing: spacing) {
            Button { page = .profile } label: {
                Chip(narrow: narrow, icon: "toy-planet-hud-star", value: store.game.station.level)
                    .overlay(alignment: .bottom) {
                        ProgressView(value: Double(store.game.station.experience),
                                     total: Double(store.game.station.experiencePerLevel))
                            .tint(Theme.selection).padding(.horizontal, 12)
                            .padding(.bottom, 4)
                            .allowsHitTesting(false)
                    }
            }
            .frame(width: levelWidth)
            .accessibilityLabel("레벨 \(store.game.station.level)")

            // M2 에너지 칸 + M2a 배수 토글
            HStack(spacing: 0) {
                Button { store.isEnergyPanelOpen.toggle() } label: {
                    Chip(
                        narrow: narrow,
                        icon: "toy-planet-hud-bolt",
                        value: store.game.energy.current,
                        dimmed: store.game.energy.current == 0,
                        next: store.game.energy.timeUntilNext(now: store.now)
                    )
                    .pulse(reduced ? 0 : store.energyBumpToken)
                }
                .frame(width: energyWidth)
                .accessibilityLabel("에너지 \(store.game.energy.current), 최대 \(Energy.capacity)")
                .accessibilityHint("에너지 충전 열기")
                if hasMultiplier {
                    Button { store.cycleMultiplier() } label: {
                        Text("x\(store.game.multiplier.rawValue)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(ToyPlanetSurface.ink)
                            .frame(width: 44, height: Chip.faceHeight)
                            .background(ToyPlanetSurface.cream, in: Capsule())
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                }
            }

            Chip(narrow: narrow, icon: "toy-planet-hud-coin", value: store.game.station.credits)
                .accessibilityElement(children: .ignore)
                .frame(width: currencyWidth)
                .accessibilityLabel("금화 \(store.game.station.credits)")
            Button { page = .matter } label: {
                Chip(narrow: narrow, icon: "toy-planet-hud-darkmatter", value: store.game.station.darkMatter)
            }
            .frame(width: currencyWidth)
            .accessibilityLabel("다크 매터 \(store.game.station.darkMatter)")
            Button { page = .shop } label: {
                Image(decorative: "toy-planet-hud-shop-bag").resizable()
                    .frame(width: 40, height: 40)
                    .frame(width: 44, height: 44)
                    .background(ToyPlanetSurface.cream, in: Circle())
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("상점")
        }
        .buttonStyle(.plain)
    }
}

private struct Chip: View {
    static let faceHeight: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduced
    let narrow: Bool
    let icon: String
    let value: Int
    var dimmed = false
    var next: TimeInterval?

    private static let numberSize: CGFloat = 15
    private static let minimumNumberScale: CGFloat = 0.7

    private var displayValue: String {
        if value >= 10_000_000_000_000_000 { return "\(value / 10_000_000_000_000_000)경" }
        if value >= 1_000_000_000_000 { return "\(value / 1_000_000_000_000)조" }
        if value >= 100_000_000 { return "\(value / 100_000_000)억" }
        if value >= 10_000 { return "\(value / 10_000)만" }
        return String(value)
    }

    // Keep full values in the controls' accessibility labels. The short fallback
    // keeps a leading digit and its magnitude when even the compact value is too wide.
    private var shortestValue: String {
        let digits = String(value.magnitude)
        let sign = value < 0 ? "-" : ""
        return "\(sign)\(digits.prefix(1))e\(digits.count - 1)"
    }

    private func number(_ value: String, size: CGFloat) -> some View {
        Text(value)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    var body: some View {
        HStack(spacing: narrow ? 1 : 3) {
            Image(icon).resizable()
                .frame(width: 28, height: 28)
                .opacity(dimmed ? 0.4 : 1)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    number(displayValue, size: Self.numberSize)
                    number(displayValue, size: Self.numberSize * Self.minimumNumberScale)
                    number(shortestValue, size: Self.numberSize * Self.minimumNumberScale)
                }
                .foregroundStyle(ToyPlanetSurface.ink)
                .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
                .animation(reduced ? nil : .smooth(duration: 0.26), value: value)
                if let next {
                    Text(energyTime(next))
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(ToyPlanetSurface.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .padding(.leading, narrow ? 0 : 1)
        .padding(.trailing, narrow ? 1 : 4)
        .frame(minWidth: 44, maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.faceHeight)
        .background(ToyPlanetSurface.cream, in: Capsule())
        .frame(height: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - 아래 줄 (M8~M10)

private struct BottomBar: View {
    @Binding var page: StationPage?
    let store: GameStore
    let layout: StationLayout
    let isStorageHighlighted: Bool
    @State private var recipeItem: RecipeItem?

    private struct RecipeItem: Identifiable { let item: Item; var id: Item { item } }

    var body: some View {
        let side = layout.footerActionSide
        HStack(spacing: layout.footerGap) {
            storage.frame(width: side, height: side)
            HStack(spacing: 0) {
                info.frame(maxWidth: .infinity, maxHeight: .infinity)
                tidy.frame(width: side, height: side)
                    .padding(.trailing, layout.compact ? 3 : 5)
            }
            .frame(width: layout.infoWidth, height: layout.footerHeight)
            .background {
                InfoCardFace()
                    .fill(.linearGradient(colors: [ToyPlanetSurface.cream, Color(red: 1, green: 0.94, blue: 0.87)],
                                          startPoint: .top, endPoint: .bottom))
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.18), radius: 3, y: 3)
                    .allowsHitTesting(false)
            }
            village.frame(width: side, height: side)
        }
        .buttonStyle(.plain)
        .fullScreenCover(item: $recipeItem) { request in
            OrderRecipePopup(root: request.item, generatorChains: store.game.board.generatorChains,
                             close: { recipeItem = nil })
                .presentationBackground(.clear)
                .interactiveDismissDisabled()
        }
    }

    private var storage: some View {
        ToyPlanetButton(kind: .storage, compact: layout.compact, iconOnly: true,
                        badge: "\(store.game.storage.count)/\(store.game.storageCapacity)",
                        highlighted: isStorageHighlighted) {
            store.isStorageOpen.toggle()
        }
        .accessibilityIdentifier("merge-storage")
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: StorageFrameKey.self, value: proxy.frame(in: .global))
            }
        }
    }

    private var tidy: some View {
        ToyPlanetButton(kind: .tidy, compact: layout.compact, iconOnly: true, action: store.sortBoard)
    }

    private var village: some View {
        let available = store.game.buildings.filter {
            $0.isUnlocked && ($0.cost.map { $0 <= store.game.station.credits } ?? false)
        }.count
        return ToyPlanetButton(kind: .village, compact: layout.compact, iconOnly: true,
                               badge: available > 0 ? String(available) : nil) { page = .village }
    }

    private var info: some View {
        InfoBar(store: store, compact: layout.compact) {
            if let selected = store.selected, case .item(let item) = store.game.board[selected] {
                recipeItem = RecipeItem(item: item)
            } else {
                page = .catalog
            }
        }
    }
}

private struct InfoBar: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.displayScale) private var displayScale
    let store: GameStore
    let compact: Bool
    let openInfo: () -> Void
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
        let game = store.game
        if game.station.orders.contains(where: { $0.isReady(on: game.board) }) {
            return isBeforeFirstDelivery ? Self.firstOrderHint : "완료를 눌러 납품해 봐!"
        }
        var seen = Set<Cell>()
        for piece in store.pieceList {
            if !seen.insert(piece.cell).inserted, MergeGame.merge(piece.cell, piece.cell) != nil {
                return "같은 물건을 겹쳐 봐!"
            }
        }
        if game.board.emptyCount == 0 {
            return game.storage.count < game.storageCapacity
                ? "창고로 물건을 옮겨 봐!"
                : "보드와 창고가 꽉 찼어."
        }
        if game.energy.current < game.multiplier.energyCost { return Self.energyHint }
        if isBeforeFirstDelivery && game.discovered.isEmpty {
            return "할머님 정거장이에요. 채굴기부터!"
        }
        if game.chapter == 1, game.station.deliveries > 0,
           let gate = game.buildings.first(where: { $0.id == 11 && $0.stage == 0 }), let cost = gate.cost {
            return game.station.credits >= cost
                ? "마을에서 도킹 게이트에 불을 켜요!"
                : "금화를 더 모아 게이트에 불을 켜요!"
        }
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
            } else if opensEnergy {
                store.isEnergyPanelOpen = true
            } else {
                openInfo()
            }
        } label: {
            content.dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .contextMenu {
            if current != nil {
                Button("정보", action: openInfo)
            }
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

    private var opensEnergy: Bool {
        switch store.selected.map({ store.game.board[$0] }) {
        case .item, .special: false
        default: hint == Self.energyHint
        }
    }

    private var content: some View {
        let selection = store.selected.map { store.game.board[$0] }
        return HStack(spacing: 0) {
            Group {
                switch selection {
                case .item(let item):
                    recipePreview(item)
                case .generator(let generator):
                    infoText("\(generator.name) · Lv\(generator.level)", selection: selection)
                case .special(let source):
                    infoText(source.name, selection: selection)
                default:
                    Text(opensEnergy ? "에너지 충전" : "아이템 정보")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            Rectangle()
                .fill(ToyPlanetSurface.edge.opacity(0.44))
                .frame(width: 1 / max(1, displayScale))
                .padding(.vertical, 9)
                .accessibilityHidden(true)
            Image(decorative: offer != nil ? "clay-timer" : opensEnergy ? "toy-planet-hud-bolt" : "clay-info")
                .resizable().scaledToFit()
                .frame(width: compact ? 23 : 29, height: compact ? 23 : 29)
                .frame(width: compact ? 33 : 42)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary(selection))
        .accessibilityHint(offer != nil ? "대기 건너뛰기" : opensEnergy ? "에너지 충전 열기" : "정보 열기")
        .foregroundStyle(ToyPlanetSurface.ink)
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private func recipePreview(_ item: Item) -> some View {
        let side: CGFloat = compact ? 32 : 44
        return HStack(spacing: 5) {
            ItemArt(name: item.assetName)
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity)
            if let next = item.merged {
                Image(systemName: "arrow.right")
                    .font(.system(size: compact ? 13 : 18, weight: .black))
                    .foregroundStyle(Color(red: 0.67, green: 0.37, blue: 0.74))
                ItemArt(name: next.assetName)
                    .frame(width: side, height: side)
                    .frame(maxWidth: .infinity)
            } else {
                Text("최고 단계")
                    .font(.caption.bold())
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func infoText(_ title: String, selection: Cell?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            if offer != nil || !textSize.isAccessibilitySize {
                detail(selection)
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func accessibilitySummary(_ cell: Cell?) -> String {
        switch cell {
        case .item(let item): "\(item.name) \(item.level)단계. \(item.merged.map { "합치면 \($0.name)" } ?? "최고 단계")"
        case .generator(let generator): "\(generator.name) \(generator.level)단계. \(hint)"
        case .special(let source): "\(source.name). 남은 \(source.remaining(at: store.now))회"
        default: hint
        }
    }

    @ViewBuilder
    private func detail(_ cell: Cell?) -> some View {
        switch cell {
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
                        Image(decorative: "toy-planet-hud-darkmatter").resizable().frame(width: 13, height: 13)
                            .clipShape(Circle()).accessibilityLabel("다크 매터")
                        Text("\(offer.cost)")
                    }
                    .foregroundStyle(ToyPlanetSurface.ink)
                }
            }
        default: EmptyView()
        }
    }
}

private struct InfoCardFace: Shape {
    func path(in rect: CGRect) -> Path {
        var path = RoundedRectangle(cornerRadius: 19).path(in: rect)
        let x = rect.midX
        path.move(to: CGPoint(x: x - 7, y: rect.minY + 1))
        path.addQuadCurve(to: CGPoint(x: x, y: rect.minY - 3),
                          control: CGPoint(x: x - 2, y: rect.minY - 3))
        path.addQuadCurve(to: CGPoint(x: x + 7, y: rect.minY + 1),
                          control: CGPoint(x: x + 2, y: rect.minY - 3))
        path.closeSubpath()
        return path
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
                Label {
                    Text("에너지 \(energy.current) / \(Energy.capacity)")
                } icon: {
                    Image(decorative: "toy-planet-hud-bolt").resizable().scaledToFit()
                        .frame(width: 28, height: 28)
                }
                    .font(.headline.bold())
                    .accessibilityLabel("에너지 \(energy.current), 최대 \(Energy.capacity)")
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                CloseButton(label: "에너지 패널 닫기", action: close)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            ViewThatFits(in: .vertical) {
                options.fixedSize(horizontal: false, vertical: true)
                ScrollView { options }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: 368)
        .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26)
            .strokeBorder(rewarded ? ToyPlanetPanels.yellow : ToyPlanetSurface.edge, lineWidth: 2))
        .shadow(color: ToyPlanetSurface.ink.opacity(0.28), radius: 12, y: 6)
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
                Image(decorative: "toy-planet-hud-darkmatter").resizable().frame(width: 22, height: 22)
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
                    HStack(spacing: 3) {
                        Image(decorative: "toy-planet-hud-bolt").resizable().scaledToFit()
                            .frame(width: 16, height: 16)
                        Text("+\(status.amount)").bold().fixedSize()
                    }
                }
                Text(subtitle).font(.footnote).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(ToyPlanetSurface.ink)
            .background(enabled || waiting ? ToyPlanetPanels.mint : ToyPlanetPanels.lavender,
                        in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(ToyPlanetSurface.edge))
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
                .background(ToyPlanetPanels.lavender, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("도감에 추가!").font(.system(size: 12, weight: .heavy, design: .rounded))
                Text(item.name).font(.system(size: 18, weight: .heavy, design: .rounded))
            }
            Spacer(minLength: 8)
            Text("Lv\(item.level)").font(.system(size: 12, weight: .heavy, design: .rounded))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(ToyPlanetPanels.lavender, in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: 320)
        .foregroundStyle(ToyPlanetSurface.ink)
        .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ToyPlanetSurface.edge))
        .shadow(color: ToyPlanetSurface.ink.opacity(0.23), radius: 8, y: 4)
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
                let hint = scraps == 0 ? "고철을 모두 치웠어요!" : "고철 옆에서 합치면 칸이 열려요"
                Button {
                    hintVisible = false
                } label: {
                    HStack(spacing: 6) {
                        BiboPortrait().frame(width: 36, height: 36).accessibilityHidden(true)
                        Text(hint).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "xmark").font(.caption2.bold()).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("비보: \(hint)")
                .accessibilityHint("탭하여 닫기")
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
        .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ToyPlanetSurface.edge))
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
                    Image(decorative: credits ? "toy-planet-hud-coin" : "toy-planet-hud-darkmatter")
                        .resizable().scaledToFit().frame(width: 24, height: 24)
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
