import Foundation

/// Tells whether a local package outside the project compiles the project's own source files, and which, through a
/// symbolic link or in a folder of its own that is in the project: what a target of the project reaches by such a
/// package isn't all in what the project's own packages say they depend on, and a test plan's copy doesn't hold it as
/// it is built.
struct ProjectSourcesUsedOutside {
    let project: URL
    /// SwiftMutator's copy of the project, where the packages are described.
    private let copy: URL
    let linksOnDisk = LinksOnDisk()

    init(project: URL, copy: URL) {
        self.project = project
        self.copy = copy
    }

    /// Whether one of the packages at `folders` does, or one that these name, at any depth. One in a folder that holds
    /// the project counts as any other, though `LocalPackageDependencies.outside` leaves it out. Every package named
    /// counts, used or not: one too many only tests results again. A link in a folder that another link leads to isn't
    /// followed, unless that folder is one of its targets' too.
    func areThere(inPackagesAt folders: [FilePath]) -> Bool {
        var toFollow = folders
        var followed: Set<FollowedPackage> = []
        while let folder = toFollow.popLast() {
            let url = URL(fileURLWithPath: folder)
            guard !LocalPackageDependencies.packageManifests(in: url).isEmpty else { continue }
            let named = LocalPackageDependencies.localPackagePaths(namedBy: folder)
            let package = FollowedPackage(folder: folder.canonicalPath, named: Set(named.map(\.canonicalPath)))
            guard followed.insert(package).inserted else { continue }
            // It may be in the project when the manifest computes its path.
            if LocalPackageDependencies.manifestWithAComputedPackagePath(in: url) != nil
                || package.named.contains(where: isInTheProject)
                || compilesTheProjectsSources(package.folder) {
                return true
            }
            toFollow += named
        }
        return false
    }

    /// A package, with the folders of those it names, all with their links resolved. What a package names is relative
    /// to the path that led to it, so one that a link gives two paths can name others by each. As there are only so
    /// many folders, links that go round in a circle come to an end.
    struct FollowedPackage: Hashable {
        let folder: FilePath
        let named: Set<FilePath>
    }

    private func isInTheProject(_ folder: FilePath) -> Bool {
        roots.contains { Self.isAt(folder, orIn: $0) }
    }

    /// Whether a target of the package at `folder`, a path without links, has the project's source files among its own.
    private func compilesTheProjectsSources(_ folder: FilePath) -> Bool {
        targetFolders(ofPackageIn: folder).contains { target in
            // The folder itself can be one that a link in its path leads to.
            roots.contains { mayHaveSources(target.path, ofTheProjectIn: $0) || target.holds($0) }
                || linksOnDisk.links(in: target.path).filter(target.holds).contains { link in
                    LinksOnDisk.steps(fromLinkAt: link).contains { place in
                        roots.contains { mayHaveSources(place, ofTheProjectIn: $0) || Self.isAt($0, orIn: place) }
                    }
                }
        }
    }

    /// The folders of the targets that the project can build, with their links resolved: the whole package's when its
    /// manifests don't say.
    func targetFolders(ofPackageIn folder: FilePath) -> [PackageDeclarations.TargetFolder] {
        guard let declared = PackageDeclarations(ofPackageIn: folder)?.otherTargetFolders else {
            return [.init(path: folder, excluded: [])]
        }
        return declared.map { .init(path: $0.path.canonicalPath, excluded: $0.excluded) }
    }

    /// Whether `place` is a Swift file or a folder in the project. A change to any other file has every result tested
    /// again, whatever leads to it.
    private func mayHaveSources(_ place: FilePath, ofTheProjectIn root: FilePath) -> Bool {
        var isFolder: ObjCBool = false
        return place.hasPrefix(root + "/") && (
            place.hasSuffix(".swift") || FileManager.default.fileExists(atPath: place, isDirectory: &isFolder)
                && isFolder.boolValue
        )
    }

    /// The project's folder, and its copy's, with their links resolved.
    private var roots: [FilePath] {
        [project.path.canonicalPath, copy.path.canonicalPath]
    }

    static func isAt(_ path: FilePath, orIn folder: FilePath) -> Bool {
        path == folder || path.hasPrefix(folder + "/")
    }
}
