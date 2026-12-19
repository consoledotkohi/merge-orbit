import SwiftUI
import MergeOrbitCore
import UIKit

struct CatalogScreen: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPresented = false
    @State private var chain: ItemChain
    @State private var detail: Item?
    @State private var mode: Mode = .basic
    @State private var processedMachine: KitchenCatalogMachineFilter = .all
    @State private var processedQuery = ""
    @State private var processedDetail: KitchenCatalogEntry?
    @AccessibilityFocusState private var focusedProcessed: String?
    @AccessibilityFocusState private var detailFocused: Bool
    @AccessibilityFocusState private var focusedItem: Item?

    private var acceptsInput: Bool {
        isPresented && scenePhase == .active && UIApplication.shared.applicationState == .active
    }

    private enum Mode: Hashable { case basic, processed }

    private static let ink = ToyPlanetSurface.ink
    private static let accent = Color(red: 0.60, green: 0.38, blue: 0.72)
    private static let muted = Color(red: 0.40, green: 0.30, blue: 0.44)
    private static let items = ItemChain.catalogChains.flatMap { chain in
        (1...chain.maximumLevel).map { Item(chain: chain, level: $0) }
    }
    private static let starlightEnergy = items.filter { $0.chain == .starlight }
        .map(CatalogRewards.itemEnergy).reduce(CatalogRewards.sectionEnergy, +)
    private static let basicEnergy = items.filter { $0.chain != .starlight }
        .map(CatalogRewards.itemEnergy)
        .reduce(CatalogRewards.completionEnergy + ItemChain.allCases.count * CatalogRewards.sectionEnergy, +)

    init(store: GameStore) {
        self.store = store
        if let selected = store.selected, case .item(let item) = store.game.board[selected] {
            _chain = State(initialValue: item.chain)
        } else {
            _chain = State(initialValue: .miner)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let expansion = min(1, max(0, (geometry.size.height - 634) / 226))
            let target = detail
            let detailOpen = detail != nil || processedDetail != nil
            VStack(spacing: 11 + 5 * expansion) {
                ClayTitle(title: !detailOpen ? "도감" : (processedDetail != nil ? "가공품 상세" : "아이템 상세"),
                          font: .jua(31))
                    .frame(maxWidth: .infinity, minHeight: 51)
                    .accessibilityFocused($detailFocused)
                    .overlay(alignment: .trailing) {
                        CloseButton(label: !detailOpen ? "도감 닫기" : (processedDetail != nil ? "가공품 상세 닫기" : "아이템 상세 닫기")) {
                            close(target)
                        }
                        .id(target?.assetName ?? processedDetail?.id)
                    }
                    .padding(.horizontal, 16)
                catalog(expansion: expansion)
                    .accessibilityHidden(detailOpen)
                    .allowsHitTesting(!detailOpen)
                    .overlay {
                        if let processedDetail {
                            ScrollView {
                                KitchenCatalogDetailView(entry: processedDetail, expansion: expansion,
                                                         acceptsInput: acceptsInput) { close(nil) }
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 12)
                            }
                            .scrollIndicators(.hidden)
                            .background(CollectionDaylight().ignoresSafeArea())
                        } else if let detail {
                            ScrollView {
                                detailContent(detail, expansion: expansion)
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 12)
                            }
                            .scrollIndicators(.hidden)
                            .background(CollectionDaylight().ignoresSafeArea())
                        }
                    }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape) { close(target) }
        }
        .foregroundStyle(Self.ink)
        .background(CollectionDaylight().ignoresSafeArea())
        .preferredColorScheme(.light)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .interactiveDismissDisabled(detail != nil || processedDetail != nil)
        .onAppear { isPresented = true }
        .onDisappear { isPresented = false }
        .onChange(of: detail) { previous, current in
            detailFocused = current != nil
            focusedItem = current == nil ? previous : nil
        }
        .onChange(of: processedDetail) { previous, current in
            detailFocused = current != nil
            focusedProcessed = current == nil ? previous?.id : nil
        }
    }

    private func catalog(expansion: CGFloat) -> some View {
        let discovered = store.game.discovered
        let rewards = store.game.catalogRewards(now: store.now)
        return ScrollView {
            VStack(spacing: 11 + 5 * expansion) {
                modePicker
                if mode == .processed {
                    KitchenCatalogListView(machine: $processedMachine, query: $processedQuery,
                                           acceptsInput: acceptsInput, isDetailOpen: processedDetail != nil,
                                           select: { processedDetail = $0 },
                                           focusedEntry: $focusedProcessed)
                } else {
                summary(discovered: Self.items.count(where: discovered.contains), rewards: rewards)
                categories(expansion: expansion)
                section(discovered, cardHeight: 89 + 17 * expansion)
                HStack(spacing: 4) {
                    bolt
                    Text("완성까지 총 보상").font(.jua(14))
                    Spacer(minLength: 2)
                    Text("기본 \(Self.basicEnergy) · 별빛 \(Self.starlightEnergy)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 5)
                .frame(minHeight: 35)
                .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    /// 기본 도감과 가공품 도감 전환. 두 도감의 발견·보상 상태는 서로 영향을 주지 않는다.
    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach([(Mode.basic, "기본 \(Self.items.count)종"),
                     (Mode.processed, "가공품 \(KitchenCatalogBrowser.entries.count)종")], id: \.0) { option, title in
                ClayTabButton(id: option, selected: mode == option, elevation: .low) {
                    mode = option
                } label: {
                    Text(title).font(.jua(14))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityAddTraits(mode == option ? .isSelected : [])
                .accessibilityIdentifier("catalog-mode-\(option == .basic ? "basic" : "processed")")
            }
        }
        .padding(5)
        .clayTile(radius: 19, fill: .white.opacity(0.29))
    }

    private var bolt: some View {
        EnergyIcon(size: 22)
    }

    private func summary(discovered: Int, rewards: CatalogRewards) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("전체 발견  \(discovered) / \(Self.items.count)")
                    .font(.jua(16))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityIdentifier("catalog-discoveries")
                Spacer(minLength: 0)
                BoundedClayAction(
                    actionID: rewards.pendingTotal,
                    style: ClayActionStyle(tone: .action, height: 44,
                                           insets: EdgeInsets(top: 0, leading: 13, bottom: 0, trailing: 13),
                                           elevation: .low, expands: false)
                ) {
                    if case .claimed(let amount) = store.claimAllCatalogRewards() {
                        AccessibilityNotification.Announcement("도감 보상 에너지 \(amount) 받았어요").post()
                    }
                } label: {
                    RewardClaimLabel(title: rewards.pendingTotal == 0 ? "수령 완료" : "받기",
                                     amount: rewards.pendingTotal == 0 ? nil : rewards.pendingTotal,
                                     spacing: 3, titleFont: .jua(17),
                                     amountFont: .system(size: 17, weight: .heavy, design: .rounded).monospacedDigit()) {
                        bolt
                    }
                }
                .disabled(!rewards.canClaimAll)
                .accessibilityLabel(rewards.pendingTotal == 0
                                    ? "도감 보상 수령 완료"
                                    : "도감 보상 에너지 \(rewards.pendingTotal) 받기")
                .accessibilityIdentifier("catalog-claim")
                .layoutPriority(1)
            }
            if rewards.pendingTotal > rewards.remainingCapacity {
                Text("에너지를 사용해 보상 \(rewards.pendingTotal)개를 받을 공간을 확보해요.")
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .clayTile(radius: 19, fill: .white.opacity(0.57))
    }

    private func categories(expansion: CGFloat) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
            ForEach(ItemChain.catalogChains, id: \.self) { option in
                ClayTabButton(id: option, selected: chain == option, elevation: .low) {
                    chain = option
                } label: {
                    VStack(spacing: 1) {
                        ItemArt(name: Item(chain: option, level: 1).assetName)
                            .frame(width: 35, height: 28 + 5 * expansion)
                            .accessibilityHidden(true)
                        Text(sectionName(option)).font(.jua(14))
                    }
                    .frame(maxWidth: .infinity, minHeight: 46 + 10 * expansion)
                }
                .accessibilityIdentifier("catalog-chain-\(option.rawValue)")
            }
        }
        .padding(5)
        .clayTile(radius: 19, fill: .white.opacity(0.29))
    }

    private func section(_ discovered: Set<Item>, cardHeight: CGFloat) -> some View {
        let items = Self.items.filter { $0.chain == chain }
        let count = items.count(where: discovered.contains)
        let firstRow = chain == .starlight ? 3 : 4
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(chain.generatorName).font(.jua(24)).accessibilityAddTraits(.isHeader)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Text("발견 \(count) / \(items.count)").font(.jua(15))
                    .fixedSize()
            }
            HStack(spacing: 4) {
                ForEach(items, id: \.self) { item in
                    Capsule()
                        .fill(discovered.contains(item) ? Self.accent : Self.ink.opacity(0.12))
                        .frame(height: 4)
                }
            }
            .accessibilityHidden(true)
            GeometryReader { proxy in
                let width = (proxy.size.width - 24) / 4
                VStack(spacing: 8) {
                    stageRow(items.prefix(firstRow), discovered: discovered, width: width, height: cardHeight)
                    stageRow(items.dropFirst(firstRow), discovered: discovered, width: width, height: cardHeight)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 2 * cardHeight + 8)
            Label(chain == .starlight ? "렌즈 공방에서 별빛 아이템을 만들어요" : "같은 아이템을 합쳐 다음 단계를 발견해요",
                  systemImage: "lightbulb")
                .font(.system(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .clayCard(radius: 25, inset: 12)
    }

    private func stageRow(_ items: ArraySlice<Item>, discovered: Set<Item>, width: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.self) { item in
                if discovered.contains(item) {
                    BoundedButton(actionID: item, style: ClayPressStyle(depth: 0), isCurrent: {
                        acceptsInput && detail == nil && chain == item.chain && store.game.discovered.contains(item)
                    }) {
                        detail = item
                    } label: {
                        stageCard(item, known: true, height: height)
                    }
                    .accessibilityLabel("레벨 \(item.level), \(item.name)")
                    .accessibilityFocused($focusedItem, equals: item)
                    .accessibilityIdentifier("catalog-item-\(item.assetName)")
                    .frame(width: width)
                } else {
                    stageCard(item, known: false, height: height)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("레벨 \(item.level), 미발견")
                        .frame(width: width)
                }
            }
        }
    }

    private func stageCard(_ item: Item, known: Bool, height: CGFloat) -> some View {
        VStack(spacing: 3) {
            Text("Lv. \(item.level)").font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Self.muted)
            Group {
                if known {
                    ItemArt(name: item.assetName)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: (height - 44) * 0.34, weight: .semibold))
                        .foregroundStyle(Self.muted)
                }
            }
            .frame(height: height - 44)
            .padding(.horizontal, 4)
            .accessibilityHidden(true)
            Text(known ? item.name : "미발견").font(.jua(14))
                .foregroundStyle(known ? Self.ink : Self.muted)
                .lineLimit(1).minimumScaleFactor(12.0 / 14.0)
                .padding(.horizontal, 2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background {
            let shape = RoundedRectangle(cornerRadius: 13)
            let colors = known
                ? [Color(red: 1, green: 0.98, blue: 0.95), Color(red: 0.97, green: 0.91, blue: 0.86)]
                : [Color(red: 0.95, green: 0.92, blue: 0.92), Color(red: 0.93, green: 0.89, blue: 0.89)]
            shape.fill(.linearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .overlay { shape.strokeBorder(.white.opacity(0.75)) }
        }
        .contentShape(Rectangle())
    }

    private func detailContent(_ item: Item, expansion: CGFloat) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 14) {
                Text("\(sectionName(item.chain)) 계열 · Lv. \(item.level)")
                    .font(.jua(16))
                    .foregroundStyle(Self.muted)
                ItemArt(name: item.assetName)
                    .frame(width: 147 + 55 * expansion, height: 147 + 55 * expansion)
                    .accessibilityHidden(true)
                Text(item.name).font(.jua(32)).accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .clayCard(radius: 24, inset: 14)
            VStack(alignment: .leading, spacing: 5) {
                Text("획득처").font(.jua(18)).accessibilityAddTraits(.isHeader)
                Text(source(item)).font(.system(size: 14, weight: .medium))
                Divider().padding(.vertical, 5)
                Text("다음 단계").font(.jua(18)).accessibilityAddTraits(.isHeader)
                switch nextStep(of: item) {
                case .item(let next):
                    let known = store.game.discovered.contains(next)
                    nextRow(level: next.level, name: known ? next.name : "미발견",
                            art: known ? next.assetName : nil, source: source(next))
                case .kitchen(let next):
                    // 도감에 없는 신규 단계는 공개된 제작법 원화와 이름을 그대로 보여준다.
                    nextRow(level: next.production?.level ?? item.level + 1, name: next.displayName,
                            art: next.artKey, source: "\(item.name) 2개를 합쳐요.")
                case .last:
                    Text("이 계열의 마지막 단계예요.").font(.system(size: 14, weight: .medium))
                }
            }
            .clayCard()
            BoundedClayAction(actionID: item,
                              style: ClayActionStyle(tone: .action, height: 44, surfaceTone: .selected),
                              isCurrent: { acceptsInput && detail == item }) {
                close(item)
            } label: {
                Label("도감으로", systemImage: "chevron.left")
                    .font(.jua(17))
            }
            .keyboardShortcut(.cancelAction)
        }
    }

    private func close(_ target: Item?) {
        guard acceptsInput, detail == target else { return }
        if processedDetail != nil { processedDetail = nil; return }
        if target == nil { dismiss() } else { detail = nil }
    }

    private enum NextStep {
        case item(Item)
        case kitchen(KitchenBoardItem)
        case last
    }

    /// 수경·음료·버섯은 실제 보드 합치기 결과로 도감 밖 단계까지 안내한다.
    private func nextStep(of item: Item) -> NextStep {
        guard item.chain == .hydrofarm || item.chain == .cometTank || item.chain == .sporeFarm else {
            return item.merged.map(NextStep.item) ?? .last
        }
        switch MergeGame.merge(.item(item), .item(item)) {
        case .item(let next)?: return .item(next)
        case .kitchen(let next)?: return .kitchen(next)
        default: return .last
        }
    }

    private func nextRow(level: Int, name: String, art: String?, source: String) -> some View {
        HStack(spacing: 8) {
            Group {
                if let art { ItemArt(name: art) } else { Image(systemName: "lock.fill") }
            }
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Lv. \(level) · \(name)").font(.jua(16))
                Text(source).font(.system(size: 13, weight: .medium))
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// 수경 획득처: 열린 채소·과일 단계 중 같은 둘을 합쳐 이 아이템이 되는 단계(실제 합치기 역방향 조회).
    private static let hydroSources: [Item: ProductionEntry] = {
        var result: [Item: ProductionEntry] = [:]
        for line in HydroFarmStages.lines {
            for entry in HydroFarmStages.entries(line: line, availableArtKeys: HydroFarmStages.bundledArtKeys) {
                guard let cell = Cell(ingredientID: entry.id),
                      case .item(let merged)? = MergeGame.merge(cell, cell),
                      result[merged] == nil else { continue }
                result[merged] = entry
            }
        }
        return result
    }()

    private func source(_ item: Item) -> String {
        if item.chain == .starlight {
            return "렌즈 공방에서 서로 다른 계열의 Lv. \(item.level + 2) 아이템 2개를 융합해요."
        }
        if item.level == 1 { return "\(item.chain.generatorName)에서 얻어요." }
        if item.chain == .hydrofarm, let from = Self.hydroSources[item] {
            // 도감에 있는 미발견 아이템의 이름은 숨기고, 도감 밖 공개 단계(포도 등)는 이름을 보여준다.
            if let legacy = from.legacyItem, !store.game.discovered.contains(legacy) {
                return "이전 단계 아이템 2개를 합쳐요."
            }
            return "\(from.name) 2개를 합쳐요."
        }
        let previous = Item(chain: item.chain, level: item.level - 1)
        if !store.game.discovered.contains(previous) {
            return "이전 단계 아이템 2개를 합쳐요."
        }
        return "\(previous.name) 2개를 합쳐요."
    }

    private func sectionName(_ chain: ItemChain) -> String {
        switch chain {
        case .miner: "광물"
        case .hydrofarm: "수경"
        case .cometTank: "혜성"
        case .sporeFarm: "포자"
        case .cargoDock: "화물"
        case .plasma: "플라즈마"
        case .relic: "유물"
        case .starlight: "별빛"
        }
    }
}
