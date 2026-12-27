import Foundation

extension LocalPackageDependencies {
    /// The search of `outside`, from one manifest to the packages it names, and on to theirs.
    struct Search {
        let builtRoot: URL
        let inUse: LocalPackagesInUse
        let bounds: ProjectBounds
        /// Each package to list, by its folder with links resolved.
        private(set) var found: [String: URL] = [:]
        /// Those of `found` that lead into the project (`Dependency.leadsIntoTheProject`), from any path to them.
        private(set) var leadingIntoTheProject: Set<String> = []
        /// The packages followed, by path, and by place when all below them is in them (`placeKey(of:)`).
        private var followed = FollowedPackages()
        /// What was found below each path followed, but for what it stopped at.
        private var below: [FilePath: Below] = [:]
        /// What `inUse` said of each folder asked about: a package with several manifests is asked about once.
        private var answers: [URL: Set<FilePath>?] = [:]
        /// The packages in use, by the paths they were named by: asking takes seconds, and isn't needed of a package
        /// that names no others.
        private var knownInUse: Set<FilePath> = []
        /// What each manifest read names: one followed again needn't be read again.
        private var named: [URL: Names] = [:]

        init(projectRoot: URL, builtRoot: URL, inUse: @escaping LocalPackagesInUse) {
            self.builtRoot = builtRoot
            self.inUse = inUse
            bounds = ProjectBounds(projectRoot: projectRoot, builtRoot: builtRoot)
        }

        /// Follows the package in `folder`, if there is one outside the project, that is built whatever names it.
        mutating func follow(packageAt folder: URL, isAbsolute: Bool) async {
            guard let package = bounds.package(at: folder, isAbsolute: isAbsolute), !package.manifests.isEmpty,
                  whatIsKnown(below: package, within: []) == nil
            else {
                return
            }
            _ = await whatIsBelow(package, within: [])
        }

        /// Follows the packages that `manifests`, a package's, name and use, but those that led to it, `within`, its
        /// own among them, which it stops at and gives back (`FollowedPackages`). SwiftPM refuses most such circles,
        /// but not one through a package no target uses, nor one in a branch that isn't taken.
        mutating func follow(_ manifests: [URL], within: Set<String>) async -> Below {
            var result = Below()
            for manifest in manifests {
                let names = readNames(in: manifest)
                result.sharedFolders = min(result.sharedFolders, names.sharedFolders)
                result.stopped.formUnion(names.packages.map(\.identity).filter(within.contains))
                result.isCutShort = result.isCutShort || names.areCutShort
                var toFollow: [NamedPackage] = []
                for package in names.packages where !within.contains(package.identity) {
                    if let known = whatIsKnown(below: package, within: within) {
                        result.add(known, below: package)
                    } else {
                        toFollow.append(package)
                    }
                }
                if !toFollow.allSatisfy({ knownInUse.contains($0.url.path) }) {
                    let used = await packagesUsed(by: manifest)
                    toFollow = toFollow.filter { used?.contains($0.url.path.canonicalPath) ?? true }
                    knownInUse.formUnion(toFollow.map(\.url.path))
                }
                for package in toFollow {
                    // Following those before it may have led to it.
                    if let known = whatIsKnown(below: package, within: within) {
                        result.add(known, below: package)
                    } else {
                        result.add(await whatIsBelow(package, within: within), below: package)
                    }
                }
            }
            return result
        }

        /// What is below `package`, when it was followed from the same path.
        private func whatIsKnown(below package: NamedPackage, within: Set<String>) -> Below? {
            let path = package.url.path
            guard var known = below[path], let stops = followed.stops(below: path, within: within) else { return nil }
            known.stopped = stops
            return known
        }

        /// Lists `package`, and follows it, unless it was followed by another path to its place: then what is below it
        /// is listed already, by its paths from there.
        private mutating func whatIsBelow(_ package: NamedPackage, within: Set<String>) async -> Below {
            list(package)
            let path = package.url.path
            let place = placeKey(of: package)
            if let visit = followed.visit(to: place, within: within, from: { PathDepth(of: path) }) {
                let known = Below(stopped: visit.stopped, isCutShort: visit.cutShortAt != nil)
                record(known, below: path)
                return known
            }
            var further = await follow(package.manifests, within: within.union([package.identity]))
            further.stopped.remove(package.identity)
            record(further, below: path)
            if further.sharedFolders >= package.url.pathComponents.count {
                let cutShortAt = further.isCutShort ? PathDepth(of: path) : nil
                followed.follow(place, cameTo: .init(stopped: further.stopped, cutShortAt: cutShortAt))
            }
            return further
        }

        private mutating func record(_ found: Below, below path: FilePath) {
            followed.follow(path, stoppingAt: found.stopped)
            below[path, default: Below()].merge(found)
        }

        /// What tells `package` apart from any other with something else below it, whatever path led to it, when no
        /// path at or below it climbs out of its folder with `..`: where it is, with links resolved, and the name it
        /// is reached by. Whether that path is in the project, or has a link in it, changes how what is below it is
        /// listed, and whether SwiftPM can tell what it uses. All below a package reached through a link is too, as
        /// the project's own path has none. Not a path, as it starts with no `/`.
        private func placeKey(of package: NamedPackage) -> String {
            let isListedByItsPath = package.listedAs?.path == package.url.path
            return "\(isListedByItsPath) \(bounds.isReachedThroughALink(package)) \(package.identity)"
        }

        private mutating func readNames(in manifest: URL) -> Names {
            if let read = named[manifest] {
                return read
            }
            let folderCount = manifest.deletingLastPathComponent().path.pathComponents.count
            var result = Names()
            result.areCutShort = isTooDeepToOpen(manifest.path)
            for path in packagePaths(namedIn: manifest) {
                if !path.isAbsolute {
                    result.sharedFolders = min(result.sharedFolders, folderCount - path.stepsOut)
                }
                let folder = folder(at: path.path)
                if let package = bounds.package(at: folder, isAbsolute: path.isAbsolute), !package.manifests.isEmpty {
                    result.packages.append(package)
                } else if !path.isAbsolute, isTooDeepToOpen(folder.path + "/Package.swift") {
                    result.areCutShort = true
                }
            }
            named[manifest] = result
            return result
        }

        /// Lists `package` at the least of the paths it was followed or named by.
        private mutating func list(_ package: NamedPackage) {
            guard let place = package.listedAs else { return }
            let target = package.target.path
            found[target] = found[target].map { $0.path < place.path ? $0 : place } ?? place
            let leadsIntoTheProject = bounds.contain(package.target)
                || package.manifests.contains { packageFolders(namedIn: $0).map(\.url).contains(where: bounds.contain) }
                || manifestWithAComputedPackagePath(in: package.url) != nil
            if leadsIntoTheProject {
                leadingIntoTheProject.insert(target)
            }
        }

        /// What `inUse` says of the package whose manifest is at `manifest`; nil when every package it names counts, as
        /// for an Xcode project, which has no branches.
        private mutating func packagesUsed(by manifest: URL) async -> Set<FilePath>? {
            guard manifest.lastPathComponent != "project.pbxproj" else { return nil }
            let package = manifest.deletingLastPathComponent().standardizedFileURL
            if let answer = answers[package] {
                return answer
            }
            let canBeTold = !isReachedThroughALink(package, from: builtRoot) && !looksBeyondItsText(package)
            let used = canBeTold ? await inUse(package) : nil
            answers[package] = .some(used)
            return used
        }
    }

    /// What a manifest names.
    private struct Names {
        /// The packages there are of those it names, but those that `ProjectBounds` leaves out.
        var packages: [NamedPackage] = []
        /// How many folders, from the root of the disk, all its relative paths keep to, those to packages that aren't
        /// there too.
        var sharedFolders = Int.max
        /// Whether the manifest's path, or a relative one in it, is too deep to open: by a path to the manifest that
        /// isn't as deep, there may be more.
        var areCutShort = false
    }

    /// What a search found below a package, but for the packages, which are listed as they are found.
    struct Below {
        /// The packages it stopped at, by `FollowedPackages.identity(of:)`.
        var stopped: Set<String> = []
        /// How many folders, from the root of the disk, every path there that starts from the package keeps to. When
        /// these are all of the package's own, each path leads to the same place whatever link led to the package.
        var sharedFolders = Int.max
        /// Whether a path there that starts from the package was too deep to open.
        var isCutShort = false

        /// Adds what is below `package`. What an absolute path leads to is the same from anywhere, and so is what is
        /// too deep to open from there.
        mutating func add(_ other: Self, below package: NamedPackage) {
            merge(package.isAbsolute ? Self(stopped: other.stopped) : other)
        }

        mutating func merge(_ other: Self) {
            stopped.formUnion(other.stopped)
            sharedFolders = min(sharedFolders, other.sharedFolders)
            isCutShort = isCutShort || other.isCutShort
        }
    }

    /// Whether the system refuses to open `path` for the links in it, or for its length (`PathDepth`).
    private static func isTooDeepToOpen(_ path: FilePath) -> Bool {
        var info = stat()
        return stat(path, &info) != 0 && [ELOOP, ENAMETOOLONG].contains(errno)
    }
}
