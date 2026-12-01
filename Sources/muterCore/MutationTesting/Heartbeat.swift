import Foundation

/// The mutants under way once none has finished for a while (`Heartbeat`).
struct StillTesting: Equatable, Sendable {
    struct Run: Equatable, Sendable {
        /// From 0.
        let worker: Int
        /// "Sources/Foo/Rules.swift:42:17".
        let place: String
        /// How long it has run.
        let seconds: TimeInterval
    }

    /// By worker.
    let runs: [Run]
    /// How many workers test the mutants.
    let workers: Int
}

/// The mutants under way, by worker, and when one last finished, for the line that says the run is still testing once
/// none has finished for `interval`: off a terminal nothing else prints between mutants, so a hung run would look the
/// same as a slow one. The test runs and the build before the mutants' have one each too (`naming(_:sending:sleep:
/// instant:during:)`): nothing prints during them either, and only `buildTimeout` limits them. Runs start and finish on
/// whichever threads test them, and the clock is read on another.
final class Heartbeat: @unchecked Sendable { // `workers`, `running` and `quietSince` are behind `lock`
    /// How long no mutant finishes before the line, and between lines while none does.
    static let interval: TimeInterval = 60
    /// What the line calls the runs before the mutants', as a stopped run's `stopped` line does.
    static let coverageRun = "the coverage run"
    static let buildForTesting = "the build for testing"
    static let baselineRun = "the baseline run"
    static let directTestRun = "the direct test run"
    static let timedTestRun = "the timed test run"

    /// Worker clone `worker`'s baseline run, numbered as its log and an abort name it.
    static func workerBaselineRun(_ worker: Int) -> String {
        "worker \(worker)'s baseline run"
    }

    /// xcodebuild worker `worker`'s run with no mutant on, numbered as its log and an abort name it.
    static func workerCheckRun(_ worker: Int) -> String {
        "worker \(worker)'s run with no mutant on"
    }

    private let lock = NSLock()
    /// How many workers test the mutants, which the line names only if there are more than one.
    private var workers = 1
    private var running: [Int: (place: String, since: DispatchTime)] = [:]
    /// When a mutant last finished, or the last line was due; at first, when the mutants started.
    private var quietSince = DispatchTime(uptimeNanoseconds: 0)

    /// The mutants start at `time`, on `workers` workers, none yet under way.
    func begin(workers: Int, at time: DispatchTime) {
        lock.withLock {
            self.workers = workers
            running = [:]
            quietSince = time
        }
    }

    /// A single run, `place`, such as "the baseline run", starts at `time`, on one worker: what the line names during a
    /// test run that isn't a mutant's.
    func beginAlone(_ place: String, at time: DispatchTime) {
        beginTogether([place], at: time)
    }

    /// Runs that start together at `time`, `places`, by worker. Each names its worker itself, as "worker 2's baseline
    /// run" does, numbered as its log is, so the line adds no worker's number.
    func beginTogether(_ places: [String], at time: DispatchTime) {
        begin(workers: 1, at: time)
        for (worker, place) in places.enumerated() {
            started(place, on: worker, at: time)
        }
    }

    /// `worker`'s run ended without printing anything, as a worker clone's baseline does, so the line for the runs
    /// still under way isn't put off, as a mutant's finish puts it off (`finished(on:at:)`).
    func ended(on worker: Int) {
        lock.withLock { running[worker] = nil }
    }

    /// Nothing is under way any more, so no line is due: a beat whose wait has already ended sends nothing.
    func endAll() {
        lock.withLock { running = [:] }
    }

    /// `worker` started testing the mutant at `place`, "Sources/Foo/Rules.swift:42:17", at `time`.
    func started(_ place: String, on worker: Int, at time: DispatchTime) {
        lock.withLock { running[worker] = (place, time) }
    }

    /// `worker`'s mutant finished at `time`.
    func finished(on worker: Int, at time: DispatchTime) {
        lock.withLock {
            running[worker] = nil
            quietSince = time
        }
    }

    /// The seconds from `time` until the next line is due, if no mutant finishes meanwhile.
    func secondsUntilDue(at time: DispatchTime) -> TimeInterval {
        lock.withLock { max(Self.interval - Self.seconds(from: quietSince, to: time), 0) }
    }

    /// The mutants under way at `time`, by worker, if a line is due; the next is then due `interval` later. None if
    /// none is under way, as between one mutant's end and the next one's start.
    func due(at time: DispatchTime) -> StillTesting? {
        lock.withLock {
            guard Self.seconds(from: quietSince, to: time) >= Self.interval else { return nil }
            quietSince = time
            guard !running.isEmpty else { return nil }
            return StillTesting(
                runs: running.sorted { $0.key < $1.key }.map { worker, run in
                    StillTesting.Run(worker: worker, place: run.place, seconds: Self.seconds(from: run.since, to: time))
                },
                workers: workers
            )
        }
    }

    /// Sends the runs under way, as `events`' `stillTesting`, whenever `due(at:)` says one is due, until the task is
    /// cancelled. It reads the clock, `instant`, only once a wait ends, the first a whole interval, so it never moves a
    /// test's scripted clock on. `sleep`'s wait ends once the task is cancelled.
    func beat(sending events: RunEvents, sleep: @escaping Sleep, instant: @escaping Instant) -> Task<Void, Never> {
        Task { [self] in
            var wait = Self.interval
            while (try? await sleep(Suspensions.nanoseconds(wait))) != nil {
                let time = instant()
                if let still = due(at: time) {
                    events.send(.stillTesting(still))
                }
                wait = secondsUntilDue(at: time)
            }
        }
    }

    /// What `work` returns, while a heartbeat of its own names the runs `places`, by worker (`beginTogether(_:at:)`),
    /// once nothing has printed for a while. `work` is given it, to say when each run ends (`ended(on:)`). It stops as
    /// `work` returns.
    static func naming<Result>(
        _ places: [String],
        sending events: RunEvents,
        sleep: @escaping Sleep,
        instant: @escaping Instant,
        during work: (Heartbeat) async -> Result
    ) async -> Result {
        let heartbeat = Heartbeat()
        heartbeat.beginTogether(places, at: instant())
        let beating = heartbeat.beat(sending: events, sleep: sleep, instant: instant)
        defer {
            heartbeat.endAll()
            beating.cancel()
        }
        return await work(heartbeat)
    }

    /// None if `end` is the earlier.
    private static func seconds(from start: DispatchTime, to end: DispatchTime) -> TimeInterval {
        guard end >= start else { return 0 }
        return Double(end.uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000
    }
}
