import SwiftUI
import MergeOrbitCore
import UIKit

struct CatalogPendingDot: View {
    var body: some View {
        Circle()
            .fill(
                LinearGradient(stops: [
                    .init(color: Color(red: 1, green: 124 / 255, blue: 112 / 255), location: 0),
                    .init(color: Color(red: 239 / 255, green: 64 / 255, blue: 81 / 255), location: 0.49),
                    .init(color: Color(red: 186 / 255, green: 35 / 255, blue: 60 / 255), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            )
            .overlay {
                Circle().strokeBorder(Color(red: 1, green: 243 / 255, blue: 223 / 255), lineWidth: 0.8)
            }
            .overlay {
                Ellipse()
                    .fill(Color(red: 1, green: 239 / 255, blue: 220 / 255).opacity(0.90))
                    .frame(width: 3.05, height: 1.55)
                    .rotationEffect(.degrees(-21))
                    .offset(x: -1.3, y: -2.75)
            }
            .frame(width: 10, height: 10)
            .shadow(color: Color(red: 99 / 255, green: 32 / 255, blue: 52 / 255).opacity(0.31),
                    radius: 1, y: 0.65)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct CatalogScreen: View {
    let store: GameStore
    var onNormalClose: (() -> Void)? = nil

    private enum Category: String, CaseIterable {
        case all = "전체", material = "재료", crafted = "가공품"

        func includes(_ item: CatalogDiscovery) -> Bool {
            let crafted = ProcessedItem(rawValue: item.id) != nil || item.id.hasPrefix("dish-")
            return self == .all || (self == .crafted) == crafted
        }
    }
    @State private var category = Category.all

    private struct Session: Equatable {
        let id = UUID()
        let revision: Int
    }

    private struct ScrollRequest: Equatable {
        let id = UUID()
        let target: String
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: String?
    @State private var systemAccessibilitySize: DynamicTypeSize?
    @State private var session: Session?
    @State private var selected: String?
    @State private var scrollRequest: ScrollRequest?
    @State private var claimAvailableAfter: ContinuousClock.Instant?
    @State private var claimMessage: String?

    private static let titleID = "catalog-title"
    private var presented: Bool { session != nil }
    private var sessionRevision: Int? { session?.revision }

    private var catalogTypeSize: DynamicTypeSize { systemAccessibilitySize ?? typeSize }

    @State private var stack: [CatalogDiscovery] = []
    @State private var returnID: String?
    @State private var freshID: String?
    @State private var positions: [Category: String] = [:]

    private struct Shelf: Identifiable {
        let id: String
        let items: [CatalogDiscovery]
    }

    nonisolated private static func group(_ item: CatalogDiscovery) -> String {
        if let entry = ProductionCatalog.entry(id: item.id) { return entry.line.lineName }
        if let legacy = item.legacy { return legacy.chain.generatorName }
        if let machine = ProcessedItem(rawValue: item.id)?.machine ?? ProcessingMachine.kitchenMachine(for: item.id) { return machine.displayName }
        return "변환 재료"
    }

    private static let shelves: [Shelf] = {
        let groups = Dictionary(grouping: CatalogDiscovery.entries, by: group)
        var seen = Set<String>()
        return CatalogDiscovery.entries.compactMap { item in
            let key = group(item)
            guard seen.insert(key).inserted, let entries = groups[key] else { return nil }
            return Shelf(id: key, items: entries)
        }
    }()

    var body: some View {
        let visibleSession = session
        let revision = store.restoreRevision
        let book = store.game.catalogCollection
        let ids = book.items.filter(category.includes).map(\.id) + [CatalogRewardOffer.completionID]
        let large = catalogTypeSize.isAccessibilitySize
        ZStack {
            AccountPalette.dim.ignoresSafeArea()
            // Keep the live scroll view in place while details own input and accessibility.
            VStack(spacing: 0) {
                CatalogSlot(visible: stack.isEmpty) {
                    AccountHeading(title: "도감") { close(visibleSession) }
                        .overlay(alignment: .leading) {
                            if !large {
                                Text("✦ · ✧").font(.system(size: 23, weight: .heavy))
                                    .foregroundStyle(.white).shadow(color: AccountPalette.violet.opacity(0.35), radius: 2, y: 2)
                                    .padding(.leading, 26).accessibilityHidden(true).allowsHitTesting(false)
                            }
                        }
                }
                VStack(spacing: 9) {
                    CatalogSlot(visible: stack.isEmpty) {
                        VStack(spacing: 9) {
                            HStack(spacing: 6) {
                                Image(decorative: "toy-planet-hud-star").resizable().scaledToFit().frame(width: 28, height: 28)
                                Text("수집 \(book.items.count) / \(CatalogDiscovery.entries.count)")
                                    .font(.body.weight(.black)).monospacedDigit()
                            }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("전체 \(CatalogDiscovery.entries.count)종 중 \(book.items.count)종 발견")
                                .accessibilityFocused($focus, equals: Self.titleID)
                            tabs(book)
                        }
                    }
                    list(book: book, columns: large ? 1 : 4, visibleSession: visibleSession)
                    CatalogSlot(visible: stack.isEmpty) {
                        footer(book: book, orderedIDs: ids)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 9).padding(.bottom, 18)
            }
            .frame(maxHeight: 820)
            .accountPaper()
            .opacity(stack.isEmpty ? 1 : 0)
            .disabled(!stack.isEmpty)
            .allowsHitTesting(stack.isEmpty)
            .accessibilityElement(children: .contain)
            .accessibilityHidden(!stack.isEmpty)
            if let item = stack.last {
                AccountPanel(title: item.name, close: closeDetail) {
                    detail(item, book: book)
                }
                .id(item.id)
                .overlay(alignment: .topLeading) {
                    BoundedButton(actionID: item.id, style: ClayPressStyle(), requiresSingleContact: true,
                                  shieldsRepeat: true, action: back) {
                        Image(systemName: "chevron.left").font(.headline.bold())
                            .frame(width: 44, height: 44).accountSurface(.plain)
                    }
                    .foregroundStyle(AccountPalette.ink)
                    .accessibilityLabel("뒤로")
                    .padding(.top, 21).padding(.leading, 22)
                }
                .padding(.top, -9)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .presentationBackground(.clear)
        .dynamicTypeSize(catalogTypeSize)
        .onAppear {
            updateAccessibilityTextSize()
            guard !presented, revision == store.restoreRevision else { return }
            session = Session(revision: revision)
            selected = ids.first(where: { book.offers[$0] != nil })
            freshID = store.discoveryNotice?.id
            focus = Self.titleID
        }
        .onReceive(NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)) { _ in
            updateAccessibilityTextSize()
        }
        .accessibilityAction(.escape) { if stack.isEmpty { close(visibleSession) } else { back() } }
        .onKeyPress(.escape) {
            if stack.isEmpty { close(visibleSession) } else { back() }
            return .handled
        }
        .onChange(of: store.restoreRevision) {
            invalidateSession()
            dismiss()
        }
        .onDisappear(perform: invalidateSession)
    }

    private func updateAccessibilityTextSize() {
        systemAccessibilitySize = DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory)
    }

    private func tabs(_ book: CatalogCollection) -> some View {
        let background = Color(red: 0.91, green: 0.88, blue: 0.97)
        return HStack(spacing: 0) {
            ForEach(Category.allCases, id: \.self) { tab in
                let pending = tab != .all && book.items.contains { tab.includes($0) && book.offers[$0.id] != nil }
                Button {
                    guard presented, stack.isEmpty, tab != category else { return }
                    category = tab
                    scrollRequest = nil
                    claimMessage = nil
                    selected = book.items.first { tab.includes($0) && book.offers[$0.id] != nil }?.id
                    if selected == nil && book.offers[CatalogRewardOffer.completionID] != nil {
                        selected = CatalogRewardOffer.completionID
                    }
                } label: {
                    Text(tab.rawValue).font(.body.weight(.black))
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(category == tab ? .white : AccountPalette.ink)
                        .background {
                            if category == tab {
                                RoundedRectangle(cornerRadius: 13)
                                    .fill(LinearGradient(colors: [Color(red: 0.65, green: 0.55, blue: 0.91),
                                                                  Color(red: 0.47, green: 0.35, blue: 0.76)],
                                                         startPoint: .top, endPoint: .bottom))
                                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.3), lineWidth: 1))
                                    .shadow(color: Color(red: 0.39, green: 0.28, blue: 0.62), radius: 0, y: 2)
                            } else {
                                RoundedRectangle(cornerRadius: 13).fill(background)
                            }
                        }
                        .overlay(alignment: .topTrailing) { if pending { CatalogPendingDot().padding(3) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityValue(pending ? "받을 보상 있음" : "")
                .accessibilityAddTraits(category == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .background(background, in: RoundedRectangle(cornerRadius: 15))
    }

    private func list(book: CatalogCollection, columns: Int, visibleSession: Session?) -> some View {
        let found = Set(book.items.map(\.id))
        let shelves = Self.shelves.filter { $0.items.first.map(category.includes) == true }
        let request = scrollRequest
        let tab = category
        let position = Binding<String?>(get: { positions[tab] }, set: { if let id = $0 { positions[tab] = id } })
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 11) {
                    if book.offers[CatalogRewardOffer.completionID] != nil || selected == CatalogRewardOffer.completionID {
                        HStack {
                            EnergyIcon(size: 36)
                            Text("총완성 보상 · 보유 에너지 \(HUDBalanceFormat.energy(store.game.energy.current))")
                        }
                        .accountTile()
                        .id(CatalogRewardOffer.completionID)
                    }
                    ForEach(shelves) { shelf in
                        let count = shelf.items.filter { found.contains($0.id) }.count
                        let hidden = count == 0 && shelf.items.allSatisfy { locked($0) }
                        groupLabel(hidden ? "잠긴 기기" : shelf.id, count: hidden ? "" : "\(count) / \(shelf.items.count)")
                            .id(shelf.id)
                        ForEach(strideRows(shelf.items, columns), id: \.first?.id) { row in
                            CatalogTileRow(columns: columns) {
                                ForEach(row) { entry in
                                    if found.contains(entry.id) {
                                        tile(entry, pending: book.offers[entry.id] != nil)
                                    } else {
                                        unknown(locked: locked(entry))
                                    }
                                }
                            }
                            .id(row.first?.id ?? "")
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 4)
            }
            .scrollPosition(id: position)
            .id(tab)
            .scrollBounceBehavior(.basedOnSize)
            .task(id: request) {
                guard let request, canMove(request, in: visibleSession) else { return }
                await Task.yield()
                guard canMove(request, in: visibleSession) else { return }
                let row = shelves.first(where: { $0.items.contains { $0.id == request.target } }).flatMap { shelf in
                    shelf.items.firstIndex { $0.id == request.target }.map { shelf.items[$0 / columns * columns].id }
                }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    reader.scrollTo(row ?? request.target, anchor: .center)
                }
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(180)) }
                guard canMove(request, in: visibleSession), stack.isEmpty else { return }
                focus = request.target
            }
        }
    }

    private func strideRows(_ entries: [CatalogDiscovery], _ columns: Int) -> [ArraySlice<CatalogDiscovery>] {
        stride(from: 0, to: entries.count, by: columns).map { entries[$0..<min($0 + columns, entries.count)] }
    }

    private func groupLabel(_ title: String, count: String = "") -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(count).monospacedDigit()
        }
        .font(.subheadline.weight(.heavy)).foregroundStyle(Color(red: 0.23, green: 0.33, blue: 0.48))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Color(red: 0.88, green: 0.92, blue: 1), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func locked(_ entry: CatalogDiscovery) -> Bool {
        if let item = ProcessedItem(rawValue: entry.id) { return !store.game.isProcessingUnlocked(item) }
        return entry.id.hasPrefix("dish-") && !store.game.isKitchenProcessingUnlocked(entry.id)
    }

    private func unknown(locked: Bool) -> some View {
        let name = locked ? "잠김" : "미발견"
        return face(name, art: nil, selected: false, locked: locked)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(locked ? "기기 잠김" : name)
            .allowsHitTesting(false)
    }

    @ViewBuilder private func tile(_ item: CatalogDiscovery, pending: Bool = false, path: Bool = false) -> some View {
        let current = path ? stack.last?.id == item.id : selected == item.id
        let fresh = !path && freshID == item.id
        let label = face(item.name, art: item.artKey, selected: current)
            .overlay(alignment: .topLeading) {
                if fresh {
                    Text("새로").font(.caption2.bold()).padding(3)
                        .background(AccountPalette.cream, in: Capsule())
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) { if pending { CatalogPendingDot().padding(3) } }
        if path && stack.contains(item) {
            label.accessibilityLabel(item.name).accessibilityAddTraits(current ? .isSelected : [])
        } else {
            BoundedButton(actionID: item.id, style: ClayPressStyle(), isCurrent: {
                presented && sessionRevision == store.restoreRevision && scenePhase == .active && path == !stack.isEmpty
            }, requiresSingleContact: true, shieldsRepeat: true) {
                guard !stack.contains(item) else { return }
                scrollRequest = nil
                if !path {
                    returnID = item.id
                    if fresh { freshID = nil }
                    if pending { selected = item.id; claimMessage = nil }
                }
                focus = nil
                stack.append(item)
            } label: { label }
            .accessibilityLabel(fresh ? item.name + ", 새 발견" : item.name)
            .accessibilityValue(path ? "" : pending ? "받을 보상 있음" : "보상 받음")
            .accessibilityAddTraits(current ? .isSelected : [])
            .accessibilityFocused($focus, equals: path ? "path-" + item.id : item.id)
        }
    }

    private func face(_ name: String, art: String?, selected: Bool, locked: Bool = false) -> some View {
        let large = catalogTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 4))
        let shape = RoundedRectangle(cornerRadius: 13)
        return layout {
            Group {
                if let art { ItemArt(name: art) }
                else if locked { Image(systemName: "lock.fill").font(.largeTitle.weight(.heavy)).foregroundStyle(Color(red: 0.59, green: 0.54, blue: 0.72)) }
                else { Image(systemName: "questionmark").font(.largeTitle.weight(.black)).foregroundStyle(Color(red: 0.56, green: 0.51, blue: 0.69)) }
            }
            .frame(width: large ? 46 : nil, height: large ? 46 : 54)
            .accessibilityHidden(true)
            Text(name).font(.footnote.weight(.heavy)).tracking(-0.4).multilineTextAlignment(.center)
                .frame(minHeight: large ? 0 : 32)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 8).padding(.horizontal, 3)
        .frame(maxWidth: .infinity, minHeight: large ? 58 : 102, maxHeight: .infinity)
        .background(selected ? Color.mint.opacity(0.17) : art == nil ? Color(red: 0.91, green: 0.89, blue: 0.96) : .white.opacity(0.8), in: shape)
        .overlay(shape.strokeBorder(AccountPalette.violet.opacity(selected ? 1 : 0.18), lineWidth: selected ? 3 : 1.5))
        .shadow(color: AccountPalette.violet.opacity(art == nil ? 0.12 : 0.28), radius: 1, y: 2)
        .contentShape(shape)
    }

    private func closeDetail() {
        guard !stack.isEmpty else { return }
        stack.removeAll()
        focus = returnID
        returnID = nil
    }

    private func back() {
        guard stack.count > 1 else { closeDetail(); return }
        let previous = stack.removeLast()
        focus = "path-" + previous.id
    }

    private func route(_ entry: CatalogDiscovery, book: CatalogCollection) -> String {
        let found = Set(book.items.map(\.id))
        if let line = ProductionCatalog.entry(id: entry.id) {
            let previous = line.line.rawValue + "-" + String(line.level - 1)
            let source = found.contains(previous) ? ProductionCatalog.entry(id: previous)?.name : nil
            return line.line.generatorName + " · " + line.line.lineName + " \(line.level)단계"
                + (line.level > 1 ? "\n" + (source ?? "이전 단계 아이템") + " 2개를 합쳐요" : "")
        }
        if let item = entry.legacy { return "\(item.chain.generatorName) · \(item.level)단계" }
        if let item = ProcessedItem(rawValue: entry.id) {
            guard store.game.isProcessingUnlocked(item) else { return "제작 기기 잠김" }
            return item.machine.displayName + " · " + item.ingredients.map { ingredient in
                book.items.first { $0.legacy == ingredient }?.name ?? "미발견 재료"
            }.joined(separator: " + ")
        }
        if let machine = ProcessingMachine.kitchenMachine(for: entry.id) {
            guard let inputs = store.game.processingIngredients(for: entry.id) else { return "제작 기기 잠김" }
            return machine.displayName + " · " + inputs.map { input in
                let name: String?
                switch input {
                case .item(let item): name = book.items.first { $0.legacy == item }?.name
                case .kitchen(let item): name = found.contains(item.id) ? item.displayName : nil
                case .converted(let item): name = found.contains(item.rawValue) ? item.displayName : nil
                case .processed(let item): name = found.contains(item.rawValue) ? item.displayName : nil
                default: name = nil
                }
                return name ?? "미발견 재료"
            }.joined(separator: " + ")
        }
        if let converted = ConvertedIngredient(rawValue: entry.id) {
            return ConvertedIngredient.allCases.contains { $0.merged == converted } ? "같은 재료 2개 합성" : "재료를 두 번 터치"
        }
        return "변환 재료"
    }

    private func inputs(_ entry: CatalogDiscovery, book: CatalogCollection) -> [CatalogDiscovery?] {
        if let converted = ConvertedIngredient(rawValue: entry.id) {
            if let previous = ConvertedIngredient.allCases.first(where: { $0.merged == converted }) {
                let found = book.items.first { $0.id == previous.rawValue }
                return [found, found]
            }
            return [book.items.first { IngredientConversion.doubleTouch(assetName: $0.artKey) == converted }]
        }
        let ingredients: [Cell]
        if let item = ProcessedItem(rawValue: entry.id) {
            guard store.game.isProcessingUnlocked(item) else { return [] }
            ingredients = item.ingredients.map(Cell.item)
        } else {
            ingredients = store.game.processingIngredients(for: entry.id) ?? []
        }
        return ingredients.map { cell in
            switch cell {
            case .item(let item): book.items.first { $0.legacy == item }
            case .kitchen(let item): book.items.first { $0.id == item.id }
            case .converted(let item): book.items.first { $0.id == item.rawValue }
            case .processed(let item): book.items.first { $0.id == item.rawValue }
            default: nil
            }
        }
    }

    private func detail(_ item: CatalogDiscovery, book: CatalogCollection) -> some View {
        let line = ProductionCatalog.entry(id: item.id)
        let source = inputs(item, book: book)
        let machine = source.isEmpty ? nil : ProcessingMachine.kitchenMachine(for: item.id)
        let icon = machine == .mixer ? "greenhouse-blender" :
            line?.line.generatorName == ProductionLine.fruit.generatorName ? "base-hydrofarm" : item.artKey
        let large = catalogTypeSize.isAccessibilitySize
        let columns = large ? 1 : 4
        let summary = large ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        let explanation = route(item, book: book)
        return VStack(spacing: 12) {
            summary {
                ItemArt(name: icon)
                    .frame(width: machine == nil ? 76 : 96, height: machine == nil ? 76 : 96)
                    .accessibilityHidden(true)
                Text(machine?.displayName ?? explanation)
                    .font(.body.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(explanation)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [AccountPalette.tile, Color(red: 0.89, green: 0.91, blue: 1)],
                                       startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
            if !source.isEmpty {
                groupLabel("필요한 재료")
                let axis = large ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: 14))
                axis {
                    ForEach(source.indices, id: \.self) { index in
                        if index > 0 { Image(systemName: "plus").accessibilityLabel("더하기") }
                        Group {
                            if let ingredient = source[index] {
                                tile(ingredient, path: true)
                            } else {
                                unknown(locked: false)
                            }
                        }
                        .frame(maxWidth: large ? .infinity : 120)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else if line != nil || item.legacy != nil {
                ForEach(related(item, book: book)) { shelf in
                    groupLabel(shelf.id + " 단계")
                    ForEach(strideRows(shelf.items, columns), id: \.first?.id) { row in
                        CatalogTileRow(columns: columns) {
                            ForEach(row) { other in tile(other, path: true) }
                        }
                    }
                }
            }
            summary {
                ItemArt(name: item.artKey).frame(width: 72, height: 72).accessibilityHidden(true)
                VStack(alignment: .leading) {
                    if let level = line?.level ?? item.legacy?.level { Text("\(level)단계").font(.footnote) }
                    else { Text("완성품").font(.footnote) }
                    Text(item.name).font(.headline.bold())
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .foregroundStyle(Color(red: 0.13, green: 0.35, blue: 0.34))
            .background(LinearGradient(colors: [Color(red: 0.83, green: 0.97, blue: 0.95),
                                               Color(red: 0.91, green: 0.97, blue: 0.97)],
                                       startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func related(_ entry: CatalogDiscovery, book: CatalogCollection) -> [Shelf] {
        let origin = ProductionCatalog.entry(id: entry.id)?.line.generatorName ?? entry.legacy?.chain.generatorName
        let matches = book.items.filter {
            let generator = ProductionCatalog.entry(id: $0.id)?.line.generatorName ?? $0.legacy?.chain.generatorName
            return generator != nil && generator == origin
        }
        let groups = Dictionary(grouping: matches, by: Self.group)
        return Self.shelves.compactMap { shelf in
            groups[shelf.id].map { Shelf(id: shelf.id, items: $0) }
        }
    }

    private func footer(book: CatalogCollection, orderedIDs: [String]) -> some View {
        let title = book.items.first { $0.id == selected }?.name ?? "총완성"
        return VStack(spacing: 6) {
            if let selected, let offer = book.offers[selected], let revision = sessionRevision {
                Text(claimMessage ?? (selected == CatalogRewardOffer.completionID ? title + " 보상" : title + " 발견 보상"))
                    .font(.subheadline.weight(.heavy)).multilineTextAlignment(.center)
                BoundedButton(actionID: offer, style: ClayPressStyle(),
                              isCurrent: { presented && stack.isEmpty && selected == self.selected && revision == store.restoreRevision },
                              requiresSingleContact: true, shieldsRepeat: true, action: {
                    claim(offer, revision: revision, orderedIDs: orderedIDs)
                }) {
                    HStack(spacing: 6) {
                        if offer.amount.energy > 0 {
                            EnergyIcon(size: 22).accessibilityHidden(true)
                            Text("+\(offer.amount.energy)")
                        }
                        if offer.amount.gold > 0 {
                            Image(decorative: "toy-planet-hud-coin").resizable().scaledToFit().frame(width: 20, height: 20)
                            Text("+\(offer.amount.gold)")
                        }
                        Text("보상 받기")
                    }
                    .font(catalogTypeSize > .large ? .headline.weight(.heavy) : Moonlight.action).monospacedDigit()
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .accountSurface(.gold)
                }
                .accessibilityLabel("\(title) 보상 받기")
                .accessibilityValue(rewardDescription(offer.amount))
                .accessibilityIdentifier("catalog-claim")
            } else {
                Text(claimMessage ?? "받을 보상이 없어요").font(.subheadline.weight(.heavy))
                Text(book.items.isEmpty ? "첫 발견을 기다려요" : "수령 완료").font(.headline.weight(.heavy))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(AccountPalette.tile, in: RoundedRectangle(cornerRadius: 15))
            }
        }
        .frame(minHeight: 48)
    }

    private func select(_ id: String) {
        claimMessage = nil
        selected = id
        focus = nil
        scrollRequest = ScrollRequest(target: id)
    }

    private func claim(_ offer: CatalogRewardOffer, revision: Int, orderedIDs: [String]) {
        let now = ContinuousClock().now
        guard presented, sessionRevision == revision, revision == store.restoreRevision, selected == offer.id,
              scenePhase == .active, UIApplication.shared.applicationState == .active,
              claimAvailableAfter.map({ now >= $0 }) ?? true else { return }

        switch store.claimCatalogReward(offer, revision: revision) {
        case .claimed(let amount):
            if offer.id == freshID { freshID = nil }
            claimAvailableAfter = now + .milliseconds(450)
            claimMessage = nil
            AccessibilityNotification.Announcement("\(rewardDescription(amount)) 받았어요").post()
            let remaining = store.game.catalogCollection.offers
            let after = orderedIDs.firstIndex(of: offer.id).map { orderedIDs.suffix(from: orderedIDs.index(after: $0)) }
            if let next = after?.first(where: { remaining[$0] != nil })
                        ?? orderedIDs.first(where: { remaining[$0] != nil }) {
                select(next)
            } else {
                claimMessage = (store.game.catalogCollection.items.first { $0.id == offer.id }?.name ?? "총완성") + " 발견 보상을 받았어요"
                scrollRequest = nil
                focus = offer.id
            }
        case .wouldExceedEnergyCapacity:
            explainCapacity("에너지를 지급할 수 없어요.")
        case .wouldExceedGoldCapacity:
            explainCapacity("금화를 사용해 받을 공간을 확보해요.")
        case .unavailable:
            break
        }
    }

    private func rewardDescription(_ amount: CatalogRewardAmount) -> String {
        var parts: [String] = []
        if amount.energy > 0 { parts.append("에너지 \(amount.energy)개") }
        if amount.gold > 0 { parts.append("금화 \(amount.gold)개") }
        return parts.joined(separator: ", ")
    }

    private func explainCapacity(_ message: String) {
        claimMessage = message
        AccessibilityNotification.Announcement(message).post()
    }

    private func canMove(_ request: ScrollRequest, in candidate: Session?) -> Bool {
        guard let candidate else { return false }
        return !Task.isCancelled && candidate == session && candidate.revision == store.restoreRevision
            && request == scrollRequest && request.target == selected
    }

    private func invalidateSession() {
        session = nil
        scrollRequest = nil
        focus = nil
    }

    private func close(_ candidate: Session?) {
        guard let candidate, candidate == session, candidate.revision == store.restoreRevision else { return }
        invalidateSession()
        onNormalClose?()
        dismiss()
    }
}


/// Equal columns and a shared natural height within each row, independent of the artwork shadow.
private struct CatalogTileRow: Layout {
    let columns: Int
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? proposal.replacingUnspecifiedDimensions().width
        let itemWidth = cellWidth(in: width)
        let itemProposal = ProposedViewSize(width: itemWidth, height: nil)
        let height = subviews.map { $0.sizeThatFits(itemProposal).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = cellWidth(in: bounds.width)
        let proposal = ProposedViewSize(width: width, height: bounds.height)
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (width + gap), y: bounds.minY),
                       anchor: .topLeading, proposal: proposal)
        }
    }

    private func cellWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - CGFloat(columns - 1) * gap) / CGFloat(columns))
    }
}

/// Keep the measured header and footer in the scroll layout without leaving its controls in the accessibility tree.
private struct CatalogSlot<Content: View>: View {
    let visible: Bool
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat?

    var body: some View {
        ZStack {
            if visible {
                content()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            } else {
                Color.clear.frame(height: height)
            }
        }
    }
}
