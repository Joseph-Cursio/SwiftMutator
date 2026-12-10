/// How a pickle ran: each step's status.
public struct ScenarioResult: Sendable, Hashable {
    /// The pickle that ran.
    public var pickle: Pickle
    /// Each of its steps, with how it went.
    public var steps: [StepResult]

    /// Whether it had steps, and every one passed. A pickle with none checks nothing, so it doesn't pass.
    public var passed: Bool {
        !steps.isEmpty && steps.allSatisfy { $0.status == .passed }
    }

    /// Whether the pickle has no steps, most likely because a keyword was mistyped and its line read as description.
    public var hasNoSteps: Bool {
        steps.isEmpty
    }

    /// The step that stopped the pickle, or nil if none did.
    public var failure: StepResult? {
        steps.first { $0.status != .passed && $0.status != .skipped }
    }

    /// The line of the step that stopped the pickle, or of the scenario if it has no steps, or nil if it passed.
    public var failingLine: Int? {
        failure?.step.line ?? (hasNoSteps ? pickle.line : nil)
    }

    /// The result of `pickle`, whose steps went as `steps` say.
    public init(pickle: Pickle, steps: [StepResult]) {
        self.pickle = pickle
        self.steps = steps
    }
}

/// A step, and how it went.
public struct StepResult: Sendable, Hashable {
    /// The step.
    public var step: PickleStep
    /// How it went.
    public var status: StepStatus

    /// `step`, which went as `status` says.
    public init(step: PickleStep, status: StepStatus) {
        self.step = step
        self.status = status
    }
}

/// How a step went.
public enum StepStatus: Sendable, Hashable {
    /// Its definition ran and threw nothing.
    case passed
    /// Its definition threw, for the reason given.
    case failed(String)
    /// No definition matches its text.
    case undefined
    /// More than one definition matches its text, each named with where it is.
    case ambiguous([String])
    /// A step before it didn't pass, so it didn't run.
    case skipped
}

/// Runs pickles against a registry's step definitions, each in a world of its own, so pickles can run in parallel.
public struct ScenarioRunner<World: AnyObject>: Sendable {
    /// The step definitions.
    public let registry: StepRegistry<World>
    /// Makes the fresh world each pickle runs in.
    public let makeWorld: @Sendable () -> World

    /// A runner of `registry`'s steps, each pickle in a world `makeWorld` makes.
    public init(registry: StepRegistry<World>, makeWorld: @escaping @Sendable () -> World) {
        self.registry = registry
        self.makeWorld = makeWorld
    }

    /// Runs `pickle`'s steps in order in a fresh world. The first that doesn't pass stops it, and the rest are skipped.
    public func run(_ pickle: Pickle) async -> ScenarioResult {
        let world = makeWorld()
        var results: [StepResult] = []
        for step in pickle.steps {
            guard results.allSatisfy({ $0.status == .passed }) else {
                results.append(StepResult(step: step, status: .skipped))
                continue
            }
            results.append(StepResult(step: step, status: await status(of: step, in: world)))
        }
        return ScenarioResult(pickle: pickle, steps: results)
    }

    private func status(of step: PickleStep, in world: World) async -> StepStatus {
        switch registry.match(step) {
        case .undefined:
            return .undefined

        case let .ambiguous(definitions):
            return .ambiguous(definitions.map { "\"\($0.expression)\" at \($0.location)" })

        case let .matched(definition, arguments):
            do {
                try await definition.body(world, StepContext(step: step, arguments: arguments))
                return .passed
            } catch let failure as StepFailure {
                return .failed(failure.message)
            } catch {
                return .failed("It threw \(String(reflecting: error)).")
            }
        }
    }
}
