@testable import muterCore
import XCTest

/// What the logger says of the test processes an earlier run left running, which taking the lock killed.
final class LoggerEarlierRunsTestProcessesTests: MuterTestCase {
    private let sut = Logger()

    func test_namesEachProcessKilled() {
        sut.earlierRunsTestProcessesKilled([81_234, 81_240])

        XCTAssertEqual(printer.linesPassed, [
            "⚠️ Killed 2 test processes that an earlier run of this project left running (81234, 81240), with every "
                + "process they started. That run ended without stopping its tests, as when it is killed with SIGKILL "
                + "along with its watcher, and they used the machine until now.",
        ])
    }

    func test_oneProcess_isSaidSo() {
        sut.earlierRunsTestProcessesKilled([81_234])

        XCTAssertEqual(printer.linesPassed, [
            "⚠️ Killed 1 test process that an earlier run of this project left running (81234), with every process "
                + "it started. That run ended without stopping its tests, as when it is killed with SIGKILL along with "
                + "its watcher, and it used the machine until now.",
        ])
    }

    // A warning: it may explain an earlier run's slow mutants, so --quiet keeps it.
    func test_withQuiet_itStillPrints() {
        sut.quiet = true

        sut.earlierRunsTestProcessesKilled([81_234])

        XCTAssertEqual(printer.linesPassed.count, 1)
    }
}
