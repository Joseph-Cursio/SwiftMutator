import Foundation

extension ProjectSourcesUsedOutside {
    /// The files and folders in the project that the packages at `folders` build from there, or that these name do, at
    /// any depth, by their paths relative to the project, sorted; an empty one alone for the project itself. A test
    /// plan's copy holds them as they were when the plan was made, but such a package builds them as they are.
    ///
    /// They are those that a link among the files of a target the project can build leads to, by each link on the way
    /// that is in the project, and those that the links in a folder among them do, wherever in the project or in one of
    /// the packages that folder is; a target's folder that is in the project, as when a link leads to it, or
    /// the package's folder holds the project; what a link
    /// in place of a package's manifest leads to; and a package in the project that one outside names by a path that
    /// isn't a link's. One at `folders` itself is left out: it is listed by the link that leads to it. What a target
    /// reads by a path that only its code or its settings give isn't seen.
    func placesInTheProject(builtByPackagesAt folders: [FilePath]) -> [String] {
        let root = project.path.canonicalPath
        let listed = Set(folders.map(\.canonicalPath))
        var toFollow = folders
        var followed: Set<FollowedPackage> = []
        var places: Set<FilePath> = []
        var linked: Set<FilePath> = []
        while let folder = toFollow.popLast() {
            let manifests = LocalPackageDependencies.packageManifests(in: URL(fileURLWithPath: folder))
            guard !manifests.isEmpty else { continue }
            let named = LocalPackageDependencies.localPackagePaths(namedBy: folder)
            let package = FollowedPackage(folder: folder.canonicalPath, named: Set(named.map(\.canonicalPath)))
            guard followed.insert(package).inserted else { continue }
            toFollow += named
            if Self.isAt(package.folder, orIn: root), !listed.contains(package.folder) {
                places.insert(package.folder)
            }
            linked.formUnion(manifests.flatMap { Self.steps(from: $0.path) })
            for target in targetFolders(ofPackageIn: package.folder) {
                if isAPlaceOfItsOwn(target, ofThePackageAt: package.folder) {
                    places.insert(target.path)
                }
                linked.formUnion(linksOnDisk.links(in: target.path).filter(target.holds).flatMap(Self.steps(from:)))
            }
        }
        places.formUnion(followingLinks(in: linked, within: Set(followed.map(\.folder)).union([root])))
        // All the others are in the project itself.
        guard !places.contains(where: { Self.isAt(root, orIn: $0) }) else { return [""] }
        return places.filter { Self.isAt($0, orIn: root) }.map { String($0.dropFirst(root.count + 1)) }.sorted()
    }

    /// Whether the folder of `target` counts besides the package at `folder`, which counts whole when it is in the
    /// project. One around the project can have a target there, or one that holds the project, unless it excludes it.
    private func isAPlaceOfItsOwn(
        _ target: PackageDeclarations.TargetFolder,
        ofThePackageAt folder: FilePath
    ) -> Bool {
        let root = project.path.canonicalPath
        guard !Self.isAt(root, orIn: target.path) else { return target.holds(root) }
        return Self.isAt(root, orIn: folder) || !Self.isAt(target.path, orIn: folder)
    }

    /// `linked`, with where the links in the folders among them lead, step by step, at any depth. Only a folder in one
    /// of `roots`, the project and the packages, is looked in: another can be as large as a whole disk. Nor is one that
    /// holds the project, whose files all count then.
    private func followingLinks(in linked: Set<FilePath>, within roots: Set<FilePath>) -> Set<FilePath> {
        let root = project.path.canonicalPath
        var found = linked
        var toLookIn = Array(linked)
        while let place = toLookIn.popLast() {
            guard !Self.isAt(root, orIn: place), roots.contains(where: { Self.isAt(place, orIn: $0) }) else { continue }
            let further = Set(linksOnDisk.links(in: place).flatMap(Self.steps(from:))).subtracting(found)
            toLookIn += further
            found.formUnion(further)
        }
        return found
    }

    /// Where the link at `path` leads, step by step; nothing for a file that isn't a link.
    private static func steps(from path: FilePath) -> [FilePath] {
        guard (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil else { return [] }
        return LinksOnDisk.steps(fromLinkAt: path)
    }
}
