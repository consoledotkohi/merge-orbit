import SwiftUI

/**
 보드 위 파티클 효과. Canvas 한 장에 시간에 따라 계산해서 그린다 (상태 없음, 같은 id면 같은 모양).
 - 합치기: 칸 섬광 → 충격파 고리 → 별 파티클(중력) → 반짝이 / 큰 합치기는 빛줄기 (보드 전체 번쩍임은 없음)
 - 고철: 타일이 네 조각으로 깨져 튀고 먼지가 퍼짐
 - 생성: 생성기 둘레에 작은 고리 + 불꽃
 - 글자: 콤보, 최고 단계가 통통 튀며 떠오름
 */
struct EffectsLayer: View {
    let effects: [BoardEffect]
    let grid: BoardGrid
    private var side: CGFloat { grid.artSide }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                for effect in effects {
                    let elapsed = timeline.date.timeIntervalSince(effect.start)
                    guard elapsed >= 0, elapsed < effect.duration else { continue }
                    let center = grid.center(of: effect.position)
                    switch effect.kind {
                    case .merge(let chain, let tier):
                        drawMerge(&context, at: center, t: elapsed, tint: chain.tint, tier: tier, seed: effect.id)
                    case .scrap:
                        drawScrap(&context, at: center, t: elapsed, seed: effect.id)
                    case .spawn(let chain):
                        drawSpawn(&context, at: center, t: elapsed, tint: chain.tint, seed: effect.id)
                    case .text(let text, let gold):
                        drawText(&context, text, at: center, t: elapsed, gold: gold)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: 합치기

    private func drawMerge(_ context: inout GraphicsContext, at c: CGPoint,
                           t: TimeInterval, tint: Color, tier: Int, seed: Int) {
        let big = tier >= ItemSpecial.bigMergeLevel
        let power = 0.8 + CGFloat(tier) * 0.12

        let durationScale = big ? 1.0 : 1.5

        // 시작 속도를 유지하고 끝으로 갈수록 늦춰 기존 범위 안에서 사라지게 한다.
        func progress(_ elapsed: TimeInterval, over duration: TimeInterval) -> Double {
            let linear = elapsed / (duration * durationScale)
            return linear + (durationScale - 1) * linear * (1 - linear)
        }

        // 빛줄기 (큰 합치기): 천천히 도는 부채꼴
        if big, t < 1.1 {
            var rays = context
            rays.translateBy(x: c.x, y: c.y)
            rays.rotate(by: .radians(t * 1.4))
            rays.opacity = 0.5 * sin(.pi * min(1, t / 1.1))
            let length = side * 3.2
            for i in 0..<10 {
                var ray = Path()
                let a = Double(i) / 10 * 2 * .pi
                ray.move(to: .zero)
                ray.addLine(to: CGPoint(x: cos(a - 0.09) * length, y: sin(a - 0.09) * length))
                ray.addLine(to: CGPoint(x: cos(a + 0.09) * length, y: sin(a + 0.09) * length))
                ray.closeSubpath()
                rays.fill(ray, with: .radialGradient(Gradient(colors: [.white, tint.opacity(0)]),
                                                     center: .zero, startRadius: 0, endRadius: length))
            }
        }

        // 섬광: 순간 하얗게 부풀었다 사라짐
        if t < 0.18 * durationScale {
            let p = progress(t, over: 0.18)
            let r = side * (0.35 + 0.45 * p) * power
            var glow = context
            glow.opacity = 1 - p
            glow.fill(Path(ellipseIn: rect(c, r)),
                      with: .radialGradient(Gradient(colors: [.white, tint.opacity(0.6), tint.opacity(0)]),
                                            center: c, startRadius: 0, endRadius: r))
        }

        // 충격파 고리 (두 겹)
        for (index, delay) in [0.0, 0.08].enumerated() {
            let local = t - delay
            guard local > 0, local < 0.45 * durationScale else { continue }
            let p = progress(local, over: 0.45)
            let eased = 1 - pow(1 - p, 3)
            let r = side * (0.3 + 1.1 * eased) * power
            var ring = context
            ring.opacity = (1 - p) * (index == 0 ? 1 : 0.6)
            ring.stroke(Path(ellipseIn: rect(c, r)), with: .color(index == 0 ? tint : .white),
                        lineWidth: side * 0.12 * (1 - p) + 1)
        }

        // 별 파티클: 사방으로 튀어서 감속 + 중력, 회전하며 사라짐
        let count = big ? 30 : 10 + tier * 2
        for i in 0..<count {
            let r = Random(seed: seed &* 31 &+ i)
            let life = 0.55 + r.next() * 0.35 + (big ? 0.3 : 0)
            guard t < life * durationScale else { continue }
            let p = progress(t, over: life)
            let motionTime = big ? t : p * life
            let angle = r.next() * 2 * .pi
            let speed = side * (1.4 + r.next() * 2.2) * power
            let drag = 5.0
            let travel = speed * (1 - exp(-drag * motionTime)) / drag
            let gravity = side * 2.6 * motionTime * motionTime
            let x = c.x + cos(angle) * travel
            let y = c.y + sin(angle) * travel + gravity
            let size = side * (0.06 + r.next() * 0.07) * (1 - p * 0.7)
            var spark = context
            spark.opacity = 1 - pow(p, 2)
            spark.translateBy(x: x, y: y)
            spark.rotate(by: .radians(angle + motionTime * 8))
            let color: Color = i % 4 == 0 ? .white : (i % 4 == 1 && tier >= 5 ? Theme.credit : tint)
            spark.fill(star(size), with: .color(color))
        }

        // 반짝이: 조금 늦게 주변에서 깜빡
        if t > 0.12 {
            for i in 0..<(big ? 12 : 5) {
                let r = Random(seed: seed &* 97 &+ i)
                let start = 0.12 + r.next() * 0.3
                let local = t - start
                guard local > 0, local < 0.35 * durationScale else { continue }
                let distance = side * (0.5 + r.next() * 0.9) * power
                let angle = r.next() * 2 * .pi
                let phase = big ? .pi * local / 0.35 : .pi * progress(local, over: 0.35)
                let twinkle = sin(phase)
                var dot = context
                dot.opacity = twinkle
                dot.translateBy(x: c.x + cos(angle) * distance, y: c.y + sin(angle) * distance)
                dot.fill(star(side * 0.1 * twinkle, thin: true), with: .color(.white))
            }
        }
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

    // MARK: 글자

    private func drawText(_ context: inout GraphicsContext, _ string: String, at c: CGPoint, t: TimeInterval, gold: Bool) {
        // 0~0.18초: 통 튀어나옴 / 이후: 천천히 떠오르며 사라짐
        let pop = t < 0.18 ? 0.4 + 0.9 * sin(.pi / 2 * t / 0.18) * 1.15 : 1.0 + 0.15 * exp(-(t - 0.18) * 12)
        let rise = side * 0.9 * min(1, t / 1.1)
        var label = context
        label.opacity = t > 0.7 ? max(0, 1 - (t - 0.7) / 0.4) : 1
        label.translateBy(x: c.x, y: c.y - side * 0.55 - rise)
        label.scaleBy(x: pop, y: pop)
        let font = Font.system(size: side * 0.36, weight: .black, design: .rounded)
        let color = gold ? Theme.credit : .white
        // 테두리 대신 그림자 여러 겹
        for offset in [CGSize(width: 0, height: 2), CGSize(width: 1.5, height: 0), CGSize(width: -1.5, height: 0)] {
            label.draw(Text(string).font(font).foregroundStyle(Color.black.opacity(0.7)),
                       at: CGPoint(x: offset.width, y: offset.height))
        }
        label.draw(Text(string).font(font).foregroundStyle(color), at: .zero)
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
