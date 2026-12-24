@testable import muterCore
import XCTest

final class WorldTests: XCTestCase {
    // Rainbow's rule for where colour can show, so the progress bar redraws itself only there.
    func test_standardOutIsATerminal_whenItIsATty_andTERMIsSetAndNotDumb() {
        XCTAssertTrue(World.isTerminal(isatty: true, term: "xterm-256color"))
        XCTAssertTrue(World.isTerminal(isatty: true, term: ""))
        XCTAssertFalse(World.isTerminal(isatty: true, term: "dumb"))
        XCTAssertFalse(World.isTerminal(isatty: true, term: "DUMB"))
        XCTAssertFalse(World.isTerminal(isatty: true, term: nil))
        XCTAssertFalse(World.isTerminal(isatty: false, term: "xterm-256color"))
    }

    // The specs' scenarios run at once in one process, so none can replace the process's dependencies.
    func test_aWorldRunByATask_isReadByItAndTheTasksItStarts_andByNothingElse() async {
        let processorCount = current.processorCount
        var world = World()
        world.processorCount = processorCount + 1

        let read = await world.run {
            async let inATask = dependency(\.processorCount)
            return await [current.processorCount, dependency(\.processorCount), inATask]
        }

        XCTAssertEqual(read, Array(repeating: processorCount + 1, count: 3))
        XCTAssertEqual(current.processorCount, processorCount)
        XCTAssertEqual(dependency(\.processorCount), processorCount)
    }

    func test_worldsRunAtOnce_areEachReadOnlyByTheirOwnTask() async {
        let counts = Array(1...20)

        let read = await withTaskGroup(of: (expected: Int, read: Int).self) { group in
            for count in counts {
                group.addTask {
                    var world = World()
                    world.processorCount = count
                    return await world.run {
                        await Task.yield()
                        return (count, dependency(\.processorCount))
                    }
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }

        XCTAssertEqual(read.map(\.read), read.map(\.expected))
        XCTAssertEqual(read.count, counts.count)
    }
}
