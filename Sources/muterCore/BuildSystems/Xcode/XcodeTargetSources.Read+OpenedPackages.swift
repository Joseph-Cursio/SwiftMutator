import Foundation

/// Which of the local packages xcodebuild opens it builds: one is built when a target that is built uses a product of
/// its, when the scheme or a test plan names it, when a package that is built depends on it, or when it stands in for a
/// remote package something uses. Opening or referencing one builds nothing, as Xcode 27.3 was seen to do.
extension XcodeTargetSources.Read {
    /// The packages a scheme or test plan names, by the paths the workspace or a project opens them by: Xcode builds
    /// one only if something opens it. It takes the two for one when their paths match with the links in their folders
    /// resolved, so not when one is itself a link to the other, and in any case that the disk takes for the same. Of a
    /// package that only a project's package reference opens, it builds the products the scheme names, and no other
    /// target, a test target among them.
    func packages(namedBy reach: XcodeTestReach.Reach) -> Set<FilePath> {
        var named: [FilePath: Set<String>] = [:]
        let place = { (path: FilePath) in XcodeTargetSources.withItsFolderResolved(path).inTheCaseOnDisk }
        for (path, names) in reach.packages {
            named[place(path), default: []].formUnion(names)
        }
        let namesOf = { (path: FilePath) in named[place(path)] }
        let referenced = everyPackage.subtracting(openedPackages).filter { path in
            guard let names = namesOf(path) else { return false }
            guard let declared = PackageDeclarations(ofPackageIn: path) else { return true }
            return declared.computesAProduct || names.contains(where: declared.declares(product:))
        }
        return openedPackages.filter { namesOf($0) != nil }.union(referenced)
    }

    /// The packages whose products the targets `reach` names use. A product said to be of no package is looked for by
    /// its name in the manifests. When none declares it, every package counts, as it may be of one they depend on.
    func packagesUsed(by reach: XcodeTestReach.Reach) -> Set<FilePath> {
        let used = XcodeTestReach.productsUsed(by: reach.targets, in: projects)
        var packages: Set<FilePath> = []
        let remoteNames = remotePackageNames
        // One of a remote package's name, which is the folder's that the reference names, a link's rather than the one
        // it points to, stands in for that package, which something else can use.
        for (reference, folder) in packageReferences
            where used.references.contains(reference) || remoteNames.contains(folder.lastPathComponent.lowercased()) {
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

    /// Adds to `listing` the packages opened or referenced that those it lists use, and gives whether there were any.
    /// Xcode builds such a package in place of any other of its name, which is its folder's, in any case: another
    /// folder a manifest names, or a remote package. So one of the name of a package listed, or of one a manifest there
    /// names, counts. Every one does when a remote package is used, whose own manifest, which can name any, can't be
    /// read here, but for a reference that only targets left out say they use.
    func addOpenedPackages(usedBy listing: inout XcodeTargetSources.Listing, of reach: XcodeTestReach.Reach) -> Bool {
        let listed = listing.packagePaths
        let left = everyPackage.subtracting(listed)
        guard !left.isEmpty else { return false }
        let usesARemotePackage = XcodeTestReach.productsUsed(by: reach.targets, in: projects).areOfARemotePackage
            || listed.contains { PackageDeclarations(ofPackageIn: $0)?.dependsOnARemotePackage ?? false }
        let used = listed.union(listed.flatMap(LocalPackageDependencies.localPackagePaths(namedBy:)))
        let names = Set(used.map { $0.lastPathComponent.lowercased() })
        let folders = Set(used.map(\.canonicalPath))
        let mayStandIn = usesARemotePackage ? openedPackages.union(unusedReferences) : []
        let toAdd = left.filter { path in
            mayStandIn.contains(path)
                || names.contains(path.lastPathComponent.lowercased())
                || folders.contains(path.canonicalPath)
        }
        for path in toAdd {
            listing.addPackage(at: path)
        }
        return listing.packagePaths != listed
    }

    /// Every package opened, or referenced by a project, by its path.
    private var everyPackage: Set<FilePath> {
        openedPackages.union(packageReferences.values.map(XcodeBuildConditions.lexicallyNormalized))
    }

    /// The names of the remote packages the projects reference, in lower case, by which Xcode tells packages apart.
    private var remotePackageNames: Set<String> {
        let references = projects.values.flatMap(\.objects.values).filter { object in
            object["isa"] as? String == "XCRemoteSwiftPackageReference"
        }
        return Set(
            references.compactMap { object in
                let name = (object["repositoryURL"] as? String)?.lastPathComponent.lowercased()
                return name.map { $0.hasSuffix(".git") ? String($0.dropLast(4)) : $0 }
            }
        )
    }

    /// The packages the projects reference that no target of theirs says it uses a product of.
    private var unusedReferences: Set<FilePath> {
        let unused = packageReferences.filter { reference, _ in
            let objects = projects[reference.project]?.objects.values
            return !(objects?.contains { $0["package"] as? String == reference.id } ?? false)
        }
        return Set(unused.values.map(XcodeBuildConditions.lexicallyNormalized))
    }
}
