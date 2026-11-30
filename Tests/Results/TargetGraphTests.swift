@testable import muterCore
import XCTest

/// Which changes can change which mutants' results, by a package's targets (#285). The package is shaped as
/// SwiftProjectLint is: a library and two executables, each with a test target, and a local package in the project.
final class TargetGraphTests: XCTestCase {
    private typealias Target = SwiftPackageSources.PackageTarget

    /// `Util` ← `Core` ← `CLI`; `App`; `Tool`, an executable no test target depends on, which depends on `Util`; a
    /// macro `Macros` that `Core` uses; and `Kit`, a library of the local package in `Packages/Kit` that `App` depends
    /// on by its product. `CoreTests` → `Core`, `CLITests` → `Core` and `CLI`, `AppTests` → `App`.
    private let packages = [
        SwiftPackageSources.Package(
            path: "/p",
            targets: [
                Target(name: "Util", files: ["Sources/Util/Util.swift"]),
                Target(
                    name: "Core",
                    files: ["Sources/Core/Rule.swift", "Sources/Shared.swift"],
                    targetDependencies: ["Util", "Macros"]
                ),
                Target(
                    name: "CLI",
                    files: ["Sources/CLI/main.swift"],
                    type: "executable",
                    targetDependencies: ["Core"]
                ),
                Target(
                    name: "App",
                    files: ["Sources/App/View.swift", "Sources/Shared.swift"],
                    type: "executable",
                    productDependencies: ["Kit", "ArgumentParser"]
                ),
                Target(
                    name: "Tool",
                    files: ["Sources/Tool/main.swift"],
                    type: "executable",
                    targetDependencies: ["Util"]
                ),
                Target(name: "Macros", files: ["Sources/Macros/Macro.swift"], type: "macro"),
            ],
            testTargets: [
                Target(
                    name: "CoreTests",
                    files: ["Tests/CoreTests/RuleTests.swift"],
                    type: "test",
                    targetDependencies: ["Core"]
                ),
                Target(
                    name: "CLITests",
                    files: ["Tests/CLITests/CLITests.swift"],
                    type: "test",
                    targetDependencies: ["Core", "CLI"]
                ),
                Target(
                    name: "AppTests",
                    files: ["Tests/AppTests/ViewTests.swift"],
                    type: "test",
                    targetDependencies: ["App"]
                ),
            ]
        ),
        SwiftPackageSources.Package(
            path: "/p/Packages/Kit",
            targets: [Target(name: "Kit", files: ["Packages/Kit/Sources/Kit/Kit.swift"])],
            testTargets: [
                Target(name: "KitTests", files: ["Packages/Kit/Tests/KitTests/KitTests.swift"], type: "test"),
            ],
            products: ["Kit": ["Kit"]]
        ),
    ]

    private func makeGraph() throws -> TargetGraph {
        try XCTUnwrap(TargetGraph(packages))
    }

    // Nothing reaches App and Core together: neither's change can change the other's results.
    func test_targetsNoTestReachesTogether_dontAffectEachOther() throws {
        let graph = try makeGraph()

        XCTAssertFalse(graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Sources/App/View.swift"))
        XCTAssertFalse(graph.canAffect(mutantAt: "Sources/App/View.swift", changeAt: "Sources/Core/Rule.swift"))
        XCTAssertFalse(graph.canAffect(mutantAt: "Sources/CLI/main.swift", changeAt: "Tests/CoreTests/RuleTests.swift"))
        XCTAssertFalse(graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Tests/AppTests/ViewTests.swift"))
    }

    // A change in a target the mutant's depends on, at any depth, or that one test target reaches with it.
    func test_aDependency_orATestTargetReachingBoth_affects() throws {
        let graph = try makeGraph()

        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/CLI/main.swift", changeAt: "Sources/Util/Util.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Sources/Util/Util.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Util/Util.swift", changeAt: "Sources/Core/Rule.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Sources/CLI/main.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Sources/Core/Rule.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/App/View.swift", changeAt: "Tests/AppTests/ViewTests.swift"))
        // Through a product of a local package in the project.
        XCTAssertTrue(
            graph.canAffect(mutantAt: "Sources/App/View.swift", changeAt: "Packages/Kit/Sources/Kit/Kit.swift")
        )
        XCTAssertFalse(
            graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Packages/Kit/Sources/Kit/Kit.swift")
        )
        // The local package's own tests never run.
        XCTAssertFalse(
            graph.canAffect(mutantAt: "Sources/Core/Rule.swift", changeAt: "Packages/Kit/Tests/KitTests/KitTests.swift")
        )
    }

    // A test can run an executable no test target depends on as a process: every test is taken to reach it.
    func test_anExecutableNoTestDependsOn_isTakenToBeRunByEveryTest() throws {
        let graph = try makeGraph()

        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/App/View.swift", changeAt: "Sources/Tool/main.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Tool/main.swift", changeAt: "Tests/AppTests/ViewTests.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/App/View.swift", changeAt: "Sources/Util/Util.swift"))
    }

    // A file no library, executable or test target lists alone, as Package.swift, a removed file, a resource, a
    // macro's or a file two targets list, can change anything, as can any change for a mutant outside one.
    func test_aFileNoNarrowableTargetListsAlone_affectsEveryMutant() throws {
        let graph = try makeGraph()

        let others = ["Package.swift", "Sources/Core/Gone.swift", "Sources/Macros/Macro.swift", "Sources/Shared.swift"]
        for changed in others {
            XCTAssertTrue(graph.canAffect(mutantAt: "Sources/App/View.swift", changeAt: changed), changed)
        }
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Other/Thing.swift", changeAt: "Sources/App/View.swift"))
        XCTAssertTrue(graph.canAffect(mutantAt: "Sources/Shared.swift", changeAt: "Sources/App/View.swift"))
    }

    func test_aTargetDescribeDidntName_leavesNoGraph() {
        let unnamed = SwiftPackageSources.Package(path: "/p", targets: [Target(name: nil, files: ["Sources/A.swift"])])

        XCTAssertNil(TargetGraph([unnamed]))
        XCTAssertNil(TargetGraph([]))
    }
}
