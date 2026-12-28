import Foundation

extension SwiftPackageSources {
    /// Where SwiftPM builds the local packages at `described`, the paths `swift package describe` gives for those that
    /// the package reached by `path` depends on. SwiftPM takes a path in a manifest from where its package was reached,
    /// through a link too, but describe resolves the links in the path of the package it describes first. So a path
    /// that goes from a linked package is one from where the link points, which can be another folder, or none.
    ///
    /// Describe doesn't say which paths the manifest gives as relative, so its text does, and for one it computes, the
    /// path from the link counts if a package is there. One the text gives where there is no package is left out: a
    /// build that works doesn't use it.
    static func builtPaths(of described: [FilePath], reachedFrom path: FilePath) -> [FilePath] {
        let resolved = path.canonicalPath
        guard path != resolved else { return described }
        let named = Dictionary(
            zip(
                LocalPackageDependencies.localPackagePaths(namedBy: resolved),
                LocalPackageDependencies.localPackagePaths(namedBy: path)
            )
        ) { first, _ in first }
        let isAPackage = { (path: FilePath) in FileManager.default.fileExists(atPath: path + "/Package.swift") }
        return described.compactMap { dependency in
            if let built = named[dependency] {
                return isAPackage(built) ? built : nil
            }
            let relativePath = LocalPackageDependencies.relativePath(
                of: dependency.pathComponents,
                from: resolved.pathComponents
            )
            let fromTheLink = XcodeBuildConditions.lexicallyNormalized(path + "/" + relativePath)
            return isAPackage(fromTheLink) ? fromTheLink : dependency
        }
    }

    /// Describes the package in `folder`, relative to the project at `root`, or an absolute path outside it.
    static func describe(
        folder: FilePath,
        in root: FilePath,
        testedBy configuration: MuterConfiguration,
        process: ProcessFactory
    ) async -> Result<Description, Failure> {
        guard !folder.hasPrefix("/") else {
            return await describeWithoutABuildFolder(folder, runningIn: root, testedBy: configuration, process: process)
        }
        return await describe(
            path(of: folder, in: root),
            with: configuration.testCommandExecutable,
            options: forwardedOptions(in: configuration.testCommandArguments),
            process: process
        )
    }

    /// The path of `folder`, as `describe(folder:)` takes it, that `swift package` is given.
    static func path(of folder: FilePath, in root: FilePath) -> FilePath {
        guard !folder.hasPrefix("/") else { return folder }
        return folder.isEmpty ? root : root + "/" + folder
    }
}
