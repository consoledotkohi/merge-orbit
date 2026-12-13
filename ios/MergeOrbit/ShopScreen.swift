import SwiftUI
import MergeOrbitCore

/** S3 상점: 꾸미기 / 시즌 패스 / 편의 / 다크 매터. 유저가 직접 열 때만 뜬다 */
struct ShopScreen: View {
    enum Tab: Hashable { case cosmetic, season, convenience, darkMatter }

    let store: GameStore
    @State var tab: Tab
    @State private var notice: String?
    @State private var preview: Cosmetic?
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
        .sheet(item: $preview) { CosmeticPreview(item: $0) }
    }

    // MARK: 꾸미기

    private var cosmetics: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Cosmetic.Kind.allCases, id: \.self) { kind in
                Text(kind.title).font(.system(size: 15, weight: .heavy, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(Cosmetic.catalog.filter { $0.kind == kind }) { item in
                        cosmeticTile(item)
                    }
                }
            }
        }
    }

    private func cosmeticTile(_ item: Cosmetic) -> some View {
        Button {
            if item.price != nil, item.art != nil { preview = item }
            else if let price = item.price { notice = "\(item.name) (\(price.label))" }
        } label: {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.16, green: 0.19, blue: 0.40))
                    .aspectRatio(1.15, contentMode: .fit)
                    .overlay { item.icon.padding(6) }
                Text(item.name).font(.system(size: 12, weight: .bold, design: .rounded)).lineLimit(1)
                    .minimumScaleFactor(0.8)
                Group {
                    if let price = item.price {
                        HStack(spacing: 3) {
                            CurrencyIcon(currency: price.currency, size: 16)
                            Text(price.amount.formatted())
                        }
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(Palette.green, in: Capsule())
                    } else {
                        Text(item.owned ? "보유 중" : item.note)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cardEdge)
                            .frame(maxWidth: .infinity, minHeight: 26)
                            .background(Color(red: 0.86, green: 0.89, blue: 0.98), in: Capsule())
                    }
                }
            }
            .padding(6)
            .lightCard(radius: 12)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([item.kind.title, item.name, item.price?.label ?? (item.owned ? "보유 중" : item.note)].joined(separator: ", "))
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

struct Cosmetic: Identifiable, Hashable {
    enum Kind: CaseIterable { case outfit, paint, board, decor
        var title: String {
            switch self {
            case .outfit: "유리 의상"
            case .paint: "비보 페인트"
            case .board: "보드 테마"
            case .decor: "마을 장식"
            }
        }
    }
    struct Price: Hashable {
        let currency: Currency
        let amount: Int
        var label: String { "\(currency.name) \(amount.formatted())" }
    }

    let id: String
    let kind: Kind
    let name: String
    var art: String?
    var symbol: String?
    var colors: [Color] = []
    var price: Price?
    var owned = false
    var note = ""

    @ViewBuilder var icon: some View {
        if let art {
            Image("\(art)-thumb").resizable().scaledToFit()
        } else if !colors.isEmpty {
            // 보드 테마: 3×3 칸 견본
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                ForEach(0..<3, id: \.self) { row in
                    GridRow {
                        ForEach(0..<3, id: \.self) { column in
                            RoundedRectangle(cornerRadius: 4).fill(colors[(row + column) % colors.count])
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

    static let catalog: [Cosmetic] = [
        Cosmetic(id: "outfit-basic", kind: .outfit, name: "기본 정비복", symbol: "tshirt.fill", owned: true),
        Cosmetic(id: "outfit-picnic", kind: .outfit, name: "별빛 소풍", art: "outfit-picnic",
                 price: Price(currency: .darkMatter, amount: 300)),
        Cosmetic(id: "outfit-winter", kind: .outfit, name: "겨울 축제", art: "outfit-winter", note: "시즌 2"),
        Cosmetic(id: "outfit-blossom", kind: .outfit, name: "꽃포자 축제", art: "outfit-blossom", note: "시즌 3"),
        Cosmetic(id: "paint-basic", kind: .paint, name: "기본 민트", symbol: "paintbrush.fill", owned: true),
        Cosmetic(id: "paint-picnic", kind: .paint, name: "별빛 소풍", art: "paint-picnic",
                 price: Price(currency: .darkMatter, amount: 150)),
        Cosmetic(id: "paint-winter", kind: .paint, name: "겨울 축제", art: "paint-winter", note: "시즌 2"),
        Cosmetic(id: "paint-blossom", kind: .paint, name: "꽃포자 축제", art: "paint-blossom", note: "시즌 3"),
        Cosmetic(id: "board-basic", kind: .board, name: "기본", colors: [Theme.cell, Theme.cellAlt], owned: true),
        Cosmetic(id: "board-ice", kind: .board, name: "얼음",
                 colors: [Color(red: 0.62, green: 0.84, blue: 1.0), Color(red: 0.85, green: 0.94, blue: 1.0)],
                 price: Price(currency: .darkMatter, amount: 150)),
        Cosmetic(id: "board-mushroom", kind: .board, name: "버섯 숲",
                 colors: [Color(red: 0.42, green: 0.78, blue: 0.45), Color(red: 0.62, green: 0.90, blue: 0.55)],
                 price: Price(currency: .darkMatter, amount: 150)),
        Cosmetic(id: "decor-lantern", kind: .decor, name: "별 등불", symbol: "lightbulb.max.fill",
                 price: Price(currency: .credits, amount: 1_500)),
        Cosmetic(id: "decor-pot", kind: .decor, name: "꽃 화분", symbol: "camera.macro",
                 price: Price(currency: .credits, amount: 500)),
        Cosmetic(id: "decor-flag", kind: .decor, name: "별 깃발", symbol: "flag.fill",
                 price: Price(currency: .darkMatter, amount: 30))
    ]
}

/** 꾸미기 미리보기. 구매는 꾸미기 보관함이 생기면 연결한다 */
private struct CosmeticPreview: View {
    let item: Cosmetic
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            Text(item.name).font(.title3.bold())
            if let art = item.art {
                Image(art).resizable().scaledToFit().frame(maxHeight: 300)
                    .accessibilityLabel("\(item.kind.title) \(item.name) 미리보기")
            }
            if let price = item.price {
                Text(price.label).font(.headline)
            }
            Text("꾸미기 구매는 준비 중이에요").font(.footnote).foregroundStyle(.secondary)
            Button("닫기") { dismiss() }.buttonStyle(ChunkyButtonStyle(tone: .sky)).frame(width: 160)
        }
        .padding()
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.panel)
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
