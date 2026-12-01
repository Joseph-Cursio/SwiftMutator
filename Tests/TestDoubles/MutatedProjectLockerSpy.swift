import Foundation
@testable import muterCore

/// Takes mutated projects' locks in memory: none is held, so none refuses another.
final class MutatedProjectLockerSpy: MutatedProjectLocking, @unchecked Sendable {
    /// Thrown by `lock` instead of taking the lock.
    var errorToThrow: Error?
    /// The test processes an earlier run left running that each lock says were killed as it was taken.
    var earlierRunsTestProcesses: [Int32] = []
    /// The mutated projects a lock was asked for, in order.
    private(set) var mutatedProjects: [URL] = []
    /// Each lock taken, in order.
    private(set) var locks: [MutatedProjectLock] = []
    private let access = NSLock()
    /// Behind `access`.
    private var testProcessChanges: [String] = []

    func lock(_ mutatedProject: URL) throws -> MutatedProjectLock {
        mutatedProjects.append(mutatedProject)
        if let errorToThrow {
            throw errorToThrow
        }
        let lock = MutatedProjectLock(
            descriptor: -1,
            path: MutatedProjectLock.path(for: mutatedProject),
            earlierRunsTestProcesses: earlierRunsTestProcesses
        )
        locks.append(lock)
        return lock
    }

    /// Each test process recorded, as `started <pid>` or `ended <pid>`, in order. Test runs may record from any thread.
    var testProcesses: [String] {
        access.withLock { testProcessChanges }
    }

    func testProcessStarted(_ process: Int32) {
        access.withLock { testProcessChanges.append("started \(process)") }
    }

    func testProcessEnded(_ process: Int32) {
        access.withLock { testProcessChanges.append("ended \(process)") }
    }
}
