import SwiftUI

@main
struct MergeOrbitApp: App {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLoading = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isLoading {
                    LoadingScreen()
                        .transition(.opacity)
                        .zIndex(1)
                        .task {
                            do {
                                try await Task.sleep(for: .seconds(LoadingScreen.duration))
                            } catch {
                                return
                            }
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                                isLoading = false
                            }
                        }
                } else {
                    MergeScreen()
                        .transition(.identity)
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}
