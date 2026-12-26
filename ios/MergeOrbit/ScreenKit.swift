import SwiftUI
import UIKit
import MergeOrbitCore

/** 상점, 프로필, 마을, 오버레이가 같이 쓰는 입체 v2 조각들 */
extension Theme.Palette {
    static let card = LinearGradient(colors: [.white, Color(red: 0.86, green: 0.89, blue: 1.0)],
                                     startPoint: .top, endPoint: .bottom)
    static let cardEdge = Color(red: 0.56, green: 0.60, blue: 0.79)
    static let ink = Color(red: 0.08, green: 0.09, blue: 0.20)
    static let pink = Color(red: 1.0, green: 0.60, blue: 0.84)
    static let green = LinearGradient(colors: [Color(red: 0.55, green: 0.92, blue: 0.55), Color(red: 0.24, green: 0.70, blue: 0.38)],
                                      startPoint: .top, endPoint: .bottom)
    static let gold = LinearGradient(colors: [Color(red: 1.0, green: 0.86, blue: 0.48), goldShade],
                                     startPoint: .top, endPoint: .bottom)
    static let grey = LinearGradient(colors: [Color(red: 0.80, green: 0.83, blue: 0.92), Color(red: 0.56, green: 0.60, blue: 0.72)],
                                     startPoint: .top, endPoint: .bottom)
    static let sky = LinearGradient(colors: [Color(red: 0.70, green: 0.88, blue: 1.0), Color(red: 0.33, green: 0.62, blue: 0.95)],
                                    startPoint: .top, endPoint: .bottom)
    static let panel = LinearGradient(colors: [Color(red: 0.17, green: 0.20, blue: 0.42), panelShade],
                                      startPoint: .top, endPoint: .bottom)
}

enum Currency {
    case credits, darkMatter

    var icon: String {
        switch self {
        case .credits: "toy-planet-hud-coin"
        case .darkMatter: "toy-planet-hud-darkmatter"
        }
    }

    var name: String {
        switch self {
        case .credits: "금화"
        case .darkMatter: "다이아"
        }
    }
}

struct EnergyIcon: View {
    let size: CGFloat

    var body: some View {
        Image(decorative: "toy-planet-hud-bolt")
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct CurrencyIcon: View {
    let currency: Currency
    var size: CGFloat = 22

    var body: some View {
        Image(currency.icon).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ClayIcon: View {
    enum Kind: String {
        case info, check, lock, timer, plus, settings
        case merge, lantern, pot, flag, picnic, outfit, paint, gift
        case yuriDefault = "yuri-default", vivoDefault = "vivo-default"

        var asset: String { "clay-\(rawValue)" }
    }

    let kind: Kind
    var size: CGFloat = 22

    var body: some View {
        Image(kind.asset).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ClaySky: View {
    var body: some View {
        GeometryReader { proxy in
            if UIImage(named: "clay-sky") != nil {
                Image("clay-sky")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else {
                ToyPlanetPanels.sky
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

enum ToyPlanetPanels {
    static let lavender = Color(red: 241.0 / 255, green: 232.0 / 255, blue: 251.0 / 255)
    static let panelInk = Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255)
    static let panelCream = Color(red: 255 / 255, green: 246 / 255, blue: 232 / 255)
    static let panelGold = Color(red: 1, green: 201 / 255, blue: 77 / 255)
    static let panelMint = Color(red: 170 / 255, green: 231 / 255, blue: 202 / 255)
    static let pink = Color(red: 1, green: 0.66, blue: 0.81)
    static let mint = Color(red: 0.63, green: 0.90, blue: 0.76)
    static let yellow = Color(red: 1, green: 0.86, blue: 0.48)
    static let sky = LinearGradient(
        colors: [Color(red: 0.68, green: 0.53, blue: 0.93), Color(red: 0.98, green: 0.72, blue: 0.88)],
        startPoint: .top, endPoint: .bottom
    )
}

/** 분홍 캡슐이 선택을 표시하는 탭 줄 */
struct TabPills<Tab: Hashable>: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var textSize
    let tabs: [(Tab, String)]
    @Binding var selection: Tab

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                wrappedTabs
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Spacing.tight) { buttons(singleLine: true) }
                    wrappedTabs
                }
            }
        }
        .padding(Theme.Inset.chip)
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: Theme.Radius.tabTrack))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tabTrack).strokeBorder(ToyPlanetSurface.edge))
    }

    private var wrappedTabs: some View {
        EqualTabGrid {
            buttons(singleLine: false)
        }
    }

    private func buttons(singleLine: Bool) -> some View {
        ForEach(tabs, id: \.0) { tab, title in
            let selected = tab == selection
            ClayTabButton(id: tab, selected: selected) {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.2)) { selection = tab }
            } label: {
                Text(title)
                    .font(.jua(.subheadline))
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: singleLine, vertical: true)
                    .padding(.horizontal, Theme.Inset.compact)
                    .padding(.vertical, Theme.Inset.compact)
                    .frame(maxWidth: .infinity, minHeight: Theme.Touch.tabHeight,
                           maxHeight: singleLine ? nil : .infinity)
            }
        }
    }
}

private struct EqualTabGrid: Layout {
    private let spacing = Theme.Spacing.tight

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat
        if let proposedWidth = proposal.width, proposedWidth.isFinite {
            width = proposedWidth
        } else {
            let idealColumnWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
            width = 2 * idealColumnWidth + spacing
        }
        let column = columnWidth(in: width)
        let height = subviews.map { $0.sizeThatFits(.init(width: column, height: nil)).height }.max() ?? 0
        let rows = (subviews.count + 1) / 2
        return CGSize(width: width, height: CGFloat(rows) * height + CGFloat(max(0, rows - 1)) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = (subviews.count + 1) / 2
        guard rows > 0 else { return }
        let column = columnWidth(in: bounds.width)
        let height = (bounds.height - CGFloat(rows - 1) * spacing) / CGFloat(rows)
        for index in subviews.indices {
            let point = CGPoint(x: bounds.minX + CGFloat(index % 2) * (column + spacing),
                                y: bounds.minY + CGFloat(index / 2) * (height + spacing))
            subviews[index].place(at: point, anchor: .topLeading, proposal: .init(width: column, height: height))
        }
    }

    private func columnWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - spacing) / 2)
    }
}

/** 밝은 카드 (상점 상품, 손님, 건설 목록) */
struct LightCard: ViewModifier {
    var radius: CGFloat = Theme.Radius.tile
    var edge: Color = Theme.Palette.cardEdge

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Theme.Palette.ink)
            .background { ClaySurface(radius: radius, tone: .cream, shadowTint: edge) }
    }
}

extension View {
    func lightCard(radius: CGFloat = Theme.Radius.tile, edge: Color = Theme.Palette.cardEdge) -> some View {
        modifier(LightCard(radius: radius, edge: edge))
    }
}

typealias ChunkyButtonStyle = ClayActionStyle

struct RewardClaimLabel<Icon: View>: View {
    var title: LocalizedStringKey = "받기"
    var amount: Int?
    var spacing: CGFloat = Theme.Spacing.small
    var titleFont: Font = .jua(.subheadline)
    var amountFont: Font = Theme.Typography.roundedDigits(.subheadline)
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        HStack(spacing: spacing) {
            icon().accessibilityHidden(true)
            let action = Text(title).font(titleFont)
            if let amount {
                let count = Text("+\(amount)").font(amountFont)
                Text("\(count) \(action)")
            } else {
                action
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

struct OverlayActionLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        VStack(spacing: Theme.Spacing.tight) {
            switch symbol {
            case "checkmark":
                ClayIcon(kind: .check, size: 24)
            case "bolt.fill":
                EnergyIcon(size: 24)
            case "house.fill":
                Image("toy-planet-village")
                    .resizable().scaledToFit().frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            default:
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }
            Text(title).font(.jua(.subheadline))
        }
    }
}

/** 원화 가격 표시 (결제 연동 전에는 안내만 띄운다) */
func won(_ amount: Int) -> String { "₩" + amount.formatted() }

/** 결제·광고 연동 전 안내. 상점에서 유저가 직접 누를 때만 뜬다 */
struct PurchaseNotice: ViewModifier {
    @Binding var product: String?

    func body(content: Content) -> some View {
        content.alert("결제 준비 중", isPresented: Binding(get: { product != nil }, set: { if !$0 { product = nil } }),
                      presenting: product) { _ in
            Button("확인", role: .cancel) { product = nil }
        } message: { name in
            Text("\(name)은(는) 스토어 연동 후 구매할 수 있어요.")
        }
    }
}

extension View {
    func purchaseNotice(_ product: Binding<String?>) -> some View { modifier(PurchaseNotice(product: product)) }
}

/** 오버레이 공용 카드. 큰 본문은 액션 사이에서 스크롤한다. */
struct OverlayCard<Content: View, Actions: View>: View {
    var title: String? = nil
    var metrics: SalePanelMetrics? = nil
    var dismiss: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: dismiss)
            let compact = metrics?.compact == true
            VStack(spacing: compact ? 10 : Theme.Spacing.regular) {
                if let title, let dismiss {
                    ConsoleModalTitle(title: title, emblem: "", closeLabel: title + " 닫기",
                                      headingSize: compact ? 22 : 26, close: dismiss) { $0 }
                        .padding(.bottom, metrics?.titleGap ?? 7)
                } else if let dismiss {
                    CloseButton(action: dismiss)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                ViewThatFits(in: .vertical) {
                    content.fixedSize(horizontal: false, vertical: true)
                    ScrollView { content.frame(maxWidth: .infinity) }
                        .scrollBounceBehavior(.basedOnSize)
                }
                actions
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(ToyPlanetSurface.ink)
            .padding(.vertical, compact ? 13 : Theme.Inset.panel)
            .padding(.horizontal, Theme.Inset.panel)
            .frame(maxWidth: metrics?.width ?? 340)
            .background {
                if title == nil { ClayPopupSurface() }
                else { ConsoleModalPlate(headerHeight: compact ? 63 : 72) }
            }
            .padding(.horizontal, compact ? 16 : Theme.Inset.modalMargin)
            .padding(.top, metrics?.topInset ?? 0)
            .padding(.vertical, Theme.Inset.card)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}


struct ModalBackdrop: View {
    var dismiss: (() -> Void)?

    var body: some View {
        ToyPlanetSurface.ink.opacity(0.55)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { dismiss?() }
            .accessibilityHidden(true)
    }
}

struct ClayPopupSurface: View {
    var radius: CGFloat = Theme.Radius.popup
    var tone: ClaySurface.Tone = .cream

    var body: some View {
        if tone == .cream {
            RoundedRectangle(cornerRadius: radius).fill(Moonlight.panel)
                .shadow(color: Moonlight.violet.opacity(0.45), radius: 0, y: 4)
                .shadow(color: Moonlight.ink.opacity(0.22), radius: 10, y: 8)
        } else {
            ClaySurface(radius: radius, tone: tone)
        }
    }
}

struct ClayPopupHeader<Lead: View>: View {
    var spacing: CGFloat? = nil
    var pushesClose = true
    let close: CloseButton
    @ViewBuilder let lead: () -> Lead

    var body: some View {
        HStack(spacing: spacing) {
            lead()
            if pushesClose { Spacer(minLength: 0) }
            close
        }
    }
}

/// The transparent full-screen cover carries one dim layer and a centered panel.
struct CollectionPopupFrame<Surface: View, Content: View>: View {
    @ViewBuilder var surface: () -> Surface
    @ViewBuilder var content: (CGFloat, CGFloat) -> Content

    var body: some View {
        GeometryReader { geometry in
            let width = min(390, max(0, geometry.size.width - 2 * Theme.Inset.screen))
            let height = max(0, geometry.size.height - 2 * Theme.Inset.screen)
            let inset = Theme.Inset.popupBody
            content(max(0, width - 2 * inset), max(0, height - 2 * inset))
                .padding(inset)
                .frame(width: width)
                .frame(maxHeight: height)
                .background { surface() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { ModalBackdrop() }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .presentationBackground(.clear)
        .preferredColorScheme(.light)
        .accessibilityAddTraits(.isModal)
    }
}

extension CollectionPopupFrame where Surface == ClayPopupSurface {
    init(@ViewBuilder content: @escaping (CGFloat, CGFloat) -> Content) {
        self.init(surface: { ClayPopupSurface(radius: 30) }, content: content)
    }
}

struct CollectionPopupHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        ClayPopupHeader(spacing: Theme.Spacing.small, pushesClose: false,
                        close: CloseButton(label: "\(title) 닫기",
                                           tone: .custom(top: Color(red: 1, green: 0.65, blue: 0.71),
                                                         bottom: Color(red: 0.97, green: 0.39, blue: 0.52)),
                                           tint: .white, action: close)) {
            Color.clear.frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                .accessibilityHidden(true)
            ClayTitle(title: title)
                .frame(maxWidth: .infinity)
        }
    }
}

struct ClayTitle: View {
    let title: String
    var font: Font = Moonlight.heading

    var body: some View {
        Text(title).font(font).accessibilityAddTraits(.isHeader)
    }
}

struct RecipeMaterialCard<Art: View>: View {
    var title: String? = nil
    var detail: String? = nil
    var symbol: String? = nil
    var axis: Axis = .horizontal
    var height: CGFloat? = nil
    var fill: Color = ToyPlanetPanels.lavender
    var surfaceTone: ClaySurface.Tone?
    var artSize: CGFloat = 44
    var spacing: CGFloat? = nil
    var inset: CGFloat = Theme.Inset.compact
    var titleFont: Font?
    var titleLineLimit: Int?
    @ViewBuilder let art: () -> Art

    var body: some View {
        let layout = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: spacing ?? Theme.Spacing.small))
            : AnyLayout(VStackLayout(spacing: spacing ?? Theme.Spacing.hairline))
        layout {
            art().frame(width: artSize, height: artSize).accessibilityHidden(true)
            if title != nil || detail != nil {
                VStack(alignment: axis == .horizontal ? .leading : .center, spacing: Theme.Spacing.hairline) {
                    if let detail { Text(detail).font(.footnote.weight(.semibold)) }
                    if let title {
                        Text(title)
                            .font(titleFont ?? (axis == .vertical ? .caption.bold() : .headline.weight(.heavy)))
                            .lineLimit(titleLineLimit ?? (axis == .vertical ? 1 : nil))
                            .minimumScaleFactor(axis == .vertical ? 0.75 : 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if axis == .horizontal && (height == nil || symbol != nil) { Spacer(minLength: 0) }
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption.bold())
                    .accessibilityHidden(true)
            }
        }
        .padding(inset)
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: axis == .vertical ? .top : .center)
        .background {
            if let surfaceTone {
                ClaySurface(radius: Theme.Radius.tile, tone: surfaceTone, elevation: .low)
            } else {
                Color.clear.clayTile(fill: fill)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
