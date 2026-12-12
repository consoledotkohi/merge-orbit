import UIKit

/** 손맛용 진동. 상황마다 세기와 질감을 다르게 준다 */
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()

    static func prepare() {
        [light, soft, rigid, heavy].forEach { $0.prepare() }
        selection.prepare()
    }

    /** 아이템을 집어 올림 */
    static func pickup() { light.impactOccurred(intensity: 0.7) }

    /** 드래그 중 합칠 수 있는 칸 위에 올라감 */
    static func hoverMergeTarget() { selection.selectionChanged() }

    /** 이동, 자리 바꾸기로 내려놓음 */
    static func drop() { soft.impactOccurred(intensity: 0.8) }

    /** 놓을 수 없는 곳이라 제자리로 돌아감 */
    static func bounceBack() { soft.impactOccurred(intensity: 0.4) }

    /** 합치기. 단계가 높을수록 묵직하게, 높은 단계는 두 번 친다 */
    static func merge(level: Int) {
        let intensity = min(1, 0.55 + Double(level) * 0.06)
        rigid.impactOccurred(intensity: intensity)
        if level >= 5 {
            Task {
                try? await Task.sleep(for: .milliseconds(70))
                heavy.impactOccurred(intensity: intensity)
            }
        }
        if level >= ItemSpecial.bigMergeLevel {
            Task {
                try? await Task.sleep(for: .milliseconds(160))
                notification.notificationOccurred(.success)
            }
        }
    }

    /** 고철 더미가 부서짐 */
    static func scrapBreak() { heavy.impactOccurred(intensity: 0.5) }

    /** 생성기 탭 */
    static func produce() { light.impactOccurred(intensity: 0.9) }

    /** 생산된 아이템이 칸에 착지 */
    static func land() { soft.impactOccurred(intensity: 0.5) }

    /** 에너지 부족, 보드 꽉 참 */
    static func error() { notification.notificationOccurred(.warning) }

    /** 정리 버튼: 촤라락 */
    static func sort() {
        Task {
            for i in 0..<5 {
                light.impactOccurred(intensity: 0.4 + Double(i) * 0.1)
                try? await Task.sleep(for: .milliseconds(45))
            }
        }
    }
}

enum ItemSpecial {
    /** 이 단계 이상을 만들면 화면 흔들림, 큰 폭발 연출 */
    static let bigMergeLevel = 6
}
