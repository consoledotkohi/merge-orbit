import SwiftUI
import UIKit
import MergeOrbitCore

struct WardrobeScreen: View {
    let store: GameStore
    var profileSummary = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPresented = false
    @State private var displayedRevision: Int?
    @State private var kind: CosmeticKind = .outfit
    @State private var pending: (item: CosmeticItem, revision: Int)?
    @State private var shopItem: CosmeticItem?
    @State private var shopIsOpen = false
    @State private var shopReturn: ShopReturn?
    @AccessibilityFocusState private var accessibilityFocus: ReturnFocus?
    @FocusState private var keyboardFocus: ReturnFocus?

    private struct TabSelection: Hashable {
        let kind: CosmeticKind
        let revision: Int
    }

    private struct ShopReturn: Hashable {
        let kind: CosmeticKind
        let id: String
        let revision: Int
    }

    private enum ReturnFocus: Hashable {
        case shop, apply, cancel, tile(String)
    }

    private static let muted = Color(red: 0.37, green: 0.28, blue: 0.44)
    private static let accent = Color(red: 0.93, green: 0.59, blue: 0.24)
    private static let mintInk = Color(red: 0.18, green: 0.37, blue: 0.26)

    private static let seasonRewardLocation = "상점 시즌 패스에서 무료 보상을 받으세요."

    private var showsDetail: Bool { kind == .board || kind == .decor }
    private var wardrobe: Wardrobe { store.game.station.wardrobe }

    private var item: CosmeticItem? {
        if let pending, pending.revision == store.restoreRevision, pending.item.kind == kind {
            return CosmeticCatalog.item(pending.item.id) ?? wardrobe.equipped(kind)
        }
        return wardrobe.equipped(kind) ?? CosmeticCatalog.all.first { $0.kind == kind }
    }
    private var canApply: Bool {
        guard let item else { return false }
        return item.kind.isEquippable && wardrobe.owns(item.id) && !wardrobe.isEquipped(item.id)
    }

    private var acceptsInput: Bool {
        isPresented && displayedRevision == store.restoreRevision && scenePhase == .active && UIApplication.shared.applicationState == .active && !shopIsOpen
    }

    private var shopReturnReady: ShopReturn? {
        guard acceptsInput, let shopReturn, shopReturn.revision == store.restoreRevision else { return nil }
        return shopReturn
    }

    private func focusAfterShop(_ route: ShopReturn) -> ReturnFocus {
        guard route.kind == kind else { return .cancel }
        guard let original = CosmeticCatalog.item(route.id), original.kind == kind else {
            return CosmeticCatalog.all.first(where: { $0.kind == kind }).map { .tile($0.id) } ?? .cancel
        }
        guard item?.id == original.id else { return .cancel }
        if !wardrobe.owns(original.id), original.price != nil || canClaimSeasonReward(original) { return .shop }
        return canApply ? .apply : .cancel
    }

    private func canClaimSeasonReward(_ entry: CosmeticItem) -> Bool {
        guard entry.isSeasonReward, !wardrobe.owns(entry.id) else { return false }
        let passes = (store.displayedSeasonPass.map { [$0] } ?? []) + store.game.previousSeasonPasses
        return passes.contains { pass in
            guard pass.season == entry.season else { return false }
            let track = pass.info.freeTrack
            return pass.claimableTiers.contains { track[$0 - 1] == .cosmetic(id: entry.id) }
        }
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
        let revision: Int
    }

    private struct FooterTarget: Hashable {
        enum Action: Hashable { case cancel, apply, shop }

        let action: Action
        let kind: CosmeticKind
        let selection: TileTarget?
        let revision: Int
    }

    private func footerTarget(_ action: FooterTarget.Action) -> FooterTarget {
        FooterTarget(action: action, kind: kind, selection: item.map(tileTarget),
                     revision: store.restoreRevision)
    }

    private func isCurrent(_ target: FooterTarget) -> Bool {
        acceptsInput && target == footerTarget(target.action)
    }

    private func closeWardrobe() {
        isPresented = false
        dismiss()
    }

    var body: some View {
        let revision = store.restoreRevision
        CollectionPopupFrame(surface: { Color.clear }) { width, height in
            let narrow = width < 275
            let stageHeight = max(126, min(width * 0.58, height * 0.36))
            let expansion = min(1, max(0, (height - 560) / 220))
            VStack(spacing: Theme.Spacing.medium) {
                ConsoleModalTitle(title: "옷장", emblem: "clay-wardrobe", closeLabel: "옷장 닫기",
                                  close: { closeIfCurrent(revision) }) { $0 }
                    .id(revision)
                tabs(narrow: narrow)
                if profileSummary {
                    summary
                } else {
                    ScrollViewReader { proxy in
                        ViewThatFits(in: .vertical) {
                            display(width: width, height: stageHeight, expansion: expansion, narrow: narrow)
                                .padding(.bottom, 6)
                                .fixedSize(horizontal: false, vertical: true)
                            if showsDetail && !narrow {
                                display(width: width, height: max(144, min(stageHeight, width * 0.52)),
                                        expansion: expansion, narrow: narrow)
                                    .padding(.bottom, 6)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            ScrollView {
                                display(width: width, height: stageHeight, expansion: expansion, narrow: narrow)
                                    .padding(.bottom, 6)
                            }
                            .scrollIndicators(.hidden)
                        }
                        .task(id: shopReturnReady) { [route = shopReturnReady] in
                            guard !Task.isCancelled, let route, shopReturnReady == route else { return }
                            if case .tile(let id) = focusAfterShop(route) { proxy.scrollTo(id) }
                            await Task.yield()
                            guard !Task.isCancelled, shopReturnReady == route else { return }
                            let target = focusAfterShop(route)
                            accessibilityFocus = target
                            keyboardFocus = target
                            shopReturn = nil
                        }
                    }
                    footer
                }
            }
            .background { fittedPlate }
            .accessibilityElement(children: .contain)
        }
        .accessibilityAction(.escape) { closeIfCurrent(revision) }
        .onKeyPress(.escape) {
            closeIfCurrent(revision)
            return .handled
        }
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .onAppear {
            isPresented = true
            if displayedRevision == nil { displayedRevision = revision }
        }
        .task(id: revision) {
            guard displayedRevision != revision else { return }
            pending = nil
            shopReturn = nil
            keyboardFocus = nil
            accessibilityFocus = nil
            await Task.yield()
            guard !Task.isCancelled, revision == store.restoreRevision else { return }
            displayedRevision = revision
        }
        .onDisappear { isPresented = false }
        .disabled(!acceptsInput)
        .allowsHitTesting(acceptsInput)
        .accessibilityHidden(!acceptsInput)
        .overlay {
            if let displayedRevision, displayedRevision != revision {
                ZStack {
                    ModalBackdrop(dismiss: nil)
                    Text("저장 기록을 복원하는 중…").font(.headline.bold())
                        .foregroundStyle(ToyPlanetPanels.panelInk)
                        .padding(14).background { VillageMoonSurface(gold: true) }
                        .accessibilityAddTraits(.isModal)
                }
            }
        }
        .fullScreenCover(item: $shopItem, onDismiss: { shopIsOpen = false }) { item in
            ShopScreen(store: store, tab: canClaimSeasonReward(item) ? .season : .cosmetic, cosmeticID: item.price == nil ? nil : item.id)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    private var fittedPlate: some View {
        GeometryReader { geometry in
            let inset = Theme.Inset.popupBody
            ConsoleModalPlate()
                .frame(width: geometry.size.width + 2 * inset,
                       height: geometry.size.height + 2 * inset)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func display(width: CGFloat, height: CGFloat, expansion: CGFloat, narrow: Bool) -> some View {
        VStack(spacing: Theme.Spacing.medium) {
            stage(width: width, height: height)
            collection(expansion: expansion, narrow: narrow)
            detail
        }
    }

    private func closeIfCurrent(_ revision: Int) {
        guard acceptsInput, revision == store.restoreRevision else { return }
        closeWardrobe()
    }

    private var summary: some View {
        ViewThatFits(in: .vertical) {
            inventory.fixedSize(horizontal: false, vertical: true)
            ScrollView { inventory }
        }
    }

    private var inventory: some View {
        VStack(spacing: 8) {
            ForEach(CosmeticCatalog.all.filter { $0.kind == kind }) { entry in
                HStack(spacing: 12) {
                    icon(entry).frame(width: 44, height: 44).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.name).font(.headline)
                        Text(wardrobe.isEquipped(entry.id) ? "착용 중" : wardrobe.owns(entry.id)
                             ? (kind == .decor ? "배치됨" : "보유") : "미보유")
                            .font(.footnote.bold())
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func tabs(narrow: Bool) -> some View {
        HStack(spacing: Theme.Spacing.tight) {
            ForEach(profileSummary ? [.outfit, .decor] : CosmeticKind.allCases, id: \.self) { tab in
                let title = profileSummary ? tab.title : switchTitle(tab)
                let target = TabSelection(kind: tab, revision: store.restoreRevision)
                ClayTabButton(id: target, selected: kind == tab, tone: profileSummary ? .violet : .gold,
                              idleTone: .cream, radius: 11) {
                    guard acceptsInput, target.revision == store.restoreRevision, kind != tab else { return }
                    kind = tab
                    pending = nil
                } label: {
                    Text(title)
                        .foregroundStyle(ToyPlanetPanels.panelInk)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: Theme.Touch.tabHeight)
                }
                .accessibilityLabel(title)
            }
        }
        .padding(Theme.Inset.chip)
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: Theme.Radius.tabTrack))
        .overlay { RoundedRectangle(cornerRadius: Theme.Radius.tabTrack).strokeBorder(ToyPlanetSurface.edge) }
    }

    private func switchTitle(_ tab: CosmeticKind) -> String {
        switch tab {
        case .outfit: "유리"
        case .paint: "비보"
        case .board: "보드"
        case .decor: "장식"
        }
    }

    private func stage(width: CGFloat, height: CGFloat) -> some View {
        let locked = item.map { !wardrobe.owns($0.id) && $0.season != nil && !canClaimSeasonReward($0) } ?? false
        let size = max(64, height - 50)
        return VStack(spacing: 6) {
            if let item {
                if locked {
                    Image(decorative: "clay-lock").resizable().scaledToFit().frame(height: size)
                } else if kind == .outfit || kind == .paint {
                    let outfit = kind == .outfit
                    croppedFigure(characterAsset(item.id, starter: outfit ? "outfit-basic" : "paint-basic",
                                                 defaultArt: outfit ? "clay-yuri-default" : "clay-vivo-default"),
                                  width: min(width, size * 1.5), height: size)
                } else if kind == .board {
                    BoardThemePreview(id: item.id).frame(width: size, height: size)
                } else {
                    icon(item).frame(width: size, height: size)
                }
                Text(item.name).font(.headline.bold()).multilineTextAlignment(.center)
            }
        }
        .frame(width: width, height: height)
        .background { VillageMoonHero() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(locked ? "시즌 잠김" : "미리보기")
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
            source = CGSize(width: 300, height: 300)
            crop = CGRect(x: 54, y: 5, width: 192, height: 289)
        case "clay-vivo-default":
            source = CGSize(width: 300, height: 300)
            crop = CGRect(x: 7, y: 11, width: 286, height: 277)
        case _ where name.hasPrefix("paint-"):
            source = CGSize(width: 460, height: 590)
            crop = CGRect(x: 72, y: 222, width: 336, height: 328)
        default:
            source = CGSize(width: 460, height: 590)
            crop = CGRect(x: 65, y: 37, width: 324, height: 462)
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

    private func collection(expansion: CGFloat, narrow: Bool) -> some View {
        let tiles = CosmeticCatalog.all.filter { $0.kind == kind }.map { entry in
            ShelfTile(id: entry.id, content: tile(entry, expansion: expansion, narrow: narrow))
        }
        return Self.shelf(tiles)
            .padding(6)
            .padding(.bottom, 4)
            .background(Color.clear)
    }

    // Read the live wardrobe when creating the cards, before SwiftUI lays out the grid.
    nonisolated private static func shelf<Content: View>(_ tiles: [ShelfTile<Content>]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: Theme.Spacing.compact) {
            ForEach(tiles) { $0.content }
        }
    }

    private func tile(_ entry: CosmeticItem, expansion: CGFloat, narrow: Bool) -> some View {
        let target = tileTarget(entry)
        let current = target.equipped
        let owned = target.owned
        let press = TilePress(target: target, previewID: item?.id, revision: store.restoreRevision)
        let selected = press.previewID == entry.id
        let claimable = canClaimSeasonReward(entry)
        let locked = !owned && entry.season != nil && !claimable
        let artHeight = narrow ? 48 : 62 + expansion * 23
        let status = current ? "착용 중" : owned ? (kind == .decor ? "배치됨" : "보유") : claimable ? "수령 가능" : locked ? "시즌 잠금" : "미보유"
        return BoundedButton(actionID: press, style: ClayPressStyle(depth: 0), isCurrent: {
            acceptsInput && press.revision == store.restoreRevision && kind == target.kind &&
                item?.id == press.previewID && tileTarget(entry) == target
        }) {
            pending = (item: entry, revision: press.revision)
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .bottom) {
                    ClayArtShadow(width: 44)
                    icon(entry)
                        .frame(height: artHeight - (narrow ? 6 : 4))
                        .padding(.bottom, 2)
                }
                .frame(maxWidth: .infinity)
                .frame(height: artHeight, alignment: .bottom)
                .clipped()
                Text(entry.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(11.0 / 13.0)
                statusChip(narrow && claimable ? "상점 수령" : status, current: current, owned: owned)
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background {
                Color.clear.clayTile(radius: 14,
                                     fill: selected ? .yellow.opacity(0.24) : ToyPlanetPanels.lavender,
                                     border: selected ? Self.accent : ToyPlanetSurface.edge,
                                     borderWidth: selected ? 1.5 : 1)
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
        .accessibilityHint(claimable ? Self.seasonRewardLocation : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityFocused($accessibilityFocus, equals: .tile(entry.id))
        .focused($keyboardFocus, equals: .tile(entry.id))
        .id(entry.id)
    }

    private func statusChip(_ status: String, current: Bool, owned: Bool) -> some View {
        let fill = current ? Color(red: 0.77, green: 0.90, blue: 0.86)
            : owned ? Color(red: 1, green: 0.92, blue: 0.75) : Color.white
        let ink = current ? Self.mintInk : owned ? Color(red: 0.39, green: 0.24, blue: 0.12) : Self.muted
        return Text(status)
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(ink)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(fill, in: Capsule())
            .overlay { Capsule().strokeBorder(ink.opacity(0.43), lineWidth: 1) }
    }

    @ViewBuilder
    private func icon(_ entry: CosmeticItem) -> some View {
        if entry.kind == .board {
            BoardThemePreview(id: entry.id)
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
                case .decor: return "보유한 마을 장식은 마을에 자동 배치돼요."
                default: return "적용을 눌러야 착용한 모습이 저장돼요."
                }
            }
            if canClaimSeasonReward(item) { return Self.seasonRewardLocation }
            if item.isSeasonReward { return "시즌 보상으로 열리는 꾸미기예요." }
            if let season = item.season { return "시즌 \(season) 상품이에요." }
            return item.kind == .outfit ? "의상을 획득하면 프로필 초상도 열려요." : "상점에서만 구매할 수 있어요."
        }()
        return HStack(spacing: 9) {
            if let item {
                icon(item).frame(width: 27, height: 28)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item?.name ?? "마을 장식").font(.system(size: 15, weight: .semibold))
                Text(copy).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Self.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, Theme.Inset.small)
        .frame(minHeight: 54)
        .background { ClaySurface(radius: 15, tone: .cream, elevation: .low) }
    }

    private var footer: some View {
        let cancel = footerTarget(.cancel)
        return HStack(spacing: Theme.Spacing.medium) {
            BoundedButton(actionID: cancel, style: ClayPressStyle(shade: 0.05), isCurrent: {
                isCurrent(cancel)
            }, action: closeWardrobe) {
                Text("취소")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ToyPlanetPanels.panelInk)
                    .padding(.horizontal, 4)
                    .frame(minWidth: Theme.Touch.minimum, maxWidth: .infinity, minHeight: 48)
                    .background { VillageMoonSurface() }
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.tile)
                            .strokeBorder(ConsoleModalPlate.metal.opacity(0.65))
                    }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("취소")
            .accessibilityFocused($accessibilityFocus, equals: .cancel)
            .focused($keyboardFocus, equals: .cancel)
            if let item, !wardrobe.owns(item.id), item.price != nil || canClaimSeasonReward(item) {
                let shop = footerTarget(.shop)
                BoundedClayAction(actionID: shop, style: footerStyle(), isCurrent: {
                    isCurrent(shop) && !wardrobe.owns(item.id) && (item.price != nil || canClaimSeasonReward(item))
                }) {
                    accessibilityFocus = nil
                    keyboardFocus = nil
                    shopReturn = ShopReturn(kind: kind, id: item.id, revision: shop.revision)
                    shopIsOpen = true
                    shopItem = item
                } label: {
                    Label("상점에서 보기", systemImage: "bag")
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }
                .accessibilityLabel("상점에서 보기")
                .accessibilityFocused($accessibilityFocus, equals: .shop)
                .focused($keyboardFocus, equals: .shop)
            } else {
                let apply = footerTarget(.apply)
                let equipped = item.map { wardrobe.isEquipped($0.id) } ?? false
                BoundedClayAction(actionID: apply, style: footerStyle(equipped: equipped), isCurrent: {
                    isCurrent(apply) && canApply
                }) {
                    guard let item else { return }
                    store.equipCosmetic(item.id)
                    closeWardrobe()
                } label: {
                    if equipped {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Self.mintInk, .white)
                                .accessibilityHidden(true)
                                .allowsHitTesting(false)
                            Text("착용 중")
                        }
                    } else if let item, !wardrobe.owns(item.id), item.season != nil {
                        Text("시즌 잠김")
                    } else if kind == .decor {
                        Text("배치됨")
                    } else {
                        Text("적용")
                    }
                }
                .disabled(!canApply)
                .overlay {
                    if equipped {
                        RoundedRectangle(cornerRadius: Theme.Radius.tile)
                            .strokeBorder(Color(red: 0.52, green: 0.36, blue: 0.31), lineWidth: 1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(equipped ? "착용 중" : canApply ? "적용" : kind == .decor ? "배치됨" : "시즌 잠김")
                .accessibilityFocused($accessibilityFocus, equals: .apply)
                .focused($keyboardFocus, equals: .apply)
            }
        }
    }

    private func footerStyle(equipped: Bool = false) -> ClayActionStyle {
        var style = VillageMoonSurface.action
        style.height = 48
        style.insets = EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)
        style.labelFont = .system(size: 13, weight: .semibold)
        style.disabledTone = equipped
            ? .custom(top: Color(red: 0.98, green: 0.93, blue: 0.88),
                      bottom: Color(red: 0.89, green: 0.81, blue: 0.78))
            : .gray
        style.disabledLabelColor = equipped ? ConsoleModalPlate.ink : Self.muted
        style.disabledElevation = .low
        return style
    }
}


/// Uses the same four item illustrations in the shelf and the large preview.
struct BoardThemePreview: View {
    let id: String
    private static let artwork = [0: "hydrofarm-2", 4: "MoonR4-plate", 5: "hydrofarm-1", 7: "base-miner"]

    private var palette: (frame: [Color], tile: [Color]) {
        switch id {
        case "board-ice":
            ([Color(red: 0.42, green: 0.85, blue: 0.92), Color(red: 0.33, green: 0.44, blue: 0.75)],
             [.white, Color(red: 0.68, green: 0.92, blue: 1)])
        case "board-mushroom":
            ([Color(red: 0.55, green: 0.77, blue: 0.57), Color(red: 0.34, green: 0.58, blue: 0.52)],
             [Color(red: 1, green: 0.98, blue: 0.85), Color(red: 0.76, green: 0.93, blue: 0.75)])
        default:
            ([Color(red: 0.72, green: 0.64, blue: 0.90), Color(red: 0.51, green: 0.45, blue: 0.71)],
             [Color(red: 1, green: 0.97, blue: 1), Color(red: 0.93, green: 0.89, blue: 1)])
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let gap = side * 0.02
            Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                ForEach(0..<3) { row in
                    GridRow {
                        ForEach(0..<3) { column in
                            RoundedRectangle(cornerRadius: side * 0.06)
                                .fill(LinearGradient(colors: palette.tile, startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay {
                                    if let art = Self.artwork[row * 3 + column] {
                                        Image(decorative: art).resizable().scaledToFit().padding(side * 0.025)
                                    }
                                }
                                .frame(width: side * 0.29, height: side * 0.29)
                        }
                    }
                }
            }
            .frame(width: side, height: side)
            .background(LinearGradient(colors: palette.frame, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: side * 0.15))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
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
