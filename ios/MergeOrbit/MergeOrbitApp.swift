import SwiftUI

@main
struct MergeOrbitApp: App {
    // Sheets and covers establish a new Dynamic Type environment.
    static let gameTextSize: DynamicTypeSize = .large

    var body: some Scene {
        WindowGroup {
            MergeOrbitRoot()
        }
    }
}

struct MergeOrbitRoot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Settings.musicKey) private var musicVolume = 0.7
    @State private var store: GameStore?

    private var musicRequest: MusicPlayer.Request {
        let track = store.flatMap {
            MusicTrack(chapter: $0.game.chapter, location: $0.playLocation)
        }
        return MusicPlayer.Request(
            track: track, volume: Float(musicVolume),
            isActive: scenePhase == .active, isBackgrounded: scenePhase == .background
        )
    }

    var body: some View {
        ZStack {
            if let store {
                MergeScreen(store: store)
                    .transition(.identity)
            } else {
                LoadingScreen()
                    .transition(.opacity)
                    .zIndex(1)
                    .allowsHitTesting(false)
                    .task {
                        #if DEBUG
                        // 스크린샷용: xcrun simctl launch ... -screen loading
                        if UserDefaults.standard.string(forKey: "screen") == "loading" { return }
                        #endif
                        guard store == nil else { return }
                        // 로딩 화면의 작업에서 저장을 읽고, 화면 생명주기 동안 같은 스토어를 사용한다.
                        let loadedStore = GameStore()
                        let cloud = CloudSaveModel.shared
                        cloud.attachLocalSave(loaded: loadedStore.cloudLoadedSave,
                                              latest: loadedStore.cloudSavedProgress)
                        loadedStore.cloudSaveDidChange = { cloud.localSaveDidChange($0) }
                        let restoresVillage = loadedStore.playLocation == .village
                        withAnimation(reduceMotion || restoresVillage ? nil : .easeOut(duration: 0.2)) {
                            store = loadedStore
                        }
                    }
            }
        }
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase, initial: true) { _, phase in
            CloudSaveModel.shared.setActive(phase == .active)
        }
        .onChange(of: musicRequest, initial: true) { _, request in
            MusicPlayer.shared.update(request)
        }
    }
}
