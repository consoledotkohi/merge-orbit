import SwiftUI

@main
struct MergeOrbitApp: App {
    // Sheets and covers establish a new Dynamic Type environment.
    static let gameTextSize: DynamicTypeSize = .large

    var body: some Scene {
        WindowGroup {
            MergeOrbitRoot()
                .onOpenURL { PlatformLogin.handle($0) }
        }
    }
}

struct MergeOrbitRoot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Settings.musicKey) private var musicVolume = 0.7
    @State private var store: GameStore?
    @State private var choosingStart = false
    @State private var restoring = false
    @State private var updateAlert: SyncIssue?

    private func enter(_ loadedStore: GameStore) {
        let cloud = CloudSaveModel.shared
        cloud.attachLocalSave(loaded: loadedStore.cloudLoadedSave, latest: loadedStore.cloudSavedProgress)
        loadedStore.cloudSaveDidChange = { cloud.localSaveDidChange($0) }
        withAnimation(reduceMotion || loadedStore.playLocation == .village ? nil : .easeOut(duration: 0.2)) {
            store = loadedStore
        }
    }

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
            } else if choosingStart {
                AccountFlowView(store: nil, enter: enter)
                    .safeAreaInset(edge: .top) {
                        if UserDefaults.standard.bool(forKey: GameStore.introSeenKey) {
                            Text("기기 저장 기록이 없어요. 연결한 계정으로 이전 진행을 확인해 주세요.")
                                .font(.subheadline.bold())
                                .multilineTextAlignment(.center)
                                .foregroundStyle(Moonlight.ink)
                                .padding(12)
                                .background(Moonlight.panel, in: RoundedRectangle(cornerRadius: 16))
                                .padding(.horizontal, 16)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
            } else {
                LoadingScreen(restoring: restoring)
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
                        if GameStore.needsStartChoice { choosingStart = true }
                        else {
                            restoring = true
                            await Task.yield()
                            guard !Task.isCancelled, store == nil else { return }
                            enter(GameStore())
                        }
                    }
            }
        }
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .preferredColorScheme(.dark)
        .syncUpdateAlert($updateAlert)
        .onChange(of: CloudSaveModel.shared.updateEvent) {
            let cloud = CloudSaveModel.shared
            if !cloud.settingsOpen && cloud.backupNeedsUpdate { updateAlert = .backup }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            CloudSaveModel.shared.setActive(phase == .active)
        }
        .onChange(of: musicRequest, initial: true) { _, request in
            MusicPlayer.shared.update(request)
        }
    }
}
