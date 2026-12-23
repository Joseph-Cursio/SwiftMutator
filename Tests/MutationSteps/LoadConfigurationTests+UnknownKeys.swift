@testable import muterCore
import XCTest

extension LoadConfigurationTests {
    // #122: a misspelled key was dropped without a word.
    func test_unknownKeys_areSent_withTheFilesName_andTheRunGoesOn() async throws {
        let sent = recordedUnknownKeys()
        fileManager.fileExistsToReturn = [false, true]
        fileManager.fileContentsToReturn = Data(
            "executable: /usr/bin/swift\narguments: [test]\nmutationTestTimeOut: 120\n".utf8
        )

        let result = try await sut.run(with: state)

        XCTAssertEqual(sent.events.count, 1)
        XCTAssertEqual(sent.events.first?.file, MuterConfiguration.fileNameWithExtension)
        XCTAssertEqual(sent.events.first?.keys, [.init(key: "mutationTestTimeOut", closest: "mutationTestTimeout")])
        guard case let .configurationParsed(configuration)? = result.last else {
            XCTFail("\(result)")
            return
        }
        XCTAssertNil(configuration.testSuiteTimeout)
    }

    // So a misspelled required key is named, besides the error that it's missing.
    func test_unknownKeys_areSent_evenWhenTheFileIsRefused() async throws {
        let sent = recordedUnknownKeys()
        fileManager.fileExistsToReturn = [false, true]
        fileManager.fileContentsToReturn = Data("executible: /usr/bin/swift\narguments: [test]\n".utf8)

        await assertThrowsMuterError(try await sut.run(with: state)) { error in
            guard case let .configurationParsingError(reason) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("executable"), reason)
        }

        XCTAssertEqual(sent.events.first?.keys, [.init(key: "executible", closest: "executable")])
    }

    // Converting it would drop the key the warning names, and the next run would say nothing of it: it is kept, with
    // its name in the warning, until the key is fixed.
    func test_aLegacyFileWithAnUnknownKey_isNamed_andNotConverted() async throws {
        let sent = recordedUnknownKeys()
        fileManager.fileExistsToReturn = [true, false]
        fileManager.fileContentsToReturn = Data(
            #"{"executable": "/usr/bin/swift", "arguments": ["test"], "mutationTestTimeOut": 120}"#.utf8
        )

        _ = try await sut.run(with: state)

        XCTAssertEqual(sent.events.first?.file, MuterConfiguration.legacyFileNameWithExtension)
        XCTAssertFalse(fileManager.methodCalls.contains("createFile(atPath:contents:attributes:)"))
        XCTAssertFalse(fileManager.methodCalls.contains("removeItem(atPath:)"))
    }

    // So it isn't taken for the project's own `muter.conf.yml`. The project is at a path that isn't on the disk, as the
    // file is: Foundation takes `/private` off only a path that exists, so in a clone under /tmp, which is
    // /private/tmp, a project that exists and a file that doesn't would be spelled two ways (#435).
    func test_aConfigurationFileElsewhere_isNamedByItsPath() async throws {
        let sent = recordedUnknownKeys()
        let file = Data("executable: /usr/bin/swift\narguments: [test]\ncolour: blue\n".utf8)
        fileManager.currentDirectoryPathToReturn = "/project"

        for folder in ["/project/ci", "/elsewhere/ci.yml"] {
            fileManager.fileExistsToReturn = [false, true]
            fileManager.fileContentsToReturn = file
            state.runOptions = .make(configurationURL: URL(fileURLWithPath: folder))
            _ = try await sut.run(with: state)
        }

        XCTAssertEqual(sent.events.map(\.file), ["ci/\(MuterConfiguration.fileNameWithExtension)", "/elsewhere/ci.yml"])
    }

    // As in a run, where the file is on the disk: `getcwd()` gives a project in /tmp as /private/tmp, and a shell's
    // $PWD often doesn't, so `--configuration "$PWD/ci"` spells the project's folder another way than the run does.
    func test_aConfigurationFileInTheProject_isNamedFromTheProject_howeverItsPathIsSpelled() async throws {
        let sent = recordedUnknownKeys()
        let given = try makeTemporaryDirectory()
        let project = given.canonicalPath
        let file = Data("executable: /usr/bin/swift\narguments: [test]\ncolour: blue\n".utf8)
        try FileManager.default.createDirectory(atPath: "\(project)/ci", withIntermediateDirectories: true)
        try file.write(to: URL(fileURLWithPath: "\(project)/ci/\(MuterConfiguration.fileNameWithExtension)"))
        fileManager.currentDirectoryPathToReturn = project

        for folder in [given, project] {
            fileManager.fileExistsToReturn = [false, true]
            fileManager.fileContentsToReturn = file
            state.runOptions = .make(configurationURL: URL(fileURLWithPath: "\(folder)/ci"))
            _ = try await sut.run(with: state)
        }

        let name = "ci/\(MuterConfiguration.fileNameWithExtension)"
        XCTAssertEqual(sent.events.map(\.file), [name, name])
    }

    // #262: with `--project-folder`, the current folder is the project, not the one the command was given in, so the
    // file is named in full.
    func test_withAProjectFolder_theFileIsNamedInFull() async throws {
        let sent = recordedUnknownKeys()
        fileManager.fileExistsToReturn = [false, true]
        fileManager.fileContentsToReturn = Data("executable: /usr/bin/swift\narguments: [test]\ncolour: blue\n".utf8)
        state.runOptions = .make(projectFolder: URL(fileURLWithPath: fixturesDirectory))

        _ = try await sut.run(with: state)

        XCTAssertEqual(
            sent.events.map(\.file),
            ["\(fileManager.currentDirectoryPath)/\(MuterConfiguration.fileNameWithExtension)".standardizingPath]
        )
    }

    // What an earlier version wrote for any value but these, and then ignored, as it is now.
    func test_buildSystemUnknown_isTakenAsUnset() async throws {
        fileManager.fileExistsToReturn = [false, true]
        fileManager.fileContentsToReturn = Data(
            "executable: /usr/bin/swift\narguments: [test]\nbuildSystem: unknown\n".utf8
        )

        let result = try await sut.run(with: state)

        guard case let .configurationParsed(configuration)? = result.last else {
            XCTFail("\(result)")
            return
        }
        XCTAssertNil(configuration.explicitBuildSystem)
    }

    func test_noUnknownKey_sendsNothing() async throws {
        let sent = recordedUnknownKeys()
        fileManager.fileExistsToReturn = [false, true]
        fileManager.fileContentsToReturn = loadYAMLConfiguration()

        _ = try await sut.run(with: state)

        XCTAssertTrue(sent.events.isEmpty)
    }

    /// Each `configurationKeysUnknown` from now on.
    func recordedUnknownKeys() -> RecordedUnknownKeys {
        let recorded = RecordedUnknownKeys()
        let observer = runEvents.observe(.configurationKeysUnknown) { event in
            if let sent = event.object as? ([UnknownConfigurationKey], String) {
                recorded.events.append((keys: sent.0, file: sent.1))
            }
        }
        addTeardownBlock { observer.cancel() }
        return recorded
    }

    final class RecordedUnknownKeys {
        var events: [(keys: [UnknownConfigurationKey], file: String)] = []
    }
}
