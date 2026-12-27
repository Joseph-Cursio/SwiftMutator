import Foundation

/// Tells which files of the local packages outside the project are only those packages' own tests. The project's tests
/// don't build them, so a reuse leaves their changes out. It is for the changes between two trees of the project's
/// files.
///
/// Such a file is in the folder of a target that its package's manifest declares as a test target. No other target may
/// have it in its folder too, and no link may lead to it, as from a library's sources. Whatever can't be told isn't
/// taken for a test: one too few only tests results again, while one too many keeps wrong ones. What a target reads by
/// a path that only its code or its settings give, as a header in a test target's folder, isn't seen, nor is what a
/// target of the project, or of another package, names there by its own path or an Xcode project's file reference.
///
/// Every folder with a package manifest in it counts as a package, not only those the project is known to build: one
/// that another package holds may be named by a path that manifest computes, or be gone since the recorded session. So
/// a package that is a fixture of another's tests counts too.
final class OutsidePackageTests {
    /// By their paths relative to the project, which start with `../`.
    private let packageFolders: Set<String>
    /// The symbolic links of both trees, in the project and outside it.
    private let links: Set<String>
    /// Where the file at a path relative to the project is.
    private let location: (String) -> FilePath
    private let linksOnDisk: LinksOnDisk
    /// Whether a run may test the packages themselves, with the project's code in them (`init`).
    private let mayBeRun: Bool
    /// What each package asked about declares; nil for one whose manifests don't say.
    private var targets: [String: Targets?] = [:]
    /// Where `links` lead, and the other links there are in the project and the packages, as git may ignore one, so
    /// that no tree has it. One that is a package's folder is left out: that package's manifest is asked.
    private lazy var linked: Set<FilePath> = {
        let folders = Set(packageFolders.map { Self.withItsFolderResolved(location($0)) })
        let onDisk = packageFolders.union([""]).flatMap { linksOnDisk.links(in: location($0).canonicalPath) }
        let all = Set(links.map { Self.withItsFolderResolved(location($0)) }).union(onDisk)
        return Set(all.subtracting(folders).map(Self.destination(ofLinkAt:)))
    }()

    /// `swift test` runs the tests of the project's own package alone. Another build system may run an outside
    /// package's too, as an Xcode scheme can. They can test the project's code only if the project has a package for
    /// theirs to depend on, and then none is told from the project's tests.
    init(
        in trees: [ProjectTree],
        testedBy buildSystem: BuildSystem,
        linksOnDisk: LinksOnDisk = LinksOnDisk(),
        location: @escaping (String) -> FilePath
    ) {
        self.location = location
        self.linksOnDisk = linksOnDisk
        mayBeRun = buildSystem != .swift && trees.contains { tree in
            tree.files.keys.contains { !Self.isOutside($0) && Self.isPackageManifest($0) }
        }
        packageFolders = Set(
            trees.flatMap(\.files.keys)
                .filter { Self.isOutside($0) && Self.isPackageManifest($0) }
                .map(\.deletingLastPathComponent)
        )
        links = Set(trees.flatMap { $0.files.filter { $0.value.hasPrefix(ProjectTree.linkPrefix) }.keys })
    }

    /// Whether `path`, relative to the project, is outside it.
    static func isOutside(_ path: String) -> Bool {
        path.hasPrefix("../")
    }

    /// Whether `path` is a package's manifest: an Xcode project's isn't one.
    private static func isPackageManifest(_ path: String) -> Bool {
        path.hasSuffix(".swift") && LocalPackageDependencies.isManifest(path)
    }

    /// Whether the file at `path`, relative to the project, is one of a package's own tests: of the innermost package
    /// that holds it, as one around that may have a target there too. A link never is: it may be a package's folder,
    /// which leads to another package once it is pointed elsewhere. Nor is a manifest, which says what the package's
    /// libraries are built from, even in the folder of a test target at the package's root.
    func contains(_ path: String) -> Bool {
        guard !mayBeRun, Self.isOutside(path), !links.contains(path), !Self.isPackageManifest(path) else {
            return false
        }
        let packages = packages(holding: path)
        let declared = packages.compactMap(targets(ofPackageIn:))
        // As the disk spells it, which git may not. The file itself may be gone.
        let file = ProjectTree.resolved(location(path))
        guard let innermost = declared.first, declared.count == packages.count,
              innermost.tests.contains(where: { Self.isAt(file, orIn: $0) }),
              !declared.contains(where: { $0.mayBuild(file) }),
              let outermost = packages.last.map({ location($0).canonicalPath })
        else {
            return false
        }
        // A link to the package as a whole, or to a folder around it, shows the package, whose manifest still decides.
        return !linked.union(declared.flatMap(\.linkedFromSources)).contains { place in
            Self.isAt(file, orIn: place) && !Self.isAt(outermost, orIn: place)
        }
    }

    /// The packages that hold the file at `path`, the innermost first.
    private func packages(holding path: String) -> [String] {
        sequence(first: path.deletingLastPathComponent, next: \.deletingLastPathComponent)
            .prefix { !$0.isEmpty }
            .filter(packageFolders.contains)
    }

    private func targets(ofPackageIn folder: String) -> Targets? {
        if let known = targets[folder] {
            return known
        }
        let found = PackageDeclarations(ofPackageIn: location(folder).canonicalPath)
            .flatMap { Targets($0, linksOnDisk: linksOnDisk) }
        targets[folder] = .some(found)
        return found
    }

    private static func isAt(_ file: FilePath, orIn place: FilePath) -> Bool {
        file == place || file.hasPrefix(place + "/")
    }

    /// `path` with the links in its folder's path resolved, but not `path` itself, should it be one.
    private static func withItsFolderResolved(_ path: FilePath) -> FilePath {
        path.deletingLastPathComponent.canonicalPath + "/" + path.lastPathComponent
    }

    /// Where the link at `path` leads, with the links in that resolved. What it leads to may be gone.
    private static func destination(ofLinkAt path: FilePath) -> FilePath {
        guard !FileManager.default.fileExists(atPath: path),
              let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: path)
        else {
            return path.canonicalPath
        }
        let folder = path.deletingLastPathComponent.canonicalPath
        return ProjectTree.resolved(destination.hasPrefix("/") ? destination : folder + "/" + destination)
    }

    /// The targets of a package, by their folders, absolute, with their links resolved.
    private struct Targets {
        /// The folders of its test targets.
        let tests: Set<FilePath>
        private let others: [PackageDeclarations.TargetFolder]
        /// Where the links in its other targets' folders lead, even one that is a package's folder.
        let linkedFromSources: Set<FilePath>

        /// Nil when the manifests don't say what the targets are.
        init?(_ declarations: PackageDeclarations, linksOnDisk: LinksOnDisk) {
            guard let ofTests = declarations.testTargetFolders, let ofOthers = declarations.otherTargetFolders else {
                return nil
            }
            tests = Set(ofTests.map(\.canonicalPath))
            others = ofOthers.map { .init(path: $0.path.canonicalPath, excluded: $0.excluded) }
            linkedFromSources = Set(others.flatMap { target in
                linksOnDisk.links(in: target.path).filter(target.holds).map(destination(ofLinkAt:))
            })
        }

        /// Whether a target that isn't a test target may build `file`, or read it as a resource, as the file is in its
        /// folder and it doesn't exclude it.
        func mayBuild(_ file: FilePath) -> Bool {
            others.contains { $0.holds(file) }
        }
    }
}
