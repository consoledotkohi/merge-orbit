import SwiftUI
import UIKit
import MergeOrbitCore

struct ShopScreen: View {
    enum Tab: Hashable {
        case cosmetic, season, convenience, darkMatter

        var title: String {
            switch self {
            case .convenience: "편의"
            case .cosmetic: "꾸미기"
            case .darkMatter: "다이아"
            case .season: "시즌 패스"
            }
        }

        fileprivate var tone: ClaySurface.Tone {
            switch self {
            case .convenience: .mint
            case .cosmetic: .selected
            case .darkMatter: .violet
            case .season: .gold
            }
        }
    }

    private static let sections: [Tab] = [.convenience, .cosmetic, .darkMatter, .season]
    private static let scrollSpace = "shop.shelves"

    let store: GameStore
    let tab: Tab
    var cosmeticID: String? = nil
    @State private var visibleSection: Tab = .convenience
    @State private var requestedSection: Tab?
    @State private var shelfScroll = ShopShelfScroll()
    @State private var entered = false
    @State private var preview: CosmeticItem?
    @State private var showsEnergyBoxInfo = false
    @State private var purchaseFeedback: ShopPurchaseFeedback?
    @State private var cashDetail: ShopCashProduct?
    @State private var storageExpansion = StorageExpansionConfirmation()
    @AccessibilityFocusState private var storagePriceFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ShopPurchaseHost(store: store, route: .shelves,
                         isPresented: preview == nil && cashDetail == nil && !showsEnergyBoxInfo,
                         feedback: $purchaseFeedback) { purchase in
            shelves(purchase)
                .modifier(StorageExpansionModal(store: store, confirmation: storageExpansion, purchaseTitle: "확장",
                    restoreFocus: { _ in storagePriceFocused = true }, onPurchase: { _ in }))
        }
        .sheet(isPresented: $showsEnergyBoxInfo) {
            ShopEnergyBoxDetail(store: store, feedback: $purchaseFeedback)
        }
        .sheet(item: $preview) {
            CosmeticPreview(item: $0, store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .sheet(item: $cashDetail) {
            ShopCashDetail(product: $0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    private func shelves(_ purchase: ShopPurchaseControls) -> some View {
        GeometryReader { viewport in
            let columns = textSize.isAccessibilitySize ? 1 : viewport.size.width >= 340 ? 3 : 2
            ScrollViewReader { proxy in
                VStack(spacing: 8) {
                    header(width: viewport.size.width)
                    sectionButtons(proxy: proxy)
                    GeometryReader { shelves in
                        observeShelfDrag(ScrollView {
                            VStack(spacing: 18) {
                                shelf(.convenience) { conveniences(columns: columns, purchase: purchase) }
                                shelf(.cosmetic) { cosmetics(columns: columns, purchase: purchase) }
                                shelf(.darkMatter) { darkMatter(columns: columns) }
                                shelf(.season, minHeight: max(0, shelves.size.height - 24)) {
                                    SeasonPassTab(store: store)
                                }
                            }
                            .padding(.horizontal, 2)
                            .padding(.bottom, 24)
                        })
                        .coordinateSpace(name: Self.scrollSpace)
                        .accessibilityIdentifier("shop.shelves")
                        .onPreferenceChange(ShopSectionOffsets.self) { offsets in
                            if let section = Self.sections.last(where: { (offsets[$0] ?? .infinity) <= 8 }) {
                                visibleSection = section
                            }
                        }
                    }
                    .task { @MainActor in
                        guard !entered else { return }
                        entered = true
                        if let cosmeticID, CosmeticCatalog.item(cosmeticID) != nil {
                            await Task.yield()
                            proxy.scrollTo(cosmeticID, anchor: .top)
                        } else if tab != .cosmetic && tab != .convenience {
                            await Task.yield()
                            jump(to: tab, using: proxy, animated: false)
                        }
                    }
                }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .padding(.horizontal, 12)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background { ClaySky() }
        .preferredColorScheme(.light)
        .onDisappear(perform: cancelShelfJump)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancelShelfJump() }
        }
    }

    private func header(width: CGFloat) -> some View {
        VStack(spacing: 2) {
            StationHUD(store: store, width: width, spacing: 4,
                       onProfile: nil, onEnergy: nil, onMatter: nil,
                       closeLabel: "상점 닫기",
                       onClose: { dismiss() })

            HStack(spacing: 0) {
                ForEach(0..<7) { stripe in
                    ClaySurface(radius: 13, tone: Self.awningColors[stripe % Self.awningColors.count],
                                awningStripe: true)
                }
            }
            .frame(height: 43)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14))
            .shadow(color: ToyPlanetSurface.ink.opacity(0.23), radius: 3, y: 4)
            .padding(.bottom, 5)
            .accessibilityHidden(true)
        }
    }

    private static let awningColors: [ClaySurface.Tone] = [.selected, .cream, .violet, .mint]

    private func sectionButtons(proxy: ScrollViewProxy) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(Self.sections, id: \.self) { section in
                ClayTabButton(id: section, selected: (requestedSection ?? visibleSection) == section,
                              tone: section.tone, idleTone: .cream, radius: 14, pressDepth: 2) {
                    jump(to: section, using: proxy, animated: !reduceMotion)
                } label: {
                    Text(section.title)
                        .font(.jua(.subheadline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 3)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("shop.jump.\(section)")
            }
        }
    }

    @ViewBuilder
    private func observeShelfDrag<Content: View>(_ content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase in
                if phase == .tracking || phase == .interacting { cancelShelfJump() }
            }
        } else {
            content.simultaneousGesture(DragGesture().onChanged { _ in cancelShelfJump() })
        }
    }

    private func cancelShelfJump() {
        shelfScroll.cancel()
        requestedSection = nil
    }

    private func jump(to section: Tab, using proxy: ScrollViewProxy, animated: Bool) {
        requestedSection = section
        let started = shelfScroll.move(to: section, animated: animated) { arrived in
            if arrived { visibleSection = section }
            requestedSection = nil
        }
        if !started {
            // The initial route can run before the scroll view has mounted.
            proxy.scrollTo(section, anchor: .top)
            visibleSection = section
            requestedSection = nil
        }
    }

    private func shelf<Content: View>(_ section: Tab, minHeight: CGFloat? = nil,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                ShopStar(size: 17).rotationEffect(.degrees(-15))
                Text(section.title).font(.jua(.title3))
                    .accessibilityAddTraits(.isHeader)
                ShopStar(size: 17).rotationEffect(.degrees(15))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background { ClaySurface(radius: 17, tone: section.tone) }

            content()
        }
        .padding(7)
        .background { ClaySurface(radius: 22, tone: .shelf) }
        .frame(minHeight: minHeight, alignment: .top)
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: ShopSectionOffsets.self,
                    value: [section: geometry.frame(in: .named(Self.scrollSpace)).minY])
            }
        }
        .background { ShopShelfAnchor(section: section, scroll: shelfScroll) }
        .id(section)
    }

    private func cosmetics(columns: Int, purchase: ShopPurchaseControls) -> some View {
        let items = CosmeticKind.allCases.flatMap { kind in
            CosmeticCatalog.all.filter { $0.kind == kind }
        }
        return ShopProductRows(columns: columns) {
            ForEach(items, id: \.id) { item in
                CosmeticTile(item: item, store: store, preview: { preview = $0 }, shopPurchase: purchase,
                             shopStyle: true)
                    .id(item.id)
            }
        }
    }

    private func conveniences(columns: Int, purchase: ShopPurchaseControls) -> some View {
        VStack(spacing: 8) {
            ShopProductRows(columns: columns) {
                ShopEnergyBoxCard(store: store, purchase: purchase) {
                    purchaseFeedback = nil
                    showsEnergyBoxInfo = true
                }
                ShopStorageCard(store: store, expansion: storageExpansion, priceFocused: $storagePriceFocused)
                cashTile(Self.supporter)
            }
            wideCashTile(Self.supply, summary: "30일 매일 보급")
            if store.game.chapter > 1 {
                wideCashTile(Self.starter, summary: "다이아 200 · 큰 캡슐 2")
            }
        }
    }

    private func wideCashTile(_ product: ShopCashProduct, summary: String) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            product.art.frame(width: 52, height: 52)
                .background(alignment: .bottom) { ClayArtShadow(width: 29) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(product.tileTitle).font(.jua(.subheadline))
                Text(summary).font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            InfoButton(label: "\(product.title) 정보") { cashDetail = product }
            cashButton(product)
                .frame(idealWidth: 98, maxWidth: textSize.isAccessibilitySize ? .infinity : 98)
        }
        .padding(8)
        .background { ClaySurface(radius: 16, tone: .cushion) }
    }

    private func darkMatter(columns: Int) -> some View {
        ShopProductRows(columns: columns) {
            ForEach(Self.packs) { cashTile($0) }
        }
    }

    private func cashTile(_ product: ShopCashProduct) -> some View {
        ShopProductCard {
            ShopTileFace(title: product.tileTitle, informationLabel: "\(product.title) 정보",
                         info: { cashDetail = product }) {
                product.art
            }
        } action: {
            cashButton(product)
        }
    }

    private func cashButton(_ product: ShopCashProduct) -> some View {
        Button { cashDetail = product } label: { CashPriceLabel(amount: product.price) }
            .buttonStyle(ClayActionStyle(tone: .cashPrice))
            .accessibilityLabel("\(product.title), 가격 \(product.price.formatted())원")
    }

    private static let supporter = ShopCashProduct(title: "광고 제거 + 서포터 팩", tileTitle: "서포터 팩",
        price: 4_900, icon: "clay-gift",
        lines: ["한 번 결제하면 계속 유지돼요.", "광고 없이 보상", "서포터 배지", "비보 골드 스티커"])
    private static let supply = ShopCashProduct(title: "오빗 정기 보급", tileTitle: "오빗 정기 보급",
        price: 5_900, icon: "bonus-capsule-l",
        lines: ["30일 동안 매일 받아요.", "즉시 다이아 300", "매일 다이아 20", "매일 에너지 무료 충전"])
    private static let starter = ShopCashProduct(title: "신참 운송업자 팩", tileTitle: "운송업자 팩",
        price: 2_900, icon: "clay-vivo-default",
        lines: ["한 번만 살 수 있어요.", "다이아 200", "큰 캡슐 2", "비보 별 스티커"])
    private static let packs: [ShopCashProduct] = [(60, 1_200), (320, 5_900), (680, 12_000), (2_000, 33_000), (4_200, 65_000)]
        .enumerated().map { index, pack in
            ShopCashProduct(title: "다이아 \(pack.0.formatted())개", tileTitle: "\(pack.0.formatted())개",
                            price: pack.1, icon: "toy-planet-hud-darkmatter", lines: ["첫 구매 2배"],
                            matterCount: index + 1)
        }
}

@MainActor
private final class ShopShelfScroll: NSObject {
    var anchors: [ShopScreen.Tab: UIView] = [:]

    private struct Motion {
        let scrollView: UIScrollView
        let start: CGPoint
        let destination: CGPoint
        let startTime: CFTimeInterval
        let completion: (Bool) -> Void
    }

    private var motion: Motion?
    private var displayLink: CADisplayLink?

    func cancel() {
        displayLink?.invalidate()
        displayLink = nil
        motion = nil
    }

    func move(to section: ShopScreen.Tab, animated: Bool, completion: @escaping (Bool) -> Void) -> Bool {
        cancel()
        guard let anchor = anchors[section], anchor.window != nil else { return false }
        var ancestor = anchor.superview
        while let view = ancestor, !(view is UIScrollView) {
            ancestor = view.superview
        }
        guard let scrollView = ancestor as? UIScrollView else { return false }

        // Stop native deceleration before taking ownership of the offset.
        if #available(iOS 17.4, *) {
            scrollView.stopScrollingAndZooming()
        }
        let start = scrollView.contentOffset
        let inset = scrollView.adjustedContentInset
        let top = -inset.top
        let bottom = max(top, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
        let anchorY = anchor.convert(CGPoint.zero, to: scrollView).y - inset.top
        let destination = CGPoint(x: start.x, y: min(max(anchorY, top), bottom))
        if !animated || start == destination {
            scrollView.setContentOffset(destination, animated: false)
            completion(true)
            return true
        }

        // A single display link owns the motion, so replacing a request also replaces
        // its offset updates and its completion.
        motion = Motion(scrollView: scrollView, start: start, destination: destination,
                        startTime: CACurrentMediaTime(), completion: completion)
        let link = CADisplayLink(target: self, selector: #selector(advance(_:)))
        displayLink = link
        link.add(to: .main, forMode: .common)
        return true
    }

    @objc private func advance(_ link: CADisplayLink) {
        guard let motion else {
            cancel()
            return
        }
        guard motion.scrollView.window != nil, !motion.scrollView.isDragging else {
            cancel()
            motion.completion(false)
            return
        }
        let progress = min(1, max(0, (link.timestamp - motion.startTime) / 0.28))
        let eased = progress * progress * (3 - 2 * progress)
        let offset = CGPoint(x: motion.destination.x,
                             y: motion.start.y + (motion.destination.y - motion.start.y) * eased)
        motion.scrollView.setContentOffset(offset, animated: false)
        if progress == 1 {
            cancel()
            motion.completion(true)
        }
    }
}

private struct ShopShelfAnchor: UIViewRepresentable {
    let section: ShopScreen.Tab
    let scroll: ShopShelfScroll

    final class Marker: UIView {
        var section: ShopScreen.Tab?
        weak var scroll: ShopShelfScroll?
    }

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.accessibilityElementsHidden = true
        marker.section = section
        marker.scroll = scroll
        scroll.anchors[section] = marker
        return marker
    }

    func updateUIView(_ uiView: Marker, context: Context) {}

    static func dismantleUIView(_ uiView: Marker, coordinator: ()) {
        guard let section = uiView.section, let scroll = uiView.scroll,
              scroll.anchors[section] === uiView else { return }
        scroll.anchors[section] = nil
    }
}

private struct ShopSectionOffsets: PreferenceKey {
    static let defaultValue: [ShopScreen.Tab: CGFloat] = [:]

    static func reduce(value: inout [ShopScreen.Tab: CGFloat], nextValue: () -> [ShopScreen.Tab: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private struct ShopStar: View {
    let size: CGFloat

    var body: some View {
        Image(decorative: "toy-planet-hud-star")
            .resizable().scaledToFit()
            .frame(width: size, height: size)
    }
}

private struct ShopCashProduct: Identifiable {
    let title: String
    let tileTitle: String
    let price: Int
    let icon: String
    let lines: [String]
    var matterCount = 0

    var id: String { title }

    @ViewBuilder var art: some View {
        if matterCount > 0 {
            MatterCluster(count: matterCount)
        } else {
            Image(decorative: icon).resizable().scaledToFit().padding(4)
        }
    }
}

private struct ShopCashDetail: View {
    let product: ShopCashProduct
    @State private var notice: String?

    var body: some View {
        ShopDetail(title: product.title) {
            product.art.frame(width: 110, height: 104)
                .frame(maxWidth: .infinity)
            ForEach(product.lines, id: \.self) { line in
                Text(line).font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { notice = product.title } label: { CashPriceLabel(amount: product.price) }
                .buttonStyle(ClayActionStyle(tone: .cashPrice))
                .accessibilityLabel("\(product.title), 가격 \(product.price.formatted())원")
        }
        .purchaseNotice($notice)
    }
}

private struct ShopDetail<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 8) {
            ClayPopupHeader(close: CloseButton(size: .compact) { dismiss() }) {
                ClayTitle(title: title, font: .jua(.title3))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content }
                    .clayCard()
                    .padding(.bottom, 8)
            }
        }
        .padding(16)
        .foregroundStyle(ToyPlanetSurface.ink)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .presentationBackground { ClaySky().accessibilityHidden(true) }
    }
}

private struct ShopProductRows: Layout {
    let columns: Int
    private static let spacing: CGFloat = 8
    private static let minimumColumnWidth: CGFloat = 100

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let idealWidth = CGFloat(columns) * Self.minimumColumnWidth + CGFloat(columns - 1) * Self.spacing
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? idealWidth
        let column = columnWidth(in: width)
        let heights = rows(in: subviews).map { rowHeight($0, columnWidth: column) }
        return CGSize(width: width, height: heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * Self.spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = columnWidth(in: bounds.width)
        var y = bounds.minY
        for row in rows(in: subviews) {
            let height = rowHeight(row, columnWidth: column)
            for (index, card) in row.enumerated() {
                let x = bounds.minX + CGFloat(index) * (column + Self.spacing)
                card.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .init(width: column, height: height))
            }
            y += height + Self.spacing
        }
    }

    private func columnWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - CGFloat(columns - 1) * Self.spacing) / CGFloat(columns))
    }

    private func rows(in subviews: Subviews) -> [Subviews] {
        stride(from: 0, to: subviews.count, by: columns).map { start in
            subviews[start..<min(start + columns, subviews.count)]
        }
    }

    private func rowHeight(_ row: Subviews, columnWidth: CGFloat) -> CGFloat {
        row.map { $0.sizeThatFits(.init(width: columnWidth, height: nil)).height }.max() ?? 0
    }
}

private struct ShopProductCard<Details: View, Action: View>: View {
    @ViewBuilder let details: Details
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: 0) {
            details.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            action.fixedSize(horizontal: false, vertical: true)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: 16, tone: .cushion) }
    }
}

private struct ShopTileFace<Art: View>: View {
    let title: String
    let informationLabel: String
    let info: () -> Void
    @ViewBuilder let art: Art

    var body: some View {
        VStack(spacing: 3) {
            art
                .frame(maxWidth: .infinity)
                .frame(height: 83)
                .background(alignment: .bottom) {
                    ClayArtShadow(width: 48).padding(.bottom, 3)
                }
                .accessibilityHidden(true)
                .overlay(alignment: .topTrailing) {
                    InfoButton(label: informationLabel, action: info)
                }
            Text(title)
                .font(.jua(.subheadline))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ShopEnergyBoxCard: View {
    let store: GameStore
    let purchase: ShopPurchaseControls
    let info: () -> Void

    var body: some View {
        ShopProductCard {
            ShopTileFace(title: "에너지 상자", informationLabel: "에너지 상자 정보", info: info) {
                EnergyBoxArt().frame(width: 78, height: 78)
            }
            if let feedback = purchase.feedback, feedback.product == .energyBox {
                Text(feedback.text).font(.caption2.bold())
            }
        } action: {
            ShopEnergyBoxPrice(quote: store.energyBoxQuote, purchase: purchase)
        }
    }
}

private struct ShopEnergyBoxDetail: View {
    let store: GameStore
    @Binding var feedback: ShopPurchaseFeedback?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ShopPurchaseHost(store: store, route: .energyBoxDetail, onEnergyBoxPurchase: { dismiss() }, feedback: $feedback) { purchase in
            let quote = store.energyBoxQuote
            ShopDetail(title: "에너지 상자") {
                EnergyBoxArt().frame(width: 110, height: 110).frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("보드 빈칸에 상자 1개가 놓여요. 12번 탭해 꺼낸 +1 조각 8개와 +2 조각 4개를 끝까지 합치면 에너지 100!")
                Text("오늘 구매 \(quote.usedToday)회 · 매일 05:00 초기화")
                    .font(.footnote)
                if let text = purchase.feedback?.text ?? quote.block.map(energyBoxMessage) {
                    Text(text).font(.footnote.bold())
                }
                ShopEnergyBoxPrice(quote: quote, purchase: purchase)
            }
        }
        .presentationBackground { ClaySky().accessibilityHidden(true) }
    }
}

private struct ShopEnergyBoxPrice: View {
    let quote: EnergyPurchaseQuote
    let purchase: ShopPurchaseControls

    var body: some View {
        purchase.priceButton(.energyBox(quote), available: quote.isAvailable) {
            CurrencyAmount(currency: .darkMatter, amount: quote.cost)
        }
        .accessibilityLabel("에너지 상자 구매, 다이아 \(quote.cost)개")
        .accessibilityHint(quote.block.map(energyBoxMessage) ?? "")
    }
}

private func energyBoxMessage(_ block: EnergyRefillBlock) -> String {
    switch block {
    case .boardFull: "보드에 빈칸이 필요해요."
    case .notEnoughDarkMatter: "다이아가 부족해요."
    case .costChanged: "구매 조건이 바뀌었어요. 가격과 횟수를 다시 확인해 주세요."
    default: "지금은 구매할 수 없어요."
    }
}

private struct ShopPriceLabel: View {
    let price: StoragePrice

    var body: some View {
        CurrencyAmount(currency: price.currencyKind, amount: price.amount)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(price.shopLabel)
    }
}

private struct ShopStatusLabel: View {
    let title: String
    let symbol: ClayIcon.Kind?
    let fill: ClaySurface.Tone

    var body: some View {
        Group {
            if let symbol {
                Label {
                    Text(title)
                } icon: {
                    ClayIcon(kind: symbol, size: 18)
                }
            } else {
                Text(title)
            }
        }
        .font(.footnote.bold())
        .foregroundStyle(ToyPlanetSurface.ink)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 3)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background { ClaySurface(radius: 14, tone: fill) }
    }
}

private struct ShopStorageCard: View {
    let store: GameStore
    let expansion: StorageExpansionConfirmation
    let priceFocused: AccessibilityFocusState<Bool>.Binding
    @State private var showsInfo = false
    @State private var expandedInInfo = false

    var body: some View {
        ShopProductCard {
            ShopTileFace(title: "창고 칸 확장", informationLabel: "창고 칸 확장 정보",
                         info: { showsInfo = true }) {
                Image(decorative: "toy-planet-storage").resizable().scaledToFit()
                    .frame(width: 78, height: 78)
            }
        } action: {
            ShopStoragePriceButton(store: store, expansion: expansion, priceFocused: priceFocused)
        }
        .sheet(isPresented: $showsInfo, onDismiss: {
            if expandedInInfo {
                expandedInInfo = false
                priceFocused.wrappedValue = true
            }
        }) {
            ShopStorageDetail(store: store) {
                expandedInInfo = true
                showsInfo = false
            }
        }
    }
}

private struct ShopStorageDetail: View {
    let store: GameStore
    let onPurchase: () -> Void
    @State private var expansion = StorageExpansionConfirmation()
    @AccessibilityFocusState private var priceFocused: Bool

    var body: some View {
        let capacity = store.game.storageCapacity
        ShopDetail(title: "창고 칸 확장") {
            Image(decorative: "toy-planet-storage").resizable().scaledToFit()
                .frame(width: 104, height: 104).frame(maxWidth: .infinity)
            if let price = store.game.storageExpansionPrice {
                Text("창고를 한 칸 확장해요. \(capacity)칸 → \(capacity + 1)칸")
                let balance = price.currency == .credits ? store.game.station.credits : store.game.station.darkMatter
                Text("보유 \(price.currencyKind.name) \(balance.formatted())")
                if !store.game.canExpandStorage { Text("잔액 부족").font(.footnote.bold()) }
            } else {
                Text("최대 용량 \(capacity)칸")
            }
            ShopStoragePriceButton(store: store, expansion: expansion, priceFocused: $priceFocused)
        }
        .modifier(StorageExpansionModal(store: store, confirmation: expansion, purchaseTitle: "확장",
            restoreFocus: { openedSlot in
                if openedSlot == nil { priceFocused = true }
            },
            onPurchase: { _ in onPurchase() }))
    }
}

private struct ShopStoragePriceButton: View {
    let store: GameStore
    let expansion: StorageExpansionConfirmation
    let priceFocused: AccessibilityFocusState<Bool>.Binding

    var body: some View {
        if let price = store.game.storageExpansionPrice {
            let capacity = store.game.storageCapacity
            let canExpand = store.game.canExpandStorage
            BoundedClayAction(actionID: capacity, style: ClayActionStyle(tone: .currencyPrice), isCurrent: {
                store.game.storageCapacity == capacity && store.game.storageExpansionPrice == price && store.game.canExpandStorage
            }) {
                expansion.present(capacity: capacity, price: price)
            } label: {
                ShopPriceLabel(price: price)
            }
            .disabled(!canExpand)
            .accessibilityLabel("한 칸 확장, \(price.shopLabel)\(canExpand ? "" : ", 잔액 부족")")
            .accessibilityFocused(priceFocused)
        } else {
            ShopStatusLabel(title: "최대 용량", symbol: .check, fill: .mint)
                .accessibilityElement(children: .combine)
                .accessibilityFocused(priceFocused)
        }
    }
}

private struct MatterCluster: View {
    let count: Int

    var body: some View {
        ZStack {
            ForEach(Array(arrangement.enumerated()), id: \.offset) { _, gem in
                CurrencyIcon(currency: .darkMatter, size: gem.size)
                    .rotationEffect(.degrees(gem.tilt))
                    .offset(x: gem.x, y: gem.y)
            }
        }
        .accessibilityHidden(true)
    }

    private var arrangement: [(x: CGFloat, y: CGFloat, size: CGFloat, tilt: Double)] {
        switch count {
        case 1:
            [(0, 7, 48, -4)]
        case 2:
            [(16, 4, 41, 9), (-17, 9, 42, -9)]
        case 3:
            [(0, -12, 42, 2), (-19, 12, 42, -9), (19, 12, 42, 9)]
        case 4:
            [(-14, -12, 36, -5), (13, -12, 36, 8), (-27, 13, 35, -9),
             (0, 14, 40, -2), (27, 13, 35, 9)]
        default:
            [(-3, -26, 36, 3), (-17, -5, 38, -6), (13, -5, 38, 7),
             (-28, 17, 38, -8), (0, 18, 42, 0), (28, 17, 38, 9)]
        }
    }
}

// MARK: - 꾸미기 상품

extension CosmeticKind {
    var title: String {
        switch self {
        case .outfit: "유리 의상"
        case .paint: "비보 페인트"
        case .board: "보드 테마"
        case .decor: "마을 장식"
        }
    }
}

/** 화면 쪽 재화 (아이콘, 이름) */
typealias ShopCurrency = Currency

extension StoragePrice {
    var currencyKind: ShopCurrency { currency == .credits ? .credits : .darkMatter }
    var label: String { "\(currencyKind.name) \(amount.formatted())" }
    fileprivate var shopLabel: String { "\(currencyKind == .darkMatter ? "다이아" : currencyKind.name) \(amount.formatted())" }
}

extension CosmeticItem {
    /** 상점 칸 그림: 의상, 페인트, 장식은 원화, 보드는 칸 견본 */
    var art: String? { [.outfit, .paint].contains(kind) && !isStarter ? id : nil }
    var symbol: String? {
        switch id {
        case "outfit-basic": "tshirt.fill"
        case "paint-basic": "paintbrush.fill"
        case "decor-lantern": "lightbulb.max.fill"
        case "decor-pot": "camera.macro"
        case "decor-flag": "flag.fill"
        case "decor-picnic": "basket.fill"
        default: nil
        }
    }
    var clayIcon: ClayIcon.Kind? {
        switch id {
        case "outfit-basic": .yuriDefault
        case "paint-basic": .vivoDefault
        case "decor-lantern": .lantern
        case "decor-pot": .pot
        case "decor-flag": .flag
        case "decor-picnic": .picnic
        default: nil
        }
    }
    var boardColors: [Color] { BoardTheme.colors(id) }

    /** 가격이 없는 상품의 안내 */
    var note: String {
        if isSeasonReward { return "시즌 패스" }
        if let season { return "시즌 \(season)" }
        return ""
    }

    @ViewBuilder var icon: some View {
        if let art {
            Image("\(art)-thumb").resizable().scaledToFit()
        } else if kind == .board {
            // 보드 테마: 3×3 칸 견본
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                ForEach(0..<3, id: \.self) { row in
                    GridRow {
                        ForEach(0..<3, id: \.self) { column in
                            RoundedRectangle(cornerRadius: 4).fill(boardColors[(row + column) % boardColors.count])
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .padding(10)
        } else if let clayIcon {
            Image(clayIcon.asset).resizable().scaledToFit().padding(6)
                .accessibilityHidden(true)
        }
    }
}

/** 보드 테마 칸 색. 기본은 칸 그림 그대로 */
enum BoardTheme {
    static func colors(_ id: String) -> [Color] {
        switch id {
        case "board-ice": [Color(red: 0.62, green: 0.84, blue: 1.0), Color(red: 0.85, green: 0.94, blue: 1.0)]
        case "board-mushroom": [Color(red: 0.42, green: 0.78, blue: 0.45), Color(red: 0.62, green: 0.90, blue: 0.55)]
        default: [Theme.cell, Theme.cellAlt]
        }
    }

    /** 보드 칸에 겹칠 색. 기본 테마면 nil */
    @MainActor static func tint(at position: BoardPosition) -> Color? {
        let id = Appearance.shared.board
        guard id != "board-basic" else { return nil }
        let colors = colors(id)
        return colors[(position.column + position.row) % colors.count]
    }
}

/// 꾸미기 칸 하나. 상점과 S4 옷장이 같이 쓴다.
/// 산 것은 착용, 못 산 것은 가격 버튼 (잔액이 모자라면 회색, 결제 권유 없음).
struct CosmeticTile: View {
    let item: CosmeticItem
    let store: GameStore
    var preview: ((CosmeticItem) -> Void)?
    var buy: ((CosmeticItem) -> Void)?
    fileprivate var shopPurchase: ShopPurchaseControls?
    var shopStyle = false

    var body: some View {
        if shopStyle {
            ShopProductCard {
                ShopTileFace(title: item.name, informationLabel: "\(item.kind.title) \(item.name) 미리보기",
                             info: { preview?(item) }) {
                    item.icon.frame(width: 80, height: 80)
                }
                shopPurchase?.cosmeticFeedback(for: item.id)
            } action: {
                action(for: item)
            }
        } else {
            VStack(spacing: 4) {
                legacyThumbnail
                Text(item.name)
                    .font(.jua(12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                action(for: item)
            }
            .padding(6).lightCard(radius: 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(item.kind.title) \(item.name)")
        }
    }

    private var legacyThumbnail: some View {
        Button { if item.art != nil { preview?(item) } } label: {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(red: 0.16, green: 0.19, blue: 0.40))
                .aspectRatio(1.15, contentMode: .fit)
                .overlay { item.icon.padding(6) }
                .overlay(alignment: .topTrailing) {
                    if store.game.station.wardrobe.isEquipped(item.id) {
                        ClayIcon(kind: .check, size: 18).padding(4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name) 미리보기")
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func action(for item: CosmeticItem) -> some View {
        let wardrobe = store.game.station.wardrobe
        let owned = wardrobe.owns(item.id)
        let equipped = wardrobe.isEquipped(item.id)
        let spokenName = shopStyle ? "\(item.kind.title) \(item.name)" : item.name
        if owned && item.kind.isEquippable {
            if shopStyle && equipped {
                ShopStatusLabel(title: "착용 중", symbol: .check, fill: .mint)
                    .accessibilityLabel("\(spokenName), 착용 중")
            } else {
                Button {
                    store.equipCosmetic(item.id)
                } label: {
                    if shopStyle {
                        ShopEquipLabel()
                    } else {
                        Text(equipped ? "착용 중" : "착용").font(.jua(.subheadline))
                    }
                }
                    .cosmeticAction(shopStyle: shopStyle, tone: .action, legacy: equipped ? .grey : .sky)
                    .disabled(equipped)
                    .accessibilityLabel(equipped ? "\(spokenName), 착용 중" : "\(spokenName) 착용")
            }
        } else if owned {
            if shopStyle {
                ShopStatusLabel(title: "보유 중", symbol: nil, fill: .locked)
                    .accessibilityLabel("\(spokenName), 보유 중")
            } else {
                label("보유 중")
            }
        } else if let price = item.price {
            let affordable = store.game.station.canBuy(item)
            if shopStyle, let shopPurchase {
                shopPurchase.priceButton(.cosmetic(item, price), available: affordable) {
                    ShopPriceLabel(price: price)
                }
                .accessibilityLabel("\(spokenName) 사기, \(price.shopLabel)\(affordable ? "" : ", 잔액 부족")")
            } else {
                Button { buy?(item) } label: {
                    CurrencyAmount(currency: price.currencyKind, amount: price.amount,
                                   iconSize: 16, spacing: 3)
                }
                .cosmeticAction(shopStyle: shopStyle, tone: .currencyPrice, legacy: affordable ? .green : .grey)
                .disabled(!affordable)
                .accessibilityLabel("\(spokenName) 사기, \(price.label)\(affordable ? "" : ", 잔액 부족")")
            }
        } else if shopStyle {
            ShopStatusLabel(title: item.note.isEmpty ? "잠김" : item.note, symbol: .lock,
                            fill: .locked)
                .accessibilityLabel("\(spokenName), 잠김\(item.note.isEmpty ? "" : ", \(item.note)")")
        } else {
            label(item.note)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.cardEdge)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(Color(red: 0.86, green: 0.89, blue: 0.98), in: Capsule())
    }
}

private extension View {
    @ViewBuilder
    func cosmeticAction(shopStyle: Bool, tone: ClayActionStyle.Tone, legacy: ChunkyButtonStyle.Tone) -> some View {
        if shopStyle {
            buttonStyle(ClayActionStyle(tone: tone))
        } else {
            buttonStyle(ChunkyButtonStyle(tone: legacy, height: 26))
        }
    }
}

private enum ShopPurchaseRoute: Hashable {
    case shelves, energyBoxDetail, cosmeticPreview(String)

    func offers(_ product: ShopPurchaseProduct) -> Bool {
        switch (self, product) {
        case (.shelves, _), (.energyBoxDetail, .energyBox): true
        case (.cosmeticPreview(let shown), .cosmetic(let id)): shown == id
        default: false
        }
    }
}

private enum ShopPurchaseProduct: Hashable {
    case energyBox, cosmetic(String)
}

private enum ShopPurchaseFocus: Hashable {
    case content, confirmation, price(ShopPurchaseProduct)
}

private enum ShopPurchaseOffer {
    case energyBox(EnergyPurchaseQuote)
    case cosmetic(CosmeticItem, StoragePrice)

    enum PriceID: Hashable {
        case energyBox(cost: Int, used: Int, reset: Date)
        case cosmetic(String, StoragePrice)
    }

    var product: ShopPurchaseProduct {
        switch self {
        case .energyBox: .energyBox
        case .cosmetic(let item, _): .cosmetic(item.id)
        }
    }

    var priceID: PriceID {
        switch self {
        case .energyBox(let quote): .energyBox(cost: quote.cost, used: quote.usedToday, reset: quote.nextReset)
        case .cosmetic(let item, let price): .cosmetic(item.id, price)
        }
    }

    var title: String {
        switch self {
        case .energyBox: "에너지 상자 구매"
        case .cosmetic: "꾸미기 사기"
        }
    }

    var action: String {
        switch self {
        case .energyBox: "구매"
        case .cosmetic: "사기"
        }
    }

    var message: String {
        switch self {
        case .energyBox(let quote):
            "오늘 \(quote.usedToday + 1)번째 구매예요. 다이아 \(quote.cost)개를 사용해 상자를 받을까요? +1 조각 8개와 +2 조각 4개를 끝까지 합치면 에너지 100!"
        case .cosmetic(let item, let price):
            "\(item.kind.title) \(item.name)을(를) \(price.shopLabel)(으)로 살까요?"
        }
    }
}

private struct ShopPurchaseFeedback: Equatable {
    let product: ShopPurchaseProduct
    let text: String
}

@MainActor
private struct ShopPurchaseControls {
    let route: ShopPurchaseRoute
    let focus: AccessibilityFocusState<ShopPurchaseFocus?>.Binding
    let feedback: ShopPurchaseFeedback?
    let canOpen: (ShopPurchaseOffer) -> Bool
    let open: (ShopPurchaseOffer) -> Void

    private struct PriceAction: Hashable {
        let route: ShopPurchaseRoute
        let price: ShopPurchaseOffer.PriceID
    }

    func priceButton<Label: View>(
        _ offer: ShopPurchaseOffer, available: Bool, @ViewBuilder label: @escaping () -> Label
    ) -> some View {
        BoundedClayAction(actionID: PriceAction(route: route, price: offer.priceID),
                          style: .init(tone: .currencyPrice), isCurrent: { canOpen(offer) },
                          action: { open(offer) }, label: label)
            .disabled(!available)
            .accessibilityFocused(focus, equals: .price(offer.product))
    }

    @ViewBuilder
    func cosmeticFeedback(for id: String) -> some View {
        if let feedback, feedback.product == .cosmetic(id) {
            Text(feedback.text).font(.caption2.bold())
        }
    }
}

private struct ShopPurchaseHost<Content: View>: View {
    let store: GameStore
    let route: ShopPurchaseRoute
    var isPresented = true
    var onEnergyBoxPurchase: (() -> Void)?
    @Binding var feedback: ShopPurchaseFeedback?
    @ViewBuilder let content: (ShopPurchaseControls) -> Content

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: ShopPurchaseFocus?
    @State private var confirmation: ClayConfirmation<Request>?
    @State private var suspended = false
    @State private var returnFocus: ShopPurchaseFocus?

    private struct Request {
        let route: ShopPurchaseRoute
        let offer: ShopPurchaseOffer
    }

    private enum Validation: Equatable {
        case available
        case invalid(String?)
    }

    private var acceptsInput: Bool {
        isPresented && !suspended && scenePhase == .active && UIApplication.shared.applicationState == .active
    }

    var body: some View {
        content(ShopPurchaseControls(route: route, focus: $focus, feedback: feedback,
                                     canOpen: canOpen, open: open))
            .accessibilityFocused($focus, equals: .content)
            .accessibilityHidden(confirmation != nil)
            .disabled(confirmation != nil)
            .allowsHitTesting(confirmation == nil)
            .overlay {
                if let confirmation {
                    ZStack {
                        ModalBackdrop()
                        popup(confirmation)
                    }
                }
            }
            .interactiveDismissDisabled(confirmation != nil)
            .task(id: confirmation?.id) {
                if confirmation != nil {
                    focus = .confirmation
                } else if let returnFocus {
                    focus = returnFocus
                    self.returnFocus = nil
                }
            }
            .onChange(of: confirmation.map { validate($0.value, boxQuote: store.energyBoxQuote) }) { _, status in
                guard let confirmation, case .invalid(let message) = status else { return }
                dismiss(confirmation, feedback: message)
            }
            .onChange(of: route) { _, _ in invalidate() }
            .onChange(of: isPresented) { _, presented in
                if !presented { invalidate() }
            }
            .onChange(of: scenePhase) { _, phase in
                suspended = phase != .active
                if suspended { invalidate() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                suspended = true
                invalidate()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                suspended = false
            }
    }

    private func popup(_ current: ClayConfirmation<Request>) -> some View {
        let offer = current.value.offer
        return VStack(spacing: 9) {
            ClayTitle(title: offer.title, font: .jua(.title3))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: .confirmation)
            Text(offer.message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ClayConfirmationActions(
                id: current.id,
                isCurrent: { isCurrent(current) },
                cancel: { dismiss(current) },
                confirm: { submit(current) }
            ) {
                Text("취소")
            } confirmLabel: {
                Text(offer.action)
            }
        }
        .padding(14)
        .frame(maxWidth: 368)
        .foregroundStyle(ToyPlanetSurface.ink)
        .background { ClayPopupSurface(radius: 26) }
        .shadow(color: ToyPlanetSurface.ink.opacity(0.28), radius: 12, y: 6)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            if isCurrent(current) { dismiss(current) }
        }
        .onKeyPress(.escape) {
            guard isCurrent(current) else { return .ignored }
            dismiss(current)
            return .handled
        }
    }

    private func canOpen(_ offer: ShopPurchaseOffer) -> Bool {
        acceptsInput && confirmation == nil &&
            validate(Request(route: route, offer: offer),
                     boxQuote: store.game.energyBoxPurchaseQuote(now: .now)) == .available
    }

    private func open(_ offer: ShopPurchaseOffer) {
        guard canOpen(offer) else { return }
        feedback = nil
        confirmation = ClayConfirmation(value: Request(route: route, offer: offer))
    }

    private func validate(_ request: Request, boxQuote: @autoclosure () -> EnergyPurchaseQuote) -> Validation {
        guard request.route == route, route.offers(request.offer.product) else { return .invalid(nil) }
        switch request.offer {
        case .energyBox(let quoted):
            let latest = boxQuote()
            guard ShopPurchaseOffer.energyBox(latest).priceID == ShopPurchaseOffer.energyBox(quoted).priceID else {
                return .invalid(energyBoxMessage(.costChanged))
            }
            if let block = latest.block { return .invalid(energyBoxMessage(block)) }
        case .cosmetic(let item, let quoted):
            let station = store.game.station
            guard let latest = CosmeticCatalog.item(item.id), latest.price == quoted,
                  !station.wardrobe.owns(item.id) else { return .invalid(nil) }
            guard station.canBuy(latest) else {
                return .invalid(quoted.currency == .credits ? "금화가 부족해요" : "다이아가 부족해요")
            }
        }
        return .available
    }

    private func isCurrent(_ current: ClayConfirmation<Request>) -> Bool {
        acceptsInput && confirmation?.id == current.id && current.value.route == route
    }

    private func invalidate() {
        if let confirmation { dismiss(confirmation) }
    }

    private func dismiss(_ current: ClayConfirmation<Request>, feedback message: String? = nil) {
        guard confirmation?.id == current.id else { return }
        let product = current.value.offer.product
        if case .cosmetic(let id) = product, store.game.station.wardrobe.owns(id) || !route.offers(product) {
            returnFocus = .content
        } else {
            returnFocus = .price(product)
        }
        confirmation = nil
        if let message { show(message, for: product) }
    }

    private func submit(_ current: ClayConfirmation<Request>) {
        guard isCurrent(current) else { return }
        switch validate(current.value, boxQuote: store.game.energyBoxPurchaseQuote(now: .now)) {
        case .invalid(let message):
            dismiss(current, feedback: message)
        case .available:
            dismiss(current)
            switch current.value.offer {
            case .energyBox(let quote):
                switch store.buyEnergyBox(quote: quote) {
                case .success:
                    show("보드에 에너지 상자를 놓았어요.", for: .energyBox)
                    onEnergyBoxPurchase?()
                case .failure(let block):
                    show(energyBoxMessage(block), for: .energyBox)
                }
            case .cosmetic(let item, _):
                store.buyCosmetic(item)
            }
        }
    }

    private func show(_ message: String, for product: ShopPurchaseProduct) {
        feedback = ShopPurchaseFeedback(product: product, text: message)
        AccessibilityNotification.Announcement(message).post()
    }
}

/** 꾸미기 미리보기: 전신 그림, 사기 또는 착용 */
private struct ShopEquipLabel: View {
    var body: some View {
        Label {
            Text("착용")
        } icon: {
            ClayIcon(kind: .check, size: 18)
        }
    }
}

private struct CosmeticPreview: View {
    let item: CosmeticItem
    let store: GameStore
    @State private var detent: PresentationDetent = .large
    @State private var feedback: ShopPurchaseFeedback?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ShopPurchaseHost(store: store, route: .cosmeticPreview(item.id), feedback: $feedback) { purchase in
            detail(purchase)
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationBackground { ClaySky().accessibilityHidden(true) }
    }

    private func detail(_ purchase: ShopPurchaseControls) -> some View {
        let wardrobe = store.game.station.wardrobe
        return VStack(spacing: 8) {
            ClayPopupHeader(close: CloseButton(size: .compact) { dismiss() }) {
                ClayTitle(title: item.name, font: .jua(.title3))
            }
            HStack(spacing: 8) {
                CurrencyAmount(currency: .credits, amount: store.game.station.credits, iconSize: 24)
                CurrencyAmount(currency: .darkMatter, amount: store.game.station.darkMatter, iconSize: 24)
            }
            .font(.system(.footnote, design: .rounded, weight: .heavy))
            .monospacedDigit()
            ScrollView {
                VStack(spacing: 12) {
                    if let art = item.art {
                        Image(art).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 300)
                            .padding(8)
                            .background { ClaySurface(radius: 12, tone: .cushion) }
                            .accessibilityLabel("\(item.kind.title) \(item.name) 미리보기")
                    } else {
                        item.icon.frame(width: 150, height: 150)
                            .accessibilityLabel("\(item.kind.title) \(item.name) 미리보기")
                    }
                    if wardrobe.owns(item.id) {
                        if !item.kind.isEquippable {
                            ShopStatusLabel(title: "보유 중", symbol: nil, fill: .locked)
                        } else if wardrobe.isEquipped(item.id) {
                            ShopStatusLabel(title: "착용 중", symbol: .check, fill: .mint)
                        } else {
                            Button { store.equipCosmetic(item.id) } label: { ShopEquipLabel() }
                                .buttonStyle(ClayActionStyle(tone: .action))
                        }
                    } else if let price = item.price {
                        let affordable = store.game.station.canBuy(item)
                        purchase.priceButton(.cosmetic(item, price), available: affordable) {
                            ShopPriceLabel(price: price)
                        }
                        .accessibilityLabel("사기, \(price.shopLabel)\(affordable ? "" : ", 잔액 부족")")
                    } else {
                        ShopStatusLabel(title: item.note.isEmpty ? "잠김" : item.note, symbol: .lock,
                                        fill: .locked)
                    }
                    purchase.cosmeticFeedback(for: item.id)
                }
                .clayCard()
            }
        }
        .padding(16)
        .foregroundStyle(ToyPlanetSurface.ink)
    }
}

// MARK: - 시즌 패스

private struct SeasonRewardTitle {
    let name: String
    var quantity: String?

    var spoken: String {
        quantity.map { "\(name) \($0)" } ?? name
    }

    var text: Text {
        let name = Text(name).font(.jua(.headline))
        guard let quantity else { return name }
        let amount = Text(quantity).font(.headline.monospacedDigit())
        return Text("\(name) \(amount)")
    }
}

extension SeasonReward {
    var title: String { displayTitle.spoken }

    fileprivate var displayTitle: SeasonRewardTitle {
        switch self {
        case .credits(let amount): SeasonRewardTitle(name: "금화", quantity: amount.formatted())
        case .energy(let amount): SeasonRewardTitle(name: "에너지", quantity: "\(amount)")
        case .capsule(let level): SeasonRewardTitle(name: SpecialGenerator(kind: .capsule, level: level).name)
        case .darkMatter(let amount): SeasonRewardTitle(name: "다이아", quantity: "\(amount)개")
        case .cosmetic(let id): SeasonRewardTitle(name: CosmeticCatalog.item(id)?.name ?? "꾸미기")
        }
    }

    @ViewBuilder var icon: some View {
        switch self {
        case .credits: Image("toy-planet-hud-coin").resizable().scaledToFit()
        case .energy: Image("toy-planet-hud-bolt").resizable().scaledToFit()
        case .darkMatter: Image("toy-planet-hud-darkmatter").resizable().scaledToFit()
        case .capsule(let level): Image(SpecialGenerator(kind: .capsule, level: level).assetName).resizable().scaledToFit()
        case .cosmetic(let id):
            let item = CosmeticCatalog.item(id)
            let fallback = switch item?.kind {
            case .outfit: ClayIcon.Kind.outfit.asset
            case .paint: ClayIcon.Kind.paint.asset
            default: ClayIcon.Kind.gift.asset
            }
            Image(item?.clayIcon?.asset ?? fallback).resizable().scaledToFit().padding(3)
        }
    }
}

private struct SeasonPassTab: View {
    private struct Claim: Hashable {
        let season: Int
        let tier: Int
    }

    private enum Focus: Hashable {
        case receipt
        case claim(Claim)
    }

    let store: GameStore
    @State private var receipt: String?
    @State private var receiptAnnounced = false
    @AccessibilityFocusState(for: .voiceOver) private var focus: Focus?

    private func claimButton(_ tier: Int, pass: SeasonPass, reward: SeasonReward) -> some View {
        let claim = Claim(season: pass.season, tier: tier)
        let revision = store.restoreRevision
        return BoundedClayAction(
            actionID: claim, style: ClayActionStyle(tone: .action),
            isCurrent: { store.restoreRevision == revision }
        ) {
            guard let received = store.claimSeasonReward(tier: tier, season: pass.season) else { return }
            let result = "\(pass.info.title) \(tier)단계 \(received.title) 받음"
            receipt = result
            let current = store.displayedSeasonPass
            let updated = current?.season == pass.season
                ? current
                : store.game.previousSeasonPasses.first { $0.season == pass.season }
            if let next = updated?.claimableTiers.first {
                receiptAnnounced = true
                focus = .claim(Claim(season: pass.season, tier: next))
                let announcement = NSAttributedString(
                    string: result, attributes: [.accessibilitySpeechQueueAnnouncement: true]
                )
                UIAccessibility.post(notification: .announcement, argument: announcement)
            } else {
                receiptAnnounced = false
                focus = .receipt
            }
        } label: {
            RewardClaimLabel {
                ClayIcon(kind: .check, size: 22)
            }
        }
        .accessibilityLabel("\(pass.info.title) \(tier)단계 \(reward.title) 받기")
        .accessibilityFocused($focus, equals: .claim(claim))
    }

    /** 프리미엄 트랙 (표시만, 결제 연동 전). 기획: 유리 의상, 비보 페인트, 보드 테마, 마을 장식 3, 다이아 300, 큰 캡슐 3 */
    private static let premium: [Int: (SeasonRewardTitle, String)] = [
        3: (SeasonRewardTitle(name: "다이아", quantity: "100"), "toy-planet-hud-darkmatter"),
        5: (SeasonRewardTitle(name: "큰 캡슐"), "bonus-capsule-l"),
        8: (SeasonRewardTitle(name: "마을 장식"), "decor"),
        10: (SeasonRewardTitle(name: "비보 페인트"), "paint-picnic-thumb"),
        13: (SeasonRewardTitle(name: "다이아", quantity: "100"), "toy-planet-hud-darkmatter"),
        15: (SeasonRewardTitle(name: "큰 캡슐"), "bonus-capsule-l"),
        18: (SeasonRewardTitle(name: "마을 장식"), "decor"),
        20: (SeasonRewardTitle(name: "보드 테마"), "board"),
        23: (SeasonRewardTitle(name: "다이아", quantity: "100"), "toy-planet-hud-darkmatter"),
        25: (SeasonRewardTitle(name: "큰 캡슐"), "bonus-capsule-l"),
        28: (SeasonRewardTitle(name: "마을 장식"), "decor"),
        30: (SeasonRewardTitle(name: "유리 의상"), "outfit-picnic-thumb")
    ]

    var body: some View {
        let pass = store.displayedSeasonPass

        VStack(alignment: .leading, spacing: 16) {
            if let pass {
                seasonTime(pass, now: store.now)
            } else {
                Text("진행 중인 시즌이 없어요.").font(.subheadline)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("받을 수 있는 무료 보상")
                    .font(.jua(.headline)).accessibilityAddTraits(.isHeader)
                if let receipt {
                    Label {
                        Text(receipt)
                    } icon: {
                        ClayIcon(kind: .check, size: 22)
                    }
                    .font(.subheadline.bold())
                    .accessibilityFocused($focus, equals: .receipt)
                    .accessibilityHidden(receiptAnnounced)
                }
                if let pass, !pass.claimableTiers.isEmpty {
                    claimRows(pass, previous: false)
                } else {
                    Text("지금 받을 수 있는 보상이 없어요.").font(.subheadline)
                }
            }
            if let pass {
                rewardTrack(pass)
            }

            if !store.game.previousSeasonPasses.allSatisfy({ $0.claimableTiers.isEmpty }) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                    ForEach(store.game.previousSeasonPasses, id: \.season) { pass in
                        claimRows(pass, previous: true)
                    }
                }
            }

            DisclosureGroup {
                VStack(spacing: 10) {
                    ForEach(Self.premium.keys.sorted(), id: \.self) { tier in
                        if let (title, image) = Self.premium[tier] {
                            rewardCard(tier, title: title, state: "준비 중", symbol: .lock) {
                                premiumArt(image)
                            } action: {
                                EmptyView()
                            }
                        }
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("프리미엄 보상 미리보기").font(.jua(.headline))
                    Text("\(won(9_900)) · 결제 준비 중").font(.subheadline)
                }
            }
            .disclosureGroupStyle(SeasonDisclosureStyle(asset: "toy-planet-hud-star"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: store.restoreRevision) {
            receipt = nil
            receiptAnnounced = false
            focus = nil
        }
    }

    @ViewBuilder
    private func claimRows(_ pass: SeasonPass, previous: Bool) -> some View {
        let claimable = pass.claimableTiers
        if !claimable.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                if previous {
                    Text("\(pass.info.title) · 받을 수 있는 무료 보상")
                        .font(.jua(.headline))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(claimable, id: \.self) { tier in
                    let reward = pass.info.freeTrack[tier - 1]
                    rewardCard(tier, title: reward.displayTitle, state: "받기 가능", symbol: .gift) {
                        reward.icon
                    } action: {
                        claimButton(tier, pass: pass, reward: reward)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rewardTrack(_ pass: SeasonPass) -> some View {
        let claimed = (1...SeasonInfo.tiers).filter { pass.isClaimed($0) }
        let upcoming = (1...SeasonInfo.tiers).filter { $0 > pass.tier }
        let rewards = pass.info.freeTrack
        progressCard(pass, now: store.now)
        if let next = upcoming.first {
            lockedReward(next, reward: rewards[next - 1], points: pass.points)
        }
        DisclosureGroup {
            VStack(spacing: 10) {
                if claimed.isEmpty && upcoming.count <= 1 {
                    Text("표시할 무료 보상 기록과 이후 단계가 없어요.")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(claimed.reversed(), id: \.self) { tier in
                    let reward = rewards[tier - 1]
                    rewardCard(tier, title: reward.displayTitle, state: "받음", symbol: .check) {
                        reward.icon
                    } action: {
                        EmptyView()
                    }
                }
                ForEach(upcoming.dropFirst(), id: \.self) { tier in
                    lockedReward(tier, reward: rewards[tier - 1], points: pass.points)
                }
            }
        } label: {
            Text("무료 보상 기록과 다음 단계").font(.jua(.headline))
        }
        .disclosureGroupStyle(SeasonDisclosureStyle(asset: ClayIcon.Kind.gift.asset))
    }

    private func lockedReward(_ tier: Int, reward: SeasonReward, points: Int) -> some View {
        let needed = tier * SeasonInfo.pointsPerTier - points
        return rewardCard(tier, title: reward.displayTitle,
                          state: "잠김 · \(needed.formatted())포인트 더 필요", symbol: .lock) {
            reward.icon
        } action: {
            EmptyView()
        }
    }

    private func seasonTime(_ pass: SeasonPass, now: Date) -> some View {
        let days = Int(ceil(pass.remaining(at: now) / 86_400))
        let season = "시즌 \(pass.season)"
        let remaining = "\(days)\u{2060}일 남음"
        return Group {
            if pass.isActive(at: now) {
                ViewThatFits(in: .horizontal) {
                    Text("\(season) · \(remaining)")
                        .fixedSize(horizontal: true, vertical: true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(season)
                        Text(remaining)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(season), \(days)일 남음")
            } else {
                Text("\(season) 종료")
            }
        }
        .font(.subheadline.bold())
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ClaySurface(radius: 12, tone: .cushion) }
    }

    private func progressCard(_ pass: SeasonPass, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pass.info.title)
                .font(.jua(.title2)).accessibilityAddTraits(.isHeader)
            Text("\(pass.tier)/\(SeasonInfo.tiers) 단계")
                .font(.subheadline.bold().monospacedDigit())
            if let progress = pass.progress {
                Text("다음 단계까지").font(.subheadline)
                GeometryReader { proxy in
                    let fraction = min(1, max(0, Double(progress.current) / Double(progress.needed)))
                    Capsule().fill(ToyPlanetPanels.lavender)
                        .overlay(alignment: .leading) {
                            Capsule().fill(ToyPlanetPanels.pink)
                                .frame(width: proxy.size.width * fraction)
                        }
                        .overlay(Capsule().strokeBorder(ToyPlanetSurface.edge))
                }
                .frame(height: 10)
                .accessibilityHidden(true)
                Text("\(progress.current) / \(progress.needed) 포인트")
                    .font(.subheadline.bold().monospacedDigit())
            } else {
                Text("모든 단계를 채웠어요").font(.subheadline.bold())
            }
            Text(pass.isActive(at: now) ? "주문을 완료하면 아이템 가치만큼 포인트가 쌓여요."
                 : "받지 않은 보상은 지금 받을 수 있어요.")
                .font(.footnote)
        }
        .clayCard()
    }

    private func rewardCard<Art: View, Action: View>(
        _ tier: Int, title: SeasonRewardTitle, state: String, symbol: ClayIcon.Kind,
        @ViewBuilder art: () -> Art, @ViewBuilder action: () -> Action
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(tier)단계")
                .font(.subheadline.bold()).monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background { ClaySurface(radius: 12, tone: .cushion) }
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        rewardArt(art())
                        rewardDetails(title, state: state, symbol: symbol)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        rewardArt(art())
                        rewardDetails(title, state: state, symbol: symbol)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(tier)단계 \(title.spoken), \(state)")
                action()
            }
        }
        .clayCard()
    }

    private func rewardArt<Art: View>(_ art: Art) -> some View {
        art.frame(width: 56, height: 56)
    }

    private func rewardDetails(_ title: SeasonRewardTitle, state: String, symbol: ClayIcon.Kind) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title.text
            Label {
                Text(state)
            } icon: {
                ClayIcon(kind: symbol, size: 22)
            }
            .font(.subheadline.bold())
        }
    }

    @ViewBuilder
    private func premiumArt(_ image: String) -> some View {
        switch image {
        case "decor": Image(ClayIcon.Kind.lantern.asset).resizable().scaledToFit()
        case "board": Image(ClayIcon.Kind.merge.asset).resizable().scaledToFit()
        default: Image(image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

private struct SeasonDisclosureStyle: DisclosureGroupStyle {
    let asset: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    configuration.isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(asset).resizable().scaledToFit()
                        .frame(width: 26, height: 26)
                        .frame(width: 32, height: 32)
                        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    configuration.label
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.subheadline.bold())
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44, alignment: .leading)
                .clayCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "펼쳐짐" : "접힘")

            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}
