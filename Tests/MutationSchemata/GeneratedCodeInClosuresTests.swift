@testable import muterCore
import XCTest

/// The switch that puts each mutant's copy of a list in a closure of its own (`MutationSwitch.inClosures`, #291),
/// compiled with the real compiler and run beside the chain it replaces.
final class GeneratedCodeInClosuresTests: GeneratedCodeTestCase {
    /// ReplaceReturnValue's empty value leaves a local that only the `return` read unused, which warns, and these files
    /// compile with warnings as errors.
    override var operatorsToDiscoverWith: MutationOperatorList {
        super.operatorsToDiscoverWith.filter { $0 != .replaceReturnValue }
    }

    /// Each body and block the closures may take compiles with them, and runs as the chain does with no mutant on and
    /// with each mutant on: the same output, the same exit, the same crash.
    func test_eachMutantInAClosure_runsAsItDoesInAChain() throws {
        let files = ["Shapes.swift": Self.shapes]
        let main = ["main.swift": driver(Self.shapesDriver)]
        let inClosures = try compileMutated(files, plain: main)
        let inChains = try compileMutated(files, plain: main, inChains: true)

        let rewritten = try XCTUnwrap(inClosures.rewritten["Shapes.swift"])
        for signature in [
            "{ () -> Int in", "{ () throws -> Int in", "{ () throws(Failure) -> Int in", "{ () -> T in",
            "{ () -> Void in", "{ () -> Bool in",
        ] {
            XCTAssertTrue(rewritten.contains(signature), "no closure \(signature)")
        }
        XCTAssertFalse(try XCTUnwrap(inChains.rewritten["Shapes.swift"]).contains("{ () -> Int in"))

        let expected = try run(inChains.program)
        XCTAssertEqual(expected.status, 0, expected.errors)
        XCTAssertEqual(try run(inClosures.program).output, expected.output, "no mutant on")
        let mutants = inClosures.mutants(in: "Shapes.swift")
        XCTAssertGreaterThan(mutants.count, 40)
        for mutant in mutants {
            let chained = try run(inChains.program, switchingOn: mutant.id)
            let closed = try run(inClosures.program, switchingOn: mutant.id)
            let name = "\(mutant.mutationOperatorId.rawValue) \(mutant.snapshot.before) to \(mutant.snapshot.after)"
            XCTAssertEqual(closed.output, chained.output, name)
            XCTAssertEqual(closed.status, chained.status, name)
            XCTAssertEqual(closed.reason, chained.reason, name)
        }
    }

    /// A function that recurses deeply and holds many mutants: with every copy's locals in its one frame, the chain
    /// overflows the main thread's stack with no mutant on, as SwiftProjectLint's baseline did on a test's thread.
    /// In closures its frame is the original's, so it runs, with a mutant on too.
    func test_aDeepRecursionWithManyMutants_fitsItsStackInClosures() throws {
        let files = ["Walk.swift": Self.walk]
        let main = ["main.swift": driver(Self.exitingOnAStackOverflow + "print(walk(\(Self.depth)))")]
        let inClosures = try compileMutated(files, plain: main)
        let inChains = try compileMutated(files, plain: main, inChains: true)
        XCTAssertGreaterThan(inClosures.mutants(in: "Walk.swift").count, 30)

        let plain = try runOnAUsualStack(inClosures.program)
        XCTAssertEqual(plain.status, 0, plain.errors)
        XCTAssertEqual(plain.output, "\(Self.depth)\n")
        let boundary = try inClosures.identifier(in: "Walk.swift") {
            $0.mutationOperatorId == .relationalBoundary && $0.snapshot.before == ">"
        }
        let switchedOn = try runOnAUsualStack(inClosures.program, switchingOn: boundary)
        XCTAssertEqual(switchedOn.status, 0, switchedOn.errors)

        // That the chain overflows shows the recursion is deep enough to tell the shapes apart.
        let chained = try runOnAUsualStack(inChains.program)
        #if os(macOS)
        XCTAssertEqual(chained.status, Self.overflowStatus, "the chain should overflow the stack")
        #else
        XCTAssertNotEqual(chained.status, 0, "the chain should overflow the stack")
        #endif
    }

    /// Runs the compiled program, with the mutant `identifier` switched on if it's given, on a main thread with the
    /// 8 MB stack a shell gives one. A program inherits its stack's limit, and macOS's `make` raises its own to the
    /// hard limit, 64 MB, which under `make test` is enough for the chain.
    private func runOnAUsualStack(_ program: URL, switchingOn identifier: String? = nil) throws -> Run {
        try execute(
            URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "ulimit -S -s 8176 && exec \"$0\"", program.path],
            environment: identifier.map { [$0: "YES"] } ?? [:],
            timeLimit: 60
        )
    }

    /// Deep enough that the chain needs about three times the stack, and shallow enough that the closures need about
    /// half of it with a mutant on.
    private static let depth = 1_500
    private static let overflowStatus: Int32 = 71

    /// On macOS, where a crash leaves a report outside any temporary folder, a stack overflow exits instead, from a
    /// handler on a stack of its own, as the overflowed one has no room for it.
    private static let exitingOnAStackOverflow = """
    #if os(macOS)
    var alternateStack = stack_t()
    alternateStack.ss_size = 1 << 16
    alternateStack.ss_sp = UnsafeMutableRawPointer.allocate(byteCount: 1 << 16, alignment: 16)
    sigaltstack(&alternateStack, nil)
    var overflowAction = sigaction()
    overflowAction.sa_flags = SA_ONSTACK
    overflowAction.__sigaction_u = __sigaction_u(__sa_handler: { _ in _exit(\(overflowStatus)) })
    sigaction(SIGSEGV, &overflowAction, nil)
    sigaction(SIGBUS, &overflowAction, nil)
    #endif

    """

    /// Twelve locals, three operators each, and a recursion as deep as `depth`. `v12` is read twice, so that a mutant
    /// that replaces a comparison of it with `true` leaves it read, as each local of `shapes` is.
    private static let walk: String = {
        let locals = (1 ... 12).map { index in
            let previous = index == 1 ? "node" : "v\(index - 1)"
            return "    let v\(index) = \(previous) % 7 + \(index) * 2"
        }
        return """
        func walk(_ node: Int) -> Int {
            if node <= 0 { return 0 }
        \(locals.joined(separator: "\n"))
            return walk(node - 1) + v12 / 100 + (v12 > -1 ? 1 : 0)
        }
        """
    }()

    private static let shapes = """
    enum Failure: Error { case negative }

    struct Counter {
        var count = 0

        mutating func add(_ value: Int) -> Int {
            let doubled = value * 2
            count += doubled
            return count
        }

        var isLarge: Bool {
            let limit = 10
            if count == limit { return false }
            return count > limit
        }

        subscript(index: Int) -> Int {
            let base = count + index
            return base - 1
        }
    }

    func scaled(_ value: Int) -> Int {
        let offset = value + 3
        return offset * 2
    }

    func checked(_ value: Int) throws -> Int {
        let limit = 5
        if value < 0 { throw Failure.negative }
        return value + limit
    }

    func typed(_ value: Int) throws(Failure) -> Int {
        let limit = 5
        if value < 0 { throw .negative }
        return value - limit
    }

    func applied(_ value: Int, _ transform: (Int) throws -> Int) rethrows -> Int {
        let start = value + 1
        return try transform(start) * 2
    }

    func clamped<T: Comparable>(_ value: T, _ low: T, _ high: T) -> T {
        let lower = value < low ? low : value
        return lower > high ? high : lower
    }

    func bump(_ value: inout Int) {
        value += 1
        value *= 2
    }

    func report(_ value: Int, into log: inout [String]) {
        log.append("v\\(value)")
        log.append(value > 2 ? "big" : "small")
    }

    func classify(_ value: Int?) -> Int {
        guard let value else {
            let fallback = 7
            return fallback + 1
        }
        if value > 100 {
            let excess = value - 100
            return excess * 3
        }
        switch value {
        case 0:
            let zero = 1
            return zero - 2
        default:
            var total = 0
            for item in 0 ..< value where item % 2 == 0 {
                if item > 6 { break }
                total += item
            }
            return total
        }
    }

    final class Box {
        var stored = 1

        func grow() -> Int {
            stored += 2
            return stored * 3
        }
    }
    """

    private static let shapesDriver = """
    var counter = Counter()
    print(counter.add(3), counter.isLarge, counter[2])
    print(scaled(4), (try? checked(2)) as Any, (try? checked(-1)) as Any)
    do { print(try typed(9)) } catch { print("typed failed") }
    print(applied(2) { $0 + 1 }, clamped(5, 1, 3))
    var number = 3
    bump(&number)
    var log: [String] = []
    report(3, into: &log)
    print(number, log)
    print(classify(nil), classify(150), classify(0), classify(9), Box().grow())
    """
}
