import UIKit

/** 손맛용 진동 + 효과음. 상황마다 세기와 질감을 다르게 준다 */
@MainActor
enum Haptics {
    private static let _light = UIImpactFeedbackGenerator(style: .light)
    private static let _soft = UIImpactFeedbackGenerator(style: .soft)
    private static let _rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let _heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let _selection = UISelectionFeedbackGenerator()
    private static let _notification = UINotificationFeedbackGenerator()

    /** 설정에서 진동을 끄면 nil이 되어 아무것도 하지 않는다 */
    private static var light: UIImpactFeedbackGenerator? { Settings.hapticsEnabled ? _light : nil }
    private static var soft: UIImpactFeedbackGenerator? { Settings.hapticsEnabled ? _soft : nil }
    private static var rigid: UIImpactFeedbackGenerator? { Settings.hapticsEnabled ? _rigid : nil }
    private static var heavy: UIImpactFeedbackGenerator? { Settings.hapticsEnabled ? _heavy : nil }
    private static var selection: UISelectionFeedbackGenerator? { Settings.hapticsEnabled ? _selection : nil }
    private static var notification: UINotificationFeedbackGenerator? { Settings.hapticsEnabled ? _notification : nil }

    static func prepare() {
        [_light, _soft, _rigid, _heavy].forEach { $0.prepare() }
        _selection.prepare()
        Sound.shared.prepare()
    }

    /** 건설 완료: 길게 한 번 */
    static func build() {
        heavy?.impactOccurred(intensity: 1)
        Sound.shared.play(.fanfare)
    }

    /** 아이템을 집어 올림 */
    static func pickup() {
        light?.impactOccurred(intensity: 0.7)
        Sound.shared.play(.pickup)
    }

    /** 드래그 중 합칠 수 있는 칸 위에 올라감 */
    static func hoverMergeTarget() { selection?.selectionChanged() }

    /** 이동, 자리 바꾸기로 내려놓음 */
    static func drop() {
        soft?.impactOccurred(intensity: 0.8)
        Sound.shared.play(.drop)
    }

    /** 놓을 수 없는 곳이라 제자리로 돌아감 */
    static func bounceBack() {
        soft?.impactOccurred(intensity: 0.4)
        Sound.shared.play(.bounceBack)
    }

    /** 합치기. 단계가 높을수록 묵직하게, 높은 단계는 두 번 친다. 콤보가 이어지면 음이 올라간다 */
    static func merge(level: Int, combo: Int = 1) {
        let intensity = min(1, 0.55 + Double(level) * 0.06 + Double(combo - 1) * 0.04)
        rigid?.impactOccurred(intensity: intensity)
        Sound.shared.merge(step: (level - 1) * 2 + min(combo - 1, 8))
        if combo >= 2 {
            Task {
                try? await Task.sleep(for: .milliseconds(90))
                Sound.shared.play(.combo, volume: Float(min(1, 0.5 + Double(combo) * 0.1)))
            }
        }
        if level >= 5 {
            Task {
                try? await Task.sleep(for: .milliseconds(70))
                heavy?.impactOccurred(intensity: intensity)
            }
        }
        if level >= ItemSpecial.bigMergeLevel {
            Task {
                try? await Task.sleep(for: .milliseconds(160))
                notification?.notificationOccurred(.success)
                Sound.shared.play(.fanfare)
            }
        }
    }

    /** 고철 더미가 부서짐 */
    static func scrapBreak() {
        heavy?.impactOccurred(intensity: 0.5)
        Sound.shared.play(.scrap)
    }

    /** 생성기 탭 */
    static func produce() {
        light?.impactOccurred(intensity: 0.9)
        Sound.shared.play(.spawn)
    }

    /** 생산된 아이템이 칸에 착지 */
    static func land() {
        soft?.impactOccurred(intensity: 0.5)
        Sound.shared.play(.land, volume: 0.8)
    }

    /** 에너지 부족, 보드 꽉 참 */
    static func error() {
        notification?.notificationOccurred(.warning)
        Sound.shared.play(.error)
    }

    /** 정리 버튼: 촤라락 */
    static func sort() {
        Task {
            for i in 0..<5 {
                light?.impactOccurred(intensity: 0.4 + Double(i) * 0.1)
                Sound.shared.play(.tick, volume: Float(0.5 + Double(i) * 0.1))
                try? await Task.sleep(for: .milliseconds(45))
            }
        }
    }
}

enum ItemSpecial {
    /** 이 단계 이상을 만들면 화면 흔들림, 큰 폭발 연출 */
    static let bigMergeLevel = 6
}
