import SwiftUI
import MergeOrbitCore

struct VillageYuriWalker: View {
    let store: GameStore
    let chapter: Int
    var portraitRoute: [CGPoint]? = nil
    var destination: CGPoint? = nil
    var approach: [CGPoint] = []
    var dockingGuest: GuestSpecies? = nil

    var body: some View {
        let artHeight: CGFloat = portraitRoute == nil ? 320 : 585
        let road = if let portraitRoute {
            YuriWalkRoute(portraitRoute.map { artPoint($0, height: artHeight) })
        } else {
            YuriWalkRoute.chapter(chapter)
        }
        if let road {
            let wardrobe = store.game.station.wardrobe
            let stop = destination.map {
                VillageWalkStop(door: artPoint($0, height: artHeight),
                                approach: approach.map { artPoint($0, height: artHeight) })
            }
            VillageCompanions(road: road, artHeight: artHeight, stop: stop, dockingGuest: dockingGuest,
                              rig: .outfit(wardrobe.equipped(.outfit)?.id),
                              paint: .equipped(wardrobe.equipped(.paint)?.id))
                .id(chapter)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func artPoint(_ point: CGPoint, height: CGFloat) -> CGPoint {
        CGPoint(x: point.x * 390, y: point.y * height)
    }
}

private struct VillageWalkStop: Equatable {
    let door: CGPoint
    let approach: [CGPoint]

    func position(for actor: VillageWalker, on road: YuriWalkRoute) -> YuriWalkPosition {
        let ground = CGPoint(x: door.x + (actor == .yuri ? -20 : 20), y: door.y)
        let junction = road.nearestDistance(to: approach.first ?? ground)
        guard let spur = YuriWalkRoute([road.point(at: junction)] + approach + [ground]) else {
            return .init(roadDistance: junction)
        }
        return .init(roadDistance: junction, spur: spur, spurDistance: spur.length)
    }
}

private struct VillageCompanions: View {
    let road: YuriWalkRoute
    let artHeight: CGFloat
    let stop: VillageWalkStop?
    let dockingGuest: GuestSpecies?
    let rig: YuriWalkRig
    let paint: BiboWalkPaint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt: Date?
    @State private var elapsed: TimeInterval = 0
    @State private var yuri = YuriWalkPlan(actor: .yuri)
    @State private var bibo = YuriWalkPlan(actor: .bibo)
    @State private var guestArrivalStart: TimeInterval?

    private var isWalking: Bool { scenePhase == .active && !reduceMotion }

    var body: some View {
        Group {
            if isWalking, let startedAt {
                TimelineView(.periodic(from: startedAt, by: 1.0 / 30)) { tick in
                    frame(at: clock(tick.date))
                }
            } else {
                frame(at: elapsed)
            }
        }
        .onChange(of: isWalking, initial: true) { _, active in
            let now = Date.now
            if active {
                startedAt = now
            } else {
                elapsed = clock(now)
                startedAt = nil
            }
        }
        .onChange(of: dockingGuest, initial: true) { _, guest in
            guestArrivalStart = guest == nil ? nil : clock(.now)
        }
        .onChange(of: stop, initial: true) { _, stop in
            let time = clock(.now)
            let nextYuri = yuri.redirect(to: stop, on: road, at: time)
            let nextBibo = bibo.redirect(to: stop, on: road, at: time)
            if let stop, stop != yuri.stop || stop != bibo.stop,
               let yuriDuration = nextYuri.journey?.duration, let biboDuration = nextBibo.journey?.duration {
                let arrival = max(yuriDuration, biboDuration)
                yuri = nextYuri.timed(to: arrival)
                bibo = nextBibo.timed(to: arrival + 0.18)
            } else {
                yuri = nextYuri
                bibo = nextBibo
            }
        }
    }

    private func clock(_ date: Date) -> TimeInterval {
        elapsed + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    private func frame(at time: TimeInterval) -> some View {
        let snapToGate = reduceMotion && dockingGuest != nil
        let yuriTime = snapToGate ? yuri.begins + (yuri.journey?.duration ?? 0) : time
        let biboTime = snapToGate ? bibo.begins + (bibo.journey?.duration ?? 0) : time
        return VillageWalkFrame(artHeight: artHeight, rig: rig, paint: paint, time: reduceMotion ? 0 : time,
                                yuri: yuri.sample(at: yuriTime, on: road),
                                bibo: bibo.sample(at: biboTime, on: road))
            .overlay {
                if let dockingGuest, let stop {
                    dockingArrival(dockingGuest, door: stop.door, elapsed: time - (guestArrivalStart ?? time))
                }
            }
    }

    private func dockingArrival(_ guest: GuestSpecies, door: CGPoint, elapsed: TimeInterval) -> some View {
        let junction = road.nearestDistance(to: door)
        let start = min(road.length, junction + 76)
        let progress = reduceMotion ? 1 : min(1, max(0, elapsed / 1.9))
        let ground = progress < 0.85
            ? road.point(at: start + (junction - start) * (progress / 0.85))
            : road.point(at: junction).mixed(with: door, fraction: (progress - 0.85) / 0.15)
        let pose = progress == 1 ? "idle" : (Int(max(0, elapsed) * 6) % 2 == 0 ? "walk1" : "walk2")
        return GeometryReader { proxy in
            let scale = proxy.size.width / 390
            Image(decorative: "resident-\(guest.rawValue)-\(pose)")
                .resizable()
                .frame(width: 38 * scale, height: 38 * scale)
                .position(x: ground.x * scale, y: ground.y / artHeight * proxy.size.height - 13 * scale)
        }
    }
}

private struct YuriWalkRoute: Equatable, Sendable {
    let points: [CGPoint]
    let distances: [CGFloat]

    // Coordinates of the shared paths on both legacy landscape paintings.
    static func chapter(_ chapter: Int) -> Self? {
        (1...routes.count).contains(chapter) ? routes[chapter - 1] : nil
    }

    private static let routes: [Self?] = [
        .init((133, 182), (201, 163), (240, 193)),
        .init((126, 197), (194, 170), (249, 197)),
        .init((129, 171), (195, 152), (253, 178)),
        .init((126, 172), (158, 155), (187, 151)),
        .init((129, 171), (161, 155), (192, 151)),
        .init((133, 177), (195, 153), (252, 178)),
        .init((126, 189), (191, 162), (253, 188)),
    ]

    private init?(_ start: (CGFloat, CGFloat), _ middle: (CGFloat, CGFloat), _ end: (CGFloat, CGFloat)) {
        let control = CGPoint(x: 2 * middle.0 - (start.0 + end.0) / 2,
                              y: 2 * middle.1 - (start.1 + end.1) / 2)
        self.init((0...32).map { index in
            let t = CGFloat(index) / 32
            let u = 1 - t
            return CGPoint(x: u * u * start.0 + 2 * u * t * control.x + t * t * end.0,
                           y: u * u * start.1 + 2 * u * t * control.y + t * t * end.1)
        })
    }

    init?(_ input: [CGPoint]) {
        var points: [CGPoint] = []
        var distances: [CGFloat] = []
        for point in input where point.x.isFinite && point.y.isFinite {
            if let last = points.last, let distance = distances.last {
                let difference = hypot(point.x - last.x, point.y - last.y)
                guard difference > 0.001 else { continue }
                distances.append(distance + difference)
            } else {
                distances.append(0)
            }
            points.append(point)
        }
        guard points.count >= 2 else { return nil }
        self.points = points
        self.distances = distances
    }

    var length: CGFloat { distances[distances.count - 1] }

    func point(at distance: CGFloat) -> CGPoint {
        if distance <= 0 { return points[0] }
        if distance >= length { return points[points.count - 1] }
        let value = distance
        let index = distances.dropFirst().firstIndex(where: { $0 >= value }) ?? distances.count - 1
        let a = points[index - 1]
        let b = points[index]
        let t = (value - distances[index - 1]) / (distances[index] - distances[index - 1])
        return a.mixed(with: b, fraction: t)
    }

    func sharedDistance(with other: Self) -> CGFloat {
        let count = zip(points, other.points).prefix { $0 == $1 }.count
        return count > 1 ? distances[count - 1] : 0
    }

    func nearestDistance(to point: CGPoint) -> CGFloat {
        var nearest: CGFloat = .infinity
        var station: CGFloat = 0
        for i in 1..<points.count {
            let a = points[i - 1]
            let b = points[i]
            let dx = b.x - a.x
            let dy = b.y - a.y
            let t = min(1, max(0, ((point.x - a.x) * dx + (point.y - a.y) * dy) / (dx * dx + dy * dy)))
            let projected = a.mixed(with: b, fraction: t)
            let distance = hypot(point.x - projected.x, point.y - projected.y)
            if distance < nearest {
                nearest = distance
                station = distances[i - 1] + (distances[i] - distances[i - 1]) * t
            }
        }
        return station
    }
}

private extension CGPoint {
    func mixed(with other: CGPoint, fraction: CGFloat) -> CGPoint {
        CGPoint(x: x + (other.x - x) * fraction, y: y + (other.y - y) * fraction)
    }
}

private enum VillageWalker {
    case yuri, bibo

    var patrolSpeed: CGFloat { self == .yuri ? 13 : 19 }
    var rest: TimeInterval { self == .yuri ? 1.9 : 1.1 }
}

private struct YuriWalkPosition {
    let roadDistance: CGFloat
    var spur: YuriWalkRoute? = nil
    var spurDistance: CGFloat = 0

    func point(on road: YuriWalkRoute) -> CGPoint {
        spur?.point(at: spurDistance) ?? road.point(at: roadDistance)
    }
}

private struct YuriWalkSample {
    let position: YuriWalkPosition
    let ground: CGPoint
    let before: CGPoint
    let after: CGPoint
    let traveled: CGFloat
    let stride: CGFloat
    let reach: CGFloat
    let weight: CGFloat
    let run: CGFloat
    let roadDirection: CGFloat

    var facing: CGFloat {
        let dx = after.x - before.x
        let dy = after.y - before.y
        let magnitude = hypot(dx, dy)
        return magnitude > 0.001 ? dx / magnitude : 0
    }

    func contact(offset: CGFloat) -> CGPoint {
        ground.mixed(with: offset < 0 ? before : after, fraction: min(1, abs(offset) / reach))
    }
}

private struct YuriWalkJourney {
    let start: YuriWalkPosition
    let end: YuriWalkPosition
    let speed: CGFloat
    var arrival: TimeInterval? = nil

    private var roadLength: CGFloat { abs(end.roadDistance - start.roadDistance) }

    // When door paths share a prefix, turn at their fork instead of returning to the main road.
    private var sharedSpur: CGFloat {
        guard roadLength < 0.001, let from = start.spur, let to = end.spur else { return 0 }
        return min(start.spurDistance, end.spurDistance, from.sharedDistance(with: to))
    }

    private var exiting: CGFloat { start.spurDistance - sharedSpur }
    private var length: CGFloat { exiting + roadLength + end.spurDistance - sharedSpur }
    private var ramp: TimeInterval {
        if let arrival { return min(0.38, arrival / 3) }
        return min(0.65, length / speed)
    }

    var duration: TimeInterval { arrival ?? (length / speed + ramp) }

    func rushing(to target: TimeInterval? = nil) -> Self {
        var journey = self
        journey.arrival = target ?? (1.05 + 2.10 * (1 - exp(-length / 170)))
        return journey
    }

    func sample(at time: TimeInterval, on road: YuriWalkRoute) -> YuriWalkSample {
        let t = min(duration, max(0, time))
        let peakSpeed = arrival == nil ? speed : length / (duration - ramp)
        let acceleration = min(t, ramp)
        let steady = min(max(0, t - ramp), duration - 2 * ramp)
        let deceleration = max(0, t - (duration - ramp))
        let traveled = if t >= duration {
            length
        } else {
            peakSpeed * (acceleration * acceleration / (2 * ramp)
                         + steady + deceleration * (1 - deceleration / (2 * ramp)))
        }
        let position = position(at: traveled)
        let weight = ramp > 0 ? min(1, min(t, duration - t) / ramp) : 0
        let run = arrival == nil ? 0 : min(1, max(0, (peakSpeed - speed) / 42))
        // Tempo follows distance. Limit how far the boots extend even on the longest dash.
        let stride = arrival == nil ? speed * 0.55 + 1.5 : max(speed * 0.55 + 1.5, peakSpeed / 3.6)
        let reach = min(stride / 4, 4.8)
        let ahead = self.position(at: traveled + (weight > 0 ? reach : 0))
        let behind = self.position(at: traveled - (weight > 0 ? reach : 0))
        return .init(position: position, ground: position.point(on: road),
                     before: behind.point(on: road), after: ahead.point(on: road),
                     traveled: traveled, stride: stride, reach: reach, weight: weight, run: run,
                     roadDirection: ahead.roadDistance - behind.roadDistance)
    }

    private func position(at traveled: CGFloat) -> YuriWalkPosition {
        let distance = min(length, max(0, traveled))
        if distance >= length { return end }
        if distance < exiting {
            return .init(roadDistance: start.roadDistance, spur: start.spur,
                         spurDistance: start.spurDistance - distance)
        }
        let remaining = distance - exiting
        if remaining < roadLength {
            let direction: CGFloat = end.roadDistance >= start.roadDistance ? 1 : -1
            return .init(roadDistance: start.roadDistance + direction * remaining)
        }
        return .init(roadDistance: end.roadDistance, spur: end.spur, spurDistance: sharedSpur + remaining - roadLength)
    }
}

private struct YuriWalkPlan {
    let actor: VillageWalker
    var journey: YuriWalkJourney? = nil
    var begins: TimeInterval = 0
    var stop: VillageWalkStop? = nil

    func redirect(to stop: VillageWalkStop?, on road: YuriWalkRoute, at time: TimeInterval) -> Self {
        guard self.stop != stop else { return self }
        let current = sample(at: time, on: road)
        let towardEnd = current.roadDirection == 0
            ? current.position.roadDistance < road.length / 2
            : current.roadDirection > 0
        let end = stop?.position(for: actor, on: road)
            ?? YuriWalkPosition(roadDistance: towardEnd ? road.length : 0)
        let movement = YuriWalkJourney(start: current.position, end: end, speed: actor.patrolSpeed)
        return Self(actor: actor, journey: stop == nil ? movement : movement.rushing(), begins: time, stop: stop)
    }

    func timed(to arrival: TimeInterval) -> Self {
        var plan = self
        plan.journey = journey?.rushing(to: arrival)
        return plan
    }

    func sample(at time: TimeInterval, on road: YuriWalkRoute) -> YuriWalkSample {
        let local = max(0, time - begins)
        if let journey, stop != nil || local < journey.duration {
            return journey.sample(at: local, on: road)
        }

        let startsAtEnd = journey.map { $0.end.roadDistance > 0 } ?? (actor == .bibo)
        let patrolTime = max(0, local - (journey?.duration ?? 0))
        let from = YuriWalkPosition(roadDistance: startsAtEnd ? road.length : 0)
        let to = YuriWalkPosition(roadDistance: startsAtEnd ? 0 : road.length)
        let outgoing = YuriWalkJourney(start: from, end: to, speed: actor.patrolSpeed)
        let interval = outgoing.duration + actor.rest
        let cycle = patrolTime.truncatingRemainder(dividingBy: 2 * interval)
        let leg = cycle < interval ? outgoing : YuriWalkJourney(start: to, end: from, speed: actor.patrolSpeed)
        return leg.sample(at: cycle.truncatingRemainder(dividingBy: interval), on: road)
    }
}

private struct YuriWalkPose {
    let phase: CGFloat
    let reach: CGFloat
    let weight: CGFloat
    let run: CGFloat

    init(_ sample: YuriWalkSample) {
        reach = sample.reach
        phase = sample.traveled / sample.stride
        weight = sample.weight
        run = sample.run
    }

    func foot(_ side: CGFloat) -> (offset: CGFloat, lift: CGFloat) {
        let step = (phase + side).truncatingRemainder(dividingBy: 1)
        let stance = 0.5 - 0.12 * run
        let swing = max(0, (step - stance) / (1 - stance))
        let easedSwing = swing * swing * (3 - 2 * swing)
        let reachPhase = stance / 2 - step + easedSwing
        return (weight * reach * 4 * reachPhase, weight * sin(.pi * swing) * (1.45 + 2 * run))
    }
}

private struct BiboWalkPaint {
    let asset: String
    let source: CGSize
    let content: CGRect

    static func equipped(_ id: String?) -> Self {
        switch id {
        case let id? where ["paint-picnic", "paint-winter", "paint-blossom"].contains(id):
            Self(asset: id, source: CGSize(width: 460, height: 590),
                 content: CGRect(x: 78, y: 228, width: 324, height: 316))
        default:
            Self(asset: "clay-vivo-default", source: CGSize(width: 300, height: 300),
                 content: CGRect(x: 12, y: 16, width: 276, height: 267))
        }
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

private struct VillageWalkFrame: View {
    let artHeight: CGFloat
    let rig: YuriWalkRig
    let paint: BiboWalkPaint
    let time: TimeInterval
    let yuri: YuriWalkSample
    let bibo: YuriWalkSample

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            var art = context
            art.scaleBy(x: size.width / 390, y: size.height / artHeight)
            let yuriHeight = height(at: yuri.ground, in: size)
            let biboHeight = height(at: bibo.ground, in: size)
            let biboGround = passingPosition(yuriHeight: yuriHeight, biboHeight: biboHeight)
            drawShadow(at: yuri.ground, height: yuriHeight, widthRatio: 0.46, in: art)
            drawShadow(at: biboGround, height: biboHeight, widthRatio: 0.40, in: art)
            if biboGround.y < yuri.ground.y {
                drawBibo(at: biboGround, besideHeight: biboHeight, in: art)
                drawYuri(height: yuriHeight, in: art)
            } else {
                drawYuri(height: yuriHeight, in: art)
                drawBibo(at: biboGround, besideHeight: biboHeight, in: art)
            }
        }
    }

    private func height(at ground: CGPoint, in size: CGSize) -> CGFloat {
        if artHeight == 320 {
            let depth = min(1, max(0, (ground.y / artHeight - 0.35) / 0.55))
            return 28 + 7 * depth
        }
        let depth = min(1, max(0, (ground.y / artHeight - 0.26) / 0.66))
        // Portrait art fits inside the HUD and navigation. Base the physical height on
        // the fitted painting width, then convert back into the painting's coordinates.
        let widthProgress = min(1, max(0, (size.width - 311) / 129))
        let screenHeight = 36 + 5 * widthProgress + 6 * depth
        return screenHeight * artHeight / size.height
    }

    private func passingPosition(yuriHeight: CGFloat, biboHeight: CGFloat) -> CGPoint {
        let dx = bibo.ground.x - yuri.ground.x
        let dy = bibo.ground.y - yuri.ground.y
        let clearance = 0.35 * (yuriHeight + biboHeight)
        let proximity = min(1, max(0, (1.55 * clearance - hypot(dx, dy)) / (0.65 * clearance)))
        guard proximity > 0 else { return bibo.ground }

        // Bibo yields beside the travel line. For a horizontal stretch, it floats
        // forward in depth so Yuri's feet can keep following the painted trail.
        let moving = bibo.weight > 0 ? bibo : yuri
        let travelX = abs(moving.after.x - moving.before.x)
        let travelY = abs(moving.after.y - moving.before.y)
        let magnitude = hypot(travelX, travelY)
        let sideX = magnitude > 0.001 ? travelY / magnitude : 1
        let sideY = magnitude > 0.001 ? travelX / magnitude : 0
        let along = dx * sideY - dy * sideX
        let across = dx * sideX + dy * sideY
        let needed = sqrt(max(0, clearance * clearance - along * along))
        let push = min(clearance, max(0, needed - across)) * proximity * proximity * (3 - 2 * proximity)
        return CGPoint(x: bibo.ground.x + sideX * push, y: bibo.ground.y + sideY * push)
    }

    private func drawShadow(at ground: CGPoint, height: CGFloat, widthRatio: CGFloat, in art: GraphicsContext) {
        let width = height * widthRatio
        let thickness = height * 0.075
        let shadow = CGRect(x: ground.x - width / 2, y: ground.y - thickness / 2,
                            width: width, height: thickness)
        art.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.15)))
    }

    private func drawBibo(at ground: CGPoint, besideHeight: CGFloat, in art: GraphicsContext) {
        let bob = sin(time * 2.5) * 1.15
        let scale = besideHeight * 0.68 / paint.content.height
        var sprite = art
        sprite.translateBy(x: ground.x, y: ground.y - besideHeight * 0.43 + bob)
        sprite.rotate(by: .degrees(Double(bibo.facing * bibo.weight * 5 + sin(time * 2.5) * 2)))
        sprite.scaleBy(x: scale, y: scale)
        sprite.draw(art.resolve(Image(paint.asset)),
                    in: CGRect(x: -paint.content.midX, y: -paint.content.midY,
                               width: paint.source.width, height: paint.source.height))
    }

    private func drawYuri(height: CGFloat, in art: GraphicsContext) {
        let pose = YuriWalkPose(yuri)
        let ground = yuri.ground
        let image = art.resolve(Image(rig.asset))
        let source = CGRect(x: 0, y: 0, width: 460, height: rig.imageHeight)
        let scale = height / (rig.sole - rig.top)
        let direction: CGFloat = yuri.facing < 0 ? -1 : 1
        // A front-facing art rig narrows into a three-quarter turn before mirroring.
        let width = 1 - 0.22 * abs(yuri.facing) * pose.weight
        var figure = art
        figure.translateBy(x: ground.x, y: ground.y)
        figure.scaleBy(x: scale * width * direction, y: scale)
        figure.translateBy(x: -rig.center, y: -rig.sole)

        let sway = sin(2 * .pi * pose.phase) * pose.weight
        for side in [CGFloat(-1), 1] {
            let foot = pose.foot(side < 0 ? 0 : 0.5)
            let contact = yuri.contact(offset: foot.offset)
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
        let rise = (1 - cos(4 * .pi * pose.phase)) * (0.4 + 0.55 * pose.run) * pose.weight
        let lean = abs(yuri.facing) * pose.run * pose.weight
        figure.translateBy(x: (sway * 0.33 + lean * 1.7) / scale, y: -rise / scale)
        for side in [CGFloat(-1), 1] {
            let shoulderX = rig.center + (rig.shoulder.x - rig.center) * side
            var arm = figure
            arm.translateBy(x: shoulderX, y: rig.shoulder.y)
            arm.rotate(by: .degrees(Double(-sway * side * (13 + 13 * pose.run))))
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
