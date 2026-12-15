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
    private var chipCount: CGFloat { onClose == nil ? 4 : 5 }

    private var narrow: Bool { chipWidth < 90 }
    private var hasMultiplier: Bool { showsMultiplier && store.game.availableMultipliers.count > 1 }
    private var availableWidth: CGFloat { width - (chipCount - 1) * spacing - (onClose == nil ? 0 : touchSide) }
    private var energyGroupWidth: CGFloat {
        max(availableWidth / 4, hasMultiplier ? 2 * touchSide : touchSide)
    }
    private var chipWidth: CGFloat { (availableWidth - energyGroupWidth) / 3 }

    private var chipIconSize: CGFloat { iconSize(in: chipWidth) }
    private var energyWidth: CGFloat { energyGroupWidth - (hasMultiplier ? touchSide : 0) }

    private func iconSize(in width: CGFloat) -> CGFloat {
        min(28, floor(width * 0.34))
    }

    var body: some View {
        HStack(spacing: spacing) {
            control(onProfile) {
                Chip(narrow: narrow, icon: "toy-planet-hud-star", value: store.game.station.level,
                     iconSize: chipIconSize)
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
                        iconSize: iconSize(in: energyWidth),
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

            Chip(narrow: narrow, icon: Currency.credits.icon, value: store.game.station.credits,
                 iconSize: chipIconSize)
                .accessibilityElement(children: .ignore)
                .frame(width: chipWidth)
                .accessibilityLabel("금화 \(store.game.station.credits)")
            control(onMatter) {
                Chip(narrow: narrow, icon: Currency.darkMatter.icon, value: store.game.station.darkMatter,
                     iconSize: chipIconSize)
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

    private static let numberSize: CGFloat = 15
    private static let minimumNumberScale: CGFloat = 0.7

    private var compactValue: String {
        let magnitude = value.magnitude
        let sign = value < 0 ? "-" : ""
        switch magnitude {
        case 10_000_000_000_000_000...: return "\(sign)\(magnitude / 10_000_000_000_000_000)경"
        case 1_000_000_000_000...: return "\(sign)\(magnitude / 1_000_000_000_000)조"
        case 100_000_000...: return "\(sign)\(magnitude / 100_000_000)억"
        case 10_000...: return "\(sign)\(magnitude / 10_000)만"
        default: return value.formatted()
        }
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
                ViewThatFits(in: .horizontal) {
                    number(value.formatted(), size: Self.numberSize)
                    number(value.formatted(), size: Self.numberSize * Self.minimumNumberScale)
                    number(compactValue, size: Self.numberSize)
                    Text(compactValue)
                        .font(.system(size: Self.numberSize * Self.minimumNumberScale,
                                      weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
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
