import SwiftUI

/// Station actions share artwork alignment and a clay button face.
/// Supply a parent width to use it in either a compact row or an equal-width toolbar.
struct ToyPlanetButton: View {
    enum Kind: Hashable {
        case storage, tidy, mixer, village, catalog, shop, merge, wardrobe

        var title: LocalizedStringKey {
            switch self {
            case .storage: "창고"
            case .tidy: "정리"
            case .mixer: "가공 기기"
            case .village: "마을"
            case .catalog: "도감"
            case .shop: "상점"
            case .merge: "머지"
            case .wardrobe: "옷장"
            }
        }

        fileprivate var asset: String {
            switch self {
            case .storage: "toy-planet-storage"
            case .tidy: "toy-planet-tidy"
            case .mixer: "greenhouse-blender"
            case .village: "toy-planet-village"
            case .catalog: "clay-catalog"
            case .shop: "toy-planet-hud-shop-bag"
            case .merge: "clay-merge"
            case .wardrobe: "clay-wardrobe"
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

    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .caption) private var labelSize = 16.0
    let kind: Kind
    var compact = false
    var iconOnly = false
    var badge: String? = nil
    var badgeAccessibilityValue: String? = nil
    var highlighted = false
    var faceInset: CGFloat = 0
    var side: CGFloat?
    var tone: ClaySurface.Tone?
    var artworkScale: CGFloat = 1
    var labeledSize: LabeledSize?
    var elevation: ClaySurface.Elevation = .standard
    var tabIconSize: CGFloat?
    let action: () -> Void

    private var raisesBadge: Bool { kind == .storage && badge != nil }

    var body: some View {
        Button(action: action) { buttonLabel }
            .buttonStyle(ClayPressStyle(depth: 0, shade: 0.08))
            .accessibilityLabel(kind.title)
            .accessibilityValue(badgeAccessibilityValue ?? badge ?? "")
            .frame(width: labeledSize?.width ?? side, height: labeledSize?.height ?? side)
    }

    private var buttonLabel: some View {
        let pointSize = min(labelSize, 20)
        return GeometryReader { proxy in
            if let tabIconSize {
                tabArtwork(visibleWidth: tabIconSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if iconOnly {
                let navigationScale = kind.navigationArtworkScale
                let side = min(proxy.size.width * (navigationScale ?? 0.90), proxy.size.height * 0.96)
                let sourceSide: CGFloat = if displayScale >= 3 { 222 } else if displayScale >= 2 { 148 } else { 74 }
                let offset: CGSize = if navigationScale != nil {
                    CGSize(width: kind == .village ? proxy.size.width * 0.003 : 0,
                           height: proxy.size.height * 0.01)
                } else if kind == .storage {
                    // The nonzero alpha bounds sit half a source pixel below center at every scale.
                    CGSize(width: 0, height: -side * 0.5 / sourceSide)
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
        .frame(minWidth: Theme.Touch.minimum, maxWidth: .infinity, minHeight: Theme.Touch.minimum, maxHeight: .infinity)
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
                ClayBadge(content: .quantity(badge), raised: raisesBadge)
                    .padding(.trailing, raisesBadge ? 1 : 4)
                    .padding(.top, raisesBadge ? 0 : 4)
                    .offset(y: raisesBadge ? -4 : 0)
            }
        }
        .contentShape(Rectangle())
    }

    private var artwork: some View {
        Image(decorative: kind.asset).resizable().scaledToFit()
    }

    private func tabArtwork(visibleWidth: CGFloat) -> some View {
        let layout: (side: CGFloat, offset: CGSize)
        if kind == .wardrobe {
            // Center the wardrobe's visible bounds at alpha >= 128.
            let canvas: CGFloat = 1254
            let bounds = CGRect(x: 134, y: 170, width: 985, height: 947)
            let pointsPerPixel = min(visibleWidth / bounds.width, 42 / bounds.height)
            layout = (canvas * pointsPerPixel,
                      CGSize(width: (canvas / 2 - bounds.midX) * pointsPerPixel,
                             height: (canvas / 2 - bounds.midY) * pointsPerPixel))
        } else {
            layout = (visibleWidth * kind.tabArtwork.scale, CGSize(width: 0, height: kind.tabArtwork.baseline))
        }
        return artwork
            .frame(width: layout.side, height: layout.side)
            .offset(layout.offset)
    }

}

enum ToyPlanetSurface {
    static let ink = Color(red: 0.28, green: 0.16, blue: 0.40)
    static let edge = Color(red: 0.74, green: 0.54, blue: 0.77)
    static let cream = Color(red: 1, green: 0.97, blue: 0.90)
    static let rose = Color(red: 0.98, green: 0.88, blue: 0.92)
}
