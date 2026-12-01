@testable import muterCore
import XCTest

/// The line that names the workers' runs with no mutant on once they have run a minute.
extension PerformMutationTestingXcodeWorkersTests {
    // They run at once, each named by the worker its log and an abort name it by.
    func test_runsWithNoMutantOnThatRunAMinute_areNamedByTheirWorkers() async throws {
        ioDelegate.testSuiteOutcomes = [.passed] + Array(repeating: .failed, count: 4)
        let clock = Locked<UInt64>(0)
        current.instant = { DispatchTime(uptimeNanoseconds: 1 + clock.value * 1_000_000_000) }
        current.sleep = { _ in try await Task.sleep(nanoseconds: 1_000_000) }
        let sent = Locked<[StillTesting]>([])
        whenSent(.stillTesting) { event in
            (event.object as? StillTesting).map { still in sent.change { $0.append(still) } }
        }
        let arrived = Locked(0)
        ioDelegate.whileRunningTestsWithoutBuilding = {
            // The two check runs, not the timed test run after them.
            let number = arrived.change { $0 += 1; return $0 }
            guard number <= 2 else { return }
            if number == 2 { clock.change { $0 += 75 } }
            let deadline = Date().addingTimeInterval(5)
            while sent.value.isEmpty, Date() < deadline {
                usleep(1_000)
            }
        }

        _ = try await sut.run(with: state)

        XCTAssertEqual(sent.value.first, StillTesting(
            runs: [
                .init(worker: 0, place: "worker 0's run with no mutant on", seconds: 75),
                .init(worker: 1, place: "worker 1's run with no mutant on", seconds: 75),
            ],
            workers: 1
        ))
    }
}
