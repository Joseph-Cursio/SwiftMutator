import Foundation

extension MuterConfiguration {
    /// The workspaces whose packages the test command, run in `root`, may build: the one xcodebuild opens, whether or
    /// not the project's listing has it, as git may ignore one that a tool generates. It opens none when it opens a
    /// project, or a Swift package, as in a folder with neither at its top, and refuses to pick among several. Nor does
    /// `swift test`. What a script opens can't be told, so each workspace among `paths`, relative to `root`, counts,
    /// with one its arguments name.
    func workspacesOpened(in root: URL, listed paths: some Sequence<String>) -> [FilePath] {
        switch executablesBuildSystem {
        case .swift:
            return []

        case .xcodebuild:
            let container = XcodeTargetSources.container(
                openedAt: root.path,
                arguments: testCommandArguments,
                fileManager: FileManager.default
            )
            return container.map { $0.isWorkspace ? [$0.path] : [] } ?? []

        case .unknown:
            let listed = paths.filter(OutsideProjectCode.isWorkspace).sorted().map { path in
                root.appendingPathComponent(path).deletingLastPathComponent().path
            }
            let named = XcodeTargetSources.container(namedIn: testCommandArguments, at: root.path)
            return listed + (named.map { $0.isWorkspace ? [$0.path] : [] } ?? [])
        }
    }
}
