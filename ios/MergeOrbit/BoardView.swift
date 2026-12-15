import SwiftUI
import MergeOrbitCore

/// A single pixel-aligned side and gap drive the board, hover targets and effects.
struct BoardGrid {
    static let rim: CGFloat = 7

    private let frame: CGRect
    let artSide: CGFloat
    private let gap: CGFloat
    var stride: CGFloat { artSide + gap }
    var pitch: CGSize { CGSize(width: stride, height: stride) }
    var size: CGSize { frame.size }

    static func gap(displayScale: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        return ceil(scale * 0.65) / scale
    }

    static func fittingSide(in size: CGSize, displayScale: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        let gap = gap(displayScale: scale)
        let columns = CGFloat(BoardLayout.columns)
        let rows = CGFloat(BoardLayout.rows)
        let side = min((size.width - gap * (columns - 1)) / columns,
                       (size.height - gap * (rows - 1)) / rows)
        return max(0, floor(side * scale) / scale)
    }

    init(origin: CGPoint = .zero, side: CGFloat, displayScale: CGFloat) {
        artSide = side
        let gap = Self.gap(displayScale: displayScale)
        self.gap = gap
        let columns = CGFloat(BoardLayout.columns)
        let rows = CGFloat(BoardLayout.rows)
        frame = CGRect(origin: origin, size: CGSize(width: side * columns + gap * (columns - 1),
                                                    height: side * rows + gap * (rows - 1)))
    }

    func center(of position: BoardPosition) -> CGPoint {
        CGPoint(x: frame.minX + CGFloat(position.column) * stride + artSide / 2,
                y: frame.minY + CGFloat(position.row) * stride + artSide / 2)
    }

    func position(at point: CGPoint) -> BoardPosition? {
        guard frame.contains(point), artSide > 0 else { return nil }
        let column = Int((point.x - frame.minX + gap / 2) / stride)
        let row = Int((point.y - frame.minY + gap / 2) / stride)
        let position = BoardPosition(column: column, row: row)
        return BoardLayout.contains(position) ? position : nil
    }
}

/** 보드 7×9 (화면 설계서 M7). 탭, 드래그(합치기/이동/자리 바꾸기)를 처리한다 */
struct BoardView: View {
    let store: GameStore
    let cellSide: CGFloat
    @Binding var boardFrame: CGRect

    /** 보드 밖에 놓았을 때 (전역 좌표). 창고에 넣기 등에 쓴다 */
    var onDropOutside: (BoardPosition, CGPoint) -> Void = { _, _ in }
    /** 드래그 중 손가락 위치 (전역 좌표). 창고 버튼 강조 등에 쓴다 */
    var onDragMove: (CGPoint?) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var displayScale

    private struct DragState: Equatable {
        let from: BoardPosition
        var location: CGPoint
        /** 손가락 가로 속도로 기울기 (도) */
        var tilt: Double = 0
    }

    @State private var dragState: DragState?
    @State private var boardOrigin: CGPoint = .zero

    var body: some View {
        let grid = BoardGrid(side: cellSide, displayScale: displayScale)
        let hovered = dragState.flatMap { grid.position(at: $0.location) }
        let hintCell = dragState == nil ? selectedItemCell : nil

        ZStack(alignment: .topLeading) {
            ForEach(BoardLayout.allPositions, id: \.self) { position in
                let isDragSource = dragState?.from == position
                let cell = store.game.board[position]
                let isSelected = store.selected == position
                CellView(
                    cell: cell,
                    position: position,
                    isSelected: isSelected,
                    isHint: !isSelected && cell == hintCell,
                    isMergeTarget: isMergeTarget(position, hovered: hovered),
                    hidesContent: isDragSource
                )
                .frame(width: grid.artSide, height: grid.artSide)
                .contentShape(Rectangle())
                .gesture(dragGesture(from: position, grid: grid))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(position.row + 1)행 \(position.column + 1)열, \(cellDescription(cell))"))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint(energyHint(for: cell, isSelected: isSelected))
                .accessibilityAction { store.tap(position) }
                .position(grid.center(of: position))
                .zIndex(isDragSource ? 1 : 0)
            }

            // 들어 올린 자리에 남는 흐린 그림자
            if let dragState, store.game.board[dragState.from].isMovable {
                CellContent(cell: store.game.board[dragState.from])
                    .frame(width: grid.artSide, height: grid.artSide)
                    .opacity(0.22)
                    .saturation(0)
                    .position(grid.center(of: dragState.from))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            ForEach(store.pieceList) { piece in
                pieceView(piece, grid: grid, hovered: hovered)
            }
        }
        .frame(width: grid.size.width, height: grid.size.height)
        .overlay {
            if !reduced && !store.effects.isEmpty {
                EffectsLayer(effects: store.effects, grid: grid)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("station")) } action: { boardFrame = $0 }
        .coordinateSpace(name: "board")
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { boardOrigin = $0 }
        .rattle(reduced ? 0 : store.boardShakeToken)
        .padding(BoardGrid.rim)
        .background { ClayBoardTray() }
    }

    // MARK: 말

    private func pieceView(_ piece: Piece, grid: BoardGrid, hovered: BoardPosition?) -> some View {
        let lifted = dragState?.from == piece.position
        let home = grid.center(of: piece.position)
        let target: CGPoint = lifted ? (liftedPosition(hovered: hovered, grid: grid) ?? home) : home
        let idle = dragState == nil
        return MovingPiece(
            piece: piece,
            pitch: grid.pitch,
            pulse: store.squishTokens[piece.id, default: 0],
            shake: store.shakeTokens[piece.id, default: 0],
            lifted: lifted,
            tilt: dragState?.tilt ?? 0,
            isMergeTarget: isMergeTarget(piece.position, hovered: hovered),
            breathes: idle && store.selected == piece.position && store.selectedMergePieceID != piece.id,
            isHint: false
        )
        .frame(width: grid.artSide, height: grid.artSide)
        .scaleEffect(lifted ? 1.2 : 1)
        .shadow(color: .black.opacity(lifted ? 0.55 : 0), radius: lifted ? 10 : 0, y: lifted ? 9 : 0)
        .animation(.spring(duration: 0.2, bounce: 0.5), value: lifted)
        .position(target)
        .animation(pieceAnimation(lifted: lifted, at: piece.position), value: target)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .zIndex(lifted ? 3 : 1)
        .transition(.identity)
    }

    // MARK: 드래그

    private func cellDescription(_ cell: Cell) -> String {
        switch cell {
        case .empty: "빈 칸"
        case .scrap: "고철"
        case .item(let item): "\(item.name), \(item.level)단계"
        case .generator(let generator): "\(generator.name), \(generator.level)단계, 생성기"
        case .special(let source) where source.kind == .starlightLens: source.name
        case .special(let source): "\(source.name), 남은 횟수 \(source.remaining(at: store.now))"
        case .energyBox(let box): "에너지 상자, 남은 \(box.remainingDrops)회"
        case .energyPiece(let piece): "에너지 \(piece.amount) 조각"
        }
    }

    private func energyHint(for cell: Cell, isSelected: Bool) -> String {
        switch cell {
        case .energyBox: "활성화하면 에너지 조각을 꺼내요"
        case .energyPiece:
            isSelected && store.isEnergyPieceArmed ? "활성화하면 에너지를 받아요" : "활성화해서 조각을 선택해요"
        default: ""
        }
    }

    private func dragGesture(from position: BoardPosition, grid: BoardGrid) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("board"))
            .onChanged { value in
                guard store.game.board[position].isMovable else { return }
                if dragState == nil {
                    Haptics.prepare()
                    Haptics.pickup()
                }
                if let target = grid.position(at: value.location),
                   target != dragState.flatMap({ grid.position(at: $0.location) }),
                   dragState != nil,
                   MergeGame.merge(store.game.board[position], store.game.board[target]) != nil,
                   target != position {
                    Haptics.hoverMergeTarget()
                }
                let tilt = max(-16, min(16, value.velocity.width / 70))
                dragState = DragState(from: position, location: value.location, tilt: tilt)
                onDragMove(global(value.location))
            }
            .onEnded { value in
                defer {
                    dragState = nil
                    onDragMove(nil)
                }
                if hypot(value.translation.width, value.translation.height) < 5 {
                    store.tap(position)
                    return
                }
                guard dragState?.from == position else { return }
                if let target = grid.position(at: value.location) {
                    store.drag(from: position, to: target)
                } else {
                    onDropOutside(position, global(value.location))
                }
            }
    }

    /** 선택한 아이템 (같은 아이템 힌트용) */
    private var selectedItemCell: Cell? {
        guard let selected = store.selected else { return nil }
        let cell = store.game.board[selected]
        switch cell {
        case .item, .energyPiece: return cell
        default: return nil
        }
    }

    /** 들고 있는 말 위치: 합칠 수 있는 칸 위면 그 칸 쪽으로 자석처럼 끌린다 */
    private func liftedPosition(hovered: BoardPosition?, grid: BoardGrid) -> CGPoint? {
        guard let dragState else { return nil }
        guard let hovered, isMergeTarget(hovered, hovered: hovered) else { return dragState.location }
        let magnet = grid.center(of: hovered)
        return CGPoint(x: dragState.location.x * 0.55 + magnet.x * 0.45,
                       y: dragState.location.y * 0.55 + magnet.y * 0.45 - grid.artSide * 0.12)
    }

    /** 놓은 뒤 제자리로: 통통 튀는 스프링. 정리 중에는 위에서부터 파도처럼 시차 */
    private func pieceAnimation(lifted: Bool, at position: BoardPosition) -> Animation? {
        if reduced { return nil }
        if lifted { return .interactiveSpring(duration: 0.12) }
        if store.isSorting {
            return .spring(duration: 0.45, bounce: 0.3).delay(Double(position.row * 2 + position.column) * 0.018)
        }
        return .spring(duration: 0.32, bounce: 0.38)
    }

    private func isMergeTarget(_ position: BoardPosition, hovered: BoardPosition?) -> Bool {
        guard let dragState, position == hovered, position != dragState.from else { return false }
        return MergeGame.merge(store.game.board[dragState.from], store.game.board[position]) != nil
    }

    // MARK: 좌표 계산

    private func global(_ local: CGPoint) -> CGPoint {
        CGPoint(x: local.x + boardOrigin.x, y: local.y + boardOrigin.y)
    }
}

private struct ClayBoardTray: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 19)
            .fill(.linearGradient(colors: [ToyPlanetSurface.cream, Color(red: 1, green: 0.91, blue: 0.84)],
                                  startPoint: .top, endPoint: .bottom))
            .shadow(color: ToyPlanetSurface.ink.opacity(0.16), radius: 5, y: 3)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

// MARK: - 칸

private struct CellView: View {
    let cell: Cell
    let position: BoardPosition
    let isSelected: Bool
    let isHint: Bool
    let isMergeTarget: Bool
    let hidesContent: Bool
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cell == .scrap ? 6 : 8) }
    private let gold = Color(red: 255 / 255, green: 201 / 255, blue: 77 / 255)

    var body: some View {
        ZStack {
            if cell != .scrap {
                let tile = isMergeTarget ? "clay-board-target"
                    : isSelected && !hidesContent ? "clay-board-selected" : "clay-board-cell"
                if tile == "clay-board-cell" {
                    Image(decorative: tile)
                        .resizable()
                        .scaleEffect(1.27)
                        .saturation(0.67)
                        .overlay {
                            (BoardTheme.tint(at: position) ?? ToyPlanetPanels.lavender)
                                .opacity(0.27)
                                .blendMode(.multiply)
                        }
                        .clipShape(shape)
                } else {
                    Image(decorative: tile).resizable().scaleEffect(1.07)
                }
            } else {
                Image(decorative: "cell-scrap")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(shape)
            }

            if isMergeTarget && cell == .scrap {
                shape
                    .stroke(Theme.energy, lineWidth: 3)
                    .shadow(color: Theme.energy, radius: 6)
            } else if isSelected && !hidesContent && cell == .scrap {
                shape.stroke(gold, lineWidth: 2.5)
            } else if isHint && !isMergeTarget {
                Image(decorative: "toy-planet-hud-star")
                    .resizable().scaledToFit()
                    .frame(width: 10, height: 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(2)
            }
        }
        .contentShape(Rectangle())

    }

}

/** 칸 안에 그려지는 내용 (드래그 중 손가락을 따라다니는 것도 이것) */
struct CellContent: View {
    let cell: Cell

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Group {
                switch cell {
                case .empty:
                    Color.clear
                case .scrap:
                    Image("cell-scrap").resizable()
                case .item(let item):
                    ItemArt(name: item.assetName)
                case .generator(let generator):
                    GeneratorView(generator: generator, side: side)
                case .energyBox(let box):
                    EnergyBoxArt()
                        .overlay(alignment: .bottomTrailing) {
                            energyBadge("\(box.remainingDrops)회", side: side, color: ToyPlanetSurface.ink)
                        }
                case .energyPiece(let piece):
                    energyPiece(amount: piece.amount, side: side)
                case .special(let source) where source.kind == .starlightLens:
                    ItemArt(name: source.assetName)
                case .special(let source):
                    ItemArt(name: source.assetName)
                        .overlay(alignment: .topLeading) {
                            TimelineView(.explicit([Date.now, source.cooldownUntil].compactMap { $0 }.sorted())) { context in
                                Text("\(source.remaining(at: context.date))")
                                    .font(.system(size: side * 0.2, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 4)
                                    .background(Theme.boardFrame, in: Capsule())
                                    .padding(2)
                            }
                        }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func energyPiece(amount: Int, side: CGFloat) -> some View {
        let (color, size): (Color, CGFloat) = switch amount {
        case 1: (Color(red: 0.39, green: 0.24, blue: 0.12), 0.60)
        case 2: (Color(red: 0.08, green: 0.34, blue: 0.32), 0.68)
        case 8: (Color(red: 0.13, green: 0.30, blue: 0.56), 0.76)
        case 30: (Color(red: 0.37, green: 0.20, blue: 0.47), 0.84)
        default: (Color(red: 0.21, green: 0.17, blue: 0.40), 0.92)
        }

        return ZStack(alignment: .bottomTrailing) {
            Image(decorative: "toy-planet-hud-bolt")
                .resizable().scaledToFit()
                .frame(width: side * size, height: side * size)
                .frame(width: side, height: side, alignment: .top)
            energyBadge("\(amount)", side: side, color: color)
        }
    }

    private func energyBadge(_ title: String, side: CGFloat, color: Color) -> some View {
        Text(title)
            .font(.system(size: max(10, side * 0.28), weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .background(color, in: Capsule())
            .overlay { Capsule().strokeBorder(.white, lineWidth: 1) }
            .padding(1)
    }
}

struct EnergyBoxArt: View {
    var body: some View {
        Image(decorative: "toy-planet-energy-crate")
            .resizable().scaledToFit()
            .accessibilityHidden(true)
    }
}

private struct GeneratorView: View {
    let generator: Generator
    let side: CGFloat

    var body: some View {
        ItemArt(name: "base-\(generator.chain.rawValue)")
            .overlay(alignment: .bottomTrailing) {
                Image("badge-generator-bolt")
                    .resizable()
                    .frame(width: side * 0.36, height: side * 0.36)
            }
        .overlay(alignment: .topLeading) {
            if generator.level > 1 {
                Text("\(generator.level)")
                    .font(.system(size: side * 0.2, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(generator.chain.tint, in: Capsule())
                    .padding(2)
            }
        }
    }
}

// Measure the opaque artwork once per asset. Keep soft glows and shadows outside
// the measured bounds in the original texture, without scaling the badge.
struct ItemArt: View {
    let name: String
    private static var bounds: [String: CGRect] = [:]

    var body: some View {
        let rect = Self.inkBounds(name)
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height) * 0.9 / max(rect.width, rect.height)
            Image(name).resizable().scaledToFit()
                .frame(width: side, height: side)
                .position(x: proxy.size.width / 2 + (0.5 - rect.midX) * side,
                          y: proxy.size.height / 2 + (0.5 - rect.midY) * side)
        }
        .allowsHitTesting(false)
    }

    private static func inkBounds(_ name: String) -> CGRect {
        if let cached = bounds[name] { return cached }
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        guard let image = UIImage(named: name)?.cgImage else { return unit }
        let w = image.width, h = image.height
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return unit }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var left = w, right = 0, top = h, bottom = 0
        for y in 0..<h {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] >= 128 {
                left = min(left, x)
                right = max(right, x + 1)
                top = min(top, y)
                bottom = max(bottom, y + 1)
            }
        }
        guard right > left else { return unit }
        let rect = CGRect(x: left, y: top, width: right - left, height: bottom - top)
            .applying(.init(scaleX: 1 / CGFloat(w), y: 1 / CGFloat(h)))
        bounds[name] = rect
        return rect
    }
}
