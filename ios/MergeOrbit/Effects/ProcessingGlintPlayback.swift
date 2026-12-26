enum ProcessingGlintPhase<Job: Hashable>: Equatable {
    case idle
    case running(Job)
    case ready(Job)
}

/// A completion can animate only after the same job was observed running on the visible board.
struct ProcessingGlintPlayback<Job: Hashable> {
    private var runningJob: Job?
    private var lastReadyJob: Job?
    private(set) var playingJob: Job?

    func shouldPlay(_ job: Job) -> Bool {
        runningJob == job || playingJob == job
    }

    mutating func observe(_ phase: ProcessingGlintPhase<Job>, animated: Bool) {
        guard animated else {
            if case .ready(let job) = phase { lastReadyJob = job }
            runningJob = nil
            playingJob = nil
            return
        }
        switch phase {
        case .idle:
            runningJob = nil
            playingJob = nil
        case .running(let job):
            runningJob = lastReadyJob == job ? nil : job
            playingJob = nil
        case .ready(let job):
            if runningJob == job && lastReadyJob != job {
                playingJob = job
            } else if playingJob != job {
                playingJob = nil
            }
            runningJob = nil
            lastReadyJob = job
        }
    }

    mutating func finish(_ job: Job) {
        if playingJob == job { playingJob = nil }
    }
}
