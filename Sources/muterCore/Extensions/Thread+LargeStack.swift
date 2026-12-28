import Foundation

extension Thread {
    /// The bytes of stack `withALargeStack` gives: room for tens of thousands of mutants in one list, where swiftc
    /// itself stops somewhere between 4,000 and 8,000. Only what is used of it takes memory.
    private static let largeStackSize = 64 << 20

    /// Runs `work` on a thread of its own, with a stack of `largeStackSize` bytes, for code that recurses once per
    /// level of a syntax tree that can be very deep. The threads Swift concurrency runs tasks on have stacks of about
    /// 512 KiB, and running out of one ends the whole run with a bus error. `work` and what it returns cross to that
    /// thread and back, so they are Sendable. A deep tree it returned would be freed on a task's thread, so it mustn't.
    static func withALargeStack<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        #if DEBUG
        // A test's dependencies are its task's, which another thread doesn't have.
        let world = World.ofThisTask
        let run = { @Sendable in World.$ofThisTask.withValue(world, operation: work) }
        #else
        let run = work
        #endif
        return await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: run())
            }
            thread.stackSize = largeStackSize
            thread.start()
        }
    }
}
