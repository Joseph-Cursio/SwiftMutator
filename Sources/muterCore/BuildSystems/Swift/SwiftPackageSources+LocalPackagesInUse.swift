import Foundation

/// The fields of SwiftPM's `workspace-state.json` that say how it uses each dependency.
private struct WorkspaceState: Decodable {
    let object: WorkspaceObject
}

private struct WorkspaceObject: Decodable {
    let dependencies: [WorkspaceDependency]
}

private struct WorkspaceDependency: Decodable {
    let state: WorkspaceDependencyState
}

private struct WorkspaceDependencyState: Decodable {
    /// Such as `sourceControlCheckout`, `fileSystem` or `edited`.
    let name: String
}

extension SwiftPackageSources {
    /// What asks `swift package describe`, with the test command's own `swift` and options, which local packages a
    /// package uses when the tests in `configuration` are built in `root`, the project or its copy. It evaluates the
    /// manifest as their build does, in the same environment, so a dependency in a branch that isn't taken, or in a
    /// manifest for another version of Swift, isn't one.
    ///
    /// Nil for a package when that can't be told:
    /// - The test command isn't `swift`, as xcodebuild, or describe fails.
    /// - It picks another toolchain, whose version of Swift may read another manifest.
    /// - A dependency is in edit mode (`swift package edit --path`): the build uses that folder in place of the one
    ///   the manifest gives, which is all that describe knows.
    ///
    /// A missed package would let a result that no longer holds be kept, so describe doesn't read the manifests that
    /// SwiftPM caches, and runs in `root`, as the tests do: swiftly picks a toolchain by the folder's `.swift-version`.
    /// The package may be outside the project, or the project itself rather than its copy
    /// (`describeWithoutABuildFolder`).
    static func localPackagesInUse(
        buildingIn root: URL,
        testedBy configuration: MuterConfiguration,
        process: @escaping ProcessFactory
    ) -> LocalPackagesInUse {
        { folder in
            let swift = configuration.testCommandExecutable
            let arguments = configuration.testCommandArguments
            guard swift.lastPathComponent == "swift",
                  value(of: "--toolchain", in: arguments) == nil,
                  !hasAnEditedDependency(buildingIn: root, arguments: arguments)
            else {
                return nil
            }
            let described = await describeWithoutABuildFolder(
                folder.path,
                runningIn: root.path,
                testedBy: configuration,
                process: process
            )
            // describe resolves the links in the package's own path, but not in those of the packages it uses.
            return (try? described.get()).map { Set($0.dependencies.compactMap(\.path).map(\.canonicalPath)) }
        }
    }

    /// `describe` of the package at `packagePath`, which may be outside the project, so its `.build` folder goes to a
    /// temporary one. It doesn't read the manifests that SwiftPM caches, and runs in `root`, as the tests do.
    static func describeWithoutABuildFolder(
        _ packagePath: FilePath,
        runningIn root: FilePath,
        testedBy configuration: MuterConfiguration,
        process: ProcessFactory
    ) async -> Result<Description, Failure> {
        let temporaryFolder = FileManager.default.temporaryDirectory
        let scratch = temporaryFolder.appendingPathComponent("muter-describe-\(UUID().uuidString)")
        defer {
            // SwiftPM leaves an empty lock file there too, named after the whole path of its build folder. Looking for
            // it by listing the temporary folder can take seconds, as that can hold many thousands of files.
            let lock = scratch.path.canonicalPath.replacingOccurrences(of: "/", with: "_") + ".lock"
            for item in [scratch, temporaryFolder.appendingPathComponent(lock)] {
                try? FileManager.default.removeItem(at: item)
            }
        }
        let describing = process()
        // As the tests' build has it, which the manifest can read.
        describing.environment?[isMuterRunningKey] = isMuterRunningValue
        describing.currentDirectoryURL = URL(fileURLWithPath: root)
        return await describe(
            packagePath,
            with: configuration.testCommandExecutable,
            options: ["--scratch-path", scratch.path]
                + ["--manifest-cache", "none"]
                + forwardedOptions(in: configuration.testCommandArguments)
        ) { describing }
    }

    /// Whether SwiftPM's state, in a build folder that the test command with `arguments`, run in `root`, can use, has a
    /// dependency in edit mode, or can't be read.
    private static func hasAnEditedDependency(buildingIn root: URL, arguments: [String]) -> Bool {
        let package = folder(packagePath(in: arguments) ?? ".", in: root)
        let chosen = [
            value(of: "--scratch-path", in: arguments),
            value(of: "--build-path", in: arguments),
            ProcessInfo.processInfo.environment["SWIFTPM_BUILD_DIR"],
        ]
        let buildFolders = [package.appendingPathComponent(".build")]
            + chosen.compactMap(\.self).map { folder($0, in: root) }
        return buildFolders.contains { buildFolder in
            guard let data = try? Data(contentsOf: buildFolder.appendingPathComponent("workspace-state.json")) else {
                return false
            }
            let state = try? JSONDecoder().decode(WorkspaceState.self, from: data)
            return state?.object.dependencies.contains { $0.state.name == "edited" } ?? true
        }
    }

    private static func folder(_ path: String, in root: URL) -> URL {
        path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path)
    }
}
