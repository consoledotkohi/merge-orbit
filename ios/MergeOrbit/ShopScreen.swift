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

        fileprivate var tone: ShopSurface.Tone {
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
    @State private var visibleSection: Tab = .convenience
    @State private var entered = false
    @State private var preview: CosmeticItem?
    @State private var buying: CosmeticItem?
    @State private var cashDetail: ShopCashProduct?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        GeometryReader { viewport in
            let columns = textSize.isAccessibilitySize ? 1 : viewport.size.width >= 340 ? 3 : 2
            ScrollViewReader { proxy in
                VStack(spacing: 8) {
                    header
                    sectionButtons(proxy: proxy)
                    GeometryReader { shelves in
                        ScrollView {
                            VStack(spacing: 18) {
                                shelf(.convenience) { conveniences(columns: columns) }
                                shelf(.cosmetic) { cosmetics(columns: columns) }
                                shelf(.darkMatter) { darkMatter(columns: columns) }
                                shelf(.season, minHeight: max(0, shelves.size.height - 24)) {
                                    SeasonPassTab(store: store)
                                }
                            }
                            .padding(.horizontal, 2)
                            .padding(.bottom, 24)
                        }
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
                        if tab != .cosmetic && tab != .convenience {
                            await Task.yield()
                            proxy.scrollTo(tab, anchor: .top)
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
        .sheet(item: $preview) {
            CosmeticPreview(item: $0, store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .sheet(item: $cashDetail) {
            ShopCashDetail(product: $0)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .cosmeticPurchase($buying, store: store, usesShopTerms: true)
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { balances(singleLine: true) }
                    VStack(alignment: .leading, spacing: 3) { balances(singleLine: false) }
                }
                Spacer(minLength: 0)
                ShopCloseButton(label: "상점 닫기") { dismiss() }
            }
            .padding(.horizontal, 6)

            ZStack {
                HStack(spacing: 0) {
                    ForEach(0..<7) { stripe in
                        ShopSurface(radius: 13, tone: Self.awningColors[stripe % Self.awningColors.count],
                                    awningStripe: true)
                    }
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14))
                .shadow(color: ToyPlanetSurface.ink.opacity(0.23), radius: 3, y: 4)
                .padding(.bottom, 5)
                .accessibilityHidden(true)

                HStack(spacing: 10) {
                    ShopStar(size: 19).rotationEffect(.degrees(-15))
                    ShopStar(size: 24).offset(y: -3)
                    ShopStar(size: 19).rotationEffect(.degrees(15))
                }
                .accessibilityHidden(true)
            }
            .frame(minHeight: 49)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static let awningColors: [ShopSurface.Tone] = [.selected, .cream, .violet, .mint]

    private func sectionButtons(proxy: ScrollViewProxy) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(Self.sections, id: \.self) { section in
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                        proxy.scrollTo(section, anchor: .top)
                    }
                } label: {
                    let selected = visibleSection == section
                    Text(section.title)
                        .font(.jua(.subheadline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 3)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                        .background { ShopSurface(radius: 14, tone: selected ? section.tone : .cream) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(ShopPressStyle())
                .accessibilityAddTraits(visibleSection == section ? .isSelected : [])
                .accessibilityValue(visibleSection == section ? "선택됨" : "")
                .accessibilityIdentifier("shop.jump.\(section)")
            }
        }
    }

    @ViewBuilder
    private func balances(singleLine: Bool) -> some View {
        balance(.credits, value: store.game.station.credits, singleLine: singleLine)
        balance(.darkMatter, value: store.game.station.darkMatter, singleLine: singleLine)
    }

    private func balance(_ currency: Currency, value: Int, singleLine: Bool) -> some View {
        HStack(spacing: 4) {
            CurrencyIcon(currency: currency, size: 22)
            Text(value.formatted())
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .fixedSize(horizontal: singleLine, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background { ShopSurface(radius: 15, tone: currency == .credits ? .gold : .violet) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(currency.name) \(value)")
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
            .background { ShopSurface(radius: 17, tone: section.tone) }

            content()
        }
        .padding(7)
        .background { ShopSurface(radius: 22, tone: .shelf) }
        .frame(minHeight: minHeight, alignment: .top)
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: ShopSectionOffsets.self,
                    value: [section: geometry.frame(in: .named(Self.scrollSpace)).minY])
            }
        }
        .id(section)
    }

    private func cosmetics(columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(CosmeticKind.allCases, id: \.self) { kind in
                ShopProductRows(columns: columns) {
                    ForEach(CosmeticCatalog.all.filter { $0.kind == kind }, id: \.id) { item in
                        CosmeticTile(item: item, store: store, preview: { preview = $0 }, buy: { buying = $0 },
                                     shopStyle: true)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(kind.title)
            }
        }
    }

    private func conveniences(columns: Int) -> some View {
        VStack(spacing: 8) {
            ShopProductRows(columns: columns) {
                ShopEnergyBoxCard(store: store)
                ShopStorageCard(store: store)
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
                .background(alignment: .bottom) { ShopArtShadow(width: 29) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(product.tileTitle).font(.jua(.subheadline))
                Text(summary).font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ShopInfoButton(label: "\(product.title) 정보") { cashDetail = product }
            cashButton(product)
                .frame(idealWidth: 98, maxWidth: textSize.isAccessibilitySize ? .infinity : 98)
        }
        .padding(8)
        .background { ShopSurface(radius: 16, tone: .cushion) }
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
        Button { cashDetail = product } label: { ShopCashLabel(amount: product.price) }
            .buttonStyle(ShopActionStyle(tone: .cashPrice))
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
            Button { notice = product.title } label: { ShopCashLabel(amount: product.price) }
                .buttonStyle(ShopActionStyle(tone: .cashPrice))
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
            HStack {
                Text(title).font(.jua(.title3)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                ShopCloseButton { dismiss() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content }
                    .shopCard()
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
        .background { ShopSurface(radius: 16, tone: .cushion) }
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
                    ShopArtShadow(width: 48).padding(.bottom, 3)
                }
                .accessibilityHidden(true)
                .overlay(alignment: .topTrailing) {
                    ShopInfoButton(label: informationLabel, action: info)
                }
            Text(title)
                .font(.jua(.subheadline))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ShopArtShadow: View {
    let width: CGFloat

    var body: some View {
        Ellipse().fill(ToyPlanetSurface.ink.opacity(0.17))
            .frame(width: width, height: 11)
            .blur(radius: 4)
            .accessibilityHidden(true)
    }
}

private struct ShopInfoButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(decorative: "clay-info").resizable().scaledToFit()
                .frame(width: 20, height: 20)
                .frame(width: 44, height: 44, alignment: .topTrailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(ShopPressStyle())
        .accessibilityLabel(label)
    }
}

private struct ShopSurface: View {
    enum Tone { case cream, cushion, selected, mint, gold, locked, violet, shelf }

    let radius: CGFloat
    var tone: Tone = .cream
    var awningStripe = false

    private var colors: [Color] {
        switch tone {
        case .cream: [ToyPlanetSurface.cream, Color(red: 1, green: 0.94, blue: 0.87)]
        case .cushion: [Color(red: 1, green: 0.99, blue: 0.96), Color(red: 0.97, green: 0.90, blue: 0.85)]
        case .selected: [Color(red: 1, green: 0.91, blue: 0.95), Color(red: 0.96, green: 0.71, blue: 0.84)]
        case .mint: [Color(red: 0.93, green: 0.99, blue: 0.89), Color(red: 0.75, green: 0.91, blue: 0.73)]
        case .gold: [Color(red: 1, green: 0.96, blue: 0.77), Color(red: 1, green: 0.79, blue: 0.39)]
        case .locked: [Color(red: 0.92, green: 0.87, blue: 0.95), Color(red: 0.85, green: 0.79, blue: 0.91)]
        case .violet: [Color(red: 0.98, green: 0.91, blue: 1), Color(red: 0.81, green: 0.70, blue: 0.96)]
        case .shelf: [Color(red: 1, green: 0.92, blue: 0.95), Color(red: 0.96, green: 0.83, blue: 0.93)]
        }
    }

    var body: some View {
        let top = awningStripe ? 0 : radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: radius,
                                           bottomTrailingRadius: radius, topTrailingRadius: top)
        shape
            .fill(.linearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.fill(.radialGradient(colors: [.white.opacity(0.65), .clear],
                                            center: .top, startRadius: 1, endRadius: 65))
            }
            .overlay {
                if !awningStripe {
                    shape.strokeBorder(.linearGradient(colors: [.white.opacity(0.82), .white.opacity(0.12)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .shadow(color: colors[1].opacity(awningStripe ? 0 : 0.86), radius: 1.5, y: 4)
            .shadow(color: ToyPlanetSurface.ink.opacity(awningStripe ? 0 : tone == .locked ? 0.06 : 0.18),
                    radius: 3, y: 4)
            .accessibilityHidden(true)
    }
}

private struct ShopPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.06 : 0)
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

private struct ShopCloseButton: View {
    var label = "닫기"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .black))
                .frame(width: 31, height: 31)
                .background { ShopSurface(radius: 16, tone: .selected) }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(ShopPressStyle())
        .accessibilityLabel(label)
    }
}

private extension View {
    func shopCard() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(ToyPlanetSurface.ink)
            .background { ShopSurface(radius: 22) }
    }
}

private struct ShopEnergyBoxCard: View {
    let store: GameStore
    @State private var pending: EnergyPurchaseQuote?
    @State private var confirmsPurchase = false
    @State private var showsInfo = false
    @State private var feedback: String?

    private static let description = "보드 빈칸에 상자 1개가 놓여요. 12번 탭해 꺼낸 +1 조각 8개와 +2 조각 4개를 끝까지 합치면 에너지 100!"

    var body: some View {
        let quote = store.energyBoxQuote
        ShopProductCard {
            ShopTileFace(title: "에너지 상자", informationLabel: "에너지 상자 정보",
                         info: { showsInfo = true }) {
                EnergyBoxArt().frame(width: 78, height: 78)
            }
            if let feedback {
                Text(feedback).font(.caption2.bold())
                    .onAppear { AccessibilityNotification.Announcement(feedback).post() }
            }
        } action: {
            priceButton(quote, action: {
                feedback = nil
                pending = quote
                confirmsPurchase = true
            })
        }
        .sheet(isPresented: $showsInfo) {
            ShopDetail(title: "에너지 상자") {
                EnergyBoxArt().frame(width: 110, height: 110).frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text(Self.description)
                Text("오늘 구매 \(quote.usedToday)회 · 매일 05:00 초기화")
                    .font(.footnote)
                if let block = quote.block { Text(message(for: block)).font(.footnote.bold()) }
                priceButton(quote) {
                    feedback = nil
                    pending = quote
                    confirmsPurchase = true
                }
                .alert("에너지 상자 구매", isPresented: $confirmsPurchase, presenting: pending,
                       actions: confirm, message: quoteMessage)
            }
        }
        .alert("에너지 상자 구매", isPresented: Binding(
            get: { confirmsPurchase && !showsInfo },
            set: { if !$0 { confirmsPurchase = false } }
        ), presenting: pending, actions: confirm, message: quoteMessage)
    }

    private func priceButton(_ quote: EnergyPurchaseQuote, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ShopCurrencyAmount(currency: .darkMatter, amount: quote.cost)
        }
        .buttonStyle(ShopActionStyle(tone: .currencyPrice))
        .disabled(!quote.isAvailable)
        .accessibilityLabel("에너지 상자 구매, 다이아 \(quote.cost)개")
        .accessibilityHint(quote.block.map(message(for:)) ?? "")
    }

    @ViewBuilder
    private func confirm(_ quote: EnergyPurchaseQuote) -> some View {
        Button("취소", role: .cancel) { pending = nil }
        Button("구매") {
            pending = nil
            switch store.buyEnergyBox(quote: quote) {
            case .success:
                feedback = "보드에 에너지 상자를 놓았어요."
                showsInfo = false
            case .failure(let block):
                feedback = message(for: block)
                showsInfo = false
            }
        }
    }

    private func quoteMessage(_ quote: EnergyPurchaseQuote) -> Text {
        Text("오늘 \(quote.usedToday + 1)번째 구매예요. 다이아 \(quote.cost)개를 사용해 상자를 받을까요? +1 조각 8개와 +2 조각 4개를 끝까지 합치면 에너지 100!")
    }

    private func message(for block: EnergyRefillBlock) -> String {
        switch block {
        case .boardFull: "보드에 빈칸이 필요해요."
        case .notEnoughDarkMatter: "다이아가 부족해요."
        case .costChanged: "구매 조건이 바뀌었어요. 가격과 횟수를 다시 확인해 주세요."
        default: "지금은 구매할 수 없어요."
        }
    }
}

private struct ShopActionStyle: ButtonStyle {
    enum Tone { case action, currencyPrice, cashPrice }
    let tone: Tone
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let surface: ShopSurface.Tone = !enabled ? .locked : (tone == .action ? .mint : .gold)
        configuration.label
            .font(tone == .action ? .jua(.subheadline) : .system(.subheadline, design: .rounded, weight: .heavy))
            .foregroundStyle(ToyPlanetSurface.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 5)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background { ShopSurface(radius: 14, tone: surface) }
            .brightness(configuration.isPressed ? -0.05 : 0)
            .offset(y: configuration.isPressed ? 2 : 0)
            .contentShape(Rectangle())
    }
}

private struct ShopPriceLabel: View {
    let price: StoragePrice

    var body: some View {
        ShopCurrencyAmount(currency: price.currencyKind, amount: price.amount)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(price.shopLabel)
    }
}

private struct ShopCurrencyAmount: View {
    let currency: Currency
    let amount: Int

    var body: some View {
        HStack(spacing: 4) {
            CurrencyIcon(currency: currency, size: 21)
            Text(amount.formatted())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

private struct ShopCashLabel: View {
    let amount: Int

    var body: some View {
        Text(won(amount))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }
}

private struct ShopStatusLabel: View {
    let title: String
    let symbol: ClayIcon.Kind?
    let fill: ShopSurface.Tone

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
        .background { ShopSurface(radius: 14, tone: fill) }
    }
}

private struct ShopStorageCard: View {
    private struct Quote {
        let capacity: Int
        let price: StoragePrice
    }

    let store: GameStore
    @State private var pending: Quote?
    @State private var confirmsExpansion = false
    @State private var showsInfo = false

    var body: some View {
        let capacity = store.game.storageCapacity
        ShopProductCard {
            ShopTileFace(title: "창고 칸 확장", informationLabel: "창고 칸 확장 정보",
                         info: { showsInfo = true }) {
                storageArt.frame(width: 78, height: 78)
            }
        } action: {
            priceButton(capacity: capacity)
        }
        .sheet(isPresented: $showsInfo) {
            ShopDetail(title: "창고 칸 확장") {
                storageArt.frame(width: 104, height: 104).frame(maxWidth: .infinity)
                if let price = store.game.storageExpansionPrice {
                    Text("창고를 한 칸 확장해요. \(capacity)칸 → \(capacity + 1)칸")
                    let balance = price.currency == .credits ? store.game.station.credits : store.game.station.darkMatter
                    Text("보유 \(price.currencyKind.name) \(balance.formatted())")
                    if !store.game.canExpandStorage { Text("잔액 부족").font(.footnote.bold()) }
                } else {
                    Text("최대 용량 \(capacity)칸")
                }
                priceButton(capacity: capacity)
                    .alert("창고 확장", isPresented: $confirmsExpansion, presenting: pending,
                           actions: confirm, message: quoteMessage)
            }
        }
        .alert("창고 확장", isPresented: Binding(
            get: { confirmsExpansion && !showsInfo },
            set: { if !$0 { confirmsExpansion = false } }
        ), presenting: pending, actions: confirm, message: quoteMessage)
    }

    private var storageArt: some View {
        Image(decorative: "toy-planet-storage").resizable().scaledToFit()
    }

    @ViewBuilder
    private func priceButton(capacity: Int) -> some View {
        if let price = store.game.storageExpansionPrice {
            let canExpand = store.game.canExpandStorage
            Button {
                pending = Quote(capacity: capacity, price: price)
                confirmsExpansion = true
            } label: {
                ShopPriceLabel(price: price)
            }
            .buttonStyle(ShopActionStyle(tone: .currencyPrice))
            .disabled(!canExpand)
            .accessibilityLabel("한 칸 확장, \(price.shopLabel)\(canExpand ? "" : ", 잔액 부족")")
        } else {
            ShopStatusLabel(title: "최대 용량", symbol: .check, fill: .mint)
        }
    }

    @ViewBuilder
    private func confirm(_ quote: Quote) -> some View {
        Button("취소", role: .cancel) { pending = nil }
        Button("확장") {
            pending = nil
            if store.expandStorage(quotedCapacity: quote.capacity) { showsInfo = false }
        }
    }

    private func quoteMessage(_ quote: Quote) -> Text {
        Text("\(quote.price.shopLabel)으로 창고를 \(quote.capacity + 1)칸으로 확장할까요?")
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
    var shopStyle = false

    var body: some View {
        if shopStyle {
            ShopProductCard {
                ShopTileFace(title: item.name, informationLabel: "\(item.name) 미리보기",
                             info: { preview?(item) }) {
                    item.icon.frame(width: 80, height: 80)
                }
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
        if owned && item.kind.isEquippable {
            if shopStyle && equipped {
                ShopStatusLabel(title: "착용 중", symbol: .check, fill: .mint)
                    .accessibilityLabel("\(item.name), 착용 중")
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
                    .accessibilityLabel(equipped ? "\(item.name), 착용 중" : "\(item.name) 착용")
            }
        } else if owned {
            if shopStyle {
                ShopStatusLabel(title: "보유 중", symbol: nil, fill: .locked)
                    .accessibilityLabel("\(item.name), 보유 중")
            } else {
                label("보유 중")
            }
        } else if let price = item.price {
            let affordable = store.game.station.canBuy(item)
            Button { buy?(item) } label: {
                if shopStyle {
                    ShopPriceLabel(price: price)
                } else {
                    HStack(spacing: 3) {
                        CurrencyIcon(currency: price.currencyKind, size: 16)
                        Text(price.amount.formatted())
                    }
                }
            }
            .cosmeticAction(shopStyle: shopStyle, tone: .currencyPrice, legacy: affordable ? .green : .grey)
            .disabled(!affordable)
            .accessibilityLabel("\(item.name) 사기, \(shopStyle ? price.shopLabel : price.label)\(affordable ? "" : ", 잔액 부족")")
        } else if shopStyle {
            ShopStatusLabel(title: item.note.isEmpty ? "잠김" : item.note, symbol: .lock,
                            fill: .locked)
                .accessibilityLabel("\(item.name), 잠김\(item.note.isEmpty ? "" : ", \(item.note)")")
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
    func cosmeticAction(shopStyle: Bool, tone: ShopActionStyle.Tone, legacy: ChunkyButtonStyle.Tone) -> some View {
        if shopStyle {
            buttonStyle(ShopActionStyle(tone: tone))
        } else {
            buttonStyle(ChunkyButtonStyle(tone: legacy, height: 26))
        }
    }
}

/** 게임 재화 구매 확인. 확인한 가격 그대로 산다 */
private struct CosmeticPurchase: ViewModifier {
    @Binding var item: CosmeticItem?
    let store: GameStore
    let usesShopTerms: Bool

    func body(content: Content) -> some View {
        content.alert("꾸미기 사기", isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }),
                      presenting: item) { item in
            Button("사기") {
                store.buyCosmetic(item)
                self.item = nil
            }
            Button("취소", role: .cancel) { self.item = nil }
        } message: { item in
            Text("\(item.kind.title) \(item.name)을(를) \(item.price.map { usesShopTerms ? $0.shopLabel : $0.label } ?? "")(으)로 살까요?")
        }
    }
}

extension View {
    func cosmeticPurchase(_ item: Binding<CosmeticItem?>, store: GameStore, usesShopTerms: Bool = false) -> some View {
        modifier(CosmeticPurchase(item: item, store: store, usesShopTerms: usesShopTerms))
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
    @State private var buying: CosmeticItem?
    @State private var detent: PresentationDetent = .large
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let wardrobe = store.game.station.wardrobe
        VStack(spacing: 8) {
            HStack {
                Text(item.name).font(.jua(.title3)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                ShopCloseButton { dismiss() }
            }
            HStack(spacing: 8) {
                CurrencyIcon(currency: .credits, size: 24)
                Text(store.game.station.credits.formatted())
                    .accessibilityLabel("금화 \(store.game.station.credits)")
                CurrencyIcon(currency: .darkMatter, size: 24)
                Text(store.game.station.darkMatter.formatted())
                    .accessibilityLabel("다이아 \(store.game.station.darkMatter)")
            }
            .font(.system(.footnote, design: .rounded, weight: .heavy))
            .monospacedDigit()
            ScrollView {
                VStack(spacing: 12) {
                    if let art = item.art {
                        Image(art).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 300)
                            .padding(8)
                            .background { ShopSurface(radius: 12, tone: .cushion) }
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
                                .buttonStyle(ShopActionStyle(tone: .action))
                        }
                    } else if let price = item.price {
                        let affordable = store.game.station.canBuy(item)
                        Button {
                            buying = item
                        } label: {
                            ShopPriceLabel(price: price)
                        }
                        .buttonStyle(ShopActionStyle(tone: .currencyPrice))
                        .disabled(!affordable)
                        .accessibilityLabel("사기, \(price.shopLabel)\(affordable ? "" : ", 잔액 부족")")
                    } else {
                        ShopStatusLabel(title: item.note.isEmpty ? "잠김" : item.note, symbol: .lock,
                                        fill: .locked)
                    }
                }
                .shopCard()
            }
        }
        .padding(16)
        .foregroundStyle(ToyPlanetSurface.ink)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationBackground { ClaySky().accessibilityHidden(true) }
        .cosmeticPurchase($buying, store: store, usesShopTerms: true)
    }
}

// MARK: - 시즌 패스

extension SeasonReward {
    var title: String {
        switch self {
        case .credits(let amount): "금화 \(amount.formatted())"
        case .energy(let amount): "에너지 \(amount)"
        case .capsule(let level): SpecialGenerator(kind: .capsule, level: level).name
        case .darkMatter(let amount): "다이아 \(amount)개"
        case .cosmetic(let id): CosmeticCatalog.item(id)?.name ?? "꾸미기"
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
    private enum Focus: Hashable {
        case receipt
        case claim(Int)
    }

    let store: GameStore
    @State private var receipt: String?
    @AccessibilityFocusState(for: .voiceOver) private var focus: Focus?

    /** 프리미엄 트랙 (표시만, 결제 연동 전). 기획: 유리 의상, 비보 페인트, 보드 테마, 마을 장식 3, 다이아 300, 큰 캡슐 3 */
    private static let premium: [Int: (String, String)] = [
        3: ("다이아 100", "toy-planet-hud-darkmatter"), 5: ("큰 캡슐", "bonus-capsule-l"), 8: ("마을 장식", "decor"),
        10: ("비보 페인트", "paint-picnic-thumb"), 13: ("다이아 100", "toy-planet-hud-darkmatter"), 15: ("큰 캡슐", "bonus-capsule-l"),
        18: ("마을 장식", "decor"), 20: ("보드 테마", "board"), 23: ("다이아 100", "toy-planet-hud-darkmatter"),
        25: ("큰 캡슐", "bonus-capsule-l"), 28: ("마을 장식", "decor"), 30: ("유리 의상", "outfit-picnic-thumb")
    ]

    var body: some View {
        let pass = store.game.seasonPass
        let claimable = pass.claimableTiers
        let claimed = (1...SeasonInfo.tiers).filter { pass.isClaimed($0) }
        let upcoming = (1...SeasonInfo.tiers).filter { $0 > pass.tier }
        let rewards = pass.info.freeTrack

        VStack(alignment: .leading, spacing: 16) {
            seasonTime(pass, now: store.now)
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
                    .accessibilityHidden(!claimable.isEmpty)
                }
                if claimable.isEmpty {
                    Text("지금 받을 수 있는 보상이 없어요.").font(.subheadline)
                }
                ForEach(claimable, id: \.self) { tier in
                    let reward = rewards[tier - 1]
                    rewardCard(tier, title: reward.title, state: "받기 가능", symbol: .gift) {
                        reward.icon
                    } action: {
                        Button {
                            guard let received = store.claimSeasonReward(tier: tier) else { return }
                            let result = "\(tier)단계 \(received.title) 받음"
                            receipt = result
                            if let next = store.game.seasonPass.claimableTiers.first {
                                focus = .claim(next)
                                let announcement = NSAttributedString(
                                    string: result, attributes: [.accessibilitySpeechQueueAnnouncement: true]
                                )
                                UIAccessibility.post(notification: .announcement, argument: announcement)
                            } else {
                                focus = .receipt
                            }
                        } label: {
                            Label {
                                Text("받기")
                            } icon: {
                                ClayIcon(kind: .check, size: 22)
                            }
                        }
                        .buttonStyle(ShopActionStyle(tone: .action))
                        .accessibilityLabel("\(tier)단계 \(reward.title) 받기")
                        .accessibilityFocused($focus, equals: .claim(tier))
                    }
                }
            }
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
                        rewardCard(tier, title: reward.title, state: "받음", symbol: .check) {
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
    }

    private func lockedReward(_ tier: Int, reward: SeasonReward, points: Int) -> some View {
        let needed = tier * SeasonInfo.pointsPerTier - points
        return rewardCard(tier, title: reward.title,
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
        .background { ShopSurface(radius: 12, tone: .cushion) }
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
            Text(pass.isActive(at: now) ? "주문을 납품하면 아이템 가치만큼 포인트가 쌓여요."
                 : "받지 않은 보상은 지금 받을 수 있어요.")
                .font(.footnote)
        }
        .shopCard()
    }

    private func rewardCard<Art: View, Action: View>(
        _ tier: Int, title: String, state: String, symbol: ClayIcon.Kind,
        @ViewBuilder art: () -> Art, @ViewBuilder action: () -> Action
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(tier)단계")
                .font(.subheadline.bold()).monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background { ShopSurface(radius: 12, tone: .cushion) }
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
                .accessibilityLabel("\(tier)단계 \(title), \(state)")
                action()
            }
        }
        .shopCard()
    }

    private func rewardArt<Art: View>(_ art: Art) -> some View {
        art.frame(width: 56, height: 56)
    }

    private func rewardDetails(_ title: String, state: String, symbol: ClayIcon.Kind) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.jua(.headline))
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
                .shopCard()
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
