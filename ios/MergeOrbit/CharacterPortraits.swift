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

    var body: some View {
        Group {
            if let guest = Guest.named(name) {
                Image("\(guest.id)-face").resizable().scaledToFit()
            } else {
                Image(systemName: "person.crop.circle").resizable().scaledToFit()
            }
        }
        .accessibilityLabel(Text(displayName))
    }
}

struct BiboPortrait: View {
    enum Expression: String { case joy, grumpy, fluster, surprise, love, silence }
    var expression: Expression = .joy

    var body: some View {
        Image("vivo-face-\(expression.rawValue)").resizable().scaledToFit().accessibilityLabel("비보")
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
        Image("yuri-face-\(expression.rawValue)").resizable().scaledToFit().accessibilityLabel("유리")
    }
}

/** O7 비보 말풍선: 한 줄, 화면을 막지 않고 탭하면 닫힌다 */
struct BiboHint: View {
    let text: String
    var dismiss: (() -> Void)? = nil

    private var line: some View {
        let size: CGFloat = dismiss == nil ? 28 : 40
        return HStack(spacing: 6) {
            BiboPortrait().frame(width: size, height: size)
                .background(Color(red: 0.10, green: 0.11, blue: 0.27), in: Circle())
                .overlay(Circle().stroke(Color(red: 0.62, green: 0.89, blue: 0.82), lineWidth: 2))
            Text(text).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    var body: some View {
        if let dismiss {
            Button(action: dismiss) {
                HStack(spacing: 6) {
                    line
                    Image(systemName: "xmark").font(.caption2.bold()).foregroundStyle(Palette.cardEdge)
                }
                .padding(.leading, 3).padding(.trailing, 12).padding(.vertical, 3)
                .foregroundStyle(Palette.ink)
                .background(Palette.card, in: Capsule())
                .overlay(Capsule().stroke(.white, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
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
        HStack(spacing: 10) {
            GuestPortrait(name: name).frame(width: size, height: size).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(GuestPortrait(name: name).displayName).font(.headline)
                Text("호감도 \(stage)단계 · \(isResident ? "입주 완료" : "미입주")").font(.caption)
                if let story { Text(story).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
