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

    private let queue = DispatchQueue(label: "com.mergeorbit.music", qos: .userInitiated)
    private var interruptionObserver: NSObjectProtocol?

    // Queue-confined playback state.
    private var request = Request(track: nil, volume: 0, isActive: false, isBackgrounded: false)
    private var interrupted = false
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
            case .began: self?.setInterrupted(true)
            case .ended:
                let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                self?.setInterrupted(!options.contains(.shouldResume))
            @unknown default: break
            }
        }
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
    }

    func update(_ request: Request) {
        queue.async { [self] in
            guard self.request != request else { return }
            // An interruption may never deliver an end notice across backgrounding.
            if request.isBackgrounded && !self.request.isBackgrounded { interrupted = false }
            self.request = request
            reconcile()
        }
    }

    private func setInterrupted(_ value: Bool) {
        queue.async { [self] in
            interrupted = value
            reconcile()
        }
    }

    private func reconcile() {
        guard let track = request.track, request.volume.isFinite, request.volume > 0 else {
            unload()
            return
        }
        if loadedTrack != track { unload() }
        guard request.isActive, !interrupted else {
            player?.pause()
            return
        }

        let volume = min(request.volume, 1)
        if let player, player.isPlaying {
            player.volume = volume
            return
        }

        guard let url = track.url() else { return }
        let session = AVAudioSession.sharedInstance()
        guard !session.isOtherAudioPlaying,
              let nextPlayer = player ?? (try? AVAudioPlayer(contentsOf: url)) else { return }
        do {
            // Ambient respects the mute switch and implicitly mixes with other audio.
            if session.category != .ambient { try session.setCategory(.ambient) }
            try session.setActive(true)
        } catch {
            return
        }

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
