import SwiftUI
import MergeOrbitCore

struct MovingPiece: View {
    let piece: Piece
    let stride: CGFloat
    let pulse: Int
    let shake: Int
    let lifted: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var arrived = false

    var body: some View {
        CellContent(cell: piece.cell)
            .modifier(Flight(progress: arrived || reduced || lifted ? 1 : 0,
                             entrance: piece.entrance, target: piece.position, stride: stride))
            .pulse(pulse)
            .rattle(shake)
            .task {
                guard !arrived, !reduced else { return }
                switch piece.entrance {
                case .none: arrived = true
                case .pop:
                    withAnimation(.spring(duration: 0.38, bounce: 0.49)) { arrived = true }
                case .fly:
                    withAnimation(.easeOut(duration: 0.32)) { arrived = true }
                    try? await Task.sleep(for: .milliseconds(320))
                    if !Task.isCancelled { Haptics.land() }
                }
            }
    }
}

private struct Flight: AnimatableModifier {
    var progress: CGFloat
    let entrance: Piece.Entrance
    let target: BoardPosition
    let stride: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        switch entrance {
        case .none: content
        case .pop: content.scaleEffect(0.25 + 0.75 * progress)
        case .fly(let origin):
            let distance = stride * (1 - progress)
            content.scaleEffect(0.45 + 0.55 * progress)
                .offset(x: CGFloat(origin.column - target.column) * distance,
                        y: CGFloat(origin.row - target.row) * distance - 3 * progress * distance)
        }
    }
}

extension View {
    func pulse(_ token: Int) -> some View {
        keyframeAnimator(initialValue: CGFloat(1), trigger: token) { view, scale in
            view.scaleEffect(x: 2 - scale, y: scale)
        } keyframes: { _ in
            CubicKeyframe(0.82, duration: 0.07)
            CubicKeyframe(1.14, duration: 0.10)
            CubicKeyframe(1, duration: 0.14)
        }
    }

    func rattle(_ token: Int) -> some View {
        keyframeAnimator(initialValue: CGFloat.zero, trigger: token) { view, offset in
            view.offset(x: offset)
        } keyframes: { _ in
            CubicKeyframe(-4, duration: 0.04)
            CubicKeyframe(4, duration: 0.06)
            CubicKeyframe(-2, duration: 0.05)
            CubicKeyframe(0, duration: 0.06)
        }
    }
}
