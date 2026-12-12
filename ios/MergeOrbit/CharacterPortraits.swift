import SwiftUI

struct GuestPortrait: View {
    let name: String

    var displayName: String { guest?.name ?? name }

    var guest: (identifier: String, name: String)? {
        switch name.filter({ !$0.isWhitespace }) {
        case "틴커봇", "로봇상인": ("tinkerbot", "틴커봇")
        case "뽀롱이", "꼬마외계인": ("porong", "뽀롱이")
        case "펭글라", "펭귄족": ("pengla", "펭글라")
        case "프로스", "얼음정령": ("fros", "프로스")
        case "무리무리", "식물족": ("murimuri", "무리무리")
        case "꾸물상단", "애벌레캐러밴": ("kkumul", "꾸물 상단")
        case "옥토선장", "문어선장": ("octo", "옥토 선장")
        case "루미웨일", "우주고래": ("lumiwhale", "루미웨일")
        case "스파키", "전기생명체", "번개공": ("electric", "스파키")
        case "렙토", "도마뱀엔지니어", "도마뱀기술자": ("lizard", "렙토")
        case "에코링", "메아리족", "반투명메아리종족": ("echo", "에코링")
        case "부엉교수", "학자부엉이": ("owl", "부엉 교수")
        case "올드루멘", "등대지기", "늙은거북등대지기": ("keeper", "올드 루멘")
        case "노바", "별의아이", "별아이": ("starchild", "노바")
        default: nil
        }
    }

    var body: some View {
        Group {
            if let identifier = guest?.identifier {
                Image("\(identifier)-face").resizable().scaledToFit()
            } else {
                Image(systemName: "person.crop.circle").resizable().scaledToFit()
            }
        }
        .accessibilityLabel(Text(displayName))
    }
}

struct BiboPortrait: View {
    var body: some View {
        Image("vivo-face-joy").resizable().scaledToFit().accessibilityLabel("비보")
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

struct BiboHint: View {
    let text: String
    var dismiss: (() -> Void)? = nil

    private var line: some View {
        let size: CGFloat = dismiss == nil ? 28 : 44
        return HStack(spacing: 6) {
            BiboPortrait().frame(width: size, height: size)
            Text(text).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    var body: some View {
        if let dismiss {
            Button(action: dismiss) {
                line.padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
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
