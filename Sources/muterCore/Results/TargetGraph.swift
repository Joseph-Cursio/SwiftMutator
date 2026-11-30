/// Which mutants' results a change to one file of a SwiftPM package can change, by its targets (#285). A mutant's
/// result is what the tests that can run its code did, so a change can change it only if one of those tests can run
/// the changed code too: the change is in the mutant's own target, or in one it depends on, at any depth; or a test
/// target, or an executable a test can run as a process, depends on both. A mutant in a target that nothing reaches
/// together with the changed file keeps its result.
///
/// Only Swift files that a library, executable or test target compiles narrow anything. A change to any other file,
/// such as `Package.swift`, a resource, a macro's or a plugin's file, or one no target lists, as a removed file, can
/// change any result, as can a change of any kind for a mutant outside such a target. A test that runs an executable
/// as a process is taken to reach it only through its test target's dependencies, unless no test target depends on the
/// executable at all: then every test target is taken to reach it.
struct TargetGraph: Equatable {
    /// Each listed Swift file's target, by its path relative to the project. A file two targets list isn't here.
    private let targetOfFile: [String: Int]
    /// For each target, whether a change in it, or a mutant in it, can be narrowed: a library, executable or test
    /// target's.
    private let narrows: [Bool]
    /// For each target, the targets it depends on at any depth, itself included.
    private let reach: [Set<Int>]
    /// The test targets of the tested package, which are the tests that run, each with the executables it is taken to
    /// run as a process in its reach.
    private let testReach: [Set<Int>]

    /// The graph of `packages`, the tested package first, as `SwiftPackageSources.packages` gives them; nil when
    /// describe didn't name every target, as a dependency can't be followed then.
    init?(_ packages: [SwiftPackageSources.Package]) {
        let targets = packages.enumerated().flatMap { index, package in
            (package.targets + package.testTargets).map { (package: index, target: $0) }
        }
        guard !targets.isEmpty, targets.allSatisfy({ $0.target.name != nil }) else { return nil }
        var indexOf: [Reference: Int] = [:]
        for (index, entry) in targets.enumerated() {
            indexOf[Reference(package: entry.package, target: entry.target.name ?? "")] = index
        }
        let productTargets = Self.productTargets(of: packages)
        let dependencies = targets.map { entry in
            let local = entry.target.targetDependencies.map { Reference(package: entry.package, target: $0) }
            // A product no package here has is a remote package's, whose files aren't in the project.
            let products = entry.target.productDependencies.flatMap { productTargets[$0] ?? [] }
            return Set((local + products).compactMap { indexOf[$0] })
        }
        let reached = Self.reach(dependencies)
        let executables = targets.indices.filter { targets[$0].target.type == "executable" }
        let tests = targets.indices.filter { targets[$0].package == 0 && targets[$0].target.type == "test" }
        // An executable no test target depends on can only be run as a process, by any test.
        let runAsProcesses = executables.filter { executable in !tests.contains { reached[$0].contains(executable) } }
        var files: [String: Int] = [:]
        var listedTwice: Set<String> = []
        for (index, entry) in targets.enumerated() {
            for file in entry.target.files where files.updateValue(index, forKey: file) != nil {
                listedTwice.insert(file)
            }
        }
        targetOfFile = files.filter { !listedTwice.contains($0.key) }
        narrows = targets.map { ["library", "executable", "test"].contains($0.target.type) }
        reach = reached
        testReach = tests.map { test in
            runAsProcesses.reduce(into: reached[test]) { reach, executable in reach.formUnion(reached[executable]) }
        }
    }

    /// Whether a change to the file at `changedPath` can change the result of a mutant in the file at `mutantPath`,
    /// both relative to the project.
    func canAffect(mutantAt mutantPath: String, changeAt changedPath: String) -> Bool {
        guard let changed = targetOfFile[changedPath], let mutant = targetOfFile[mutantPath],
              narrows[changed], narrows[mutant]
        else {
            return true
        }
        return reach[mutant].contains(changed)
            || testReach.contains { $0.contains(changed) && $0.contains(mutant) }
    }

    /// A target, by its name, of the package at index `package` in a list of packages.
    private struct Reference: Hashable {
        let package: Int
        let target: String
    }

    /// The targets of each product of `packages`, by the product's name.
    private static func productTargets(of packages: [SwiftPackageSources.Package]) -> [String: [Reference]] {
        Dictionary(
            packages.enumerated().flatMap { index, package in
                package.products.map { name, targets in (name, targets.map { Reference(package: index, target: $0) }) }
            },
            uniquingKeysWith: +
        )
    }

    /// For each target, by index, the targets it reaches through `dependencies`, at any depth, itself included.
    private static func reach(_ dependencies: [Set<Int>]) -> [Set<Int>] {
        dependencies.indices.map { start in
            var reached: Set<Int> = []
            var toFollow = [start]
            while let target = toFollow.popLast() {
                guard reached.insert(target).inserted else { continue }
                toFollow += dependencies[target]
            }
            return reached
        }
    }
}
