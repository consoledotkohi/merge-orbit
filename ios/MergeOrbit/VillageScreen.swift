import SwiftUI
import MergeOrbitCore
import UIKit

private let penguinMarketID = 25

/** S2 마을 화면 */
struct VillageScreen: View {
    let store: GameStore
    @State private var showsMap = false
    @State private var visitingChapter: Int?
    @State private var showsShop = false
    @State private var showsPenguinMarket = false
    @State private var notice: BuildNotice?
    @ScaledMetric(relativeTo: .caption) private var mergeLabelSize = 12.0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced

    private static let horizontalInset: CGFloat = 16
    private static let cream = Color(red: 1, green: 246 / 255, blue: 232 / 255)
    private static let purple = Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255)
    private static let lavender = Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)
    private static let lavenderLight = Color(red: 245 / 255, green: 232 / 255, blue: 252 / 255)
    private static let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]

    var body: some View {
        GeometryReader { proxy in
            ScrollViewReader { scroll in
                village(scroll: scroll, compactCards: proxy.size.width < 400 && !typeSize.isAccessibilitySize)
            }
        }
    }

    private func village(scroll: ScrollViewProxy, compactCards: Bool) -> some View {
        let game = store.game
        let revisitedBuildings = visitingChapter.flatMap { game.revisitBuildings(in: $0) }
        let viewedChapter = revisitedBuildings == nil ? game.chapter : visitingChapter ?? game.chapter
        let buildings = revisitedBuildings ?? game.buildings
        let isRevisiting = revisitedBuildings != nil
        let done = buildings.reduce(0) { $0 + $1.stage }
        let total = buildings.reduce(0) { $0 + $1.maxStage }
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 8) {
                    if isRevisiting {
                        Button { visitingChapter = nil } label: {
                            Label("현재 마을로", systemImage: "chevron.left")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 12)
                                .frame(minWidth: 44, minHeight: 44)
                                .background(Self.cream, in: Capsule())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Self.horizontalInset)
                    }
                    villageHUD(level: game.station.level, credits: game.station.credits,
                               darkMatter: game.station.darkMatter, isRevisiting: isRevisiting)
                    let mapHeader = VillageWarpHeader(name: Self.planets[viewedChapter - 1], done: done, total: total) {
                        showsMap = true
                    }
                    if typeSize.isAccessibilitySize {
                        mapHeader
                    }
                    let restoration = RestorationVillageArt.chapter(viewedChapter)
                    GeometryReader { proxy in
                        let select: (Int) -> Void = { id in
                            if id == penguinMarketID {
                                showsPenguinMarket = true
                            } else {
                                withAnimation(reduced ? nil : .easeInOut(duration: 0.25)) {
                                    scroll.scrollTo(id, anchor: .top)
                                }
                            }
                        }
                        if let restoration {
                            RestorationVillageScene(art: restoration, buildings: buildings, isRevisiting: isRevisiting,
                                                    selectBuilding: select) {
                                let scale = proxy.size.width / 390
                                Decorations(items: game.station.wardrobe.ownedItems.filter { $0.kind == .decor }, scale: scale, art: restoration)
                                Residents(guests: villageResidents(game: game, chapter: viewedChapter), scale: scale, reduced: reduced)
                            }
                        } else if let prefix = VillageSite.layeredPrefix(chapter: viewedChapter, isRevisiting: isRevisiting) {
                            LayeredVillageScene(store: store, width: proxy.size.width, chapter: viewedChapter,
                                                prefix: prefix, buildings: buildings, isRevisiting: isRevisiting,
                                                selectBuilding: select)
                        } else {
                            VillageScene(store: store, width: proxy.size.width, chapter: viewedChapter, buildings: buildings,
                                         openPenguinMarket: isRevisiting ? nil : { showsPenguinMarket = true })
                        }
                    }
                    .aspectRatio(restoration?.aspectRatio ?? 390.0 / 320, contentMode: .fit)
                    .overlay(alignment: .top) {
                        if !typeSize.isAccessibilitySize {
                            mapHeader
                        }
                    }
                    buildList(buildings, chapter: viewedChapter, isRevisiting: isRevisiting, compactCards: compactCards)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }
            .id(viewedChapter)
            .clipped()
            Button { dismiss() } label: {
                VStack(spacing: 1) {
                    VillageClayIcon("clay-merge", symbol: "square.grid.3x3.fill")
                        .frame(width: 37, height: 37)
                    Text("머지")
                        .font(.system(size: mergeLabelSize, weight: .heavy, design: .rounded))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 5)
                .frame(minWidth: 108, minHeight: 62)
                .background {
                    VillageClayButtonBackground(top: Color(red: 1, green: 0.88, blue: 0.93),
                                                bottom: ToyPlanetPanels.pink,
                                                edge: Color(red: 0.78, green: 0.39, blue: 0.59),
                                                radius: 19)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("머지로 돌아가기")
            .frame(maxWidth: .infinity)
            .padding(.top, 5)
            .padding(.bottom, 4)
            .background {
                LinearGradient(colors: [.clear, ToyPlanetPanels.pink.opacity(0.22)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
        }
        .foregroundStyle(Self.purple)
        .background { VillageSky().ignoresSafeArea() }
        .preferredColorScheme(.light)
        .allowsHitTesting(notice == nil)
        .accessibilityHidden(notice != nil)
        .overlay {
            if let notice {
                BuildCompleteOverlay(notice: notice) {
                    self.notice = nil
                    store.playPendingCutscene()
                }
                .transition(.opacity)
            }
        }
        .overlay {
            // 숙소 완성으로 입주하면 건설 완료 창을 닫은 뒤 띄운다. 이미 마을이라 이동 버튼은 없다
            if notice == nil, store.cutscene == nil, let affinity = store.affinityNotice {
                AffinityOverlay(notice: affinity, goToVillage: nil) { store.dismissAffinityNotice() }
                    .transition(.opacity)
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: notice)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.affinityNotice)
        .fullScreenCover(isPresented: $showsMap) {
            let destinations = Self.planets.indices.map { $0 + 1 }.filter { store.game.revisitBuildings(in: $0) != nil }
            WarpMap(chapter: store.game.chapter, visitableChapters: Set(destinations),
                    revisitHint: store.game.canRevisitPlanets
                        ? "클리어한 행성만 방문할 수 있어요"
                        : "5장 번개 레일을 완공하면 이전 행성을 방문할 수 있어요") { target in
                guard store.game.revisitBuildings(in: target) != nil else { return }
                visitingChapter = target
                showsMap = false
            }
            .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(isPresented: $showsShop) {
            ShopScreen(store: store, tab: .cosmetic)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .sheet(isPresented: $showsPenguinMarket) {
            PenguinMarketSheet(store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: Binding(get: { store.cutscene }, set: { store.cutscene = $0 })) { scene in
            CutscenePlayer(scene: scene) { store.finishCutscene(scene) }
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    @ViewBuilder
    private func villageHUD(level: Int, credits: Int, darkMatter: Int, isRevisiting: Bool) -> some View {
        if !isRevisiting {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    hudBalance("toy-planet-hud-star", label: "레벨", value: level)
                    hudBalance("toy-planet-hud-coin", label: "금화", value: credits)
                    hudBalance("toy-planet-hud-darkmatter", label: "다크 매터", value: darkMatter)
                    Spacer(minLength: 0)
                    villageShopButton
                }
                VStack(spacing: 6) {
                    HStack(spacing: 5) {
                        hudBalance("toy-planet-hud-star", label: "레벨", value: level)
                        hudBalance("toy-planet-hud-coin", label: "금화", value: credits)
                    }
                    HStack(spacing: 5) {
                        hudBalance("toy-planet-hud-darkmatter", label: "다크 매터", value: darkMatter)
                        villageShopButton
                    }
                }
                VStack(spacing: 6) {
                    HStack(spacing: 5) {
                        hudBalance("toy-planet-hud-star", label: "레벨", value: level, fitWidth: true)
                        hudBalance("toy-planet-hud-darkmatter", label: "다크 매터", value: darkMatter, fitWidth: true)
                        villageShopButton
                    }
                    hudBalance("toy-planet-hud-coin", label: "금화", value: credits, fitWidth: true)
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private func hudBalance(_ art: String, label: String, value: Int, fitWidth: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(art).resizable().scaledToFit().frame(width: 25, height: 25).accessibilityHidden(true)
            Text(value.formatted()).font(.system(.subheadline, design: .rounded, weight: .heavy)).monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(fitWidth ? 0.36 : 1)
                .fixedSize(horizontal: !fitWidth, vertical: false)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 34)
        .background(Self.cream, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value.formatted())")
    }

    private var villageShopButton: some View {
        Button { showsShop = true } label: {
            Image("toy-planet-hud-shop-bag")
                .resizable().scaledToFit()
                .frame(width: 34, height: 34)
                .frame(width: 44, height: 44)
                .background(Self.cream, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("상점")
    }

    private func buildList(_ buildings: [Building], chapter: Int, isRevisiting: Bool, compactCards: Bool) -> some View {
        let available = buildings.filter { $0.isUnlocked && $0.cost != nil }
        let ordered = buildings.sorted { rank($0) < rank($1) }
        return VStack(alignment: .leading, spacing: 6) {
            let heading = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            heading {
                Text(isRevisiting ? "복구 완료 건물" : "수리")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if !isRevisiting {
                    Text("지금 고칠 수 있는 것 \(available.filter { ($0.cost ?? .max) <= store.game.station.credits }.count)")
                        .font(.caption.bold())
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if !isRevisiting, store.game.station.dailyLimit > 0 {
                    Text("일일 주문 \(store.game.station.dailyCompleted)/\(store.game.station.dailyLimit)")
                        .font(.caption.bold())
                }
            }
            if !isRevisiting, chapter > 2 {
                Button { showsPenguinMarket = true } label: {
                    HStack {
                        Label("펭귄 마켓", systemImage: "building.2")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 44)
                    .lightCard(radius: 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("펭귄 마켓 상세")
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
                                count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, alignment: .center, spacing: 10) {
                ForEach(ordered) { building in
                    row(building, chapter: chapter, isRevisiting: isRevisiting, compactCards: compactCards)
                        .id(building.id)
                }
            }
        }
        .padding(14)
        .background(Self.cream, in: RoundedRectangle(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(.white.opacity(0.8), lineWidth: 2))
    }

    private func rank(_ building: Building) -> Int {
        if building.isComplete { return 3 }
        if !building.isUnlocked { return 2 }
        return (building.cost ?? .max) <= store.game.station.credits ? 0 : 1
    }

    private func row(_ building: Building, chapter: Int, isRevisiting: Bool, compactCards: Bool) -> some View {
        let site = VillageSite.site(for: building.name)
        let shortfall = building.cost.map { max(0, $0 - store.game.station.credits) }
        let affordable = shortfall == 0
        return VStack(alignment: .leading, spacing: 6) {
            Group {
                if let art = RestorationVillageArt.chapter(chapter), let spot = art.sites.first(where: { $0.id == building.id }) {
                    RestorationThumbnail(art: art, site: spot, stage: building.stage, maximum: building.maxStage)
                } else if let site {
                    Image(site.art(chapter: chapter, stage: building.stage, isRevisiting: isRevisiting))
                        .resizable().scaledToFit()
                } else {
                    Image(systemName: "building.2")
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: compactCards ? 58 : 72)
            .accessibilityHidden(true)
            if !isRevisiting, building.id == penguinMarketID {
                Button { showsPenguinMarket = true } label: {
                    HStack(spacing: 6) {
                        summary(building)
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("펭귄 마켓 상세 열기")
            } else {
                summary(building)
            }
            if !isRevisiting, let cost = building.cost, let shortfall, building.isUnlocked {
                Button {
                    build(building)
                } label: {
                    VStack(spacing: 2) {
                        HStack(spacing: 4) {
                            Image("toy-planet-hud-coin").resizable().scaledToFit()
                                .frame(width: 21, height: 21).accessibilityHidden(true)
                            Text(cost.formatted()).monospacedDigit()
                        }
                        if !affordable {
                            Text("금화 \(shortfall.formatted()) 부족").font(.caption)
                        }
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .frame(minWidth: 56)
                    .background {
                        if affordable {
                            VillageClayButtonBackground(top: Color(red: 0.86, green: 0.98, blue: 0.89),
                                                        bottom: ToyPlanetPanels.mint,
                                                        edge: Color(red: 0.37, green: 0.66, blue: 0.52),
                                                        radius: 22)
                        } else {
                            Capsule().fill(Self.lavenderLight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!affordable)
                .accessibilityLabel(affordable ? "짓기, 금화 \(cost)" : "짓기, 금화 \(cost), 금화 \(shortfall) 부족")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 155, alignment: .topLeading)
        .background(Color(red: 0.99, green: 0.92, blue: 0.87), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.85), lineWidth: 1.5))
        .accessibilityElement(children: .contain)
    }

    private func summary(_ building: Building) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(building.name).font(.headline).fixedSize(horizontal: false, vertical: true)
            if building.isComplete || !building.isUnlocked {
                HStack(spacing: 4) {
                    VillageClayIcon(building.isComplete ? "clay-check" : "clay-lock",
                                    symbol: building.isComplete ? "checkmark.circle.fill" : "lock.fill")
                        .frame(width: 21, height: 21)
                    Text(subtitle(building))
                        .font(.caption.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Self.purple)
            } else {
                Text("\(building.stage)단계 → \(building.stage + 1)단계")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Self.purple)
                    .accessibilityLabel(subtitle(building))
            }
            ProgressView(value: Double(building.stage), total: Double(building.maxStage)).tint(Theme.credit)
                .accessibilityLabel("복구 진행")
                .accessibilityValue("\(building.stage) / \(building.maxStage)단계")
        }
    }

    private func subtitle(_ building: Building) -> String {
        let unlock = VillageSite.unlock(for: building.name)
        if building.isComplete { return "완성 · \(unlock)" }
        if !building.isUnlocked { return "잠김 · 다른 건물을 먼저 고쳐요" }
        return "\(building.stage)단계 → \(building.stage + 1)단계 · \(unlock)"
    }

    private func build(_ building: Building) {
        let chapter = store.game.chapter
        guard store.build(building) else { return }
        let finishes = building.stage + 1 == building.maxStage
        notice = BuildNotice(chapter: chapter, buildingID: building.id, name: building.name,
                             stage: building.stage + 1, maxStage: building.maxStage, unlock: finishes ? VillageSite.unlock(for: building.name) : nil)
    }
}

private struct PenguinMarketSheet: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation: GeneratorPurchaseQuote?
    @State private var notice: String?

    private var market: Building? { store.game.buildings.first { $0.id == penguinMarketID } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Text("펭귄 마켓")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                CloseButton { dismiss() }
            }
            .padding(16)
            .background(ToyPlanetSurface.cream)

            ScrollView {
                VStack(spacing: 12) {
                    if store.game.generatorPurchaseQuote(for: .miner) == .failure(.marketLocked) {
                        lockedMarket
                    } else {
                        marketSummary
                        if let notice {
                            marketCard {
                                Text(notice).font(.subheadline.bold())
                            }
                        }
                        let chains = store.game.board.generatorChains
                        ForEach(ItemChain.allCases.filter { chains.contains($0) }, id: \.self) { chain in
                            offer(for: chain)
                        }
                    }
                }
                .padding(16)
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(ToyPlanetPanels.lavender.ignoresSafeArea())
        .foregroundStyle(ToyPlanetSurface.ink)
        .preferredColorScheme(.light)
        .alert("추가 생성기 구매", isPresented: Binding(
            get: { confirmation != nil },
            set: { if !$0 { confirmation = nil } }
        ), presenting: confirmation) { quote in
            Button("구매", role: nil) { purchase(quote) }
            Button("취소", role: .cancel) {}
        } message: { quote in
            Text("\(quote.generator.name) Lv\(quote.generator.level)\n금화 \(quote.price.amount.formatted())")
        }
    }

    private var marketSummary: some View {
        marketCard {
            VStack(spacing: 8) {
                if let art = RestorationVillageArt.chapter(2),
                   let site = art.sites.first(where: { $0.id == penguinMarketID }) {
                    RestorationThumbnail(art: art, site: site, stage: 3, maximum: 3)
                        .frame(width: 86, height: 70)
                        .accessibilityHidden(true)
                }
                PenguinMarketBalance(credits: store.game.station.credits)
                Text("같은 레벨의 생성기끼리 합치면 강화돼요.")
                    .font(.subheadline)
            }
        }
    }

    private var lockedMarket: some View {
        marketCard {
            VStack(spacing: 8) {
                VillageClayIcon("clay-lock", symbol: "lock.fill")
                    .frame(width: 32, height: 32)
                Text("펭귄 마켓을 완공하면 생성기를 살 수 있어요")
                    .font(.headline)
                if let market {
                    Text("건설 \(market.stage)/\(market.maxStage)단계").font(.subheadline)
                }
            }
        }
    }

    private func offer(for chain: ItemChain) -> some View {
        let outcome = store.game.generatorPurchaseQuote(for: chain)
        let quote = try? outcome.get()
        let level = quote?.generator.level ?? BoardLayout.allPositions.compactMap { position -> Int? in
            guard case .generator(let generator) = store.game.board[position], generator.chain == chain else { return nil }
            return generator.level
        }.max()
        // 구매할 수 없는 행에도 기획 가격을 표시한다. 실제 구매에는 현재 생성기 견적을 사용한다.
        let previewPrices = [1: 800, 2: 2_000, 3: 5_000, 4: 12_000]
        let price = quote?.price.amount ?? level.flatMap { previewPrices[$0] }
        return marketCard {
            VStack(spacing: 8) {
                ItemArt(name: "base-\(chain.rawValue)")
                    .frame(width: 72, height: 72)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                Text(chain.generatorName)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let level {
                    if price != nil {
                        ViewThatFits(in: .horizontal) {
                            Text("현재 Lv\(level) → 합치면 Lv\(level + 1)")
                                .fixedSize(horizontal: true, vertical: true)
                            VStack(spacing: 2) {
                                Text("현재 Lv\(level)")
                                Text("합치면 Lv\(level + 1)")
                            }
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("현재 레벨 \(level), 합치면 레벨 \(level + 1)")
                    } else {
                        Text("현재 Lv\(level)").font(.subheadline)
                    }
                }
                if case .failure(let failure) = outcome {
                    Text(message(for: failure)).font(.subheadline.bold())
                }
                if let price {
                    Button { confirmation = quote } label: {
                        VStack(spacing: 4) {
                            Image("toy-planet-hud-coin")
                                .resizable().scaledToFit()
                                .frame(width: 24, height: 24)
                                .accessibilityHidden(true)
                            Text("구매")
                            Text("금화 \(price.formatted())").monospacedDigit()
                        }
                    }
                    .buttonStyle(PenguinMarketActionStyle())
                    .disabled(quote == nil)
                    .accessibilityLabel("\(chain.generatorName) 구매, 금화 \(price.formatted())")
                }
            }
        }
    }

    private func marketCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(ToyPlanetSurface.edge))
    }

    private func purchase(_ quote: GeneratorPurchaseQuote) {
        confirmation = nil
        switch store.buyGenerator(quoted: quote) {
        case .success:
            notice = "\(quote.generator.name) 구매 완료"
        case .failure(let failure):
            notice = message(for: failure)
        }
    }

    private func message(for failure: GeneratorPurchaseFailure) -> String {
        switch failure {
        case .marketLocked: "펭귄 마켓을 완공해야 해요"
        case .chainNotOwned: "이 생성기를 먼저 해금해야 해요"
        case .observatoryLocked: "5장 폭풍 관측소를 완공해야 해요"
        case .maximumLevel: "최고 레벨이에요"
        case .mergePartnerAlreadyOwned: "보드에 합칠 짝이 있어요"
        case .boardFull: "보드에 빈칸이 필요해요"
        case .insufficientCredits(let required):
            "금화가 \(max(0, required - max(0, store.game.station.credits)).formatted()) 부족해요"
        case .quoteChanged: "견적이 바뀌었어요. 가격을 다시 확인해요"
        }
    }
}

private struct PenguinMarketBalance: View {
    let credits: Int
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .headline) private var compactAmountSize = 13.0

    var body: some View {
        let formatted = credits.formatted(.number.locale(locale).attributed)
        let value = String(formatted.characters)
        let fragments = groups(in: formatted)
        let label = Text("보유 금화").font(.subheadline.bold())
        let amount = Text(value).monospacedDigit().fixedSize()
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label
                amount.font(.headline)
            }
            .fixedSize()

            VStack(spacing: 4) {
                label
                ViewThatFits(in: .horizontal) {
                    amount.font(.headline)
                    amount.font(.system(size: compactAmountSize, weight: .semibold))
                    PenguinMarketBalanceRows {
                        ForEach(fragments.indices, id: \.self) { index in
                            Text(fragments[index]).monospacedDigit().fixedSize()
                        }
                    }
                    .font(.headline)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("보유 금화, \(value)"))
    }

    private func groups(in formatted: AttributedString) -> [String] {
        var groups = [""]
        for run in formatted.runs {
            groups[groups.count - 1].append(contentsOf: formatted[run.range].characters)
            if run.numberSymbol == .groupingSeparator {
                groups.append("")
            }
        }
        return groups
    }
}

private struct PenguinMarketBalanceRows: Layout {
    private struct Row {
        let start: Int
        var size = CGSize.zero
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(within: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.map(\.size.width).max() ?? 0,
                      height: rows.reduce(0) { $0 + $1.size.height })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(within: proposal.width ?? bounds.width, subviews: subviews)
        var y = bounds.minY
        for (index, row) in rows.enumerated() {
            let end = index + 1 < rows.count ? rows[index + 1].start : subviews.count
            var x = bounds.midX - row.size.width / 2
            for group in subviews[row.start..<end] {
                let size = group.sizeThatFits(.unspecified)
                group.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .init(size))
                x += size.width
            }
            y += row.size.height
        }
    }

    private func rows(within width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row(start: 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if index > row.start && row.size.width + size.width > width {
                rows.append(row)
                row = Row(start: index)
            }
            row.size.width += size.width
            row.size.height = max(row.size.height, size.height)
        }
        if !subviews.isEmpty { rows.append(row) }
        return rows
    }
}

private struct PenguinMarketActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .heavy))
            .foregroundStyle(ToyPlanetSurface.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                shape.fill(enabled ? ToyPlanetPanels.mint : ToyPlanetPanels.lavender)
                    .overlay(shape.strokeBorder(ToyPlanetSurface.edge))
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.22), radius: 0, y: 3)
            }
            .brightness(configuration.isPressed ? -0.06 : 0)
            .contentShape(Rectangle())
    }
}

// MARK: - 행성 전경과 주민

private struct LayeredVillageScene: View {
    private struct Placement {
        let contact: CGPoint
        let touch: CGPoint
        var size = CGSize(width: 120, height: 120)
        var contactOffset = CGPoint(x: 60, y: 98)

        func center(scale: CGFloat) -> CGPoint {
            CGPoint(x: (contact.x - contactOffset.x + size.width / 2) * scale,
                    y: (contact.y - contactOffset.y + size.height / 2) * scale)
        }

        func touchBounds(scale: CGFloat, size: CGSize) -> CGRect {
            CGRect(x: touch.x * scale - size.width / 2, y: touch.y * scale - size.height / 2,
                   width: size.width, height: size.height)
        }
    }

    // 레이어 전경은 같은 배치 규격을 쓴다. CSV의 z 오름차순으로 좌표와 건물 키를 연결한다.
    private static let placements = [
        Placement(contact: CGPoint(x: 198, y: 184), touch: CGPoint(x: 198, y: 150),
                  size: CGSize(width: 142, height: 180), contactOffset: CGPoint(x: 71, y: 154.8)),
        Placement(contact: CGPoint(x: 96, y: 204), touch: CGPoint(x: 96, y: 172)),
        Placement(contact: CGPoint(x: 302, y: 208), touch: CGPoint(x: 302, y: 180)),
        Placement(contact: CGPoint(x: 94, y: 252), touch: CGPoint(x: 94, y: 230)),
        Placement(contact: CGPoint(x: 166, y: 258), touch: CGPoint(x: 166, y: 234)),
        Placement(contact: CGPoint(x: 262, y: 260), touch: CGPoint(x: 262, y: 236))
    ]
    private static let keysByChapter = [
        1: ["gate", "greenhouse", "storage", "attic", "lounge", "control"],
        2: ["ice-dock", "comet-mine", "aurora-spa", "ice-cave", "boiler-room", "penguin-market"],
        3: ["mushroom-pad", "spore-farm", "caravan-camp", "grandma-hut", "treehouse", "glow-garden"],
        4: ["cloud-pier", "cargo-bay", "whale-mooring", "merchant-guild", "turbine-tower", "hyperlink-branch"],
        5: ["rod-pad", "plasma-plant", "lizard-workshop", "lightning-rail", "storm-observatory", "ancient-archive"],
        6: ["echo-valley-gate", "dig-site", "owl-library", "sealed-door", "resonance-tower", "echo-plaza"],
        7: ["lighthouse-top", "lens-workshop", "lighthouse-stairs", "grandma-room", "star-child-garden", "island-pier"]
    ]

    let store: GameStore
    let width: CGFloat
    let chapter: Int
    let prefix: String
    let buildings: [Building]
    let isRevisiting: Bool
    let selectBuilding: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let scale = width / 390
        let byKey = Dictionary(uniqueKeysWithValues: buildings.compactMap { building in
            VillageSite.site(for: building.name).map { ($0.key, building) }
        })
        let keys = Self.keysByChapter[chapter, default: []]
        let sites = Array(zip(keys, Self.placements))
        // 가장 가까운 터치 중심의 세로 차이는 56이다.
        let touchSize = CGSize(width: max(44, 56 * scale), height: max(44, min(52 * scale, 56 * scale - 4.5)))
        ZStack(alignment: .topLeading) {
            Image("\(prefix)-background")
                .resizable()
                .frame(width: width, height: 320 * scale)
                .accessibilityHidden(true)
            ForEach(sites, id: \.0) { key, placement in
                if let building = byKey[key] {
                    Image("\(prefix)-\(key)-\(building.stage)")
                        .resizable()
                        .frame(width: placement.size.width * scale, height: placement.size.height * scale)
                        .accessibilityLabel("\(building.name), \(building.stage)단계, 완성")
                        .accessibilityHidden(!isRevisiting)
                        .position(placement.center(scale: scale))
                }
            }
            Decorations(items: store.game.station.wardrobe.ownedItems.filter { $0.kind == .decor }, scale: scale)
            Residents(guests: villageResidents(game: store.game, chapter: chapter), scale: scale, reduced: reduced)
            ForEach(sites, id: \.0) { key, placement in
                if !isRevisiting, let building = byKey[key] {
                    let bounds = placement.touchBounds(scale: scale, size: touchSize)
                    Button { selectBuilding(building.id) } label: {
                        Color.clear
                            .frame(width: bounds.width, height: bounds.height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(building.name), \(building.stage) / \(building.maxStage)단계")
                    .accessibilityHint(building.id == penguinMarketID ? "펭귄 마켓 상세 열기" : "수리 목록에서 이 건물 보기")
                    .position(x: bounds.midX, y: bounds.midY)
                }
            }
        }
        .frame(width: width, height: 320 * scale)
        .overlay {
            if !isRevisiting {
                // 직접 탭 좌표를 검사해 건물 사이에서 인접 버튼이 선택되는 것을 막는다.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { point in
                        for (key, placement) in sites {
                            if placement.touchBounds(scale: scale, size: touchSize).contains(point),
                               let building = byKey[key] {
                                selectBuilding(building.id)
                                break
                            }
                        }
                    }
                    .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

private struct VillageScene: View {
    let store: GameStore
    let width: CGFloat
    let chapter: Int
    let buildings: [Building]
    let openPenguinMarket: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let scale = width / 390
        ZStack(alignment: .topLeading) {
            Image("village-ch\(chapter)-background").resizable().frame(width: width, height: 320 * scale)
                .accessibilityHidden(true)
            ForEach(buildings.sorted { slot($0).y < slot($1).y }) { building in
                if let site = VillageSite.site(for: building.name) {
                    let spot = site.slot
                    let size = spot.size * scale
                    let affordable = building.cost.map { $0 <= store.game.station.credits } ?? false
                    let canBuild = building.isUnlocked && affordable
                    let status = if building.isComplete {
                        "완성"
                    } else if !building.isUnlocked {
                        "잠김"
                    } else {
                        canBuild ? "수리 가능" : "금화 부족"
                    }
                    let ring = if building.isComplete || canBuild {
                        Theme.energy
                    } else if building.isUnlocked {
                        Color(red: 0.62, green: 0.85, blue: 1)
                    } else {
                        Color(red: 0.68, green: 0.71, blue: 0.77)
                    }
                    let art = ZStack(alignment: .top) {
                        Ellipse().stroke(.black.opacity(0.86), lineWidth: 5)
                            .overlay {
                                Ellipse().stroke(ring, style: StrokeStyle(lineWidth: 2, dash: building.isComplete || canBuild ? [] : [4, 3]))
                            }
                            .frame(width: size * 0.72, height: size * 0.22)
                            .offset(y: size * 0.69)
                        Image("village-ch\(chapter)-\(site.key)-\(building.stage)")
                            .resizable().frame(width: size, height: size)
                        if building.isComplete || !building.isUnlocked || canBuild {
                            Image(systemName: building.isComplete ? "checkmark" : canBuild ? "arrow.up" : "lock.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(ring)
                                .frame(width: 22, height: 22)
                                .background(.black.opacity(0.9), in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                                .offset(x: size * 0.27, y: size * 0.75)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(building.name), \(building.stage)단계, \(status)")
                    Group {
                        if building.id == penguinMarketID, let openPenguinMarket {
                            Button(action: openPenguinMarket) {
                                art.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("펭귄 마켓 건물, \(building.stage)단계, \(status)")
                        } else {
                            art
                        }
                    }
                    .position(x: spot.x * scale, y: (spot.y - spot.size * 96 / 120 + spot.size / 2) * scale)
                }
            }
            Decorations(items: store.game.station.wardrobe.ownedItems.filter { $0.kind == .decor }, scale: scale)
            Residents(guests: villageResidents(game: store.game, chapter: chapter), scale: scale, reduced: reduced)
        }
        .frame(width: width, height: 320 * scale)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func slot(_ building: Building) -> CGPoint {
        VillageSite.site(for: building.name).map { CGPoint(x: $0.slot.x, y: $0.slot.y) } ?? .zero
    }
}

/// 방문한 행성에서는 그곳의 입주민을 보여 준다. 현재 마을에는 앞선 행성의 입주민도 들른다.
private func villageResidents(game: MergeGame, chapter: Int) -> [Guest] {
    let movedIn = game.station.residents.filter { $0.chapter <= chapter }
    let local = movedIn.filter { $0.chapter == chapter }
    let ordered = chapter == game.chapter ? local + movedIn.filter { $0.chapter < chapter }.reversed() : local
    return ordered.prefix(6).map(Guest.init(species:))
}

/** 산 마을 장식을 산책로 둘레에 놓는다 (390×320 기준) */
private struct VillageClayButtonBackground: View {
    let top: Color
    let bottom: Color
    let edge: Color
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        shape.fill(edge)
            .offset(y: 3)
            .overlay {
                shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
            }
            .shadow(color: edge.opacity(0.32), radius: 3, y: 2)
    }
}

private struct VillageWarpHeader: View {
    let name: String
    let done: Int
    let total: Int
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 22, weight: .bold))
                        .accessibilityHidden(true)
                    Text(name)
                        .font(.title3.weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    Text("\(done)/\(total)")
                        .font(.caption.bold())
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .heavy))
                        .accessibilityHidden(true)
                }
                .fixedSize()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("워프 지도 열기, \(name), 진행 \(done) / \(total)")
    }
}

private struct VillageSky: View {
    var body: some View {
        GeometryReader { proxy in
            if UIImage(named: "clay-sky") != nil {
                Image("clay-sky").resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else {
                ToyPlanetPanels.sky
            }
        }
        .accessibilityHidden(true)
    }
}

struct VillageClayIcon: View {
    let name: String
    let symbol: String

    init(_ name: String, symbol: String) {
        self.name = name
        self.symbol = symbol
    }

    var body: some View {
        Group {
            if UIImage(named: name) != nil {
                Image(name).resizable().scaledToFit()
            } else {
                Image(systemName: symbol).resizable().scaledToFit()
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Decorations: View {
    let items: [CosmeticItem]
    let scale: CGFloat
    var art: RestorationVillageArt? = nil

    private let keys = ["decor-lantern", "decor-pot", "decor-flag", "decor-picnic"]
    private let legacyCenters = [CGPoint(x: 26, y: 292), CGPoint(x: 364, y: 290),
                                 CGPoint(x: 356, y: 150), CGPoint(x: 120, y: 300)]

    var body: some View {
        ForEach(items) { item in
            if let symbol = item.symbol, let index = keys.firstIndex(of: item.id) {
                let key = "clay-" + item.id.dropFirst("decor-".count)
                let side = 28 * scale
                let position = center(index: index, side: side)
                VillageClayIcon(key, symbol: symbol)
                    .foregroundStyle(Theme.credit)
                    .frame(width: side, height: side)
                    .position(position)
                    .accessibilityHidden(false)
                    .accessibilityLabel("마을 장식 \(item.name)")
            }
        }
    }

    private func center(index: Int, side: CGFloat) -> CGPoint {
        if let art {
            let foot = art.decorationFeet[index]
            let yScale = (390 * scale / art.aspectRatio) / 320
            return CGPoint(x: foot.x * scale, y: foot.y * yScale - side * 0.42)
        }
        let position = legacyCenters[index]
        return CGPoint(x: position.x * scale, y: position.y * scale)
    }
}

/** 마을 산책로를 따라 오가는 주민. 두 걸음 그림을 번갈아 보여 주고, 동작 줄이기면 제자리에 선다 */
private struct Residents: View {
    let guests: [Guest]
    let scale: CGFloat
    let reduced: Bool
    // 배경의 산책로 (390×320 기준)
    private let path: [CGPoint] = [CGPoint(x: 60, y: 236), CGPoint(x: 140, y: 218), CGPoint(x: 196, y: 210),
                                   CGPoint(x: 260, y: 204), CGPoint(x: 334, y: 222)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reduced)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .topLeading) {
                ForEach(Array(guests.enumerated()), id: \.element.id) { index, guest in
                    let wide = guest.id == "lumiwhale"
                    let speed = wide ? 0.018 : 0.035 + Double(index % 3) * 0.008
                    // 0→1→0 왕복
                    let phase = (time * speed + Double(index) * 0.23).truncatingRemainder(dividingBy: 2)
                    let t = reduced ? 0.15 + Double(index) * 0.14 : (phase < 1 ? phase : 2 - phase)
                    let point = position(t)
                    let frame = reduced ? "idle" : (Int(time * 4 + Double(index)) % 2 == 0 ? "walk1" : "walk2")
                    let size: CGFloat = 38 * scale
                    Image("resident-\(guest.id)-\(wide ? "idle" : frame)").resizable()
                        .frame(width: size * (wide ? 2 : 1), height: size)
                        .scaleEffect(x: phase < 1 || reduced ? 1 : -1)
                        .position(x: point.x * scale, y: (point.y - (wide ? 40 : 16)) * scale)
                        .accessibilityHidden(true)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func position(_ t: Double) -> CGPoint {
        let segment = min(Int(t * Double(path.count - 1)), path.count - 2)
        let local = t * Double(path.count - 1) - Double(segment)
        let a = path[segment], b = path[segment + 1]
        return CGPoint(x: a.x + (b.x - a.x) * local, y: a.y + (b.y - a.y) * local)
    }
}

// MARK: - 건물 자리와 해금 내용

struct VillageSite {
    struct Slot { let x: CGFloat; let y: CGFloat; let size: CGFloat }
    let key: String
    let slot: Slot

    // design/art/src/village_kit.py SLOTS: 뒤 가운데, 왼쪽, 오른쪽, 앞 왼쪽, 앞 가운데, 앞 오른쪽
    private static let back = Slot(x: 198, y: 184, size: 142), left = Slot(x: 96, y: 204, size: 124)
    private static let right = Slot(x: 302, y: 208, size: 124), frontLeft = Slot(x: 58, y: 252, size: 112)
    private static let front = Slot(x: 160, y: 258, size: 120), frontRight = Slot(x: 262, y: 260, size: 116)

    private static let sites: [String: (String, Slot, String)] = [
        "도킹 게이트": ("gate", back, "손님 입장, 주문판"), "온실": ("greenhouse", left, "하이드로팜"),
        "창고": ("storage", right, "창고 4칸, 보급 상자 Lv1"), "손님 라운지": ("lounge", front, "종족 호감도"),
        "비보의 관제실": ("control", frontRight, "일일 주문"), "할머니의 다락방": ("attic", frontLeft, "첫 편지, 워프"),
        "얼음 부두": ("ice-dock", back, "펭글라"), "혜성 채굴장": ("comet-mine", left, "혜성 얼음 탱크"),
        "오로라 온천": ("aurora-spa", right, "프로스"), "얼음 동굴": ("ice-cave", frontLeft, "문양 발견"),
        "보일러실": ("boiler-room", front, "에너지 x2"), "펭귄 마켓": ("penguin-market", frontRight, "생성기 추가 구매"),
        "버섯 착륙장": ("mushroom-pad", back, "무리무리"), "포자 농장": ("spore-farm", left, "포자 농장"),
        "상단 캠프": ("caravan-camp", right, "꾸물 상단, 선호 보너스"), "할머니의 오두막": ("grandma-hut", frontLeft, "보급 상자 Lv2"),
        "나무 위 숙소": ("treehouse", front, "주민 입주"), "빛버섯 정원": ("glow-garden", frontRight, "동시 주문 4"),
        "구름 부두": ("cloud-pier", back, "옥토 선장"), "화물 도킹베이": ("cargo-bay", left, "화물 도킹베이"),
        "고래 정박지": ("whale-mooring", right, "루미웨일"), "상인 길드": ("merchant-guild", frontLeft, "급행 주문"),
        "터빈 발전탑": ("turbine-tower", front, "에너지 x4"), "하이퍼링크 사 지점": ("hyperlink-branch", frontRight, "라이벌, 창고 +1"),
        "피뢰침 착륙장": ("rod-pad", back, "스파키"), "플라즈마 발전소": ("plasma-plant", left, "플라즈마 발전기"),
        "도마뱀 공방": ("lizard-workshop", right, "렙토, 대량 주문"), "번개 레일": ("lightning-rail", frontLeft, "이전 행성 방문, 일일 주문 4"),
        "폭풍 관측소": ("storm-observatory", front, "생성기 Lv5"), "고대 기록 보관소": ("ancient-archive", frontRight, "보급 상자 Lv3"),
        "메아리 계곡 입구": ("echo-valley-gate", back, "에코링"), "유물 발굴 현장": ("dig-site", left, "유물 발굴기"),
        "부엉이 도서관": ("owl-library", right, "부엉 교수, 스토리 주문"), "봉인된 문": ("sealed-door", frontLeft, "제작자 정체"),
        "공명 탑": ("resonance-tower", front, "에너지 x8"), "메아리 광장": ("echo-plaza", frontRight, "동시 주문 5"),
        "등대 꼭대기": ("lighthouse-top", back, "등대 점등"), "렌즈 공방": ("lens-workshop", left, "별빛 렌즈"),
        "등대 계단": ("lighthouse-stairs", right, "피날레 주문"), "할머니의 방": ("grandma-room", frontLeft, "마지막 편지"),
        "별의 아이 정원": ("star-child-garden", front, "노바"), "등대 섬 부두": ("island-pier", frontRight, "올드 루멘")
    ]

    static func site(for name: String) -> VillageSite? {
        sites[name].map { VillageSite(key: $0.0, slot: $0.1) }
    }

    func art(chapter: Int, stage: Int, isRevisiting: Bool = false) -> String {
        let prefix = Self.layeredPrefix(chapter: chapter, isRevisiting: isRevisiting) ?? "village-ch\(chapter)"
        return "\(prefix)-\(key)-\(stage)"
    }

    static func layeredPrefix(chapter: Int, isRevisiting: Bool) -> String? {
        switch chapter {
        case 1 where !isRevisiting: "orbit7"
        case 2: "frostia"
        case 3: "verdan"
        case 4: "nebula"
        case 5: "voltara"
        case 6: "echo"
        case 7: "last-light"
        default: nil
        }
    }

    static func unlock(for name: String) -> String { sites[name]?.2 ?? "" }
}
