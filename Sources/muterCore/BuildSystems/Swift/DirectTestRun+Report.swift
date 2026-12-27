import Foundation

/// The report that each Swift Testing run writes, which it finishes only once all its tests have ended. Code that calls
/// `exit(0)` ends a test process with a status of 0, which reads as a pass, and the log doesn't always show it: a
/// process can end before its run starts, as while Swift Testing works out a test's arguments. And a mutant that leaves
/// standard error redirected hides the end of a run whose tests all passed. The report shows both for what they are.
extension DirectTestRun {
    /// The line that the script prints after a Swift Testing run that exited with 0 without finishing its report.
    static let noReportNotice = "[SwiftMutator] A test process exited with a status of 0 without finishing its Swift "
        + "Testing report, as when code calls exit(0)."

    /// Whether each Swift Testing run is asked for a report: not when the test command asks for one itself, as a run
    /// writes only one.
    var asksForAReport: Bool {
        !arguments.contains { Self.isOption($0, "--xunit-output") }
    }

    /// The report of a Swift Testing run in `folder`, beside it: each run there writes the same file.
    static func report(forWorkerIn folder: URL) -> URL {
        MutatedProjectNames.activationFolder(of: folder).appendingPathComponent("swift-testing.xml")
    }

    /// This run with its Swift Testing runs judged by their reports, if `log`, that of a passing run with no mutant on,
    /// shows that each finished its own. Where one didn't, as when its folder can't be written to, or the project's own
    /// tests end their process, every mutant would seem killed.
    func checkingReports(ifFinishedIn log: String) -> Self {
        var copy = self
        copy.checksReports = asksForAReport && !log.contains(Self.noReportNotice)
        return copy
    }

    /// How many Swift Testing runs this starts, if they are judged by their reports; else nil.
    var checkedSwiftTestingRuns: Int? { checksReports ? bundles.count : nil }

    /// `run`, the lines that start a Swift Testing run in `folder` given `"$@"` and leave its status in `status`, after
    /// those that empty the report and ask for it, and before those that say so when the run exited with 0 without
    /// finishing it. Swift Testing runs no test if it can't open its report, so it's asked for only if it can be
    /// written. The tag looked for ends the report. A test's own text can't hold it, as XML escapes its `<`.
    func checkingReport(of run: String, in folder: URL) -> String {
        guard asksForAReport else { return run }
        let report = Logger.shellQuoted(Self.report(forWorkerIn: folder).path)
        return """
            if true 2>/dev/null >\(report); then set -- --xunit-output \(report); else set --; fi
            \(run)
            if [ $status -eq 0 ] && ! grep -q '</testsuites>' \(report) 2>/dev/null; then
              printf '%s\\n' '' \(Logger.shellQuoted(Self.noReportNotice)) >&2
            fi
            """
    }
}
