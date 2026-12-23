import SwiftUI
import UIKit
import MergeOrbitCore

enum CreditsFocus: Hashable { case chip, title }

struct CreditsAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct StationHUD: View {
    @Environment(\.scenePhase) private var scenePhase
    let store: GameStore
    let width: CGFloat
    var spacing: CGFloat = 4
    var showsMultiplier = false
    var profileOnly = false
    var profileFocus: AccessibilityFocusState<Bool>.Binding?
    var onProfile: (() -> Void)?
    var onEnergy: (() -> Void)?
    var onMatter: (() -> Void)?
    var isNavigationCurrent: () -> Bool = { false }
    var closeLabel = "닫기"
    var closeSize: CloseButton.Size = .compact
    var onClose: (() -> Void)?
    var creditsOverride: Int? = nil
    var onCreditsCenterChange: ((CGPoint) -> Void)? = nil
    var onCredits: (() -> Void)?
    var isCreditsCurrent: () -> Bool = { false }
    var creditsFocus: AccessibilityFocusState<CreditsFocus?>.Binding?
    var energyReturnFocus: AccessibilityFocusState<CooldownFocus?>.Binding?
    var shopEntryFocus: AccessibilityFocusState<ShopEntryFocus?>.Binding?

    private var hasMultiplier: Bool { showsMultiplier && store.game.availableMultipliers.count > 1 }

    private var acceptsHUDInput: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active
            && !store.isEnergyPanelOpen && !store.isStorageOpen
            && store.starlightLensPosition == nil && store.cutscene == nil
            && store.levelUp == nil && store.affinityNotice == nil
    }

    var body: some View {
        let touch = Theme.Touch.minimum
        let reserved = touch * (1 + (showsMultiplier ? 1 : 0) + (onClose == nil ? 0 : 1))
        let gap = min(spacing, max(0, (width - reserved - touch * HUDWidths.totalRatio) / 3))
        let layout = HUDWidths(available: width - reserved - 3 * gap)
        let artWidth = min(width, 344)
        let diamonds = navigationChip(.diamonds(width: layout.diamonds), hint: "상점 다이아 탭 열기", action: onMatter) {
            HUDBalanceFace(icon: .diamonds, value: store.game.station.darkMatter,
                           width: layout.diamonds, artWidth: artWidth, showsAdd: onMatter != nil && !profileOnly)
        }
        .accessibilityLabel("다이아 \(store.game.station.darkMatter)")
        .modifier(DiamondsShopFocus(focus: shopEntryFocus))
        HStack(spacing: gap) {
            navigationChip(.profile(rowWidth: width), hint: "프로필 열기", action: onProfile) {
                HUDProfile(
                    portrait: store.game.station.profilePortrait,
                    level: store.game.station.level, side: touch, compact: true,
                    experience: Double(store.game.station.experience) /
                        Double(max(1, store.game.station.experiencePerLevel)))
            }
            .modifier(ProfileFocus(focus: profileFocus))
            .accessibilityLabel("레벨 \(store.game.station.level)")
            .accessibilityValue("\(store.game.station.profilePortrait.name), 경험치 \(store.game.station.experience) / \(store.game.station.experiencePerLevel)")

            energyControls(width: layout.energy + (showsMultiplier ? touch : 0), artWidth: artWidth)
                .allowsHitTesting(!profileOnly)
                .accessibilityHidden(profileOnly)

            creditsChip(width: layout.credits, artWidth: artWidth)
                .allowsHitTesting(!profileOnly)
                .accessibilityHidden(profileOnly)

            Group {
                if let onClose {
                    HStack(spacing: 0) {
                        diamonds
                        CloseButton(label: closeLabel, size: closeSize, action: onClose)
                    }
                } else {
                    diamonds
                }
            }
            .allowsHitTesting(!profileOnly)
            .accessibilityHidden(profileOnly)
        }
    }

    @ViewBuilder
    private func creditsChip(width: CGFloat, artWidth: CGFloat) -> some View {
        let credits = creditsOverride ?? store.game.station.credits
        let chip = HUDBalanceFace(icon: .credits, value: credits, width: width, artWidth: artWidth)
            .background {
                if let onCreditsCenterChange {
                    Color.clear
                        .onGeometryChange(for: CGPoint.self) { proxy in
                            let frame = proxy.frame(in: .named("station"))
                            return CGPoint(x: frame.midX, y: frame.midY)
                        } action: { center in
                            onCreditsCenterChange(center)
                        }
                }
            }
        if let onCredits, let creditsFocus {
            let active = acceptsHUDInput && isCreditsCurrent()
            BoundedButton(actionID: width, style: ClayPressStyle(depth: 0),
                          isCurrent: { acceptsHUDInput && isCreditsCurrent() }, action: onCredits) {
                chip
            }
            .disabled(!active)
            .accessibilityLabel("금화 \(credits)")
            .accessibilityHint(active ? "보유 금화와 주문 묶음 수익 보기" : "")
            .accessibilityFocused(creditsFocus, equals: .chip)
            .anchorPreference(key: CreditsAnchor.self, value: .bounds) { $0 }
        } else {
            chip
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("금화 \(credits)")
        }
    }

    private enum EnergyAction: Hashable {
        case panel(width: CGFloat, hasMultiplier: Bool)
        case multiplier(width: CGFloat, options: [EnergyMultiplier], value: EnergyMultiplier)
    }

    private func energyControls(width: CGFloat, artWidth: CGFloat) -> some View {
        let options = store.game.availableMultipliers
        let value = store.game.multiplier
        let showsToggle = hasMultiplier
        let touch = Theme.Touch.minimum
        let chargeWidth = width - (showsToggle ? touch : 0)
        let face = HUDBalanceFace(icon: .energy, value: store.game.energy.current,
                                  width: chargeWidth, artWidth: artWidth,
                                  showsAdd: onEnergy != nil && !profileOnly,
                                  next: store.game.energy.timeUntilNext(now: store.now),
                                  pulseToken: store.energyBumpToken)

        return HStack(spacing: 0) {
            Group {
                if let onEnergy {
                    BoundedButton(actionID: EnergyAction.panel(width: chargeWidth, hasMultiplier: showsToggle),
                                  style: ClayPressStyle(depth: 0),
                                  isCurrent: { acceptsHUDInput && hasMultiplier == showsToggle },
                                  action: onEnergy) {
                        face
                    }
                } else {
                    face.accessibilityElement(children: .ignore)
                }
            }
            .accessibilityLabel("에너지 \(store.game.energy.current), 최대 \(Energy.capacity)")
            .accessibilityHint(onEnergy == nil ? "" : "에너지 충전 열기")
            .modifier(EnergyChipFocus(focus: energyReturnFocus))

            if showsToggle {
                BoundedButton(actionID: EnergyAction.multiplier(width: width, options: options, value: value),
                              style: ClayPressStyle(depth: 0),
                              isCurrent: {
                                  acceptsHUDInput && hasMultiplier
                                      && store.game.availableMultipliers == options && store.game.multiplier == value
                              },
                              action: { store.cycleMultiplier() }) {
                    ClayBadge(content: .multiplier(value.rawValue))
                        .frame(width: touch, height: touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("생산 배수")
                .accessibilityValue("\(value.rawValue)배")
            }
        }
    }

    private enum NavigationAction: Hashable {
        case profile(rowWidth: CGFloat)
        case diamonds(width: CGFloat)
    }

    @ViewBuilder
    private func navigationChip<Label: View>(
        _ actionID: NavigationAction, hint: String, action: (() -> Void)?,
        @ViewBuilder label: @escaping () -> Label
    ) -> some View {
        if let action {
            BoundedButton(actionID: actionID, style: ClayPressStyle(depth: 0),
                          isCurrent: { acceptsHUDInput && isNavigationCurrent() },
                          action: action, label: label)
                .accessibilityHint(hint)
        } else {
            label().accessibilityElement(children: .ignore)
        }
    }
}

struct VillageHUD: View {
    let store: GameStore
    let width: CGFloat
    let profileFocus: AccessibilityFocusState<Bool>.Binding
    let current: () -> Bool
    let profile: () -> Void
    let shop: (ShopScreen.Tab) -> Void
    let balanceFocus: AccessibilityFocusState<ShopScreen.Tab?>.Binding

    var body: some View {
        let station = store.game.station
        let side = width * 0.15
        let gap = width * 0.018
        let layout = HUDWidths(available: width * 0.94 - side - 3 * gap)
        HStack(spacing: gap) {
            BoundedButton(actionID: "village.profile", style: ClayPressStyle(depth: 0), isCurrent: current,
                          requiresSingleContact: true, action: profile) {
                HUDProfile(portrait: station.profilePortrait, level: station.level, side: side)
            }
            .accessibilityLabel("프로필, 레벨 \(station.level)")
            .accessibilityValue(station.profilePortrait.name)
            .accessibilityFocused(profileFocus)
            balance(.energy, store.game.energy.current, label: "에너지", size: layout.energy, tab: .convenience)
            balance(.credits, station.credits, label: "금화", size: layout.credits, tab: .cosmetic)
            balance(.diamonds, station.darkMatter, label: "다이아", size: layout.diamonds, tab: .darkMatter)
        }
    }

    private func balance(_ icon: HUDIcon, _ value: Int, label: String, size: CGFloat, tab: ShopScreen.Tab) -> some View {
        BoundedButton(actionID: label, style: ClayPressStyle(depth: 0), isCurrent: current,
                      requiresSingleContact: true, action: { shop(tab) }) {
            HUDBalanceFace(icon: icon, value: value, width: size, artWidth: width, showsAdd: icon != .credits)
        }
        .accessibilityLabel(Text("\(label) 추가"))
        .accessibilityValue(Text(value.formatted()))
        .accessibilityHint(icon == .energy ? "에너지 충전 열기" : "상점 열기")
        .accessibilityFocused(balanceFocus, equals: tab)
    }
}

// Cut the capsule behind the opaque part of the foreground art, including the star.
struct VillageHUDStrip: View {
    let colors: [Color]
    let start: CGFloat
    let slant: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let h = proxy.size.height
            let w = proxy.size.width
            Capsule().fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .overlay { Capsule().strokeBorder(Color(red: 1, green: 0.97, blue: 0.9), lineWidth: 2) }
                .frame(width: w + h, height: h)
                .offset(x: -h)
                .frame(width: w, alignment: .leading)
                .mask {
                    Path { path in
                        path.move(to: CGPoint(x: start * h, y: 0))
                        path.addLine(to: CGPoint(x: w, y: 0))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: (start + slant) * h, y: h))
                        path.closeSubpath()
                    }
                }
        }
        .accessibilityHidden(true)
    }
}

private struct HUDJellyPlus: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 64, y: size.height / 64)
            // Rotate one rounded arm through all four quadrants, with tangent joins.
            var cross = Path()
            cross.move(to: CGPoint(x: 22, y: 14))
            for i in 0..<4 {
                func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                    CGPoint(x: x - 32, y: y - 31)
                        .applying(CGAffineTransform(rotationAngle: CGFloat(i) * .pi / 2))
                        .applying(CGAffineTransform(translationX: 32, y: 31))
                }
                cross.addCurve(to: point(32, 3), control1: point(22, 7), control2: point(25, 3))
                cross.addCurve(to: point(42, 14), control1: point(39, 3), control2: point(42, 7))
                cross.addCurve(to: point(49, 21), control1: point(42, 19), control2: point(43, 21))
            }
            cross.closeSubpath()
            let mint = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.59, green: 0.85, blue: 0.4), location: 0),
                    .init(color: Color(red: 0.38, green: 0.78, blue: 0.52), location: 0.55),
                    .init(color: Color(red: 0.19, green: 0.61, blue: 0.51), location: 1)
                ]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: 60))
            let base = cross.offsetBy(dx: 0, dy: 2)
            context.fill(base, with: mint)
            context.stroke(base, with: mint, lineWidth: 4)
            context.fill(cross, with: .radialGradient(Gradient(stops: [
                .init(color: Color(red: 0.93, green: 1, blue: 0.67), location: 0),
                .init(color: Color(red: 0.75, green: 0.98, blue: 0.45), location: 0.55),
                .init(color: Color(red: 0.58, green: 0.93, blue: 0.51), location: 0.83),
                .init(color: Color(red: 0.43, green: 0.85, blue: 0.63), location: 1)
            ]), center: CGPoint(x: 26, y: 16), startRadius: 0, endRadius: 43))
            context.stroke(cross, with: mint, lineWidth: 2.6)
            let highlight = Path(ellipseIn: CGRect(x: -4.5, y: -3, width: 9, height: 6))
                .applying(CGAffineTransform(rotationAngle: -.pi * 37 / 180))
                .offsetBy(dx: 28.3, dy: 10.6)
            context.fill(highlight, with: .color(Color(red: 1, green: 1, blue: 0.93)))
        }
        .accessibilityHidden(true)
    }
}

private struct ProfileFocus: ViewModifier {
    let focus: AccessibilityFocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let focus {
            content.accessibilityFocused(focus)
        } else {
            content
        }
    }
}

private struct DiamondsShopFocus: ViewModifier {
    let focus: AccessibilityFocusState<ShopEntryFocus?>.Binding?

    func body(content: Content) -> some View {
        if let focus {
            content.accessibilityFocused(focus, equals: .diamonds)
        } else {
            content
        }
    }
}

private struct EnergyChipFocus: ViewModifier {
    let focus: AccessibilityFocusState<CooldownFocus?>.Binding?

    func body(content: Content) -> some View {
        if let focus {
            content.accessibilityFocused(focus, equals: .energyHUD)
        } else {
            content
        }
    }
}

struct CreditsPopover: View {
    let balance: Int
    let current: OrderBatchProgress
    let previous: OrderBatchCompletion?
    let focus: AccessibilityFocusState<CreditsFocus?>.Binding
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            ClayPopupHeader(spacing: Theme.Spacing.small, close: CloseButton(label: "주문 묶음 수익 닫기", size: .compact,
                                                          action: dismiss)) {
                ClayTitle(title: "주문 묶음 수익", font: .jua(.headline))
                    .accessibilityFocused(focus, equals: .title)
            }
            row("보유 금화", balance.formatted())
            Divider()
            ClayTitle(title: "이번 주문 묶음", font: .jua(.subheadline))
            row("완료한 주문", "\(current.completed.formatted()) / \(current.total.formatted())")
            row("주문 수익", current.earnedCredits.formatted())
            if let previous {
                Divider()
                ClayTitle(title: "지난 주문 묶음", font: .jua(.subheadline))
                row("주문 수익", previous.earnedCredits.formatted())
                row("확정 보너스", previous.bonusCredits.formatted())
            }
        }
        .padding(Theme.Inset.card)
        .foregroundStyle(ToyPlanetSurface.ink)
        .background { ClayPopupSurface() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismiss() }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .task { focus.wrappedValue = .title }
    }

    private func row(_ label: String, _ value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                Text(label).font(Theme.Typography.caption).fixedSize()
                Spacer(minLength: 0)
                number(value).fixedSize()
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                Text(label).font(Theme.Typography.caption)
                number(value)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private func number(_ value: String) -> some View {
        Text(value).font(Theme.Typography.roundedDigits(15))
    }
}

private struct HUDWidths {
    private static let creditsRatio: CGFloat = 1.33
    private static let diamondsRatio: CGFloat = 1.06
    static let totalRatio = 1 + creditsRatio + diamondsRatio
    let energy: CGFloat

    init(available: CGFloat) {
        energy = max(Theme.Touch.minimum, available / Self.totalRatio)
    }

    var credits: CGFloat { energy * Self.creditsRatio }
    var diamonds: CGFloat { energy * Self.diamondsRatio }
}

private struct HUDProfile: View {
    let portrait: ProfilePortrait
    let level: Int
    let side: CGFloat
    var compact = false
    var experience: Double?

    var body: some View {
        let portraitSide = compact ? side - 6 : side
        ProfilePortraitArt(portrait: portrait, side: portraitSide)
            .background {
                Circle().fill(LinearGradient(colors: [
                    Color(red: 1, green: 0.91, blue: 0.58), Color(red: 1, green: 0.64, blue: 0.57)
                ], startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                Circle().strokeBorder(.white, lineWidth: 2)
                if let experience {
                    Circle()
                        .inset(by: 2)
                        .trim(from: 0, to: min(1, max(0, experience)))
                        .stroke(Color(red: 0.68, green: 0.44, blue: 0.19),
                                style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: side, height: side, alignment: .top)
            .overlay(alignment: .bottom) {
                Text("Lv.\(level)")
                    .font(.jua(side * 0.24))
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, compact ? 4 : 8)
                    .padding(.vertical, compact ? 1 : 2)
                    .background(Color(red: 0.54, green: 0.32, blue: 0.69), in: Capsule())
                    .overlay { Capsule().strokeBorder(.white, lineWidth: 2) }
                    .offset(y: compact ? 0 : 5)
                    .allowsHitTesting(false)
            }
            .frame(minWidth: Theme.Touch.minimum, minHeight: Theme.Touch.minimum)
            .contentShape(Rectangle())
    }
}

private enum HUDIcon {
    case energy, credits, diamonds

    var asset: String {
        switch self {
        case .energy: "toy-planet-hud-bolt"
        case .credits: Currency.credits.icon
        case .diamonds: Currency.darkMatter.icon
        }
    }

    var colors: [Color] {
        switch self {
        case .energy: [Color(red: 0.93, green: 1, blue: 0.96), Color(red: 0.66, green: 0.92, blue: 0.81)]
        case .credits: [Color(red: 1, green: 0.98, blue: 0.9), Color(red: 1, green: 0.83, blue: 0.54)]
        case .diamonds: [Color(red: 1, green: 0.93, blue: 0.98), Color(red: 1, green: 0.76, blue: 0.87)]
        }
    }

    var artworkAnchor: CGPoint {
        switch self {
        case .energy: CGPoint(x: 0.575, y: 0.482)
        case .credits: CGPoint(x: 0.5, y: 0.493)
        case .diamonds: CGPoint(x: 0.456, y: 0.44)
        }
    }

    var stripSlant: CGFloat {
        switch self {
        case .energy: -0.28
        case .credits: 0
        case .diamonds: 0.2
        }
    }
}

private struct HUDBalanceFace: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let icon: HUDIcon
    let value: Int
    let width: CGFloat
    let artWidth: CGFloat
    var showsAdd = false
    var next: TimeInterval?
    var pulseToken = 0

    var body: some View {
        let height = artWidth * 0.086
        let side = artWidth * 0.0978 * (icon == .credits ? 1.05 : 1)
        let anchor = icon.artworkAnchor
        ZStack(alignment: .leading) {
            VillageHUDStrip(colors: icon.colors, start: anchor.x, slant: icon.stripSlant)
            VStack(spacing: 0) {
                amount
                if let next {
                    Text(stationEnergyTime(next))
                        .font(.jua(9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .frame(maxWidth: .infinity)
            .padding(.leading, artWidth * (icon == .credits ? 0.091 : 0.098))
            .padding(.trailing, artWidth * 0.02)

            Image(decorative: icon.asset).resizable().scaledToFit()
                .frame(width: side, height: side)
                .scaleEffect(x: 1, y: icon == .diamonds ? 1.371 : 1)
                .opacity(icon == .energy && value == 0 ? 0.4 : 1)
                .pulse(reduced ? 0 : pulseToken)
                .position(x: height * anchor.x, y: height * anchor.y)
            if showsAdd {
                HUDJellyPlus()
                    .frame(width: height * 0.46, height: height * 0.46)
                    .position(x: 2 + artWidth * (icon == .energy ? 0.0532 : 0.0576), y: height * 0.8)
            }
        }
        .frame(width: width, height: height)
        .compositingGroup()
        .shadow(color: .purple.opacity(0.18), radius: 3, y: 3)
        .frame(minHeight: Theme.Touch.minimum)
        .contentShape(Rectangle())
    }

    private var amount: some View {
        let compact = HUDBalanceFormat.display(value)
        let preferred = value.magnitude < 100_000 ? value.formatted() : compact
        return ViewThatFits(in: .horizontal) {
            number(preferred).fixedSize()
            if compact != preferred { number(compact).fixedSize() }
            number(HUDBalanceFormat.narrowDisplay(value))
                .minimumScaleFactor(0.4)
        }
        .animation(reduced ? nil : .smooth(duration: 0.26), value: value)
    }

    private func number(_ label: String) -> some View {
        Text(label)
            .font(.jua(artWidth * 0.038))
            .lineLimit(1)
            .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
    }
}

func stationEnergyTime(_ interval: TimeInterval) -> String {
    let seconds = Int(interval.rounded(.up))
    let hours = seconds / 3600
    let minutes = seconds / 60 % 60
    return hours > 0
        ? String(format: "%d:%02d:%02d", hours, minutes, seconds % 60)
        : String(format: "%02d:%02d", minutes, seconds % 60)
}
