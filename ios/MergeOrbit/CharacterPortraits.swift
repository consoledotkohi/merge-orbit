import SwiftUI

/** 손님 14종. 챕터마다 두 종족이 찾아온다 */
struct Guest: Identifiable, Hashable {
    let id: String
    let name: String
    let chapter: Int
    /** 호감도 창(O6)에서 보여 주는 첫 사연 한 줄 */
    let story: String

    static let all: [Guest] = [
        Guest(id: "tinkerbot", name: "틴커봇", chapter: 1, story: "에스텔 할머니도 늘 값을 깎으셨지. 그래도 정직한 거래였어."),
        Guest(id: "porong", name: "뽀롱이", chapter: 1, story: "별 할머니가 주던 젤리 수프, 아직도 생각나!"),
        Guest(id: "pengla", name: "펭글라", chapter: 2, story: "온천이 녹으면 할머니랑 찍은 사진을 걸어 둘 거야."),
        Guest(id: "fros", name: "프로스", chapter: 2, story: "…할머니는 내가 녹지 않게 그늘을 만들어 줬어."),
        Guest(id: "murimuri", name: "무리무리", chapter: 3, story: "별 할머니는 화분에 물 주는 법부터 가르쳐 줬어!"),
        Guest(id: "kkumul", name: "꾸물 상단", chapter: 3, story: "흥정은 에스텔한테 배웠지. 한 번도 이긴 적은 없어."),
        Guest(id: "octo", name: "옥토 선장", chapter: 4, story: "에스텔은 폭풍 속에서도 항로를 놓치지 않았지!"),
        Guest(id: "lumiwhale", name: "루미웨일", chapter: 4, story: "…천천히 가도 괜찮다고, 그 사람이 말해 줬어요."),
        Guest(id: "sparky", name: "스파키", chapter: 5, story: "빨리빨리! 할머니도 배달은 늘 제시간이었어!"),
        Guest(id: "lepto", name: "렙토", chapter: 5, story: "이 렌치, 에스텔이 맡기고 간 거야. 아직 돌려주지 못했지."),
        Guest(id: "echoling", name: "에코링", chapter: 6, story: "…불을 켜 주렴… 그 목소리를 아직 기억해."),
        Guest(id: "owlprof", name: "부엉 교수", chapter: 6, story: "그 문양 말이지, 에스텔과 함께 처음 읽어 냈다네."),
        Guest(id: "oldlumen", name: "올드 루멘", chapter: 7, story: "에스텔은 내 오랜 친구였단다. 너를 많이 닮았지."),
        Guest(id: "nova", name: "노바", chapter: 7, story: "(반짝… 반짝… 할머니 스카프와 같은 무늬로 빛난다)")
    ]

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
