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

    func touchBounds(at position: BoardPosition) -> CGRect {
        let center = center(of: position)
        return CGRect(x: center.x - artSide / 2, y: center.y - artSide / 2,
                      width: artSide, height: artSide)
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

/// First-use guidance is derived from the save. General hints keep their normal board input.
enum FirstBoardStep: Hashable {
    case produce(BoardPosition)
    case unlock(source: BoardPosition, target: BoardPosition)

    var source: BoardPosition {
        switch self {
        case .produce(let position), .unlock(let position, _): position
        }
    }

    var target: BoardPosition? {
        if case .unlock(_, let position) = self { return position }
        return nil
    }

    func permits(_ position: BoardPosition) -> Bool {
        position == source || position == target
    }

    func permitsMerge(from: BoardPosition, to: BoardPosition) -> Bool {
        from == source && to == target
    }

    static func next(in game: MergeGame) -> Self? {
        let rock = Item(chain: .miner, level: 1)
        let ore = Item(chain: .miner, level: 2)
        guard game.guidesGate, !game.discovered.contains(ore),
              game.displayOrders.contains(where: { $0.id == 1 }) else { return nil }
        let board = game.board
        let positions = BoardLayout.allPositions
        if let source = positions.first(where: { board[$0] == .item(rock) }),
           let target = positions.first(where: {
               board[$0] == .locked(rock) && MergeGame.merge(board[source], board[$0]) == .item(ore)
           }) {
            return .unlock(source: source, target: target)
        }
        guard !game.discovered.contains(rock), board.emptyCount > 0, game.multiplier.energyCost == 1,
              game.energy.current >= 1,
              let miner = positions.first(where: {
                  if case .generator(let generator) = board[$0] { return generator.chain == .miner }
                  return false
              }) else { return nil }
        return .produce(miner)
    }
}

private struct BoardTouch {
    let from: BoardPosition
    let cell: Cell
    let piece: Int?
    let generation: UUID
    let start: CGPoint

    func matches(_ position: BoardPosition, cell: Cell, piece: Int?, generation: UUID, start: CGPoint) -> Bool {
        from == position && self.cell == cell && self.piece == piece
            && self.generation == generation && self.start == start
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
    var ignoresTap: (CGPoint, CGRect) -> Bool = { _, _ in false }

    var firstStep: FirstBoardStep?
    var inputAllowed = true
    var inputGeneration = UUID()
    var isInputCurrent: () -> Bool = { true }
    var onFirstGuideCompleted: () -> Void = {}

    let cellFocus: AccessibilityFocusState<BoardPosition?>.Binding
    @State private var armedSource: BoardPosition?
    @State private var touch: BoardTouch?
    @State private var touchCancelled = false
    @State private var demonstratedSteps: Set<FirstBoardStep> = []
    @State private var demonstration: FirstBoardStep?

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
        let hintSource = dragState == nil && firstStep == nil ? store.selected : nil
        let guide = firstStep == nil && dragState == nil && store.selected == nil
            ? BoardGuidance.next(store.game, now: store.now) : BoardGuidance()
        let requested = Set(store.game.displayOrders.flatMap(\.requiredCells))
        let connected = Set(ConvertedIngredient.allCases.filter(store.isDoubleTouchConnected))
        let revision = store.restoreRevision

        ZStack(alignment: .topLeading) {
            ForEach(BoardLayout.allPositions, id: \.self) { position in
                let isDragSource = dragState?.from == position
                let cell = store.game.board[position]
                let isSelected = firstStep == nil ? store.selected == position : armedSource == position
                let hint = hintSource.map { canMerge(from: $0, to: position) } ?? false
                CellView(
                    cell: cell,
                    position: position,
                    isSelected: isSelected || firstStep?.source == position || guide.source == position,
                    isHint: hint,
                    isMergeTarget: firstStep?.target == position || guide.target == position || isMergeTarget(position, hovered: hovered),
                    hidesContent: isDragSource
                )
                .frame(width: grid.artSide, height: grid.artSide)
                .contentShape(Rectangle())
                .gesture(dragGesture(from: position, grid: grid))
                .allowsHitTesting(inputAllowed && (firstStep?.permits(position) ?? true))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(position.row + 1)행 \(position.column + 1)열, \(cellDescription(cell))"))
                .accessibilityValue(Text([hint ? "선택한 칸과 합칠 수 있어요" : nil,
                                          requested.contains(cell) ? "주문에 필요한 재료" : nil,
                                          guide.source == position ? "추천 칸" : guide.target == position ? "여기에 합치세요" : nil]
                    .compactMap { $0 }.joined(separator: ", ")))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityHidden(!inputAllowed || !(firstStep?.permits(position) ?? true))
                .accessibilityFocused(cellFocus, equals: position)
                .accessibilityHint(guidanceHint(at: position)
                                   ?? energyHint(for: cell, isSelected: isSelected, position: position))
                .accessibilityAction {
                    guard revision == store.restoreRevision, canReceiveInput(at: position), store.game.board[position] == cell else { return }
                    activate(position, revision: revision, doubleTouch: false)
                }
                .accessibilityActions {
                    if let step = firstStep {
                        if step.target == position {
                            Button("합쳐서 잠금 해제") {
                                guard canReceiveInput(at: position) else { return }
                                commitGuidedMerge(step, from: step.source, to: position)
                            }
                        }
                    } else {
                        if cell == .ranch, !isSelected {
                            Button("별빛 목장 이동을 위해 선택") {
                                if canReceiveInput(at: position) { store.selected = position }
                            }
                        }
                        if cell == .mill, !isSelected {
                            Button("별가루 제분소 이동을 위해 선택") {
                                if canReceiveInput(at: position) { store.selected = position }
                            }
                        }
                        if isSelected, let result = store.accessibilityDoubleTouchResult(at: position) {
                            Button("변환 결과 \(result.displayName), 에너지 \(DoubleTouchConversion.energyCost)개 사용") {
                                if canReceiveInput(at: position) {
                                    store.convertWithAccessibility(at: position, expected: cell)
                                }
                            }
                        }
                        if case .locked = cell, let source = store.selected, canMerge(from: source, to: position) {
                            Button("합쳐서 잠금 해제") {
                                guard canReceiveInput(at: position), store.selected == source,
                                      canMerge(from: source, to: position) else { return }
                                store.drag(from: source, to: position)
                            }
                        }
                        if let merge = capsuleMergeAction(at: position, cell: cell, revision: revision) {
                            Button("선택한 보너스 캡슐을 이 칸에 합치기", action: merge)
                        }
                        if let select = capsuleSelectionAction(at: position, cell: cell, revision: revision) {
                            Button("합치기용 보너스 캡슐 선택", action: select)
                        }
                        if let source = store.selected, source != position,
                           let labels = Self.moveLabels(store.game.board[source]),
                           cell == .empty || cell.isMovable {
                            Button(cell == .empty ? labels.move : labels.swap) {
                                guard canReceiveInput(at: position), store.selected == source,
                                      store.game.board[position] == cell else { return }
                                store.drag(from: source, to: position)
                            }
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
                    if requested.contains(store.game.board[pos]) {
                        ClayBadge(content: .check(size: grid.artSide * 0.42))
                            .frame(width: grid.artSide, height: grid.artSide, alignment: .topLeading)
                            .position(grid.center(of: pos))
                            .allowsHitTesting(false)
                            .zIndex(2)
                    }
                }
            }
            if !reduced, let source = guide.source {
                ClayGestureGuide(start: grid.center(of: source),
                                 end: guide.target.map { grid.center(of: $0) }, side: grid.artSide,
                                 paused: touch != nil)
                    .id([source, guide.target ?? source]).zIndex(3)
            }
            if inputAllowed, firstStep == nil, dragState == nil,
               let contact = store.processingBubble, store.canStartProcessing(contact) {
                processingBubble(contact, grid: grid)
            }

            if let step = firstStep, demonstration == step, !reduced {
                ClayGestureGuide(start: grid.center(of: step.source),
                                 end: step.target.map { grid.center(of: $0) }, side: grid.artSide,
                                 paused: touch != nil || armedSource != nil)
                    .id(step.source)
                    .opacity(touch == nil && armedSource == nil ? 1 : 0)
                    .zIndex(4)
            }
        }
        .frame(width: grid.size.width, height: grid.size.height)
        .environment(\.connectedConversions, connected)
        .environment(\.isMillUnlocked, store.game.isMillUnlocked)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("station")) } action: { boardFrame = $0 }
        .coordinateSpace(name: "board")
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { boardOrigin = $0 }
        .onChange(of: isTouchActive) { _, active in
            if !active {
                cancelTouch()
                touchCancelled = false
            }
        }
        .onChange(of: firstStep, initial: true) { previous, step in
            if previous != nil, step == nil { cellFocus.wrappedValue = nil }
            demonstration = nil
            if let step, !reduced, demonstratedSteps.insert(step).inserted {
                demonstration = step
            }
        }
        .onChange(of: reduced) { _, reduced in
            if reduced { demonstration = nil }
        }
        .onChange(of: inputGeneration, initial: true) { old, new in
            if old != new { store.hideProcessingBubble() }
            cancelTouch()
            armedSource = nil
            if let firstStep { cellFocus.wrappedValue = firstStep.source }
        }
        .onChange(of: inputAllowed) { _, allowed in
            if !allowed { store.hideProcessingBubble() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            cancelTouch()
            armedSource = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            cancelTouch()
            armedSource = nil
        }
        .onDisappear {
            cancelTouch()
            store.hideProcessingBubble()
            store.resetDoubleTouch()
        }
        .padding(BoardGrid.rim)
        .background { ClayBoardTray() }
    }

    private func processingBubble(_ contact: GameStore.ProcessingContact, grid: BoardGrid) -> some View {
        let center = grid.center(of: contact.position)
        let width: CGFloat = 52
        let height: CGFloat = 50
        let x = min(max(center.x, width / 2), grid.size.width - width / 2)
        let above = center.y - grid.artSide / 2 >= height + 6
        let y = center.y + (above ? -1 : 1) * (grid.artSide / 2 + height / 2 + 6)
        return BoundedButton(actionID: contact, style: ClayPressStyle(depth: 0), isCurrent: {
            canReceiveInput(at: contact.position) && store.processingBubble == contact
                && store.canStartProcessing(contact)
        }, requiresSingleContact: true) {
            store.startPreparedProcessing(contact)
        } label: {
            ProcessingOutputArt(outputID: contact.outputID)
                .frame(width: 57, height: 57)
                .frame(width: width, height: height)
                .contentShape(RoundedRectangle(cornerRadius: 17))
                .background { ClaySurface(radius: 17, tone: .cream, elevation: .low) }
        }
        .accessibilityLabel("\(ProcessingOutputArt.name(contact.outputID)) 가공 시작")
        .overlay(alignment: above ? .bottom : .top) {
            RoundedRectangle(cornerRadius: 1)
                .fill(ToyPlanetSurface.cream)
                .frame(width: 8, height: 8)
                .rotationEffect(.degrees(45))
                .offset(x: min(max(center.x - x, -17), 17), y: above ? 4 : -4)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .position(x: x, y: y)
        .zIndex(7)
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
        .overlay {
            if case .processingMachine(let machine) = piece.cell, !lifted,
               store.game.processingItem(for: machine) != nil
                || store.game.kitchenProcessingOutputID(for: machine) != nil {
                ProcessingMachineActivity(store: store, machine: machine, side: grid.artSide)
            }
        }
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

    private func capsuleSelectionAction(at position: BoardPosition, cell: Cell, revision: Int) -> (() -> Void)? {
        guard case .special(let capsule) = cell, capsule.kind == .capsule,
              store.selected != position, let pieceID = store.pieceID(at: position),
              BoardLayout.allPositions.contains(where: { canMerge(from: position, to: $0) }) else { return nil }
        return {
            guard revision == store.restoreRevision, touch == nil, canReceiveInput(at: position),
                  store.pieceID(at: position) == pieceID, store.game.board[position] == cell,
                  BoardLayout.allPositions.contains(where: { canMerge(from: position, to: $0) }) else { return }
            store.selected = position
        }
    }

    private func capsuleMergeAction(at position: BoardPosition, cell: Cell, revision: Int) -> (() -> Void)? {
        guard case .special(let capsule) = cell, capsule.kind == .capsule,
              let source = store.selected, canMerge(from: source, to: position),
              let sourceID = store.pieceID(at: source), let targetID = store.pieceID(at: position) else { return nil }
        let sourceCell = store.game.board[source]
        let selectionRevision = store.selectionRevision
        return {
            guard revision == store.restoreRevision, touch == nil,
                  canReceiveInput(at: source), canReceiveInput(at: position),
                  store.selected == source, store.selectionRevision == selectionRevision,
                  store.pieceID(at: source) == sourceID, store.pieceID(at: position) == targetID,
                  store.game.board[source] == sourceCell, store.game.board[position] == cell,
                  canMerge(from: source, to: position) else { return }
            if store.drag(from: source, to: position) {
                cellFocus.wrappedValue = position
            }
        }
    }

    /** VoiceOver 이동 액션을 여는 칸 종류. 일반 아이템은 기존 입력을 그대로 둔다 */
    private static func moveLabels(_ cell: Cell) -> (move: String, swap: String)? {
        switch cell {
        case .processingMachine(let machine):
            ("\(machine.displayName)을 이 칸으로 이동", "\(machine.displayName)과 자리 바꾸기")
        case .processed: ("가공품을 이 칸으로 이동", "가공품과 자리 바꾸기")
        case .kitchen: ("주방 재료를 이 칸으로 이동", "주방 재료와 자리 바꾸기")
        case .ranch: ("별빛 목장을 이 칸으로 이동", "별빛 목장과 자리 바꾸기")
        case .mill: ("별가루 제분소를 이 칸으로 이동", "별가루 제분소와 자리 바꾸기")
        default: nil
        }
    }

    private func cellDescription(_ cell: Cell) -> String {
        return switch cell {
        case .empty: "빈 칸"
        case .scrap: "고철"
        case .sealed: "자물쇠, 옆의 잠긴 재료에 합치면 재료가 보여요"
        case .locked(let item): "잠긴 \(item.name), 같은 재료를 이 칸에 합치면 열려요"
        case .item(let item): "\(item.name), \(item.level)단계"
        case .processed(let item): "\(item.displayName), 가공품"
        case .processingMachine(let machine):
            "\(machine.displayName), \(store.processingJob(for: machine, at: store.gameplayTime).status(emptyCount: store.game.board.emptyCount).spoken)"
        case .converted(let item): "\(BoardIngredient.converted(item).displayName), 가공 재료"
        case .kitchen(let item): "\(item.displayName), 주방 재료, 보드에 \(store.game.board.count(of: item))개"
        case .generator(let generator): "\(generator.name), \(generator.level)단계, 생성기"
        case .ranch: "별빛 목장, 1단계, 생성기"
        case .mill: "별가루 제분소, 1단계, 생성기"
        case .special(let source) where source.kind == .starlightLens: source.name
        case .special(let source) where source.kind == .capsule
            && source.cooldownUntil.map({ $0 > store.now }) == true:
            "\(source.name), 남은 \(source.totalRemaining)회, 재사용 대기 중"
        case .special(let source): "\(source.name), 남은 \(source.totalRemaining)회"
        case .energyBox(let box): "에너지 상자, 남은 \(box.remainingDrops)회"
        case .energyPiece(let piece): "에너지 \(piece.amount) 조각"
        }
    }

    private func energyHint(for cell: Cell, isSelected: Bool, position: BoardPosition) -> String {
        switch cell {
        case .processingMachine(let machine):
            store.processingJob(for: machine, at: store.gameplayTime)
                .status(emptyCount: store.game.board.emptyCount).isReady
                ? "활성화하면 완제품을 받아요" : "활성화하면 가공 조작을 열어요"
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
        case .mill where !store.game.isMillUnlocked:
            "빛버섯 정원을 완공하면 생산할 수 있어요. 동작 목록에서 이동용으로 선택할 수 있어요"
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
                guard revision == store.restoreRevision, canReceiveInput(at: position) else { return }
                if touch == nil {
                    guard !touchCancelled else { return }
                    touch = BoardTouch(from: position, cell: store.game.board[position],
                                       piece: store.pieceID(at: position), generation: inputGeneration,
                                       start: value.startLocation)
                }
                guard isCurrentTouch(at: position, start: value.startLocation) else { return }
                if hypot(value.translation.width, value.translation.height) >= 5 { exceededTapDistance = true }
                guard firstStep.map({ $0.target != nil && $0.source == position }) ?? true,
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
                guard revision == store.restoreRevision,
                      isCurrentTouch(at: position, start: value.startLocation) else { return }
                let travelled = exceededTapDistance
                defer { cancelTouch() }
                guard canReceiveInput(at: position) else { return }
                if dragState == nil && !travelled && hypot(value.translation.width, value.translation.height) < 5 {
                    let localBounds = grid.touchBounds(at: position)
                    let bounds = CGRect(origin: global(localBounds.origin), size: localBounds.size)
                    guard !ignoresTap(global(value.startLocation), bounds) else { return }
                    activate(position, revision: revision)
                    return
                }
                guard store.game.board[position].isMovable else { return }
                let target = dropPosition(for: value, from: position, grid: grid)
                if firstStep != nil { armedSource = nil }
                if let target {
                    guard target != position else { return }
                    let center = grid.center(of: target)
                    let offset = CGSize(width: value.location.x - center.x, height: value.location.y - center.y)
                    if let step = firstStep {
                        commitGuidedMerge(step, from: position, to: target, releaseOffset: offset)
                    } else {
                        store.drag(from: position, to: target, releaseOffset: offset)
                    }
                } else if firstStep == nil {
                    onDropOutside(position, global(value.location))
                }
            }
    }

    private func guidanceHint(at position: BoardPosition) -> String? {
        switch firstStep {
        case .produce: return "활성화하면 돌조각을 만들어요. 에너지 1개를 써요."
        case .unlock(let source, _):
            return position == source ? "활성화해서 합칠 돌조각을 선택해요."
                : "선택한 돌조각을 여기서 합치거나 동작 목록에서 잠금을 해제해요."
        case nil: return nil
        }
    }

    private func canReceiveInput(at position: BoardPosition) -> Bool {
        inputAllowed && UIApplication.shared.applicationState == .active
            && isInputCurrent() && (firstStep?.permits(position) ?? true)
    }

    private func isCurrentTouch(at position: BoardPosition, start: CGPoint) -> Bool {
        guard let touch else { return false }
        return touch.matches(position, cell: store.game.board[position], piece: store.pieceID(at: position),
                             generation: inputGeneration, start: start)
    }

    private func activate(_ position: BoardPosition, revision: Int, doubleTouch: Bool = true) {
        guard let step = firstStep else {
            store.tap(position, revision: revision, doubleTouch: doubleTouch)
            return
        }
        switch step {
        case .produce:
            let emptyCount = store.game.board.emptyCount
            store.tap(position, revision: revision, doubleTouch: false)
            if store.game.board.emptyCount < emptyCount, FirstBoardStep.next(in: store.game) == nil {
                onFirstGuideCompleted()
            }
        case .unlock(let source, let target):
            if position == source {
                armedSource = source
                cellFocus.wrappedValue = target
            } else if armedSource == source {
                armedSource = nil
                commitGuidedMerge(step, from: source, to: target)
            }
        }
    }

    private func commitGuidedMerge(_ step: FirstBoardStep, from: BoardPosition, to: BoardPosition,
                                   releaseOffset: CGSize = .zero) {
        guard step.permitsMerge(from: from, to: to), canReceiveInput(at: from),
              canMerge(from: from, to: to) else { return }
        if store.drag(from: from, to: to, releaseOffset: releaseOffset),
           FirstBoardStep.next(in: store.game) == nil {
            onFirstGuideCompleted()
        }
    }

    private func cancelTouch() {
        if touch != nil { touchCancelled = true }
        touch = nil
        exceededTapDistance = false
        clearDrag()
    }

    private func dropPosition(for value: DragGesture.Value, from source: BoardPosition, grid: BoardGrid) -> BoardPosition? {
        if let step = firstStep {
            guard let target = step.target, step.source == source,
                  grid.touchBounds(at: target).contains(value.location) else { return nil }
            return target
        }
        return grid.dropPosition(at: value.location, from: source, translation: value.translation) {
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
        if case .processingMachine(let machine) = store.game.board[position] {
            return store.game.canLoadProcessingIngredient(store.game.board[dragState.from], on: machine)
        }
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
    @State private var sparkling = false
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
                    .overlay { if sparkling { ClayReveal() } }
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
        .onChange(of: cell) { old, new in
            sparkling = false
            if old == .sealed, case .locked = new { sparkling = true }
        }
    }

}

/** 칸 안에 그려지는 내용 (드래그 중 손가락을 따라다니는 것도 이것) */
struct CellContent: View {
    let cell: Cell
    @Environment(\.connectedConversions) private var connectedConversions
    @Environment(\.isMillUnlocked) private var isMillUnlocked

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
                case .processingMachine(let machine):
                    ProcessingMachineArt(machine: machine)
                        .scaleEffect(machine == .mixer ? 1.14 : 1)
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
                    GeneratorView(artName: "base-stardust-mill", level: 1, side: side,
                                  showsEnergyBadge: isMillUnlocked)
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
                            Text("\(source.totalRemaining)")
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
    @Entry var isMillUnlocked: Bool = false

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
    var showsEnergyBadge = true

    var body: some View {
        ItemArt(name: artName)
            .overlay(alignment: .bottomTrailing) {
                if showsEnergyBadge { BoardEnergyBadge(side: side) }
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

struct ProcessingControls: View {
    let store: GameStore
    let machine: ProcessingMachine
    let isCurrent: () -> Bool

    var body: some View {
        if let contact = store.processingContact(for: machine) {
            if store.game.processingItem(for: machine) != nil || store.game.kitchenProcessingOutputID(for: machine) != nil {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    controls(contact, job: store.processingJob(for: machine, at: store.gameplayTime))
                }
            } else {
                controls(contact, job: .idle)
            }
        }
    }

    private func controls(_ contact: GameStore.ProcessingContact, job: ProcessingJob) -> some View {
        let ingredients = store.game.processingIngredients(for: contact.outputID) ?? []
        let prepared = store.game.preparedProcessingIngredients(for: machine)
        // A repeated ingredient occupies the next unused prepared index, in recipe order.
        var unassigned = Array(prepared.indices)
        let slots = ingredients.map { cell -> (Cell, Int?) in
            guard let match = unassigned.firstIndex(where: { prepared[$0] == cell }) else { return (cell, nil) }
            return (cell, unassigned.remove(at: match))
        }
        return HStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                materialRow(slots, contact: contact, idle: job == .idle)
                ScrollView(.horizontal) {
                    materialRow(slots, contact: contact, idle: job == .idle)
                }
                .scrollIndicators(.hidden)
            }
            Rectangle()
                .fill(ToyPlanetSurface.ink.opacity(0.25))
                .frame(width: 1, height: 30)
                .accessibilityHidden(true)
            result(contact, job: job)
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(machine.displayName)
    }

    private func materialRow(_ slots: [(Cell, Int?)], contact: GameStore.ProcessingContact,
                             idle: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(slots.indices, id: \.self) { index in
                let (cell, preparedIndex) = slots[index]
                let isLoaded = preparedIndex != nil
                if idle {
                    BoundedButton(actionID: MaterialContact(recipe: contact, slot: index),
                                  style: ClayPressStyle(depth: 0), isCurrent: {
                        isCurrent() && store.isCurrentProcessingContact(contact)
                    }, requiresSingleContact: true) {
                        if let preparedIndex {
                            store.returnProcessingIngredient(at: preparedIndex, expected: cell, contact: contact)
                        } else {
                            store.loadProcessingIngredient(cell, contact: contact)
                        }
                    } label: {
                        OrderProductArt(cell: cell)
                            .frame(width: 34, height: 34)
                            .opacity(isLoaded ? 1 : 0.42)
                            .frame(width: 44, height: 44, alignment: .leading)
                            .overlay(alignment: .bottomTrailing) {
                                Text(isLoaded ? "−" : "+")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 17, height: 17)
                                    .background((isLoaded ? Color(red: 0.28, green: 0.47, blue: 0.35)
                                                          : Color(red: 0.42, green: 0.31, blue: 0.59)).gradient, in: Circle())
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                    }
                    .disabled(!isLoaded && store.boardCount(of: cell) == 0)
                    .accessibilityLabel(isLoaded ? "\(ingredientName(cell)) 한 개 반환" : "\(ingredientName(cell)) 한 개 투입")
                } else {
                    OrderProductArt(cell: cell)
                        .frame(width: 34, height: 34)
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private struct MaterialContact: Hashable {
        let recipe: GameStore.ProcessingContact
        let slot: Int
    }

    @ViewBuilder
    private func result(_ contact: GameStore.ProcessingContact, job: ProcessingJob) -> some View {
        let status = job.status(emptyCount: store.game.board.emptyCount)
        let canStart = store.canStartProcessing(contact)
        let duration = ProcessedItem(rawValue: contact.outputID) == nil
            ? MergeGame.kitchenProcessingDuration : store.game.processingDuration(for: machine)
        let name = ProcessingOutputArt.name(contact.outputID)
        if canStart || status.isReady {
            BoundedButton(actionID: contact, style: ClayPressStyle(depth: 0), isCurrent: {
                isCurrent() && store.isCurrentProcessingContact(contact)
                    && (status.isReady || store.canStartProcessing(contact))
            }, requiresSingleContact: true) {
                if status.isReady {
                    store.claimPreparedProcessing(contact)
                } else {
                    store.startPreparedProcessing(contact)
                }
            } label: {
                resultLabel(contact.outputID, remaining: status.isReady ? nil : Int(duration), highlighted: true)
            }
            .accessibilityLabel(status.isReady ? "\(name) 받기" : "\(name) 가공 시작")
            .accessibilityValue(status.isReady ? status.spoken : ProcessingPresentation.durationText(duration))
            .contextMenu { if !status.isReady { recipeOptions(contact) } }
        } else if job == .idle {
            if store.game.processingRecipeCandidates(for: machine).count > 1 {
                Menu {
                    recipeOptions(contact)
                } label: {
                    resultLabel(contact.outputID, remaining: Int(duration), highlighted: false)
                }
                .accessibilityLabel("\(name), 제작법 선택")
                .accessibilityValue(ProcessingPresentation.durationText(duration))
            } else {
                resultLabel(contact.outputID, remaining: Int(duration), highlighted: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(name)
                    .accessibilityValue("재료 투입 필요, \(ProcessingPresentation.durationText(duration))")
            }
        } else {
            let remaining: TimeInterval = switch job {
            case .legacy(_, .running(let value)), .kitchen(_, .running(_, let value)): value
            default: 0
            }
            resultLabel(contact.outputID, remaining: max(1, Int(ceil(remaining))),
                        fraction: min(1, max(0, remaining / max(1, duration))), highlighted: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue(status.spoken)
                .contextMenu {
                    Button("가공 취소") {
                        if isCurrent() { store.cancelPreparedProcessing(contact) }
                    }
                }
                .accessibilityAction(named: Text("가공 취소")) {
                    if isCurrent() { store.cancelPreparedProcessing(contact) }
                }
        }
    }

    private func resultLabel(_ outputID: String, remaining: Int?, fraction: Double? = nil,
                             highlighted: Bool) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if let fraction {
                Circle()
                    .strokeBorder(Color(red: 0.78, green: 0.89, blue: 0.80), lineWidth: 2)
                    .overlay {
                        Circle()
                            .trim(from: 0, to: fraction)
                            .stroke(Color(red: 0.36, green: 0.70, blue: 0.53),
                                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 35, height: 35)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .accessibilityHidden(true)
            }
            ProcessingOutputArt(outputID: outputID)
                .frame(width: 37, height: 37)
                .frame(maxWidth: .infinity, maxHeight: .infinity,
                       alignment: remaining == nil ? .center : .top)
            if let remaining {
                HStack(spacing: 2) {
                    Image(systemName: "clock")
                        .font(.system(size: 8, weight: .semibold))
                    Text("\(remaining)초")
                        .font(.jua(11))
                        .monospacedDigit()
                        .fixedSize()
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 1)
                .background(ToyPlanetSurface.cream, in: Capsule())
                .accessibilityHidden(true)
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .frame(width: 52, height: 44)
        .background {
            if highlighted { ClaySurface(radius: 10, tone: .mint, elevation: .low) }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func recipeOptions(_ contact: GameStore.ProcessingContact) -> some View {
        ForEach(store.game.processingRecipeCandidates(for: machine), id: \.self) { outputID in
            Button {
                if isCurrent() { store.chooseProcessingRecipe(outputID, contact: contact) }
            } label: {
                if outputID == contact.outputID {
                    Label(ProcessingOutputArt.name(outputID), systemImage: "checkmark")
                } else {
                    Text(ProcessingOutputArt.name(outputID))
                }
            }
        }
    }

    private func ingredientName(_ cell: Cell) -> String {
        switch cell {
        case .item(let item): item.name
        case .processed(let item): item.displayName
        case .kitchen(let item): item.displayName
        case .converted(let item): BoardIngredient.converted(item).displayName
        default: "재료"
        }
    }
}

private struct ProcessingOutputArt: View {
    let outputID: String

    static func name(_ outputID: String) -> String {
        ProcessedItem(rawValue: outputID)?.displayName
            ?? KitchenCatalog.recipe(forOutputID: outputID)?.outputName ?? outputID
    }

    var body: some View {
        if let cell = Cell(ingredientID: outputID) {
            OrderProductArt(cell: cell)
                .accessibilityHidden(true)
        }
    }
}

private struct ProcessingMachineActivity: View {
    let store: GameStore
    let machine: ProcessingMachine
    let side: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let job = store.processingJob(for: machine, at: store.gameplayTime)
            let ready = job.status(emptyCount: store.game.board.emptyCount).isReady
            if ready || (machine == .mixer && job != .idle) {
                if reduced {
                    indicator(at: context.date, ready: ready, animated: false)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 24)) { frame in
                        indicator(at: frame.date, ready: ready, animated: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func indicator(at timestamp: Date, ready: Bool, animated: Bool) -> some View {
        let time = timestamp.timeIntervalSinceReferenceDate
        if ready {
            ZStack {
                sparkle(size: side * 0.22, opacity: animated ? 0.74 + 0.26 * sin(time * 4) : 1)
                    .offset(x: -side * 0.31, y: -side * 0.29)
                sparkle(size: side * 0.16, opacity: animated ? 0.74 - 0.26 * sin(time * 4) : 0.75)
                    .offset(x: side * 0.31, y: -side * 0.13)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            ZStack {
                ZStack {
                    Capsule().fill(.white.opacity(0.78)).frame(width: side * 0.22, height: side * 0.052)
                    Capsule().fill(.white.opacity(0.74)).frame(width: side * 0.19, height: side * 0.048)
                        .rotationEffect(.degrees(90))
                }
                .rotationEffect(.degrees(animated ? (time * 1.8).truncatingRemainder(dividingBy: 1) * 360 : 28))
                .scaleEffect(x: 1, y: 0.55)
                .frame(width: side * 0.31, height: side * 0.14)
                .clipShape(Ellipse())
                .offset(x: -side * 0.035, y: -side * 0.006)

                if animated {
                    ProcessingMachineArt(machine: .mixer)
                        .scaleEffect(1.14)
                        .frame(width: side, height: side)
                        .mask(alignment: .bottom) {
                            Rectangle().frame(height: side * 0.17)
                        }
                        .offset(x: sin(time * 65) * 0.55)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func sparkle(size: CGFloat, opacity: Double) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Color(red: 1, green: 0.92, blue: 0.55))
            .shadow(color: ToyPlanetSurface.ink.opacity(0.26), radius: 1)
            .opacity(opacity)
    }
}
/// Board and reward-card art. Proportions stay readable at board-cell size.
struct ProcessingMachineArt: View {
    let machine: ProcessingMachine

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Group {
                switch machine {
                case .mixer:
                    ItemArt(name: "greenhouse-blender")
                case .oven:
                    oven(side)
                case .freezer:
                    freezer(side)
                case .pan:
                    pan(side)
                case .counter:
                    counter(side)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private func oven(_ side: CGFloat) -> some View {
        let apricot = Color(red: 0.97, green: 0.63, blue: 0.50)
        return ZStack {
            clay(apricot, width: 0.84, height: 0.72, side: side)
            clay(ToyPlanetSurface.ink.opacity(0.84), width: 0.62, height: 0.37, side: side)
                .offset(y: side * 0.08)
            Capsule().fill(.white.opacity(0.78))
                .frame(width: side * 0.34, height: side * 0.052)
                .offset(y: -side * 0.06)
            HStack(spacing: side * 0.11) {
                Circle().fill(.white.opacity(0.85))
                Circle().fill(.white.opacity(0.85))
            }
            .frame(width: side * 0.29, height: side * 0.082)
            .offset(y: -side * 0.24)
        }
    }

    private func freezer(_ side: CGFloat) -> some View {
        let periwinkle = Color(red: 0.61, green: 0.73, blue: 0.98)
        return ZStack {
            clay(periwinkle, width: 0.66, height: 0.89, side: side)
            clay(Color(red: 0.73, green: 0.89, blue: 0.98), width: 0.54, height: 0.31, side: side)
                .offset(y: -side * 0.24)
            Image(systemName: "snowflake")
                .font(.system(size: side * 0.26, weight: .semibold))
                .foregroundStyle(.white)
                .offset(y: -side * 0.24)
            Capsule().fill(.white.opacity(0.84))
                .frame(width: side * 0.075, height: side * 0.22)
                .offset(x: -side * 0.18, y: side * 0.13)
        }
    }

    private func pan(_ side: CGFloat) -> some View {
        let plum = Color(red: 0.61, green: 0.42, blue: 0.68)
        return ZStack {
            clay(plum, width: 0.39, height: 0.16, side: side)
                .rotationEffect(.degrees(-38))
                .offset(x: side * 0.28, y: -side * 0.16)
            Ellipse()
                .fill(plum.gradient)
                .overlay { Ellipse().strokeBorder(.white.opacity(0.55), lineWidth: side * 0.035) }
                .frame(width: side * 0.67, height: side * 0.54)
                .shadow(color: ToyPlanetSurface.ink.opacity(0.28), radius: 1, y: side * 0.05)
                .offset(x: -side * 0.10, y: side * 0.03)
            Ellipse().fill(ToyPlanetSurface.ink.opacity(0.83).gradient)
                .frame(width: side * 0.52, height: side * 0.36)
                .offset(x: -side * 0.10, y: -side * 0.01)
        }
    }

    private func counter(_ side: CGFloat) -> some View {
        let mint = Color(red: 0.53, green: 0.80, blue: 0.68)
        return ZStack {
            clay(mint, width: 0.72, height: 0.57, side: side)
                .offset(y: side * 0.15)
            clay(mint.opacity(0.9), width: 0.54, height: 0.18, side: side)
                .offset(y: side * 0.13)
            Capsule().fill(.white.opacity(0.86))
                .frame(width: side * 0.22, height: side * 0.048)
                .offset(y: side * 0.13)
            clay(Color(red: 0.99, green: 0.82, blue: 0.60), width: 0.91, height: 0.21, side: side)
                .offset(y: -side * 0.16)
            clay(Color(red: 0.85, green: 0.58, blue: 0.41), width: 0.43, height: 0.12, side: side)
                .offset(x: side * 0.07, y: -side * 0.28)
        }
    }

    private func clay(_ color: Color, width: CGFloat, height: CGFloat, side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(height * 0.36, 0.16) * side)
        return shape.fill(color.gradient)
            .overlay { shape.strokeBorder(.white.opacity(0.60), lineWidth: side * 0.028) }
            .frame(width: side * width, height: side * height)
            .shadow(color: ToyPlanetSurface.ink.opacity(0.24), radius: 1, y: side * 0.045)
    }
}
