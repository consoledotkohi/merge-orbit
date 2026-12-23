import SwiftUI
import MergeOrbitCore

/** 손님 14종. 챕터마다 두 종족이 찾아온다. 이름, 챕터, 사연은 코어(GuestSpecies, GuestStories)에서 읽는다 */
struct Guest: Identifiable, Hashable {
    let species: GuestSpecies
    var id: String { species.rawValue }
    var name: String { species.name }
    var chapter: Int { species.chapter }

    /** 하트 stage개일 때 마지막으로 열린 사연. 0단계면 nil */
    func story(stage: Int) -> String? {
        stage > 0 && stage <= species.stories.count ? species.stories[stage - 1] : nil
    }

    static let all: [Guest] = GuestSpecies.allCases.map(Guest.init(species:))

    /** 주문, 기획 문서에서 쓰던 옛 이름도 받아 준다 */
    static func named(_ name: String) -> Guest? {
        let key = name.filter { !$0.isWhitespace }
        let aliases = ["로봇상인": "tinkerbot", "꼬마외계인": "porong", "펭귄족": "pengla", "얼음정령": "fros",
                       "식물족": "murimuri", "애벌레캐러밴": "kkumul", "문어선장": "octo", "우주고래": "lumiwhale",
                       "전기생명체": "sparky", "번개공": "sparky", "도마뱀엔지니어": "lepto", "도마뱀기술자": "lepto",
                       "메아리족": "echoling", "반투명메아리종족": "echoling", "학자부엉이": "owlprof", "등대지기": "oldlumen", "늙은거북등대지기": "oldlumen", "별의아이": "nova", "별아이": "nova"]
        return all.first { $0.name.filter { !$0.isWhitespace } == key || $0.id == aliases[key] }
    }
}

struct GuestPortrait: View {
    let name: String

    var displayName: String { Guest.named(name)?.name ?? name }

    var hasBuiltInFrame: Bool { framedAsset != nil }

    private var framedAsset: String? {
        guard let guest = Guest.named(name) else { return nil }
        return switch guest.species {
        case .porong: "order-portrait-b01"
        case .tinkerbot: "order-portrait-b03"
        case .owlprof: "order-portrait-b05"
        case .pengla: "order-portrait-b06"
        case .oldlumen: "oldlumen-clay-face"
        default: "\(guest.id)-face"
        }
    }

    var body: some View {
        Group {
            if let framedAsset {
                Image(framedAsset).resizable().scaledToFit()
            } else {
                Image(systemName: "person.crop.circle").resizable().scaledToFit()
            }
        }
        .accessibilityLabel(Text(displayName))
    }
}

/// Frames the original artwork for the picker, profile and shared HUD.
struct ProfilePortraitArt: View {
    let portrait: ProfilePortrait
    let side: CGFloat

    private var asset: String {
        switch portrait {
        case .yuri: "yuri-face-smile"
        case .outfit(let item): item.id
        case .bibo: "vivo-face-joy"
        case .guest(.oldlumen): "oldlumen-clay-face"
        case .guest(let species): "\(species.rawValue)-face"
        }
    }

    // Normalized artwork coordinates and crop width, centered on the facial features.
    private var crop: (x: CGFloat, y: CGFloat, width: CGFloat, aspect: CGFloat) {
        switch portrait {
        // Frame the face and upper outfit from the original 460 × 590 illustration.
        case .outfit: (0.50, 260.0 / 590, 330.0 / 460, 590.0 / 460)
        case .yuri: (0.50, 0.58, 0.74, 1)
        case .bibo: (0.48, 0.50, 0.66, 1)
        case .guest(.tinkerbot): (0.51, 0.55, 0.76, 1)
        case .guest(.porong): (0.49, 0.63, 0.76, 1)
        case .guest(.pengla): (0.48, 0.62, 0.72, 1)
        case .guest(.owlprof): (0.49, 0.58, 0.76, 1)
        case .guest(.kkumul): (0.48, 0.50, 0.77, 1)
        case .guest(.lumiwhale): (0.40, 0.61, 0.77, 1)
        case .guest(.oldlumen): (0.41, 0.45, 0.75, 1)
        case .guest: (0.50, 0.50, 0.84, 1)
        }
    }

    var body: some View {
        let crop = crop
        let artworkWidth = side / crop.width
        let artworkHeight = artworkWidth * crop.aspect
        Image(asset)
            .resizable()
            .frame(width: artworkWidth, height: artworkHeight)
            .offset(x: (0.5 - crop.x) * artworkWidth, y: (0.5 - crop.y) * artworkHeight)
            .frame(width: side, height: side)
            .background(Theme.Palette.card)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/** 착용 중인 꾸미기. GameStore가 불러올 때와 갈아입을 때 맞춘다. 초상, 말풍선, 보드가 읽는다 */
@MainActor
@Observable
final class Appearance {
    static let shared = Appearance()
    private(set) var outfit = "outfit-basic"
    private(set) var paint = "paint-basic"
    private(set) var board = "board-basic"

    func update(_ wardrobe: Wardrobe) {
        outfit = wardrobe.equipped(.outfit)?.id ?? "outfit-basic"
        paint = wardrobe.equipped(.paint)?.id ?? "paint-basic"
        board = wardrobe.equipped(.board)?.id ?? "board-basic"
    }

    /** 기본이 아닌 의상, 페인트의 전신 그림 (Cosmetics/<id>) */
    var outfitArt: String? { outfit == "outfit-basic" ? nil : outfit }
    var paintArt: String? { paint == "paint-basic" ? nil : paint }
}

/// 전신 그림(460×590)에서 focus 영역만 정사각형 칸에 맞춰 보여 준다.
struct CroppedArt: View {
    let name: String
    /** 그림 픽셀 기준으로 보여 줄 영역의 가운데와 너비 */
    let center: CGPoint
    let width: CGFloat
    private let size = CGSize(width: 460, height: 590)

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let scale = side / width
            Image(name).resizable()
                .frame(width: size.width * scale, height: size.height * scale)
                .offset(x: (size.width / 2 - center.x) * scale, y: (size.height / 2 - center.y) * scale)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .clipped()
    }
}

struct BiboPortrait: View {
    enum Expression: String { case joy, grumpy, fluster, surprise, love, silence }
    var expression: Expression = .joy

    var body: some View {
        Group {
            // 페인트 그림은 웃는 얼굴 하나라서, 기본 표정(joy)일 때만 칠한 몸으로 바꾼다
            if expression == .joy, let art = Appearance.shared.paintArt {
                CroppedArt(name: art, center: CGPoint(x: 240, y: 382), width: 330)
            } else {
                Image("vivo-face-\(expression.rawValue)").resizable().scaledToFit()
            }
        }
        .accessibilityLabel("비보")
    }
}

struct LeoPortrait: View {
    enum Expression: String { case smirk, fluster, serious }
    var expression: Expression = .smirk

    var body: some View {
        Image("leo-face-\(expression.rawValue)").resizable().scaledToFit().accessibilityLabel("레오 패스트")
    }
}

struct YuriPortrait: View {
    enum Expression: String {
        case neutral = "smile"
        case tears, sweat, heart, surprise, fluster, think, sleepy
    }
    let expression: Expression

    var body: some View {
        Group {
            // 의상 그림은 기본 표정 하나라서, 기본 표정일 때만 의상을 입은 상반신으로 바꾼다
            if expression == .neutral, let art = Appearance.shared.outfitArt {
                CroppedArt(name: art, center: CGPoint(x: 228, y: 205), width: 330)
            } else {
                Image("yuri-face-\(expression.rawValue)").resizable().scaledToFit()
            }
        }
        .accessibilityLabel("유리")
    }
}

/** O7 비보 말풍선: 한 줄, 화면을 막지 않고 탭하면 닫힌다 */
struct BiboHint: View {
    let text: String
    var dismiss: (() -> Void)? = nil

    private var line: some View {
        let size: CGFloat = dismiss == nil ? 28 : 40
        return HStack(spacing: Theme.Spacing.compact) {
            BiboPortrait().frame(width: size, height: size)
                .background(Theme.Palette.panelShade, in: Circle())
                .overlay(Circle().stroke(Color(red: 0.62, green: 0.89, blue: 0.82), lineWidth: 2))
            Text(text).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    var body: some View {
        if let dismiss {
            Button(action: dismiss) {
                HStack(spacing: Theme.Spacing.compact) {
                    line
                    ClayCloseGlyph(tint: Theme.Palette.cardEdge)
                }
                .padding(.leading, 3).padding(.trailing, 12).padding(.vertical, 3)
                .foregroundStyle(Theme.Palette.ink)
                .background(Theme.Palette.card, in: Capsule())
                .overlay(Capsule().stroke(.white, lineWidth: 1.5))
            }
            .buttonStyle(ClayPressStyle(depth: 0))
            .accessibilityLabel("비보: \(text)")
            .accessibilityHint("탭하여 닫기")
        } else {
            line
        }
    }
}

struct GuestAffinity: View {
    let name: String
    let stage: Int
    let isResident: Bool
    var story: String? = nil

    var body: some View {
        let size: CGFloat = story == nil ? 44 : 96
        HStack(spacing: Theme.Spacing.medium) {
            GuestPortrait(name: name).frame(width: size, height: size).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                Text(GuestPortrait(name: name).displayName).font(.headline)
                Text("호감도 \(stage)단계 · \(isResident ? "입주 완료" : "미입주")").font(.caption)
                if let story { Text(story).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
