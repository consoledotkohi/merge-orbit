import SwiftUI

@main
struct MergeOrbitApp: App {
    // Sheets and covers establish a new Dynamic Type environment.
    static let gameTextSize: DynamicTypeSize = .large

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLoading = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isLoading {
                    LoadingScreen()
                        .transition(.opacity)
                        .zIndex(1)
                        .allowsHitTesting(false)
                        .task {
                            // S0은 첫 프레임에만 보이고, 고정 대기 없이 바로 S1로 넘긴다.
                            // 저장 복원이나 새 게임 준비는 MergeScreen이 GameStore를 만들 때 동기로 끝난다.
                            #if DEBUG
                            // 스크린샷용: xcrun simctl launch ... -screen loading
                            if UserDefaults.standard.string(forKey: "screen") == "loading" { return }
                            #endif
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                                isLoading = false
                            }
                        }
                } else {
                    MergeScreen()
                        .transition(.identity)
                }
            }
            .dynamicTypeSize(Self.gameTextSize)
            .preferredColorScheme(.dark)
        }
    }
}
