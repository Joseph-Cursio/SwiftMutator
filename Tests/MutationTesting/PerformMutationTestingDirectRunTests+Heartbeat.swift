@testable import muterCore
import XCTest

/// The line that names the direct test run once it has run a minute.
extension PerformMutationTestingDirectRunTests {
    // Named once nothing has printed for a while, as the baseline is: only `buildTimeout` limits it.
    func test_aDirectTestRunThatRunsAMinute_isNamed() async throws {
        ioDelegate.testRunsWithoutBuilding = [
            (.passed, "✔ Test run with 12 tests in 3 suites passed after 0.4 seconds."),
        ]
        let clock = Locked<UInt64>(0)
        current.instant = { DispatchTime(uptimeNanoseconds: 1 + clock.value * 1_000_000_000) }
        current.sleep = { _ in try await Task.sleep(nanoseconds: 1_000_000) }
        let sent = Locked<[StillTesting]>([])
        let observer = runEvents.observe(.stillTesting) { event in
            (event.object as? StillTesting).map { still in sent.change { $0.append(still) } }
        }
        defer { observer.cancel() }
        ioDelegate.whileRunningTestsWithoutBuilding = {
            clock.change { $0 += 75 }
            let deadline = Date().addingTimeInterval(5)
            while sent.value.isEmpty, Date() < deadline {
                usleep(1_000)
            }
        }

        _ = try await sut.run(with: state)

        XCTAssertEqual(sent.value.first, StillTesting(
            runs: [.init(worker: 0, place: "the direct test run", seconds: 75)], workers: 1
        ))
    }
}
