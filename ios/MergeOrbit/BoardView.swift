import SwiftUI
import MergeOrbitCore

/** 보드 7×9 (화면 설계서 M7). 탭, 드래그(합치기/이동/자리 바꾸기)를 처리한다 */
struct BoardView: View {
    let store: GameStore
    /** 보드 밖에 놓았을 때 (전역 좌표). 창고에 넣기 등에 쓴다 */
    var onDropOutside: (BoardPosition, CGPoint) -> Void = { _, _ in }
    /** 드래그 중 손가락 위치 (전역 좌표). 창고 버튼 강조 등에 쓴다 */
    var onDragMove: (CGPoint?) -> Void = { _ in }

    private let spacing: CGFloat = 2.5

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
                        hidesContent: isDragSource,
                        changeToken: store.lastChanged?.position == position ? store.lastChanged?.token : nil
                    )
                    .frame(width: side, height: side)
                    .position(center(of: position, side: side))
                    .onTapGesture { store.tap(position) }
                    .gesture(dragGesture(from: position, side: side))
                    .zIndex(isDragSource ? 1 : 0)
                }

                if let dragState {
                    CellContent(cell: store.game.board[dragState.from])
                        .frame(width: side * 1.1, height: side * 1.1)
                        .shadow(color: .black.opacity(0.5), radius: 6, y: 4)
                        .position(dragState.location)
                        .allowsHitTesting(false)
                        .zIndex(2)
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "board")
            .background {
                GeometryReader { board in
                    Color.clear
                        .onAppear { boardOrigin = board.frame(in: .global).origin }
                        .onChange(of: board.frame(in: .global).origin) { _, origin in boardOrigin = origin }
                }
            }
            .padding(4)
            .background(Theme.boardFrame, in: RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: 드래그

    private func dragGesture(from position: BoardPosition, side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("board"))
            .onChanged { value in
                guard store.game.board[position].isMovable else { return }
                if dragState == nil { store.selected = position }
                dragState = DragState(from: position, location: value.location)
                onDragMove(global(value.location))
            }
            .onEnded { value in
                defer {
                    dragState = nil
                    onDragMove(nil)
                }
                guard dragState != nil else { return }
                if let target = cellPosition(at: value.location, side: side) {
                    withAnimation(.spring(duration: 0.25)) {
                        store.drag(from: position, to: target)
                    }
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
        return max(1, floor(min(byWidth, byHeight)))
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
    let changeToken: Int?

    @State private var pop = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill((position.row + position.column).isMultiple(of: 2) ? Theme.cell : Theme.cellAlt)

            if !hidesContent {
                CellContent(cell: cell)
                    .scaleEffect(pop ? 1.18 : 1)
            }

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
        .onChange(of: changeToken) { _, token in
            guard token != nil else { return }
            withAnimation(.spring(duration: 0.15)) { pop = true }
            withAnimation(.spring(duration: 0.3).delay(0.15)) { pop = false }
        }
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
                    ScrapView()
                case .item(let item):
                    Image(item.assetName)
                        .resizable()
                        .scaledToFit()
                        .padding(side * 0.04)
                case .generator(let generator):
                    GeneratorView(generator: generator, side: side)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/** 우주 고철 더미 (임시 그림) */
private struct ScrapView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Theme.scrap)
            Image(systemName: "gearshape.2.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.22))
                .padding(10)
                .rotationEffect(.degrees(-12))
        }
    }
}

/**
 기본 생성기 (임시 그림: 기본 생성기 전용 아트가 아직 없어서 체인 Lv5 아이템을 틀 안에 넣음).
 오른쪽 아래 ⚡ 표시 (화면 설계서 M7b)
 */
private struct GeneratorView: View {
    let generator: Generator
    let side: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(generator.chain.tint.opacity(0.28))
            RoundedRectangle(cornerRadius: 8)
                .stroke(generator.chain.tint, lineWidth: 2)
            Image(Item(chain: generator.chain, level: 5).assetName)
                .resizable()
                .scaledToFit()
                .padding(side * 0.14)
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "bolt.fill")
                .font(.system(size: side * 0.22, weight: .black))
                .foregroundStyle(Theme.energy)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .padding(2)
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
