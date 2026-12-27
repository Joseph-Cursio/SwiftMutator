import Foundation

extension MuterConfiguration {
    /// The workspaces and projects whose packages the test command, run in `root`, may build: the one xcodebuild opens,
    /// whether or not the project's listing has it, as git may ignore one that a tool generates. It opens none when it
    /// opens a Swift package, as in a folder with neither at its top, and refuses to pick among several. Nor does
    /// `swift test`, or a script that `buildSystem` says runs it. What another script opens can't be told, so each
    /// among `paths`, relative to `root`, counts, with each at the top of the folder, where a tool generates them, and
    /// each that an argument is the path of, or gives after a `=`.
    func containersOpened(
        in root: URL,
        listed paths: some Sequence<String>
    ) -> [(isWorkspace: Bool, path: FilePath)] {
        switch executablesBuildSystem {
        case .swift:
            return []

        case .xcodebuild:
            let container = XcodeTargetSources.container(
                openedAt: root.path,
                arguments: testCommandArguments,
                fileManager: FileManager.default
            )
            return container.map { [$0] } ?? []

        case .unknown where buildSystem == .swift:
            return []

        case .unknown:
            let listed = paths.compactMap { path in
                if OutsideProjectCode.isWorkspace(path) || path.hasSuffix(".xcodeproj/project.pbxproj") {
                    return path.deletingLastPathComponent
                }
                // git lists a link by its own path.
                return path.hasSuffix(".xcworkspace") || path.hasSuffix(".xcodeproj") ? path : nil
            }
            let atTheTop = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
            let named = testCommandArguments.flatMap { argument in
                [argument] + argument.split(separator: "=", maxSplits: 1).dropFirst().map(String.init)
            }
            let mayBeOpened = (listed + atTheTop + named).flatMap { path -> [FilePath] in
                let place = path.hasPrefix("/") ? path : root.path + "/" + path
                // xcodebuild follows a link before a `..` after it.
                let followed = path.contains("..") ? [place.canonicalPath] : []
                return [XcodeBuildConditions.lexicallyNormalized(place)] + followed
            }
            return Set(mayBeOpened).sorted().compactMap { path in
                let isWorkspace = path.hasSuffix(".xcworkspace")
                return isWorkspace || path.hasSuffix(".xcodeproj") ? (isWorkspace, path) : nil
            }
        }
    }
}
