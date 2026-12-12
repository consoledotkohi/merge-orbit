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

            ZStack(alignment: .topLeading) {
                ForEach(BoardLayout.allPositions, id: \.self) { position in
                    let isDragSource = dragState?.from == position
                    CellView(
                        cell: store.game.board[position],
                        position: position,
                        isSelected: store.selected == position,
                        isMergeTarget: isMergeTarget(position, hovered: hovered),
                        hidesContent: isDragSource
                    )
                    .frame(width: side, height: side)


                    .contentShape(Rectangle())
                    .gesture(dragGesture(from: position, side: side))
                    .position(center(of: position, side: side))
                    .zIndex(isDragSource ? 1 : 0)
                }

                ForEach(store.pieceList) { piece in
                    let lifted = dragState?.from == piece.position
                    let home = center(of: piece.position, side: side)
                    MovingPiece(piece: piece, stride: side + spacing,
                                pulse: store.squishTokens[piece.id, default: 0],
                                shake: store.shakeTokens[piece.id, default: 0],
                                lifted: lifted)
                        .frame(width: side, height: side)
                        .scaleEffect(lifted ? 1.10 : 1)
                        .shadow(color: .black.opacity(lifted ? 0.5 : 0), radius: 6, y: 4)
                        .position(lifted ? dragState?.location ?? home : home)
                        .animation(lifted || reduced ? nil : .spring(duration: 0.21, bounce: 0.27),
                                   value: lifted ? dragState?.location ?? home : home)
                        .allowsHitTesting(false)
                        .zIndex(lifted ? 3 : 1)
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
            .background(LinearGradient(colors: [Theme.panelEdge, Theme.boardFrame], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.selection.opacity(0.35)))
            .shadow(color: .black.opacity(0.42), radius: 6, y: 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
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
                   isMergeTarget(target, hovered: target) {
                    Haptics.hoverMergeTarget()
                }
                dragState = DragState(from: position, location: value.location)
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
    let isSelected: Bool
    let isMergeTarget: Bool
    let hidesContent: Bool
    var body: some View {
        ZStack {
            Image(cell == .scrap ? "cell-scrap" : "cell-empty")
                .resizable()
                // Scrap is baked into a 50-unit tile. The metal spans x=9...42.
                .scaleEffect(cell == .scrap ? 45.0 / 33 : 1)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)

            if isMergeTarget {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Theme.energy, lineWidth: 3)
                    .shadow(color: Theme.energy, radius: 6)
            } else if isSelected && !hidesContent {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Theme.selection, lineWidth: 2.5)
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
