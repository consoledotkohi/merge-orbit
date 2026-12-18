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
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    let store: GameStore
    let width: CGFloat
    var spacing: CGFloat = 4
    var showsMultiplier = false
    var onProfile: (() -> Void)?
    var onEnergy: (() -> Void)?
    var onMatter: (() -> Void)?
    var isNavigationCurrent: () -> Bool = { false }
    var closeLabel = "닫기"
    var onClose: (() -> Void)?
    var creditsOverride: Int? = nil
    var onCreditsCenterChange: ((CGPoint) -> Void)? = nil
    var onCredits: (() -> Void)?
    var isCreditsCurrent: () -> Bool = { false }
    var creditsFocus: AccessibilityFocusState<CreditsFocus?>.Binding?

    private var hasMultiplier: Bool { showsMultiplier && store.game.availableMultipliers.count > 1 }

    private var acceptsHUDInput: Bool {
        scenePhase == .active && UIApplication.shared.applicationState == .active
            && !store.isEnergyPanelOpen && !store.isStorageOpen
            && store.starlightLensPosition == nil && store.cutscene == nil
            && store.levelUp == nil && store.affinityNotice == nil
    }

    var body: some View {
        let reservedControls = (hasMultiplier ? 1 : 0) + (onClose == nil ? 0 : 1)
        let gapCount = onClose == nil ? 3 : 4
        let creditsInset = onCredits == nil ? 0 : max(0, 8 - spacing)
        let chipSpace = width - CGFloat(gapCount) * spacing - CGFloat(reservedControls) * Chip.touchSide
            - 2 * creditsInset
        let layout = HUDChipLayout(availableWidth: chipSpace)
        HStack(spacing: spacing) {
            navigationChip(.profile(width: layout.counterWidth), hint: "프로필 열기", action: onProfile) {
                Chip(icon: .level, value: store.game.station.level,
                     width: layout.counterWidth, iconSlot: layout.iconSlot,
                     portrait: store.game.station.profilePortrait,
                     experience: Double(store.game.station.experience) /
                        Double(max(1, store.game.station.experiencePerLevel)))
            }
            .accessibilityLabel("레벨 \(store.game.station.level)")
            .accessibilityValue("\(store.game.station.profilePortrait.name), 경험치 \(store.game.station.experience) / \(store.game.station.experiencePerLevel)")

            energyControls(layout)
                .background {
                    Capsule()
                        .fill(HUDIcon.energy.face)
                        .frame(height: Chip.faceHeight)
                }

            creditsChip(layout)
                .padding(.horizontal, creditsInset)
            navigationChip(.diamonds(width: layout.balanceWidth), hint: "상점 다이아 탭 열기", action: onMatter) {
                Chip(icon: .diamonds, value: store.game.station.darkMatter,
                     width: layout.balanceWidth, iconSlot: layout.iconSlot)
            }
            .accessibilityLabel("다이아 \(store.game.station.darkMatter)")
            if let onClose {
                CloseButton(label: closeLabel, size: .compact, action: onClose)
            }
        }
    }

    @ViewBuilder
    private func creditsChip(_ layout: HUDChipLayout) -> some View {
        let credits = creditsOverride ?? store.game.station.credits
        let chip = Chip(icon: .credits, value: credits, width: layout.balanceWidth, iconSlot: layout.iconSlot)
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
            BoundedButton(actionID: layout.balanceWidth, style: ClayPressStyle(depth: 0),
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

    private func energyControls(_ layout: HUDChipLayout) -> some View {
        let options = store.game.availableMultipliers
        let value = store.game.multiplier
        let showsToggle = hasMultiplier
        // Use only width left over after reserving the existing artwork slot and three digits.
        let minimumEnergyWidth = max(Chip.touchSide, layout.iconSlot + Chip.horizontalChrome + HUDChipLayout.counterDigits)
        let gap = showsToggle ? min(8, max(0, layout.counterWidth - minimumEnergyWidth)) : 0
        let energyWidth = layout.counterWidth - gap

        return HStack(spacing: gap) {
            let chip = Chip(
                icon: .energy,
                value: store.game.energy.current,
                width: energyWidth,
                iconSlot: layout.iconSlot,
                dimmed: store.game.energy.current == 0,
                next: store.game.energy.timeUntilNext(now: store.now),
                showsFace: false
            )
            .pulse(reduced ? 0 : store.energyBumpToken)
            Group {
                if let onEnergy {
                    BoundedButton(actionID: EnergyAction.panel(width: energyWidth, hasMultiplier: showsToggle),
                                  style: ClayPressStyle(depth: 0),
                                  isCurrent: { acceptsHUDInput && hasMultiplier == showsToggle },
                                  action: onEnergy) {
                        chip
                    }
                } else {
                    chip.accessibilityElement(children: .ignore)
                }
            }
            .accessibilityLabel("에너지 \(store.game.energy.current), 최대 \(Energy.capacity)")
            .accessibilityHint(onEnergy == nil ? "" : "에너지 충전 열기")

            if showsToggle {
                BoundedButton(actionID: EnergyAction.multiplier(width: energyWidth, options: options, value: value),
                              style: ClayPressStyle(depth: 0),
                              isCurrent: {
                                  acceptsHUDInput && hasMultiplier
                                      && store.game.availableMultipliers == options && store.game.multiplier == value
                              },
                              action: { store.cycleMultiplier() }) {
                    Text("×\(value.rawValue)")
                        .font(Font(Chip.numberFont))
                        .foregroundStyle(ToyPlanetSurface.ink)
                        .frame(width: 34, height: 28)
                        .background {
                            ClaySurface(radius: 12, tone: value == .x1 ? .gray : .selected, elevation: .low)
                        }
                        .offset(y: -0.5)
                        .frame(width: Chip.touchSide, height: Chip.touchSide)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("생산 배수")
                .accessibilityValue("\(value.rawValue)배")
            }
        }
    }

    private enum NavigationAction: Hashable {
        case profile(width: CGFloat)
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

struct CreditsPopover: View {
    let balance: Int
    let current: OrderBatchProgress
    let previous: OrderBatchCompletion?
    let focus: AccessibilityFocusState<CreditsFocus?>.Binding
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ClayPopupHeader(spacing: 8, close: CloseButton(label: "주문 묶음 수익 닫기", size: .compact,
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
        .padding(12)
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
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(label).font(.jua(.footnote)).fixedSize()
                Spacer(minLength: 0)
                number(value).fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.jua(.footnote))
                number(value)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private func number(_ value: String) -> some View {
        Text(value).font(Font(Chip.numberFont))
    }
}

private enum HUDIcon {
    case level, energy, credits, diamonds

    var asset: String? {
        switch self {
        case .level: nil
        case .energy: "toy-planet-hud-bolt"
        case .credits: Currency.credits.icon
        case .diamonds: Currency.darkMatter.icon
        }
    }

    var face: Color {
        switch self {
        case .level: Color(red: 1, green: 0.96, blue: 0.88)
        case .energy: Color(red: 0.91, green: 0.97, blue: 0.92)
        case .credits: Color(red: 1, green: 0.94, blue: 0.80)
        case .diamonds: Color(red: 0.95, green: 0.91, blue: 1)
        }
    }

    var isBalance: Bool { self == .credits || self == .diamonds }

    // Calibrated from the 2x/3x artwork alpha bounds and chroma-weighted center.
    // The square image scales uniformly inside one shared optical slot.
    var artworkSide: CGFloat {
        switch self {
        case .level, .credits: 21
        case .energy: 24
        case .diamonds: 24
        }
    }

    var opticalOffset: CGSize {
        switch self {
        case .level: .zero
        case .energy: CGSize(width: 0, height: 0.8)
        case .credits: CGSize(width: -0.1, height: -0.3)
        case .diamonds: CGSize(width: 0, height: -0.4)
        }
    }
}

@MainActor
private struct HUDChipLayout {
    let availableWidth: CGFloat

    // Reserve the longest ordinary balance and the widest energy value before placing any text.
    static let balanceDigits = ceil(Chip.textWidth("999.9m"))
    static let counterDigits = ceil(Chip.textWidth("999"))

    var iconSlot: CGFloat {
        let spacePerChip = (availableWidth - 2 * (Self.balanceDigits + Self.counterDigits)) / 4
        return min(22, max(12, floor(spacePerChip - Chip.horizontalChrome)))
    }

    var balanceWidth: CGFloat {
        max(availableWidth / 4, Self.balanceDigits + iconSlot + Chip.horizontalChrome)
    }

    var counterWidth: CGFloat { availableWidth / 2 - balanceWidth }
}

private struct Chip: View {
    static let touchSide: CGFloat = 44
    static let faceHeight: CGFloat = 36
    private static let inset: CGFloat = 4
    private static let gap: CGFloat = 2
    static let horizontalChrome = 2 * inset + gap
    static let numberFont: UIFont = {
        let font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .heavy)
        guard let rounded = font.fontDescriptor.withDesign(.rounded) else { return font }
        return UIFont(descriptor: rounded, size: font.pointSize)
    }()

    static func textWidth(_ text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: numberFont]).width
    }

    @Environment(\.accessibilityReduceMotion) private var reduced
    let icon: HUDIcon
    let value: Int
    let width: CGFloat
    let iconSlot: CGFloat
    var portrait: ProfilePortrait?
    var experience: Double?
    var dimmed = false
    var next: TimeInterval?
    var showsFace = true

    private var numberWidth: CGFloat {
        let available = width - iconSlot - Self.horizontalChrome
        let reserved = icon.isBalance ? HUDChipLayout.balanceDigits : HUDChipLayout.counterDigits + 4
        return min(available, reserved)
    }

    private var display: String {
        guard icon.isBalance else { return value.formatted() }
        let amount = HUDBalanceFormat.display(value)
        return Self.textWidth(amount) <= numberWidth ? amount : HUDBalanceFormat.narrowDisplay(value)
    }

    var body: some View {
        let artScale = iconSlot / 26
        HStack(spacing: Self.gap) {
            Group {
                if let portrait {
                    ProfilePortraitArt(portrait: portrait, side: iconSlot)
                } else if let asset = icon.asset {
                    Image(asset)
                        .resizable().scaledToFit()
                        .frame(width: icon.artworkSide * artScale, height: icon.artworkSide * artScale)
                        .offset(x: icon.opticalOffset.width * artScale, y: icon.opticalOffset.height * artScale)
                }
            }
            .frame(width: iconSlot, height: iconSlot)
            .overlay {
                if let experience {
                    Circle()
                        .stroke(ToyPlanetSurface.edge.opacity(0.45), lineWidth: 1)
                    Circle()
                        .trim(from: 0, to: min(1, max(0, experience)))
                        .stroke(Color(red: 0.68, green: 0.44, blue: 0.19),
                                style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .opacity(dimmed ? 0.4 : 1)
            .accessibilityHidden(true)
            VStack(spacing: 1) {
                Text(display)
                    .font(Font(Self.numberFont))
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
                    .animation(reduced ? nil : .smooth(duration: 0.26), value: value)

                if let next {
                    Text(stationEnergyTime(next))
                        .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .frame(width: numberWidth)
        }
        .padding(.horizontal, Self.inset)
        .frame(width: width, height: Self.faceHeight)
        .background(icon.face.opacity(showsFace ? 1 : 0), in: Capsule())
        .frame(height: Self.touchSide)
        .contentShape(Rectangle())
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
