import SwiftUI
import MergeOrbitCore

/// 도감의 가공품 탭: 기기 필터·이름 검색·목록. 모든 값은 `KitchenCatalogBrowser`(KitchenCatalog 단일 원천)에서 온다.
struct KitchenCatalogListView: View {
    @Binding var machine: KitchenCatalogMachineFilter
    @Binding var query: String
    let acceptsInput: Bool
    let isDetailOpen: Bool
    let select: (KitchenCatalogEntry) -> Void
    @AccessibilityFocusState.Binding var focusedEntry: String?
    @FocusState private var searchFocused: Bool

    private static let ink = ToyPlanetSurface.ink
    private static let muted = Color(red: 0.40, green: 0.30, blue: 0.44)

    var body: some View {
        let results = KitchenCatalogBrowser.filtered(machine: machine, query: query)
        let searching = !KitchenCatalogBrowser.normalize(query).isEmpty
        VStack(spacing: Theme.Spacing.regular) {
            searchField
            if !searching { machineChips }
            HStack {
                Text(searching ? "검색 결과 \(results.count)종" : "\(machine.title) \(results.count)종")
                    .font(.jua(.subheadline))
                    .accessibilityIdentifier("catalog-processed-count")
                Spacer(minLength: 0)
                Text("전체 \(KitchenCatalogBrowser.entries.count)종 공개")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Self.muted)
            }
            .padding(.horizontal, 5)
            .accessibilityElement(children: .combine)
            if results.isEmpty {
                Text("찾는 가공품이 없어요. 다른 이름으로 검색해 보세요.")
                    .font(.system(size: 14, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: Theme.Touch.actionHeight)
                    .clayCard(radius: 25)
            } else {
                LazyVStack(spacing: Theme.Spacing.small) {
                    ForEach(results) { entry in row(entry) }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.small) {
            Image(systemName: "magnifyingglass").foregroundStyle(Self.muted).accessibilityHidden(true)
            TextField("가공품 이름 검색", text: $query)
                .font(.jua(.body))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
                .accessibilityIdentifier("catalog-processed-search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Self.muted)
                        .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.leading, 14)
        .frame(minHeight: Theme.Touch.minimum)
        .clayTile(radius: 19, fill: .white.opacity(0.57))
    }

    private var machineChips: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.tight), count: 3),
                  spacing: Theme.Spacing.tight) {
            ForEach(KitchenCatalogMachineFilter.options, id: \.self) { option in
                ClayTabButton(id: option, selected: machine == option, elevation: .low) {
                    machine = option
                } label: {
                    VStack(spacing: 0) {
                        Text(option.title).font(Theme.Typography.compactLabel)
                        Text("\(KitchenCatalogBrowser.count(for: option))종")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum)
                }
                .accessibilityLabel("\(option.title) \(KitchenCatalogBrowser.count(for: option))종")
                .accessibilityAddTraits(machine == option ? .isSelected : [])
                .accessibilityIdentifier("catalog-machine-\(option.title)")
            }
        }
        .padding(5)
        .clayTile(radius: 19, fill: .white.opacity(0.29))
    }

    private func row(_ entry: KitchenCatalogEntry) -> some View {
        BoundedButton(actionID: entry.id, style: ClayPressStyle(depth: 0), isCurrent: {
            acceptsInput && !isDetailOpen
        }) {
            searchFocused = false
            select(entry)
        } label: {
            HStack(spacing: Theme.Spacing.regular) {
                ItemArt(name: entry.artKey)
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.jua(.callout)).foregroundStyle(Self.ink)
                        .lineLimit(2).minimumScaleFactor(0.85)
                    Text("\(entry.machineName) · \(entry.recipeLine)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Self.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Self.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Inset.card)
            .padding(.vertical, Theme.Spacing.small)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16)
                shape.fill(Color(red: 1, green: 0.98, blue: 0.95))
                    .overlay { shape.strokeBorder(.white.opacity(0.75)) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(entry.name), \(entry.machineName), \(entry.recipeLine)")
        .accessibilityHint("제작법 상세를 열어요")
        .accessibilityFocused($focusedEntry, equals: entry.id)
        .accessibilityIdentifier("catalog-processed-\(entry.id)")
    }
}

/// 가공품 상세: 완성품 그림·이름·가공기·재료 수량·제작법.
struct KitchenCatalogDetailView: View {
    let entry: KitchenCatalogEntry
    let expansion: CGFloat
    let acceptsInput: Bool
    let back: () -> Void

    private static let muted = Color(red: 0.40, green: 0.30, blue: 0.44)

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 14) {
                Text("\(entry.machineName) 가공품")
                    .font(.jua(.callout)).foregroundStyle(Self.muted)
                ItemArt(name: entry.artKey)
                    .frame(width: 147 + 55 * expansion, height: 147 + 55 * expansion)
                    .accessibilityHidden(true)
                Text(entry.name).font(.jua(32)).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Inset.chip)
            .clayCard(radius: Theme.Radius.popup, inset: 14)
            VStack(alignment: .leading, spacing: 5) {
                Text("가공기").font(Theme.Typography.detailHeading).accessibilityAddTraits(.isHeader)
                Text(entry.machineName).font(.system(size: 14, weight: .medium))
                Divider().padding(.vertical, 5)
                Text("재료").font(Theme.Typography.detailHeading).accessibilityAddTraits(.isHeader)
                ForEach(entry.ingredients) { ingredient in
                    HStack(spacing: Theme.Spacing.small) {
                        // 정식 원화 키 그대로 쓴다. plasma/relic 9~12 원화가 등록되면 자동으로 보인다(대체 이미지 없음).
                        ItemArt(name: ingredient.artKey)
                            .frame(width: 44, height: 44)
                            .accessibilityHidden(true)
                        Text(ingredient.name).font(.jua(.callout))
                        Spacer(minLength: 0)
                        Text("× \(ingredient.quantity)")
                            .font(Theme.Typography.roundedDigits(17))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(ingredient.name) \(ingredient.quantity)개")
                }
                Divider().padding(.vertical, 5)
                Text("제작법").font(Theme.Typography.detailHeading).accessibilityAddTraits(.isHeader)
                Text("\(entry.machineName)에 \(entry.recipeLine)를 넣어 \(entry.name)을(를) 만들어요.")
                    .font(.system(size: 14, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .clayCard()
            BoundedClayAction(actionID: entry.id,
                              style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: .selected),
                              isCurrent: { acceptsInput }) {
                back()
            } label: {
                Label("도감으로", systemImage: "chevron.left").font(.jua(.body))
            }
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("catalog-processed-back")
        }
    }
}
