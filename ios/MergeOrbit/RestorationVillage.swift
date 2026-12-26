import SwiftUI
import MergeOrbitCore
import UIKit

struct RestorationVillageArt {
    struct Site {
        let id: Int
        let center: CGPoint
        let outline: Path
        let entrance: CGPoint?
        let approach: [CGPoint]
        var sceneID: String { "restoration-site-\(id)" }

        init(_ id: Int, center: CGPoint, edge: [(CGFloat, CGFloat)],
             entrance: CGPoint? = nil, approach: [CGPoint] = []) {
            self.id = id
            self.center = center
            self.entrance = entrance
            self.approach = approach
            self.outline = Path { path in
                path.addLines(edge.map { CGPoint(x: $0.0, y: $0.1) })
                path.closeSubpath()
            }
        }

        func hitPath(in size: CGSize) -> Path {
            let transform = CGAffineTransform(scaleX: size.width / 390, y: size.height / 320)
            let point = center.applying(transform)
            let side = Theme.Touch.minimum
            let minimumTarget = CGRect(x: point.x - side / 2, y: point.y - side / 2,
                                       width: side, height: side)
            return outline.applying(transform).union(Path(minimumTarget))
        }
    }

    let chapter: Int
    let aspectRatio: CGFloat
    let sites: [Site]
    var portraitRoute: [CGPoint]? = nil

    var isPortrait: Bool { portraitRoute != nil }

    func image(_ complete: Bool) -> Image {
        Image(decorative: assetName(complete))
    }

    func assetName(_ complete: Bool) -> String {
        "\(isPortrait ? "portrait" : "restoration")-\(chapter)-\(complete ? "complete" : "ruin")"
    }

    static func scene(chapter: Int) -> Self? {
        guard (1...7).contains(chapter) else { return nil }
        // Map, input, camera and walker share the island's 390 × 320 coordinate system.
        let centers: [(CGFloat, CGFloat)] = [(50, 36), (22, 53), (78, 53), (29, 74), (71, 74), (50, 82)]
        let sites = centers.enumerated().map { index, position in
            let x = position.0 * 3.9, y = position.1 * 3.2
            return Site(chapter * 10 + index + 1, center: CGPoint(x: x, y: y),
                        edge: [(x-39, y-30), (x+39, y-30), (x+39, y+34), (x-39, y+34)],
                        entrance: CGPoint(x: position.0 / 100, y: min(0.88, position.1 / 100 + 0.16)))
        }
        return Self(chapter: chapter, aspectRatio: 390 / 320, sites: sites)
    }

    // Ground positions on both paintings, in lantern, pot, flag, picnic order.
    var decorationFeet: [CGPoint] {
        if isPortrait {
            return [(8, 49), (91, 51), (89, 76), (12, 77)].map {
                CGPoint(x: $0.0 * 3.9, y: $0.1 * 3.2)
            }
        }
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

    // Portrait coordinates are percentages of the complete painting. Each mask
    // covers the silhouettes and contact shadows in both restoration states.
    private static func portraitSite(_ id: Int, door: (CGFloat, CGFloat),
                                     outline: [(CGFloat, CGFloat)],
                                     approach: [(CGFloat, CGFloat)] = []) -> Site {
        let edges = outline.map { ($0.0 * 3.9, $0.1 * 3.2) }
        let xs = edges.map { $0.0 }
        let ys = edges.map { $0.1 }
        let center = CGPoint(x: ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2,
                             y: ((ys.min() ?? 0) + (ys.max() ?? 0)) / 2)
        return Site(id, center: center, edge: edges, entrance: normalized(door),
                    approach: approach.map(normalized))
    }

    private static func normalized(_ point: (CGFloat, CGFloat)) -> CGPoint {
        CGPoint(x: point.0 / 100, y: point.1 / 100)
    }

    private static let portraits: [Self] = [
        Self(chapter: 1, aspectRatio: 2.0 / 3, sites: [
            portraitSite(11, door: (50, 27), outline: [(23, 21), (24, 13), (33, 10), (49, 9), (53, 2), (66, 1),
                (69, 8), (74, 12), (77, 23), (68, 26), (29, 26)]),
            portraitSite(12, door: (27, 46), outline: [(7, 43), (7, 37), (12, 32), (14, 28), (23, 26),
                (31, 27), (36, 32), (41, 42), (38, 46), (9, 47)],
                approach: [(43, 50), (34, 48)]),
            portraitSite(13, door: (68, 46), outline: [(56, 43), (57, 34), (63, 31), (69, 31), (77, 26), (91, 26), (95, 30),
                (94, 35), (93, 40), (95, 45), (90, 47), (59, 46)],
                approach: [(48, 47), (59, 47)]),
            portraitSite(16, door: (27, 71), outline: [(5, 68), (5, 61), (11, 57), (13, 52), (21, 50),
                (27, 52), (37, 58), (39, 64), (35, 70), (8, 71)],
                approach: [(49, 65), (41, 70), (33, 73)]),
            portraitSite(15, door: (72, 71), outline: [(56, 68), (57, 61), (65, 57), (69, 49), (83, 49), (86, 55),
                (91, 61), (95, 63), (95, 69), (89, 72), (63, 73)],
                approach: [(48, 68), (56, 72), (64, 73)]),
            portraitSite(14, door: (50, 90), outline: [(25, 86), (27, 80), (33, 76), (37, 71), (44, 68), (55, 68), (62, 71),
                (66, 76), (72, 82), (74, 87), (69, 90), (32, 91)],
                approach: [(48, 68), (60, 72), (74, 76), (80, 84), (70, 90), (58, 91)]),
        ], portraitRoute: [(50, 26), (46, 29), (40, 33), (39, 36), (43, 40), (48, 43), (50, 45),
                           (47, 48), (42, 51), (41, 55), (44, 58), (48, 61), (49, 65), (48, 68)].map(normalized)),
        Self(chapter: 2, aspectRatio: 2.0 / 3, sites: [
            portraitSite(21, door: (50, 29), outline: [(25, 23), (28, 15), (34, 11), (43, 8), (51, 7), (53, 2), (62, 2),
                (64, 9), (71, 14), (74, 24), (67, 28), (34, 28)]),
            portraitSite(22, door: (26, 45), outline: [(7, 41), (10, 35), (17, 32), (20, 28), (30, 27),
                (37, 30), (44, 35), (45, 42), (39, 45), (9, 46)],
                approach: [(43, 50), (35, 47)]),
            portraitSite(23, door: (73, 45), outline: [(57, 42), (57, 37), (61, 34), (60, 29), (67, 25), (79, 26),
                (86, 30), (94, 31), (94, 42), (87, 45), (62, 46)],
                approach: [(48, 48), (60, 47)]),
            portraitSite(26, door: (21, 68), outline: [(4, 64), (6, 57), (12, 52), (19, 48), (27, 49),
                (34, 53), (39, 60), (41, 66), (33, 68), (8, 68)],
                approach: [(49, 64), (40, 69), (29, 71)]),
            portraitSite(25, door: (74, 68), outline: [(57, 66), (59, 56), (66, 51), (76, 48), (85, 49),
                (90, 54), (95, 58), (97, 66), (92, 68), (63, 69)],
                approach: [(47, 69), (59, 72), (66, 71)]),
            portraitSite(24, door: (50, 90), outline: [(27, 85), (29, 79), (34, 75), (36, 67), (44, 68), (50, 72), (55, 66), (61, 68),
                (63, 76), (69, 79), (72, 86), (66, 90), (33, 91)],
                approach: [(47, 69), (30, 73), (23, 80), (27, 88), (42, 91)]),
        ], portraitRoute: [(50, 28), (45, 31), (42, 35), (44, 39), (49, 42), (51, 45), (48, 48),
                           (43, 51), (41, 55), (43, 58), (48, 61), (49, 64), (47, 69)].map(normalized)),
        Self(chapter: 3, aspectRatio: 2.0 / 3, sites: [
            portraitSite(31, door: (50, 29), outline: [(25, 22), (28, 12), (39, 8), (53, 5), (55, 1), (64, 1), (66, 6),
                (72, 11), (76, 19), (71, 25), (66, 29), (33, 29)]),
            portraitSite(32, door: (22, 45), outline: [(6, 41), (9, 34), (15, 30), (22, 26),
                (28, 26), (35, 32), (39, 40), (35, 45), (9, 46)],
                approach: [(45, 50), (34, 47)]),
            portraitSite(33, door: (74, 47), outline: [(58, 43), (61, 34), (65, 29), (77, 29),
                (86, 28), (94, 34), (97, 43), (91, 47), (62, 47)],
                approach: [(48, 48), (60, 48)]),
            portraitSite(36, door: (22, 68), outline: [(5, 65), (6, 57), (12, 51), (22, 47),
                (30, 48), (37, 54), (40, 62), (36, 68), (10, 69)],
                approach: [(49, 66), (38, 69), (28, 71)]),
            portraitSite(35, door: (74, 68), outline: [(58, 66), (60, 59), (67, 52), (76, 49),
                (84, 51), (91, 56), (94, 65), (89, 68), (65, 69)],
                approach: [(48, 71), (60, 72), (67, 70)]),
            portraitSite(34, door: (57, 91), outline: [(25, 84), (26, 74), (34, 70), (43, 67), (52, 67), (57, 71),
                (66, 72), (71, 77), (70, 85), (62, 91), (36, 92)],
                approach: [(48, 71), (65, 70), (75, 76), (76, 85), (67, 92)]),
        ], portraitRoute: [(50, 29), (46, 32), (40, 36), (43, 40), (49, 44), (48, 48), (43, 51),
                           (41, 56), (45, 59), (49, 63), (49, 67), (48, 71)].map(normalized)),
        Self(chapter: 4, aspectRatio: 2.0 / 3, sites: [
            portraitSite(41, door: (50, 29), outline: [(27, 24), (26, 11), (37, 9), (43, 7), (47, 1), (55, 1), (58, 7),
                (65, 8), (75, 10), (74, 23), (64, 28), (35, 29)]),
            portraitSite(42, door: (22, 45), outline: [(7, 41), (7, 35), (14, 31), (21, 27),
                (30, 28), (38, 32), (41, 38), (39, 44), (8, 45)],
                approach: [(43, 50), (31, 48)]),
            portraitSite(43, door: (72, 46), outline: [(55, 44), (57, 35), (64, 31), (69, 27), (77, 28), (84, 31),
                (91, 26), (95, 29), (93, 42), (88, 46), (59, 46)],
                approach: [(49, 45), (61, 46)]),
            portraitSite(44, door: (25, 68), outline: [(6, 65), (7, 57), (14, 53), (20, 48), (30, 49),
                (36, 52), (39, 59), (40, 66), (32, 69), (9, 69)],
                approach: [(48, 65), (40, 69), (32, 71)]),
            portraitSite(46, door: (77, 69), outline: [(56, 64), (57, 56), (64, 52), (70, 46), (83, 45),
                (88, 51), (90, 58), (95, 64), (93, 68), (63, 70)],
                approach: [(48, 68), (61, 73), (70, 72)]),
            portraitSite(45, door: (50, 90), outline: [(28, 86), (31, 79), (37, 76), (44, 70), (47, 68), (56, 68), (61, 73),
                (65, 76), (70, 82), (73, 87), (66, 90), (34, 91)],
                approach: [(49, 72), (63, 73), (75, 79), (78, 86), (65, 91)]),
        ], portraitRoute: [(50, 29), (45, 32), (41, 37), (44, 40), (49, 44), (48, 47), (42, 51),
                           (41, 56), (45, 60), (48, 64), (48, 68), (49, 72)].map(normalized)),
        Self(chapter: 5, aspectRatio: 2.0 / 3, sites: [
            portraitSite(51, door: (50, 28), outline: [(25, 22), (28, 13), (36, 8), (44, 7), (47, 1), (57, 1), (61, 7),
                (69, 11), (75, 17), (74, 25), (66, 28), (32, 28)]),
            portraitSite(52, door: (23, 46), outline: [(5, 41), (7, 36), (13, 33), (15, 26), (24, 25),
                (33, 28), (35, 35), (42, 40), (39, 45), (10, 46)],
                approach: [(45, 50), (33, 48)]),
            portraitSite(53, door: (74, 47), outline: [(55, 42), (56, 35), (63, 29), (72, 27), (83, 28),
                (89, 32), (95, 38), (95, 44), (87, 47), (63, 47)],
                approach: [(47, 48), (61, 47)]),
            portraitSite(54, door: (23, 69), outline: [(4, 65), (6, 57), (11, 52), (19, 48), (26, 48),
                (33, 52), (41, 59), (41, 66), (34, 70), (8, 69)],
                approach: [(48, 66), (40, 69), (31, 71)]),
            portraitSite(56, door: (72, 70), outline: [(56, 66), (56, 58), (61, 54), (68, 49),
                (82, 49), (89, 54), (94, 62), (91, 69), (67, 70)],
                approach: [(48, 70), (59, 72), (66, 71)]),
            portraitSite(55, door: (48, 91), outline: [(27, 86), (29, 79), (38, 74), (42, 69), (48, 66), (57, 67),
                (62, 72), (67, 78), (70, 87), (65, 90), (34, 91)],
                approach: [(48, 70), (64, 72), (75, 79), (75, 87), (63, 91)]),
        ], portraitRoute: [(50, 27), (45, 30), (41, 35), (44, 39), (49, 43), (48, 48), (43, 51),
                           (41, 55), (44, 59), (49, 64), (48, 70)].map(normalized)),
        Self(chapter: 6, aspectRatio: 2.0 / 3, sites: [
            portraitSite(61, door: (48, 29), outline: [(25, 22), (28, 13), (37, 9), (41, 4), (49, 0), (56, 1), (60, 7),
                (67, 9), (73, 16), (72, 24), (63, 28), (32, 29)]),
            portraitSite(62, door: (23, 47), outline: [(6, 41), (7, 35), (13, 30), (22, 27),
                (31, 27), (39, 33), (42, 42), (37, 46), (10, 47)],
                approach: [(44, 50), (34, 48)]),
            portraitSite(63, door: (73, 48), outline: [(55, 43), (58, 34), (64, 29), (71, 27), (83, 27),
                (89, 31), (94, 39), (94, 44), (86, 48), (63, 47)],
                approach: [(47, 49), (60, 49)]),
            portraitSite(66, door: (23, 70), outline: [(5, 65), (7, 58), (12, 52), (20, 49), (29, 49),
                (37, 55), (41, 62), (38, 68), (29, 71), (9, 70)],
                approach: [(49, 64), (41, 69), (32, 71)]),
            portraitSite(65, door: (76, 70), outline: [(57, 66), (57, 60), (61, 56), (68, 55), (71, 49), (78, 48), (83, 53),
                (85, 56), (92, 59), (95, 65), (91, 69), (65, 70)],
                approach: [(50, 69), (63, 71), (69, 71)]),
            portraitSite(64, door: (50, 91), outline: [(25, 84), (29, 78), (38, 74), (42, 67), (49, 65), (56, 66), (59, 74),
                (66, 78), (73, 85), (71, 89), (63, 92), (33, 92)],
                approach: [(50, 69), (62, 72), (75, 78), (78, 86), (68, 91)]),
        ], portraitRoute: [(48, 29), (43, 32), (40, 36), (42, 41), (48, 45), (47, 49), (42, 52),
                           (40, 56), (43, 60), (49, 64), (50, 69)].map(normalized)),
        Self(chapter: 7, aspectRatio: 2.0 / 3, sites: [
            portraitSite(76, door: (50, 32), outline: [(34, 27), (37, 19), (40, 10), (39, 6), (44, 1), (55, 1), (61, 6),
                (61, 14), (64, 20), (65, 27), (60, 31), (38, 32)]),
            portraitSite(72, door: (24, 47), outline: [(7, 43), (10, 37), (17, 32), (21, 27), (28, 26),
                (37, 31), (41, 38), (43, 43), (37, 48), (10, 47)],
                approach: [(46, 53), (33, 49)]),
            portraitSite(74, door: (70, 49), outline: [(59, 45), (62, 36), (64, 31), (74, 30),
                (82, 30), (88, 35), (90, 43), (86, 48), (65, 49)],
                approach: [(51, 49), (61, 50)]),
            portraitSite(75, door: (24, 70), outline: [(4, 65), (5, 59), (12, 55), (14, 50), (22, 49),
                (31, 53), (38, 58), (39, 65), (33, 70), (9, 70)],
                approach: [(48, 65), (38, 69), (30, 72)]),
            portraitSite(71, door: (73, 71), outline: [(55, 65), (59, 61), (66, 60), (73, 57), (77, 49), (85, 49),
                (88, 55), (94, 60), (95, 65), (90, 69), (60, 72)],
                approach: [(48, 68), (60, 71), (65, 72)]),
            portraitSite(73, door: (50, 91), outline: [(29, 86), (31, 80), (37, 76), (43, 71), (54, 71),
                (63, 75), (69, 80), (70, 87), (65, 91), (36, 92)],
                approach: [(47, 72), (62, 73), (74, 78), (76, 87), (63, 92)]),
        ], portraitRoute: [(50, 32), (45, 35), (42, 39), (46, 43), (51, 47), (51, 50), (45, 53),
                           (42, 56), (44, 60), (48, 64), (48, 69), (47, 72)].map(normalized)),
    ]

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

struct RestorationProgress {
    let site: RestorationVillageArt.Site
    let stage: Int
    let maximum: Int
    var usesLegacyGateMask = true

    var complete: Bool { stage >= maximum }

    var patch: Path {
        guard !complete else { return site.outline }
        let bounds = site.outline.boundingRect
        if usesLegacyGateMask && site.id == 11 {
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
    let complete: Bool

    var body: some View {
        if complete {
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

struct RestorationCamera {
    static let maximumScale: CGFloat = 5

    static func promenadeStop(for site: RestorationVillageArt.Site?) -> CGPoint {
        guard let door = site?.entrance else { return CGPoint(x: 0.48, y: 0.569) }
        return CGPoint(x: min(0.83, max(0.16, door.x + 0.03)), y: min(0.97, door.y + 0.073))
    }

    // The map, hit paths, walkers and shadows consume this single painting frame.
    static func promenade(site: RestorationVillageArt.Site?, in frame: CGRect,
                          viewport: CGRect, width: CGFloat) -> Self {
        guard frame.width > 0 else { return .overview }
        let compact = viewport.height < 640
        let preferred = (compact && site != nil ? 2.29 : 2.53) * width / frame.width
        guard let site, let door = site.entrance else {
            let point = CGPoint(x: frame.minX + frame.width * 0.428, y: frame.minY + frame.height * 0.569)
            let anchor = CGRect(x: viewport.minX + viewport.width * 0.28, y: viewport.minY + viewport.height * 0.55,
                                width: 0, height: 0)
            return focused(on: point, scale: min(preferred, maximumScale), in: frame, viewport: anchor)
        }
        // Fit the roof and the forecourt, including room above both figures for
        // the raised telescope and below them for the ground contact.
        let bounds = site.outline.boundingRect.applying(siteTransform(in: frame))
        let stop = promenadeStop(for: site)
        let forecourt = CGRect(x: frame.minX + (stop.x - 0.12) * frame.width,
                               y: frame.minY + min(door.y, stop.y - 0.10) * frame.height,
                               width: 0.25 * frame.width,
                               height: (stop.y + 0.025 - min(door.y, stop.y - 0.10)) * frame.height)
        let required = bounds.union(forecourt)
        let scale = max(1, min(preferred, maximumScale, (viewport.width - 8) / max(1, required.width),
                               (viewport.height - 16) / max(1, required.height)))
        return focused(on: CGPoint(x: required.midX, y: required.midY), scale: scale,
                       in: frame, viewport: viewport)
    }

    static let overview = Self(scale: 1, offset: .zero)

    let scale: CGFloat
    let offset: CGSize

    static func siteTransform(in frame: CGRect) -> CGAffineTransform {
        CGAffineTransform(a: frame.width / 390, b: 0, c: 0, d: frame.height / 320,
                          tx: frame.minX, ty: frame.minY)
    }

    static func framing(_ sites: [CGRect], in frame: CGRect, viewport: CGRect) -> Self {
        guard let first = sites.first, !frame.isEmpty else { return .overview }
        let bounds = sites.dropFirst().reduce(first) { $0.union($1) }
            .applying(siteTransform(in: frame))
        guard !bounds.isEmpty else { return .overview }
        let paddedViewport = viewport.insetBy(dx: 16, dy: 16)
        let scale = max(1, min(maximumScale, paddedViewport.width / bounds.width,
                               paddedViewport.height / bounds.height))
        return focused(on: CGPoint(x: bounds.midX, y: bounds.midY), scale: scale, in: frame, viewport: viewport)
    }

    static func restorationFraming(_ sites: [RestorationVillageArt.Site], in frame: CGRect,
                                   viewport: CGRect) -> Self {
        guard let current = sites.first, let next = sites.last, !frame.isEmpty else { return .overview }
        let transform = siteTransform(in: frame)
        let first = current.center.applying(transform)
        let last = next.center.applying(transform)
        // Keep a full tap target around each center, even when the artwork is cropped.
        let tapSafeViewport = viewport.insetBy(dx: Theme.Touch.minimum / 2, dy: Theme.Touch.minimum / 2)
        guard !tapSafeViewport.isEmpty else { return .overview }
        let fit = framing(sites.map { $0.outline.boundingRect }, in: frame, viewport: viewport)
        let preferred = max(1.5, fit.scale * 1.15)
        let widthLimit = tapSafeViewport.width / max(1, abs(first.x - last.x))
        let heightLimit = tapSafeViewport.height / max(1, abs(first.y - last.y))
        let scale = max(1, min(maximumScale, preferred, widthLimit, heightLimit))
        let center = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
        return focused(on: center, scale: scale, in: frame, viewport: viewport)
    }

    private static func focused(on point: CGPoint, scale: CGFloat, in frame: CGRect, viewport: CGRect) -> Self {
        let focus = CGPoint(x: frame.midX + (point.x - frame.midX) * scale,
                            y: frame.midY + (point.y - frame.midY) * scale)
        return Self(scale: scale, offset: CGSize(width: viewport.midX - focus.x,
                                                height: viewport.midY - focus.y))
            .bounded(in: frame)
    }

    func frame(for original: CGRect) -> CGRect {
        let width = original.width * scale
        let height = original.height * scale
        return CGRect(x: original.midX + offset.width - width / 2,
                      y: original.midY + offset.height - height / 2,
                      width: width, height: height)
    }

    func bounded(in original: CGRect) -> Self {
        // Keep the original painting footprint covered as the enlarged scene moves against its sky.
        let horizontal = original.width * (scale - 1) / 2
        let vertical = original.height * (scale - 1) / 2
        return Self(scale: scale, offset: CGSize(width: min(horizontal, max(-horizontal, offset.width)),
                                               height: min(vertical, max(-vertical, offset.height))))
    }

    func zoomed(by factor: CGFloat, at anchor: CGPoint, in original: CGRect) -> Self {
        let nextScale = min(Self.maximumScale, max(1, scale * factor))
        let ratio = nextScale / scale
        let horizontal = anchor.x - original.midX
        let vertical = anchor.y - original.midY
        return Self(scale: nextScale, offset: CGSize(width: horizontal + (offset.width - horizontal) * ratio,
                                                    height: vertical + (offset.height - vertical) * ratio))
            .bounded(in: original)
    }

    func panned(by translation: CGSize, in original: CGRect) -> Self {
        Self(scale: scale, offset: CGSize(width: offset.width + translation.width,
                                         height: offset.height + translation.height))
            .bounded(in: original)
    }
}

// Keep the island and all interactive overlays in the painting's coordinate space.
struct RestorationLandscape<Scene: View>: View {
    let art: RestorationVillageArt
    let complete: Bool
    let backgroundFrame: CGRect
    let frame: CGRect
    let headerCenter: CGFloat
    let headerBottom: CGFloat
    let buildings: [Building]
    @ViewBuilder let scene: (CGFloat, [RestorationProgress]) -> Scene

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let byID = Dictionary(uniqueKeysWithValues: buildings.map { ($0.id, $0) })
            let progress = art.sites.compactMap { site in
                byID[site.id].map {
                    RestorationProgress(site: site, stage: $0.stage, maximum: $0.maxStage,
                                        usesLegacyGateMask: !art.isPortrait)
                }
            }
            ZStack {
                Group {
                    if art.isPortrait {
                        PortraitSky(asset: art.assetName(complete), artFrame: backgroundFrame,
                                    paintingFrame: frame)
                    } else {
                        sky(in: size)
                    }
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)

                painting(progress: progress)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .allowsHitTesting(false)

                if art.isPortrait {
                    // Screen-space atmosphere washes the painting, below the residents and site effects.
                    portraitAtmosphere(in: size)
                }

                scene(frame.width / 390, progress)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func painting(progress: [RestorationProgress]) -> some View {
        if art.isPortrait {
            RestorationPanel(art: art, progress: progress, complete: complete)
                .accessibilityHidden(true)
        } else {
            RestorationPanel(art: art, progress: progress, complete: complete)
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
        }
    }

    static func paintingFrame(in size: CGSize, safeArea: EdgeInsets, art: RestorationVillageArt) -> CGRect {
        if art.isPortrait {
            let top = safeArea.top + 102
            let availableHeight = max(0, size.height - top - safeArea.bottom - 10)
            let width = min(max(0, size.width - safeArea.leading - safeArea.trailing), availableHeight * art.aspectRatio)
            let height = width / art.aspectRatio
            return CGRect(x: (size.width - width + safeArea.leading - safeArea.trailing) / 2, y: top + (availableHeight - height) / 2,
                          width: width, height: height)
        }
        let width = min(size.width * 1.035, size.height * art.aspectRatio)
        let height = width / art.aspectRatio
        return CGRect(x: (size.width - width) / 2, y: size.height * 0.47 - height / 2,
                      width: width, height: height)
    }

    private func portraitAtmosphere(in size: CGSize) -> some View {
        let skyEnd = headerBottom + 30
        let glowTop = max(skyEnd, backgroundFrame.maxY - 36)
        let glowHeight = max(0, size.height - glowTop)

        return ZStack(alignment: .top) {
            skyPainting(in: CGSize(width: size.width, height: skyEnd), magnification: 1, alignment: .top)
                .mask {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.95), location: 0),
                        .init(color: .black.opacity(0.68), location: headerCenter / skyEnd),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }

            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: Color(red: 0.80, green: 0.73, blue: 0.97).opacity(0.35), location: 0.50),
                .init(color: Color(red: 1, green: 0.82, blue: 0.72).opacity(0.72), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: glowHeight)
            .offset(y: glowTop)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

    private func skyPainting(in size: CGSize, magnification: CGFloat, alignment: Alignment = .bottom) -> some View {
        let aspectRatio = 852.0 / 1846
        let width = max(size.width * magnification, size.height * aspectRatio)
        return Image(decorative: "clay-sky").resizable()
            .frame(width: width, height: width / aspectRatio)
            .frame(width: size.width, height: size.height, alignment: alignment)
            .clipped()
    }
}

// The portrait already contains its own sky. Extend that sky's colours across
// the unused margins while keeping every pixel of the painting at its native ratio.
private struct PortraitSky: View {
    let asset: String
    let artFrame: CGRect
    let paintingFrame: CGRect
    @State private var palette: Palette?

    var body: some View {
        Group {
            if let palette {
                Canvas { context, size in
                    // Overlap the painting slightly so fractional-point bounds cannot leave a hairline.
                    let bleed: CGFloat = 1
                    let left = CGRect(x: 0, y: 0, width: artFrame.minX + bleed, height: size.height)
                    let right = CGRect(x: artFrame.maxX - bleed, y: 0,
                                       width: max(0, size.width - artFrame.maxX) + bleed, height: size.height)
                    // Sample the edge the camera displays, including its horizontal offset.
                    let top = CGRect(x: paintingFrame.minX, y: 0, width: paintingFrame.width,
                                     height: max(0, paintingFrame.minY + bleed))
                    let bottom = CGRect(x: artFrame.minX, y: artFrame.maxY - bleed, width: artFrame.width,
                                        height: max(0, size.height - artFrame.maxY) + bleed)
                    vertical(palette.left, in: left, context: context)
                    vertical(palette.right, in: right, context: context)
                    horizontal(palette.top, in: top, context: context)
                    horizontal(palette.bottom, in: bottom, context: context)
                    if palette.asset == asset, let bottomContact = palette.bottomContact,
                       paintingFrame.maxY > 0, paintingFrame.maxY < size.height {
                        let contact = CGRect(x: paintingFrame.minX, y: paintingFrame.maxY - bleed,
                                             width: paintingFrame.width, height: 12 + bleed)
                        context.draw(bottomContact, in: contact)
                    }
                }
            } else {
                ToyPlanetPanels.lavender
            }
        }
        .task(id: asset) { palette = Palette(asset: asset) }
    }

    private func vertical(_ colors: [Color], in area: CGRect, context: GraphicsContext) {
        guard area.width > 0, area.height > 0, let first = colors.first, let last = colors.last else { return }
        let middle = colors.enumerated().map { index, color in
            let y = artFrame.minY + artFrame.height * CGFloat(index) / CGFloat(colors.count - 1)
            return Gradient.Stop(color: color, location: y / area.height)
        }
        let stops = [Gradient.Stop(color: first, location: 0)] + middle + [.init(color: last, location: 1)]
        context.fill(Path(area), with: .linearGradient(Gradient(stops: stops),
                     startPoint: .zero, endPoint: CGPoint(x: 0, y: area.height)))
    }

    private func horizontal(_ colors: [Color], in area: CGRect, context: GraphicsContext) {
        guard area.height > 0 else { return }
        context.fill(Path(area), with: .linearGradient(Gradient(colors: colors),
                     startPoint: CGPoint(x: area.minX, y: 0),
                     endPoint: CGPoint(x: area.maxX, y: 0)))
    }

    private struct Palette {
        let asset: String
        let top: [Color]
        let bottom: [Color]
        let bottomContact: Image?
        let left: [Color]
        let right: [Color]

        init?(asset: String) {
            guard let image = UIImage(named: asset)?.cgImage else { return nil }
            let bottomRow = CGRect(x: 0, y: image.height - 1, width: image.width, height: 1)
            guard let top = Self.colors(image, rect: CGRect(x: 0, y: 0, width: image.width, height: 1)),
                  let bottom = Self.colors(image, rect: bottomRow),
                  let left = Self.colors(image, rect: CGRect(x: 0, y: 0, width: 1, height: image.height)),
                  let right = Self.colors(image, rect: CGRect(x: image.width - 1, y: 0, width: 1, height: image.height))
            else { return nil }

            self.asset = asset
            self.top = top
            self.bottom = bottom
            self.bottomContact = image.cropping(to: bottomRow)
                .flatMap(Self.bottomContactStrip)
                .map { Image(decorative: $0, scale: 1) }
            self.left = [top[0]] + Array(left.dropFirst().dropLast()) + [bottom[0]]
            self.right = [top[top.count - 1]] + Array(right.dropFirst().dropLast()) + [bottom[bottom.count - 1]]
        }

        private static func bottomContactStrip(_ edge: CGImage) -> CGImage? {
            // Bake the fade once per palette. The canvas only draws this strip when the edge is exposed.
            let height = 16
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: edge.width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: edge.width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let fade = CGGradient(colorSpace: space,
                                        colorComponents: [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0],
                                        locations: [0, 0.125, 1], count: 3)
            else { return nil }

            context.draw(edge, in: CGRect(x: 0, y: 0, width: edge.width, height: height))
            context.setBlendMode(.destinationIn)
            context.drawLinearGradient(fade, start: CGPoint(x: 0, y: height), end: .zero, options: [])
            return context.makeImage()
        }

        private static func colors(_ image: CGImage, rect: CGRect) -> [Color]? {
            let count = 24
            let horizontal = rect.width > rect.height
            let width = horizontal ? count : 1
            let height = horizontal ? 1 : count
            guard let edge = image.cropping(to: rect),
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let bytes = context.data?.assumingMemoryBound(to: UInt8.self)
            else { return nil }

            context.interpolationQuality = .high
            context.draw(edge, in: CGRect(x: 0, y: 0, width: width, height: height))
            return (0..<count).map { index in
                let offset = index * 4
                return Color(red: Double(bytes[offset]) / 255,
                             green: Double(bytes[offset + 1]) / 255,
                             blue: Double(bytes[offset + 2]) / 255)
            }
        }
    }
}

struct RestorationVillageScene<Foreground: View>: View {
    let art: RestorationVillageArt
    let buildings: [Building]
    let selectedID: Int?
    let pulse: Int
    let progress: [RestorationProgress]
    let complete: Bool
    let focusedSite: AccessibilityFocusState<Int?>.Binding
    let visibleSites: CGRect
    let selectBuilding: (Int) -> Void
    @ViewBuilder let foreground: () -> Foreground
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { proxy in
            let byID = Dictionary(uniqueKeysWithValues: buildings.map { ($0.id, $0) })
            ZStack {
                if !reduced && !progress.isEmpty {
                    buildingPulse(art: art, selectedID: selectedID, pulse: pulse,
                                  progress: progress, size: proxy.size, complete: complete)
                }
                foreground()
                    .allowsHitTesting(false)
                ForEach(art.sites, id: \.sceneID) { site in
                    if let building = byID[site.id] {
                        // Path.intersection widened every target to the whole visible rect, so skip by bounds instead.
                        let hitPath = site.hitPath(in: proxy.size)
                        if hitPath.boundingRect.intersects(visibleSites) {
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
                            .accessibilityFocused(focusedSite, equals: site.id)
                            .position(x: bounds.midX, y: bounds.midY)
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func status(_ building: Building) -> String {
        if building.isComplete { return "완성" }
        if !building.isUnlocked { return "잠김" }
        return "\(building.stage) / \(building.maxStage)단계"
    }
}

private struct RestorationPulse {
    var width: CGFloat = 1
    var height: CGFloat = 1
    var opacity: Double = 0
}

private func buildingPulse(art: RestorationVillageArt, selectedID: Int?, pulse: Int,
                           progress: [RestorationProgress], size: CGSize, complete: Bool) -> some View {
    Color.clear.keyframeAnimator(initialValue: RestorationPulse(), trigger: pulse) { _, pose in
        if let site = art.sites.first(where: { $0.id == selectedID }), pose.opacity > 0 {
            let pivot = site.entrance ?? CGPoint(x: site.center.x / 390,
                                                 y: site.outline.boundingRect.maxY / 320)
            RestorationPanel(art: art, progress: progress, complete: complete)
                .mask {
                    Canvas { context, _ in
                        let transform = CGAffineTransform(scaleX: size.width / 390, y: size.height / 320)
                        context.fill(site.outline.applying(transform), with: .color(.white))
                    }
                    .blur(radius: 5 * size.width / 390)
                }
                .scaleEffect(x: pose.width, y: pose.height,
                             anchor: UnitPoint(x: pivot.x, y: pivot.y))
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

struct VillageMoonSurface: View {
    static var action: ClayActionStyle {
        ClayActionStyle(tone: .gold, height: 54, radius: 14,
                        surfaceTone: .custom(top: Color(red: 1, green: 0.98, blue: 0.79),
                                             bottom: Color(red: 1, green: 0.84, blue: 0.47)),
                        labelFont: .system(.title3, weight: .heavy), labelColor: Color(red: 0.39, green: 0.22, blue: 0.08))
    }

    var gold = false

    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(LinearGradient(colors: gold
                ? [Color(red: 1, green: 0.98, blue: 0.80), Color(red: 1, green: 0.85, blue: 0.52)]
                : [Color(red: 1, green: 0.98, blue: 1), Color(red: 0.90, green: 0.84, blue: 1)],
                startPoint: .top, endPoint: .bottom))
            .shadow(color: (gold ? Color.orange : Color.purple).opacity(0.35), radius: 0, y: 3)
    }
}

struct VillageMoonHero: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(RadialGradient(colors: [.init(red: 1, green: 0.96, blue: 0.88),
                                          .init(red: 1, green: 0.88, blue: 0.93),
                                          .init(red: 0.89, green: 0.83, blue: 0.99)],
                                 center: .bottom, startRadius: 4, endRadius: 220))
            .overlay {
                HStack {
                    VillageGlints(gold: true).frame(width: 42, height: 48).scaleEffect(x: -1)
                    Spacer()
                    VillageGlints().frame(width: 36, height: 42)
                }.padding(.horizontal, 40).offset(y: -18)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct VillageIsland: View {
    let art: RestorationVillageArt
    let buildings: [Building]
    let selection: Int?
    let complete: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / 390
            if let prefix = VillageSite.layeredPrefix(chapter: art.chapter, isRevisiting: false) {
                Image(decorative: prefix + "-background").resizable().scaledToFit()
                    .mask {
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24),
                                               .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
            ForEach(buildings) { building in
                if let site = art.sites.first(where: { $0.id == building.id }),
                   let model = VillageSite.site(for: building.name) {
                    let stage = complete ? building.maxStage : building.stage
                    Image(decorative: model.art(chapter: art.chapter, stage: stage))
                        .resizable().scaledToFit()
                        .frame(width: 84 * scale, height: 67 * scale)
                        .shadow(color: .purple.opacity(0.25), radius: 2, y: 3)
                        .animation(reduced ? nil : .easeInOut(duration: 0.28), value: stage)
                        .overlay(alignment: .bottom) {
                            if selection == nil {
                                Text(shortName(building))
                                    .villageFont(min(14, max(12, scale * 10)))
                                    .lineLimit(1).minimumScaleFactor(0.78).foregroundStyle(.white)
                                    .padding(.vertical, 3).padding(.horizontal, 6)
                                    .background(Color(red: 0.27, green: 0.20, blue: 0.45).opacity(0.9), in: Capsule())
                                    .offset(y: -1)
                            }
                        }
                        .scaleEffect(selection == building.id ? 1.13 : 1)
                        .position(x: site.center.x * scale, y: site.center.y * scale)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func shortName(_ building: Building) -> String {
        switch building.id {
        case 15: "관제실"
        case 16: "다락방"
        default: building.name
        }
    }
}

private struct VillageTextStyle: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var factor: CGFloat = 1
    let points: CGFloat
    let black: Bool

    func body(content: Content) -> some View {
        content.font(.system(size: points * factor, weight: black ? .black : .heavy))
            .tracking(-0.025 * points * factor)
    }
}

extension View {
    func villageFont(_ size: CGFloat, black: Bool = false) -> some View {
        modifier(VillageTextStyle(points: size, black: black))
    }
}

struct VillageSky: View {
    let chapter: Int

    var body: some View {
        ZStack {
            if chapter == 5 {
                LinearGradient(colors: [.indigo, Color(red: 0.08, green: 0.20, blue: 0.31), .indigo],
                               startPoint: .top, endPoint: .bottom)
            } else {
                EllipticalGradient(stops: [
                    .init(color: Color(red: 0.95, green: 0.78, blue: 0.93), location: 0.05),
                    .init(color: Color(red: 0.71, green: 0.65, blue: 0.94), location: 0.44),
                    .init(color: Color(red: 0.41, green: 0.40, blue: 0.80), location: 0.83),
                    .init(color: Color(red: 0.32, green: 0.34, blue: 0.74), location: 1)
                ], center: UnitPoint(x: 0.47, y: 0.65), startRadiusFraction: 0, endRadiusFraction: 0.83)
            }
            Canvas { context, canvas in
                for bright in [false, true] {
                    let step: CGSize = bright ? CGSize(width: 113, height: 83) : CGSize(width: 79, height: 157)
                    for x in stride(from: step.width / 2 + (bright ? 3 : 0), to: canvas.width, by: step.width) {
                        for y in stride(from: step.height / 2 + (bright ? 18 : 0), to: canvas.height, by: step.height) {
                            let star = CGRect(x: x - 1.2, y: y - (bright ? 1 : 3), width: 2.4, height: bright ? 2 : 6)
                            context.fill(Path(ellipseIn: star), with: .color(.white.opacity(bright ? 0.94 : 0.48)))
                        }
                    }
                }
            }
            GeometryReader { proxy in
                let tall = proxy.size.height > 730
                let point = CGPoint(x: proxy.size.width * (tall ? 0.14 : 0.10), y: proxy.size.height * (tall ? 0.165 : 0.23))
                if tall {
                    Circle().fill(LinearGradient(colors: [.init(red: 1, green: 0.92, blue: 0.65), .pink.opacity(0.6)],
                                                 startPoint: .top, endPoint: .bottom))
                        .frame(width: 16, height: 16)
                        .shadow(color: .orange, radius: 10, x: -8)
                        .position(x: proxy.size.width * 0.83, y: proxy.size.height * 0.16)
                }
                VillageGlints().frame(width: tall ? 40 : 28, height: tall ? 38 : 28)
                    .position(x: point.x + 10, y: point.y - 10)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct VillageGlints: View {
    var gold = false

    var body: some View {
        ZStack {
            Image(systemName: "sparkle").resizable().scaledToFit()
                .foregroundStyle(.white).padding(.leading, 19).padding(.bottom, 18)
            Image(systemName: "sparkle").resizable().scaledToFit()
                .foregroundStyle(gold ? Color(red: 1, green: 0.75, blue: 0.36) : Color(red: 1, green: 0.99, blue: 0.89))
                .shadow(color: gold ? .clear : .yellow, radius: 6)
                .padding(.trailing, 19).padding(.top, 18)
        }
    }
}
