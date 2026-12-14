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

        fileprivate var bodyAsset: String {
            switch self {
            case .storage: "clay-control-mint"
            case .tidy: "clay-control-yellow"
            case .village: "clay-control-pink"
            }
        }
    }

    @ScaledMetric(relativeTo: .caption) private var labelSize = 14.0
    let kind: Kind
    var compact = false
    var badge: String? = nil
    var highlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let pointSize = min(labelSize, 20)
            GeometryReader { proxy in
                let labelHeight = ceil(pointSize * 1.25)
                let artHeight = max(0, proxy.size.height - labelHeight - 11)
                let canvas = min(proxy.size.width * 0.88, artHeight / 0.77, compact ? 57 : 76)
                VStack(spacing: 0) {
                    Color.clear.frame(height: artHeight)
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
                        .frame(height: labelHeight)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
            .background {
                Image(decorative: kind.bodyAsset)
                    .resizable(capInsets: EdgeInsets(top: 16, leading: 17, bottom: 16, trailing: 17))
                    .overlay {
                        if highlighted {
                            RoundedRectangle(cornerRadius: 18).strokeBorder(ToyPlanetSurface.ink, lineWidth: 2)
                        }
                    }
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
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
