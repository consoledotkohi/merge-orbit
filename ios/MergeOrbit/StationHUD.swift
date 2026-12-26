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
    @Environment(\.accessibilityReduceMotion) private var reduced
    let store: GameStore
    let width: CGFloat
    var spacing: CGFloat = 4
    var showsMultiplier = false
    var usesMergeConsole = false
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
    var onExperienceCenterChange: ((CGPoint) -> Void)? = nil
    var onMatterCenterChange: ((CGPoint) -> Void)? = nil
    var matterOverride: Int? = nil
    var profileProgressOverride: ProfileProgress? = nil
    var onCredits: (() -> Void)?
    var isCreditsCurrent: () -> Bool = { false }
    var creditsFocus: AccessibilityFocusState<CreditsFocus?>.Binding?
    var energyReturnFocus: AccessibilityFocusState<CooldownFocus?>.Binding?
    var shopEntryFocus: AccessibilityFocusState<ShopEntryFocus?>.Binding?
    var requiresSingleContact = false
    var creditsAccessibilityHint = "보유 금화와 주문 묶음 수익 보기"

    struct ProfileProgress {
        let level: Int
        let experience: Int
        let experiencePerLevel: Int

        init(station: StationProgress) {
            level = station.level
            experience = station.experience
            experiencePerLevel = station.experiencePerLevel
        }
    }

    private var hasMultiplier: Bool { showsMultiplier && store.game.availableMultipliers.count > 1 }

    // The modal console displays balances without navigation or charge controls.
    private var groupsReadOnlyBalances: Bool {
        onClose != nil && !showsMultiplier && onEnergy == nil && onCredits == nil && onMatter == nil
    }

    private var acceptsHUDInput: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active
            && !store.isEnergyPanelOpen && !store.isStorageOpen
            && store.starlightLensPosition == nil && store.cutscene == nil
            && store.levelUp == nil && store.affinityNotice == nil
    }

    var body: some View {
        if usesMergeConsole && !showsMultiplier && !profileOnly && onClose == nil &&
            onProfile == nil && onEnergy == nil && onCredits == nil && onMatter == nil {
            let gap = max(4, width * 0.015)
            let side = (width - 2 * gap) / 3
            HStack(spacing: gap) {
                shopBalance(.energy, "에너지", store.game.energy.current, side)
                shopBalance(.credits, "금화", creditsOverride ?? store.game.station.credits, side)
                shopBalance(.diamonds, "다이아", matterOverride ?? store.game.station.darkMatter, side)
            }
        } else {
            interactiveHUD
                .offset(y: isVillageHUD && width >= 400 ? -6 : 0)
        }
    }

    private func shopBalance(_ icon: HUDIcon, _ label: String, _ value: Int, _ side: CGFloat) -> some View {
        HUDBalanceFace(icon: icon, value: value, width: side, artWidth: width, usesMergeConsole: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label + " " + value.formatted())
    }

    private var isVillageHUD: Bool {
        usesMergeConsole && !showsMultiplier && onProfile != nil && onClose == nil
    }

    @ViewBuilder private var interactiveHUD: some View {
        let touch = Theme.Touch.minimum
        let portraitSide = showsMultiplier ? min(72, max(touch, width * (width < 320 ? 0.14 : 0.17)))
            : isVillageHUD ? max(touch, min(52, width * 0.125)) : touch
        let reserved = portraitSide + touch * ((showsMultiplier ? 1 : 0) + (onClose == nil ? 0 : 1))
        let gap = min(isVillageHUD ? 6 : spacing, max(0, (width - reserved - touch * HUDWidths.totalRatio) / 3))
        // A compact energy chip needs room for three digits between its icon and add badge.
        let widensEnergy = usesMergeConsole && width < 300 && (!showsMultiplier || hasMultiplier)
        let layout = HUDWidths(available: width - reserved - 3 * gap, balanced: showsMultiplier || isVillageHUD,
                               preferredEnergy: widensEnergy ? 82 : nil)
        let artWidth = showsMultiplier || isVillageHUD ? width : min(width, 344)
        // Give back a few points from the unused multiplier slot on the narrow merge bar.
        let diamondReserve: CGFloat = usesMergeConsole && width < 296 && showsMultiplier && !hasMultiplier ? 6 : 0
        // The shop does not draw an energy add badge. Reserve its space for diamond art.
        let shopDiamondReserve: CGFloat = usesMergeConsole && groupsReadOnlyBalances && width < 300
            ? min(16, max(0, layout.energy - 66)) : 0
        let credits = creditsOverride ?? store.game.station.credits
        // Reassign the shop's two adjacent gaps to the long, read-only coin balance.
        let shopCoinGap = usesMergeConsole && groupsReadOnlyBalances && artWidth < 300
            && HUDBalanceFormat.narrowDisplay(credits).count >= 5 ? gap : 0
        let diamondWidth = layout.diamonds + diamondReserve + shopDiamondReserve
        let matter = matterOverride ?? store.game.station.darkMatter
        let progress = profileProgressOverride ?? ProfileProgress(station: store.game.station)
        let diamonds = navigationChip(.diamonds(width: diamondWidth), hint: "상점 다이아 탭 열기", action: onMatter) {
            HUDBalanceFace(icon: .diamonds, value: matter,
                           width: diamondWidth, artWidth: artWidth, showsAdd: onMatter != nil && !profileOnly,
                           usesMergeConsole: usesMergeConsole, groupsReadOnlyBalance: groupsReadOnlyBalances)
        }
        .accessibilityLabel("다이아 \(matter)")
        .modifier(DiamondsShopFocus(focus: shopEntryFocus))
        .background { deliveryTarget(onMatterCenterChange) }
        HStack(spacing: 0) {
            navigationChip(.profile(rowWidth: width), hint: "프로필 열기", action: onProfile) {
                HUDProfile(
                    portrait: store.game.station.profilePortrait,
                    level: progress.level, side: portraitSide, compact: true, usesMergeConsole: usesMergeConsole,
                    experience: Double(progress.experience) / Double(max(1, progress.experiencePerLevel)))
            }
            .modifier(ProfileFocus(focus: profileFocus))
            .background { deliveryTarget(onExperienceCenterChange) }
            .accessibilityLabel("레벨 \(progress.level)")
            .accessibilityValue("\(store.game.station.profilePortrait.name), 경험치 \(progress.experience) / \(progress.experiencePerLevel)")
            .padding(.trailing, gap)

            energyControls(width: layout.energy - shopDiamondReserve + (showsMultiplier ? touch - diamondReserve : 0),
                           artWidth: artWidth)
                .allowsHitTesting(!profileOnly)
                .accessibilityHidden(profileOnly)
                .padding(.trailing, gap - shopCoinGap)

            creditsChip(width: layout.credits + 2 * shopCoinGap, artWidth: artWidth, reclaimedSpacing: shopCoinGap)
                .allowsHitTesting(!profileOnly)
                .accessibilityHidden(profileOnly)
                .padding(.trailing, gap - shopCoinGap)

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
    private func deliveryTarget(_ update: ((CGPoint) -> Void)?) -> some View {
        if let update {
            Color.clear
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .named("station"))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { update($0) }
        }
    }

    @ViewBuilder
    private func creditsChip(width: CGFloat, artWidth: CGFloat, reclaimedSpacing: CGFloat) -> some View {
        let credits = creditsOverride ?? store.game.station.credits
        let chip = HUDBalanceFace(icon: .credits, value: credits, width: width, artWidth: artWidth,
                                  usesMergeConsole: usesMergeConsole, groupsReadOnlyBalance: groupsReadOnlyBalances,
                                  reclaimedSpacing: reclaimedSpacing)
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
                          isCurrent: { acceptsHUDInput && isCreditsCurrent() },
                          requiresSingleContact: requiresSingleContact, action: onCredits) {
                chip
            }
            .disabled(!active)
            .accessibilityLabel("금화 \(credits)")
            .accessibilityHint(active ? creditsAccessibilityHint : "")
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
        let showsToggle = showsMultiplier
        let touch = Theme.Touch.minimum
        let chargeWidth = width - (showsToggle ? touch : 0)
        let energy = max(0, store.game.energy.current - (reduced ? 0 : store.capsuleHUDHold.energy))
        let face = HUDBalanceFace(icon: .energy, value: energy,
                                  width: chargeWidth, artWidth: artWidth,
                                  showsAdd: onEnergy != nil && !profileOnly,
                                  next: store.game.energy.timeUntilNext(now: store.now),
                                  pulseToken: store.energyBumpToken, usesMergeConsole: usesMergeConsole,
                                  boardEnergy: showsMultiplier,
                                  groupsReadOnlyBalance: groupsReadOnlyBalances)

        return HStack(spacing: 0) {
            Group {
                if let onEnergy {
                    BoundedButton(actionID: EnergyAction.panel(width: chargeWidth, hasMultiplier: showsToggle),
                                  style: ClayPressStyle(depth: 0),
                                  isCurrent: { acceptsHUDInput && showsMultiplier == showsToggle },
                                  requiresSingleContact: requiresSingleContact, action: onEnergy) {
                        face
                    }
                } else {
                    face.accessibilityElement(children: .ignore)
                }
            }
            .accessibilityLabel("에너지 \(HUDBalanceFormat.energy(energy))")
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
                    Text("×\(value.rawValue)")
                        .font(.system(size: min(20, artWidth * 0.05), weight: .black, design: .rounded))
                        .foregroundStyle(Moonlight.ink)
                        .frame(width: touch, height: min(touch, artWidth * 0.105))
                        .background(.linearGradient(colors: [.white, Color(red: 0.75, green: 0.67, blue: 0.95)],
                                                    startPoint: .top, endPoint: .bottom),
                                    in: UnevenRoundedRectangle(bottomTrailingRadius: 13, topTrailingRadius: 13))
                        .frame(width: touch, height: touch)
                        .contentShape(Rectangle())
                }
                .disabled(!hasMultiplier)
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
                          requiresSingleContact: requiresSingleContact, action: action, label: label)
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
        .accessibilityValue(Text(icon == .energy ? HUDBalanceFormat.energy(value) : value.formatted()))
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
        VStack(spacing: 14) {
            ConsoleModalTitle(title: "주문 묶음 수익", emblem: "", closeLabel: "주문 묶음 수익 닫기", close: dismiss) {
                $0.accessibilityFocused(focus, equals: .title)
            }
            .frame(height: 72)
            row("보유 금화", balance.formatted())
                .background(Color(red: 1, green: 0.93, blue: 0.77), in: RoundedRectangle(cornerRadius: 16))
            summary("이번 주문 묶음", "완료한 주문  \(current.completed.formatted()) / \(current.total.formatted())")
            row("주문 수익", current.earnedCredits.formatted())
            if let previous {
                summary("지난 주문 묶음", "주문 수익  \(previous.earnedCredits.formatted())")
                row("확정 보너스", previous.bonusCredits.formatted())
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
        .foregroundStyle(Moonlight.ink)
        .background { ConsoleModalPlate() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismiss() }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .task { focus.wrappedValue = .title }
    }

    private func summary(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline.weight(.heavy))
            Text(text).font(.subheadline.bold())
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Moonlight.violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
            CurrencyIcon(currency: .credits, size: 21)
            Text(value).monospacedDigit()
        }
        .font(.headline.weight(.heavy))
        .lineLimit(1).minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, minHeight: 41)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

private struct HUDWidths {
    private static let creditsRatio: CGFloat = 1.33
    private static let diamondsRatio: CGFloat = 1.06
    static let totalRatio = 1 + creditsRatio + diamondsRatio
    let energy: CGFloat
    let credits: CGFloat
    let diamonds: CGFloat

    init(available: CGFloat, balanced: Bool = false, preferredEnergy: CGFloat? = nil) {
        if balanced {
            energy = available * 0.33
            credits = available * 0.33
            diamonds = available - energy - credits
            return
        }
        let minimum = Theme.Touch.minimum
        let proportionalEnergy = max(minimum, available / Self.totalRatio)
        if let preferredEnergy, available >= 3 * minimum {
            energy = min(max(proportionalEnergy, preferredEnergy), available - 2 * minimum)
            let remaining = available - energy
            credits = min(remaining - minimum,
                          max(minimum, remaining * Self.creditsRatio / (Self.creditsRatio + Self.diamondsRatio)))
            diamonds = remaining - credits
        } else {
            energy = proportionalEnergy
            credits = energy * Self.creditsRatio
            diamonds = energy * Self.diamondsRatio
        }
    }
}

private struct HUDProfile: View {
    let portrait: ProfilePortrait
    let level: Int
    let side: CGFloat
    var compact = false
    var usesMergeConsole = false
    var experience: Double?

    var body: some View {
        if usesMergeConsole && side > Theme.Touch.minimum {
            ZStack(alignment: .bottom) {
                if case .yuri = portrait {
                    Image(decorative: "MoonR4-yuri-helmet").resizable().scaledToFit()
                        .frame(width: side, height: side * 1.18)
                } else {
                    ProfilePortraitArt(portrait: portrait, side: side)
                }
                Text("Lv. \(level)")
                    .font(.system(size: side * 0.23, weight: .black, design: .rounded))
                    .foregroundStyle(Moonlight.ink)
                    .shadow(color: .white, radius: 1).shadow(color: .white, radius: 1)
                    .offset(y: side * 0.24)
            }
            .frame(width: side, height: Theme.Touch.minimum)
            .contentShape(Rectangle())
        } else {
        let portraitSide = usesMergeConsole ? side - 4 : (compact ? side - 6 : side)
        portraitArtwork(side: portraitSide)
            .background {
                Circle().fill(LinearGradient(colors: [
                    usesMergeConsole ? Color(red: 0.68, green: 0.84, blue: 0.96) : Color(red: 1, green: 0.91, blue: 0.58),
                    usesMergeConsole ? Color(red: 0.40, green: 0.54, blue: 0.82) : Color(red: 1, green: 0.64, blue: 0.57)
                ], startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                Circle().strokeBorder(usesMergeConsole ? MergeConsoleFrame.champagne : .white, lineWidth: 2)
                if let experience {
                    Circle()
                        .inset(by: 2)
                        .trim(from: 0, to: min(1, max(0, experience)))
                        .stroke(Color(red: 0.68, green: 0.44, blue: 0.19),
                                style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .padding(.top, usesMergeConsole ? 2 : 0)
            .frame(width: side, height: side, alignment: .top)
            .overlay(alignment: .bottom) {
                Text("Lv.\(level)")
                    .font(usesMergeConsole ? .system(size: side * 0.24, weight: .bold, design: .rounded).monospacedDigit()
                                           : .jua(side * 0.24))
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, compact ? 4 : 8)
                    .padding(.vertical, compact ? 1 : 2)
                    .background(usesMergeConsole ? MergeConsoleFrame.navy : Color(red: 0.54, green: 0.32, blue: 0.69),
                                in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(usesMergeConsole ? MergeConsoleFrame.champagne : .white,
                                               lineWidth: usesMergeConsole ? 1 : 2)
                    }
                    .offset(y: usesMergeConsole ? 13 : (compact ? 0 : 5))
                    .allowsHitTesting(false)
            }
            .frame(minWidth: Theme.Touch.minimum, minHeight: Theme.Touch.minimum)
            .contentShape(Rectangle())
    }

    }

    @ViewBuilder
    private func portraitArtwork(side: CGFloat) -> some View {
        if usesMergeConsole, case .yuri = portrait {
            // The product portrait with the flat mouth and eyes. Fit the helmet within the console ring.
            let artSide = side / 0.86
            Image(decorative: "yuri-face-smile")
                .resizable().scaledToFit()
                .frame(width: artSide, height: artSide)
                .offset(y: artSide * 0.065)
                .frame(width: side, height: side)
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            ProfilePortraitArt(portrait: portrait, side: side)
        }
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
    var usesMergeConsole = false
    var boardEnergy = false
    var groupsReadOnlyBalance = false
    var reclaimedSpacing: CGFloat = 0

    var body: some View {
        Group {
            if usesMergeConsole && !groupsReadOnlyBalance { moonFace } else if usesMergeConsole { consoleFace } else { legacyFace }
        }
        .frame(minHeight: Theme.Touch.minimum)
        .contentShape(Rectangle())
    }

    private var moonFace: some View {
        let height = min(44, artWidth * 0.105)
        let asset = icon == .energy ? "MoonR4-energy" : (icon == .credits ? "MoonR4-coin" : "MoonR4-gem")
        let digits = icon == .energy ? energyText : HUDBalanceFormat.boardEnergy(value)
        let side = min(width * (digits.count > 4 ? 0.26 : 0.36), height * 0.74)
        return HStack(spacing: 2) {
            Image(decorative: asset).resizable().scaledToFit()
                .frame(width: side, height: side)
                .pulse(reduced ? 0 : pulseToken)
            Text(digits)
                .font(.system(size: height * 0.53, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
        }
        .padding(.horizontal, 4)
        .frame(width: width, height: height)
        .background(Moonlight.violet.opacity(0.90),
                    in: UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 13,
                                              bottomTrailingRadius: boardEnergy ? 0 : 13,
                                              topTrailingRadius: boardEnergy ? 0 : 13))
    }

    private var legacyFace: some View {
        let height = artWidth * 0.086
        let side = artWidth * 0.0978 * (icon == .credits ? 1.05 : 1)
        let anchor = icon.artworkAnchor
        return ZStack(alignment: .leading) {
            VillageHUDStrip(colors: icon.colors, start: anchor.x, slant: icon.stripSlant)
            VStack(spacing: 0) {
                amount()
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
    }

    private var energyText: String {
        boardEnergy ? HUDBalanceFormat.boardEnergy(value) : HUDBalanceFormat.energy(value)
    }

    private var consoleFace: some View {
        let isNarrowShop = groupsReadOnlyBalance && artWidth < 300
        let isNarrowShopGem = isNarrowShop && icon == .diamonds
        let preferredArtSide: CGFloat = isNarrowShop && icon == .energy
            ? 27 : min(isNarrowShopGem ? 21 : 27, width * 0.34)
        let trailing: CGFloat = icon == .diamonds ? 8 : 4
        let digitsNeed: CGFloat = icon == .energy ? CGFloat(energyText.count) * 9 : (value.magnitude >= 100 ? 24 : 18)
        let digits = icon == .energy ? energyText.count : min(5, HUDBalanceFormat.narrowDisplay(value).count)
        let compactNumberWidth = CGFloat(digits) * 9 + 1
        let addWidth: CGFloat = showsAdd ? 16 : 0
        // The bolt has more clear padding on the right than the coin or gem.
        let itemSpacing: CGFloat = groupsReadOnlyBalance && icon != .energy ? 6 : 2
        let innerWidth = width - 4 - trailing
        // Keep the gem beside up to three digits in the narrow shop.
        let fitsArtBesideDigits = groupsReadOnlyBalance
            && (digits == 2 || (isNarrowShopGem && digits == 3))
        let artSide = fitsArtBesideDigits
            ? min(preferredArtSide, max(12, innerWidth - itemSpacing - compactNumberWidth - 1))
            : preferredArtSide
        let placesArtAboveAmount = artWidth < 300
            ? digits > 1 && innerWidth - artSide - itemSpacing - addWidth < compactNumberWidth
            : showsAdd && value.magnitude >= 10 && innerWidth - artSide - itemSpacing - addWidth < digitsNeed
        let usesNarrowCoinRow = icon == .credits && artWidth < 300 && placesArtAboveAmount
        let centersStackedBalance = isNarrowShop && icon != .energy && placesArtAboveAmount && !usesNarrowCoinRow
        let stackedInset = (4 + trailing) / 2
        let placesAddAboveAmount = artWidth < 300 && showsAdd
            && placesArtAboveAmount && innerWidth - addWidth < compactNumberWidth
        return Group {
            if usesNarrowCoinRow {
                HUDCoinRow(preferredArtSide: preferredArtSide, isReadOnly: isNarrowShop,
                           reclaimedSpacing: reclaimedSpacing) {
                    consoleCurrencyArt
                    amount(consolePointSize: isNarrowShop ? 12 : 14)
                }
            } else {
                HStack(alignment: .center, spacing: itemSpacing) {
                    if !placesArtAboveAmount {
                        consoleCurrencyArt.frame(width: artSide, height: 27)
                    }
                    amount(consolePointSize: centersStackedBalance ? 12 : 14)
                        .offset(y: centersStackedBalance ? 0.75 : 0)
                        .frame(maxWidth: groupsReadOnlyBalance ? nil : .infinity)
                    if showsAdd && !placesAddAboveAmount {
                        consolePlus
                    }
                }
            }
        }
        .padding(.leading, usesNarrowCoinRow ? 0 : (centersStackedBalance ? stackedInset : 4))
        .padding(.trailing, usesNarrowCoinRow ? 0 : (centersStackedBalance ? stackedInset : trailing))
        .frame(width: width, height: Theme.Touch.minimum)
        .overlay(alignment: .top) {
            if centersStackedBalance {
                consoleCurrencyArt.frame(width: isNarrowShopGem ? 16 : 13, height: 12)
                    .padding(.top, 6)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            if placesArtAboveAmount && !centersStackedBalance && !usesNarrowCoinRow {
                consoleCurrencyArt.frame(width: 13, height: 12)
                    .padding(.leading, 6)
                    .padding(.top, 5)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if placesAddAboveAmount {
                consolePlus
                    .padding(.top, 5)
                    .padding(.trailing, trailing)
            }
        }
        .foregroundStyle(MergeConsoleFrame.cream)
        .overlay(alignment: .bottom) {
            if let next {
                Text(stationEnergyTime(next))
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(MergeConsoleFrame.cream)
                    .lineLimit(1)
                    .padding(.bottom, 4)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .trailing) {
            if icon != .diamonds {
                Rectangle().fill(MergeConsoleFrame.cream.opacity(0.32))
                    .frame(width: 1, height: 22)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var consoleCurrencyArt: some View {
        Image(decorative: icon.asset)
            .resizable().scaledToFit()
            .opacity(icon == .energy && value == 0 ? 0.4 : 1)
            .pulse(reduced ? 0 : pulseToken)
    }

    private var consolePlus: some View {
        Circle()
            .fill(.linearGradient(colors: [Color(red: 0.75, green: 0.95, blue: 0.90), MergeConsoleFrame.mint],
                                  startPoint: .top, endPoint: .bottom))
            .overlay { Circle().strokeBorder(.white.opacity(0.65), lineWidth: 0.75) }
            .overlay {
                Image(systemName: "plus")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(MergeConsoleFrame.navy)
            }
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private func amount(consolePointSize: CGFloat = 14) -> some View {
        let compact = HUDBalanceFormat.display(value)
        let preferred = icon == .energy ? energyText :
            (value.magnitude < 100_000 ? value.formatted() : compact)
        return ViewThatFits(in: .horizontal) {
            number(preferred, consolePointSize: consolePointSize).fixedSize()
            if icon == .energy {
                number(preferred, consolePointSize: consolePointSize).minimumScaleFactor(0.55)
            } else {
                if compact != preferred { number(compact, consolePointSize: consolePointSize).fixedSize() }
                number(HUDBalanceFormat.narrowDisplay(value), consolePointSize: consolePointSize)
                    .minimumScaleFactor(0.4)
            }
        }
        .animation(reduced ? nil : .smooth(duration: 0.26), value: value)
    }

    private func number(_ label: String, consolePointSize: CGFloat) -> some View {
        Text(label)
            .font(usesMergeConsole ? .system(size: consolePointSize, weight: .bold, design: .rounded).monospacedDigit()
                                   : .jua(artWidth * 0.038))
            .lineLimit(1)
            .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
    }
}

/// Reserves the amount's ideal width before allocating the remaining space to the coin.
private struct HUDCoinRow: Layout {
    let preferredArtSide: CGFloat
    let isReadOnly: Bool
    let reclaimedSpacing: CGFloat

    private let gap: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let amount = subviews[1]
        let idealAmountWidth = amount.sizeThatFits(.unspecified).width
        let expanded = reclaimedSpacing > 0
        let leading: CGFloat = expanded ? 0.5 : (isReadOnly ? 1 : 2)
        let minimumArtSide: CGFloat = isReadOnly ? (expanded ? 14.5 : 8) : 10
        let available = max(0, bounds.width - leading - gap)
        // Keep the number away from the divider when space allows without reducing the type.
        let trailing: CGFloat = expanded ? 5
            : (isReadOnly ? 1 : min(5, max(2, available - idealAmountWidth - minimumArtSide)))
        let contentWidth = max(0, available - trailing)
        var amountBudget = max(0, contentWidth - minimumArtSide)
        if expanded {
            // Even when the parent is narrower, keep room for the existing read-only label.
            let previousBudget = max(0, bounds.width - 2 * reclaimedSpacing - gap - 2 - 8)
            let previousWidth = amount.sizeThatFits(.init(width: previousBudget, height: nil)).width
            amountBudget = min(contentWidth, max(amountBudget, previousWidth))
        }
        let amountWidth = min(idealAmountWidth, amountBudget)
        let coinSide = min(preferredArtSide, contentWidth - amountWidth)
        let left = bounds.minX + leading + (contentWidth - coinSide - amountWidth) / 2

        subviews[0].place(at: CGPoint(x: left, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: coinSide, height: coinSide))
        amount.place(at: CGPoint(x: left + coinSide + gap, y: bounds.midY), anchor: .leading,
                     proposal: ProposedViewSize(width: amountWidth, height: nil))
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


private struct MergeConsoleOrderPanelHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var mergeConsoleOrderPanelHeight: CGFloat? {
        get { self[MergeConsoleOrderPanelHeightKey.self] }
        set { self[MergeConsoleOrderPanelHeightKey.self] = newValue }
    }
}

/// Inset-only ornament. The caller owns the frame, content padding and input region.
struct MergeConsoleFrame: View {
    enum Rail { case corners, wide }

    static let navy = Color(red: 0.19, green: 0.14, blue: 0.39)
    static let cream = Color(red: 1, green: 0.96, blue: 0.83)
    static let champagne = Color(red: 0.86, green: 0.72, blue: 0.60)
    static let mint = Color(red: 0.52, green: 0.79, blue: 0.77)

    let radius: CGFloat
    var rail: Rail = .corners
    var fill: Color = Self.navy

    var body: some View {
        let rim = RoundedRectangle(cornerRadius: radius)
        rim.fill(fill)
            .overlay {
                rim.strokeBorder(
                    LinearGradient(colors: [
                        Color(red: 1, green: 0.93, blue: 0.83), Self.champagne,
                        Color(red: 0.68, green: 0.48, blue: 0.39), Self.champagne
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 5
                )
            }
            .overlay {
                rim.inset(by: 1).strokeBorder(Self.cream.opacity(0.75), lineWidth: 1)
                rim.inset(by: 4).strokeBorder(Self.cream.opacity(0.62), lineWidth: 1)
            }
            .overlay {
                if rail == .wide {
                    HStack {
                        inlay(width: 28, height: 3)
                        Spacer(minLength: 0)
                        inlay(width: 28, height: 3)
                    }
                    .padding(.horizontal, radius + 6)
                    .padding(.top, 1)
                    .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    corner(alignment: .topLeading, angle: -45)
                    corner(alignment: .topTrailing, angle: 45)
                    corner(alignment: .bottomLeading, angle: 45)
                    corner(alignment: .bottomTrailing, angle: -45)
                }
            }
            .shadow(color: Self.navy.opacity(0.22), radius: 3, y: 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func corner(alignment: Alignment, angle: Double) -> some View {
        inlay(width: 11, height: 3.5)
            .rotationEffect(.degrees(angle))
            .frame(width: radius, height: radius)
            .padding(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private func inlay(width: CGFloat, height: CGFloat) -> some View {
        Capsule()
            .fill(Self.mint)
            .overlay { Capsule().strokeBorder(.white.opacity(0.68), lineWidth: 0.75) }
            .frame(width: width, height: height)
    }
}

struct MergeConsoleBadge: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .lineLimit(1)
            .foregroundStyle(MergeConsoleFrame.cream)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(MergeConsoleFrame.navy, in: Capsule())
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
