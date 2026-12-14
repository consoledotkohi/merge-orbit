import SwiftUI

/// The three B actions share artwork alignment and a clay button face.
/// Supply a parent width to use it in either a compact row or an equal-width toolbar.
struct ToyPlanetButton: View {
    enum Kind {
        case storage, tidy, village

        var title: LocalizedStringKey {
            switch self {
            case .storage: "창고"
            case .tidy: "정리"
            case .village: "마을"
            }
        }

        fileprivate var asset: String {
            switch self {
            case .storage: "toy-planet-storage"
            case .tidy: "toy-planet-tidy"
            case .village: "toy-planet-village"
            }
        }

        fileprivate var palette: (top: Color, bottom: Color, base: Color) {
            switch self {
            case .storage: (Color(red: 0.64, green: 0.91, blue: 0.77),
                            Color(red: 0.39, green: 0.79, blue: 0.61),
                            Color(red: 0.22, green: 0.60, blue: 0.45))
            case .tidy: (Color(red: 1, green: 0.89, blue: 0.48),
                         Color(red: 0.95, green: 0.75, blue: 0.30),
                         Color(red: 0.78, green: 0.57, blue: 0.17))
            case .village: (Color(red: 1, green: 0.65, blue: 0.80),
                            Color(red: 0.94, green: 0.48, blue: 0.68),
                            Color(red: 0.72, green: 0.29, blue: 0.49))
            }
        }
    }

    @ScaledMetric(relativeTo: .caption) private var labelSize = 12.0
    let kind: Kind
    var compact = false
    var badge: String? = nil
    var highlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let pointSize = min(labelSize, 20)
            VStack(spacing: 2) {
                let canvas: CGFloat = compact ? 48 : 50
                Color.clear
                    .frame(height: canvas * 0.79)
                    .overlay {
                        Image(kind.asset)
                            .resizable()
                            .frame(width: canvas, height: canvas)
                            .accessibilityHidden(true)
                    }
                Text(kind.title)
                    .font(.system(size: pointSize, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: ceil(pointSize * 1.25))
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .padding(.top, !compact && pointSize == 20 ? 3.5 : 2.5)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
            .background {
                let shape = RoundedRectangle(cornerRadius: compact ? 17 : 20)
                let palette = kind.palette
                shape.fill(palette.base)
                    .overlay(alignment: .top) {
                        shape.fill(.linearGradient(colors: [palette.top, palette.bottom],
                                                   startPoint: .top, endPoint: .bottom))
                            .padding(.bottom, 4)
                    }
                    .overlay(shape.strokeBorder(highlighted ? ToyPlanetSurface.ink : .white.opacity(0.5),
                                                lineWidth: highlighted ? 2 : 1))
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(ToyPlanetSurface.ink)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.white, in: Capsule())
                        .padding(2)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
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
