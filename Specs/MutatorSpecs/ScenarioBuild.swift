import Gherkin
@testable import muterCore
import SwiftIfConfig

/// What a scenario says the build compiles with, for the `#if`s in its file. What it doesn't say, a run couldn't tell.
struct ScenarioBuild {
    private var platform: BuildConditions.Platform?
    /// Each target's custom conditions, by its name.
    private var targets: [String: Set<String>] = [:]
    /// The one target the file is in, if a step said it is in only one.
    private var targetOfTheFile: String?
    /// The conditions a build file names, which a target the build doesn't report may set.
    private var conditionsNamedElsewhere: Set<String> = []
    /// The version of the compiler, and the language version of its targets' mode.
    private var versions: (compiler: VersionTuple, language: VersionTuple)?

    /// The platforms a build can be for, each for arm64. Of the SDKs' modules, each has two, and lacks one that only
    /// the other has.
    ///
    /// An iPhone and its simulator have the same modules.
    private static let platforms = [
        "macOS": BuildConditions.Platform(
            system: "macOS",
            architectures: ["arm64"],
            modules: .init(present: ["AppKit", "SwiftUI"], absent: ["UIKit"])
        ),
        "iOS": BuildConditions.Platform(
            system: "iOS",
            architectures: ["arm64"],
            modules: iOSModules
        ),
        "iOS-Simulator": BuildConditions.Platform(
            system: "iOS",
            environment: "simulator",
            architectures: ["arm64"],
            modules: iOSModules
        ),
    ]

    private static let iOSModules = BuildConditions.SDKModules(present: ["UIKit", "SwiftUI"], absent: ["AppKit"])

    /// What the operators are given, for the file named `fileName`.
    func conditions(ofFile fileName: String) -> ProjectBuildConditions {
        ProjectBuildConditions(
            everyTarget: BuildConditions(
                platform: platform,
                customConditions: Array(targets.values),
                undecidedConditions: conditionsNamedElsewhere,
                compiler: versions?.compiler,
                language: versions?.language
            ),
            customConditionsOfFile: targetOfTheFile.flatMap { targets[$0] }.map { [fileName: [$0]] } ?? [:]
        )
    }

    /// `Given the build is for {word}`.
    mutating func build(for name: String) throws {
        guard let known = Self.platforms[name] else {
            let names = Self.platforms.keys.sorted().joined(separator: ", ")
            throw StepFailure("A build can be for one of \(names), not \(name).")
        }
        platform = known
    }

    /// `Given the project's targets set these conditions:`: each row a target's name and its conditions, separated by
    /// commas, or none.
    mutating func setConditions(_ table: DataTable) throws {
        guard table.header == ["target", "conditions"] else {
            throw StepFailure("The table needs the columns target and conditions, in that order.")
        }
        for row in try table.hashes() {
            let (target, names) = (row["target"] ?? "", row["conditions"] ?? "")
            let conditions = names.isEmpty ? [] : names.split(separator: ",", omittingEmptySubsequences: false)
                .map { MutatorSteps.collapsingWhitespace(String($0)) }
            guard !target.isEmpty, targets[target] == nil, conditions.allSatisfy(Self.isAName) else {
                throw StepFailure(
                    "Each row needs a target no other row has, and its conditions' names, separated by commas, not "
                        + "\"\(target)\" and \"\(names)\"."
                )
            }
            targets[target] = Set(conditions)
        }
    }

    /// `Given the file is only in the target {word}`.
    mutating func putFile(inTarget name: String) throws {
        guard targets[name] != nil else {
            throw StepFailure("No target is named \(name): a step before this one must list the project's targets.")
        }
        targetOfTheFile = name
    }

    /// `Given a build file names the condition {word}`.
    mutating func nameElsewhere(_ condition: String) throws {
        guard Self.isAName(condition) else {
            throw StepFailure("\(condition) can't be a condition's name.")
        }
        conditionsNamedElsewhere.insert(condition)
    }

    /// `Given the compiler is Swift {word}, in Swift {word} mode`.
    mutating func compile(withSwift version: String, mode: String) throws {
        guard let compiler = VersionTuple(parsing: version),
              let language = LanguageMode(mode)?.languageVersion(compiler: compiler)
        else {
            throw StepFailure("The compiler needs a Swift 6 version and a mode it has, not \(version) and \(mode).")
        }
        versions = (compiler, language)
    }

    /// Whether `name` could be a condition's. One with a space in it, say, would match no `#if`, and read as unset.
    private static func isAName(_ name: String) -> Bool {
        !name.isEmpty && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }
}
