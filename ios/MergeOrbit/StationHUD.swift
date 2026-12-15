import SwiftUI
import MergeOrbitCore

struct StationHUD: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let store: GameStore
    let width: CGFloat
    var spacing: CGFloat = 4
    var onProfile: (() -> Void)?
    var onEnergy: (() -> Void)?
    var onMatter: (() -> Void)?
    var closeLabel = "닫기"
    var onClose: (() -> Void)?

    private let touchSide: CGFloat = 44
    private var chipCount: CGFloat { onClose == nil ? 4 : 5 }

    private var narrow: Bool { width < 390 || onClose != nil }
    private var hasMultiplier: Bool { onEnergy != nil && store.game.availableMultipliers.count > 1 }
    private var availableWidth: CGFloat { width - (chipCount - 1) * spacing - (onClose == nil ? 0 : touchSide) }
    private var energyGroupWidth: CGFloat {
        max(availableWidth / 4, hasMultiplier ? 2 * touchSide : touchSide)
    }
    private var chipWidth: CGFloat { (availableWidth - energyGroupWidth) / 3 }

    private var showsFullBalances: Bool { onEnergy == nil }
    private var currencyIconSize: CGFloat { showsFullBalances ? min(28, chipWidth * 0.32) : 28 }

    var body: some View {
        HStack(spacing: spacing) {
            control(onProfile) {
                Chip(narrow: narrow, icon: "toy-planet-hud-star", value: store.game.station.level)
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
                        narrow: narrow,
                        icon: "toy-planet-hud-bolt",
                        value: store.game.energy.current,
                        dimmed: store.game.energy.current == 0,
                        next: store.game.energy.timeUntilNext(now: store.now),
                        iconSize: hasMultiplier && energyGroupWidth < 110 ? 16 : 28,
                        showsFace: false
                    )
                    .pulse(reduced ? 0 : store.energyBumpToken)
                }
                .frame(width: energyGroupWidth - (hasMultiplier ? touchSide : 0))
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

            Chip(narrow: narrow, icon: Currency.credits.icon, value: store.game.station.credits,
                 iconSize: currencyIconSize, showsFullValue: showsFullBalances)
                .accessibilityElement(children: .ignore)
                .frame(width: chipWidth)
                .accessibilityLabel("금화 \(store.game.station.credits)")
            control(onMatter) {
                Chip(narrow: narrow, icon: Currency.darkMatter.icon, value: store.game.station.darkMatter,
                     iconSize: currencyIconSize, showsFullValue: showsFullBalances)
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

private struct Chip: View {
    static let faceHeight: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduced
    let narrow: Bool
    let icon: String
    let value: Int
    var dimmed = false
    var next: TimeInterval?
    var iconSize: CGFloat = 28
    var showsFace = true
    var showsFullValue = false

    private static let numberSize: CGFloat = 15
    private static let minimumNumberScale: CGFloat = 0.7

    private var displayValue: String {
        if value >= 10_000_000_000_000_000 { return "\(value / 10_000_000_000_000_000)경" }
        if value >= 1_000_000_000_000 { return "\(value / 1_000_000_000_000)조" }
        if value >= 100_000_000 { return "\(value / 100_000_000)억" }
        if value >= 10_000 { return "\(value / 10_000)만" }
        return String(value)
    }

    // Keep full values in the controls' accessibility labels. The short fallback
    // keeps a leading digit and its magnitude when even the compact value is too wide.
    private var shortestValue: String {
        let digits = String(value.magnitude)
        let sign = value < 0 ? "-" : ""
        return "\(sign)\(digits.prefix(1))e\(digits.count - 1)"
    }

    private func number(_ value: String, size: CGFloat) -> some View {
        Text(value)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    var body: some View {
        HStack(spacing: narrow ? 1 : 3) {
            Image(icon).resizable()
                .frame(width: iconSize, height: iconSize)
                .opacity(dimmed ? 0.4 : 1)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Group {
                    if showsFullValue {
                        Text(value.formatted())
                            .font(.system(size: Self.numberSize, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.1)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            number(displayValue, size: Self.numberSize)
                            number(displayValue, size: Self.numberSize * Self.minimumNumberScale)
                            number(shortestValue, size: Self.numberSize * Self.minimumNumberScale)
                        }
                    }
                }
                .foregroundStyle(ToyPlanetSurface.ink)
                .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
                .animation(reduced ? nil : .smooth(duration: 0.26), value: value)
                if let next {
                    Text(stationEnergyTime(next))
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(ToyPlanetSurface.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .padding(.leading, narrow ? 0 : 1)
        .padding(.trailing, narrow ? 1 : 4)
        .frame(minWidth: 44, maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.faceHeight)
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
