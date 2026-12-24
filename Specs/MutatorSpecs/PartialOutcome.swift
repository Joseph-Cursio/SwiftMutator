import Foundation
@testable import muterCore

/// What a run that stopped itself had tested, which it says in an event.
final class PartialOutcome: @unchecked Sendable { // `kept` is behind `lock`
    private let lock = NSLock()
    private var kept: MutationTestOutcome?

    var outcome: MutationTestOutcome? { lock.withLock { kept } }

    func keep(_ outcome: MutationTestOutcome) {
        lock.withLock { kept = outcome }
    }
}
