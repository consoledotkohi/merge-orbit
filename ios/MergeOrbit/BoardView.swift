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

    func dropPosition(at point: CGPoint, from source: BoardPosition, translation: CGSize,
                      canMerge: (BoardPosition) -> Bool) -> BoardPosition? {
        guard let direct = position(at: point) else { return nil }
        let directCenter = center(of: direct)
        if abs(point.x - directCenter.x) > artSide / 2 && abs(point.y - directCenter.y) > artSide / 2 {
            return source
        }
        guard direct == source else { return direct }

        // Only assist a near-miss on the source edge after a deliberate trip toward its neighbor.
        let tolerance = min(4, artSide * 0.1)
        let horizontal = abs(translation.width) > abs(translation.height)
        let travel = horizontal ? translation.width : translation.height
        guard abs(travel) >= stride / 2 - tolerance else { return direct }

        let step = travel > 0 ? 1 : -1
        let neighbor = BoardPosition(column: source.column + (horizontal ? step : 0),
                                     row: source.row + (horizontal ? 0 : step))
        guard BoardLayout.contains(neighbor) else { return direct }
        let center = center(of: neighbor)
        let across = horizontal ? abs(point.y - center.y) : abs(point.x - center.x)
        let shortfall = (horizontal ? abs(point.x - center.x) : abs(point.y - center.y)) - artSide / 2
        // Keep corners out of the assist region, even if only one neighbor can merge.
        guard across <= artSide / 2 - tolerance, shortfall <= tolerance, canMerge(neighbor) else { return direct }
        return neighbor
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
        var target: BoardPosition?
        /** 손가락 가로 속도로 기울기 (도) */
        var tilt: Double = 0
    }

    @State private var dragState: DragState?
    /** 이번 터치가 탭 허용 거리(5pt)를 한 번이라도 넘었는지. 원위치로 돌아와 놓아도 탭이 아니다 */
    @State private var exceededTapDistance = false
    @GestureState private var isTouchActive = false
    @State private var boardOrigin: CGPoint = .zero

    var body: some View {
        let grid = BoardGrid(side: cellSide, displayScale: displayScale)
        let hovered = dragState?.target
        let hintSource = dragState == nil ? store.selected : nil
        let guide = BoardGuidance.next(store.game, now: store.now)
        let requested = Set(store.game.station.orders.flatMap(\.requiredCells))
        let connected = Set(ConvertedIngredient.allCases.filter(store.isDoubleTouchConnected))

        ZStack(alignment: .topLeading) {
            ForEach(BoardLayout.allPositions, id: \.self) { position in
                let isDragSource = dragState?.from == position
                let cell = store.game.board[position]
                let isSelected = store.selected == position
                let isHint = hintSource.map { canMerge(from: $0, to: position) } ?? false
                let needed = requested.contains(cell)
                let guided = dragState == nil && (position == guide.source || position == guide.target)
                CellView(
                    cell: cell,
                    position: position,
                    isSelected: isSelected,
                    isHint: isHint,
                    isMergeTarget: isMergeTarget(position, hovered: hovered),
                    hidesContent: isDragSource
                )
                .frame(width: grid.artSide, height: grid.artSide)
                .contentShape(Rectangle())
                .gesture(dragGesture(from: position, grid: grid))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(position.row + 1)행 \(position.column + 1)열, \(cellDescription(cell))"))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityValue(Text([isHint ? "선택한 칸과 합칠 수 있어요" : nil,
                                          needed ? "주문에 필요한 재료" : nil,
                                          guided ? (position == guide.target ? "여기에 합치세요" : "추천 칸") : nil]
                    .compactMap { $0 }.joined(separator: ", ")))
                .accessibilityHint(energyHint(for: cell, isSelected: isSelected, position: position))
                .accessibilityAction { store.tap(position, doubleTouch: false) }
                .accessibilityActions {
                    if cell == .ranch, !isSelected {
                        Button("별빛 목장 이동을 위해 선택") { store.selected = position }
                    }
                    if cell == .mill, !isSelected {
                        Button("별가루 제분소 이동을 위해 선택") { store.selected = position }
                    }
                    if isSelected, let result = store.accessibilityDoubleTouchResult(at: position) {
                        Button("변환 결과 \(result.displayName), 에너지 \(DoubleTouchConversion.energyCost)개 사용") {
                            store.convertWithAccessibility(at: position, expected: cell)
                        }
                    }
                    if case .locked = cell, let source = store.selected, canMerge(from: source, to: position) {
                        Button("합쳐서 잠금 해제") { store.drag(from: source, to: position) }
                    }
                    if let source = store.selected, source != position,
                       let labels = Self.moveLabels(store.game.board[source]),
                       cell == .empty || cell.isMovable {
                        Button(cell == .empty ? labels.move : labels.swap) {
                            store.drag(from: source, to: position)
                        }
                    }
                }
                .position(grid.center(of: position))
                .zIndex(isDragSource ? 1 : 0)
            }

            if !reduced && !store.effects.isEmpty {
                EffectsLayer(effects: store.effects, grid: grid)
                    .zIndex(0.5)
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
            if dragState == nil {
                ForEach(BoardLayout.allPositions, id: \.self) { pos in
                    let needed = requested.contains(store.game.board[pos])
                    let source = pos == guide.source
                    let target = pos == guide.target
                    if needed || source || target {
                        BoardCue(source: source, target: target, needed: needed)
                            .frame(width: grid.artSide, height: grid.artSide)
                            .position(grid.center(of: pos))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                            .zIndex(2)
                    }
                }
            }
        }
        .frame(width: grid.size.width, height: grid.size.height)
        .environment(\.connectedConversions, connected)
        .environment(\.boardGameplayTime, store.now)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("station")) } action: { boardFrame = $0 }
        .coordinateSpace(name: "board")
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { boardOrigin = $0 }
        .onChange(of: isTouchActive) { _, active in
            if !active {
                exceededTapDistance = false
                clearDrag()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            clearDrag()
        }
        .onDisappear {
            exceededTapDistance = false
            store.resetDoubleTouch()
            clearDrag()
        }
        .padding(BoardGrid.rim)
        .background { ClayBoardTray() }
    }

    // MARK: 말

    private func pieceView(_ piece: Piece, grid: BoardGrid, hovered: BoardPosition?) -> some View {
        let lifted = dragState?.from == piece.position
        let home = grid.center(of: piece.position)
        let target = lifted ? (dragState?.location ?? home) : home
        let idle = dragState == nil
        return MovingPiece(
            piece: piece,
            pitch: grid.pitch,
            pulse: reduced ? 0 : store.squishTokens[piece.id, default: 0],
            shake: reduced ? 0 : store.shakeTokens[piece.id, default: 0],
            lifted: lifted,
            tilt: reduced ? 0 : dragState?.tilt ?? 0,
            isMergeTarget: isMergeTarget(piece.position, hovered: hovered),
            breathes: idle && store.selected == piece.position && store.selectedMergePieceID != piece.id,
            isHint: false
        )
        .id(piece.entrance)
        .frame(width: grid.artSide, height: grid.artSide)
        .modifier(BoardProductionFlight(origin: piece.productionOrigin.map { grid.center(of: $0) }, home: home))
        .scaleEffect(lifted && !reduced ? 1.2 : 1)
        .shadow(color: .black.opacity(lifted ? 0.55 : 0), radius: lifted ? 10 : 0, y: lifted ? 9 : 0)
        .animation(reduced ? nil : .spring(duration: 0.2, bounce: 0.5), value: lifted)
        .position(target)
        .animation(pieceAnimation(lifted: lifted, at: piece.position), value: target)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .zIndex(lifted ? 3 : 1)
        .transition(.identity)
    }

    // MARK: 드래그

    /** VoiceOver 이동 액션을 여는 칸 종류. 일반 아이템은 기존 입력을 그대로 둔다 */
    private static func moveLabels(_ cell: Cell) -> (move: String, swap: String)? {
        switch cell {
        case .processed: ("가공품을 이 칸으로 이동", "가공품과 자리 바꾸기")
        case .kitchen: ("주방 재료를 이 칸으로 이동", "주방 재료와 자리 바꾸기")
        case .ranch: ("별빛 목장을 이 칸으로 이동", "별빛 목장과 자리 바꾸기")
        case .mill: ("별가루 제분소를 이 칸으로 이동", "별가루 제분소와 자리 바꾸기")
        default: nil
        }
    }

    private func cellDescription(_ cell: Cell) -> String {
        switch cell {
        case .empty: "빈 칸"
        case .scrap: "고철"
        case .sealed: "자물쇠, 옆의 잠긴 재료에 합치면 재료가 보여요"
        case .locked(let item): "잠긴 \(item.name), 같은 재료를 이 칸에 합치면 열려요"
        case .item(let item): "\(item.name), \(item.level)단계"
        case .processed(let item): "\(item.displayName), 가공품"
        case .converted(let item): "\(BoardIngredient.converted(item).displayName), 가공 재료"
        case .kitchen(let item): "\(item.displayName), 주방 재료, 보드에 \(store.game.board.count(of: item))개"
        case .generator(let generator): "\(generator.name), \(generator.level)단계, 생성기"
        case .ranch: "별빛 목장, 1단계, 생성기"
        case .mill: "별가루 제분소, 1단계, 생성기"
        case .special(let source) where source.kind == .starlightLens: source.name
        case .special(let source): "\(source.name), 남은 횟수 \(source.remaining(at: store.now))"
        case .energyBox(let box): "에너지 상자, 남은 \(box.remainingDrops)회"
        case .energyPiece(let piece): "에너지 \(piece.amount) 조각"
        }
    }

    private func energyHint(for cell: Cell, isSelected: Bool, position: BoardPosition) -> String {
        switch cell {
        case .processed where !isSelected: "활성화해서 가공품을 선택해요"
        case .converted where !isSelected: "활성화해서 가공 재료를 선택해요"
        case .kitchen where !isSelected: "활성화해서 주방 재료를 선택해요"
        case .kitchen:
            if store.accessibilityDoubleTouchResult(at: position) != nil {
                "동작 목록에서 가공 재료로 변환할 수 있어요"
            } else {
                mergeHint(for: cell)
            }
        case .converted:
            mergeHint(for: cell)
        case .item where isSelected:
            // 합치기 가능 여부와 결과는 MergeGame.merge 하나만 기준으로 한다.
            [store.accessibilityDoubleTouchResult(at: position) != nil ? "동작 목록에서 가공 재료로 변환할 수 있어요" : "",
             mergeHint(for: cell)].filter { !$0.isEmpty }.joined(separator: ". ")
        case .energyBox: "활성화하면 에너지 조각을 꺼내요"
        case .ranch, .mill:
            "활성화하면 생산해요. 동작 목록에서 이동용으로 선택할 수 있어요"
        case .energyPiece:
            isSelected && store.isEnergyPieceArmed ? "활성화하면 에너지를 받아요" : "활성화해서 조각을 선택해요"
        default: ""
        }
    }

    private func mergeHint(for cell: Cell) -> String {
        cell.selfMergeResultName.map { "합치면 \($0)" } ?? ""
    }

    private func dragGesture(from position: BoardPosition, grid: BoardGrid) -> some Gesture {
        let revision = store.restoreRevision
        return DragGesture(minimumDistance: 0, coordinateSpace: .named("board"))
            .updating($isTouchActive) { _, active, _ in active = true }
            .onChanged { value in
                guard revision == store.restoreRevision else { return }
                if hypot(value.translation.width, value.translation.height) >= 5 { exceededTapDistance = true }
                guard UIApplication.shared.applicationState == .active,
                      store.game.board[position].isMovable else { return }
                guard dragState?.from == position ||
                        (dragState == nil && hypot(value.translation.width, value.translation.height) >= 5)
                else { return }
                let previous = dragState
                if previous == nil {
                    store.beginBoardPickup(at: position)
                    Haptics.prepare()
                    Haptics.pickup()
                }
                let target = dropPosition(for: value, from: position, grid: grid)
                if let target, target != previous?.target, canMerge(from: position, to: target) {
                    Haptics.hoverMergeTarget()
                }
                let tilt = max(-16, min(16, value.velocity.width / 70))
                dragState = DragState(from: position, location: value.location, target: target, tilt: tilt)
                onDragMove(global(value.location))
            }
            .onEnded { value in
                guard revision == store.restoreRevision else { return }
                guard dragState == nil || dragState?.from == position else { return }
                let travelled = exceededTapDistance
                exceededTapDistance = false
                defer { clearDrag() }
                guard UIApplication.shared.applicationState == .active else { return }
                if dragState == nil && !travelled && hypot(value.translation.width, value.translation.height) < 5 {
                    store.tap(position)
                    return
                }
                guard store.game.board[position].isMovable else { return }
                if let target = dropPosition(for: value, from: position, grid: grid) {
                    guard target != position else { return }
                    let center = grid.center(of: target)
                    let offset = CGSize(width: value.location.x - center.x, height: value.location.y - center.y)
                    store.drag(from: position, to: target, releaseOffset: offset)
                } else {
                    onDropOutside(position, global(value.location))
                }
            }
    }

    private func dropPosition(for value: DragGesture.Value, from source: BoardPosition, grid: BoardGrid) -> BoardPosition? {
        grid.dropPosition(at: value.location, from: source, translation: value.translation) {
            canMerge(from: source, to: $0)
        }
    }

    private func clearDrag() {
        guard dragState != nil else { return }
        dragState = nil
        onDragMove(nil)
    }

    /** 놓은 뒤 제자리로: 통통 튀는 스프링. 정리 중에는 위에서부터 파도처럼 시차 */
    private func pieceAnimation(lifted: Bool, at position: BoardPosition) -> Animation? {
        if reduced || lifted { return nil }
        if store.isSorting {
            return .spring(duration: 0.45, bounce: 0.3).delay(Double(position.row * 2 + position.column) * 0.018)
        }
        return .spring(duration: 0.32, bounce: 0.38)
    }

    private func isMergeTarget(_ position: BoardPosition, hovered: BoardPosition?) -> Bool {
        guard let dragState, position == hovered else { return false }
        return canMerge(from: dragState.from, to: position)
    }

    private func canMerge(from source: BoardPosition, to target: BoardPosition) -> Bool {
        source != target && MergeGame.merge(store.game.board[source], store.game.board[target]) != nil
    }

    // MARK: 좌표 계산

    private func global(_ local: CGPoint) -> CGPoint {
        CGPoint(x: local.x + boardOrigin.x, y: local.y + boardOrigin.y)
    }
}

private struct BoardProductionFlight: ViewModifier {
    let origin: CGPoint?
    let home: CGPoint

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var arrived = false

    func body(content: Content) -> some View {
        if let origin, !reduced {
            content
                .offset(x: arrived ? 0 : origin.x - home.x,
                        y: arrived ? 0 : origin.y - home.y)
                .transition(.identity)
                .task {
                    guard !arrived else { return }
                    withAnimation(.easeOut(duration: 0.16)) { arrived = true }
                    try? await Task.sleep(for: .milliseconds(160))
                    guard !Task.isCancelled else { return }
                    Haptics.land()
                }
        } else {
            content
                .transition(.identity)
                .onAppear { arrived = true }
        }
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
    private let gold = ToyPlanetPanels.panelGold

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

            if cell == .sealed {
                shape.fill(Color.indigo.opacity(0.37))
                Image(systemName: "lock.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            if case .locked(let item) = cell {
                shape.fill(isMergeTarget ? Theme.energy.opacity(0.40) : Color.indigo.opacity(0.22))
                ItemArt(name: item.assetName).scaleEffect(0.82).saturation(0.55)
                shape.strokeBorder(.white.opacity(0.75), lineWidth: 1.5)
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Color.indigo, in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(1)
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
    @Environment(\.connectedConversions) private var connectedConversions
    @Environment(\.boardGameplayTime) private var gameplayTime

    /** 변환 결과가 지금 플레이 가능한 소비처로 이어질 때만 번개를 보인다 */
    private var hasConnectedConversion: Bool {
        cell.doubleTouchResult.map(connectedConversions.contains) ?? false
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Group {
                switch cell {
                case .empty, .sealed, .locked:
                    Color.clear
                case .scrap:
                    Image("cell-scrap").resizable()
                case .item(let item):
                    ItemArt(name: item.assetName)
                        .overlay(alignment: .bottomTrailing) {
                            if hasConnectedConversion {
                                BoardEnergyBadge(side: side)
                            }
                        }
                case .processed(let item):
                    ProcessedItemArt(item: item)
                case .converted(let item):
                    ItemArt(name: BoardIngredient.converted(item).artKey)
                case .kitchen(let item):
                    ItemArt(name: item.artKey)
                        .overlay(alignment: .bottomTrailing) {
                            if hasConnectedConversion {
                                BoardEnergyBadge(side: side)
                            }
                        }
                case .generator(let generator):
                    GeneratorView(artName: "base-\(generator.chain.rawValue)", level: generator.level,
                                  tierColor: generator.chain.tint, side: side)
                case .ranch:
                    GeneratorView(artName: "base-star-ranch", level: 1, side: side)
                case .mill:
                    GeneratorView(artName: "base-stardust-mill", level: 1, side: side)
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
                            Text("\(source.remaining(at: gameplayTime))")
                                .font(.system(size: side * 0.2, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .background(Theme.boardFrame, in: Capsule())
                                .padding(2)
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

private struct ConnectedConversionsKey: EnvironmentKey {
    static let defaultValue: Set<ConvertedIngredient> = []
}

extension EnvironmentValues {
    @Entry var boardGameplayTime: Date = .distantPast

    /** 활성 주문 등 실제 소비처가 있는 변환 결과 목록. 보드가 채우고 칸 내용이 번개 표시에 쓴다 */
    var connectedConversions: Set<ConvertedIngredient> {
        get { self[ConnectedConversionsKey.self] }
        set { self[ConnectedConversionsKey.self] = newValue }
    }
}

/// 생성기와 연결된 더블터치 재료에 쓰는 공통 번개 배지. 장식이라 AX·입력은 무시한다.
private struct BoardEnergyBadge: View {
    let side: CGFloat

    var body: some View {
        Image(decorative: "badge-generator-bolt")
            .resizable()
            .frame(width: side * 0.31, height: side * 0.31)
            .padding(1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

private struct GeneratorView: View {
    let artName: String
    let level: Int
    var tierColor: Color = .clear
    let side: CGFloat

    var body: some View {
        ItemArt(name: artName)
            .overlay(alignment: .bottomTrailing) {
                BoardEnergyBadge(side: side)
            }
        .overlay(alignment: .topLeading) {
            if level > 1 {
                Text("\(level)")
                    .font(.system(size: side * 0.2, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(tierColor, in: Capsule())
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
        // scaledToFit letterboxes a non-square image inside the square frame: express the
        // ink in that square's coordinates (long axis = 1, short axis gets centered margins).
        let long = CGFloat(max(w, h))
        let rect = CGRect(x: CGFloat(left) + (long - CGFloat(w)) / 2,
                          y: CGFloat(top) + (long - CGFloat(h)) / 2,
                          width: CGFloat(right - left), height: CGFloat(bottom - top))
            .applying(.init(scaleX: 1 / long, y: 1 / long))
        bounds[name] = rect
        return rect
    }
}

private struct BoardCue: View {
    let source: Bool
    let target: Bool
    let needed: Bool
    var body: some View {
        ZStack(alignment: .topLeading) {
            if source || target {
                let outline = RoundedRectangle(cornerRadius: 9, style: .continuous)
                outline.strokeBorder(.white, lineWidth: 4)
                outline.strokeBorder(target ? Color.indigo : Color.orange,
                                     style: StrokeStyle(lineWidth: 2.5, dash: target ? [5, 3] : []))
            }
            if needed || source {
                Image(systemName: source ? "hand.point.up.left.fill" : "checkmark")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 17, height: 17)
                    .background(source ? Color.orange : Color(red: 0.02, green: 0.51, blue: 0.36), in: Circle())
                    .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
            }
            Color.clear
        }
    }
}
