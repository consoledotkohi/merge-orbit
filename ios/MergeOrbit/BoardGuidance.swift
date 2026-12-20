import Foundation
import MergeOrbitCore

/// 화면 안내는 보드와 주문을 읽기만 한다. 납품과 합치기는 기존 코어에서 다시 판정한다.
struct BoardGuidance {
    var message: String?
    var source: BoardPosition?
    var target: BoardPosition?
    var village = false

    static func next(_ game: MergeGame, now: Date) -> Self {
        let board = game.board
        let full = board.emptyCount == 0
        guard game.guidesGate || game.guidesGreenhouse || full else { return Self() }
        let orders = game.station.displayOrders
        let ready = orders.first { $0.isReady(on: board) }
        if game.guidesGate, let gate = game.buildings.first, game.canBuild(gate) {
            return Self(message: "마을에서 도킹 게이트를 완성해요. 금화 18개가 필요해요.", village: true)
        }
        if game.guidesGreenhouse, let greenhouse = game.buildings.first(where: { $0.id == 12 }),
           game.canBuild(greenhouse) {
            return Self(message: "마을에서 온실을 업그레이드해요.", village: true)
        }
        if full { return space(game, now: now) }
        if game.guidesGreenhouse, let cost = game.buildings.first(where: { $0.id == 12 })?.cost {
            let missing = max(0, cost - game.station.credits)
            let next = ready.map { "\($0.guestName)의 체크를 눌러요." } ?? "주문 그림을 눌러 제작법을 봐요."
            return Self(message: "온실까지 금화 \(missing)개! " + next)
        }
        if let ready { return Self(message: "\(ready.guestName)의 체크를 눌러 납품해요.") }
        let positions = BoardLayout.allPositions
        let ore = Item(chain: .miner, level: 2)
        let rock = Item(chain: .miner, level: 1)
        let needsPlate = orders.contains { $0.id == 2 }
        if needsPlate, !orders.contains(where: { $0.id == 1 }), let pair = pair(on: board, material: ore) { return pair }
        if needsPlate || orders.contains(where: { $0.id == 1 }) {
            if let pair = pair(on: board, material: rock) { return pair }
            if let miner = positions.first(where: {
                if case .generator(let g) = board[$0] { return g.chain == .miner }
                return false
            }) {
                let text = board.count(of: rock) == 0 ? "소행성 채굴기를 눌러 돌조각을 꺼내요. 에너지 1개를 써요." : "채굴기를 한 번 더 눌러 돌조각을 모아요."
                return Self(message: text, source: miner)
            }
        }
        return Self(message: "주문 그림을 눌러 필요한 재료와 제작법을 확인해요.")
    }

    private static func pair(on board: Board, material: Item) -> Self? {
        let positions = BoardLayout.allPositions
        guard let from = positions.first(where: { board[$0] == .item(material) }) else { return nil }
        let locked = positions.first { board[$0] == .locked(material) }
        guard let to = locked ?? positions.first(where: { $0 != from && board[$0] == .item(material) }),
              let result = MergeGame.merge(board[from], board[to]), case .item(let next) = result else { return nil }
        let text = locked != nil
            ? "\(material.name)을 잠긴 \(material.name) 위로 끌어요. 옆 자물쇠에 재료가 나타나요."
            : "\(material.name) 두 개를 합쳐 \(next.name)을 만들어요."
        return Self(message: text, source: from, target: to)
    }

    static func space(_ game: MergeGame, now: Date) -> Self {
        let board = game.board
        let orders = game.station.displayOrders
        if let order = orders.first(where: { $0.isReady(on: board) }) {
            return Self(message: "\(order.guestName)에게 납품해 빈칸을 만들어요.")
        }
        let positions = BoardLayout.allPositions
        let movable = positions.filter { board[$0].isMovable }
        for from in movable {
            if let to = positions.first(where: { $0 != from && MergeGame.merge(board[from], board[$0]) != nil }) {
                return Self(message: "표시된 두 재료를 합쳐 빈칸을 만들어요.", source: from, target: to)
            }
        }
        if game.storage.count < game.storageCapacity,
           let item = movable.first(where: { if case .item = board[$0] { return true }; return false }) {
            return Self(message: "표시된 아이템을 창고로 끌어 옮겨요.", source: item)
        }
        if let order = orders.first(where: { game.orderReplacementCost(id: $0.id, now: now) == 0 }) {
            return Self(message: "\(order.guestName)의 주문을 무료로 교체할 수 있어요.")
        }
        let needed = Set(orders.flatMap(\.requiredCells))
        if let item = movable.first(where: { !needed.contains(board[$0]) && MergeGame.salePrice(for: board[$0]) != nil }) {
            return Self(message: "표시된 아이템을 선택하면 판매할 수 있어요.", source: item)
        }
        return Self(message: "보드가 꽉 찼어요. 창고와 주문을 확인해요.")
    }
}
