import Lottie
import MergeOrbitCore
import SwiftUI

private enum MixerCompletionGold {
    static var color: LottieColor { LottieColor(r: 0.655, g: 0.325, b: 0.031, a: 1) }
    static var fill: AnimationKeypath { AnimationKeypath(keypath: "**.Color") }
}

struct ProcessingCompletionGlint: View {
    let machine: ProcessingMachine
    let side: CGFloat
    let playing: Bool

    private static let glint: LottieAnimation? = {
        guard let url = Bundle.main.url(forResource: "CompletionGlint", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? LottieAnimation.from(data: data)
    }()

    // Centers in the 38-point comparison tile. All stars stay inside the original cell.
    private var placement: (scale: CGFloat, x: CGFloat, y: CGFloat) {
        switch machine {
        case .mixer: (0.37, 14.5, 15.5)
        case .freezer, .oven: (0.22, 34.75, 3.5)
        case .pan: (0.32, 4, 4.875)
        case .counter: (0.30, 33.625, 4.75)
        }
    }

    var body: some View {
        let placement = placement
        let tint = machine == .mixer ? MixerCompletionGold.color : nil
        Group {
            if let glint = Self.glint {
                NativeGlint(glint: glint, playing: playing, tint: tint)
            } else {
                Image(systemName: "sparkle")
                    .font(.system(size: side * 0.09, weight: .semibold))
                    .foregroundStyle(Color(red: tint?.r ?? 1, green: tint?.g ?? 0.83, blue: tint?.b ?? 0.35))
            }
        }
        .frame(width: side * placement.scale, height: side * placement.scale)
        .offset(x: (placement.x - 19) * side / 38, y: (placement.y - 19) * side / 38)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct NativeGlint: UIViewRepresentable {
    let glint: LottieAnimation
    let playing: Bool
    let tint: LottieColor?

    final class Coordinator {
        var playing: Bool?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView(animation: glint, configuration: .init(renderingEngine: .mainThread))
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        view.backgroundBehavior = .stop
        if let tint {
            view.setValueProvider(ColorValueProvider(tint), keypath: MixerCompletionGold.fill)
        }
        return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LottieAnimationView, context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        return CGSize(width: width, height: height)
    }

    func updateUIView(_ view: LottieAnimationView, context: Context) {
        guard context.coordinator.playing != playing else { return }
        context.coordinator.playing = playing
        if playing {
            view.play(fromProgress: 0, toProgress: 1, loopMode: .playOnce)
        } else {
            view.stop()
            view.currentFrame = 6
        }
    }

    static func dismantleUIView(_ view: LottieAnimationView, coordinator: Coordinator) {
        view.stop()
    }
}
