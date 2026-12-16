import SwiftUI
import MergeOrbitCore

struct WardrobeScreen: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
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
        Text("옷장")
            .font(.jua(31))
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .overlay(alignment: .trailing) {
                CloseButton(label: "옷장 닫기") { dismiss() }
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

    private func collection(expansion: CGFloat, compact: Bool) -> some View {
        let items = CosmeticCatalog.all.filter { $0.kind == kind }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 6) {
            ForEach(items) { entry in tile(entry, expansion: expansion, compact: compact) }
        }
        .padding(6)
        .padding(.bottom, 4)
        .background { ClaySurface(radius: 20) }
    }

    private func tile(_ entry: CosmeticItem, expansion: CGFloat, compact: Bool) -> some View {
        let current = wardrobe.isEquipped(entry.id)
        let owned = wardrobe.owns(entry.id)
        let selected = item?.id == entry.id
        let locked = !owned && entry.season != nil
        let status = current ? "착용 중" : owned ? "보유" : locked ? "시즌 잠금" : "미보유"
        let artReduction: CGFloat = compact ? 16 : 0
        return Button {
            pending = entry
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .bottom) {
                    ClayArtShadow(width: 44)
                    icon(entry)
                        .frame(height: 80 + expansion * 43 - artReduction)
                        .padding(.bottom, 3)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 80 + expansion * 66 - artReduction, alignment: .bottom)
                .clipped()
                Text(entry.name)
                    .font(.jua(13))
                    .lineLimit(entry.kind == .decor ? 2 : 1, reservesSpace: entry.kind == .decor)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.83)
                Text(status)
                    .font(.jua(11))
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
                    RoundedRectangle(cornerRadius: 15)
                        .fill(.white.opacity(0.54))
                        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Self.accent, lineWidth: 1.5) }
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
        .buttonStyle(ClayPressStyle(depth: 0))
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
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Text("취소")
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background { ClaySurface(radius: 15, tone: .cream) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(ClayPressStyle())
            if let item, !wardrobe.owns(item.id), item.price != nil {
                Button {
                    shopItem = item
                } label: {
                    Label("상점에서 보기", systemImage: "bag")
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background { ClaySurface(radius: 15, tone: .selected) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle())
            } else {
                Button {
                    guard let item, canApply else { return }
                    store.equipCosmetic(item.id)
                    dismiss()
                } label: {
                    Text("적용")
                        .foregroundStyle(canApply ? Self.ink : Self.muted)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background { ClaySurface(radius: 15, tone: canApply ? .mint : .gray, elevation: canApply ? .standard : .low) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle())
                .disabled(!canApply)
            }
        }
        .font(.jua(17))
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
