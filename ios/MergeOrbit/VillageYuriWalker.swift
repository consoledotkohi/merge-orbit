import SwiftUI
import MergeOrbitCore

struct VillageYuriWalker: View {
    let store: GameStore
    let chapter: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt: Date?
    @State private var elapsed: TimeInterval = 0

    private var isWalking: Bool { scenePhase == .active && !reduceMotion }

    var body: some View {
        if let route = YuriWalkRoute.chapter(chapter) {
            let outfit = store.game.station.wardrobe.equipped(.outfit)?.id
            let rig = YuriWalkRig.outfit(outfit)
            Group {
                if isWalking, let startedAt {
                    TimelineView(.periodic(from: startedAt, by: 1.0 / 30)) { frame in
                        let time = elapsed + max(0, frame.date.timeIntervalSince(startedAt))
                        YuriWalkFrame(route: route, rig: rig, time: time)
                    }
                } else {
                    YuriWalkFrame(route: route, rig: rig, time: elapsed)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: isWalking, initial: true) { _, active in
                let now = Date.now
                if active {
                    startedAt = now
                } else if let startedAt {
                    elapsed += max(0, now.timeIntervalSince(startedAt))
                    self.startedAt = nil
                }
            }
        }
    }
}

private struct YuriWalkRoute: Sendable {
    let points: [CGPoint]
    let distances: [CGFloat]

    // Both restoration paintings share these paths. Coordinates are in the art's 390 × 320 space.
    static func chapter(_ chapter: Int) -> Self? {
        (1...routes.count).contains(chapter) ? routes[chapter - 1] : nil
    }

    private static let routes: [Self] = [
        .init((133, 182), (201, 163), (240, 193)),
        .init((126, 197), (194, 170), (249, 197)),
        .init((129, 171), (195, 152), (253, 178)),
        .init((126, 172), (158, 155), (187, 151)),
        .init((129, 171), (161, 155), (192, 151)),
        .init((133, 177), (195, 153), (252, 178)),
        .init((126, 189), (191, 162), (253, 188)),
    ]

    private init(_ start: (CGFloat, CGFloat), _ middle: (CGFloat, CGFloat), _ end: (CGFloat, CGFloat)) {
        let control = CGPoint(x: 2 * middle.0 - (start.0 + end.0) / 2,
                              y: 2 * middle.1 - (start.1 + end.1) / 2)
        points = (0...32).map { index in
            let t = CGFloat(index) / 32
            let u = 1 - t
            return CGPoint(x: u * u * start.0 + 2 * u * t * control.x + t * t * end.0,
                           y: u * u * start.1 + 2 * u * t * control.y + t * t * end.1)
        }
        var distances: [CGFloat] = [0]
        for (a, b) in zip(points, points.dropFirst()) {
            distances.append(distances[distances.count - 1] + hypot(b.x - a.x, b.y - a.y))
        }
        self.distances = distances
    }

    var length: CGFloat { distances[distances.count - 1] }

    func point(at distance: CGFloat) -> CGPoint {
        let value = min(length, max(0, distance))
        guard let index = distances.dropFirst().firstIndex(where: { $0 >= value }) else {
            return points[points.count - 1]
        }
        let a = points[index - 1]
        let b = points[index]
        let t = (value - distances[index - 1]) / (distances[index] - distances[index - 1])
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

private struct YuriWalkPose {
    let distance: CGFloat
    let facing: CGFloat
    let stride: CGFloat
    let phase: CGFloat
    let weight: CGFloat

    init(time: TimeInterval, length: CGFloat) {
        let travel = length / 10 + 0.8
        let rest: CGFloat = 1.9
        let leg = travel + rest
        let cycle = time.truncatingRemainder(dividingBy: 2 * leg)
        let returning = cycle >= leg
        let local = cycle.truncatingRemainder(dividingBy: leg)
        let walkingTime = min(local, travel)
        let ramp: CGFloat = 0.8
        // Integrate a linear speed ramp at each end, keeping the middle at walking pace.
        let acceleration = min(walkingTime, ramp)
        let steady = min(max(0, walkingTime - ramp), travel - 2 * ramp)
        let deceleration = max(0, walkingTime - (travel - ramp))
        let progress = (acceleration * acceleration / (2 * ramp) + steady
                        + deceleration * (1 - deceleration / (2 * ramp))) * 10
        let walked = min(length, progress)
        distance = returning ? length - walked : walked

        let turn = min(1, max(0, (local - travel - 0.95) / 0.55))
        let easedTurn = turn * turn * (3 - 2 * turn)
        facing = (returning ? -1 : 1) * (1 - 2 * easedTurn)
        stride = 2 * length / max(1, (length / 2.8).rounded())
        phase = walked / stride
        weight = min(1, min(walked, length - walked) / 2.5)
    }

    // During stance the foot stays at its contact point on the path. During swing
    // it travels to its next contact point, with a small lift through the middle.
    func foot(_ side: CGFloat) -> (offset: CGFloat, lift: CGFloat) {
        let step = (phase + side).truncatingRemainder(dividingBy: 1)
        let swing = max(0, (step - 0.5) * 2)
        let easedSwing = swing * swing * (3 - 2 * swing)
        return (weight * stride * (0.25 - step + easedSwing),
                weight * sin(.pi * swing) * 1.45)
    }
}

private struct YuriWalkRig: Sendable {
    let asset: String
    let imageHeight: CGFloat
    let top: CGFloat
    let sole: CGFloat
    let center: CGFloat
    let cuff: CGFloat
    let shoulder: CGPoint
    let armEdge: [CGPoint]

    static func outfit(_ id: String?) -> Self {
        switch id {
        case "outfit-picnic": picnic
        case "outfit-winter": winter
        case "outfit-blossom": blossom
        default: basic
        }
    }

    // Joint locations on the existing full-body outfit art, in a 460-pixel-wide space.
    private static let basic = Self("clay-yuri-default", height: 460, top: 18, sole: 442, center: 230,
                                    cuff: 405, shoulder: (169, 312), edge: [(163, 301), (177, 318), (165, 354), (163, 381)])
    private static let picnic = Self("outfit-picnic", height: 590, top: 44, sole: 492, center: 227,
                                     cuff: 449, shoulder: (165, 342), edge: [(155, 330), (176, 349), (157, 379), (146, 413)])
    private static let winter = Self("outfit-winter", height: 590, top: 44, sole: 492, center: 227,
                                     cuff: 451, shoulder: (158, 353), edge: [(144, 343), (173, 358), (156, 386), (144, 421)])
    private static let blossom = Self("outfit-blossom", height: 590, top: 44, sole: 492, center: 227,
                                      cuff: 448, shoulder: (154, 347), edge: [(145, 332), (164, 350), (152, 385), (143, 420)])

    private init(_ asset: String, height: CGFloat, top: CGFloat, sole: CGFloat, center: CGFloat,
                 cuff: CGFloat, shoulder: (CGFloat, CGFloat), edge: [(CGFloat, CGFloat)]) {
        self.asset = asset
        imageHeight = height
        self.top = top
        self.sole = sole
        self.center = center
        self.cuff = cuff
        self.shoulder = CGPoint(x: shoulder.0, y: shoulder.1)
        armEdge = edge.map { CGPoint(x: $0.0, y: $0.1) }
    }

    func arm(_ side: CGFloat, overlap: CGFloat) -> Path {
        var points = armEdge.map { CGPoint(x: $0.x + overlap, y: $0.y) }
        points.insert(CGPoint(x: 0, y: points[0].y), at: 0)
        points.append(CGPoint(x: 0, y: points[points.count - 1].y))
        return Path { path in
            path.addLines(points.map { CGPoint(x: center + ($0.x - center) * side, y: $0.y) })
            path.closeSubpath()
        }
    }
}

private struct YuriWalkFrame: View {
    let route: YuriWalkRoute
    let rig: YuriWalkRig
    let time: TimeInterval

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let pose = YuriWalkPose(time: time, length: route.length)
            let ground = route.point(at: pose.distance)
            let height = 28 + min(4, max(0, (ground.y - 150) * 0.082))
            var art = context
            art.scaleBy(x: size.width / 390, y: size.height / 320)
            let shadow = CGRect(x: ground.x - height * 0.24, y: ground.y - 1.7,
                                width: height * 0.48, height: 3.4)
            art.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.17)))

            let image = context.resolve(Image(rig.asset))
            let source = CGRect(x: 0, y: 0, width: 460, height: rig.imageHeight)
            let scale = height / (rig.sole - rig.top)
            let direction: CGFloat = pose.facing < 0 ? -1 : 1
            // A front-facing art rig narrows into a three-quarter turn before mirroring.
            let width = 0.72 + 0.28 * abs(pose.facing)
            var figure = art
            figure.translateBy(x: ground.x, y: ground.y)
            figure.scaleBy(x: scale * width * direction, y: scale)
            figure.translateBy(x: -rig.center, y: -rig.sole)

            let sway = sin(2 * .pi * pose.phase) * pose.weight
            for side in [CGFloat(-1), 1] {
                let foot = pose.foot(side < 0 ? 0 : 0.5)
                let contact = route.point(at: pose.distance + foot.offset * direction)
                let left = side < 0
                var boot = figure
                boot.translateBy(x: (contact.x - ground.x) / (scale * width * direction),
                                 y: (contact.y - ground.y - foot.lift) / scale)
                boot.clip(to: Path(CGRect(x: left ? 0 : rig.center, y: rig.cuff - 8,
                                          width: left ? rig.center : 460 - rig.center,
                                          height: rig.sole - rig.cuff + 10)))
                boot.draw(image, in: source)
            }

            // The upper body rises over the planted foot and shifts to it before toe-off.
            let rise = (1 - cos(4 * .pi * pose.phase)) * 0.4 * pose.weight
            figure.translateBy(x: sway * 0.33 / scale, y: -rise / scale)
            for side in [CGFloat(-1), 1] {
                let shoulderX = rig.center + (rig.shoulder.x - rig.center) * side
                var arm = figure
                arm.translateBy(x: shoulderX, y: rig.shoulder.y)
                arm.rotate(by: .degrees(Double(-sway * side * 13)))
                arm.translateBy(x: -shoulderX, y: -rig.shoulder.y)
                arm.clip(to: rig.arm(side, overlap: 12))
                arm.draw(image, in: source)
            }

            var torso = Path(CGRect(x: 0, y: 0, width: 460, height: rig.cuff))
            torso.addPath(rig.arm(-1, overlap: 1))
            torso.addPath(rig.arm(1, overlap: 1))
            // Clip the torso before subtracting sleeves, which can extend below the cuff.
            figure.clip(to: Path(CGRect(x: 0, y: 0, width: 460, height: rig.cuff)))
            figure.clip(to: torso, style: FillStyle(eoFill: true))
            figure.draw(image, in: source)
        }
    }
}
