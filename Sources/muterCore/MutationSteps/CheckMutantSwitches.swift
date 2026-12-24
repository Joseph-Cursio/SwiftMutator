import Foundation

/// Stops the run, or refuses the test plan, when a mutant's switch isn't in the mutated project's code. Such a mutant's
/// tests would run the original code, pass, and record a survivor: twice before, a rewrite that silently inserted no
/// switch turned every mutant into one (see `CodeBlockKey` and `MuterRewriter.visit(_:)` on nested blocks). It reads
/// the files back from disk after `ApplySchemata`, and before a test plan's mutants are tested, as its code may have
/// been edited by hand since the plan was made, so it comes after `LockMutatedProject`.
///
/// A switch is found by its mutant's ID as a quoted string, which is all a switch made by any SwiftMutator has in
/// common. The environment cache a switch reads isn't checked: a switch without it fails the build every mutant
/// shares, which stops the run anyway, as `CompileRecovery` blames no mutant for a compile error in a switch's
/// condition or the cache, and `CheckTestPlanCode` refuses `swift test` code from before the active-mutant file. This
/// proves a switch is there, not that a run switched it on. `CompileRecovery` checks the files it writes again in the
/// same way.
struct CheckMutantSwitches: MutationStep {
    @Dependency(\.fileManager)
    private var fileManager: FileSystemManager

    /// How many of a file's missing mutants the error names, so that a rewrite that missed thousands stays readable.
    static let namedPerFile = 10

    func run(with state: AnyMutationTestState) throws -> [MutationTestState.Change] {
        var gaps: [Gap] = []
        for mapping in state.mutationMapping where !mapping.isEmpty {
            guard let data = fileManager.contents(atPath: mapping.filePath) else {
                gaps.append(Gap(mapping: mapping, missing: mapping.mutationSchemata, unreadable: true))
                continue
            }
            let missing = Self.mutantsWithoutASwitch(in: String(lossyUTF8: data), of: mapping)
            if !missing.isEmpty {
                gaps.append(Gap(mapping: mapping, missing: missing, unreadable: false))
            }
        }
        guard !gaps.isEmpty else { return [] }
        if let plan = state.runOptions.testPlanURL {
            throw TestPlanRefused(path: plan.path, reason: .switchesMissing(gaps))
        }
        throw MuterError.literal(reason: Self.reason(for: gaps))
    }

    /// A file whose code lacks some of its mutants' switches, or can't be read.
    struct Gap: Equatable {
        let mapping: SchemataMutationMapping
        let missing: MutationSchemata
        let unreadable: Bool
    }

    /// `mapping`'s mutants whose IDs `code` doesn't hold as a quoted string, in job order. The code is split at its
    /// quotes once, as a file can hold thousands of mutants: every run of text between two quotes is a candidate,
    /// whether it is a string's contents or the code between two strings, so an escaped quote can't hide one.
    static func mutantsWithoutASwitch(in code: String, of mapping: SchemataMutationMapping) -> MutationSchemata {
        let betweenQuotes = Set(code.components(separatedBy: "\"").dropFirst().dropLast())
        return mapping.mutationSchemata.filter { !betweenQuotes.contains($0.id) }
    }

    /// Why a run that rewrote the code itself stopped, and what to do. A test plan is refused instead, in the words of
    /// `TestPlanRefusal`.
    static func reason(for gaps: [Gap]) -> String {
        """
        SwiftMutator stopped before testing: \(description(of: gaps))

        This is a bug in SwiftMutator's rewriting: please report it with the files and mutants named here.
        """
    }

    /// How many mutants have no switch, what would come of them, and each file with the mutants it lacks. A file that
    /// can't be read may hold its switches, so its mutants aren't counted among those without one.
    static func description(of gaps: [Gap]) -> String {
        let missing = gaps.filter { !$0.unreadable }.map(\.missing.count).reduce(0, +)
        let summary = switch missing {
        case 0:
            "Files with mutants can't be read, so whether their code has every mutant's switch can't be checked."

        case 1:
            "1 mutant has no switch in the mutated project's code. Its tests would run the original code, and it "
                + "would survive."

        default:
            "\(missing) mutants have no switch in the mutated project's code. Their tests would run the original "
                + "code, and every one would survive."
        }
        let files = gaps.map { gap in
            let count = gap.missing.count
            let switches = count == 1 ? "this mutant's switch" : "these mutants' switches"
            let what = gap.unreadable
                ? "can't be read, so \(switches) can't be checked"
                : "lacks the \(count == 1 ? "switch of 1 mutant" : "switches of \(count) mutants")"
            let named = gap.missing.prefix(namedPerFile).map { "    \($0.id)" }
            let more = gap.missing.count > namedPerFile ? ["    and \(gap.missing.count - namedPerFile) more"] : []
            return (["  \(gap.mapping.filePath) \(what):"] + named + more).joined(separator: "\n")
        }
        return "\(summary)\n\n\(files.joined(separator: "\n"))"
    }
}
