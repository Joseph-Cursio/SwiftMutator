#if DEBUG
extension World {
    /// The dependencies of the task that reads them, and of those it starts, in place of the process's; nil outside
    /// `run(_:)`.
    @TaskLocal static var ofThisTask: World?

    /// Runs `work` with these dependencies, which nothing outside it sees, so that tests in one process, each with its
    /// own, can run at once. What `work` starts outside its tasks, as on a GCD queue, reads the process's.
    func run<Result>(_ work: () async throws -> Result) async rethrows -> Result {
        try await Self.$ofThisTask.withValue(self, operation: work)
    }
}
#endif
