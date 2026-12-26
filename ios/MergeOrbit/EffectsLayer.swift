import SwiftUI

/** 보드 위의 접지, 고철, 특수 생성기 효과. 말보다 뒤에 그린다. */
struct EffectsLayer: View {
    let effects: [BoardEffect]
    let grid: BoardGrid
    private var side: CGFloat { grid.artSide }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
            Canvas { context, _ in
                for effect in effects {
                    let elapsed = timeline.date.timeIntervalSince(effect.start)
                    guard elapsed >= 0, elapsed < effect.duration else { continue }
                    let center = grid.center(of: effect.position)
                    switch effect.kind {
                    case .mergeContact(let chain, let offset):
                        let release = CGPoint(x: center.x + offset.width, y: center.y + offset.height)
                        drawMergeContact(&context, at: release, progress: elapsed / effect.duration, tint: chain.tint)
                    case .capsule(let credits, let energy):
                        drawCapsuleRewards(context, at: center, progress: elapsed / effect.duration,
                                           credits: credits, energy: energy)
                    case .scrap:
                        drawScrap(&context, at: center, t: elapsed, seed: effect.id)
                    case .spawn(let chain):
                        drawSpawn(&context, at: center, t: elapsed, tint: chain.tint, seed: effect.id)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawCapsuleRewards(_ context: GraphicsContext, at center: CGPoint,
                                    progress: Double, credits: Int, energy: Int) {
        var art = context
        art.opacity = min(1, (1 - progress) * 3)
        let rise = side * 0.8 * (1 - pow(1 - progress, 2))
        let spread = credits > 0 && energy > 0 ? side * 0.28 * progress : 0
        let radius = side * (0.18 + 0.12 * min(1, progress * 4))
        if credits > 0 {
            art.draw(art.resolve(Image("toy-planet-hud-coin")),
                     in: rect(CGPoint(x: center.x - spread, y: center.y - rise), radius))
        }
        if energy > 0 {
            art.draw(art.resolve(Image("toy-planet-hud-bolt")),
                     in: rect(CGPoint(x: center.x + spread, y: center.y - rise), radius))
        }
    }

    // MARK: 접지

    private func drawMergeContact(_ context: inout GraphicsContext, at center: CGPoint,
                                  progress: Double, tint: Color) {
        var contact = context
        contact.opacity = 0.85 * (1 - progress)
        let width = side * 0.9
        let height = side * 0.24
        let bounds = CGRect(x: center.x - width / 2, y: center.y + side * 0.31,
                            width: width, height: height)
        contact.fill(Path(ellipseIn: bounds), with: .color(tint))
        contact.stroke(Path(ellipseIn: bounds), with: .color(.white), lineWidth: 1.5)
    }

    // MARK: 고철

    private func drawScrap(_ context: inout GraphicsContext, at c: CGPoint, t: TimeInterval, seed: Int) {
        let image = context.resolve(Image("cell-scrap"))
        let half = side / 2

        // 먼지 구름
        for i in 0..<6 {
            let r = Random(seed: seed &+ i &* 13)
            let p = min(1, t / 0.7)
            let angle = r.next() * 2 * .pi
            let distance = side * 0.5 * (1 - pow(1 - p, 2))
            let radius = side * (0.18 + 0.2 * p + r.next() * 0.1)
            var dust = context
            dust.opacity = 0.45 * (1 - p)
            dust.fill(Path(ellipseIn: rect(CGPoint(x: c.x + cos(angle) * distance,
                                                   y: c.y + sin(angle) * distance - side * 0.2 * p), radius)),
                      with: .color(Color(white: 0.75)))
        }

        // 타일 네 조각
        let quadrants = [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]
        for (i, q) in quadrants.enumerated() {
            let r = Random(seed: seed &* 7 &+ i)
            let vx = q.0 * side * (1.2 + r.next())
            let vy = q.1 * side * 0.6 - side * (2.2 + r.next())
            let x = c.x + q.0 * half / 2 + vx * t
            let y = c.y + q.1 * half / 2 + vy * t + side * 7 * t * t
            var chunk = context
            chunk.opacity = max(0, 1 - t / 0.75)
            chunk.translateBy(x: x, y: y)
            chunk.rotate(by: .radians(q.0 * t * (6 + r.next() * 4)))
            chunk.scaleBy(x: 1 - t * 0.5, y: 1 - t * 0.5)
            // 원본 타일에서 이 조각에 해당하는 부분만 그린다
            chunk.clip(to: Path(CGRect(x: -half / 2, y: -half / 2, width: half, height: half)))
            chunk.draw(image, in: CGRect(x: -half / 2 - (q.0 > 0 ? half : 0),
                                         y: -half / 2 - (q.1 > 0 ? half : 0),
                                         width: side, height: side))
        }

        // 작은 파편
        for i in 0..<8 {
            let r = Random(seed: seed &* 53 &+ i)
            let angle = -Double.pi * (0.1 + r.next() * 0.8)
            let speed = side * (2 + r.next() * 2)
            let x = c.x + cos(angle) * speed * t
            let y = c.y + sin(angle) * speed * t + side * 9 * t * t
            let s = side * (0.05 + r.next() * 0.05)
            var bit = context
            bit.opacity = max(0, 1 - t / 0.8)
            bit.translateBy(x: x, y: y)
            bit.rotate(by: .radians(t * 12 + r.next() * 6))
            bit.fill(Path(CGRect(x: -s, y: -s, width: s * 2, height: s * 1.4)),
                     with: .color(Color(white: 0.55 + r.next() * 0.25)))
        }
    }

    // MARK: 생성

    private func drawSpawn(_ context: inout GraphicsContext, at c: CGPoint, t: TimeInterval, tint: Color, seed: Int) {
        let p = t / 0.5
        let r = side * (0.45 + 0.35 * (1 - pow(1 - p, 2)))
        var ring = context
        ring.opacity = 1 - p
        ring.stroke(Path(ellipseIn: rect(c, r)), with: .color(tint), lineWidth: 3 * (1 - p) + 0.5)
        for i in 0..<7 {
            let rnd = Random(seed: seed &+ i)
            let angle = -Double.pi / 2 + (rnd.next() - 0.5) * 2.2
            let distance = side * (0.4 + 0.6 * p) * (0.8 + rnd.next() * 0.4)
            var spark = context
            spark.opacity = 1 - p
            spark.translateBy(x: c.x + cos(angle) * distance, y: c.y + sin(angle) * distance)
            spark.fill(star(side * 0.07 * (1 - p * 0.5), thin: true), with: .color(i.isMultiple(of: 2) ? .white : tint))
        }
    }

    // MARK: 도형

    private func rect(_ c: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
    }

    /** 네 갈래 별 */
    private func star(_ r: CGFloat, thin: Bool = false) -> Path {
        let inner = r * (thin ? 0.18 : 0.38)
        var path = Path()
        for i in 0..<8 {
            let a = Double(i) / 8 * 2 * .pi - .pi / 2
            let radius = i.isMultiple(of: 2) ? r : inner
            let point = CGPoint(x: cos(a) * radius, y: sin(a) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/** 시드 고정 난수 (프레임마다 같은 파티클이 같은 궤적을 그리게) */
private final class Random {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(bitPattern: Int64(seed)) &* 0x9E37_79B9_7F4A_7C15 &+ 0x2545_F491_4F6C_DD1D
    }

    func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state % 10_000) / 10_000
    }
}

struct OrderBatchCelebration: View {
    let bonus: Int
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Label {
            Text("묶음 보너스 +\(bonus) 금화")
        } icon: {
            Image(decorative: "toy-planet-hud-star").resizable().scaledToFit()
                .frame(width: 16, height: 16)
        }
            .font(.caption.bold().monospacedDigit())
            .foregroundStyle(ToyPlanetSurface.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(ToyPlanetSurface.cream, in: Capsule())
            .overlay { Capsule().strokeBorder(ToyPlanetSurface.edge) }
            .overlay(alignment: .bottom) {
                if !reduced {
                    // Keep the burst below the capsule as Dynamic Type changes its height.
                    OrderBatchStars()
                        .frame(height: OrderBatchStars.height)
                        .offset(y: OrderBatchStars.height)
                }
            }
            .allowsHitTesting(false)
            .accessibilityIdentifier("order-batch-bonus")
    }
}

private struct OrderBatchStars: View {
    static let height: CGFloat = 42
    @State private var started = Date.now
    private let duration = 0.55

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(started))
            if elapsed < duration {
                Canvas { context, size in
                    let progress = elapsed / duration
                    let travel = 1 - pow(1 - progress, 3)
                    let spread = max(0, size.width / 2 - 10)
                    let art = context.resolve(Image(decorative: "toy-planet-hud-star"))
                    for index in 0..<16 {
                        let angle = Double(index) * .pi / 15
                        let stagger = Double(index % 3) * 3
                        var star = context
                        star.opacity = 1 - progress * progress
                        star.translateBy(x: size.width / 2 + cos(angle) * spread * (0.25 + 0.75 * travel),
                                         y: 8 + sin(angle) * (4 + 14 * travel) + stagger)
                        star.rotate(by: .radians(angle + progress))
                        let side: CGFloat = index.isMultiple(of: 3) ? 10 : 7
                        star.draw(art, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
