import Foundation

/// The search for the packages in the project at `root` that a package in it depends on, at any depth.
///
/// It goes through a package outside the project too, when a link in the project leads to it: SwiftPM looks for the
/// packages that one names from the link, so they can be in the project. Of what is reached that way, only what can't
/// be described is left out, as the build may not use it: SwiftPM doesn't load what only such a package's tests use.
struct SwiftPackageSearch {
    let root: FilePath
    /// describe resolves the links in a package's own path, but not those in its local dependencies' paths, so
    /// every path is compared with its links resolved.
    let canonicalRoot: FilePath
    let configuration: MuterConfiguration

    private var packages: [SwiftPackageSources.Package] = []
    /// Each package's dependencies, or why it couldn't be described, by its folder in the project, or an absolute
    /// one outside it: one that a link gives two paths is described once.
    private var dependencies: [FilePath: Result<[FilePath], SwiftPackageSources.Failure>] = [:]
    /// The paths followed through a package outside the project, and those not, as only the first can be left out.
    private var followed: [Bool: FollowedPaths] = [:]

    /// What each package's manifests name, by its folder with its links resolved: one can have many paths.
    private var manifests: [FilePath: Manifests] = [:]

    /// What the manifests at the top of a package's folder name, by their text.
    private struct Manifests {
        /// The paths of local packages, as written.
        let paths: [String]
        /// Whether another path is computed, so that the text doesn't say what it names.
        let computesAPath: Bool
    }

    /// A path to follow.
    private struct Step {
        let path: FilePath
        /// The packages that led to it: through links, each time round a circle is a new path.
        var within: Set<String> = []
        /// Whether one of those is outside the project.
        var isThroughOutside = false
    }

    /// The paths followed. Links in packages that name each other can give one a path for every way there, which
    /// double with each package, so each package is followed by `FollowedPackages.limit` of its paths at most. The
    /// searches take the paths with the fewest packages on the way first, so it is the long ways round that are left.
    private struct FollowedPaths {
        private var paths: Set<FilePath> = []
        private var counts: [String: Int] = [:]

        /// Whether to follow `path`, which is then counted: false the second time, or past the limit.
        mutating func insert(_ path: FilePath) -> Bool {
            let count = counts[path.canonicalPath, default: 0]
            guard count < FollowedPackages.limit, paths.insert(path).inserted else { return false }
            counts[path.canonicalPath] = count + 1
            return true
        }
    }

    init(root: FilePath, testedBy configuration: MuterConfiguration) {
        self.root = root
        canonicalRoot = root.canonicalPath
        self.configuration = configuration
    }

    /// The package at `path` and those it depends on; without `followingDependencies`, it alone.
    mutating func packages(
        from path: FilePath,
        followingDependencies: Bool,
        process: ProcessFactory
    ) async -> Result<[SwiftPackageSources.Package], SwiftPackageSources.Failure> {
        var toFollow = [Step(path: path)]
        var next = 0
        while next < toFollow.count {
            let step = toFollow[next]
            next += 1
            // The package at `root`, too, when the tested one is in a folder of the project and depends on it.
            let identity = FollowedPackages.identity(of: step.path)
            guard !step.within.contains(identity),
                  followed[step.isThroughOutside, default: FollowedPaths()].insert(step.path),
                  let folder = folder(of: step)
            else {
                continue
            }
            let isOutside = folder.hasPrefix("/")
            switch await dependencies(ofPackageIn: folder, reachedFrom: step.path, process: process) {
            case let .success(named) where followingDependencies:
                toFollow += SwiftPackageSources.builtPaths(of: named, reachedFrom: step.path).map { built in
                    Step(
                        path: built,
                        within: step.within.union([identity]),
                        isThroughOutside: step.isThroughOutside || isOutside
                    )
                }

            case let .failure(failure) where !isOutside && !step.isThroughOutside:
                return .failure(failure)

            default:
                continue
            }
        }
        return .success(packages)
    }

    /// The folder of the package at the path of `step`: relative to the project, or an absolute one outside it; nil
    /// for one outside that can't lead to one in the project.
    private mutating func folder(of step: Step) -> FilePath? {
        if let inProject = SwiftPackageSources.projectPath(of: step.path, in: root, canonicalRoot: canonicalRoot) {
            return inProject
        }
        // Below one that does, each that names another may, and asking more of each would take as long as the search.
        let mayLeadThere = step.isThroughOutside
            ? isInTheProjectByName(step.path) && namesAPackage(step.path)
            : leadsIntoTheProject(step.path)
        return mayLeadThere ? step.path.canonicalPath : nil
    }

    /// Whether `path` starts from the project's folder, though a link in it may lead outside.
    private func isInTheProjectByName(_ path: FilePath) -> Bool {
        path.hasPrefix(root + "/") || path.hasPrefix(canonicalRoot + "/")
    }

    private mutating func namesAPackage(_ path: FilePath) -> Bool {
        if case let .success(known) = dependencies[path.canonicalPath] {
            return !known.isEmpty
        }
        let named = manifests(ofPackageAt: path)
        return named.computesAPath || !named.paths.isEmpty
    }

    private mutating func manifests(ofPackageAt path: FilePath) -> Manifests {
        let folder = path.canonicalPath
        if let known = manifests[folder] {
            return known
        }
        let read = LocalPackageDependencies.packageManifests(in: URL(fileURLWithPath: folder))
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map(ManifestVisitor.reading)
        let found = Manifests(
            paths: read.flatMap(\.packagePaths),
            computesAPath: read.contains(where: \.computesAPackagePath)
        )
        manifests[folder] = found
        return found
    }

    /// Whether the package outside the project at `path`, or one it depends on, names one in the project, or may, by
    /// a path it computes. Goes by the text of their manifests, as describing one takes seconds.
    private mutating func leadsIntoTheProject(_ path: FilePath) -> Bool {
        var searched = FollowedPaths()
        var toFollow = [path]
        var next = 0
        while next < toFollow.count {
            let reached = toFollow[next]
            next += 1
            guard searched.insert(reached), FileManager.default.fileExists(atPath: reached + "/Package.swift") else {
                continue
            }
            if SwiftPackageSources.projectPath(of: reached, in: root, canonicalRoot: canonicalRoot) != nil {
                return true
            }
            guard isInTheProjectByName(reached) else { continue }
            let named = manifests(ofPackageAt: reached)
            guard !named.computesAPath else { return true }
            toFollow += named.paths.map { LocalPackageDependencies.packagePath($0, from: reached).path }
        }
        return false
    }

    /// The paths of the packages that the one in `folder` depends on, as describe gives them. The first time, it is
    /// described, and added to `packages`, with those outside the project as seen from `path`.
    private mutating func dependencies(
        ofPackageIn folder: FilePath,
        reachedFrom path: FilePath,
        process: ProcessFactory
    ) async -> Result<[FilePath], SwiftPackageSources.Failure> {
        if let known = dependencies[folder] {
            return known
        }
        let described = await SwiftPackageSources.describe(
            folder: folder,
            in: root,
            testedBy: configuration,
            process: process
        )
        let named = described.map { $0.dependencies.compactMap(\.path) }
        dependencies[folder] = named
        if case let .success(description) = described {
            var found = SwiftPackageSources.package(
                inFolder: folder,
                describedAs: description,
                in: root,
                canonicalRoot: canonicalRoot
            )
            found.packagesOutside = SwiftPackageSources
                .builtPaths(of: description.dependencies.compactMap(\.path), reachedFrom: path)
                .filter { SwiftPackageSources.projectPath(of: $0, in: root, canonicalRoot: canonicalRoot) == nil }
            packages.append(found)
        }
        return named
    }
}
