import SwiftUI
import MergeOrbitCore

struct RestorationVillageArt {
    struct Site {
        let id: Int
        let center: CGPoint
        let outline: Path
        var sceneID: String { "restoration-site-\(id)" }

        init(_ id: Int, center: CGPoint, edge: [(CGFloat, CGFloat)]) {
            self.id = id
            self.center = center
            self.outline = Path { path in
                path.addLines(edge.map { CGPoint(x: $0.0, y: $0.1) })
                path.closeSubpath()
            }
        }

        func hitPath(in size: CGSize) -> Path {
            let transform = CGAffineTransform(scaleX: size.width / 390, y: size.height / 320)
            let point = center.applying(transform)
            let minimumTarget = CGRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44)
            return outline.applying(transform).union(Path(minimumTarget))
        }
    }

    let chapter: Int
    let aspectRatio: CGFloat
    let sites: [Site]

    func image(_ complete: Bool) -> Image {
        Image(decorative: "restoration-\(chapter)-\(complete ? "complete" : "ruin")")
    }

    // Ground positions on both paintings, in lantern, pot, flag, picnic order.
    var decorationFeet: [CGPoint] {
        let anchors: [(CGFloat, CGFloat)]
        switch chapter {
        case 1: anchors = [(39, 213), (349, 216), (351, 177), (123, 245)]
        case 2: anchors = [(39, 201), (350, 214), (344, 184), (137, 265)]
        case 3: anchors = [(33, 207), (355, 216), (347, 170), (125, 246)]
        case 4: anchors = [(34, 205), (351, 224), (349, 166), (131, 247)]
        case 5: anchors = [(31, 205), (355, 216), (349, 168), (132, 246)]
        case 6: anchors = [(30, 206), (350, 221), (349, 174), (139, 247)]
        default: anchors = [(34, 214), (350, 232), (345, 173), (132, 254)]
        }
        return anchors.map { CGPoint(x: $0.0, y: $0.1) }
    }

    static func chapter(_ chapter: Int) -> Self? {
        switch chapter {
        case 1: orbit
        case 2: frostia
        case 3: verdan
        case 4: nebula
        case 5: voltara
        case 6: echo
        case 7: lastLight
        default: nil
        }
    }

    // Polygons follow the negative space between neighbors and include the completed halo.
    // Coordinates describe the paintings in a common 390 by 320 space.
    private static let orbit = Self(chapter: 1, aspectRatio: 979.0 / 803, sites: [
        Site(11, center: CGPoint(x: 205, y: 117), edge: [(139,45),(253,45),(259,125),(250,161),(144,163),(140,141)]),
        Site(12, center: CGPoint(x: 103, y: 130), edge: [(44,81),(139,81),(140,141),(144,163),(137,171),(49,171)]),
        Site(13, center: CGPoint(x: 295, y: 130), edge: [(254,79),(347,79),(350,167),(312,168),(281,158),(250,161),(259,125)]),
        Site(16, center: CGPoint(x: 93, y: 199), edge: [(39,171),(141,169),(142,239),(122,245),(43,243)]),
        Site(14, center: CGPoint(x: 192, y: 211), edge: [(141,176),(225,170),(244,206),(244,243),(144,244)]),
        Site(15, center: CGPoint(x: 290, y: 196), edge: [(249,161),(281,158),(312,168),(342,171),(345,241),(244,243),(244,206),(230,176)])
    ])

    private static let frostia = Self(chapter: 2, aspectRatio: 958.0 / 771, sites: [
        Site(21, center: CGPoint(x: 195, y: 106), edge: [(134,21),(264,21),(264,132),(239,156),(153,157),(135,130)]),
        Site(22, center: CGPoint(x: 83, y: 148), edge: [(29,105),(132,99),(135,135),(145,158),(129,183),(24,185)]),
        Site(23, center: CGPoint(x: 305, y: 149), edge: [(270,94),(357,91),(363,180),(339,188),(255,182),(251,151)]),
        Site(26, center: CGPoint(x: 81, y: 220), edge: [(27,184),(127,184),(139,258),(26,265)]),
        Site(24, center: CGPoint(x: 188, y: 232), edge: [(148,171),(221,173),(239,261),(143,270),(135,249)]),
        Site(25, center: CGPoint(x: 307, y: 220), edge: [(266,187),(342,184),(362,252),(346,267),(252,265),(250,219)])
    ])
    private static let verdan = Self(chapter: 3, aspectRatio: 979.0 / 803, sites: [
        Site(31, center: CGPoint(x: 194, y: 98), edge: [(124,13),(266,13),(265,122),(255,145),(135,145),(125,125)]),
        Site(32, center: CGPoint(x: 91, y: 119), edge: [(43,69),(124,69),(128,121),(137,142),(128,153),(43,153)]),
        Site(33, center: CGPoint(x: 308, y: 118), edge: [(266,72),(350,77),(360,149),(335,156),(261,148),(255,144)]),
        Site(36, center: CGPoint(x: 82, y: 199), edge: [(28,151),(128,153),(136,214),(124,246),(34,246)]),
        Site(34, center: CGPoint(x: 192, y: 201), edge: [(129,155),(238,155),(254,239),(230,254),(126,252),(136,214)]),
        Site(35, center: CGPoint(x: 300, y: 204), edge: [(268,154),(346,157),(360,243),(250,253),(254,239),(238,165)])
    ])

    private static let nebula = Self(chapter: 4, aspectRatio: 979.0 / 803, sites: [
        Site(41, center: CGPoint(x: 195, y: 102), edge: [(124,13),(264,13),(266,125),(256,145),(135,146),(127,127)]),
        Site(42, center: CGPoint(x: 82, y: 113), edge: [(33,67),(127,67),(127,121),(137,143),(121,152),(31,151)]),
        Site(43, center: CGPoint(x: 311, y: 107), edge: [(265,64),(353,55),(361,147),(279,149),(256,145)]),
        Site(44, center: CGPoint(x: 82, y: 202), edge: [(32,153),(124,153),(141,234),(131,247),(30,243)]),
        Site(45, center: CGPoint(x: 195, y: 210), edge: [(149,145),(237,144),(251,240),(232,253),(138,252),(142,213)]),
        Site(46, center: CGPoint(x: 306, y: 210), edge: [(260,149),(349,153),(354,239),(252,245),(243,215)])
    ])

    private static let voltara = Self(chapter: 5, aspectRatio: 979.0 / 803, sites: [
        Site(51, center: CGPoint(x: 197, y: 100), edge: [(133,8),(259,8),(263,128),(252,147),(145,146),(131,130)]),
        Site(52, center: CGPoint(x: 91, y: 109), edge: [(40,53),(130,53),(131,127),(145,145),(122,151),(38,150)]),
        Site(53, center: CGPoint(x: 309, y: 115), edge: [(263,66),(355,65),(368,142),(348,152),(261,151),(252,143)]),
        Site(54, center: CGPoint(x: 84, y: 196), edge: [(30,150),(134,151),(146,226),(128,245),(28,241)]),
        Site(55, center: CGPoint(x: 193, y: 209), edge: [(143,150),(227,147),(255,228),(239,251),(138,250),(134,229)]),
        Site(56, center: CGPoint(x: 305, y: 204), edge: [(252,152),(353,153),(352,242),(260,244),(244,207)])
    ])

    private static let echo = Self(chapter: 6, aspectRatio: 979.0 / 803, sites: [
        Site(61, center: CGPoint(x: 195, y: 102), edge: [(126,5),(264,5),(270,134),(252,147),(145,148),(130,130)]),
        Site(62, center: CGPoint(x: 86, y: 121), edge: [(32,70),(127,68),(130,127),(147,147),(120,155),(29,155)]),
        Site(63, center: CGPoint(x: 308, y: 118), edge: [(268,66),(350,69),(365,151),(278,158),(252,147)]),
        Site(66, center: CGPoint(x: 88, y: 209), edge: [(35,161),(135,156),(150,237),(128,249),(32,248)]),
        Site(64, center: CGPoint(x: 196, y: 216), edge: [(157,152),(225,152),(250,224),(240,254),(151,255),(146,217)]),
        Site(65, center: CGPoint(x: 299, y: 215), edge: [(262,157),(353,158),(354,244),(251,252),(247,215)])
    ])

    private static let lastLight = Self(chapter: 7, aspectRatio: 979.0 / 803, sites: [
        Site(76, center: CGPoint(x: 195, y: 92), edge: [(145,3),(241,3),(249,143),(238,159),(140,158),(142,121)]),
        Site(72, center: CGPoint(x: 91, y: 121), edge: [(41,56),(145,55),(142,124),(141,157),(123,167),(41,166)]),
        Site(74, center: CGPoint(x: 307, y: 117), edge: [(248,76),(343,75),(354,158),(327,168),(245,164)]),
        Site(75, center: CGPoint(x: 85, y: 209), edge: [(27,148),(130,153),(145,240),(123,254),(29,249)]),
        Site(73, center: CGPoint(x: 196, y: 214), edge: [(151,164),(235,166),(249,245),(229,262),(147,261),(139,218)]),
        Site(71, center: CGPoint(x: 309, y: 218), edge: [(249,184),(317,171),(318,152),(350,156),(362,238),(339,257),(246,256)])
    ])

}

private struct RestorationProgress {
    let site: RestorationVillageArt.Site
    let stage: Int
    let maximum: Int

    var complete: Bool { stage >= maximum }

    var patch: Path {
        guard !complete else { return site.outline }
        let bounds = site.outline.boundingRect
        if site.id == 11 {
            let runway = Path { path in
                path.move(to: CGPoint(x: 169, y: 152))
                path.addQuadCurve(to: CGPoint(x: 181, y: 141), control: CGPoint(x: 174, y: 146))
                path.addQuadCurve(to: CGPoint(x: 225, y: 141), control: CGPoint(x: 204, y: 136))
                path.addQuadCurve(to: CGPoint(x: 237, y: 152), control: CGPoint(x: 232, y: 147))
                path.addQuadCurve(to: CGPoint(x: 169, y: 152), control: CGPoint(x: 203, y: 163))
                path.closeSubpath()
            }
            if stage == 1 { return site.outline.intersection(runway) }
            let doorway = Path { path in
                path.move(to: CGPoint(x: 162, y: 148))
                path.addQuadCurve(to: CGPoint(x: 204, y: 103), control: CGPoint(x: 164, y: 103))
                path.addQuadCurve(to: CGPoint(x: 244, y: 148), control: CGPoint(x: 241, y: 103))
                path.addQuadCurve(to: CGPoint(x: 162, y: 148), control: CGPoint(x: 203, y: 158))
                path.closeSubpath()
            }
            return site.outline.intersection(runway.union(doorway))
        }

        let floor = Path(ellipseIn: CGRect(x: bounds.minX + bounds.width * 0.09,
                                           y: bounds.maxY - bounds.height * 0.40,
                                           width: bounds.width * 0.82, height: bounds.height * 0.39))
        guard stage > 1 else { return site.outline.intersection(floor) }
        let reveal = CGFloat(stage) / CGFloat(maximum)
        let body = Path(ellipseIn: CGRect(x: bounds.minX + bounds.width * (0.20 - reveal * 0.13),
                                          y: bounds.minY + bounds.height * (0.58 - reveal * 0.56),
                                          width: bounds.width * (0.60 + reveal * 0.26),
                                          height: bounds.height * (0.40 + reveal * 0.45)))
        return site.outline.intersection(floor.union(body))
    }

}

private struct RestorationPanel: View {
    let art: RestorationVillageArt
    let progress: [RestorationProgress]

    var body: some View {
        if !progress.isEmpty && progress.allSatisfy(\.complete) {
            art.image(true).resizable()
        } else {
            let visible = progress.filter { $0.stage > 0 }
            ZStack {
                art.image(false).resizable()
                if !visible.isEmpty {
                    art.image(true).resizable()
                        .mask {
                            GeometryReader { proxy in
                                Canvas { context, size in
                                    let scale = CGAffineTransform(scaleX: size.width / 390, y: size.height / 320)
                                    for repair in visible {
                                        context.fill(repair.patch.applying(scale), with: .color(.white))
                                    }
                                }
                                .blur(radius: proxy.size.width / 390 * 1.6)
                            }
                        }
                }
            }
        }
    }
}

// Keep the island and all interactive overlays in the painting's coordinate space.
struct RestorationLandscape<Scene: View>: View {
    let art: RestorationVillageArt
    @ViewBuilder let scene: (CGFloat) -> Scene

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let frame = Self.paintingFrame(in: size, art: art)
            ZStack {
                sky(in: size)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                scene(frame.width / 390)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    static func paintingFrame(in size: CGSize, art: RestorationVillageArt) -> CGRect {
        let width = min(size.width * 1.035, size.height * art.aspectRatio)
        let height = width / art.aspectRatio
        return CGRect(x: (size.width - width) / 2, y: size.height * 0.47 - height / 2,
                      width: width, height: height)
    }

    private func sky(in size: CGSize) -> some View {
        ZStack {
            skyPainting(in: size, magnification: 1)
            skyPainting(in: size, magnification: 1.6)
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.63),
                        .init(color: .black, location: 0.89)
                    ], startPoint: .top, endPoint: .bottom)
                }
        }
    }

    private func skyPainting(in size: CGSize, magnification: CGFloat) -> some View {
        let aspectRatio = 852.0 / 1846
        let width = max(size.width * magnification, size.height * aspectRatio)
        return Image(decorative: "clay-sky").resizable()
            .frame(width: width, height: width / aspectRatio)
            .frame(width: size.width, height: size.height, alignment: .bottom)
            .clipped()
    }
}

struct RestorationVillageScene<Foreground: View>: View {
    let art: RestorationVillageArt
    let buildings: [Building]
    let selectedID: Int?
    let pulse: Int
    let selectBuilding: (Int) -> Void
    @ViewBuilder let foreground: () -> Foreground
    @Environment(\.accessibilityReduceMotion) private var reduced

    private struct Pulse {
        var width: CGFloat = 1
        var height: CGFloat = 1
        var opacity: Double = 0
    }

    var body: some View {
        GeometryReader { proxy in
            let byID = Dictionary(uniqueKeysWithValues: buildings.map { ($0.id, $0) })
            let progress = art.sites.compactMap { site in
                byID[site.id].map { RestorationProgress(site: site, stage: $0.stage, maximum: $0.maxStage) }
            }
            ZStack {
                RestorationPanel(art: art, progress: progress)
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: art.chapter == 1 ? 0.17 : 0.025),
                            .init(color: .black, location: 0.88),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.02),
                            .init(color: .black, location: 0.087),
                            .init(color: .black, location: 0.913),
                            .init(color: .clear, location: 0.98)
                        ], startPoint: .leading, endPoint: .trailing)
                    }
                    .accessibilityHidden(true)
                if !reduced {
                    buildingPulse(progress: progress, size: proxy.size)
                }
                foreground()
                    .allowsHitTesting(false)
                ForEach(art.sites, id: \.sceneID) { site in
                    if let building = byID[site.id] {
                        let hitPath = site.hitPath(in: proxy.size)
                        let bounds = hitPath.boundingRect
                        let target = hitPath.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                        Button { selectBuilding(site.id) } label: {
                            target.fill(.clear)
                                .frame(width: bounds.width, height: bounds.height)
                                .contentShape(target)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(building.name)
                        .accessibilityValue(status(building))
                        .accessibilityHint("건물 카드 열기")
                        .accessibilityAddTraits(selectedID == site.id ? .isSelected : [])
                        .accessibilityIdentifier(site.sceneID)
                        .position(x: bounds.midX, y: bounds.midY)
                    }
                }
            }
        }
    }

    private func buildingPulse(progress: [RestorationProgress], size: CGSize) -> some View {
        Color.clear.keyframeAnimator(initialValue: Pulse(), trigger: pulse) { _, pose in
            if let site = art.sites.first(where: { $0.id == selectedID }), pose.opacity > 0 {
                let ground = site.outline.boundingRect.maxY
                RestorationPanel(art: art, progress: progress)
                    .mask {
                        Canvas { context, _ in
                            let transform = CGAffineTransform(scaleX: size.width / 390, y: size.height / 320)
                            context.fill(site.outline.applying(transform), with: .color(.white))
                        }
                        .blur(radius: 5 * size.width / 390)
                    }
                    .scaleEffect(x: pose.width, y: pose.height,
                                 anchor: UnitPoint(x: site.center.x / 390, y: ground / 320))
                    .opacity(pose.opacity)
            }
        } keyframes: { _ in
            KeyframeTrack(\.width) {
                CubicKeyframe(1.025, duration: 0.075)
                CubicKeyframe(0.987, duration: 0.13)
                CubicKeyframe(1, duration: 0.19)
            }
            KeyframeTrack(\.height) {
                CubicKeyframe(0.974, duration: 0.075)
                CubicKeyframe(1.045, duration: 0.13)
                CubicKeyframe(1, duration: 0.19)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1, duration: 0.045)
                LinearKeyframe(1, duration: 0.26)
                LinearKeyframe(0, duration: 0.09)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func status(_ building: Building) -> String {
        if building.isComplete { return "완성" }
        if !building.isUnlocked { return "잠김" }
        return "\(building.stage) / \(building.maxStage)단계"
    }
}

struct RestorationThumbnail: View {
    let art: RestorationVillageArt
    let site: RestorationVillageArt.Site
    let stage: Int
    let maximum: Int

    var body: some View {
        Canvas { context, size in
            let crop = site.outline.boundingRect.insetBy(dx: -2, dy: -2)
            let heightFactor = (390 / 320) / art.aspectRatio
            let scale = min(size.width / crop.width, size.height / (crop.height * heightFactor))
            let viewport = CGRect(x: (size.width - crop.width * scale) / 2,
                                  y: (size.height - crop.height * scale * heightFactor) / 2,
                                  width: crop.width * scale, height: crop.height * scale * heightFactor)
            let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale * heightFactor,
                                              tx: viewport.minX - crop.minX * scale,
                                              ty: viewport.minY - crop.minY * scale * heightFactor)
            let panel = CGRect(x: 0, y: 0, width: 390, height: 320).applying(transform)
            let subject = art.sites.filter { $0.id != site.id }.reduce(site.outline) { outline, neighbor in
                outline.subtracting(neighbor.outline)
            }
            var cropContext = context
            cropContext.clip(to: Path(roundedRect: viewport, cornerRadius: 8))
            cropContext.clipToLayer { mask in
                mask.addFilter(.blur(radius: 1.9))
                mask.fill(subject.applying(transform), with: .color(.white))
            }
            cropContext.draw(art.image(false), in: panel)
            if stage > 0 {
                let progress = RestorationProgress(site: site, stage: stage, maximum: maximum)
                cropContext.clip(to: progress.patch.applying(transform))
                cropContext.draw(art.image(true), in: panel)
            }
        }
    }
}
