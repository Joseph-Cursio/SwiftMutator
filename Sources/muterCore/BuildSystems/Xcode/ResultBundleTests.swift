import Foundation

/// What SwiftMutator reads of the tests in a result bundle, as `xcrun xcresulttool get test-results tests` gives them
/// from Xcode 16 on: a tree of test plans, bundles, suites and test cases, each test case's failure messages under it.
/// It tells a crash from a failed test, which xcodebuild's lines with parallel testing don't.
struct ResultBundleTests: Decodable {
    let testNodes: [Node]

    struct Node: Decodable {
        let name: String
        /// `Test Plan`, `Unit test bundle`, `Test Suite`, `Test Case`, `Failure Message`, and others such as
        /// `Arguments` and `Repetition`.
        let nodeType: String
        /// `Passed`, `Failed`, `Skipped` or `Expected Failure`, for a test; none for a failure message.
        let result: String?
        let children: [Self]?

        /// Whether this is the suite where Xcode names a test process that crashed.
        var isSystemFailures: Bool {
            nodeType == "Test Suite" && name == "System Failures"
        }
    }

    /// The tests in `json`, xcresulttool's output, or nil if it can't be read.
    init?(json: Data) {
        guard let tests = try? JSONDecoder().decode(Self.self, from: json) else {
            return nil
        }
        self = tests
    }

    /// Whether a test case failed.
    var hasAFailedTest: Bool {
        Self.nodes(testNodes).contains { $0.node.nodeType == "Test Case" && $0.node.result == "Failed" }
    }

    /// The first test that didn't run to its end, by its name, as xcodebuild's lines give it, and failure message: one
    /// whose message says its test process crashed, `CTests.test_m_crash(): Crash: xctest at static xctest.main()`, or
    /// that it was stopped past its time allowance, `CTests.test_m(): Test exceeded execution time allowance of 1
    /// minute`. Those of the `System Failures` suite come first, where Xcode names a test process that crashed, `xctest
    /// (52159) encountered an error: Crash: xctest`: with parallel testing, xcodebuild can blame a crash in Swift
    /// Testing on another test, as its result bundle does. nil if every test either ran to its end or wasn't run.
    var stoppedTest: String? {
        let stopped = Self.nodes(testNodes).filter { $0.node.nodeType == "Failure Message" && Self.stops($0.node.name) }
        let first = stopped.first { $0.path.contains(where: \.isSystemFailures) } ?? stopped.first
        return first.map { found in
            let test = found.path
                .filter { ($0.nodeType == "Test Suite" && !$0.isSystemFailures) || $0.nodeType == "Test Case" }
                .map(\.name)
                .joined(separator: ".")
            let message = found.node.name.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            return test.isEmpty ? message : "\(test): \(message)"
        }
    }

    /// Whether a failure message says its test didn't run to its end.
    private static func stops(_ message: String) -> Bool {
        message.hasPrefix("Crash: ") || message == "Crash" || message.contains("exceeded execution time allowance")
    }

    /// Every node under `nodes`, depth first, with the nodes above it, the closest last.
    private static func nodes(_ nodes: [Node], under path: [Node] = []) -> [(node: Node, path: [Node])] {
        nodes.flatMap { node in
            [(node, path)] + Self.nodes(node.children ?? [], under: path + [node])
        }
    }
}
