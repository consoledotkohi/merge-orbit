import SwiftUI
import UIKit
import MergeOrbitCore

/** 상점, 프로필, 마을, 오버레이가 같이 쓰는 입체 v2 조각들 */
enum Palette {
    static let card = LinearGradient(colors: [.white, Color(red: 0.86, green: 0.89, blue: 1.0)],
                                     startPoint: .top, endPoint: .bottom)
    static let cardEdge = Color(red: 0.56, green: 0.60, blue: 0.79)
    static let ink = Color(red: 0.08, green: 0.09, blue: 0.20)
    static let pink = Color(red: 1.0, green: 0.60, blue: 0.84)
    static let green = LinearGradient(colors: [Color(red: 0.55, green: 0.92, blue: 0.55), Color(red: 0.24, green: 0.70, blue: 0.38)],
                                      startPoint: .top, endPoint: .bottom)
    static let gold = LinearGradient(colors: [Color(red: 1.0, green: 0.86, blue: 0.48), Color(red: 0.94, green: 0.62, blue: 0.24)],
                                     startPoint: .top, endPoint: .bottom)
    static let grey = LinearGradient(colors: [Color(red: 0.80, green: 0.83, blue: 0.92), Color(red: 0.56, green: 0.60, blue: 0.72)],
                                     startPoint: .top, endPoint: .bottom)
    static let sky = LinearGradient(colors: [Color(red: 0.70, green: 0.88, blue: 1.0), Color(red: 0.33, green: 0.62, blue: 0.95)],
                                    startPoint: .top, endPoint: .bottom)
    static let panel = LinearGradient(colors: [Color(red: 0.17, green: 0.20, blue: 0.42), Color(red: 0.10, green: 0.11, blue: 0.27)],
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
        case .darkMatter: "다크 매터"
        }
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

/** 위 줄과 같은 모양의 보유량 칸 */
struct BalanceChip: View {
    let currency: Currency
    let value: Int

    var body: some View {
        HStack(spacing: 4) {
            CurrencyIcon(currency: currency, size: 28)
            Text(value.formatted())
                .font(.system(size: 15, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(ToyPlanetSurface.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.leading, 2).padding(.trailing, 10)
        .frame(height: 34)
        .background(ToyPlanetSurface.cream, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(currency.name) \(value)")
    }
}

enum ToyPlanetPanels {
    static let lavender = Color(red: 241.0 / 255, green: 232.0 / 255, blue: 251.0 / 255)
    static let pink = Color(red: 1, green: 0.66, blue: 0.81)
    static let mint = Color(red: 0.63, green: 0.90, blue: 0.76)
    static let yellow = Color(red: 1, green: 0.86, blue: 0.48)
    static let sky = LinearGradient(
        colors: [Color(red: 0.68, green: 0.53, blue: 0.93), Color(red: 0.98, green: 0.72, blue: 0.88)],
        startPoint: .top, endPoint: .bottom
    )
}

/** 왼쪽 위의 큰 닫기 버튼 */
struct CloseButton: View {
    var label = "닫기"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(ToyPlanetSurface.ink)
                .frame(width: 44, height: 44)
                .background(ToyPlanetPanels.lavender, in: Circle())
                .overlay(Circle().strokeBorder(ToyPlanetSurface.edge))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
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
                    HStack(spacing: 4) { buttons(singleLine: true) }
                    wrappedTabs
                }
            }
        }
        .padding(4)
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(ToyPlanetSurface.edge))
    }

    private var wrappedTabs: some View {
        EqualTabGrid {
            buttons(singleLine: false)
        }
    }

    private func buttons(singleLine: Bool) -> some View {
        ForEach(tabs, id: \.0) { tab, title in
            let selected = tab == selection
            Button {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.2)) { selection = tab }
            } label: {
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: singleLine, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 52,
                           maxHeight: singleLine ? nil : .infinity)
                    .background(selected ? ToyPlanetPanels.pink : .clear,
                                in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

private struct EqualTabGrid: Layout {
    private let spacing: CGFloat = 4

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
    var radius: CGFloat = 14
    var edge: Color = Palette.cardEdge

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Palette.ink)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: radius))
            .background(edge, in: RoundedRectangle(cornerRadius: radius).offset(y: 3))
    }
}

extension View {
    func lightCard(radius: CGFloat = 14, edge: Color = Palette.cardEdge) -> some View {
        modifier(LightCard(radius: radius, edge: edge))
    }
}

/** 공통 액션 버튼 */
struct ChunkyButtonStyle: ButtonStyle {
    enum Tone { case green, gold, sky, grey }
    var tone: Tone = .green
    var height: CGFloat = 44
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color = if enabled {
            switch tone {
            case .green: ToyPlanetPanels.mint
            case .gold: ToyPlanetPanels.yellow
            case .sky, .grey: ToyPlanetPanels.lavender
            }
        } else {
            ToyPlanetPanels.lavender
        }
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .heavy))
            .foregroundStyle(ToyPlanetSurface.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: max(44, height))
            .background(fill, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ToyPlanetSurface.edge))
            .brightness(configuration.isPressed ? -0.06 : 0)
            .contentShape(Rectangle())
    }
}

struct OverlayActionLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        VStack(spacing: 4) {
            switch symbol {
            case "checkmark":
                ClayIcon(kind: .check, size: 24)
            case "bolt.fill", "house.fill":
                Image(symbol == "bolt.fill" ? "toy-planet-hud-bolt" : "toy-planet-village")
                    .resizable().scaledToFit().frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            default:
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }
            Text(title)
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
    var dismiss: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        ZStack {
            ToyPlanetSurface.ink.opacity(0.55).ignoresSafeArea()
                .onTapGesture { dismiss?() }
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                if let dismiss {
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
            .padding(16)
            .frame(maxWidth: 340)
            .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(ToyPlanetSurface.edge))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}
