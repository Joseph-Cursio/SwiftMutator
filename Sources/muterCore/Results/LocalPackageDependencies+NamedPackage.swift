import Foundation

extension LocalPackageDependencies {
    /// A local package that a manifest names.
    struct NamedPackage {
        /// Its folder by the path it was named by, which what it names is relative to.
        let url: URL
        /// Its folder with links resolved.
        let target: URL
        /// The folder to list it by; nil when the project's own listing has it.
        let listedAs: URL?
        /// Whether it was named by an absolute path.
        let isAbsolute: Bool
        /// How SwiftPM tells it apart.
        let identity: String
        let manifests: [URL]

        init(url: URL, target: URL, listedAs: URL?, isAbsolute: Bool) {
            self.url = url
            self.target = target
            self.listedAs = listedAs
            self.isAbsolute = isAbsolute
            identity = FollowedPackages.identity(of: url.path)
            manifests = packageManifests(in: url)
        }
    }

    /// Where the project and its copy, in that order, are, by the paths they were given and with links resolved.
    struct ProjectBounds {
        private let named: [[String]]
        private let resolved: [[String]]

        init(projectRoot: URL, builtRoot: URL) {
            named = [projectRoot, builtRoot].map { Self.named($0).pathComponents }
            resolved = [projectRoot, builtRoot].map { Self.resolved($0).pathComponents }
        }

        /// The package to follow in the folder `given`, by its name on disk: on a disk that ignores case, a manifest
        /// can name it in another. Nil when the folder holds the project, or is in it and not reached through a link:
        /// then the project's listing has its manifests. Nil too in another folder SwiftMutator makes beside the
        /// project, which one that Xcode syncs with a group can hold.
        func package(at given: URL, isAbsolute: Bool) -> NamedPackage? {
            let folder = Self.named(given)
            let target = Self.resolved(folder)
            let path = folder.pathComponents
            let targetPath = target.pathComponents
            let holdsTheProject = named.contains { $0.starts(with: path) }
                || resolved.contains { $0.starts(with: targetPath) }
            guard !holdsTheProject else { return nil }
            guard named.contains(where: { path.starts(with: $0) }) else {
                guard !isMadeBySwiftMutator(path, beside: named[0]),
                      !isMadeBySwiftMutator(targetPath, beside: resolved[0])
                else {
                    return nil
                }
                return NamedPackage(url: folder, target: target, listedAs: folder, isAbsolute: isAbsolute)
            }
            guard resolved.contains(where: { targetPath.starts(with: $0) }) else {
                return NamedPackage(url: folder, target: target, listedAs: target, isAbsolute: isAbsolute)
            }
            return path == targetPath
                ? nil
                : NamedPackage(url: folder, target: target, listedAs: nil, isAbsolute: isAbsolute)
        }

        /// Whether `path` is in a copy of `project`, or in another folder a run of one makes beside it.
        private func isMadeBySwiftMutator(_ path: [String], beside project: [String]) -> Bool {
            let folder = project.dropLast()
            guard path.count > folder.count, path.starts(with: folder), let projectName = project.last else {
                return false
            }
            let name = path[folder.count]
            return name.hasSuffix(MutatedProjectNames.unindexedSuffix)
                && MutatedProjectNames.copySuffixes.contains {
                    MutatedProjectNames.isLeftover(name, of: projectName + $0)
                }
        }

        /// Whether a link leads from the copy to `package`, as `isReachedThroughALink(_:from:)` says, but from what is
        /// known of it.
        func isReachedThroughALink(_ package: NamedPackage) -> Bool {
            relativePath(of: package.url.pathComponents, from: named[named.count - 1])
                != relativePath(of: package.target.pathComponents, from: resolved[resolved.count - 1])
        }

        /// Whether `folder` is the project, its copy, or in one of them, with its links resolved.
        func contain(_ folder: URL) -> Bool {
            let path = Self.resolved(folder).pathComponents
            return resolved.contains { path.starts(with: $0) }
        }

        private static func named(_ folder: URL) -> URL {
            URL(fileURLWithPath: folder.standardizedFileURL.path.inTheCaseOnDisk)
        }

        private static func resolved(_ folder: URL) -> URL {
            URL(fileURLWithPath: folder.path.canonicalPath).standardizedFileURL
        }
    }
}
