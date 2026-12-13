import SwiftUI
import UIKit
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
                    case .season: SeasonPassTab(store: store)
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

extension SeasonReward {
    var title: String {
        switch self {
        case .credits(let amount): "스타 크레딧 \(amount.formatted())"
        case .energy(let amount): "에너지 \(amount)"
        case .capsule(let level): SpecialGenerator(kind: .capsule, level: level).name
        case .darkMatter(let amount): "다크 매터 \(amount)개"
        case .cosmetic(let id): CosmeticCatalog.item(id)?.name ?? "꾸미기"
        }
    }

    @ViewBuilder var icon: some View {
        switch self {
        case .credits: Image("topbar-credit").resizable().scaledToFit().clipShape(Circle())
        case .energy: Image("topbar-energy").resizable().scaledToFit().clipShape(Circle())
        case .darkMatter: Image("topbar-darkmatter").resizable().scaledToFit().clipShape(Circle())
        case .capsule(let level): Image(SpecialGenerator(kind: .capsule, level: level).assetName).resizable().scaledToFit()
        case .cosmetic(let id):
            Image(systemName: CosmeticCatalog.item(id)?.symbol ?? "gift.fill").resizable().scaledToFit()
                .foregroundStyle(Theme.credit).padding(3)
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
    @ScaledMetric(relativeTo: .headline) private var claimHeight = 44.0

    /** 프리미엄 트랙 (표시만, 결제 연동 전). 기획: 유리 의상, 비보 페인트, 보드 테마, 마을 장식 3, 다크 매터 300, 큰 캡슐 3 */
    private static let premium: [Int: (String, String)] = [
        3: ("다크 매터 100", "topbar-darkmatter"), 5: ("큰 캡슐", "bonus-capsule-l"), 8: ("마을 장식", "decor"),
        10: ("비보 페인트", "paint-picnic-thumb"), 13: ("다크 매터 100", "topbar-darkmatter"), 15: ("큰 캡슐", "bonus-capsule-l"),
        18: ("마을 장식", "decor"), 20: ("보드 테마", "board"), 23: ("다크 매터 100", "topbar-darkmatter"),
        25: ("큰 캡슐", "bonus-capsule-l"), 28: ("마을 장식", "decor"), 30: ("유리 의상", "outfit-picnic-thumb")
    ]

    var body: some View {
        let pass = store.game.seasonPass
        let claimable = pass.claimableTiers
        let claimed = (1...SeasonInfo.tiers).filter { pass.isClaimed($0) }
        let upcoming = (1...SeasonInfo.tiers).filter { $0 > pass.tier }
        let rewards = pass.info.freeTrack

        VStack(alignment: .leading, spacing: 16) {
            header(pass, now: store.now)
            VStack(alignment: .leading, spacing: 10) {
                Text("받을 수 있는 무료 보상")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if let receipt {
                    Label(receipt, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.bold())
                        .accessibilityFocused($focus, equals: .receipt)
                        .accessibilityHidden(!claimable.isEmpty)
                }
                if claimable.isEmpty {
                    Text("지금 받을 수 있는 보상이 없어요.").font(.subheadline)
                }
                ForEach(claimable, id: \.self) { tier in
                    let reward = rewards[tier - 1]
                    rewardCard(tier, title: reward.title, state: "받기 가능", symbol: "gift.fill") {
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
                            Label("받기", systemImage: "arrow.down.circle.fill")
                                .font(.headline)
                                .foregroundStyle(Palette.ink)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, minHeight: max(44, claimHeight))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(ChunkyButtonStyle(tone: .green, height: 44))
                        .accessibilityLabel("\(tier)단계 \(reward.title) 받기")
                        .accessibilityFocused($focus, equals: .claim(tier))
                    }
                }
                if let next = upcoming.first {
                    lockedReward(next, reward: rewards[next - 1], points: pass.points)
                }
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
                        rewardCard(tier, title: reward.title, state: "받음", symbol: "checkmark.circle.fill") {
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
            .disclosureGroupStyle(SeasonDisclosureStyle(symbol: "gift.fill"))

            DisclosureGroup {
                VStack(spacing: 10) {
                    ForEach(Self.premium.keys.sorted(), id: \.self) { tier in
                        if let (title, image) = Self.premium[tier] {
                            rewardCard(tier, title: title, state: "준비 중", symbol: "lock.fill") {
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
            .disclosureGroupStyle(SeasonDisclosureStyle(symbol: "star.fill"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }

    private func lockedReward(_ tier: Int, reward: SeasonReward, points: Int) -> some View {
        let needed = tier * SeasonInfo.pointsPerTier - points
        return rewardCard(tier, title: reward.title,
                          state: "잠김 · \(needed.formatted())포인트 더 필요", symbol: "lock.fill") {
            reward.icon
        } action: {
            EmptyView()
        }
    }

    private func header(_ pass: SeasonPass, now: Date) -> some View {
        let days = Int(ceil(pass.remaining(at: now) / 86_400))
        return VStack(alignment: .leading, spacing: 8) {
            if pass.isActive(at: now) {
                Text("시즌 \(pass.season) · \(days)일 남음").font(.subheadline.bold())
            } else {
                Text("시즌 \(pass.season) 종료").font(.subheadline.bold())
            }
            Text(pass.info.title)
                .font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
            Text("\(pass.tier)/\(SeasonInfo.tiers) 단계")
                .font(.subheadline.bold().monospacedDigit())
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Palette.gold, in: Capsule())
            let firstTier = min(max(1, pass.tier), SeasonInfo.tiers - 4)
            HStack(spacing: 4) {
                ForEach(firstTier..<(firstTier + 5), id: \.self) { tier in
                    VStack(spacing: 3) {
                        Capsule().fill(tier <= pass.tier ? Palette.ink : Palette.cardEdge)
                            .frame(height: 3)
                        Text("\(tier)").font(.caption2.bold()).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            if let progress = pass.progress {
                Text("다음 단계까지").font(.subheadline)
                ProgressView(value: Double(progress.current), total: Double(progress.needed))
                    .tint(Theme.panelEdge)
                    .accessibilityHidden(true)
                Text("\(progress.current) / \(progress.needed) 포인트")
                    .font(.subheadline.bold().monospacedDigit())
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.white.opacity(0.65), in: Capsule())
            } else {
                Text("모든 단계를 채웠어요").font(.subheadline.bold())
            }
            Text(pass.isActive(at: now) ? "주문을 납품하면 아이템 가치만큼 포인트가 쌓여요."
                 : "받지 않은 보상은 지금 받을 수 있어요.")
                .font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .lightCard(radius: 16)
    }

    private func rewardCard<Art: View, Action: View>(
        _ tier: Int, title: String, state: String, symbol: String,
        @ViewBuilder art: () -> Art, @ViewBuilder action: () -> Action
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(tier)단계")
                .font(.caption.bold()).monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 3)
                .background(Palette.sky)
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
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .lightCard()
    }

    private func rewardArt<Art: View>(_ art: Art) -> some View {
        art.frame(width: 56, height: 56)
    }

    private func rewardDetails(_ title: String, state: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Label(state, systemImage: symbol).font(.subheadline.bold())
        }
    }

    @ViewBuilder
    private func premiumArt(_ image: String) -> some View {
        switch image {
        case "decor": Image(systemName: "sparkles").resizable().scaledToFit().foregroundStyle(Theme.credit)
        case "board": Image(systemName: "square.grid.3x3.fill").resizable().scaledToFit().foregroundStyle(Theme.selection)
        default: Image(image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

private struct SeasonDisclosureStyle: DisclosureGroupStyle {
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    configuration.isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 32, height: 32)
                        .background(Palette.sky, in: RoundedRectangle(cornerRadius: 8))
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
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .lightCard()
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "펼쳐짐" : "접힘")

            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}
