import SwiftUI

struct EffectsLayer: View {
    let effects: [BoardEffect]
    let side: CGFloat
    let stride: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                for effect in effects {
                    let t = CGFloat(timeline.date.timeIntervalSince(effect.start) / (effect.duration * 0.45))
                    guard t >= 0, t < 1 else { continue }
                    var local = context
                    local.translateBy(x: CGFloat(effect.position.column) * stride + side / 2,
                                      y: CGFloat(effect.position.row) * stride + side / 2)
                    local.opacity = Double(1 - t * t)
                    let color: Color
                    let count: Int
                    let radius: CGFloat
                    var debris = false
                    switch effect.kind {
                    case .merge(let chain, let tier):
                        color = chain.tint
                        count = tier >= ItemSpecial.bigMergeLevel ? 32 : 12 + tier
                        radius = side * (0.9 + CGFloat(tier) * 0.16)
                    case .spawn(let chain):
                        color = chain.tint
                        count = 7
                        radius = side * 0.7
                    case .scrap:
                        color = .gray
                        count = 10
                        radius = side * 0.8
                        debris = true
                    }
                    let travel = radius * (1 - pow(1 - t, 4))
                    if !debris && t < 0.45 {
                        var halo = local
                        halo.opacity = Double(1 - t / 0.45)
                        let r = travel + side * 0.16
                        let ring = Path(ellipseIn: CGRect(x: -r, y: -r, width: 2*r, height: 2*r))
                        halo.stroke(ring, with: .color(color), lineWidth: side * 0.10)
                        halo.stroke(ring, with: .color(.white), lineWidth: 1.5)
                    }
                    for i in 0..<count {
                        let angle = CGFloat(i) * 2.4 + CGFloat(effect.id)
                        let distance = travel * (0.65 + CGFloat(i % 5) * 0.1)
                        var spark = local
                        spark.translateBy(x: cos(angle) * distance,
                                          y: sin(angle) * distance + side * t * t * (debris ? 1.4 : 0.45))
                        spark.rotate(by: .radians(Double(angle + 4*t)))
                        let r = side * (debris ? 0.105 : 0.075) * (1 - t)
                        let ink = GraphicsContext.Shading.color(i.isMultiple(of: 3) ? .white : color)
                        if debris {
                            spark.fill(Path(CGRect(x: -r, y: -r, width: r*2, height: r*2)), with: ink)
                        } else {
                            for _ in 0..<2 {
                                spark.fill(Path(ellipseIn: CGRect(x: -r, y: -r/4, width: 2*r, height: r/2)), with: ink)
                                spark.rotate(by: .degrees(90))
                            }
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
