import Foundation
@testable import muterCore

/// What a scenario's run prints, which its workers can do at the same time.
final class PrintedLines: @unchecked Sendable { // `kept` is behind `lock`
    private let lock = NSLock()
    private var kept: [String] = []

    /// Each line, without colour codes.
    var lines: [String] { lock.withLock { kept } }

    func append(_ text: String) {
        let added = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { FailedTestLine.withoutColours(String($0)) }
        lock.withLock { kept += added }
    }
}
