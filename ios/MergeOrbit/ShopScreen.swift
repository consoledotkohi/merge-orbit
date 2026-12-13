import SwiftUI
import MergeOrbitCore

/** S3 상점: 꾸미기 / 시즌 패스 / 편의 / 다크 매터. 유저가 직접 열 때만 뜬다 */
struct ShopScreen: View {
    enum Tab: Hashable { case cosmetic, season, convenience, darkMatter }

    let store: GameStore
    @State var tab: Tab
    @State private var notice: String?
    @State private var preview: CosmeticItem?
    @State private var buying: CosmeticItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                CloseButton(label: "상점 닫기") { dismiss() }
                Text("상점").font(.system(size: 20, weight: .heavy, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                BalanceChip(currency: .credits, value: store.game.station.credits)
                BalanceChip(currency: .darkMatter, value: store.game.station.darkMatter)
            }
            TabPills(tabs: [(.cosmetic, "꾸미기"), (.season, "시즌 패스"), (.convenience, "편의"), (.darkMatter, "다크 매터")],
                     selection: $tab)
            ScrollView {
                Group {
                    switch tab {
                    case .cosmetic: cosmetics
                    case .season: SeasonPass(notice: $notice)
                    case .convenience: convenienceTab
                    case .darkMatter: darkMatter
                    }
                }
                .padding(.bottom, 20)
                .transition(reduced ? .opacity : .opacity.combined(with: .offset(y: 8)))
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .background(StarField().ignoresSafeArea())
        .preferredColorScheme(.dark)
        .purchaseNotice($notice)
        .sheet(item: $preview) { CosmeticPreview(item: $0, store: store) }
        .cosmeticPurchase($buying, store: store)
    }

    // MARK: 꾸미기

    private var cosmetics: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(CosmeticKind.allCases, id: \.self) { kind in
                Text(kind.title).font(.system(size: 15, weight: .heavy, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(CosmeticCatalog.all.filter { $0.kind == kind }) { item in
                        CosmeticTile(item: item, store: store, preview: { preview = $0 }, buy: { buying = $0 })
                    }
                }
            }
        }
    }

    // MARK: 편의

    private var convenienceTab: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image("btn-storage").resizable().scaledToFit().frame(width: 76, height: 76).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("창고 칸 확장").font(.system(size: 16, weight: .heavy, design: .rounded))
                    Text("\(store.game.storageCapacity)칸 → \(min(store.game.storageCapacity + 1, MergeGame.maximumStorageCapacity))칸")
                        .font(.subheadline.bold())
                    Text("5~8칸 스타 크레딧 · 9~10칸 다크 매터 100").font(.caption2).foregroundStyle(Palette.cardEdge)
                    StorageExpansion(store: store)
                }
                Spacer(minLength: 0)
            }
            .padding(12).lightCard()

            bundle(title: "광고 제거 + 서포터 팩", subtitle: "한 번 결제하면 계속 유지돼요", tag: "한 번만", price: 4_900,
                   perks: [("광고 없이 보상", "tv.slash"), ("서포터 배지", "star.fill"), ("비보 골드 스티커", "seal.fill")])
            bundle(title: "오빗 정기 보급", subtitle: "30일 동안 매일 받아요", tag: "30일", price: 5_900,
                   perks: [("즉시 다크 매터 300", "sparkles"), ("매일 다크 매터 20", "calendar"), ("매일 에너지 무료 충전", "bolt.fill")])
            if store.game.chapter > 1 {
                bundle(title: "신참 운송업자 팩", subtitle: "한 번만 살 수 있어요", tag: "1회", price: 2_900,
                       perks: [("다크 매터 200", "sparkles"), ("큰 캡슐 2", "capsule.fill"), ("비보 별 스티커", "star.circle.fill")])
            }
        }
    }

    private func bundle(title: String, subtitle: String, tag: String, price: Int, perks: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 16, weight: .heavy, design: .rounded))
            Text(subtitle).font(.caption).foregroundStyle(Palette.cardEdge)
            HStack(spacing: 6) {
                ForEach(perks, id: \.0) { perk, symbol in
                    VStack(spacing: 6) {
                        Image(systemName: symbol).font(.title2).foregroundStyle(Theme.darkMatter)
                        Text(perk).font(.system(size: 10, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(Color(red: 1.0, green: 0.96, blue: 0.86), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .combine)
                }
                Button(won(price)) { notice = title }
                    .buttonStyle(ChunkyButtonStyle(tone: .gold))
                    .frame(width: 96)
                    .accessibilityLabel("\(title) \(price)원")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lightCard()
        .overlay(alignment: .topTrailing) {
            Text(tag).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Palette.gold, in: UnevenRoundedRectangle(bottomLeadingRadius: 10, topTrailingRadius: 14))
        }
    }

    // MARK: 다크 매터

    private static let packs: [(amount: Int, price: Int)] = [(60, 1_200), (320, 5_900), (680, 12_000), (2_000, 33_000), (4_200, 65_000)]

    private var darkMatter: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(Self.packs.enumerated()), id: \.offset) { index, pack in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.20, green: 0.16, blue: 0.45))
                        .frame(height: 96)
                        .overlay { MatterCluster(count: index + 2) }
                        .overlay(alignment: .topTrailing) {
                            Text("첫 구매 2배").font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Color(red: 0.95, green: 0.35, blue: 0.55), in: Capsule())
                                .padding(5)
                        }
                    Text(pack.amount.formatted()).font(.system(size: 22, weight: .heavy, design: .rounded))
                    Button(won(pack.price)) { notice = "다크 매터 \(pack.amount)개" }
                        .buttonStyle(ChunkyButtonStyle(tone: .gold, height: 36))
                }
                .padding(8)
                .lightCard()
                .gridCellColumns(index == Self.packs.count - 1 ? 2 : 1)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("다크 매터 \(pack.amount)개, \(pack.price)원, 첫 구매 2배")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { notice = "다크 매터 \(pack.amount)개" }
            }
        }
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
                Image("topbar-darkmatter").resizable().frame(width: 30, height: 30).clipShape(Circle())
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
    /** 상점 칸 그림: 의상, 페인트는 그림, 보드는 칸 견본, 장식은 기호 */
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
        } else if let symbol {
            Image(systemName: symbol).resizable().scaledToFit().padding(14)
                .foregroundStyle(Theme.credit)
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

    var body: some View {
        let wardrobe = store.game.station.wardrobe
        let owned = wardrobe.owns(item.id)
        VStack(spacing: 4) {
            Button { if item.art != nil { preview?(item) } } label: {
                RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.16, green: 0.19, blue: 0.40))
                    .aspectRatio(1.15, contentMode: .fit)
                    .overlay { item.icon.padding(6) }
                    .overlay(alignment: .topTrailing) {
                        if wardrobe.isEquipped(item.id) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 18))
                                .foregroundStyle(.white, Palette.green).padding(4)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            Text(item.name).font(.system(size: 12, weight: .bold, design: .rounded)).lineLimit(1)
                .minimumScaleFactor(0.7)
            action(owned: owned, equipped: wardrobe.isEquipped(item.id))
        }
        .padding(6)
        .lightCard(radius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.kind.title) \(item.name)")
    }

    @ViewBuilder
    private func action(owned: Bool, equipped: Bool) -> some View {
        if owned && item.kind.isEquippable {
            Button(equipped ? "착용 중" : "착용") { store.equipCosmetic(item.id) }
                .buttonStyle(ChunkyButtonStyle(tone: equipped ? .grey : .sky, height: 26))
                .disabled(equipped)
                .accessibilityLabel(equipped ? "\(item.name), 착용 중" : "\(item.name) 착용")
        } else if owned {
            label("보유 중")
        } else if let price = item.price {
            let affordable = store.game.station.canBuy(item)
            Button { buy?(item) } label: {
                HStack(spacing: 3) {
                    CurrencyIcon(currency: price.currencyKind, size: 16)
                    Text(price.amount.formatted())
                }
            }
            .buttonStyle(ChunkyButtonStyle(tone: affordable ? .green : .grey, height: 26))
            .disabled(!affordable)
            .accessibilityLabel("\(item.name) 사기, \(price.label)\(affordable ? "" : ", 잔액 부족")")
        } else {
            label(item.note)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.cardEdge)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(Color(red: 0.86, green: 0.89, blue: 0.98), in: Capsule())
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
        VStack(spacing: 12) {
            Text(item.name).font(.title3.bold())
            if let art = item.art {
                Image(art).resizable().scaledToFit().frame(maxHeight: 300)
                    .accessibilityLabel("\(item.kind.title) \(item.name) 미리보기")
            }
            if wardrobe.owns(item.id) {
                Button(wardrobe.isEquipped(item.id) ? "착용 중" : "착용") { store.equipCosmetic(item.id) }
                    .buttonStyle(ChunkyButtonStyle(tone: wardrobe.isEquipped(item.id) ? .grey : .sky))
                    .disabled(wardrobe.isEquipped(item.id))
                    .frame(width: 200)
            } else if let price = item.price {
                let affordable = store.game.station.canBuy(item)
                Button { buying = item } label: {
                    HStack(spacing: 4) {
                        CurrencyIcon(currency: price.currencyKind, size: 20)
                        Text(price.amount.formatted())
                    }
                }
                .buttonStyle(ChunkyButtonStyle(tone: affordable ? .green : .grey))
                .disabled(!affordable)
                .frame(width: 200)
                .accessibilityLabel("사기, \(price.label)\(affordable ? "" : ", 잔액 부족")")
            } else {
                Text(item.note).font(.footnote).foregroundStyle(.secondary)
            }
            Button("닫기") { dismiss() }.font(.subheadline.bold()).foregroundStyle(.secondary)
        }
        .padding()
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.panel)
        .cosmeticPurchase($buying, store: store)
    }
}

// MARK: - 시즌 패스

private struct SeasonPass: View {
    @Binding var notice: String?
    private let current = 0
    private let free: [(String, String)] = [("스타 크레딧 200", "topbar-credit"), ("에너지 30", "topbar-energy"),
                                            ("작은 캡슐", "bonus-capsule-s"), ("스타 크레딧 300", "topbar-credit"),
                                            ("에너지 50", "topbar-energy")]
    private let premium: [(String, String)] = [("유리 의상", "outfit-picnic-thumb"), ("다크 매터 10", "topbar-darkmatter"),
                                               ("비보 페인트", "paint-picnic-thumb"), ("스타 크레딧 800", "topbar-credit"),
                                               ("큰 캡슐", "bonus-capsule-l")]

    var body: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("시즌 1 별빛 소풍").font(.system(size: 17, weight: .heavy, design: .rounded))
                    Spacer()
                    Text("\(current) / 30단계").font(.caption.bold())
                }
                ProgressView(value: Double(current), total: 30).tint(Theme.credit)
                Text("주문을 납품하면 패스 포인트가 쌓여요 · 4주").font(.caption).foregroundStyle(.white.opacity(0.8))
            }
            .padding(14)
            .background(LinearGradient(colors: [Color(red: 0.62, green: 0.45, blue: 0.95), Color(red: 0.40, green: 0.28, blue: 0.80)],
                                       startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 8) {
                track("무료", free, locked: false)
                track("프리미엄", premium, locked: true)
            }
            .padding(10)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.panelEdge))

            Button("프리미엄 열기 · \(won(9_900))") { notice = "시즌 패스 프리미엄" }
                .buttonStyle(ChunkyButtonStyle(tone: .gold, height: 50))
            Text("프리미엄 보상은 꾸미기 위주예요. 모든 콘텐츠는 무료로 끝까지 할 수 있어요.")
                .font(.caption).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
        }
    }

    private func track(_ title: String, _ rewards: [(String, String)], locked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.bold())
            HStack(spacing: 6) {
                ForEach(Array(rewards.enumerated()), id: \.offset) { index, reward in
                    VStack(spacing: 2) {
                        Image(reward.1).resizable().scaledToFit().frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text(reward.0).font(.system(size: 9, weight: .bold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text("\(index + 1)단계").font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(Palette.cardEdge)
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                    .lightCard(radius: 10, edge: locked ? Color(red: 0.75, green: 0.62, blue: 0.40) : Palette.cardEdge)
                    .overlay(alignment: .topTrailing) {
                        if locked {
                            Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.credit).padding(4)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(title) \(index + 1)단계 \(reward.0)\(locked ? ", 잠김" : "")")
                }
            }
        }
    }
}
