import SwiftUI
import MergeOrbitCore

struct StationHUD: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let store: GameStore
    let width: CGFloat
    var spacing: CGFloat = 4
    var showsMultiplier = false
    var onProfile: (() -> Void)?
    var onEnergy: (() -> Void)?
    var onMatter: (() -> Void)?
    var closeLabel = "닫기"
    var onClose: (() -> Void)?

    private let touchSide: CGFloat = 44
    private let energyWithMultiplierWidth: CGFloat = 68
    private var chipCount: CGFloat { onClose == nil ? 4 : 5 }

    private var hasMultiplier: Bool { showsMultiplier && store.game.availableMultipliers.count > 1 }
    private var availableWidth: CGFloat { width - (chipCount - 1) * spacing - (onClose == nil ? 0 : touchSide) }
    private var energyGroupWidth: CGFloat {
        max(availableWidth / 4, hasMultiplier ? touchSide + energyWithMultiplierWidth : touchSide)
    }
    private var chipWidth: CGFloat { (availableWidth - energyGroupWidth) / 3 }

    private var energyWidth: CGFloat { energyGroupWidth - (hasMultiplier ? touchSide : 0) }

    var body: some View {
        HStack(spacing: spacing) {
            control(onProfile) {
                Chip(icon: .level, value: store.game.station.level)
                    .overlay(alignment: .bottom) {
                        ProgressView(value: Double(store.game.station.experience),
                                     total: Double(store.game.station.experiencePerLevel))
                            .tint(Theme.selection).padding(.horizontal, 12)
                            .padding(.bottom, 4)
                            .allowsHitTesting(false)
                    }
            }
            .frame(width: chipWidth)
            .accessibilityLabel("레벨 \(store.game.station.level)")

            // M2 에너지 칸 + M2a 배수 토글
            HStack(spacing: 0) {
                control(onEnergy) {
                    Chip(
                        icon: .energy,
                        value: store.game.energy.current,
                        dimmed: store.game.energy.current == 0,
                        next: store.game.energy.timeUntilNext(now: store.now),
                        showsFace: false
                    )
                    .pulse(reduced ? 0 : store.energyBumpToken)
                }
                .frame(width: energyWidth)
                .accessibilityLabel("에너지 \(store.game.energy.current), 최대 \(Energy.capacity)")
                .accessibilityHint(onEnergy == nil ? "" : "에너지 충전 열기")
                if hasMultiplier {
                    Button { store.cycleMultiplier() } label: {
                        Text("x\(store.game.multiplier.rawValue)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(ToyPlanetSurface.ink)
                            .frame(width: touchSide, height: Chip.faceHeight)
                            .frame(height: touchSide)
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(ToyPlanetSurface.edge.opacity(0.45))
                                    .frame(width: 1, height: 16)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("생산 배수")
                    .accessibilityValue("\(store.game.multiplier.rawValue)배")
                }
            }
            .background {
                Capsule()
                    .fill(ToyPlanetSurface.cream)
                    .frame(height: Chip.faceHeight)
            }

            Chip(icon: .credits, value: store.game.station.credits)
                .accessibilityElement(children: .ignore)
                .frame(width: chipWidth)
                .accessibilityLabel("금화 \(store.game.station.credits)")
            control(onMatter) {
                Chip(icon: .diamonds, value: store.game.station.darkMatter)
            }
            .frame(width: chipWidth)
            .accessibilityLabel("다이아 \(store.game.station.darkMatter)")
            if let onClose {
                CloseButton(label: closeLabel, size: .compact, action: onClose)
            }
        }
        .buttonStyle(ClayPressStyle(depth: 0))
    }

    @ViewBuilder
    private func control<Label: View>(_ action: (() -> Void)?, @ViewBuilder label: () -> Label) -> some View {
        if let action {
            Button(action: action, label: label)
        } else {
            label().accessibilityElement(children: .ignore)
        }
    }
}

private enum HUDIcon {
    case level, energy, credits, diamonds

    var asset: String {
        switch self {
        case .level: "toy-planet-hud-star"
        case .energy: "toy-planet-hud-bolt"
        case .credits: Currency.credits.icon
        case .diamonds: Currency.darkMatter.icon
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
        case .level: CGSize(width: -0.2, height: -0.9)
        case .energy: CGSize(width: 0, height: 0.8)
        case .credits: CGSize(width: -0.1, height: -0.3)
        case .diamonds: CGSize(width: 0, height: -0.4)
        }
    }
}

private struct Chip: View {
    static let faceHeight: CGFloat = 36
    private static let iconSlot: CGFloat = 26
    private static let inset: CGFloat = 3
    private static let gap: CGFloat = 2
    private static let numberSize: CGFloat = 15
    private static let compactNumberSize: CGFloat = 10.5

    @Environment(\.accessibilityReduceMotion) private var reduced
    let icon: HUDIcon
    let value: Int
    var dimmed = false
    var next: TimeInterval?
    var showsFace = true

    private func number(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
    }

    private var label: some View {
        let display = icon.isBalance ? HUDBalanceFormat.display(value) : value.formatted()
        let narrow = icon.isBalance ? HUDBalanceFormat.narrowDisplay(value) : display
        return ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
            number("0", size: Self.numberSize).hidden().accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                number(display, size: Self.numberSize).fixedSize()
                number(display, size: Self.compactNumberSize).fixedSize()
                number(narrow, size: Self.compactNumberSize)
                    .fontWidth(.condensed)
                    .fixedSize()
            }
            .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
            .animation(reduced ? nil : .smooth(duration: 0.26), value: value)
        }
        .foregroundStyle(ToyPlanetSurface.ink)
    }

    var body: some View {
        HStack(spacing: Self.gap) {
            Image(icon.asset)
                .resizable().scaledToFit()
                .frame(width: icon.artworkSide, height: icon.artworkSide)
                .offset(icon.opticalOffset)
                .frame(width: Self.iconSlot, height: Self.iconSlot)
                .opacity(dimmed ? 0.4 : 1)
                .accessibilityHidden(true)
            label
        }
        .padding(.horizontal, Self.inset)
        .frame(minWidth: 44, maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.faceHeight)
        .overlay(alignment: .bottomLeading) {
            if let next {
                Text(stationEnergyTime(next))
                    .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.leading, Self.inset + Self.iconSlot + Self.gap)
                    .padding(.trailing, Self.inset)
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .allowsHitTesting(false)
            }
        }
        .background(ToyPlanetSurface.cream.opacity(showsFace ? 1 : 0), in: Capsule())
        .frame(height: 44)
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
