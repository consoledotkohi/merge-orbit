import Foundation

/// 더블 터치 변환 요청. 호출자가 `MergeGame.doubleTouch(at:expected:now:)`에 그대로 넘긴다.
public struct DoubleTouchRequest: Equatable, Sendable {
    public let position: BoardPosition
    /// 첫 탭 때 본 원본 칸. `doubleTouch`의 `expected`로 쓴다.
    public let expected: Cell
    public let result: ConvertedIngredient
}

/**
 보드 칸의 두 번째 탭을 더블 터치로 판정하는 일회성 상태.

 - 첫 탭은 기존 `GameStore.tap` 선택 동작을 그대로 두고 지연시키지 않는다. 이 타입은 첫 탭 기록만 한다.
 - 같은 칸·같은 원본·선택 유지·`window` 이내의 두 번째 탭만 요청을 돌려주고, 요청 직후 기록을 비운다.
 - 시간은 단조 시계 초(`ProcessInfo.systemUptime` 등)를 호출자가 주입한다. 에너지·보드·저장은 건드리지 않는다.
 - 대상 판정은 `Cell.doubleTouchResult`만 쓴다. 가공 결과물과 비대상 칸은 기록하지 않는다.
 */
public struct DoubleTouchInput: Sendable {
    public static let window: TimeInterval = 0.35

    private struct Pending: Sendable {
        let position: BoardPosition
        let cell: Cell
        let time: TimeInterval
    }

    private var pending: Pending?

    public init() {}

    public var hasPendingTap: Bool { pending != nil }

    /**
     보드 칸 탭 하나를 넣는다.
     - Parameters:
       - cell: 이 탭이 가리킨 지금 칸 내용.
       - wasSelected: 이 탭을 처리하기 전에 이 칸이 선택돼 있었는지. 첫 탭에서 선택된 상태가 유지돼야 한다.
       - time: 단조 시계 초.
     */
    public mutating func tap(
        at position: BoardPosition, cell: Cell, wasSelected: Bool, time: TimeInterval
    ) -> DoubleTouchRequest? {
        guard time.isFinite else {
            pending = nil
            return nil
        }
        if let first = pending {
            // 같은 시각 중복 이벤트는 두 번째 탭으로 세지 않고 첫 탭을 유지한다.
            if time == first.time, first.position == position, first.cell == cell { return nil }
            // 뺄셈 오차로 경계가 거절되지 않도록 마감 시각과 직접 비교한다.
            if time > first.time, time <= first.time + Self.window,
               first.position == position, first.cell == cell, wasSelected,
               let result = cell.doubleTouchResult {
                pending = nil
                return DoubleTouchRequest(position: position, expected: cell, result: result)
            }
        }
        // 시간 역행·시간 초과·위치/원본/선택 변경이면 이 탭이 새 첫 탭이다.
        pending = cell.doubleTouchResult == nil ? nil : Pending(position: position, cell: cell, time: time)
        return nil
    }

    /// 드래그 시작, 화면 이탈, 보드 변경 등 연속 탭이 끊길 때 부른다.
    public mutating func reset() {
        pending = nil
    }
}
