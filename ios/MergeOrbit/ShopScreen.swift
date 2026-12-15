import SwiftUI
import UIKit
import MergeOrbitCore

/** S3 상점: 꾸미기 / 시즌 패스 / 편의 / 다크 매터. 유저가 직접 열 때만 뜬다 */
struct ShopScreen: View {
    enum Tab: Hashable { case cosmetic, season, convenience, darkMatter }

    private static let tabs: [(Tab, String)] = [
        (.cosmetic, "꾸미기"), (.season, "시즌 패스"), (.convenience, "편의"), (.darkMatter, "다크 매터")
    ]

    let store: GameStore
    @State var tab: Tab
    @State private var notice: String?
    @State private var preview: CosmeticItem?
    @State private var buying: CosmeticItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        GeometryReader { viewport in
            let columns = !textSize.isAccessibilitySize && viewport.size.width >= ShopProductRows.minimumTwoColumnWidth ? 2 : 1
            VStack(spacing: 12) {
                shopHeader
                shopTabs
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if textSize.isAccessibilitySize {
                            wallet
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        switch tab {
                        case .cosmetic: cosmetics(columns: columns)
                        case .season: SeasonPassTab(store: store)
                        case .convenience: convenienceTab
                        case .darkMatter: darkMatter(columns: columns)
                        }
                    }
                    .padding(.bottom, 20)
                }
                // A tab change gets a new viewport; updates to its contents keep the current one.
                .id(tab)
                .transition(.identity)
                .scrollIndicators(textSize.isAccessibilitySize ? .automatic : .hidden)
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .padding(.horizontal, 16)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .background { ClaySky() }
        .preferredColorScheme(.light)
        .purchaseNotice($notice)
        .sheet(item: $preview) {
            CosmeticPreview(item: $0, store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .cosmeticPurchase($buying, store: store)
    }

    private var shopHeader: some View {
        VStack(spacing: 6) {
            heading
            if !textSize.isAccessibilitySize {
                wallet.frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private var shopTabs: some View {
        if textSize >= .accessibility4 {
            let selectedTitle = Self.tabs.first { $0.0 == tab }?.1 ?? ""
            Menu {
                Picker("상점 탭", selection: $tab) {
                    ForEach(Self.tabs, id: \.0) { destination, title in
                        Text(title).tag(destination)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(selectedTitle)
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(ToyPlanetSurface.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(ToyPlanetSurface.edge))
                .contentShape(Rectangle())
            }
            .accessibilityLabel("상점 탭")
            .accessibilityValue(selectedTitle)
        } else {
            TabPills(tabs: Self.tabs, selection: $tab)
        }
    }

    private var heading: some View {
        ZStack(alignment: .leading) {
            Text("상점")
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 52)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityAddTraits(.isHeader)
            CloseButton(label: "상점 닫기") { dismiss() }
        }
        .padding(4)
        .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(ToyPlanetSurface.edge.opacity(0.65)))
    }

    private var wallet: some View {
        ViewThatFits(in: .horizontal) {
            balances(horizontal: true)
            balances(horizontal: false)
        }
    }

    private func balances(horizontal: Bool) -> some View {
        let layout = horizontal
            ? AnyLayout(HStackLayout(spacing: 8))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        return layout {
            balance(.credits, value: store.game.station.credits, singleLine: horizontal)
            balance(.darkMatter, value: store.game.station.darkMatter, singleLine: horizontal)
        }
    }

    private func balance(_ currency: Currency, value: Int, singleLine: Bool) -> some View {
        HStack(spacing: 4) {
            CurrencyIcon(currency: currency, size: 28)
            Text(value.formatted())
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .fixedSize(horizontal: singleLine, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(currency == .credits ? ToyPlanetPanels.yellow : ToyPlanetPanels.lavender, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.7)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(currency.name) \(value)")
    }

    private func productGrid<Product, Card: View>(
        _ products: [Product], columns: Int, @ViewBuilder card: @escaping (Product, Product?) -> Card
    ) -> some View {
        ShopProductRows(columns: columns) {
            ForEach(products.indices, id: \.self) { index in
                let neighbor = index.isMultiple(of: 2) ? index + 1 : index - 1
                card(products[index], columns == 2 && products.indices.contains(neighbor) ? products[neighbor] : nil)
            }
        }
    }

    // MARK: 꾸미기

    private func cosmetics(columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(CosmeticKind.allCases, id: \.self) { kind in
                Text(kind.title)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                productGrid(CosmeticCatalog.all.filter { $0.kind == kind }, columns: columns) { item, neighbor in
                    CosmeticTile(item: item, store: store, preview: { preview = $0 }, buy: { buying = $0 },
                                 shopStyle: true, shopRowNeighbor: neighbor)
                }
            }
        }
    }

    // MARK: 편의

    private var convenienceTab: some View {
        VStack(spacing: 12) {
            ShopStorageCard(store: store)
            bundle(title: "광고 제거 + 서포터 팩", subtitle: "한 번 결제하면 계속 유지돼요", tag: "한 번만", price: 4_900,
                   perks: [("광고 없이 보상", "clay-gift"), ("서포터 배지", "toy-planet-hud-star"),
                           ("비보 골드 스티커", "clay-vivo-default")])
            bundle(title: "오빗 정기 보급", subtitle: "30일 동안 매일 받아요", tag: "30일", price: 5_900,
                   perks: [("즉시 다크 매터 300", "toy-planet-hud-darkmatter"), ("매일 다크 매터 20", "clay-timer"),
                           ("매일 에너지 무료 충전", "toy-planet-hud-bolt")])
            if store.game.chapter > 1 {
                bundle(title: "신참 운송업자 팩", subtitle: "한 번만 살 수 있어요", tag: "1회", price: 2_900,
                       perks: [("다크 매터 200", "toy-planet-hud-darkmatter"), ("큰 캡슐 2", "bonus-capsule-l"),
                               ("비보 별 스티커", "clay-vivo-default")])
            }
        }
    }

    private func bundle(title: String, subtitle: String, tag: String, price: Int, perks: [(String, String)]) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(.headline, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            Text("\(subtitle) · \(tag)").font(.subheadline)
            layout {
                ForEach(perks, id: \.0) { perk, asset in
                    VStack(spacing: 6) {
                        Image(asset).resizable().scaledToFit().frame(width: 28, height: 28)
                            .accessibilityHidden(true)
                        Text(perk).font(.footnote.bold())
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            Button("가격 \(won(price))") { notice = title }
                .buttonStyle(ShopActionStyle(tone: .cashPrice))
                .accessibilityLabel("\(title) \(price)원")
        }
        .shopCard()
    }

    // MARK: 다크 매터

    private static let packs: [(amount: Int, price: Int)] = [(60, 1_200), (320, 5_900), (680, 12_000), (2_000, 33_000), (4_200, 65_000)]

    private func darkMatter(columns: Int) -> some View {
        productGrid(Array(Self.packs.enumerated()), columns: columns) { product, neighbor in
            let pack = product.element
            ShopProductCard {
                VStack(spacing: 8) {
                    VStack(spacing: 4) {
                        MatterCluster(count: product.offset + 2).frame(height: 72)
                        Text("첫 구매 2배")
                            .font(.footnote.bold())
                            .multilineTextAlignment(.center)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
                    Text("받는 양")
                        .font(.footnote.bold())
                    Text("\(unbrokenDarkMatter) \(pack.amount.formatted())개")
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } action: {
                matterPrice(pack)
            } neighborAction: {
                if let neighbor {
                    matterPrice(neighbor.element)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("받는 양 다크 매터 \(pack.amount.formatted())개, 가격 \(pack.price.formatted())원, 첫 구매 2배")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { notice = "다크 매터 \(pack.amount)개" }
        }
    }

    private func matterPrice(_ pack: (amount: Int, price: Int)) -> some View {
        Button("가격 \(won(pack.price))") { notice = "다크 매터 \(pack.amount)개" }
            .buttonStyle(ShopActionStyle(tone: .cashPrice, fillsRow: true))
    }
}

private let unbrokenDarkMatter = "다크\u{00A0}매터"

private struct ShopProductRows: Layout {
    let columns: Int
    private static let spacing: CGFloat = 12
    private static let minimumColumnWidth: CGFloat = 148
    static var minimumTwoColumnWidth: CGFloat { 2 * minimumColumnWidth + spacing }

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

private struct ShopProductCard<Details: View, Action: View, NeighborAction: View>: View {
    @ViewBuilder let details: Details
    @ViewBuilder let action: Action
    @ViewBuilder let neighborAction: NeighborAction

    var body: some View {
        VStack(spacing: 0) {
            details.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            ShopProductActionRow {
                action
                // The other card contributes to sizing only and exposes no control.
                neighborAction.hidden().accessibilityHidden(true).allowsHitTesting(false)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .shopCard()
    }
}

private struct ShopProductActionRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.init(width: proposal.width, height: nil)) }
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0,
                      height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .init(bounds.size))
    }
}

private extension View {
    func shopCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(ToyPlanetSurface.ink)
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(.linearGradient(colors: [ToyPlanetSurface.cream, ToyPlanetSurface.rose], startPoint: .top, endPoint: .bottom))
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.15), radius: 3, y: 2)
            }
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.75)))
    }
}

private struct ShopActionStyle: ButtonStyle {
    enum Tone { case action, currencyPrice, cashPrice }
    let tone: Tone
    var fillsRow = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color = if !enabled { ToyPlanetPanels.lavender } else {
            switch tone {
            case .action: ToyPlanetPanels.mint
            case .currencyPrice: ToyPlanetPanels.pink
            case .cashPrice: ToyPlanetPanels.yellow
            }
        }
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .heavy))
            .foregroundStyle(ToyPlanetSurface.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: fillsRow ? .infinity : nil)
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(fill)
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.16), radius: 2, y: 2)
            }
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.7)))
            .brightness(configuration.isPressed ? -0.05 : 0)
            .contentShape(Rectangle())
    }
}

private struct ShopPriceLabel: View {
    let price: StoragePrice
    var title = "가격"
    var prefersInline = false

    var body: some View {
        Group {
            if prefersInline {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        icon
                        priceText.fixedSize(horizontal: true, vertical: true)
                    }
                    stacked
                }
            } else {
                stacked
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(price.label)")
    }

    private var stacked: some View {
        VStack(spacing: 4) {
            icon
            priceText
        }
    }

    private var icon: some View { CurrencyIcon(currency: price.currencyKind, size: 24) }

    private var priceText: some View {
        let value = price.label.replacingOccurrences(of: "다크 매터", with: unbrokenDarkMatter)
        return Text("\(title) ·\u{00A0}\(value)")
    }
}

private struct ShopStatusLabel: View {
    let title: String
    let symbol: ClayIcon.Kind?
    let fill: Color
    var fillsRow = false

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
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: fillsRow ? .infinity : nil)
        .background(fill, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ShopStorageCard: View {
    let store: GameStore
    @State private var pendingCapacity: Int?
    @State private var confirmsDarkMatterExpansion = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let capacity = store.game.storageCapacity
        let price = store.game.storageExpansionPrice
        let canExpand = store.game.canExpandStorage
        VStack(alignment: .leading, spacing: 8) {
            let headerLayout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            headerLayout {
                Image("toy-planet-storage")
                    .resizable().scaledToFit()
                    .frame(width: 56, height: 56)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("창고 칸 확장").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(price == nil ? "\(capacity)칸" : "\(capacity)칸 → \(capacity + 1)칸")
                        .font(.subheadline.bold())
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let price {
                let currencyName = price.currencyKind == .darkMatter ? unbrokenDarkMatter : price.currencyKind.name
                Text("보유 \(balance(price).formatted()) \(currencyName)")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("보유 \(balance(price).formatted()) \(price.currencyKind.name)")
                Button {
                    if price.currency == .credits {
                        store.expandStorage(quotedCapacity: capacity)
                    } else if !confirmsDarkMatterExpansion {
                        pendingCapacity = capacity
                        confirmsDarkMatterExpansion = true
                    }
                } label: {
                    ShopPriceLabel(price: price, title: "한 칸 확장", prefersInline: true)
                }
                .buttonStyle(ShopActionStyle(tone: .currencyPrice))
                .disabled(!canExpand)
                .accessibilityLabel("한 칸 확장, \(price.label)\(canExpand ? "" : ", 잔액 부족")")
                .alert("창고 확장", isPresented: $confirmsDarkMatterExpansion, presenting: pendingCapacity) { quotedCapacity in
                    Button("확장") { store.expandStorage(quotedCapacity: quotedCapacity) }
                    Button("취소", role: .cancel) {}
                } message: { quotedCapacity in
                    Text("다크 매터 \(price.amount)으로 창고를 \(quotedCapacity + 1)칸으로 확장할까요?")
                }
                if !canExpand {
                    Label {
                        Text("잔액 부족")
                    } icon: {
                        ClayIcon(kind: .lock, size: 18)
                    }
                    .font(.footnote.bold())
                }
            } else {
                Text("최대 용량").font(.subheadline.bold())
            }
        }
        .shopCard()
    }

    private func balance(_ price: StoragePrice) -> Int {
        price.currency == .credits ? store.game.station.credits : store.game.station.darkMatter
    }
}

/** 다크 매터 묶음 그림: 묶음이 클수록 구슬이 많다 */
private struct MatterCluster: View {
    let count: Int

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let angle = Double(index) / Double(count) * 2 * .pi
                let radius: CGFloat = count > 2 ? 14 + CGFloat(count) * 2 : 10
                CurrencyIcon(currency: .darkMatter, size: 30)
                    .offset(x: cos(angle) * radius, y: sin(angle) * radius * 0.8)
            }
        }
        .accessibilityHidden(true)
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
    var shopRowNeighbor: CosmeticItem?

    var body: some View {
        if shopStyle {
            ShopProductCard {
                details
            } action: {
                action(for: item)
            } neighborAction: {
                if let shopRowNeighbor {
                    action(for: shopRowNeighbor)
                }
            }
        } else {
            VStack(spacing: 4) {
                details
                action(for: item)
            }
            .padding(6).lightCard(radius: 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(item.kind.title) \(item.name)")
        }
    }

    private var details: some View {
        VStack(spacing: shopStyle ? 8 : 4) {
            Button { if item.art != nil { preview?(item) } } label: {
                RoundedRectangle(cornerRadius: shopStyle ? 12 : 10)
                    .fill(shopStyle ? ToyPlanetPanels.lavender : Color(red: 0.16, green: 0.19, blue: 0.40))
                    .aspectRatio(shopStyle ? 1.4 : 1.15, contentMode: .fit)
                    .frame(minHeight: shopStyle ? 44 : nil, maxHeight: shopStyle ? 112 : nil)
                    .overlay { thumbnail.padding(6) }
                    .overlay(alignment: .topTrailing) {
                        if store.game.station.wardrobe.isEquipped(item.id) {
                            ClayIcon(kind: .check, size: 18).padding(4)
                        }
                    }
            }
            .buttonStyle(.plain)
            .disabled(shopStyle && (item.art == nil || preview == nil))
            .accessibilityLabel("\(item.name) 미리보기")
            .accessibilityHidden(!shopStyle || item.art == nil || preview == nil)
            Text(item.name)
                .font(shopStyle ? .system(.subheadline, design: .rounded, weight: .bold)
                      : .system(size: 12, weight: .bold, design: .rounded))
                .lineLimit(shopStyle ? nil : 1)
                .fixedSize(horizontal: false, vertical: shopStyle)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(shopStyle ? 1 : 0.7)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if shopStyle {
            item.icon.clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            item.icon
        }
    }

    @ViewBuilder
    private func action(for item: CosmeticItem) -> some View {
        let wardrobe = store.game.station.wardrobe
        let owned = wardrobe.owns(item.id)
        let equipped = wardrobe.isEquipped(item.id)
        if owned && item.kind.isEquippable {
            if shopStyle && equipped {
                ShopStatusLabel(title: "착용 중", symbol: .check, fill: ToyPlanetPanels.mint, fillsRow: true)
                    .accessibilityLabel("\(item.name), 착용 중")
            } else {
                Button(equipped ? "착용 중" : "착용") { store.equipCosmetic(item.id) }
                    .cosmeticAction(shopStyle: shopStyle, tone: .action, legacy: equipped ? .grey : .sky)
                    .disabled(equipped)
                    .accessibilityLabel(equipped ? "\(item.name), 착용 중" : "\(item.name) 착용")
            }
        } else if owned {
            if shopStyle {
                ShopStatusLabel(title: "보유 중", symbol: nil, fill: ToyPlanetPanels.lavender, fillsRow: true)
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
            .accessibilityLabel("\(item.name) 사기, \(price.label)\(affordable ? "" : ", 잔액 부족")")
        } else if shopStyle {
            ShopStatusLabel(title: item.note.isEmpty ? "잠김" : item.note, symbol: .lock,
                            fill: ToyPlanetPanels.lavender, fillsRow: true)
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
            buttonStyle(ShopActionStyle(tone: tone, fillsRow: true))
        } else {
            buttonStyle(ChunkyButtonStyle(tone: legacy, height: 26))
        }
    }
}

/** 게임 재화 구매 확인. 확인한 가격 그대로 산다 */
private struct CosmeticPurchase: ViewModifier {
    @Binding var item: CosmeticItem?
    let store: GameStore

    func body(content: Content) -> some View {
        content.alert("꾸미기 사기", isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }),
                      presenting: item) { item in
            Button("사기") {
                store.buyCosmetic(item)
                self.item = nil
            }
            Button("취소", role: .cancel) { self.item = nil }
        } message: { item in
            Text("\(item.kind.title) \(item.name)을(를) \(item.price?.label ?? "")(으)로 살까요?")
        }
    }
}

extension View {
    func cosmeticPurchase(_ item: Binding<CosmeticItem?>, store: GameStore) -> some View {
        modifier(CosmeticPurchase(item: item, store: store))
    }
}

/** 꾸미기 미리보기: 전신 그림, 사기 또는 착용 */
private struct CosmeticPreview: View {
    let item: CosmeticItem
    let store: GameStore
    @State private var buying: CosmeticItem?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let wardrobe = store.game.station.wardrobe
        VStack(spacing: 8) {
            HStack {
                CloseButton { dismiss() }
                Text(item.name).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            ScrollView {
                VStack(spacing: 12) {
                    if let art = item.art {
                        Image(art).resizable().scaledToFit().frame(maxHeight: 300)
                            .accessibilityLabel("\(item.kind.title) \(item.name) 미리보기")
                    }
                    if wardrobe.owns(item.id) {
                        if wardrobe.isEquipped(item.id) {
                            ShopStatusLabel(title: "착용 중", symbol: .check, fill: ToyPlanetPanels.mint)
                        } else {
                            Button("착용") { store.equipCosmetic(item.id) }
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
                        .accessibilityLabel("사기, \(price.label)\(affordable ? "" : ", 잔액 부족")")
                    } else {
                        ShopStatusLabel(title: item.note.isEmpty ? "잠김" : item.note, symbol: .lock,
                                        fill: ToyPlanetPanels.lavender)
                    }
                }
                .shopCard()
            }
        }
        .padding(16)
        .foregroundStyle(ToyPlanetSurface.ink)
        .presentationDetents([.medium, .large])
        .presentationBackground(ToyPlanetPanels.sky)
        .cosmeticPurchase($buying, store: store)
    }
}

// MARK: - 시즌 패스

extension SeasonReward {
    var title: String {
        switch self {
        case .credits(let amount): "금화 \(amount.formatted())"
        case .energy(let amount): "에너지 \(amount)"
        case .capsule(let level): SpecialGenerator(kind: .capsule, level: level).name
        case .darkMatter(let amount): "다크 매터 \(amount)개"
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

    /** 프리미엄 트랙 (표시만, 결제 연동 전). 기획: 유리 의상, 비보 페인트, 보드 테마, 마을 장식 3, 다크 매터 300, 큰 캡슐 3 */
    private static let premium: [Int: (String, String)] = [
        3: ("다크 매터 100", "toy-planet-hud-darkmatter"), 5: ("큰 캡슐", "bonus-capsule-l"), 8: ("마을 장식", "decor"),
        10: ("비보 페인트", "paint-picnic-thumb"), 13: ("다크 매터 100", "toy-planet-hud-darkmatter"), 15: ("큰 캡슐", "bonus-capsule-l"),
        18: ("마을 장식", "decor"), 20: ("보드 테마", "board"), 23: ("다크 매터 100", "toy-planet-hud-darkmatter"),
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
                    .font(.headline).accessibilityAddTraits(.isHeader)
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
                                ClayIcon(kind: .plus, size: 22)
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
                Text("무료 보상 기록과 다음 단계").font(.headline)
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
                    Text("프리미엄 보상 미리보기").font(.headline)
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
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
    }

    private func progressCard(_ pass: SeasonPass, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pass.info.title)
                .font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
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
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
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
            Text(title).font(.headline)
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
