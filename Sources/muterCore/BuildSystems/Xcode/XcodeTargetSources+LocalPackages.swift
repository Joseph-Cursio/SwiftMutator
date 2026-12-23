import Foundation

extension XcodeTargetSources {
    /// Adds to `listing` the local packages its packages depend on, at any depth (`DependencySearch`). A package at one
    /// of `roots`, the paths the workspace opens packages by, or a project as a folder, is a root package: Xcode builds
    /// it there in place of any other path to the same folder, so the folder is followed from those paths alone. Nil
    /// when they're added, or why one can't be followed.
    static func addLocalPackagesTheyDependOn(
        to listing: inout Listing,
        roots: Set<FilePath>,
        fileManager: FileSystemManager,
        root: FilePath
    ) -> Failure? {
        let rootFolders = Set(roots.map(\.canonicalPath))
        let named = listing.packagePaths.filter { roots.contains($0) || !rootFolders.contains($0.canonicalPath) }
        var search = DependencySearch(roots: roots, rootFolders: rootFolders, fileManager: fileManager, root: root)
        do {
            for path in named.sorted() where fileManager.fileExists(atPath: path + "/Package.swift") {
                try search.follow(path, within: [])
            }
        } catch {
            return error
        }
        for path in search.found {
            listing.addPackage(at: path)
        }
        return nil
    }

    /// A package a manifest names, by the path it names it by, and how SwiftPM tells it apart.
    private struct NamedPackage {
        let path: FilePath
        let identity: String
    }

    /// Finds the local packages that manifests name with `.package(path:)`, at any depth: Xcode builds them too, though
    /// no project names them. Each manifest is read by the path its package was named by, as SwiftPM looks for what it
    /// names from there, through a link too.
    private struct DependencySearch {
        let roots: Set<FilePath>
        let rootFolders: Set<FilePath>
        let fileManager: FileSystemManager
        let root: FilePath
        private(set) var found: Set<FilePath> = []
        private var followed = FollowedPackages()
        /// The packages each one read names, by its path: one followed again needn't be read again.
        private var named: [FilePath: [NamedPackage]] = [:]

        init(roots: Set<FilePath>, rootFolders: Set<FilePath>, fileManager: FileSystemManager, root: FilePath) {
            self.roots = roots
            self.rootFolders = rootFolders
            self.fileManager = fileManager
            self.root = root
        }

        /// Follows the package at `path`, reached through the packages `within`, unless it was from there, and gives
        /// those it stopped at (`FollowedPackages`). Fails when it can't follow one.
        @discardableResult
        mutating func follow(_ path: FilePath, within: Set<String>) throws(Failure) -> Set<String> {
            if let stops = followed.stops(below: path, within: within) {
                return stops
            }
            let identity = FollowedPackages.identity(of: path)
            let way = within.union([identity])
            var stopped: Set<String> = []
            for package in try packages(namedAt: path) {
                guard !way.contains(package.identity) else {
                    stopped.insert(package.identity)
                    continue
                }
                found.insert(package.path)
                try stopped.formUnion(follow(package.path, within: way))
            }
            stopped.remove(identity)
            followed.follow(path, stoppingAt: stopped)
            return stopped
        }

        /// The local packages that the manifests of the one at `path` name, but another path to one at `roots`.
        private mutating func packages(namedAt path: FilePath) throws(Failure) -> [NamedPackage] {
            if let read = named[path] {
                return read
            }
            let url = URL(fileURLWithPath: path)
            if let manifest = LocalPackageDependencies.manifestWithAComputedPackagePath(in: url) {
                let manifestPath = relative(manifest.path, to: root.canonicalPath)
                throw Failure(reason: "\(manifestPath) depends on a local package by a path it can't read")
            }
            let packages = LocalPackageDependencies.localPackageFolders(namedBy: url)
                .map(\.path)
                .filter { roots.contains($0) || !rootFolders.contains($0.canonicalPath) }
                .filter { fileManager.fileExists(atPath: $0 + "/Package.swift") }
                .map { NamedPackage(path: $0, identity: FollowedPackages.identity(of: $0)) }
            named[path] = packages
            return packages
        }
    }

    /// `path` with its `..` taken off, then the links in its folder resolved, but not one it ends in. Xcode takes two
    /// paths for one package or project when these match, so that a path through a linked folder names what the folder
    /// leads to, but one that is itself a link doesn't.
    static func withItsFolderResolved(_ path: FilePath) -> FilePath {
        let named = XcodeBuildConditions.lexicallyNormalized(path)
        return named.deletingLastPathComponent.canonicalPath + "/" + named.lastPathComponent
    }
}
