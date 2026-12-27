import Foundation

/// Asks which local packages the package in a folder depends on as it is built, by their folders with links resolved:
/// a manifest may name one in a branch that isn't taken, and only one of a package's manifests is used. Nil when that
/// can't be told (`SwiftPackageSources.localPackagesInUse`).
typealias LocalPackagesInUse = @Sendable (_ folder: URL) async -> Set<FilePath>?

/// The local packages a project builds from outside its own folder: those its package manifests name with
/// `.package(path:)`, and its Xcode projects with a local package reference or as a folder, each by a literal path,
/// those the workspace or project it is built with opens, though git ignores that one, and those theirs name in turn.
/// SwiftMutator copies only the project, beside it, so a relative path names the same folder from the project and its
/// copy, and every session builds whatever that folder holds then. A path a manifest computes, and any other file
/// outside the project that a build or a test reads, isn't found.
///
/// The paths are read from a manifest's text, which doesn't say which of them are in effect. So SwiftPM is asked, but
/// only of a package whose text names a folder outside the project, as most don't. When it can't tell, every folder
/// named counts: one too many only tests mutants again, while one too few could keep a result that no longer holds.
enum LocalPackageDependencies {
    struct Dependency: Equatable {
        /// The package's folder, absolute and standardized.
        let url: URL
        /// Its path relative to the project, which starts with `../`.
        let relativePath: String
        /// Whether it is a package in the project that a link leads to, or names one there, or one by a path it
        /// computes, which may be: what a target of the project reaches by it isn't all in what the project's own
        /// packages say they depend on.
        var leadsIntoTheProject = false
    }

    /// The local packages outside `projectRoot` that the manifests among `paths`, relative to it, depend on, directly
    /// or through each other, sorted by path, less those that `inUse` says a package doesn't use, and those that
    /// `containers`, workspaces and projects, open, which a target can use without saying which package its product is
    /// from. git may ignore such a project, and those it opens (`projectFiles(openedBy:in:)`), as a tool generates
    /// many, so `paths` may not have them. The manifests are read in `builtRoot`, the project or its copy beside it,
    /// where the tests are built: a test plan's copy keeps the manifests the plan was made with. Those of `containers`,
    /// and of the projects they open, that `paths` doesn't have are read in `unlistedRoot`, if given. A package inside
    /// the project is listed with it, and a folder that holds the project, which also holds SwiftMutator's copy and
    /// logs, is left out, and so is one that holds no package, as one that isn't there.
    ///
    /// What a package reached through a link names is looked for from the link, as SwiftPM and Xcode do, so a package
    /// is followed from each path that leads to it, but listed once. One that nothing at or below leaves with a `..`
    /// leads to the same packages from each, so once it was followed from one, it isn't from another. The two roots
    /// have no links in their own paths, as the current folder's has none. The project's listing has a link in it by
    /// where it points, not by what is there, so one to a package outside is listed here, by the folder it points to. A
    /// link outside to a package in the project is listed too: the copy builds that one from the project.
    static func outside(
        _ projectRoot: URL,
        manifests paths: some Sequence<String>,
        readIn builtRoot: URL,
        openedBy containers: [(isWorkspace: Bool, path: FilePath)] = [],
        unlistedIn unlistedRoot: URL? = nil,
        inUse: @escaping LocalPackagesInUse
    ) async -> [Dependency] {
        var search = Search(projectRoot: projectRoot, builtRoot: builtRoot, inUse: inUse)
        for path in paths.filter(isManifest).sorted() {
            _ = await search.follow([builtRoot.appendingPathComponent(path)], within: [])
        }
        let roots = ContainerRoots(
            project: projectRoot,
            built: builtRoot,
            unlisted: unlistedRoot ?? builtRoot,
            listed: Set(paths)
        )
        for manifest in projectFiles(openedBy: containers, in: roots) {
            _ = await search.follow([manifest], within: [])
        }
        let workspaces = containers.filter(\.isWorkspace).map { roots.whereToRead($0.path) }
        for (folder, isAbsolute) in workspaces.flatMap(OutsideProjectCode.packages(openedByWorkspaceAt:)) {
            await search.follow(packageAt: folder, isAbsolute: isAbsolute)
        }
        let root = builtRoot.standardizedFileURL.pathComponents
        return search.found
            .sorted { $0.value.path < $1.value.path }
            .map { target, folder in
                Dependency(
                    url: folder,
                    relativePath: relativePath(of: folder.pathComponents, from: root),
                    leadsIntoTheProject: search.leadingIntoTheProject.contains(target)
                )
            }
    }

    /// Whether a link leads from `root` to the package in `folder`. SwiftPM builds what such a package names relative
    /// to the link, but describes it relative to where the link points, which can be another folder. A path in another
    /// case than the disk's isn't a link.
    static func isReachedThroughALink(_ folder: URL, from root: URL) -> Bool {
        let path = relativePath(
            of: folder.path.inTheCaseOnDisk.pathComponents,
            from: root.standardizedFileURL.path.inTheCaseOnDisk.pathComponents
        )
        let resolved = relativePath(
            of: URL(fileURLWithPath: folder.path.canonicalPath).pathComponents,
            from: URL(fileURLWithPath: root.path.canonicalPath).pathComponents
        )
        return path != resolved
    }

    /// The folders inside `projectRoot` that the manifests among `paths`, relative to it, name by an absolute path,
    /// through a link outside it too, by their paths relative to it, sorted. The copy's manifests name the same
    /// folders, in the project, so the copy builds them from there, unmutated, and its mutants in them are never built.
    /// Only the project's own manifests are read.
    static func namedByAbsolutePath(inside projectRoot: URL, manifests paths: some Sequence<String>) -> [String] {
        let folders = paths.filter(isManifest).flatMap { path in
            packageFolders(namedIn: projectRoot.appendingPathComponent(path)).filter(\.isAbsolute).map(\.url)
        }
        return Set(folders.compactMap { pathInProject(of: $0, at: projectRoot) }).sorted()
    }

    /// The path of `folder` relative to the project at `projectRoot`: as it is named, or, when a link outside the
    /// project leads into it, where it leads. Nil for one outside the project, and for the project itself.
    static func pathInProject(of folder: URL, at projectRoot: URL) -> String? {
        let named = (folder.path.inTheCaseOnDisk, projectRoot.standardizedFileURL.path.inTheCaseOnDisk)
        // Standardizing drops the `/private` of a path in `/private/tmp`, which `folder` may have.
        let namedInTheResolvedRoot = (named.0, projectRoot.path.canonicalPath)
        let resolved = (folder.path.canonicalPath, projectRoot.path.canonicalPath)
        return [named, namedInTheResolvedRoot, resolved].lazy.compactMap { path, root in
            let (components, rootComponents) = (path.pathComponents, root.pathComponents)
            return components.count > rootComponents.count && components.starts(with: rootComponents)
                ? relativePath(of: components, from: rootComponents)
                : nil
        }
        .first
    }

    /// `Package.swift`, `Package@swift-*.swift`, or an Xcode project's `project.pbxproj`.
    static func isManifest(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        guard let name = components.last else { return false }
        if name == "project.pbxproj" {
            return components.count >= 2 && components[components.count - 2].hasSuffix(".xcodeproj")
        }
        return name == "Package.swift" || name.hasPrefix("Package@swift-") && name.hasSuffix(".swift")
    }

    /// `components`' path from `root`'s, as `../` steps up and then down.
    static func relativePath(of components: [String], from root: [String]) -> String {
        let shared = zip(root, components).prefix { $0 == $1 }.count
        return (Array(repeating: "..", count: root.count - shared) + components.dropFirst(shared))
            .joined(separator: "/")
    }

    /// The folders the manifest at `manifest` names, standardized, and whether it names each by an absolute path: a
    /// package manifest's other paths are relative to its folder, and an Xcode project's to the folder that holds it,
    /// or that it says its paths start from.
    static func packageFolders(namedIn manifest: URL) -> [(url: URL, isAbsolute: Bool)] {
        packagePaths(namedIn: manifest).map { (folder(at: $0.path), $0.isAbsolute) }
    }

    /// A path by which a manifest names a local package.
    struct PackagePath {
        /// The path, from the root of the disk, with its `..` taken off by name.
        let path: FilePath
        let isAbsolute: Bool
        /// How many folders it climbs, at most, above the one it is relative to, though it may come back by name. Only
        /// what a package's manifest names is followed by this, so it is 0 for a folder of an Xcode project.
        let stepsOut: Int
    }

    /// The paths of the folders `packageFolders` gives, with their `..` taken off by name.
    static func packagePaths(namedIn manifest: URL) -> [PackagePath] {
        guard let text = try? String(contentsOf: manifest, encoding: .utf8) else { return [] }
        guard manifest.lastPathComponent != "project.pbxproj" else {
            return packagePaths(namedInProjectFile: text, at: manifest.path)
        }
        let base = manifest.deletingLastPathComponent().path
        return ManifestVisitor.reading(text).packagePaths.map { packagePath($0, from: base) }
    }

    /// The path a manifest names by `path`, from the folder `base`, which is itself named by an absolute path when
    /// `isAbsolute`.
    static func packagePath(_ path: String, from base: FilePath, isAbsolute: Bool = false) -> PackagePath {
        let expanded = path.expandingTildeInPath
        let startsFromTheRoot = expanded.hasPrefix("/")
        return PackagePath(
            path: XcodeBuildConditions.lexicallyNormalized(startsFromTheRoot ? expanded : base + "/" + expanded),
            isAbsolute: isAbsolute || startsFromTheRoot,
            stepsOut: stepsOut(of: expanded)
        )
    }

    /// How many folders `path` climbs, at most, above the one it is relative to: 1 for `../Core` and `a/../../b`.
    private static func stepsOut(of path: FilePath) -> Int {
        var (depth, least) = (0, 0)
        for step in path.split(separator: "/") where step != "." {
            depth += step == ".." ? -1 : 1
            least = min(least, depth)
        }
        return -least
    }

    /// The folder at `path`, standardized. Its `..` is taken off by name first, as SwiftPM and Xcode do:
    /// `standardizedFileURL` resolves every link in a path that holds a `..`.
    static func folder(at path: FilePath) -> URL {
        URL(fileURLWithPath: XcodeBuildConditions.lexicallyNormalized(path)).standardizedFileURL
    }

    /// The paths of the local packages the package manifests at the top of the folder at `path` name with
    /// `.package(path:)`, in the manifests' order, with their `..` taken off by name.
    static func localPackagePaths(namedBy path: FilePath) -> [FilePath] {
        packageManifests(in: URL(fileURLWithPath: path)).flatMap(packagePaths(namedIn:)).map(\.path)
    }

    /// A package manifest at the top of `folder` that depends on a local package by a path that isn't a literal one,
    /// as `.package(path: root + "/Core")` or `.package(path: "../\(name)")`, which `localPackagePaths(namedBy:)`
    /// can't follow; nil if none does.
    static func manifestWithAComputedPackagePath(in folder: URL) -> URL? {
        packageManifests(in: folder).first { manifest in
            guard let text = try? String(contentsOf: manifest, encoding: .utf8) else { return false }
            return ManifestVisitor.reading(text).computesAPackagePath
        }
    }

    /// The package manifests at the top of `folder`.
    static func packageManifests(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter(isManifest).sorted().map { folder.appendingPathComponent($0) }
    }
}
