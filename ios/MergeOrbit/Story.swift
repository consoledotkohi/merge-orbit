import SwiftUI
import MergeOrbitCore

/** O5 스토리 컷신. 그림 한 장에 대사 여러 줄. 비보는 투덜대는 존댓말, 유리는 친근한 반말 */
struct Cutscene: Identifiable, Equatable {
    enum Speaker: Equatable {
        case yuri, vivo, letter, leo, guest(String)

        var title: String {
            switch self {
            case .yuri: "유리"
            case .vivo: "비보"
            case .letter: "할머니의 편지"
            case .leo: "레오 패스트"
            case .guest(let name): name
            }
        }

        var tint: Color {
            switch self {
            case .yuri: Color(red: 1.0, green: 0.55, blue: 0.45)
            case .vivo: Color(red: 0.36, green: 0.75, blue: 0.64)
            case .letter: Color(red: 0.54, green: 0.42, blue: 1.0)
            case .leo: Color(red: 0.25, green: 0.30, blue: 0.48)
            case .guest: Theme.Palette.goldShade
            }
        }
    }

    struct Line: Equatable {
        let image: String
        let caption: String
        let speaker: Speaker
        let text: String
    }

    let id: String
    let lines: [Line]
    var autoAdvanceInterval: Duration? = nil

    /** 튜토리얼 0단계: 할머니 편지와 도착 장면 */
    static let intro = Cutscene(id: "intro", lines: [
        Line(image: "cutscene-ch1-01", caption: "조종석에서 편지를 읽는 유리", speaker: .letter,
             text: "유리야, 오빗 7호를 네게 맡긴다. 도착하면 예전처럼 불을 두 번 깜빡여 주렴."),
        Line(image: "cutscene-ch1-02", caption: "불 꺼진 오빗 7호에 도착한 유리", speaker: .yuri,
             text: "할머니가 돌아가신 뒤론 처음 와 봐. 이젠 누가 내 인사에 답해 주지?"),
        Line(image: "cutscene-ch1-02", caption: "오빗 7호에 도착한 유리와 비보", speaker: .vivo,
             text: "정거장 로봇 비보입니다! 주문을 배달해 번 금화로 게이트부터 고치죠.")
    ], autoAdvanceInterval: .seconds(5))

    /** 챕터 마지막 스토리 건물을 완성하면 재생한다 */
    static func chapter(_ number: Int) -> Cutscene? {
        let lines: [Line]
        switch number {
        case 1:
            lines = [
                Line(image: "cutscene-ch1-03", caption: "다락방에서 낡은 항로 지도를 펼친 유리", speaker: .yuri,
                     text: "여기야! 불빛이 온 쪽에 할머니가 별표를 그려 두셨어."),
                Line(image: "cutscene-ch1-03", caption: "다락방에서 낡은 항로 지도를 펼친 유리", speaker: .letter,
                     text: "오빗 라인은 아직 살아 있단다. 불을 다시 켜 주렴."),
                Line(image: "cutscene-ch1-03", caption: "다락방에서 낡은 항로 지도를 펼친 유리", speaker: .vivo,
                     text: "첫 번째 표시가 프로스티아예요. 답이 온 곳을 따라가죠.")
            ]
        case 2:
            lines = [
                Line(image: "cutscene-ch2-01", caption: "얼어붙은 온천 앞의 유리와 펭글라 가족", speaker: .yuri,
                     text: "온천이 다시 김을 내뿜어! 펭글라 가족도 신났어."),
                Line(image: "cutscene-ch2-02", caption: "얼음 동굴 벽의 빛나는 문양", speaker: .yuri,
                     text: "동굴 벽 문양… 내 스카프 무늬랑 똑같아!"),
                Line(image: "cutscene-ch2-02", caption: "얼음 동굴 벽의 빛나는 문양", speaker: .vivo,
                     text: "그 무늬는… 지지직… 기록을 찾을 수 없어요. 추우니까 빨리 나가요."),
                Line(image: "cutscene-ch2-02", caption: "얼음 동굴 벽의 빛나는 문양", speaker: .letter,
                     text: "스카프는 꼭 하고 다니렴. 길을 알려 줄 거야."),
                Line(image: "cutscene-ch2-02", caption: "얼음 동굴 벽의 빛나는 문양", speaker: .yuri,
                     text: "지도를 따라 버던으로 가자. 거기서 이 무늬를 본 사람이 있을지도 몰라.")
            ]
        case 3:
            lines = [
                Line(image: "cutscene-ch3-01", caption: "버던 착륙장에서 반기는 무리무리", speaker: .guest("무리무리"),
                     text: "별 할머니 손녀구나! 여기선 다들 별 할머니를 기억해!"),
                Line(image: "cutscene-ch3-02", caption: "오두막에서 찾은 젊은 할머니의 사진", speaker: .letter,
                     text: "나도 너만 할 땐 길을 잃기 일쑤인 신참 운송업자였단다."),
                Line(image: "cutscene-ch3-02", caption: "오두막에서 찾은 젊은 할머니의 사진", speaker: .vivo,
                     text: "기억이 조금 돌아왔어요. 할머님이 말씀하셨어요. ‘비보, 그 아이가 오면…’"),
                Line(image: "cutscene-ch3-02", caption: "오두막에서 찾은 젊은 할머니의 사진", speaker: .yuri,
                     text: "할머니가 다닌 항로를 더 따라가 보자. 다음은 네불라 하버야.")
            ]
        case 4:
            lines = [
                Line(image: "cutscene-ch4-01", caption: "정류장을 사겠다는 레오 패스트", speaker: .leo,
                     text: "이 정류장, 내가 사지. 워프 고속도로가 훨씬 빠르거든."),
                Line(image: "cutscene-ch4-01", caption: "정류장을 사겠다는 레오 패스트", speaker: .yuri,
                     text: "안 팔아! 빠른 길이 늘 좋은 길은 아니야."),
                Line(image: "cutscene-ch4-02", caption: "지점을 되찾은 옥토 선장", speaker: .guest("옥토 선장"),
                     text: "하이퍼링크 지점은 우리가 되찾았다! 네불라 하버는 의리로 뭉친 항구지!"),
                Line(image: "cutscene-ch4-02", caption: "지점을 되찾은 옥토 선장", speaker: .letter,
                     text: "빠른 길이 늘 좋은 길은 아니란다."),
                Line(image: "cutscene-ch4-02", caption: "지점을 되찾은 옥토 선장", speaker: .yuri,
                     text: "고속도로 대신 오빗 라인을 따라가자. 다음으로 불을 밝힐 곳은 볼타라야.")
            ]
        case 5:
            lines = [
                Line(image: "cutscene-ch5-01", caption: "고대 기록 보관소의 직조공 기록", speaker: .yuri,
                     text: "직조공들이 꺼져 가는 별을 지키려고 이 항로를 엮었대."),
                Line(image: "cutscene-ch5-02", caption: "비보에게 돌아온 할머니의 기억", speaker: .vivo,
                     text: "기억이 또 돌아왔어요. 할머님이 저를 조립하시던 날이에요."),
                Line(image: "cutscene-ch5-02", caption: "비보에게 돌아온 할머니의 기억", speaker: .letter,
                     text: "별은 서로 이어져 있을 때 오래 빛난단다."),
                Line(image: "cutscene-ch5-02", caption: "비보에게 돌아온 할머니의 기억", speaker: .yuri,
                     text: "다음은 에코야. 거기서 스카프 무늬의 뜻도 알아보자.")
            ]
        case 6:
            lines = [
                Line(image: "cutscene-ch6-01", caption: "메아리 유적에서 울리는 목소리", speaker: .guest("메아리"),
                     text: "…이 길을 부탁해… 부탁해…"),
                Line(image: "cutscene-ch6-01", caption: "메아리 유적에서 울리는 목소리", speaker: .yuri,
                     text: "할머니 목소리야!"),
                Line(image: "cutscene-ch6-01", caption: "메아리 유적의 문양", speaker: .guest("부엉 교수"),
                     text: "그 무늬는 퓨전 코어의 표식이란다. 코어는 별이 꺼지지 않게 하려고 만든 거지."),
                Line(image: "cutscene-ch6-02", caption: "처음 만난 별의 아이 노바", speaker: .yuri,
                     text: "이 작은 별, 빛나는 무늬가 할머니 스카프랑 같아."),
                Line(image: "cutscene-ch6-02", caption: "처음 만난 별의 아이 노바", speaker: .letter,
                     text: "마지막 편지는 등대에 두었다."),
                Line(image: "cutscene-ch6-02", caption: "처음 만난 별의 아이 노바", speaker: .yuri,
                     text: "마지막 편지를 찾으러 라스트 라이트 등대로 가자.")
            ]
        case 7:
            lines = [
                Line(image: "cutscene-ch7-01", caption: "등대 섬 부두에서 기다리던 올드 루멘", speaker: .guest("올드 루멘"),
                     text: "에스텔의 손녀로구나. 오래 기다렸단다."),
                Line(image: "cutscene-ch7-02", caption: "불이 켜진 등대와 새 항로", speaker: .vivo,
                     text: "할머님은 마지막 날까지 저 너머를 보고 계셨어요. …주인님이 이어 가시길 바라셨어요."),
                Line(image: "cutscene-ch7-02", caption: "불이 켜진 등대와 새 항로", speaker: .letter,
                     text: "나는 저 너머까지 가 보지 못했지만, 너라면 갈 수 있을 거야. 불을 켜면 길이 보일 거란다."),
                Line(image: "cutscene-ch7-02", caption: "불이 켜진 등대와 새 항로", speaker: .yuri,
                     text: "새 항로가 보여. 할머니, 여기가 이제 내 집이야.")
            ]
        default:
            return nil
        }
        return Cutscene(id: "ch\(number)", lines: lines)
    }
}

/// Saved progress supplies context. Only a fresh receipt or build notice supplies dialogue.
enum FirstLight {
    static let memory = "틴커봇 · 네 할머니도 문을 닫고 나면 꼭 저쪽 하늘을 보셨지."
    static let greeting = "불을 두 번 깜빡이면 ‘다녀왔어’. 할머니는 늘 길게 한 번, ‘어서 와’였지."
    static let reply = "길게 한 번… ‘어서 와’잖아. 끊긴 항로에서 누가 답한 거지?"
    static let signal = "게이트에서 짧게 두 번. 먼 항로에서 길게 한 번, 어서 와."
    static let arrival = "비보 · 손님들이 오셨어요. 온실을 고치면 간식을 만들 수 있어요."

    struct GateProgress {
        let price: String
        var full: String { "유리가 물려받은 할머니의 정거장 · 주문 대금으로 게이트 수리 \(price)" }
        var compact: String { "게이트 수리 \(price)" }

        init?(in game: MergeGame, displayedCredits: Int?) {
            guard game.chapter == 1,
                  let cost = game.buildings.first(where: { $0.id == 11 })?.cost else { return nil }
            price = "\(displayedCredits ?? game.station.credits)/\(cost)금화"
        }

        struct Line {
            let preferred: String
            let shorter: String
            let narrow: String
            let fallback: String
        }

        // The receipt and discovery share the goal row only on short boards.
        func line(memory: Bool, discovery: Item?) -> Line {
            if memory {
                return Line(preferred: "틴커봇 “할머니도 저 하늘을 보셨지.” · 게이트 \(price)",
                            shorter: "틴커봇 · 할머니가 보던 하늘 · 게이트 \(price)",
                            narrow: "할머니가 보던 하늘 · \(price)",
                            fallback: "할머니의 하늘 · \(price)")
            }
            if let item = discovery {
                return Line(preferred: "\(compact) · 도감 +\(item.name) Lv\(item.level)",
                            shorter: "게이트 \(price) · 도감 +\(item.name)",
                            narrow: "도감 +\(item.name) · \(price)",
                            fallback: "+\(item.name) · \(price)")
            }
            return Line(preferred: full,
                        shorter: "할머니의 정거장 · 주문으로 게이트 수리 \(price)",
                        narrow: "할머니의 정거장 · 주문→게이트 \(price)",
                        fallback: "주문→게이트 \(price)")
        }
    }

    static func goal(in game: MergeGame, displayedCredits: Int?, compact: Bool = false) -> String? {
        guard game.chapter == 1 else {
            return game.chapter == 2 && game.buildings.allSatisfy { $0.stage == 0 }
                ? "할머니의 항로 지도 · 첫 번째 표시, 프로스티아" : nil
        }
        let buildings = game.buildings
        let credits = displayedCredits ?? game.station.credits
        if let gate = GateProgress(in: game, displayedCredits: displayedCredits) {
            return compact ? gate.compact : gate.full
        }
        if let greenhouse = buildings.first(where: { $0.id == 12 }), let cost = greenhouse.cost {
            if compact { return "온실 수리 \(credits)/\(cost)금화" }
            return "‘어서 와’ 긴 불빛이 온 곳은? · 온실 수리 \(credits)/\(cost)금화"
        }
        if buildings.contains(where: { $0.id == 16 && $0.isComplete }) {
            return "할머니의 항로 지도 · 첫 번째 표시, 프로스티아"
        }
        return compact ? "할머니의 다락방" : "긴 불빛이 온 곳은? · 할머니의 다락방에 단서가 있어요"
    }

    static let recollection = "에스텔 씨가 다락방에서 매일 항로 지도를 펼쳐 보곤 했지."

    enum Clue: String, Identifiable {
        case note = "도킹 게이트 · 할머니의 쪽지"
        case answer = "도킹 게이트 · 끊긴 항로의 답신"
        case lounge = "손님 라운지 · 손님의 기억"
        case attic = "할머니의 다락방 · 지도와 편지"

        var id: String { rawValue }

        var text: String {
            switch self {
            case .note: return Cutscene.intro.lines[0].text
            case .answer: return "유리 · " + greeting + "\n" + reply
            case .lounge: return recollection
            case .attic:
                return Cutscene.chapter(1)?.lines.map { "\($0.speaker.title) · \($0.text)" }
                    .joined(separator: "\n") ?? ""
            }
        }
    }

    // Chapter 1 ends as soon as building 16 is complete. The rail only gates physical visits.
    static func clues(in game: MergeGame, buildingID: Int? = nil) -> [Clue] {
        let buildings = game.buildings
        func earned(_ id: Int) -> Bool {
            game.chapter > 1 || buildings.contains { $0.id == id && $0.isComplete }
        }
        var result: [Clue] = []
        if buildingID == nil || buildingID == 11 {
            if earned(11) { result.append(.answer) }
            result.append(.note)
        }
        if (buildingID == nil || buildingID == 14 || buildingID == 16) && earned(14) {
            result.append(.lounge)
        }
        if (buildingID == nil || buildingID == 16) && earned(16) {
            result.append(.attic)
        }
        return result
    }

    static func isOreRequest(_ order: SupplyOrder) -> Bool {
        order.id == 1 && order.guest == .tinkerbot
            && order.requiredCells == [.item(Item(chain: .miner, level: 2))]
    }

    static func recallsGrandmother(_ order: SupplyOrder, after game: MergeGame) -> Bool {
        game.guidesGate && game.station.deliveries == 1 && isOreRequest(order)
            && !game.station.orders.contains { $0.id == order.id }
    }

    static func answers(chapter: Int, buildingID: Int, from: Int, to: Int, maximum: Int) -> Bool {
        chapter == 1 && buildingID == 11 && from == 0 && to > 0 && to == maximum
    }
}
