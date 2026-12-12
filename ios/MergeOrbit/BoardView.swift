import SwiftUI
import MergeOrbitCore

/** 메인 보드 화면 (7x9 그리드) */
struct BoardView: View {
    private let spacing: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            let cellSize = (proxy.size.width - spacing * CGFloat(BoardLayout.columns + 1)) / CGFloat(BoardLayout.columns)

            Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                ForEach(0..<BoardLayout.rows, id: \.self) { _ in
                    GridRow {
                        ForEach(0..<BoardLayout.columns, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.08))
                                .frame(width: cellSize, height: cellSize)
                        }
                    }
                }
            }
            .padding(spacing)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(red: 0.05, green: 0.06, blue: 0.14))
    }
}

#Preview {
    BoardView()
}
