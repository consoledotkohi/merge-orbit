import SwiftUI
import MergeOrbitCore

struct WardrobeScreen: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPresented = false
    @State private var kind: CosmeticKind = .outfit
    @State private var pending: CosmeticItem?
    @State private var shopItem: CosmeticItem?

    private static let ink = ToyPlanetSurface.ink
    private static let muted = Color(red: 0.37, green: 0.28, blue: 0.44)
    private static let accent = Color(red: 0.63, green: 0.21, blue: 0.46)
    private static let mintInk = Color(red: 0.18, green: 0.37, blue: 0.26)

    private var showsDetail: Bool { kind == .board || kind == .decor }
    private var wardrobe: Wardrobe { store.game.station.wardrobe }

    private var item: CosmeticItem? {
        if let candidate = pending, candidate.kind == kind {
            return candidate
        }
        return wardrobe.equipped(kind)
    }
    private var canApply: Bool {
        guard let item else { return false }
        return item.kind.isEquippable && wardrobe.owns(item.id) && !wardrobe.isEquipped(item.id)
    }

    private var acceptsInput: Bool {
        isPresented && scenePhase == .active && shopItem == nil
    }

    private struct TileTarget: Hashable {
        let kind: CosmeticKind
        let id: String
        let owned: Bool
        let equipped: Bool
    }

    private func tileTarget(_ entry: CosmeticItem) -> TileTarget {
        TileTarget(kind: entry.kind, id: entry.id,
                   owned: wardrobe.owns(entry.id), equipped: wardrobe.isEquipped(entry.id))
    }

    private struct TilePress: Hashable {
        let target: TileTarget
        let previewID: String?
    }

    private struct FooterTarget: Hashable {
        enum Action: Hashable { case cancel, apply, shop }

        let action: Action
        let kind: CosmeticKind
        let selection: TileTarget?
    }

    private func footerTarget(_ action: FooterTarget.Action) -> FooterTarget {
        FooterTarget(action: action, kind: kind, selection: item.map(tileTarget))
    }

    private func isCurrent(_ target: FooterTarget) -> Bool {
        acceptsInput && target == footerTarget(target.action)
    }

    private func closeWardrobe() {
        isPresented = false
        dismiss()
    }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, 520)
            let bottomInset = max(0, 16 - geometry.safeAreaInsets.bottom)
            // Match the compact and tall layouts while allowing the stage to shrink on shorter screens.
            let available = geometry.size.height - bottomInset
            let expansion = min(1, max(0, (available - 631) / 227))
            let spacing = 12 + expansion * 12
            let stageWidth = width - 32
            let stageHeight = max(150, stageWidth * 1011 / 1556 + 28 + expansion * 64 + min(0, available - 631))
            VStack(spacing: spacing) {
                header
                TabPills(tabs: CosmeticKind.allCases.map { ($0, $0 == .paint ? "비보 도색" : $0.title) },
                         selection: $kind)
                    .onChange(of: kind) { _, _ in pending = nil }
                ViewThatFits(in: .vertical) {
                    display(width: stageWidth, height: stageHeight, expansion: expansion)
                    if showsDetail {
                        display(width: stageWidth, height: max(150, stageHeight - 60),
                                expansion: expansion, compact: true)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ScrollView {
                        display(width: stageWidth, height: stageHeight, expansion: expansion)
                            .padding(.bottom, 6)
                    }
                    .scrollIndicators(.hidden)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                footer
            }
            .padding(.horizontal, 16)
            .padding(.bottom, bottomInset)
            .frame(width: width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background {
            CollectionDaylight()
                .ignoresSafeArea()
        }
        .foregroundStyle(Self.ink)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .preferredColorScheme(.light)
        .onAppear { isPresented = true }
        .onDisappear { isPresented = false }
        .fullScreenCover(item: $shopItem) { item in
            ShopScreen(store: store, tab: .cosmetic, cosmeticID: item.id)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    private func display(width: CGFloat, height: CGFloat, expansion: CGFloat, compact: Bool = false) -> some View {
        VStack(spacing: compact ? 8 + expansion * 8 : 12 + expansion * 12) {
            stage(width: width, height: height)
            collection(expansion: expansion, compact: compact)
            if showsDetail {
                detail
            }
        }
    }

    private var header: some View {
        ClayTitle(title: "옷장", font: .jua(31))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .overlay(alignment: .trailing) {
                CloseButton(label: "옷장 닫기", boundsPointerInput: true) {
                    guard acceptsInput else { return }
                    closeWardrobe()
                }
            }
    }

    private func stage(width: CGFloat, height: CGFloat) -> some View {
        let yuri = kind == .outfit ? item?.id : wardrobe.equipped(.outfit)?.id
        let bibo = kind == .paint ? item?.id : wardrobe.equipped(.paint)?.id
        let yuriHeight = height * 0.72
        let biboHeight = height * 0.40
        return ZStack {
            Image(decorative: "wardrobe-fitting-room")
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()
            ClayArtShadow(width: width * 0.25)
                .position(x: width * 0.37, y: height * 0.821)
            ClayArtShadow(width: width * 0.16)
                .position(x: width * 0.70, y: height * 0.824)
            croppedFigure(characterAsset(yuri, starter: "outfit-basic", defaultArt: "clay-yuri-default"),
                          width: width * 0.52, height: yuriHeight)
                .position(x: width * 0.37, y: height * 0.82 - yuriHeight / 2)
            croppedFigure(characterAsset(bibo, starter: "paint-basic", defaultArt: "clay-vivo-default"),
                          width: width * 0.35, height: biboHeight)
                .position(x: width * 0.70, y: height * 0.76 - biboHeight / 2)

            if let item, kind == .board || kind == .decor {
                icon(item).frame(width: 50, height: 50)
                    .padding(8)
                    .background { ClaySurface(radius: 15, tone: .cream, elevation: .low) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(10)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 23))
        .overlay { RoundedRectangle(cornerRadius: 23).strokeBorder(.white.opacity(0.78), lineWidth: 1) }
        .background { ClaySurface(radius: 23, tone: .violet) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("유리와 비보 미리보기")
        .accessibilityValue(item?.name ?? "")
    }

    private func characterAsset(_ id: String?, starter: String, defaultArt: String) -> String {
        guard let id, id != starter else { return defaultArt }
        return id
    }

    private func croppedFigure(_ name: String, width: CGFloat, height: CGFloat) -> some View {
        // Art bounds measured in the source illustrations' coordinate space.
        let source: CGSize
        let crop: CGRect
        switch name {
        case "clay-yuri-default":
            source = CGSize(width: 460, height: 460)
            crop = CGRect(x: 78, y: 18, width: 304, height: 424)
        case "clay-vivo-default":
            source = CGSize(width: 300, height: 300)
            crop = CGRect(x: 12, y: 16, width: 276, height: 267)
        case _ where name.hasPrefix("paint-"):
            source = CGSize(width: 460, height: 590)
            crop = CGRect(x: 78, y: 228, width: 324, height: 316)
        default:
            source = CGSize(width: 460, height: 590)
            crop = CGRect(x: 54, y: 44, width: 352, height: 448)
        }

        let scale = min(width / crop.width, height / crop.height)
        return Image(decorative: name)
            .resizable()
            .frame(width: source.width * scale, height: source.height * scale)
            .offset(x: (source.width / 2 - crop.midX) * scale,
                    y: (source.height / 2 - crop.midY) * scale)
            .frame(width: crop.width * scale, height: crop.height * scale)
            .clipped()
            .frame(width: width, height: height, alignment: .bottom)
    }

    private struct ShelfTile<Content: View>: Identifiable {
        let id: String
        let content: Content
    }

    private func collection(expansion: CGFloat, compact: Bool) -> some View {
        let tiles = CosmeticCatalog.all.filter { $0.kind == kind }.map { entry in
            ShelfTile(id: entry.id, content: tile(entry, expansion: expansion, compact: compact))
        }
        return Self.shelf(tiles)
            .padding(6)
            .padding(.bottom, 4)
            .background { ClaySurface(radius: 20) }
    }

    // Read the live wardrobe when creating the cards, before SwiftUI lays out the grid.
    nonisolated private static func shelf<Content: View>(_ tiles: [ShelfTile<Content>]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 6) {
            ForEach(tiles) { $0.content }
        }
    }

    private func tile(_ entry: CosmeticItem, expansion: CGFloat, compact: Bool) -> some View {
        let target = tileTarget(entry)
        let current = target.equipped
        let owned = target.owned
        let press = TilePress(target: target, previewID: item?.id)
        let selected = press.previewID == entry.id
        let locked = !owned && entry.season != nil
        let status = current ? "착용 중" : owned ? "보유" : locked ? "시즌 잠금" : "미보유"
        let artReduction: CGFloat = compact ? 16 : 0
        return BoundedButton(actionID: press, style: ClayPressStyle(depth: 0), isCurrent: {
            acceptsInput && kind == target.kind && item?.id == press.previewID && tileTarget(entry) == target
        }) {
            pending = entry
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .bottom) {
                    ClayArtShadow(width: 44)
                    icon(entry)
                        .frame(height: 80 + expansion * 43 - artReduction)
                        .padding(.bottom, 2)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 80 + expansion * 66 - artReduction, alignment: .bottom)
                .clipped()
                Text(entry.name)
                    .font(.jua(13))
                    .lineLimit(entry.kind == .decor ? 2 : 1, reservesSpace: entry.kind == .decor)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(12.0 / 13.0)
                Text(status)
                    .font(.jua(12))
                    .lineLimit(1)
                    .foregroundStyle(current || owned ? Self.mintInk : Self.muted)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(current || owned ? Color(red: 0.85, green: 0.94, blue: 0.85) : .white.opacity(0.75),
                                in: Capsule())
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 7 + expansion * 9)
            .frame(maxWidth: .infinity)
            .background {
                if selected {
                    Color.clear.clayTile(radius: 15, fill: .white.opacity(0.54),
                                         border: Self.accent, borderWidth: 1.5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if current || locked {
                    if current {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Self.mintInk, .white)
                            .padding(5)
                    } else {
                        Image(decorative: "clay-lock").resizable().scaledToFit()
                            .frame(width: 15, height: 15).padding(5)
                    }
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityLabel("\(entry.name), \(status)")
        .accessibilityHint(entry.isSeasonReward && !owned ? "시즌 패스로 획득할 수 있어요." : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func icon(_ entry: CosmeticItem) -> some View {
        if entry.kind == .board {
            let colors = entry.boardColors
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                ForEach(0..<3) { row in
                    GridRow {
                        ForEach(0..<3) { col in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(colors[(row + col) % colors.count]).frame(width: 11, height: 11)
                        }
                    }
                }
            }
        } else {
            let filename: String = switch entry.id {
            case "outfit-basic": "clay-yuri-default"
            case "paint-basic": "clay-vivo-default"
            case "decor-lantern": "clay-lantern"
            case "decor-pot": "clay-pot"
            case "decor-flag": "clay-flag"
            case "decor-picnic": "clay-picnic"
            default: entry.id + "-thumb"
            }
            Image(decorative: filename).resizable().scaledToFit()
        }
    }

    private var detail: some View {
        let copy: String = {
            guard let item else { return "보유한 마을 장식은 마을에 자동 배치돼요." }
            if wardrobe.owns(item.id) {
                switch item.kind {
                case .outfit: return "의상을 획득하면 프로필 초상도 열려요."
                case .decor: return "보유한 마을 장식은 마을에 자동 배치돼요."
                default: return wardrobe.isEquipped(item.id) ? "현재 사용 중이에요." : "적용하면 게임에 반영돼요."
                }
            }
            if item.isSeasonReward { return "시즌 패스로 획득할 수 있어요." }
            if let season = item.season { return "시즌 \(season) 상품이에요." }
            return item.kind == .outfit ? "의상을 획득하면 프로필 초상도 열려요." : "상점에서만 구매할 수 있어요."
        }()
        return HStack(spacing: 9) {
            if let item {
                icon(item).frame(width: 27, height: 28)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item?.name ?? "마을 장식").font(.jua(16))
                Text(copy).font(.system(size: 12, weight: .medium)).foregroundStyle(Self.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .background { ClaySurface(radius: 15, tone: .cream, elevation: .low) }
    }

    private var footer: some View {
        let cancel = footerTarget(.cancel)
        return HStack(spacing: 10) {
            BoundedClayAction(actionID: cancel, style: footerStyle(.cream), isCurrent: {
                isCurrent(cancel)
            }, action: closeWardrobe) {
                Text("취소")
            }
            if let item, !wardrobe.owns(item.id), item.price != nil {
                let shop = footerTarget(.shop)
                BoundedClayAction(actionID: shop, style: footerStyle(.selected), isCurrent: {
                    isCurrent(shop) && !wardrobe.owns(item.id) && item.price != nil
                }) {
                    shopItem = item
                } label: {
                    Label("상점에서 보기", systemImage: "bag")
                }
            } else {
                let apply = footerTarget(.apply)
                BoundedClayAction(actionID: apply, style: footerStyle(.mint), isCurrent: {
                    isCurrent(apply) && canApply
                }) {
                    guard let item else { return }
                    store.equipCosmetic(item.id)
                    closeWardrobe()
                } label: {
                    Text("적용")
                }
                .disabled(!canApply)
            }
        }
    }

    private func footerStyle(_ tone: ClaySurface.Tone) -> ClayActionStyle {
        ClayActionStyle(tone: .action, radius: 15,
                        insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0),
                        surfaceTone: tone, disabledTone: .gray, labelFont: .jua(17),
                        labelColor: Self.ink, disabledLabelColor: Self.muted, disabledElevation: .low)
    }
}

struct CollectionDaylight: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.78, green: 0.68, blue: 0.93),
                                    Color(red: 0.96, green: 0.84, blue: 0.93),
                                    Color(red: 1, green: 0.93, blue: 0.86)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 1, green: 0.90, blue: 0.76).opacity(0.76), .clear],
                           center: .init(x: 0.19, y: 0.35), startRadius: 0, endRadius: 270)
            RadialGradient(colors: [Color(red: 0.91, green: 0.78, blue: 0.98).opacity(0.62), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 240)
        }
        .accessibilityHidden(true)
    }
}
