import Foundation

extension XcodeTargetSources {
    /// Adds to `listing` the local packages its packages depend on, at any depth
    /// (`addLocalPackages(namedBy:roots:to:fileManager:root:)`). A package at one of `roots`, the paths the workspace
    /// opens packages by, or a project as a folder, is a root package: Xcode builds it there in place of any other
    /// path to the same folder, so the folder is followed from those paths alone. Nil when they're added, or why one
    /// can't be followed.
    static func addLocalPackagesTheyDependOn(
        to listing: inout Listing,
        roots: Set<FilePath>,
        fileManager: FileSystemManager,
        root: FilePath
    ) -> Failure? {
        let rootFolders = Set(roots.map(\.canonicalPath))
        let named = listing.packagePaths.filter { roots.contains($0) || !rootFolders.contains($0.canonicalPath) }
        return addLocalPackages(
            namedBy: named.sorted(),
            roots: roots,
            to: &listing,
            fileManager: fileManager,
            root: root
        )
    }

    /// Adds to `listing` the local packages that the manifests of the packages at `packages`, by the paths they were
    /// reached by, name with `.package(path:)`, at any depth: Xcode builds them too, though no project names them. Each
    /// manifest is read by the path its package was named by, as SwiftPM looks for what it names from there, through
    /// a link too. Nil when they're added, or why one can't be followed.
    private static func addLocalPackages(
        namedBy packages: [FilePath],
        roots: Set<FilePath>,
        to listing: inout Listing,
        fileManager: FileSystemManager,
        root: FilePath
    ) -> Failure? {
        let rootFolders = Set(roots.map(\.canonicalPath))
        var read = Set(packages)
        var toRead = packages.filter { fileManager.fileExists(atPath: $0 + "/Package.swift") }
            .map { (path: $0, within: Set([identity(of: $0)])) }
        while let package = toRead.popLast() {
            let url = URL(fileURLWithPath: package.path)
            if let manifest = LocalPackageDependencies.manifestWithAComputedPackagePath(in: url) {
                let named = relative(manifest.path, to: root.canonicalPath)
                return Failure(reason: "\(named) depends on a local package by a path it can't read")
            }
            for folder in LocalPackageDependencies.localPackageFolders(namedBy: url) {
                let identity = identity(of: folder.path)
                let isAnotherPathToARoot = !roots.contains(folder.path)
                    && rootFolders.contains(folder.path.canonicalPath)
                guard !package.within.contains(identity), !isAnotherPathToARoot, read.insert(folder.path).inserted,
                      fileManager.fileExists(atPath: folder.path + "/Package.swift")
                else {
                    continue
                }
                listing.addPackage(at: folder.path)
                toRead.append((folder.path, package.within.union([identity])))
            }
        }
        return nil
    }

    /// The package at `path`: its folder, and the name it is reached by, which is how SwiftPM tells local packages
    /// apart. One it came through isn't followed again: through a link back to a folder above, each time round a
    /// circle is a new path, which SwiftPM refuses but a manifest can name in a branch that isn't taken.
    private static func identity(of path: FilePath) -> String {
        "\(path.canonicalPath)/\(path.lastPathComponent.lowercased())"
    }

    /// `path` with its `..` taken off, then the links in its folder resolved, but not one it ends in. Xcode takes two
    /// paths for one package or project when these match, so that a path through a linked folder names what the folder
    /// leads to, but one that is itself a link doesn't.
    static func withItsFolderResolved(_ path: FilePath) -> FilePath {
        let named = XcodeBuildConditions.lexicallyNormalized(path)
        return named.deletingLastPathComponent.canonicalPath + "/" + named.lastPathComponent
    }
}
