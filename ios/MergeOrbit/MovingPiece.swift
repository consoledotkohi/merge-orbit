import SwiftUI
import MergeOrbitCore

/**
 보드 위 말 하나의 움직임.
 - 등장: 합치기는 두 재료가 모인 뒤 결과가 튀어 오르고, 생산은 생성기에서 포물선을 그리며 날아와 찌그러지며 착지
 - 상태: 들림(기울기), 합치기 대상(꿈틀), 선택(숨쉬기), 같은 아이템 힌트(반짝)
 */
struct MovingPiece: View {
    let piece: Piece
    let pitch: CGSize
    let pulse: Int
    let shake: Int
    let lifted: Bool
    var tilt: Double = 0
    var isMergeTarget = false
    var breathes = false
    var isHint = false

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var arrived = false
    @State private var landToken = 0

    var body: some View {
        CellContent(cell: piece.cell)
            .modifier(Flight(progress: arrived || reduced || lifted ? 1 : 0,
                             entrance: piece.entrance, target: piece.position, pitch: pitch))
            .pulse(pulse + landToken)
            .rattle(shake)
            .modifier(Wiggle(active: isMergeTarget && !reduced))
            .modifier(Breathe(active: breathes && !lifted && !isMergeTarget && !reduced))
            .modifier(HintGlow(active: isHint && !reduced, tint: Self.tint(of: piece.cell)))
            .rotationEffect(.degrees(lifted ? tilt : 0))
            .animation(.spring(duration: 0.25, bounce: 0.4), value: lifted ? tilt : 0)
            .task {
                guard !arrived, !reduced else { return }
                switch piece.entrance {
                case .none:
                    arrived = true
                case .merge:
                    withAnimation(.linear(duration: 0.34)) { arrived = true }
                case .pop:
                    withAnimation(.spring(duration: 0.42, bounce: 0.55)) { arrived = true }
                case .fly:
                    withAnimation(.timingCurve(0.3, 0.0, 0.4, 1.0, duration: 0.34)) { arrived = true }
                    try? await Task.sleep(for: .milliseconds(330))
                    guard !Task.isCancelled else { return }
                    landToken += 1
                    Haptics.land()
                }
            }
    }

    private static func tint(of cell: Cell) -> Color {
        switch cell {
        case .item(let item): item.chain.tint
        case .generator(let generator): generator.chain.tint
        default: .white
        }
    }
}

private struct Flight: AnimatableModifier {
    var progress: CGFloat
    let entrance: Piece.Entrance
    let target: BoardPosition
    let pitch: CGSize

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private func smooth(_ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    func body(content: Content) -> some View {
        switch entrance {
        case .none:
            content
        case .pop:
            // 스프링이 1을 넘었다 돌아오면서 저절로 통 튀는 느낌이 난다
            content
                .scaleEffect(max(0.05, 0.15 + 0.85 * progress))
                .brightness(0.9 * Double(max(0, 1 - progress * 1.4)))
        case .merge(let input, let offset):
            let p = min(1, max(0, progress))
            let join = smooth(p / 0.32)
            let reveal = smooth((p - 0.16) / 0.26)
            let scale = 0.70 + 0.42 * smooth((p - 0.16) / 0.39) - 0.12 * smooth((p - 0.55) / 0.45)
            content
                .scaleEffect(scale)
                .opacity(Double(reveal))
                .overlay {
                    if reveal < 1 {
                        ZStack {
                            CellContent(cell: input).scaleEffect(1 - join * 0.26)
                            CellContent(cell: input)
                                .scaleEffect(1.20 - join * 0.46)
                                .offset(x: offset.width * (1 - join), y: offset.height * (1 - join))
                        }
                        .opacity(Double(1 - reveal))
                    }
                }
        case .fly(let origin):
            let p = min(max(progress, 0), 1)
            let dx = CGFloat(origin.column - target.column) * pitch.width
            let dy = CGFloat(origin.row - target.row) * pitch.height
            let distance = hypot(dx, dy)
            // 거리에 비례한 포물선 높이 (가까워도 최소한 톡 튀게)
            let hop = max(min(pitch.width, pitch.height) * 0.8, distance * 0.45) * 4 * p * (1 - p)
            content
                .scaleEffect(0.35 + 0.65 * p)
                .rotationEffect(.degrees(Double(1 - p) * (dx >= 0 ? -200 : 200)))
                .offset(x: dx * (1 - p), y: dy * (1 - p) - hop)
        }
    }
}

/** 합치기 대상: 손가락이 올라오면 꿈틀꿈틀 */
private struct Wiggle: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([-1.0, 1.0]) { view, phase in
                view.rotationEffect(.degrees(7 * phase))
            } animation: { _ in .easeInOut(duration: 0.08) }
        } else {
            content
        }
    }
}

/** 선택된 말: 살짝 위아래로 숨쉬기 */
private struct Breathe: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([false, true]) { view, up in
                view.scaleEffect(up ? 1.06 : 0.98).offset(y: up ? -2 : 0)
            } animation: { _ in .easeInOut(duration: 0.55) }
        } else {
            content
        }
    }
}

/** 선택한 것과 같은 아이템: 은은하게 빛나서 짝을 찾기 쉽게 */
private struct HintGlow: ViewModifier {
    let active: Bool
    let tint: Color

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([false, true]) { view, on in
                view.shadow(color: tint.opacity(on ? 0.95 : 0.2), radius: on ? 7 : 2)
            } animation: { _ in .easeInOut(duration: 0.7) }
        } else {
            content
        }
    }
}

extension View {
    /** 찌그러졌다 튀어 오름 (탭, 착지, 생성기) */
    func pulse(_ token: Int) -> some View {
        modifier(Pulse(token: token))
    }

    /** 좌우로 덜덜 (실패, 큰 합치기 보드 흔들림) */
    func rattle(_ token: Int, strength: CGFloat = 1) -> some View {
        modifier(Rattle(token: token, strength: strength))
    }
}

private struct Pulse: ViewModifier {
    let token: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat(1), trigger: token) { view, scale in
            view.scaleEffect(x: 2 - scale, y: scale, anchor: .bottom)
        } keyframes: { _ in
            CubicKeyframe(0.74, duration: 0.07)
            CubicKeyframe(1.18, duration: 0.11)
            CubicKeyframe(0.95, duration: 0.09)
            CubicKeyframe(1, duration: 0.12)
        }
    }
}

private struct Rattle: ViewModifier {
    let token: Int
    let strength: CGFloat

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: token) { view, offset in
            view.offset(x: offset * strength)
        } keyframes: { _ in
            CubicKeyframe(-6, duration: 0.04)
            CubicKeyframe(6, duration: 0.05)
            CubicKeyframe(-4, duration: 0.05)
            CubicKeyframe(3, duration: 0.05)
            CubicKeyframe(-1, duration: 0.05)
            CubicKeyframe(0, duration: 0.05)
        }
    }
}
