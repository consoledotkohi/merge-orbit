import SwiftUI
import UIKit
import MergeOrbitCore

private enum ShopLayout {
    static let sideInset = Theme.Inset.card
    static let maxWidth: CGFloat = 520
    static let gap = Theme.Spacing.small
    static let sectionLabelHeight = Theme.Touch.minimum
    static let awningHeight: CGFloat = 43
    static let shelfSpacing: CGFloat = 18
    static let cardInset = Theme.Inset.small
    static let minimumColumnWidth: CGFloat = 100
    static let bottomClearance: CGFloat = 24
}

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
    @State private var cosmeticShelfMounted = false
    @State private var preview: CosmeticItem?
    @State private var previewIsOpen = false
    @State private var previewReturn: PreviewReturn?
    @AccessibilityFocusState private var accessibilityFocus: PreviewFocus?
    @FocusState private var keyboardFocus: PreviewFocus?

    private struct PreviewReturn: Hashable {
        let id: String
        let index: Int
    }

    fileprivate enum PreviewFocus: Hashable {
        case info(String), shelf, shop
    }

    @State private var showsEnergyBoxInfo = false
    @State private var showsStorageInfo = false
    @State private var storageInfoPurchase: StorageExpansionConfirmation.Quote?
    @State private var storageInfoIsOpen = false
    @State private var isLeaving = false
    @State private var purchaseFeedback: ShopPurchaseFeedback?
    @State private var cashDetail: ShopCashProduct?
    @State private var storageExpansion = StorageExpansionConfirmation()
    @AccessibilityFocusState(for: .voiceOver) private var seasonShelfTitleFocused: Bool
    @AccessibilityFocusState private var storageFocus: ShopPurchaseFocus?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    private var acceptsNavigation: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active && !isLeaving
            && !previewIsOpen && cashDetail == nil && !showsEnergyBoxInfo && !storageInfoIsOpen
            && storageExpansion.pending == nil
    }

    private var storageShopIsCurrent: Bool {
        isPresented && !isLeaving && !previewIsOpen && cashDetail == nil && !showsEnergyBoxInfo
    }

    private var storageShelfIsCurrent: Bool { storageShopIsCurrent && !storageInfoIsOpen }

    private var previewReturnReady: PreviewReturn? { acceptsNavigation ? previewReturn : nil }

    private var cosmeticItems: [CosmeticItem] {
        CosmeticKind.allCases.flatMap { kind in CosmeticCatalog.all.filter { $0.kind == kind } }
    }

    var body: some View {
        ShopPurchaseHost(store: store, route: .shelves,
                         isPresented: acceptsNavigation,
                         routeAcceptsInput: { acceptsNavigation },
                         feedback: $purchaseFeedback) { purchase in
            shelves(purchase)
                .modifier(StorageExpansionModal(store: store, confirmation: storageExpansion, purchaseTitle: "확장",
                    routeIsCurrent: { storageShelfIsCurrent },
                    restoreFocus: { openedSlot in
                        guard acceptsNavigation, !purchase.isConfirming() else { return }
                        restoreStorageShelfFocus(openedSlot)
                    }, onPurchase: { _ in }))
        }
        .disabled(previewIsOpen || isLeaving)
        .allowsHitTesting(!previewIsOpen && !isLeaving)
        .accessibilityHidden(previewIsOpen || isLeaving)
        .sheet(isPresented: $showsEnergyBoxInfo) {
            ShopEnergyBoxDetail(store: store, feedback: $purchaseFeedback)
        }
        .sheet(isPresented: $showsStorageInfo, onDismiss: {
            storageInfoIsOpen = false
            guard let quote = storageInfoPurchase else { return }
            storageInfoPurchase = nil
            guard storageShelfIsCurrent, acceptsNavigation,
                  quote.offer.revision == store.restoreRevision else { return }
            restoreStorageShelfFocus(quote.capacity)
        }) {
            ShopStorageDetail(store: store, routeIsCurrent: { showsStorageInfo && storageShopIsCurrent }) { quote in
                storageInfoPurchase = quote
                showsStorageInfo = false
            }
        }
        .sheet(item: $preview, onDismiss: { previewIsOpen = false }) {
            CosmeticPreview(item: $0, store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .sheet(item: $cashDetail) {
            ShopCashDetail(product: $0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    private func restoreStorageShelfFocus(_ openedSlot: Int?) {
        storageFocus = store.game.canExpandStorage ||
            (openedSlot != nil && store.game.storageExpansionPrice == nil) ? .storagePrice : .content
    }

    private func shelves(_ purchase: ShopPurchaseControls) -> some View {
        GeometryReader { viewport in
            let shelfWidth = viewport.size.width - 2 * (ShopLayout.sideInset + ShopLayout.gap)
            let threeColumns = 3 * ShopLayout.minimumColumnWidth + 2 * ShopLayout.gap
            let columns = textSize.isAccessibilitySize ? 1 : shelfWidth >= threeColumns ? 3 : 2
            ScrollViewReader { proxy in
                VStack(spacing: ShopLayout.gap) {
                    header(width: viewport.size.width - 2 * ShopLayout.sideInset, purchase: purchase)
                        .padding(.horizontal, ShopLayout.sideInset)
                    sectionButtons(proxy: proxy)
                        .padding(.horizontal, ShopLayout.sideInset)
                    GeometryReader { shelves in
                        observeShelfDrag(ScrollView {
                            VStack(spacing: ShopLayout.shelfSpacing) {
                                shelf(.convenience) { conveniences(columns: columns, purchase: purchase) }
                                shelf(.cosmetic, canFocus: purchase.canInteract()) {
                                    cosmetics(columns: columns, purchase: purchase)
                                }
                                shelf(.darkMatter) { darkMatter(columns: columns) }
                                shelf(.season, minHeight: max(0, shelves.size.height - ShopLayout.bottomClearance)) {
                                    SeasonPassTab(store: store, shelfTitleFocused: $seasonShelfTitleFocused)
                                }
                            }
                            .padding(.horizontal, ShopLayout.sideInset)
                            .padding(.bottom, ShopLayout.bottomClearance)
                        })
                        .coordinateSpace(name: Self.scrollSpace)
                        .accessibilityIdentifier("shop.shelves")
                        .onPreferenceChange(ShopSectionOffsets.self) { offsets in
                            cosmeticShelfMounted = offsets[.cosmetic] != nil
                            guard let first = Self.sections.first, let firstOffset = offsets[first] else { return }
                            let activationY = shelves.size.height / 4
                            visibleSection = firstOffset >= 0 ? first : Self.sections.last {
                                (offsets[$0] ?? .infinity) <= activationY
                            } ?? first
                        }
                    }
                    .task { @MainActor in
                        guard !entered else { return }
                        entered = true
                        if let cosmeticID, CosmeticCatalog.item(cosmeticID) != nil {
                            await Task.yield()
                            guard !Task.isCancelled, acceptsNavigation else { return }
                            proxy.scrollTo(cosmeticID, anchor: .top)
                            accessibilityFocus = .shop
                            keyboardFocus = .shop
                        } else if tab != .cosmetic && tab != .convenience {
                            await Task.yield()
                            jump(to: tab, using: proxy, animated: false)
                        }
                    }
                }
                .task(id: previewReturnReady) {
                    guard let route = previewReturnReady else { return }
                    let target: PreviewFocus
                    if cosmeticItems.contains(where: { $0.id == route.id }) {
                        // The existing information button stays mounted through ownership changes.
                        target = .info(route.id)
                    } else if !cosmeticItems.isEmpty {
                        let neighbor = cosmeticItems[min(route.index, cosmeticItems.count - 1)]
                        proxy.scrollTo(neighbor.id, anchor: .center)
                        target = .info(neighbor.id)
                    } else if cosmeticShelfMounted {
                        proxy.scrollTo(Tab.cosmetic, anchor: .top)
                        target = .shelf
                    } else {
                        target = .shop
                    }
                    await Task.yield()
                    guard !Task.isCancelled, previewReturnReady == route else { return }
                    accessibilityFocus = target
                    keyboardFocus = target
                    previewReturn = nil
                }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .allowsHitTesting(!isLeaving)
        .frame(maxWidth: ShopLayout.maxWidth)
        .frame(maxWidth: .infinity)
        .background { ClaySky() }
        .preferredColorScheme(.light)
        .accessibilityAction(.escape) { leave(purchase) }
        .onDisappear(perform: cancelShelfJump)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancelShelfJump() }
        }
    }

    private func leave(_ purchase: ShopPurchaseControls) {
        guard acceptsNavigation && !purchase.isConfirming() else { return }
        isLeaving = true
        cancelShelfJump()
        dismiss()
    }

    private func header(width: CGFloat, purchase: ShopPurchaseControls) -> some View {
        VStack(spacing: ShopLayout.gap) {
            StationHUD(store: store, width: width, spacing: Theme.Spacing.tight,
                       onProfile: nil, onEnergy: nil, onMatter: nil,
                       closeLabel: "상점 닫기", closeSize: .glyph,
                       onClose: { leave(purchase) })

            HStack(spacing: 0) {
                ForEach(0..<7) { stripe in
                    ClaySurface(radius: 13, tone: Self.awningColors[stripe % Self.awningColors.count],
                                awningStripe: true)
                }
            }
            .frame(height: ShopLayout.awningHeight)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14))
            .shadow(color: ToyPlanetSurface.ink.opacity(0.23), radius: 3, y: 4)
            .accessibilityHidden(true)
            .overlay {
                Text("상점")
                    .font(.jua(.headline))
                    .accessibilityAddTraits(.isHeader)
                    .focusable(purchase.canInteract())
                    .focused($keyboardFocus, equals: .shop)
                    .accessibilityFocused($accessibilityFocus, equals: .shop)
                    .accessibilityFocused(purchase.focus, equals: .content)
            }
        }
    }

    private static let awningColors: [ClaySurface.Tone] = [.selected, .cream]

    @ViewBuilder
    private func sectionButtons(proxy: ScrollViewProxy) -> some View {
        if textSize.isAccessibilitySize {
            VStack(spacing: ShopLayout.gap) {
                sectionRow(Self.sections.prefix(2), proxy: proxy)
                sectionRow(Self.sections.suffix(2), proxy: proxy)
            }
        } else {
            sectionRow(Self.sections[...], proxy: proxy)
        }
    }

    private func sectionRow(_ sections: ArraySlice<Tab>, proxy: ScrollViewProxy) -> some View {
        HStack(spacing: ShopLayout.gap) {
            ForEach(sections, id: \.self) { section in
                ClayTabButton(id: section, selected: (requestedSection ?? visibleSection) == section,
                              tone: section.tone, idleTone: .cream, radius: Theme.Radius.tile,
                              elevation: .low, pressDepth: 2) {
                    guard acceptsNavigation else { return }
                    jump(to: section, using: proxy, animated: !reduceMotion)
                } label: {
                    Text(section.title)
                        .font(.jua(.subheadline))
                        .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 4)
                        .frame(minWidth: Theme.Touch.minimum, maxWidth: .infinity, minHeight: ShopLayout.sectionLabelHeight)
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

    private func shelf<Content: View>(_ section: Tab, minHeight: CGFloat? = nil, canFocus: Bool = false,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: ShopLayout.gap) {
            if section == .cosmetic {
                shelfTitle(section)
                    .focusable(canFocus)
                    .focused($keyboardFocus, equals: .shelf)
                    .accessibilityFocused($accessibilityFocus, equals: .shelf)
            } else if section == .season {
                shelfTitle(section).accessibilityFocused($seasonShelfTitleFocused)
            } else {
                shelfTitle(section)
            }

            content()
        }
        .padding(ShopLayout.gap)
        .background { ClaySurface(radius: Theme.Radius.card, tone: .shelf) }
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

    private func shelfTitle(_ section: Tab) -> some View {
        Text(section.title).font(.jua(.title3))
            .padding(.horizontal, ShopLayout.gap)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: ShopLayout.sectionLabelHeight)
            .background { ClaySurface(radius: Theme.Radius.tile, tone: section.tone, elevation: .low) }
            .accessibilityAddTraits(.isHeader)
    }

    private func cosmetics(columns: Int, purchase: ShopPurchaseControls) -> some View {
        ShopProductRows(columns: columns) {
            ForEach(cosmeticItems, id: \.id) { item in
                CosmeticTile(item: item, store: store, preview: { item in
                    guard acceptsNavigation, purchase.canInteract(),
                          let index = cosmeticItems.firstIndex(where: { $0.id == item.id }) else { return }
                    cancelShelfJump()
                    accessibilityFocus = nil
                    keyboardFocus = nil
                    previewReturn = PreviewReturn(id: item.id, index: index)
                    previewIsOpen = true
                    preview = item
                }, shopPurchase: purchase, shopStyle: true,
                   previewAccessibilityFocus: $accessibilityFocus, previewKeyboardFocus: $keyboardFocus,
                   canEquip: { acceptsNavigation && purchase.canInteract() })
                    .id(item.id)
            }
        }
    }

    private func conveniences(columns: Int, purchase: ShopPurchaseControls) -> some View {
        VStack(spacing: ShopLayout.gap) {
            ShopProductRows(columns: columns) {
                ShopEnergyBoxCard(store: store, purchase: purchase) {
                    purchaseFeedback = nil
                    showsEnergyBoxInfo = true
                }
                ShopStorageCard(store: store, expansion: storageExpansion, focus: $storageFocus,
                                canOpen: { storageShelfIsCurrent && purchase.canInteract() }) {
                    storageInfoIsOpen = true
                    showsStorageInfo = true
                }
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
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: ShopLayout.gap))
            : AnyLayout(HStackLayout(spacing: ShopLayout.gap))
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
        .padding(ShopLayout.cardInset)
        .background { ClaySurface(radius: Theme.Radius.tile, tone: .cushion) }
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
        guard motion.scrollView.window != nil,
              !motion.scrollView.isTracking, !motion.scrollView.isDragging else {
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
    var purchaseFocus: AccessibilityFocusState<ShopPurchaseFocus?>.Binding?
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Theme.Spacing.small) {
            ClayPopupHeader(close: CloseButton(size: .compact) { dismiss() }) {
                if let purchaseFocus {
                    ClayTitle(title: title, font: .jua(.title3))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused(purchaseFocus, equals: .content)
                } else {
                    ClayTitle(title: title, font: .jua(.title3))
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.regular) { content }
                    .clayCard()
                    .padding(.bottom, Theme.Inset.small)
            }
        }
        .padding(Theme.Inset.panel)
        .foregroundStyle(ToyPlanetSurface.ink)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .presentationBackground { ClaySky().accessibilityHidden(true) }
    }
}

private struct ShopProductRows: Layout {
    let columns: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let idealWidth = CGFloat(columns) * ShopLayout.minimumColumnWidth + CGFloat(columns - 1) * ShopLayout.gap
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? idealWidth
        let column = columnWidth(in: width)
        let heights = rows(in: subviews).map { rowHeight($0, columnWidth: column) }
        return CGSize(width: width, height: heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * ShopLayout.gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = columnWidth(in: bounds.width)
        var y = bounds.minY
        for row in rows(in: subviews) {
            let height = rowHeight(row, columnWidth: column)
            for (index, card) in row.enumerated() {
                let x = bounds.minX + CGFloat(index) * (column + ShopLayout.gap)
                card.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .init(width: column, height: height))
            }
            y += height + ShopLayout.gap
        }
    }

    private func columnWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - CGFloat(columns - 1) * ShopLayout.gap) / CGFloat(columns))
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
            Spacer(minLength: ShopLayout.gap)
            action.fixedSize(horizontal: false, vertical: true)
        }
        .padding(ShopLayout.cardInset)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: Theme.Radius.tile, tone: .cushion) }
    }
}

private struct ShopTileFace<Art: View>: View {
    let title: String
    let informationLabel: String
    let info: () -> Void
    var accessibilityFocus: AccessibilityFocusState<ShopScreen.PreviewFocus?>.Binding?
    var keyboardFocus: FocusState<ShopScreen.PreviewFocus?>.Binding?
    var cosmeticID: String?
    var storageFocus: AccessibilityFocusState<ShopPurchaseFocus?>.Binding?
    @ViewBuilder let art: Art

    var body: some View {
        VStack(spacing: 3) {
            art
                .frame(maxWidth: .infinity)
                .frame(height: 83)
                .background(alignment: .bottom) {
                    ClayArtShadow(width: 48).padding(.bottom, 3)
                }
                .padding(.top, ShopLayout.gap)
                .accessibilityHidden(true)
                .overlay(alignment: .topTrailing) {
                    if let cosmeticID, let accessibilityFocus, let keyboardFocus {
                        InfoButton(label: informationLabel, action: info)
                            .accessibilityFocused(accessibilityFocus, equals: .info(cosmeticID))
                            .focused(keyboardFocus, equals: .info(cosmeticID))
                    } else {
                        InfoButton(label: informationLabel, action: info)
                    }
                }
            if let storageFocus {
                titleLabel.accessibilityFocused(storageFocus, equals: .content)
            } else {
                titleLabel
            }
        }
    }

    private var titleLabel: some View {
        Text(title)
            .font(.jua(.subheadline))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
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
            ShopDetail(title: "에너지 상자", purchaseFocus: purchase.focus) {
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
        .frame(maxWidth: .infinity, minHeight: Theme.Touch.actionHeight)
        .background { ClaySurface(radius: Theme.Radius.tile, tone: fill) }
    }
}

private struct ShopStorageCard: View {
    let store: GameStore
    let expansion: StorageExpansionConfirmation
    let focus: AccessibilityFocusState<ShopPurchaseFocus?>.Binding
    let canOpen: () -> Bool
    let info: () -> Void

    var body: some View {
        ShopProductCard {
            ShopTileFace(title: "창고 칸 확장", informationLabel: "창고 칸 확장 정보",
                         info: { if canOpen() { info() } }, storageFocus: focus) {
                Image(decorative: "toy-planet-storage").resizable().scaledToFit()
                    .frame(width: 78, height: 78)
            }
        } action: {
            ShopStoragePriceButton(store: store, expansion: expansion, focus: focus, canOpen: canOpen)
        }
    }
}

private struct ShopStorageDetail: View {
    let store: GameStore
    let routeIsCurrent: () -> Bool
    let onPurchase: (StorageExpansionConfirmation.Quote) -> Void
    @State private var expansion = StorageExpansionConfirmation()
    @AccessibilityFocusState private var focus: ShopPurchaseFocus?
    @Environment(\.isPresented) private var isPresented
    @Environment(\.scenePhase) private var scenePhase

    private var isCurrent: Bool { isPresented && routeIsCurrent() }

    var body: some View {
        let capacity = store.game.storageCapacity
        ShopDetail(title: "창고 칸 확장", purchaseFocus: $focus) {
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
            ShopStoragePriceButton(store: store, expansion: expansion, focus: $focus,
                                   canOpen: { isCurrent && scenePhase == .active })
        }
        .modifier(StorageExpansionModal(store: store, confirmation: expansion, purchaseTitle: "확장",
            routeIsCurrent: { isCurrent },
            restoreFocus: { _ in focus = store.game.canExpandStorage ? .storagePrice : .content },
            onPurchase: onPurchase))
    }
}

private struct ShopStoragePriceButton: View {
    let store: GameStore
    let expansion: StorageExpansionConfirmation
    let focus: AccessibilityFocusState<ShopPurchaseFocus?>.Binding
    let canOpen: () -> Bool

    var body: some View {
        if let price = store.game.storageExpansionPrice {
            let canExpand = store.game.canExpandStorage
            let offer = StorageExpansionConfirmation.Offer(
                revision: store.restoreRevision, capacity: store.game.storageCapacity, price: price)
            BoundedClayAction(actionID: offer, style: ClayActionStyle(tone: .currencyPrice), isCurrent: {
                canOpen() && expansion.pending == nil && offer.isAvailable(in: store)
            }) {
                guard canOpen() else { return }
                expansion.present(offer, in: store)
            } label: {
                ShopPriceLabel(price: price)
            }
            .disabled(!canExpand)
            .accessibilityLabel("한 칸 확장, \(price.shopLabel)\(canExpand ? "" : ", 잔액 부족")")
            .accessibilityFocused(focus, equals: .storagePrice)
        } else {
            ShopStatusLabel(title: "최대 용량", symbol: .check, fill: .mint)
                .accessibilityElement(children: .combine)
                .accessibilityFocused(focus, equals: .storagePrice)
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
    fileprivate var previewAccessibilityFocus: AccessibilityFocusState<ShopScreen.PreviewFocus?>.Binding?
    fileprivate var previewKeyboardFocus: FocusState<ShopScreen.PreviewFocus?>.Binding?
    fileprivate var canEquip: (() -> Bool)?

    var body: some View {
        if shopStyle {
            ShopProductCard {
                ShopTileFace(title: item.name, informationLabel: "\(item.kind.title) \(item.name) 미리보기",
                             info: { preview?(item) }, accessibilityFocus: previewAccessibilityFocus,
                             keyboardFocus: previewKeyboardFocus, cosmeticID: item.id) {
                    item.icon.frame(width: 80, height: 80)
                }
                shopPurchase?.cosmeticFeedback(for: item.id)
            } action: {
                action(for: item)
            }
        } else {
            VStack(spacing: Theme.Spacing.tight) {
                legacyThumbnail
                Text(item.name)
                    .font(Theme.Typography.captionSmall)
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
                    if shopStyle {
                        guard canEquip?() == true, store.game.station.wardrobe.owns(item.id),
                              !store.game.station.wardrobe.isEquipped(item.id) else { return }
                    }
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
            .foregroundStyle(Theme.Palette.cardEdge)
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
    case content, previewTitle, confirmation, storagePrice, price(ShopPurchaseProduct)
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
    let revision: Int
    let focus: AccessibilityFocusState<ShopPurchaseFocus?>.Binding
    let feedback: ShopPurchaseFeedback?
    let isConfirming: () -> Bool
    let canInteract: () -> Bool
    let canOpen: (ShopPurchaseOffer) -> Bool
    let open: (ShopPurchaseOffer) -> Void

    private struct PriceAction: Hashable {
        let route: ShopPurchaseRoute
        let revision: Int
        let price: ShopPurchaseOffer.PriceID
    }

    func priceButton<Label: View>(
        _ offer: ShopPurchaseOffer, available: Bool, @ViewBuilder label: @escaping () -> Label
    ) -> some View {
        BoundedClayAction(actionID: PriceAction(route: route, revision: revision, price: offer.priceID),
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
    var routeAcceptsInput: () -> Bool = { true }
    var onEnergyBoxPurchase: (() -> Void)?
    @Binding var feedback: ShopPurchaseFeedback?
    @ViewBuilder let content: (ShopPurchaseControls) -> Content

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: ShopPurchaseFocus?
    @State private var confirmation: ClayConfirmation<Request>?
    @State private var suspended = false
    @State private var returnFocus: Request?

    private struct Request {
        let route: ShopPurchaseRoute
        let revision: Int
        let offer: ShopPurchaseOffer
    }

    private enum Validation: Equatable {
        case available
        case invalid(String?)
    }

    private var acceptsInput: Bool {
        isPresented && routeAcceptsInput() && !suspended && scenePhase == .active && UIApplication.shared.applicationState == .active
    }

    private var canInteract: Bool { acceptsInput && confirmation == nil }

    private struct FocusUpdate: Equatable {
        let confirmationID: UUID?
        let acceptsInput: Bool
    }

    private var focusUpdate: FocusUpdate {
        FocusUpdate(confirmationID: confirmation?.id, acceptsInput: acceptsInput)
    }

    var body: some View {
        let revision = store.restoreRevision
        content(ShopPurchaseControls(route: route, revision: revision, focus: $focus, feedback: feedback,
                                     isConfirming: { confirmation != nil }, canInteract: { canInteract },
                                     canOpen: { store.restoreRevision == revision && canOpen($0) },
                                     open: { if store.restoreRevision == revision { open($0) } }))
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
            .task(id: focusUpdate) { [update = focusUpdate] in
                guard !Task.isCancelled, focusUpdate == update else { return }
                if let confirmation {
                    if isCurrent(confirmation) { focus = .confirmation }
                } else if let request = returnFocus {
                    returnFocus = nil
                    await Task.yield()
                    guard !Task.isCancelled, focusUpdate == update, canInteract,
                          request.route == route, request.revision == store.restoreRevision else { return }
                    focus = returnTarget(for: request.offer.product)
                }
            }
            .onChange(of: acceptsInput) { _, acceptsInput in
                if !acceptsInput { invalidate() }
            }
            .onChange(of: store.restoreRevision) { _, revision in
                guard let confirmation, confirmation.value.revision != revision else { return }
                let status = validate(confirmation.value, boxQuote: store.energyBoxQuote)
                if case .invalid(let message) = status {
                    dismiss(confirmation, feedback: message)
                } else {
                    dismiss(confirmation)
                }
            }
            .onChange(of: confirmation.map { validate($0.value, boxQuote: store.energyBoxQuote) }) { _, status in
                guard let confirmation, confirmation.value.revision == store.restoreRevision,
                      case .invalid(let message) = status else { return }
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
                cancel: { if isCurrent(current) { dismiss(current) } },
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
        .background { ClayPopupSurface(radius: Theme.Radius.framedPopup) }
        .shadow(color: ToyPlanetSurface.ink.opacity(0.28), radius: 12, y: 6)
        .padding(.horizontal, Theme.Inset.card)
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
            validate(Request(route: route, revision: store.restoreRevision, offer: offer),
                     boxQuote: store.game.energyBoxPurchaseQuote(now: .now)) == .available
    }

    private func open(_ offer: ShopPurchaseOffer) {
        guard canOpen(offer) else { return }
        feedback = nil
        returnFocus = nil
        confirmation = ClayConfirmation(value: Request(route: route, revision: store.restoreRevision, offer: offer))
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

    private func returnTarget(for product: ShopPurchaseProduct) -> ShopPurchaseFocus {
        let fallback: ShopPurchaseFocus
        if case .cosmeticPreview = route { fallback = .previewTitle } else { fallback = .content }
        guard route.offers(product) else { return fallback }
        switch product {
        case .energyBox:
            return store.energyBoxQuote.isAvailable ? .price(product) : fallback
        case .cosmetic(let id):
            guard let item = CosmeticCatalog.item(id), let price = item.price,
                  canOpen(.cosmetic(item, price)) else { return fallback }
            return .price(product)
        }
    }

    private func isCurrent(_ current: ClayConfirmation<Request>) -> Bool {
        acceptsInput && confirmation?.id == current.id && current.value.route == route &&
            current.value.revision == store.restoreRevision
    }

    private func invalidate() {
        confirmation = nil
        returnFocus = nil
    }

    private func dismiss(_ current: ClayConfirmation<Request>, feedback message: String? = nil) {
        guard confirmation?.id == current.id else { return }
        let product = current.value.offer.product
        returnFocus = Request(route: current.value.route, revision: store.restoreRevision,
                              offer: current.value.offer)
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
                    if let onEnergyBoxPurchase {
                        returnFocus = nil
                        onEnergyBoxPurchase()
                    }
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
    @State private var isClosing = false
    @FocusState private var titleFocused: Bool
    @State private var feedback: ShopPurchaseFeedback?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ShopPurchaseHost(store: store, route: .cosmeticPreview(item.id), isPresented: !isClosing,
                         routeAcceptsInput: { !isClosing }, feedback: $feedback) { purchase in
            detail(purchase)
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationBackgroundInteraction(.disabled)
        .presentationBackground { ClaySky().accessibilityHidden(true) }
    }

    private func detail(_ purchase: ShopPurchaseControls) -> some View {
        let wardrobe = store.game.station.wardrobe
        return VStack(spacing: Theme.Spacing.small) {
            ClayPopupHeader(close: CloseButton(label: "미리보기 닫기", size: .compact) {
                close(purchase)
            }) {
                ClayTitle(title: item.name, font: .jua(.title3))
                    .accessibilityAddTraits(.isHeader)
                    .focusable(purchase.canInteract())
                    .focused($titleFocused)
                    .accessibilityFocused(purchase.focus, equals: .previewTitle)
            }
            HStack(spacing: Theme.Spacing.small) {
                CurrencyAmount(currency: .credits, amount: store.game.station.credits, iconSize: 24)
                CurrencyAmount(currency: .darkMatter, amount: store.game.station.darkMatter, iconSize: 24)
            }
            .font(.system(.footnote, design: .rounded, weight: .heavy))
            .monospacedDigit()
            ScrollView {
                VStack(spacing: Theme.Spacing.regular) {
                    if let art = item.art {
                        Image(art).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 300)
                            .padding(Theme.Inset.small)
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
                            Button {
                                let latest = store.game.station.wardrobe
                                guard purchase.canInteract(), latest.owns(item.id),
                                      !latest.isEquipped(item.id) else { return }
                                store.equipCosmetic(item.id)
                            } label: { ShopEquipLabel() }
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
        .padding(Theme.Inset.panel)
        .foregroundStyle(ToyPlanetSurface.ink)
        .task {
            guard purchase.canInteract() else { return }
            purchase.focus.wrappedValue = .previewTitle
            titleFocused = true
        }
        .accessibilityAction(.escape) { close(purchase) }
        .onKeyPress(.escape) { close(purchase) ? .handled : .ignored }
    }

    @discardableResult
    private func close(_ purchase: ShopPurchaseControls) -> Bool {
        guard purchase.canInteract() else { return false }
        isClosing = true
        dismiss()
        return true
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

    private struct ClaimContact: Hashable {
        let claim: Claim
        let revision: Int
    }

    private struct ClaimAvailability: Equatable {
        let revision: Int
        let currentSeason: Int?
        let claims: [Claim]
    }

    private enum Focus: Hashable {
        case receipt
        case claim(Claim)
        case seasonTitle
    }

    let store: GameStore
    let shelfTitleFocused: AccessibilityFocusState<Bool>.Binding
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var tierNumberSize: CGFloat = 38
    @State private var receipt: String?
    @State private var receiptAnnounced = false
    @AccessibilityFocusState(for: .voiceOver) private var focus: Focus?

    private func claimButton(_ tier: Int, pass: SeasonPass, reward: SeasonReward) -> some View {
        let claim = Claim(season: pass.season, tier: tier)
        let revision = store.restoreRevision
        // A restored save can still offer this claim while a finger is down.
        return BoundedClayAction(
            actionID: ClaimContact(claim: claim, revision: revision), style: ClayActionStyle(tone: .action, expands: false),
            isCurrent: { store.restoreRevision == revision }
        ) {
            guard let received = store.claimSeasonReward(tier: tier, season: pass.season, revision: revision) else { return }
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
        let previousPasses = store.game.previousSeasonPasses
        let claimablePasses = (pass.map { [$0] } ?? []) + previousPasses
        let availability = ClaimAvailability(
            revision: store.restoreRevision,
            currentSeason: pass?.season,
            claims: claimablePasses.flatMap { pass in
                pass.claimableTiers.map { Claim(season: pass.season, tier: $0) }
            }
        )

        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            if let pass {
                progressCard(pass, now: store.now)
            } else {
                Text("진행 중인 시즌이 없어요.").font(.subheadline)
            }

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

            if let pass {
                claimRows(pass, previous: false)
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
                LazyVStack(spacing: Theme.Spacing.medium) {
                    ForEach(Self.premium.keys.sorted(), id: \.self) { tier in
                        if let (title, image) = Self.premium[tier] {
                            rewardCard(tier, title: title) {
                                premiumArt(image)
                            }
                        }
                    }
                }
            } label: {
                premiumPreview
            }
            .disclosureGroupStyle(SeasonDisclosureStyle(tone: .violet))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: availability) { old, new in
            updateClaimFocus(from: old, to: new)
        }
    }

    private func updateClaimFocus(from old: ClaimAvailability, to new: ClaimAvailability) {
        let restored = old.revision != new.revision
        if restored {
            receipt = nil
            receiptAnnounced = false
        }

        guard UIAccessibility.isVoiceOverRunning else { return }
        switch focus {
        case .claim(let claim) where old.claims.contains(claim) && !new.claims.contains(claim):
            if let next = new.claims.first(where: { $0.season == claim.season }) {
                focus = .claim(next)
                return
            }
        case .receipt where restored:
            break
        case .seasonTitle where new.currentSeason == nil:
            break
        default:
            return
        }

        if new.currentSeason != nil {
            focus = .seasonTitle
        } else {
            shelfTitleFocused.wrappedValue = true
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
                } else if claimable.count > 1 {
                    Text("받을 수 있는 무료 보상")
                        .font(.jua(.headline)).accessibilityAddTraits(.isHeader)
                }
                ForEach(claimable, id: \.self) { tier in
                    let reward = pass.info.freeTrack[tier - 1]
                    claimRow(tier, pass: pass, reward: reward, showsFreeLabel: !previous && claimable.count == 1)
                }
            }
        }
    }

    @ViewBuilder
    private func rewardTrack(_ pass: SeasonPass) -> some View {
        let claimed = (1...SeasonInfo.tiers).filter { pass.isClaimed($0) }
        let upcoming = (1...SeasonInfo.tiers).filter { $0 > pass.tier }
        let rewards = pass.info.freeTrack
        DisclosureGroup {
            LazyVStack(spacing: Theme.Spacing.medium) {
                ForEach(claimed.reversed(), id: \.self) { tier in
                    let reward = rewards[tier - 1]
                    rewardCard(tier, title: reward.displayTitle, state: "받음", symbol: .check) {
                        reward.icon
                    }
                }
                ForEach(upcoming, id: \.self) { tier in
                    let reward = rewards[tier - 1]
                    let needed = tier * SeasonInfo.pointsPerTier - pass.points
                    let state = pass.isActive(at: store.now)
                        ? "잠김 · \(needed.formatted())포인트 더 필요" : "잠김"
                    rewardCard(tier, title: reward.displayTitle, state: state, symbol: .lock) {
                        reward.icon
                    }
                }
            }
        } label: {
            Text("무료 보상 기록과 다음 단계").font(.jua(.headline))
        }
        .disclosureGroupStyle(SeasonDisclosureStyle(asset: ClayIcon.Kind.gift.asset))
    }

    private var rewardRowLayout: AnyLayout {
        if textSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.small))
        } else {
            AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        }
    }

    private func claimRow(_ tier: Int, pass: SeasonPass, reward: SeasonReward, showsFreeLabel: Bool) -> some View {
        rewardRowLayout {
            HStack(spacing: Theme.Spacing.small) {
                reward.icon
                    .frame(width: 42, height: 42)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text(showsFreeLabel ? "\(tier)단계 무료 보상" : "\(tier)단계")
                        .font(.subheadline.bold().monospacedDigit())
                    reward.displayTitle.text
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityHidden(true)
            claimButton(tier, pass: pass, reward: reward)
                .fixedSize(horizontal: true, vertical: false)
        }
        .clayCard(inset: Theme.Inset.small)
    }

    private func seasonTime(_ pass: SeasonPass, now: Date) -> Text {
        let season = "시즌 \(pass.season)"
        if now < pass.startedAt { return Text("\(season) 시작 전") }
        if !pass.isActive(at: now) { return Text("\(season) 종료") }
        let days = Int(ceil(pass.remaining(at: now) / 86_400))
        return Text("\(season) · \(days)일 남음")
    }

    private func progressCard(_ pass: SeasonPass, now: Date) -> some View {
        let active = pass.isActive(at: now)
        let nextTier = pass.tier + 1
        let progress = pass.progress
        let fraction = progress.map { Double($0.current) / Double($0.needed) } ?? 1

        return VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            let title = Text(pass.info.title)
                .font(.jua(.title2)).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: .seasonTitle)
            let time = seasonTime(pass, now: now).font(.subheadline.bold())
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                    title.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    time.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    title
                    time
                }
            }

            rewardRowLayout {
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text("\(pass.tier)/\(SeasonInfo.tiers)")
                        .font(.system(size: tierNumberSize, weight: .black, design: .rounded).monospacedDigit())
                    Text("단계").font(.jua(.subheadline))
                }
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: textSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(SeasonInfo.tiers)단계 중 \(pass.tier)단계")

                if active && nextTier <= SeasonInfo.tiers {
                    let reward = pass.info.freeTrack[nextTier - 1]
                    HStack(spacing: Theme.Spacing.small) {
                        reward.icon
                            .frame(width: 52, height: 52)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                            Text("다음 무료 보상").font(.subheadline.bold())
                            reward.displayTitle.text
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            GeometryReader { proxy in
                Capsule().fill(ToyPlanetPanels.lavender)
                    .overlay(alignment: .leading) {
                        Capsule().fill(ToyPlanetPanels.pink)
                            .frame(width: proxy.size.width * min(1, max(0, fraction)))
                    }
                    .overlay(Capsule().strokeBorder(ToyPlanetSurface.edge))
            }
            .frame(height: 16)
            .accessibilityHidden(true)

            if let progress {
                let points = Text("\(progress.current)/\(progress.needed) 포인트").monospacedDigit()
                let remaining = Text("\(progress.needed - progress.current)포인트 남음").monospacedDigit()
                if active {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            points.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: Theme.Spacing.small)
                            remaining.fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                            points
                            remaining
                        }
                    }
                    .font(.subheadline.bold())
                } else {
                    points.font(.subheadline.bold())
                }
            } else {
                Text("모든 단계를 채웠어요").font(.subheadline.bold())
            }

            if active && progress != nil {
                Text("주문 완료 시 아이템 가치만큼 포인트가 쌓여요.").font(.footnote)
            } else if !active && !pass.claimableTiers.isEmpty {
                Text("받지 않은 보상을 받을 수 있어요.").font(.footnote)
            }
        }
        .clayCard()
    }

    private var premiumPreview: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.small) {
                premiumHeading.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                premiumThumbnails
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                premiumHeading
                premiumThumbnails
            }
        }
    }

    private var premiumHeading: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            Text("프리미엄 미리보기").font(.jua(.headline))
            Text("\(9_900.formatted())원 · 결제 준비 중").font(.footnote)
        }
    }

    private var premiumThumbnails: some View {
        HStack(spacing: Theme.Spacing.tight) {
            ForEach([30, 10, 5], id: \.self) { tier in
                if let (title, image) = Self.premium[tier] {
                    premiumArt(image)
                        .frame(width: 36, height: 36)
                        .accessibilityLabel(title.spoken)
                }
            }
        }
    }

    private func rewardCard<Art: View>(
        _ tier: Int, title: SeasonRewardTitle, state: String? = nil, symbol: ClayIcon.Kind = .lock,
        @ViewBuilder art: () -> Art
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            Text("\(tier)단계")
                .font(.subheadline.bold()).monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Inset.small)
                .background { ClaySurface(radius: 12, tone: .cushion) }

            rewardRowLayout {
                art().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    title.text
                    if let state {
                        Label {
                            Text(state)
                        } icon: {
                            ClayIcon(kind: symbol, size: 22)
                        }
                        .font(.subheadline.bold())
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .clayCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tier)단계 \(title.spoken)\(state.map { ", \($0)" } ?? "")")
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
    var asset: String?
    var tone: ClaySurface.Tone = .cream
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    configuration.isExpanded.toggle()
                }
            } label: {
                HStack(spacing: Theme.Spacing.medium) {
                    if let asset {
                        Image(asset).resizable().scaledToFit()
                            .frame(width: 26, height: 26)
                            .frame(width: 32, height: 32)
                            .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityHidden(true)
                    }
                    configuration.label
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.subheadline.bold())
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Theme.Touch.minimum, alignment: .leading)
                .clayCard(tone: tone)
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
