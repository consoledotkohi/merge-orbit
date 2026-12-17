import SwiftUI

/// Station actions share artwork alignment and a clay button face.
/// Supply a parent width to use it in either a compact row or an equal-width toolbar.
struct ToyPlanetButton: View {
    enum Kind {
        case storage, tidy, mixer, village, catalog, shop, merge, wardrobe

        var title: LocalizedStringKey {
            switch self {
            case .storage: "창고"
            case .tidy: "정리"
            case .mixer: "온실 믹서기"
            case .village: "마을"
            case .catalog: "도감"
            case .shop: "상점"
            case .merge: "머지"
            case .wardrobe: "옷장"
            }
        }

        fileprivate var asset: String? {
            switch self {
            case .storage: "toy-planet-storage"
            case .tidy: "toy-planet-tidy"
            case .mixer: nil
            case .village: "toy-planet-village"
            case .catalog: "clay-catalog"
            case .shop: "toy-planet-hud-shop-bag"
            case .merge: "clay-merge"
            case .wardrobe: "clay-outfit"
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

        // Tab artwork uses the same visible width despite the assets' transparent margins.
        fileprivate var tabArtwork: (scale: CGFloat, baseline: CGFloat) {
            switch self {
            case .catalog: (43.5 / 38, 0.3)
            case .shop: (47.4 / 38, 0.4)
            case .merge: (43.1 / 38, 0)
            case .wardrobe: (45.4 / 38, 0.8)
            default: (1, 0)
            }
        }

        fileprivate var tone: ClaySurface.Tone {
            switch self {
            case .storage: .mint
            case .tidy, .mixer, .merge: .gold
            case .village, .catalog, .shop, .wardrobe: .selected
            }
        }
    }

    struct LabeledSize {
        let width: CGFloat
        let height: CGFloat
        var artwork: CGFloat = 34
        var label: CGFloat = 15
    }

    @ScaledMetric(relativeTo: .caption) private var labelSize = 16.0
    let kind: Kind
    var compact = false
    var iconOnly = false
    var badge: String? = nil
    var highlighted = false
    var faceInset: CGFloat = 0
    var side: CGFloat?
    var tone: ClaySurface.Tone?
    var artworkScale: CGFloat = 1
    var labeledSize: LabeledSize?
    var elevation: ClaySurface.Elevation = .standard
    var tabIconSize: CGFloat?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let pointSize = min(labelSize, 20)
            GeometryReader { proxy in
                if let tabIconSize {
                    let artworkSide = tabIconSize * kind.tabArtwork.scale
                    artwork
                        .frame(width: artworkSide, height: artworkSide)
                        .offset(y: kind.tabArtwork.baseline)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if iconOnly {
                    let navigationScale = kind.navigationArtworkScale
                    let side = min(proxy.size.width * (navigationScale ?? 0.90), proxy.size.height * 0.96)
                    let offset: CGSize = if navigationScale != nil {
                        CGSize(width: kind == .village ? proxy.size.width * 0.003 : 0,
                               height: proxy.size.height * 0.01)
                    } else if kind == .tidy {
                        CGSize(width: side * 0.01, height: side * 0.014)
                    } else {
                        CGSize(width: 0, height: badge == nil ? 0 : 2)
                    }
                    artwork
                        .frame(width: side, height: side)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(offset)
                } else if let labeledSize {
                    VStack(spacing: 3) {
                        artwork
                            .frame(width: labeledSize.artwork, height: labeledSize.artwork)
                            .accessibilityHidden(true)
                        Text(kind.title)
                            .font(.jua(labeledSize.label))
                            .lineLimit(1)
                            .frame(height: ceil(labeledSize.label * 1.25))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let labelHeight = ceil(pointSize * 1.25)
                    let artworkGap: CGFloat = side == nil ? 0 : 3
                    let verticalInsets: CGFloat = side == nil ? 13 : 8
                    let artHeight = max(0, proxy.size.height - labelHeight - verticalInsets - artworkGap)
                    let artworkHeight = side == nil ? artHeight / 0.74 * artworkScale : artHeight * min(1, artworkScale)
                    let canvas = min(proxy.size.width * 0.88, artworkHeight, compact ? 70 : 83)
                    VStack(spacing: artworkGap) {
                        Color.clear.frame(height: artHeight)
                            .overlay {
                                artwork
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
                if tabIconSize == nil {
                    let shape = RoundedRectangle(cornerRadius: compact ? 19 : 22).inset(by: faceInset)
                    ClaySurface(radius: compact ? 19 : 22, tone: tone ?? kind.tone, inset: faceInset,
                                elevation: elevation)
                        .overlay {
                            if highlighted {
                                shape.strokeBorder(ToyPlanetSurface.ink, lineWidth: 2)
                            }
                        }
                }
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
        .buttonStyle(ClayPressStyle(depth: 0, shade: 0.08))
        .accessibilityLabel(kind.title)
        .accessibilityValue(badge ?? "")
        .frame(width: labeledSize?.width ?? side, height: labeledSize?.height ?? side)
    }

    @ViewBuilder private var artwork: some View {
        if let asset = kind.asset {
            Image(decorative: asset).resizable().scaledToFit()
        } else {
            // Temporary blender silhouette until the dedicated artwork is available.
            Canvas { context, size in
                let side = min(size.width, size.height)
                let unit = side / 40
                context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
                context.scaleBy(x: unit, y: unit)
                context.translateBy(x: -0.7, y: 0)
                let jar = Path { path in
                    path.move(to: CGPoint(x: 9, y: 7))
                    path.addLine(to: CGPoint(x: 29, y: 7))
                    path.addLine(to: CGPoint(x: 25, y: 24))
                    path.addLine(to: CGPoint(x: 13, y: 24))
                    path.closeSubpath()
                }
                let ink = GraphicsContext.Shading.color(ToyPlanetSurface.ink)
                context.fill(jar, with: .color(ToyPlanetPanels.lavender))
                context.stroke(jar, with: ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                let lid = CGRect(x: 8, y: 4, width: 22, height: 4)
                let base = CGRect(x: 9, y: 25, width: 20, height: 11)
                context.fill(Path(roundedRect: lid, cornerRadius: 2), with: ink)
                context.fill(Path(roundedRect: base, cornerRadius: 4), with: ink)
                context.fill(Path(ellipseIn: CGRect(x: 17, y: 29, width: 4, height: 4)),
                             with: .color(ToyPlanetSurface.cream))
                let handle = Path { path in
                    path.move(to: CGPoint(x: 29, y: 10))
                    path.addQuadCurve(to: CGPoint(x: 27, y: 20), control: CGPoint(x: 38, y: 15))
                }
                context.stroke(handle, with: ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .accessibilityHidden(true)
        }
    }

}

enum ToyPlanetSurface {
    static let ink = Color(red: 0.28, green: 0.16, blue: 0.40)
    static let edge = Color(red: 0.74, green: 0.54, blue: 0.77)
    static let cream = Color(red: 1, green: 0.97, blue: 0.90)
    static let rose = Color(red: 0.98, green: 0.88, blue: 0.92)
}
