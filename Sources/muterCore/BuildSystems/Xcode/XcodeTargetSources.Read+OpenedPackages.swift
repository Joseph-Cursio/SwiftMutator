import Foundation

/// Which of the local packages xcodebuild opens it builds: one is built when a target that is built uses a product of
/// its, when the scheme or a test plan names it, when a package that is built depends on it, or when it stands in for a
/// remote package something uses. Opening one builds none of its targets but its plugins, as Xcode 27.3 was seen to do,
/// and those are left out, as nothing under test runs them.
extension XcodeTargetSources.Read {
    /// The packages a scheme or test plan names, by the paths they are reached by: Xcode builds one only if something
    /// opens it, or if one that something opens depends on it, at any depth, though nothing uses that one. It takes the
    /// two for one when their paths match with the links in their folders resolved, so not when one is itself a link to
    /// the other, and in any case that the disk takes for the same. Of a package that the workspace or a folder doesn't
    /// open, it builds the products the scheme names and the targets in one, but no test target.
    func packages(namedBy reach: XcodeTestReach.Reach) -> Set<FilePath> {
        let place = { (path: FilePath) in XcodeTargetSources.withItsFolderResolved(path).inTheCaseOnDisk }
        var named: [FilePath: Set<String>] = [:]
        for (path, names) in reach.packages {
            named[place(path), default: []].formUnion(names)
        }
        let opened = openedPackages.filter { named[place($0)] != nil }
        for path in opened {
            named[place(path)] = nil
        }
        guard !named.isEmpty else { return opened }
        let isBuilt = { (path: FilePath) in
            guard let names = named[place(path)] else { return false }
            return PackageDeclarations(ofPackageIn: path)?.mayBuild(anyOf: names) ?? true
        }
        let (dependencies, areAllRead) = packagesReached(from: everyPackage)
        let others = everyPackage.union(dependencies).filter(isBuilt)
        // One that a manifest names by a path it computes isn't found, so one still missing may be such a one.
        let missing = areAllRead ? [] : Set(named.keys).subtracting(others.map(place)).filter(isBuilt)
        return opened.union(others).union(missing)
    }

    /// The local packages that those at `roots` depend on, at any depth, each by every path that leads to it, and
    /// whether every manifest gives the paths it names them by as literals.
    private func packagesReached(from roots: Set<FilePath>) -> (paths: Set<FilePath>, areAllRead: Bool) {
        var reached: Set<FilePath> = []
        var areAllRead = true
        // With each path to follow, the packages that led to it: through links, each time round a circle is a new path.
        var toFollow = roots.map { (path: $0, within: Set<String>()) }
        while let (path, within) = toFollow.popLast() {
            let identity = FollowedPackages.identity(of: path)
            guard !within.contains(identity), FileManager.default.fileExists(atPath: path + "/Package.swift"),
                  reached.insert(path).inserted
            else {
                continue
            }
            let folder = URL(fileURLWithPath: path)
            areAllRead = areAllRead && LocalPackageDependencies.manifestWithAComputedPackagePath(in: folder) == nil
            toFollow += LocalPackageDependencies.localPackagePaths(namedBy: path)
                .map { ($0, within.union([identity])) }
        }
        return (reached, areAllRead)
    }

    /// The packages whose products the targets `reach` names use. A product said to be of no package is looked for by
    /// its name in the manifests. When none declares it, every package counts, as it may be of one they depend on. One
    /// said to be of a package that doesn't have it, or of a remote one, whose manifest isn't here to read, is looked
    /// for too: Xcode finds it by its name, and the package said can be left from before the product moved. When that
    /// is a local one, the packages that only another's manifest leads to are looked in as well.
    func packagesUsed(by reach: XcodeTestReach.Reach) -> Set<FilePath> {
        let used = XcodeTestReach.productsUsed(by: reach.targets, in: projects)
        var packages: Set<FilePath> = []
        let remoteNames = remotePackageNames
        // One of a remote package's name, which is the folder's that the reference names, a link's rather than the one
        // it points to, stands in for that package, which something else can use.
        for (reference, folder) in packageReferences
            where used.placed[reference] != nil || remoteNames.contains(folder.lastPathComponent.lowercased()) {
            packages.insert(folder)
        }
        let declarations = everyPackage.map { (path: $0, declared: PackageDeclarations(ofPackageIn: $0)) }
        // One that computes its products' names may have a product in place of those that seem to.
        let computing = declarations.filter { $0.declared?.computesAProduct ?? true }.map(\.path)
        let declaring = { (product: String) in
            declarations.filter { $0.declared?.declares(product: product) ?? false }.map(\.path)
        }
        for product in used.unplaced {
            let found = declaring(product)
            guard !found.isEmpty else { return everyPackage }
            packages.formUnion(found + computing)
        }
        for (reference, products) in used.placed {
            guard let folder = packageReferences[reference] else {
                packages.formUnion(products.flatMap(declaring))
                continue
            }
            guard let declared = PackageDeclarations(ofPackageIn: folder), !declared.computesAProduct else { continue }
            for product in products where !declared.declares(product: product) {
                let found = declaring(product)
                if found.isEmpty {
                    guard let further = packagesReached(having: product) else { return everyPackage }
                    packages.formUnion(further)
                }
                packages.formUnion(found + computing)
            }
        }
        return packages
    }

    /// The packages opened or referenced, or that those lead to, that declare `product`, or may, as one that computes a
    /// product's name. Nil when none declares it and a manifest names a package by a path it computes, which may.
    private func packagesReached(having product: String) -> Set<FilePath>? {
        let (reached, areAllRead) = packagesReached(from: everyPackage)
        let declarations = reached.map { (path: $0, declared: PackageDeclarations(ofPackageIn: $0)) }
        let declaring = declarations.filter { $0.declared?.declares(product: product) ?? false }
        guard areAllRead || !declaring.isEmpty else { return nil }
        let computing = declarations.filter { $0.declared?.computesAProduct ?? true }
        return Set((declaring + computing).map(\.path))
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
