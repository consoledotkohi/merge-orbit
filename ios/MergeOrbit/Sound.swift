import AVFoundation
import Foundation

/**
 효과음. 아직 사운드 에셋이 없어서 짧은 소리를 코드로 합성해 미리 만들어 둔다.
 - 무음 스위치를 따르고(.ambient) 다른 앱 음악과 섞인다
 - 합치기 소리는 단계와 콤보만큼 음이 올라간다 (반음 단위, 최대 24단)
 - 메인 스레드는 요청만 넘기고, 오디오 호출(세션, 생성, 준비, 재생)은 전부 전용 직렬 큐에서 한다.
   오디오 서버가 멈춰 재생 호출이 막혀도 UI와 입력은 그대로 돌아가고,
   막힌 동안 들어온 요청은 쌓지 않고 버린다 (나중에 몰아서 터지지 않게)
 */
@MainActor
final class Sound {
    static let shared = Sound()

    enum Effect: CaseIterable, Sendable {
        case pickup, drop, bounceBack, spawn, land, scrap, error, tick, combo, fanfare
    }

    var isEnabled = true
    /** 설정의 효과음 크기 (0이면 끔) */
    var volume: Float = Settings.effectsVolume
    private var preparing = false
    private let worker = SoundWorker()

    private init() {}

    /** 앱 시작 때 한 번. 합성과 플레이어 준비는 오디오 큐에서 */
    func prepare() {
        guard !preparing else { return }
        preparing = true
        worker.prepare()
    }

    func play(_ effect: Effect, volume: Float = 1) {
        guard isEnabled, self.volume > 0 else { return }
        worker.play(.effect(effect), volume: volume * self.volume)
    }

    /** 합치기: step = 단계 + 콤보 */
    func merge(step: Int) {
        guard isEnabled, volume > 0 else { return }
        worker.play(.merge(min(max(step, 0), 23)), volume: volume)
    }
}

enum SoundKey: Hashable, Sendable {
    case effect(Sound.Effect)
    case merge(Int)
}

/**
 오디오 전용 직렬 큐. players/cursor는 이 큐에서만 만지고,
 메인 스레드와 공유하는 상태(ready, inFlight, mutedUntil)는 lock으로 보호한다.
 */
final class SoundWorker: @unchecked Sendable {
    /** 재생 요청이 이보다 늦게 큐에서 처리되면 버린다 (늦은 효과음 방지) */
    static let staleAfter: TimeInterval = 0.15
    /** play() 한 번이 이보다 오래 걸리면 오디오가 아픈 것으로 보고 잠시 끈다 */
    static let slowCall: TimeInterval = 0.25
    static let muteAfterSlowCall: TimeInterval = 30
    /** 동시에 큐에 걸려 있을 수 있는 요청 수. 넘치면 버림 */
    static let maxInFlight = 2

    private let queue = DispatchQueue(label: "com.mergeorbit.sound", qos: .userInitiated)
    private let lock = NSLock()

    // lock 보호
    private var ready = false
    private var inFlight = 0
    private var mutedUntil = Date.distantPast

    // queue 전용
    private var players: [SoundKey: [AVAudioPlayer]] = [:]
    private var cursor: [SoundKey: Int] = [:]

    func prepare() {
        queue.async { [self] in
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            for effect in Sound.Effect.allCases {
                install(.effect(effect), data: Synth.wav(for: effect), copies: effect == .tick ? 3 : 2)
            }
            for step in 0..<24 {
                install(.merge(step), data: Synth.mergeWAV(step: step), copies: 3)
            }
            lock.withLock { ready = true }
        }
    }

    /** 메인 스레드에서 호출. 막히지 않고 즉시 돌아온다 */
    func play(_ key: SoundKey, volume: Float) {
        let issued = Date()
        let accepted = lock.withLock { () -> Bool in
            guard ready, inFlight < Self.maxInFlight, issued >= mutedUntil else { return false }
            inFlight += 1
            return true
        }
        guard accepted else { return }

        queue.async { [self] in
            defer { lock.withLock { inFlight -= 1 } }
            guard Date().timeIntervalSince(issued) <= Self.staleAfter,
                  let pool = players[key], !pool.isEmpty else { return }
            let index = cursor[key, default: 0]
            cursor[key] = (index + 1) % pool.count
            let player = pool[index]

            let start = Date()
            player.volume = volume * 0.8
            player.currentTime = 0
            player.play()
            if Date().timeIntervalSince(start) > Self.slowCall {
                let until = Date().addingTimeInterval(Self.muteAfterSlowCall)
                lock.withLock { mutedUntil = until }
            }
        }
    }

    private func install(_ key: SoundKey, data: Data, copies: Int) {
        players[key] = (0..<copies).compactMap { _ in
            let player = try? AVAudioPlayer(data: data)
            player?.prepareToPlay()
            return player
        }
    }
}

/** 효과음 합성 (스레드와 무관한 순수 계산) */
private enum Synth {
    // MARK: 합성

    static let rate = 44_100.0

    /** seconds 길이의 16비트 모노 WAV를 만들고 샘플마다 render(t) 값을 채운다 */
    static func make(_ seconds: Double, _ render: (Double) -> Double) -> Data {
        let count = Int(seconds * rate)
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / rate
            // 끝 5ms는 페이드 아웃해서 딸깍 소리 방지
            let tail = min(1, (seconds - t) / 0.005)
            samples[i] = Int16(max(-1, min(1, render(t) * tail)) * 32_000)
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(count * 2))
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    static func wav(for effect: Sound.Effect) -> Data {
        switch effect {
        case .pickup:
            // 짧고 가벼운 "톡": 위로 살짝 올라가는 사인
            return make(0.07) { t in
                let f = 700 + 900 * t / 0.07
                return sin(2 * .pi * f * t) * exp(-t * 55) * 0.35
            }
        case .drop:
            // 묵직한 "툭": 아래로 떨어지는 저음 + 작은 클릭
            return make(0.12) { t in
                let phase = 2 * .pi * (220 * t - 500 * t * t)
                let click = t < 0.004 ? noise(t) * 0.25 : 0
                return sin(phase) * exp(-t * 32) * 0.55 + click
            }
        case .bounceBack:
            return make(0.10) { t in
                let f = 420 - 1200 * t
                return sin(2 * .pi * f * t) * exp(-t * 40) * 0.25
            }
        case .spawn:
            // "뿅": 빠르게 올라가는 삼각파
            return make(0.16) { t in
                let phase = 2 * .pi * (500 * t + 4000 * t * t)
                return triangle(phase) * exp(-t * 18) * 0.32
            }
        case .land:
            return make(0.06) { t in
                sin(2 * .pi * 330 * t) * exp(-t * 70) * 0.3
            }
        case .scrap:
            // 부서지는 소리: 낮게 깎은 노이즈 + 덜컥거리는 펄스
            var low = 0.0
            return make(0.32) { t in
                low += (noise(t) - low) * 0.18
                let crackle = sin(2 * .pi * 23 * t) > 0.6 ? 1.4 : 1
                return low * exp(-t * 11) * 1.6 * crackle
            }
        case .error:
            // 부드러운 "뚜둥" (경고지만 귀에 거슬리지 않게)
            return make(0.26) { t in
                let f = t < 0.12 ? 260.0 : 196.0
                let local = t < 0.12 ? t : t - 0.12
                return triangle(2 * .pi * f * t) * exp(-local * 22) * 0.3
            }
        case .tick:
            return make(0.035) { t in
                sin(2 * .pi * 1500 * t) * exp(-t * 120) * 0.22
            }
        case .combo:
            // 반짝이는 두 음
            return make(0.22) { t in
                let f = t < 0.07 ? 1318.5 : 1760.0
                let local = t < 0.07 ? t : t - 0.07
                return sin(2 * .pi * f * t) * exp(-local * 18) * 0.22
            }
        case .fanfare:
            // 높은 단계: 도-미-솔-도 아르페지오 + 반짝임
            let notes = [523.25, 659.25, 783.99, 1046.5]
            return make(0.9) { t in
                var sum = 0.0
                for (index, f) in notes.enumerated() {
                    let start = Double(index) * 0.07
                    guard t >= start else { continue }
                    let local = t - start
                    sum += (sin(2 * .pi * f * t) + 0.3 * sin(4 * .pi * f * t)) * exp(-local * 4.5)
                }
                let shimmer = sin(2 * .pi * 3136 * t) * (0.5 + 0.5 * sin(2 * .pi * 18 * t)) * exp(-t * 5)
                return sum * 0.12 + shimmer * 0.05
            }
        }
    }

    /** 합치기 "뽀용": 아래에서 위로 휘는 음 + 2배음 + 반짝이는 꼬리 */
    static func mergeWAV(step: Int) -> Data {
        let base = 392.0 * pow(2, Double(step) / 12)
        return make(0.34) { t in
            let bend = 0.75 + 0.25 * min(1, t / 0.06)
            let phase = 2 * .pi * base * bend * t
            let body = (sin(phase) + 0.35 * sin(2 * phase) + 0.12 * sin(3 * phase)) * exp(-t * 12)
            let sparkle = sin(2 * .pi * base * 4 * t) * exp(-max(0, t - 0.03) * 16) * (t > 0.03 ? 0.18 : 0)
            let attack = min(1, t / 0.004)
            return (body * 0.38 + sparkle) * attack
        }
    }

    static func triangle(_ phase: Double) -> Double {
        let x = phase / (2 * .pi)
        return 4 * abs(x - (x + 0.5).rounded(.down)) - 1
    }

    /** 결정적인 노이즈 (같은 t면 같은 값) */
    static func noise(_ t: Double) -> Double {
        let x = sin(t * 12_9898.233) * 43_758.5453
        return (x - x.rounded(.down)) * 2 - 1
    }
}
