import SwiftUI
import MergeOrbitCore

/** 보드 7×9 (화면 설계서 M7). 탭, 드래그(합치기/이동/자리 바꾸기)를 처리한다 */
struct BoardView: View {
    let store: GameStore
    @Binding var boardFrame: CGRect

    static func center(of position: BoardPosition, in frame: CGRect) -> CGPoint {
        let stride = (frame.width + spacing) / CGFloat(BoardLayout.columns)
        return CGPoint(x: frame.minX + (CGFloat(position.column) + 0.5) * stride - spacing / 2,
                       y: frame.minY + (CGFloat(position.row) + 0.5) * stride - spacing / 2)
    }
    /** 보드 밖에 놓았을 때 (전역 좌표). 창고에 넣기 등에 쓴다 */
    var onDropOutside: (BoardPosition, CGPoint) -> Void = { _, _ in }
    /** 드래그 중 손가락 위치 (전역 좌표). 창고 버튼 강조 등에 쓴다 */
    var onDragMove: (CGPoint?) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduced
    private static let spacing: CGFloat = 2.5
    private var spacing: CGFloat { Self.spacing }

    private struct DragState: Equatable {
        let from: BoardPosition
        var location: CGPoint
        /** 손가락 가로 속도로 기울기 (도) */
        var tilt: Double = 0
    }

    @State private var dragState: DragState?
    @State private var boardOrigin: CGPoint = .zero

    var body: some View {
        GeometryReader { proxy in
            let side = cellSide(for: proxy.size)
            let size = CGSize(
                width: side * CGFloat(BoardLayout.columns) + spacing * CGFloat(BoardLayout.columns - 1),
                height: side * CGFloat(BoardLayout.rows) + spacing * CGFloat(BoardLayout.rows - 1)
            )
            let hovered = dragState.flatMap { cellPosition(at: $0.location, side: side) }
            let usesBasicBoard = Appearance.shared.board == "board-basic"
            let hintCell = dragState == nil ? selectedItemCell : nil

            ZStack(alignment: .topLeading) {
                ForEach(BoardLayout.allPositions, id: \.self) { position in
                    let isDragSource = dragState?.from == position
                    let cell = store.game.board[position]
                    let isSelected = store.selected == position
                    CellView(
                        cell: cell,
                        position: position,
                        usesBasicBoard: usesBasicBoard,
                        isSelected: isSelected,
                        isHint: usesBasicBoard && !isSelected && cell == hintCell,
                        isMergeTarget: isMergeTarget(position, hovered: hovered),
                        hidesContent: isDragSource
                    )
                    .frame(width: side, height: side)
                    .contentShape(Rectangle())
                    .gesture(dragGesture(from: position, side: side))
                    .position(center(of: position, side: side))
                    .zIndex(isDragSource ? 1 : 0)
                }

                // 들어 올린 자리에 남는 흐린 그림자
                if let dragState, store.game.board[dragState.from].isMovable {
                    CellContent(cell: store.game.board[dragState.from])
                        .frame(width: side, height: side)
                        .opacity(0.22)
                        .saturation(0)
                        .position(center(of: dragState.from, side: side))
                        .allowsHitTesting(false)
                }

                ForEach(store.pieceList) { piece in
                    pieceView(piece, side: side, hovered: hovered, hintCell: usesBasicBoard ? nil : hintCell)
                }
            }
            .frame(width: size.width, height: size.height)
            .overlay {
                if !reduced && !store.effects.isEmpty {
                    EffectsLayer(effects: store.effects, side: side, stride: side + spacing)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("station")) } action: { boardFrame = $0 }
            .coordinateSpace(name: "board")
            .background {
                GeometryReader { board in
                    Color.clear
                        .onAppear { boardOrigin = board.frame(in: .global).origin }
                        .onChange(of: board.frame(in: .global).origin) { _, origin in boardOrigin = origin }
                }
            }
            .rattle(reduced ? 0 : store.boardShakeToken)
            .padding(4)
            .background {
                let tray = RoundedRectangle(cornerRadius: 14)
                if usesBasicBoard {
                    tray.fill(
                        LinearGradient(
                            colors: [
                                Color(red: 255 / 255, green: 246 / 255, blue: 232 / 255),
                                Color(red: 251 / 255, green: 234 / 255, blue: 216 / 255),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255).opacity(0.18),
                            radius: 12, y: 6)
                    .overlay {
                        tray.strokeBorder(Color(red: 233 / 255, green: 216 / 255, blue: 242 / 255), lineWidth: 2)
                    }
                } else {
                    tray.fill(LinearGradient(colors: [Theme.panelEdge, Theme.boardFrame], startPoint: .top, endPoint: .bottom))
                        .overlay(tray.stroke(Theme.selection.opacity(0.35)))
                }
            }
            .shadow(color: usesBasicBoard ? .clear : .black.opacity(0.42), radius: 6, y: 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: 말

    private func pieceView(_ piece: Piece, side: CGFloat, hovered: BoardPosition?, hintCell: Cell?) -> some View {
        let lifted = dragState?.from == piece.position
        let home = center(of: piece.position, side: side)
        let target: CGPoint = lifted ? (liftedPosition(hovered: hovered, side: side) ?? home) : home
        let idle = dragState == nil
        let isHint = idle && hintCell != nil && piece.cell == hintCell && store.selected != piece.position
        return MovingPiece(
            piece: piece,
            stride: side + spacing,
            pulse: store.squishTokens[piece.id, default: 0],
            shake: store.shakeTokens[piece.id, default: 0],
            lifted: lifted,
            tilt: dragState?.tilt ?? 0,
            isMergeTarget: isMergeTarget(piece.position, hovered: hovered),
            breathes: idle && store.selected == piece.position && store.selectedMergePieceID != piece.id,
            isHint: isHint
        )
        .frame(width: side, height: side)
        .scaleEffect(lifted ? 1.2 : 1)
        .shadow(color: .black.opacity(lifted ? 0.55 : 0), radius: lifted ? 10 : 0, y: lifted ? 9 : 0)
        .animation(.spring(duration: 0.2, bounce: 0.5), value: lifted)
        .position(target)
        .animation(pieceAnimation(lifted: lifted, at: piece.position), value: target)
        .allowsHitTesting(false)
        .zIndex(lifted ? 3 : 1)
        .transition(.identity)
    }

    // MARK: 드래그

    private func dragGesture(from position: BoardPosition, side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("board"))
            .onChanged { value in
                guard store.game.board[position].isMovable else { return }
                if dragState == nil {
                    Haptics.prepare()
                    Haptics.pickup()
                }
                if let target = cellPosition(at: value.location, side: side),
                   target != dragState.flatMap({ cellPosition(at: $0.location, side: side) }),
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
                if let target = cellPosition(at: value.location, side: side) {
                    store.drag(from: position, to: target)
                } else {
                    onDropOutside(position, global(value.location))
                }
            }
    }

    /** 선택한 아이템 (같은 아이템 힌트용) */
    private var selectedItemCell: Cell? {
        guard let selected = store.selected, case .item = store.game.board[selected] else { return nil }
        return store.game.board[selected]
    }

    /** 들고 있는 말 위치: 합칠 수 있는 칸 위면 그 칸 쪽으로 자석처럼 끌린다 */
    private func liftedPosition(hovered: BoardPosition?, side: CGFloat) -> CGPoint? {
        guard let dragState else { return nil }
        guard let hovered, isMergeTarget(hovered, hovered: hovered) else { return dragState.location }
        let magnet = center(of: hovered, side: side)
        return CGPoint(x: dragState.location.x * 0.55 + magnet.x * 0.45,
                       y: dragState.location.y * 0.55 + magnet.y * 0.45 - side * 0.12)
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

    private func cellSide(for size: CGSize) -> CGFloat {
        let available = CGSize(width: size.width - 8, height: size.height - 8)
        let byWidth = (available.width - spacing * CGFloat(BoardLayout.columns - 1)) / CGFloat(BoardLayout.columns)
        let byHeight = (available.height - spacing * CGFloat(BoardLayout.rows - 1)) / CGFloat(BoardLayout.rows)
        return max(1, min(byWidth, byHeight))
    }

    private func center(of position: BoardPosition, side: CGFloat) -> CGPoint {
        CGPoint(
            x: CGFloat(position.column) * (side + spacing) + side / 2,
            y: CGFloat(position.row) * (side + spacing) + side / 2
        )
    }

    private func cellPosition(at point: CGPoint, side: CGFloat) -> BoardPosition? {
        let column = Int(floor(point.x / (side + spacing)))
        let row = Int(floor(point.y / (side + spacing)))
        let position = BoardPosition(column: column, row: row)
        guard point.x >= 0, point.y >= 0, BoardLayout.contains(position) else { return nil }
        return position
    }

    private func global(_ local: CGPoint) -> CGPoint {
        CGPoint(x: local.x + boardOrigin.x, y: local.y + boardOrigin.y)
    }
}

// MARK: - 칸

private struct CellView: View {
    let cell: Cell
    let position: BoardPosition
    let usesBasicBoard: Bool
    let isSelected: Bool
    let isHint: Bool
    let isMergeTarget: Bool
    let hidesContent: Bool
    private let shape = RoundedRectangle(cornerRadius: 6)
    private let gold = Color(red: 255 / 255, green: 201 / 255, blue: 77 / 255)
    private let mint = Color(red: 91 / 255, green: 211 / 255, blue: 170 / 255)

    var body: some View {
        ZStack {
            if usesBasicBoard && cell != .scrap {
                shape.fill(Color(red: 241 / 255, green: 232 / 255, blue: 251 / 255))
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.35), .purple.opacity(0.14)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 2
                        )
                    }
                    .accessibilityHidden(true)
            } else {
                Image(cell == .scrap ? "cell-scrap" : "cell-empty")
                    .resizable()
                    // Scrap is baked into a 50-unit tile. The metal spans x=9...42.
                    .scaleEffect(cell == .scrap ? 45.0 / 33 : 1)
                    .clipShape(shape)
                    .accessibilityHidden(true)
            }

            // 보드 테마: 빈칸 그림 위에 테마 색을 엷게 겹친다
            if cell != .scrap, let tint = BoardTheme.tint(at: position) {
                shape.fill(tint.opacity(0.42))
                    .blendMode(.overlay)
                    .accessibilityHidden(true)
            }

            if isMergeTarget {
                shape
                    .stroke(Theme.energy, lineWidth: 3)
                    .shadow(color: Theme.energy, radius: 6)
            } else if isSelected && !hidesContent {
                if usesBasicBoard {
                    shape.strokeBorder(gold, lineWidth: 3)
                        .overlay(alignment: .topLeading) { ringSymbol("sparkle", color: gold) }
                        .overlay(alignment: .topTrailing) { ringSymbol("sparkle", color: gold) }
                        .overlay(alignment: .bottomLeading) { ringSymbol("sparkle", color: gold) }
                        .overlay(alignment: .bottomTrailing) { ringSymbol("sparkle", color: gold) }
                } else {
                    shape.stroke(Theme.selection, lineWidth: 2.5)
                }
            } else if isHint {
                shape.strokeBorder(mint, lineWidth: 2)
                    .overlay(alignment: .topTrailing) { ringSymbol("star.fill", color: mint) }
            }
        }
        .contentShape(Rectangle())

    }

    private func ringSymbol(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(color)
            .shadow(color: .white, radius: 1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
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
