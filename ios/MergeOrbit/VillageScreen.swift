import SwiftUI
import MergeOrbitCore
import UIKit

private let penguinMarketID = 25

/** S2 마을 화면 */
struct VillageScreen: View {
    let store: GameStore
    let onFirstDockingRepair: (Int?) -> Void
    @State private var showsMap = false
    @State private var visitingChapter: Int?
    @State private var showsShop = false
    @State private var showsPenguinMarket = false
    @State private var notice: BuildNotice?
    @State private var dockingGuest: GuestSpecies?
    @State private var pendingDockingGuest: GuestSpecies?
    @State private var selectedBuildingID: Int?
    @State private var buildingPulse = 0
    @State private var showsCatalog = false
    @State private var showsWardrobe = false
    @State private var lightingBuilding: Building?
    @AccessibilityFocusState private var focusesBuildingCard: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduced

    private static let dockingGateID = 11
    private static let horizontalInset: CGFloat = 16
    private static let hudSpacing: CGFloat = 4
    private static let purple = Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255)
    private static let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]

    var body: some View {
        GeometryReader { proxy in
            village(size: proxy.size, safeArea: proxy.safeAreaInsets)
        }
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
    }

    private func village(size: CGSize, safeArea: EdgeInsets) -> some View {
        let game = store.game
        let revisitedBuildings = visitingChapter.flatMap { game.revisitBuildings(in: $0) }
        let chapter = revisitedBuildings == nil ? game.chapter : visitingChapter ?? game.chapter
        let buildings = revisitedBuildings ?? game.buildings
        let isRevisiting = revisitedBuildings != nil
        let done = buildings.reduce(0) { $0 + $1.stage }
        let total = buildings.reduce(0) { $0 + $1.maxStage }
        let art = RestorationVillageArt.scene(chapter: chapter)
        let selectedSite = art?.sites.first(where: { $0.id == selectedBuildingID })
        let walkingSite = dockingGuest == nil ? selectedSite : art?.sites.first(where: { $0.id == Self.dockingGateID })
        let fullSize = CGSize(width: size.width, height: size.height + safeArea.top + safeArea.bottom)
        let rise = art?.isPortrait == true ? min(9, max(0, (740 - fullSize.height) / 8)) : 0
        // Trade top and bottom space without changing the island's scale or its scene coordinates.
        let landscapeInsets = EdgeInsets(top: safeArea.top - rise, leading: safeArea.leading,
                                        bottom: safeArea.bottom + rise, trailing: safeArea.trailing)

        return ZStack {
            if let art {
                RestorationLandscape(art: art, safeArea: landscapeInsets, complete: buildings.allSatisfy(\.isComplete)) { scale in
                    RestorationVillageScene(art: art, buildings: buildings, selectedID: selectedBuildingID,
                                            pulse: buildingPulse, selectBuilding: selectBuilding) {
                        Decorations(items: game.station.wardrobe.ownedItems.filter { $0.kind == .decor }, scale: scale, art: art)
                        Residents(guests: villageResidents(game: game, chapter: chapter), scale: scale,
                                  art: art, reduced: reduced)
                        VillageYuriWalker(store: store, chapter: chapter, portraitRoute: art.portraitRoute,
                                          destination: walkingSite?.entrance, approach: walkingSite?.approach ?? [],
                                          dockingGuest: dockingGuest)
                            .id(chapter)
                    }
                }
                .ignoresSafeArea()
            }
            VStack(spacing: 6) {
                if !isRevisiting {
                    StationHUD(store: store, width: size.width - 2 * Self.horizontalInset, spacing: Self.hudSpacing)
                } else {
                    Button { visitingChapter = nil } label: {
                        Label("현재 마을로", systemImage: "chevron.left")
                    }
                    .buttonStyle(ClayActionStyle(tone: .action, height: 44, surfaceTone: .cream))
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                let showsMarketShortcut = !isRevisiting && chapter > 2
                VillageWarpHeader(name: Self.planets[chapter - 1], done: done, total: total) {
                    showsMap = true
                }
                .padding(.horizontal, showsMarketShortcut ? 52 : 0)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    if showsMarketShortcut {
                        Button { showsPenguinMarket = true } label: {
                            Image(systemName: "building.2.fill")
                                .font(.system(size: 17, weight: .bold))
                        }
                        .buttonStyle(ClayActionStyle(tone: .action, height: 44, surfaceTone: .cream))
                        .frame(width: 44)
                        .accessibilityLabel("펭귄 마켓")
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Self.horizontalInset)
            .padding(.top, 4)

            navigation(width: size.width)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            if let art, let site = selectedSite,
               let building = buildings.first(where: { $0.id == site.id }) {
                let frame = RestorationLandscape<EmptyView>.paintingFrame(in: fullSize, safeArea: landscapeInsets, art: art)
                    .offsetBy(dx: 0, dy: -safeArea.top)
                let transform = CGAffineTransform(a: frame.width / 390, b: 0, c: 0, d: frame.height / 320,
                                                  tx: frame.minX, ty: frame.minY)
                let bounds = site.outline.boundingRect.applying(transform)
                let showAbove = site.center.y > 165
                VillageBubbleLayout(target: bounds, above: showAbove) {
                    buildingCard(building, isRevisiting: isRevisiting)
                    VillageBubbleTail(pointsDown: showAbove)
                        .fill(ToyPlanetSurface.cream)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
        }
        .foregroundStyle(Self.purple)
        .onAppear {
            guard !isRevisiting, selectedBuildingID == nil else { return }
            if game.guidesGate { selectBuilding(Self.dockingGateID) }
            else if game.guidesGreenhouse { selectBuilding(12) }
        }
        .onChange(of: chapter) { selectedBuildingID = nil }
        .preferredColorScheme(.light)
        .allowsHitTesting(notice == nil)
        .accessibilityHidden(notice != nil)
        .overlay {
            if let notice {
                BuildCompleteOverlay(notice: notice) {
                    self.notice = nil
                    dockingGuest = pendingDockingGuest
                    pendingDockingGuest = nil
                    if notice.buildingID == Self.dockingGateID && store.game.guidesGreenhouse {
                        selectBuilding(12)
                    }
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
                        : "5장 번개 레일을 완공하면 이전 행성을 방문할 수 있어요",
                    showsNewRoute: store.game.isLighthouseLit) { target in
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
        .fullScreenCover(isPresented: $showsCatalog) {
            CatalogScreen(store: store)
        }
        .fullScreenCover(isPresented: $showsWardrobe) {
            WardrobeScreen(store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $lightingBuilding) { building in
            LighthouseLightingPopup(game: store.game, building: building, close: { lightingBuilding = nil }, light: {
                lightingBuilding = nil
                build(building)
            })
            .presentationBackground(.clear)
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

    private func navigation(width: CGFloat) -> some View {
        let surface = Capsule()
        return HStack(spacing: 0) {
            ToyPlanetButton(kind: .catalog, tabIconSize: 38) {
                showsCatalog = true
            }
            .accessibilityHint("도감 바로 열기")
            ToyPlanetButton(kind: .shop, tabIconSize: 38) {
                showsShop = true
            }
            ToyPlanetButton(kind: .merge, tabIconSize: 38) {
                dismiss()
            }
            .accessibilityLabel("머지로 돌아가기")
            ToyPlanetButton(kind: .wardrobe, tabIconSize: 38) {
                showsWardrobe = true
            }
            .accessibilityHint("옷장 바로 열기")
        }
        .padding(.horizontal, 15)
        .frame(width: width * 0.86, height: 60)
        .background {
            surface.fill(LinearGradient(
                colors: [Color(red: 1, green: 0.995, blue: 0.975).opacity(reduceTransparency ? 1 : 0.91),
                         Color(red: 1, green: 0.95, blue: 0.89).opacity(reduceTransparency ? 1 : 0.80)],
                startPoint: .top, endPoint: .bottom
            ))
            .overlay {
                surface.strokeBorder(LinearGradient(colors: [.white.opacity(0.90), .white.opacity(0.10), .clear],
                                                    startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .shadow(color: Color(red: 0.37, green: 0.21, blue: 0.42).opacity(0.16), radius: 5, y: 3)
        }
        .padding(.bottom, 12)
    }

    private func selectBuilding(_ id: Int) {
        if id != Self.dockingGateID { dockingGuest = nil }
        focusesBuildingCard = false
        selectedBuildingID = id
        buildingPulse += 1
    }

    private func buildingCard(_ building: Building, isRevisiting: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(building.name)
                        .font(.jua(.subheadline))
                        .accessibilityAddTraits(.isHeader)
                    Text(buildingStatus(building))
                        .font(.caption.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityFocused($focusesBuildingCard)
                Spacer(minLength: 0)
                CloseButton(label: "건물 카드 닫기", size: .compact) { selectedBuildingID = nil }
            }
            if !isRevisiting {
                if let cost = building.cost, building.isUnlocked {
                    if building.requiresLighthouseEmber {
                        Button("등대 점등") { lightingBuilding = building }
                            .font(.jua(.subheadline))
                            .buttonStyle(ClayActionStyle(tone: .action, height: 44))
                    } else {
                        upgradeButton(building, cost: cost)
                    }
                }
                if building.id == penguinMarketID {
                    Button { showsPenguinMarket = true } label: {
                        Label("펭귄 마켓 상세", systemImage: "building.2")
                    }
                    .buttonStyle(ClayActionStyle(tone: .action, height: 44, surfaceTone: .cream))
                }
            }
        }
        .padding(7)
        .background { ClaySurface(radius: 18, tone: .cream) }
        .accessibilityElement(children: .contain)
        .task(id: building.id) { focusesBuildingCard = true }
    }

    private func buildingStatus(_ building: Building) -> String {
        if building.id == Self.dockingGateID && store.game.guidesGate {
            return "첫 수리로 3단계까지 완공해요"
        }
        if building.id == 12 && store.game.guidesGreenhouse {
            return "다음 목표 · 온실을 완성해 가공을 열어요"
        }
        if building.isComplete {
            let unlock = buildingReward(building)
            return unlock.isEmpty ? "완성" : "완성 · \(unlock)"
        }
        if !building.isUnlocked { return "잠김 · 다른 건물을 먼저 고쳐요" }
        return "\(building.stage)단계 → \(building.stage + 1)단계"
    }

    private func buildingReward(_ building: Building) -> String {
        let unlock = VillageSite.unlock(for: building.name)
        let game = store.game
        let pending = (building.id == 21 && game.isRanchPending)
            || (building.id == 35 && game.isMillPending)
            || game.pendingGeneratorChains.contains { $0.generatorUnlockBuildingName == building.name }
        return pending ? "\(unlock) · 보드 빈칸 대기" : unlock
    }

    private struct RepairQuote: Hashable {
        let chapter: Int
        let buildingID: Int
        let stage: Int
        let cost: Int
    }

    private func upgradeButton(_ building: Building, cost: Int) -> some View {
        let shortfall = max(0, cost - store.game.station.credits)
        let needsRoom = building.stage + 1 == building.maxStage
            && store.game.board.emptyCount == 0
            && [ItemChain.sporeFarm, .cargoDock].contains { chain in
                chain.generatorUnlockBuildingName == building.name
                    && !store.game.board.generatorChains.contains(chain)
            }
        let quote = RepairQuote(chapter: store.game.chapter, buildingID: building.id, stage: building.stage, cost: cost)
        let isCurrent = {
            selectedBuildingID == quote.buildingID && store.game.chapter == quote.chapter
                && visitingChapter == nil && notice == nil && lightingBuilding == nil
                && store.cutscene == nil && store.affinityNotice == nil
                && !showsMap && !showsShop && !showsPenguinMarket && !showsCatalog && !showsWardrobe
                && store.game.canBuild(building)
        }
        return VStack(spacing: 3) {
            BoundedClayAction(actionID: quote,
                              style: ClayActionStyle(tone: .action, height: 44,
                                                     insets: EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8),
                                                     disabledTone: .gray),
                              isCurrent: isCurrent) {
                build(building)
            } label: {
                HStack(spacing: 6) {
                    Text("업그레이드").font(.jua(.subheadline))
                    CurrencyAmount(currency: .credits, amount: cost, iconSize: 18)
                        .font(.subheadline.bold())
                }
            }
            .disabled(!store.game.canBuild(building))
            .accessibilityLabel("업그레이드, 금화 \(cost.formatted())")
            .accessibilityValue([
                shortfall > 0 ? "금화 \(shortfall.formatted()) 부족" : "",
                needsRoom ? "생성기를 놓을 보드 빈칸 필요" : ""
            ].filter { !$0.isEmpty }.joined(separator: ", "))

            if building.requiresFinaleDelivery && !store.game.finaleDelivered {
                Text("피날레 주문을 먼저 완료해요")
                    .font(.caption.weight(.semibold))
            }
            if shortfall > 0 {
                Text("금화 \(shortfall.formatted()) 부족")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            if needsRoom {
                Text("생성기를 놓을 보드 빈칸이 필요해요")
                    .font(.caption.weight(.semibold))
            }
        }
    }

    private func build(_ building: Building) {
        let chapter = store.game.chapter
        guard notice == nil, store.build(building) else { return }
        if chapter == 1, building.id == Self.dockingGateID, building.stage == 0 {
            let orders = store.game.station.displayOrders
            let plantOrder = orders.first { $0.item.chain == .hydrofarm }
            pendingDockingGuest = plantOrder?.guest ?? orders.first?.guest
            onFirstDockingRepair(plantOrder?.id)
        }
        let stage = store.game.buildings.first { $0.id == building.id }?.stage ?? building.stage + 1
        let finishes = stage == building.maxStage
        let reward = finishes ? buildingReward(building) : ""
        notice = BuildNotice(chapter: chapter, buildingID: building.id, name: building.name,
                             fromStage: building.stage, stage: stage, maxStage: building.maxStage, unlock: reward.isEmpty ? nil : reward)
    }
}

private struct VillageBubbleLayout: Layout {
    let target: CGRect
    let above: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }

        let inset: CGFloat = 14
        let width = min(238, max(0, bounds.width - 2 * inset))
        let card = subviews[0]
        let pointer = subviews[1]
        let height = card.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let targetX = bounds.minX + target.midX
        let x = min(max(targetX - width / 2, bounds.minX + inset), bounds.maxX - inset - width)
        let top = bounds.minY + 98
        let bottom = max(top + height, bounds.maxY - 82)
        let gap: CGFloat = 12
        let targetY = bounds.minY + (above ? target.minY : target.maxY)
        let y = min(max(above ? targetY - gap - height : targetY + gap, top), bottom - height)
        let pointerX = min(max(targetX, x + 20), x + width - 20)
        let pointerY = above ? y + height - 2 : y - gap + 2

        pointer.place(at: CGPoint(x: pointerX, y: pointerY), anchor: .top,
                      proposal: ProposedViewSize(width: 16, height: gap))
        card.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                   proposal: ProposedViewSize(width: width, height: height))
    }
}

private struct VillageBubbleTail: Shape {
    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        let base = pointsDown ? rect.minY : rect.maxY
        let tip = pointsDown ? rect.maxY : rect.minY
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: base))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: tip),
                              control: CGPoint(x: rect.midX - 1, y: tip))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: base),
                              control: CGPoint(x: rect.midX + 1, y: tip))
            path.closeSubpath()
        }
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
                ClayTitle(title: "펭귄 마켓")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                CloseButton(label: "펭귄 마켓 닫기", size: .compact) { dismiss() }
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
                    .font(.jua(.headline))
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
                            Text("구매").font(.jua(.subheadline))
                            CurrencyAmount(currency: .credits, amount: price, iconSize: 24)
                        }
                    }
                    .buttonStyle(ClayActionStyle(tone: .currencyPrice, height: 56, disabledTone: .gray))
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
            .background { ClaySurface(radius: 20) }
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

// MARK: - 행성 전경과 주민

private func villageResidents(game: MergeGame, chapter: Int) -> [Guest] {
    let movedIn = game.station.residents.filter { $0.chapter <= chapter }
    let local = movedIn.filter { $0.chapter == chapter }
    let ordered = chapter == game.chapter ? local + movedIn.filter { $0.chapter < chapter }.reversed() : local
    return ordered.prefix(6).map(Guest.init(species:))
}

/** 산 마을 장식을 산책로 둘레에 놓는다 (390×320 기준) */
private struct VillageWarpHeader: View {
    let name: String
    let done: Int
    let total: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "map.fill")
                    .font(.system(size: 13, weight: .bold))
                    .accessibilityHidden(true)
                Text(name)
                    .font(.jua(15))
                    .lineLimit(1)
                Text("\(done)/\(total)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit())
                    .fixedSize()
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .heavy))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(ToyPlanetSurface.cream, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.8)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel("워프 지도 열기, \(name), 진행 \(done) / \(total)")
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
    let art: RestorationVillageArt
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
        let route = art.portraitRoute?.map {
            CGPoint(x: $0.x * 390, y: $0.y * 390 / art.aspectRatio)
        } ?? path
        let segment = min(Int(t * Double(route.count - 1)), route.count - 2)
        let local = t * Double(route.count - 1) - Double(segment)
        let a = route[segment], b = route[segment + 1]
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
        "얼음 부두": ("ice-dock", back, "펭글라, 별빛 목장"), "혜성 채굴장": ("comet-mine", left, "혜성 얼음 탱크"),
        "오로라 온천": ("aurora-spa", right, "프로스, 포자 농장"), "얼음 동굴": ("ice-cave", frontLeft, "문양 발견"),
        "보일러실": ("boiler-room", front, "에너지 x2"), "펭귄 마켓": ("penguin-market", frontRight, "생성기 추가 구매"),
        "버섯 착륙장": ("mushroom-pad", back, "무리무리, 화물 도크"), "포자 농장": ("spore-farm", left, "프라이팬"),
        "상단 캠프": ("caravan-camp", right, "꾸물 상단, 선호 보너스"), "할머니의 오두막": ("grandma-hut", frontLeft, "보급 상자 Lv2"),
        "나무 위 숙소": ("treehouse", front, "주민 입주"), "빛버섯 정원": ("glow-garden", frontRight, "별가루 제분소"),
        "구름 부두": ("cloud-pier", back, "옥토 선장"), "화물 도킹베이": ("cargo-bay", left, ""),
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
