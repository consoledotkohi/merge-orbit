import SwiftUI

/// Station actions share artwork alignment and a clay button face.
/// Supply a parent width to use it in either a compact row or an equal-width toolbar.
struct ToyPlanetButton: View {
    enum Kind {
        case storage, tidy, village, shop

        var title: LocalizedStringKey {
            switch self {
            case .storage: "창고"
            case .tidy: "정리"
            case .village: "마을"
            case .shop: "상점"
            }
        }

        fileprivate var asset: String {
            switch self {
            case .storage: "toy-planet-storage"
            case .tidy: "toy-planet-tidy"
            case .village: "toy-planet-village"
            case .shop: "toy-planet-hud-shop-bag"
            }
        }

        // The shop art has a tighter alpha mask than the village art.
        fileprivate var navigationArtworkScale: CGFloat? {
            switch self {
            case .shop: 0.85
            case .village: 0.90
            default: nil
            }
        }

        fileprivate var face: Color {
            switch self {
            case .storage: Color(red: 0.58, green: 0.91, blue: 0.67)
            case .tidy: Color(red: 1, green: 0.84, blue: 0.39)
            case .village, .shop: Color(red: 0.99, green: 0.63, blue: 0.78)
            }
        }
    }

    @ScaledMetric(relativeTo: .caption) private var labelSize = 16.0
    let kind: Kind
    var compact = false
    var iconOnly = false
    var badge: String? = nil
    var highlighted = false
    var faceInset: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let pointSize = min(labelSize, 20)
            GeometryReader { proxy in
                if iconOnly {
                    let navigationScale = kind.navigationArtworkScale
                    let side = min(proxy.size.width * (navigationScale ?? 0.90), proxy.size.height * 0.96)
                    let offset: CGSize = if navigationScale != nil {
                        CGSize(width: kind == .village ? proxy.size.width * 0.003 : 0,
                               height: proxy.size.height * 0.01)
                    } else {
                        CGSize(width: 0, height: badge == nil ? 0 : 2)
                    }
                    Image(decorative: kind.asset)
                        .resizable().scaledToFit()
                        .frame(width: side, height: side)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(offset)
                } else {
                    let labelHeight = ceil(pointSize * 1.25)
                    let artHeight = max(0, proxy.size.height - labelHeight - 13)
                    let canvas = min(proxy.size.width * 0.88, artHeight / 0.74, compact ? 70 : 83)
                    VStack(spacing: 0) {
                        Color.clear.frame(height: artHeight)
                            .overlay {
                                Image(kind.asset)
                                    .resizable().scaledToFit()
                                    .frame(width: canvas, height: canvas)
                                    .accessibilityHidden(true)
                            }
                        Text(kind.title)
                            .font(.jua(pointSize))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(height: labelHeight)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .offset(y: -1)
                }
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
            .background {
                let shape = RoundedRectangle(cornerRadius: compact ? 19 : 22).inset(by: faceInset)
                shape.fill(kind.face)
                    .overlay {
                        shape.fill(.linearGradient(colors: [.white.opacity(0.46), .clear],
                                                   startPoint: .top, endPoint: .bottom))
                    }
                    .overlay {
                        shape.strokeBorder(
                            .linearGradient(colors: [.white.opacity(0.72), .clear,
                                                     ToyPlanetSurface.ink.opacity(0.19)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 5
                        )
                        .blur(radius: 3)
                        .clipShape(shape)
                    }
                    .overlay {
                        if highlighted {
                            shape.strokeBorder(ToyPlanetSurface.ink, lineWidth: 2)
                        }
                    }
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.16), radius: 3, y: 3)
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                        .lineLimit(kind == .storage ? 1 : nil)
                        .minimumScaleFactor(kind == .storage ? 0.8 : 1)
                        .foregroundStyle(ToyPlanetSurface.ink)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.white, in: Capsule())
                        .padding(4)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(kind.title)
        .accessibilityValue(badge ?? "")
    }

    private struct PressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.brightness(configuration.isPressed ? -0.08 : 0)
        }
    }
}

enum ToyPlanetSurface {
    static let ink = Color(red: 0.28, green: 0.16, blue: 0.40)
    static let edge = Color(red: 0.74, green: 0.54, blue: 0.77)
    static let cream = Color(red: 1, green: 0.97, blue: 0.90)
    static let rose = Color(red: 0.98, green: 0.88, blue: 0.92)
}
