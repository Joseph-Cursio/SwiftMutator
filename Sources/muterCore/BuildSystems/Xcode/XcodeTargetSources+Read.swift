import Foundation

extension XcodeTargetSources {
    /// The workspace or project the test command opens, and the projects and local packages it opens with it.
    struct Opened {
        let container: (isWorkspace: Bool, path: FilePath)
        var projects: [FilePath] = []
        var packages: [FilePath] = []
    }

    /// What the project files read say: each project's file, what each non-test target compiles, the files each test
    /// target's Sources phases name, and the local packages, each of which counts whole or not at all.
    struct Read {
        var projects: XcodeTestReach.Projects = [:]
        /// Where xcodebuild reads each project (`whereXcodeReads(_:in:)`), by its path with its links resolved.
        var places: [FilePath: FilePath] = [:]
        var targets: [XcodeTargetKey: Listing] = [:]
        var testTargets: [XcodeTargetKey: Listing] = [:]
        /// The files that count whatever the scheme builds: those the exceptions of a synced folder give no target.
        var ofNoTarget = Listing()
        /// The local packages that the workspace, a project's folder reference or a synced folder opens, by the paths
        /// they are opened by, which count when something that counts uses them.
        var openedPackages: Set<FilePath> = []
        /// The local packages a project references, each by the ID of its reference, which count when a target that
        /// counts uses one of their products. By the path the reference names, which may lead through a link.
        var packageReferences: [XcodeTargetKey: FilePath] = [:]

        /// Records `reference`, by the object `key` names, and gives the project it is, which is read next.
        mutating func record(_ reference: Reference, as key: XcodeTargetKey) -> FilePath? {
            switch reference {
            case let .project(location):
                return location

            case let .packageReference(location):
                packageReferences[key] = location
                return nil

            case let .packageFolder(location):
                openedPackages.insert(XcodeBuildConditions.lexicallyNormalized(location))
                return nil
            }
        }

        /// What the targets `reach` names compile, or every target when it's nil, with the local packages they use and
        /// it names, and the files of non-test targets that the test targets reached compile themselves. The packages
        /// that those packages use are to be added (`addOpenedPackages(usedBy:of:)`).
        func listing(of reach: XcodeTestReach.Reach?) -> Listing {
            var everyTarget = Listing()
            for target in targets.values {
                everyTarget.merge(target)
            }
            var listing = ofNoTarget
            guard let reach else {
                listing.merge(everyTarget)
                for folder in openedPackages.union(packageReferences.values) {
                    listing.addPackage(at: folder)
                }
                return listing
            }
            for folder in packages(namedBy: reach).union(packagesUsed(by: reach)) {
                listing.addPackage(at: folder)
            }
            for (key, target) in targets where reach.targets.contains(key) {
                listing.merge(target)
            }
            for (key, target) in testTargets where reach.targets.contains(key) {
                listing.files.formUnion(Self.files(of: target).filter(everyTarget.contains))
            }
            return listing
        }

        /// Each Swift file `target` lists, as a file of its own or one in its folders.
        private static func files(of target: Listing) -> Set<FilePath> {
            var files = target.files
            for (folder, excluded) in target.folders {
                for path in FileManager.default.subpaths(atPath: folder) ?? []
                    where path.hasSuffix(".swift") && !excluded.contains(path) {
                    files.insert(folder + "/" + path)
                }
            }
            return files
        }
    }

    /// What an object of a project file references that has targets of its own: another project, a local package by
    /// a package reference, or one as a folder.
    enum Reference {
        case project(FilePath)
        case packageReference(FilePath)
        case packageFolder(FilePath)
    }
}
