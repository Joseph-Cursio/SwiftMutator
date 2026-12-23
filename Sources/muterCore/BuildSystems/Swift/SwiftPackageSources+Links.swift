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
}
