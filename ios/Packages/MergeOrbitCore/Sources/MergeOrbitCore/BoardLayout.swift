/** 보드 칸 좌표 (0부터 시작) */
public struct BoardPosition: Hashable, Codable, Sendable {
    public let column: Int
    public let row: Int

    public init(column: Int, row: Int) {
        self.column = column
        self.row = row
    }
}

/** 보드 크기 */
public enum BoardLayout {
    public static let columns = 7
    public static let rows = 9

    /** 보드의 모든 칸 (위쪽 행부터, 왼쪽에서 오른쪽 순서) */
    public static let allPositions: [BoardPosition] = (0..<rows).flatMap { row in
        (0..<columns).map { BoardPosition(column: $0, row: row) }
    }

    public static func contains(_ position: BoardPosition) -> Bool {
        (0..<columns).contains(position.column) && (0..<rows).contains(position.row)
    }
}
