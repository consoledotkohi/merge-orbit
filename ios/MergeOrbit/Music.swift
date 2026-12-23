import AVFoundation
import Foundation

struct MusicTrack: Equatable, Sendable {
    let resourceName: String

    init?(chapter: Int, location: GameStore.PlayLocation) {
        guard (1...7).contains(chapter) else { return nil }
        let arrangement = switch location {
        case .board: "full"
        case .village: "village"
        }
        resourceName = "BGM_ch\(chapter)_\(arrangement)"
    }

    func url(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: resourceName, withExtension: "m4a")
    }
}

// Keep audio server calls off the UI thread, as in SoundWorker.
final class MusicPlayer: @unchecked Sendable {
    struct Request: Equatable, Sendable {
        let track: MusicTrack?
        let volume: Float
        let isActive: Bool
        let isBackgrounded: Bool
    }

    static let shared = MusicPlayer()

    private enum InterruptionState {
        case idle, inProgress, resumeDenied
    }

    private let queue = DispatchQueue(label: "com.mergeorbit.music", qos: .userInitiated)
    private var interruptionObserver: NSObjectProtocol?
    private var secondaryAudioObserver: NSObjectProtocol?

    // Queue-confined playback state.
    private var request = Request(track: nil, volume: 0, isActive: false, isBackgrounded: false)
    private var interruptionState = InterruptionState.idle
    private var secondaryAudioTimer: DispatchSourceTimer?
    private var lastSecondaryAudioHint: Bool?
    private var loadedTrack: MusicTrack?
    private var player: AVAudioPlayer?

    private init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: nil
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            // A delayed suspension notice is covered by scenePhase.
            guard info[AVAudioSessionInterruptionWasSuspendedKey] as? Bool != true else { return }
            switch type {
            case .began: self?.setInterruptionState(.inProgress)
            case .ended:
                let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                self?.setInterruptionState(options.contains(.shouldResume) ? .idle : .resumeDenied)
            @unknown default: break
            }
        }
        secondaryAudioObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: nil
        ) { [weak self] _ in
            self?.queue.async { [weak self] in self?.refreshSecondaryAudioHint() }
        }
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        if let secondaryAudioObserver {
            NotificationCenter.default.removeObserver(secondaryAudioObserver)
        }
        secondaryAudioTimer?.cancel()
    }

    func update(_ request: Request) {
        queue.async { [self] in
            guard self.request != request else { return }
            // An interruption may never deliver an end notice across backgrounding.
            if request.isBackgrounded && !self.request.isBackgrounded && interruptionState == .inProgress {
                interruptionState = .idle
            }
            self.request = request
            reconcile()
        }
    }

    private func setInterruptionState(_ state: InterruptionState) {
        queue.async { [self] in
            interruptionState = state
            reconcile()
        }
    }

    private func refreshSecondaryAudioHint() {
        // Read the latest value for both notification directions and timer ticks.
        guard secondaryAudioTimer != nil,
              lastSecondaryAudioHint != AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint else { return }
        reconcile()
    }

    private func monitorSecondaryAudioHint() {
        guard secondaryAudioTimer == nil else { return }
        // Foreground notifications require an active audio session and may be missed.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(1), repeating: .seconds(1), leeway: .milliseconds(200))
        timer.setEventHandler { [weak self] in self?.refreshSecondaryAudioHint() }
        secondaryAudioTimer = timer
        timer.resume()
    }

    private func stopMonitoringSecondaryAudioHint() {
        secondaryAudioTimer?.cancel()
        secondaryAudioTimer = nil
        lastSecondaryAudioHint = nil
    }

    private func reconcile() {
        guard let track = request.track, request.volume.isFinite, request.volume > 0 else {
            stopMonitoringSecondaryAudioHint()
            unload()
            return
        }
        if loadedTrack != track { unload() }
        guard request.isActive, interruptionState == .idle, let url = track.url() else {
            stopMonitoringSecondaryAudioHint()
            if let player, player.isPlaying { player.pause() }
            return
        }

        let session = AVAudioSession.sharedInstance()
        monitorSecondaryAudioHint()
        let shouldSilence = session.secondaryAudioShouldBeSilencedHint
        lastSecondaryAudioHint = shouldSilence
        guard !shouldSilence else {
            if let player, player.isPlaying { player.pause() }
            return
        }

        let volume = min(request.volume, 1)
        if let player, player.isPlaying {
            player.volume = volume
            return
        }

        guard let nextPlayer = player ?? (try? AVAudioPlayer(contentsOf: url)) else { return }
        do {
            // Ambient respects the mute switch and implicitly mixes with other audio.
            if session.category != .ambient { try session.setCategory(.ambient) }
            try session.setActive(true)
        } catch {
            return
        }

        // External audio can start while session activation is in flight.
        let shouldSilenceAfterActivation = session.secondaryAudioShouldBeSilencedHint
        lastSecondaryAudioHint = shouldSilenceAfterActivation
        guard !shouldSilenceAfterActivation else { return }

        nextPlayer.numberOfLoops = -1
        nextPlayer.volume = volume
        if nextPlayer.play() {
            loadedTrack = track
            player = nextPlayer
        }
    }

    private func unload() {
        player?.stop()
        player = nil
        loadedTrack = nil
    }
}
