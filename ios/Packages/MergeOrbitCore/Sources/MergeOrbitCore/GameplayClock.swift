import Foundation

#if canImport(Darwin)
import Darwin
#endif

/// Projects a calendar date from elapsed time, including while the device sleeps.
public struct GameplayClock {
    private struct Anchor: Codable {
        let wallTime: Date
        let elapsed: TimeInterval
        let bootID: UUID?
    }

    private let anchor: Anchor
    private let elapsedTime: () -> TimeInterval

    public init(localAnchorURL: URL) {
        #if canImport(Darwin)
        self.init(localAnchorURL: localAnchorURL, bootID: Self.bootID, wallTime: .now) {
            Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
        }
        #else
        let clock = ContinuousClock()
        let started = clock.now
        self.init(localAnchorURL: localAnchorURL, bootID: nil, wallTime: .now) {
            let duration = started.duration(to: clock.now).components
            return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
        }
        #endif
    }

    init(localAnchorURL: URL, bootID: UUID?, wallTime: Date, elapsedTime: @escaping () -> TimeInterval) {
        self.elapsedTime = elapsedTime
        let elapsed = elapsedTime()
        if let bootID,
           let data = try? Data(contentsOf: localAnchorURL),
           let saved = try? JSONDecoder().decode(Anchor.self, from: data),
           saved.bootID == bootID,
           saved.elapsed.isFinite, saved.elapsed >= 0, saved.elapsed <= elapsed,
           saved.wallTime.timeIntervalSinceReferenceDate.isFinite {
            anchor = saved
            return
        }
        anchor = Anchor(wallTime: wallTime, elapsed: elapsed, bootID: bootID)
        guard bootID != nil else { return }

        // This checkpoint is local to the boot and has no part in the portable game save.
        do {
            try FileManager.default.createDirectory(at: localAnchorURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(anchor).write(to: localAnchorURL, options: .atomic)
            var localURL = localAnchorURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try localURL.setResourceValues(values)
        } catch {
            // A local checkpoint failure still leaves the in-process clock active.
        }
    }

    public var now: Date {
        anchor.wallTime.addingTimeInterval(max(0, elapsedTime() - anchor.elapsed))
    }

    #if canImport(Darwin)
    private static var bootID: UUID? {
        var buffer = [CChar](repeating: 0, count: 37)
        var size = buffer.count
        guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0,
              size == buffer.count, buffer.last == 0 else { return nil }
        return UUID(uuidString: String(decoding: buffer.dropLast().map(UInt8.init(bitPattern:)), as: UTF8.self))
    }
    #endif
}
