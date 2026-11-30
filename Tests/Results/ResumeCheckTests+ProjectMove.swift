@testable import muterCore
import XCTest

/// A results file from another Mac, or from before the project moved: the configuration's paths into the project are
/// compared as moved with it (#285).
extension ResumeCheckTests {
    // The executable is a script in the project, and the arguments name the project's folder: on another Mac, under
    // another user's home, they are the same files.
    func test_pathsIntoTheProject_fromAnotherMac_areComparedAsMoved_andSaid() {
        let theirs = MuterConfiguration(
            executable: "/Users/alice/code/App/swift-test.sh",
            arguments: ["--package-path=/Users/alice/code/App", "--scratch-path", "/Users/alice/code/App_mutated/.b"]
        )
        let ours = MuterConfiguration(
            executable: "/Users/runner/work/App/swift-test.sh",
            arguments: ["--package-path=/Users/runner/work/App", "--scratch-path", "/Users/runner/work/App_mutated/.b"]
        )
        // A script isn't asked its version: its SHA-256 identifies it, the same file on both Macs.
        let script = provenance(testExecutableSHA256: "5c71")
        let recorded = header(
            of: current(configuration: theirs, provenance: script),
            projectPath: "/Users/alice/code/App"
        )

        for purpose in [ResumeCheck.Purpose.reuse, .resume, .merge] {
            let verdict = check(
                current(configuration: ours, provenance: script, projectPath: "/Users/runner/work/App"),
                recorded: recorded,
                for: purpose
            )

            XCTAssertEqual(verdict.refusals, [], "\(purpose)")
            XCTAssertEqual(
                verdict.notices,
                [
                    "arguments and executable name the project's folder, which was /Users/alice/code/App and is "
                        + "/Users/runner/work/App now: they are compared as moved with it.",
                ],
                "\(purpose)"
            )
        }
    }

    // A path outside the project is another file on another Mac, and still refuses, showing the value it recorded.
    func test_aPathOutsideTheProject_stillRefuses_showingTheRecordedValue() {
        let theirs = MuterConfiguration(executable: "/Users/alice/.swiftly/bin/swift", arguments: ["test"])
        let ours = MuterConfiguration(executable: "/Users/runner/.swiftly/bin/swift", arguments: ["test"])
        let recorded = header(of: current(configuration: theirs), projectPath: "/Users/alice/App")

        let verdict = check(
            current(configuration: ours, projectPath: "/Users/runner/App"),
            recorded: recorded,
            for: .reuse
        )

        let difference = ResumeCheck.Difference(
            name: "executable",
            was: #""/Users/alice/.swiftly/bin/swift""#,
            isNow: #""/Users/runner/.swiftly/bin/swift""#
        )
        XCTAssertEqual(verdict.refusals, [.configurationChanged(difference)])
        XCTAssertEqual(verdict.notices, [])
    }

    // The same folder, or a run without a project path to compare, moves nothing and says nothing.
    func test_theSameFolder_movesNothing() {
        let configuration = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["--package-path", "/project"])
        let recorded = header(of: current(configuration: configuration))

        let verdict = check(current(configuration: configuration, projectPath: "/project/"), recorded: recorded)

        XCTAssertEqual(verdict, ResumeCheck.Verdict())
        XCTAssertNil(ProjectMove(from: "/project", to: "/project/"))
        XCTAssertNil(ProjectMove(from: "", to: "/project"))
    }

    func test_aMove_movesEveryPathIntoTheFolder_butNotAFolderWhoseNameItStarts() throws {
        let move = try XCTUnwrap(ProjectMove(from: "/code/App", to: "/work/App"))

        XCTAssertEqual(move.applied(to: "/code/App"), "/work/App")
        XCTAssertEqual(move.applied(to: "/code/App/run.sh"), "/work/App/run.sh")
        XCTAssertEqual(move.applied(to: "/code/App_mutated.noindex/dd"), "/work/App_mutated.noindex/dd")
        XCTAssertEqual(move.applied(to: "-derivedDataPath=/code/App/dd"), "-derivedDataPath=/work/App/dd")
        XCTAssertEqual(move.applied(to: "/code/Apps/run.sh"), "/code/Apps/run.sh")
        XCTAssertEqual(move.applied(to: "/code/App2"), "/code/App2")
        XCTAssertEqual(move.applied(to: "/code/App:/code/App/b"), "/work/App:/work/App/b")
        XCTAssertEqual(move.applied(to: "test"), "test")
    }
}
