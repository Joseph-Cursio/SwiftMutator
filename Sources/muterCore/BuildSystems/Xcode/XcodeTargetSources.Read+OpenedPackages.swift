import Foundation

/// Which of the local packages xcodebuild opens it builds: one is built when a target that is built uses a product of
/// its, when the scheme or a test plan names it, when a package that is built depends on it, or when it stands in for a
/// remote package something uses. Opening one builds nothing, as Xcode 27.3 was seen to do.
extension XcodeTargetSources.Read {
    /// The packages a scheme or test plan names, by the paths the workspace or a project opens them by: Xcode builds
    /// one only if something opens it. It takes the two for one when their paths match with the links in their folders
    /// resolved, so not when one is itself a link to the other.
    func packages(namedBy reach: XcodeTestReach.Reach) -> Set<FilePath> {
        let named = Set(reach.packages.map(XcodeTargetSources.withItsFolderResolved))
        return everyPackage.filter { named.contains(XcodeTargetSources.withItsFolderResolved($0)) }
    }

    /// The packages whose products the targets `reach` names use. A product said to be of no package is looked for by
    /// its name in the manifests. When none declares it, every package counts, as it may be of one they depend on.
    func packagesUsed(by reach: XcodeTestReach.Reach) -> Set<FilePath> {
        let used = XcodeTestReach.productsUsed(by: reach.targets, in: projects)
        var packages: Set<FilePath> = []
        for (reference, folder) in packageReferences
            where used.references.contains(reference) || resolvesWithoutATarget(reference, at: folder) {
            packages.insert(folder)
        }
        guard !used.unplaced.isEmpty else { return packages }
        let declarations = everyPackage.map { (path: $0, declared: PackageDeclarations(ofPackageIn: $0)) }
        for product in used.unplaced {
            let declaring = declarations.filter { $0.declared?.declares(product: product) ?? false }
            guard !declaring.isEmpty else { return everyPackage }
            // One that computes its products' names may have it in place of those that seem to.
            let computing = declarations.filter { $0.declared?.computesAProduct ?? true }
            packages.formUnion((declaring + computing).map(\.path))
        }
        return packages
    }

    /// Adds to `listing` the opened packages that those it lists use, and gives whether there were any. Xcode builds an
    /// opened package in place of any other of its name, which is its folder's, in any case: another folder a manifest
    /// names, or a remote package. So one of the name of a package listed, or of one a manifest there names, counts,
    /// and every one does when a remote package is used, whose own manifest, which can name any, can't be read here.
    func addOpenedPackages(usedBy listing: inout XcodeTargetSources.Listing, of reach: XcodeTestReach.Reach) -> Bool {
        let listed = listing.packagePaths
        let left = openedPackages.subtracting(listed)
        guard !left.isEmpty else { return false }
        let usesARemotePackage = XcodeTestReach.productsUsed(by: reach.targets, in: projects).areOfARemotePackage
            || listed.contains { PackageDeclarations(ofPackageIn: $0)?.dependsOnARemotePackage ?? false }
        let used = listed.union(listed.flatMap(LocalPackageDependencies.localPackagePaths(namedBy:)))
        let names = Set(used.map { $0.lastPathComponent.lowercased() })
        let folders = Set(used.map(\.canonicalPath))
        let toAdd = left.filter { path in
            usesARemotePackage
                || names.contains(path.lastPathComponent.lowercased())
                || folders.contains(path.canonicalPath)
        }
        for path in toAdd {
            listing.addPackage(at: path)
        }
        return !toAdd.isEmpty
    }

    /// Every package opened, or referenced by a project, by its path.
    private var everyPackage: Set<FilePath> {
        openedPackages.union(packageReferences.values.map(XcodeBuildConditions.lexicallyNormalized))
    }

    /// Whether Xcode builds the local package `reference` names, in the folder `folder`, whatever target uses it:
    /// no product dependency names it, so it is a root package, or it has a remote package's name, which it stands
    /// in for. That is the name of the folder the reference names, a link's, not the one the link points to.
    private func resolvesWithoutATarget(_ reference: XcodeTargetKey, at folder: FilePath) -> Bool {
        var named = false
        var remoteNames: Set<String> = []
        for (project, file) in projects {
            for object in file.objects.values {
                if object["package"] as? String == reference.id, project == reference.project {
                    named = true
                }
                if object["isa"] as? String == "XCRemoteSwiftPackageReference",
                   let url = object["repositoryURL"] as? String {
                    let name = url.lastPathComponent.lowercased()
                    remoteNames.insert(name.hasSuffix(".git") ? String(name.dropLast(4)) : name)
                }
            }
        }
        return !named || remoteNames.contains(folder.lastPathComponent.lowercased())
    }
}
