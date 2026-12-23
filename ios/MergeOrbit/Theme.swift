import SwiftUI
import MergeOrbitCore

/**
 임시 색과 모양. 실제 그래픽(버튼, 판넬, 프레임)은 디자인 쪽에서 입체 v2 스타일로 나오면 교체한다.
 */
enum Theme {
    static let background = LinearGradient(
        colors: [Color(red: 0.07, green: 0.08, blue: 0.20), Color(red: 0.03, green: 0.03, blue: 0.10)],
        startPoint: .top, endPoint: .bottom
    )
    static let panel = Color(red: 0.15, green: 0.16, blue: 0.34)
    static let panelEdge = Color(red: 0.30, green: 0.32, blue: 0.58)
    static let boardFrame = Color(red: 0.11, green: 0.12, blue: 0.27)
    static let cell = Color(red: 0.20, green: 0.22, blue: 0.42)
    static let cellAlt = Color(red: 0.18, green: 0.20, blue: 0.39)
    static let scrap = Color(red: 0.27, green: 0.25, blue: 0.30)
    static let energy = Color(red: 0.45, green: 0.95, blue: 0.55)
    static let credit = Color(red: 1.00, green: 0.80, blue: 0.30)
    static let darkMatter = Color(red: 0.72, green: 0.50, blue: 1.00)
    static let selection = Color(red: 0.55, green: 0.90, blue: 1.00)
}

// Shared layout values in points. Keep optical and artwork geometry local.
extension Theme {
    enum Spacing {
        static let hairline: CGFloat = 2
        static let tight: CGFloat = 4
        static let compact: CGFloat = 6
        static let small: CGFloat = 8
        static let medium: CGFloat = 10
        static let regular: CGFloat = 12
        static let section: CGFloat = 16
    }

    enum Inset {
        static let chip: CGFloat = 4
        static let compact: CGFloat = 6
        static let small: CGFloat = 8
        static let card: CGFloat = 12
        static let panel: CGFloat = 16
        static let screen: CGFloat = 16
        static let modalMargin: CGFloat = 20
    }

    enum Radius {
        static let tile: CGFloat = 14
        static let insetCard: CGFloat = 16
        static let tabTrack: CGFloat = 20
        static let card: CGFloat = 22
        static let popup: CGFloat = 24
        static let framedPopup: CGFloat = 26
    }

    enum Touch {
        static let minimum: CGFloat = 44
        static let actionHeight: CGFloat = 48
        static let tabHeight: CGFloat = 52
    }

    enum Palette {
        static let lavender = Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)
        static let goldShade = Color(red: 0.94, green: 0.62, blue: 0.24)
        static let panelShade = Color(red: 0.10, green: 0.11, blue: 0.27)
    }

    enum Typography {
        static let captionSmall = Font.jua(.caption)
        static let caption = Font.jua(.footnote)
        static let screenTitle = Font.jua(31)
        static let compactLabel = Font.jua(14)
        static let detailHeading = Font.jua(18)
        static let featureTitle = Font.jua(26)

        static func roundedDigits(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
            .system(size: size, weight: weight, design: .rounded).monospacedDigit()
        }

        static func roundedDigits(_ style: Font.TextStyle, weight: Font.Weight = .heavy) -> Font {
            .system(style, design: .rounded, weight: weight).monospacedDigit()
        }
    }

    enum Shadow {
        static let badgeOpacity = 0.26
        static let badgeRadius: CGFloat = 1
        static let badgeOffset: CGFloat = 1
    }
}

extension ItemChain {
    /** 생성기 칸 테두리 색 */
    var tint: Color {
        switch self {
        case .miner: Color(red: 0.95, green: 0.70, blue: 0.35)
        case .hydrofarm: Color(red: 0.45, green: 0.88, blue: 0.45)
        case .cometTank: Color(red: 0.45, green: 0.80, blue: 1.00)
        case .sporeFarm: Color(red: 0.90, green: 0.50, blue: 0.75)
        case .cargoDock: Color(red: 0.85, green: 0.65, blue: 0.45)
        case .plasma: Color(red: 1.00, green: 0.90, blue: 0.35)
        case .relic: Color(red: 0.70, green: 0.60, blue: 0.95)
        case .starlight: Color(red: 1.00, green: 0.83, blue: 0.50)
        }
    }
}

struct StarField: View {
    var body: some View {
        Canvas { context, size in
            for index in 0..<135 {
                let x = CGFloat((index * 379) % 997) / 997 * size.width
                let y = CGFloat((index * index * 17 + 83) % 991) / 991 * size.height
                let r: CGFloat = index.isMultiple(of: 9) ? 1.2 : 0.65
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2*r, height: 2*r)),
                             with: .color(.white.opacity(0.58)))
            }
        }
        .background(RadialGradient(colors: [Theme.panel, .clear], center: .topTrailing,
                                   startRadius: 0, endRadius: 380))
        .background(Theme.background)
        .accessibilityHidden(true)
    }
}

extension Font {
    static func jua(_ size: CGFloat) -> Font {
        .custom("Jua-Regular", fixedSize: size)
    }

    // Match the system text styles at the game's fixed Large content size.
    static func jua(_ style: Font.TextStyle) -> Font {
        let size: CGFloat = switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
        return jua(size)
    }
}
