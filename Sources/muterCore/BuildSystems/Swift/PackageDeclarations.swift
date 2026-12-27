import Foundation

/// What the manifests of the package in a folder declare, from their text: by whichever manifest, and in whichever
/// branch. For a package that `swift package describe` isn't asked about, as one xcodebuild builds.
struct PackageDeclarations {
    /// The folders at the top of a package that SwiftPM looks in for a target's own, without a `path:`: the first that
    /// is there, even when that one doesn't hold the target's.
    private static let searched = ["Sources", "Source", "src", "srcs"]

    private let folder: FilePath
    private let manifests: [ManifestVisitor]

    /// What the package in `folder` declares, or nil when it has no manifest, or one that can't be read.
    init?(ofPackageIn folder: FilePath) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        let paths = names.filter { $0.hasSuffix(".swift") && LocalPackageDependencies.isManifest($0) }
        let texts = paths.compactMap { try? String(contentsOfFile: folder + "/" + $0, encoding: .utf8) }
        guard !paths.isEmpty, texts.count == paths.count else { return nil }
        self.folder = folder
        manifests = texts.map(ManifestVisitor.reading)
    }

    /// The folders of its targets, which SwiftPM compiles each from alone. Nil when a manifest's text doesn't say: it
    /// declares no target, or computes one's name or path.
    var targetFolders: Set<FilePath>? {
        guard saysWhatItsTargetsAre else { return nil }
        return Set(manifests.flatMap(\.targets).compactMap(targetFolder))
    }

    private var saysWhatItsTargetsAre: Bool {
        manifests.allSatisfy { !$0.computesATarget && !$0.targets.isEmpty }
    }

    /// The folders of its test targets alone, nil as `targetFolders` is. One of several without a folder of its own has
    /// none: SwiftPM gives the whole folder that it looks in only to a manifest's one test target.
    var testTargetFolders: Set<FilePath>? {
        guard saysWhatItsTargetsAre else { return nil }
        return Set(manifests.flatMap { manifest in
            let tests = manifest.targets.filter { $0.kind == .test }
            return tests.compactMap { target -> FilePath? in
                let found = targetFolder(of: target)
                return tests.count == 1 || target.path != nil || found?.lastPathComponent == target.name ? found : nil
            }
        })
    }

    /// The folder of a target, and what in it the target leaves out.
    struct TargetFolder {
        let path: FilePath
        /// Relative to `path`.
        let excluded: [String]

        /// Whether `file` is the folder, or in it, and isn't left out.
        func holds(_ file: FilePath) -> Bool {
            guard file == path || file.hasPrefix(path + "/") else { return false }
            return !excluded.contains { entry in
                let left = XcodeBuildConditions.lexicallyNormalized(path + "/" + entry)
                return file == left || file.hasPrefix(left + "/")
            }
        }
    }

    /// The folders of its other targets: of plugins, and of binary targets, whose folder can be a file, among them.
    /// Nil as `targetFolders` is, and when a binary target's path is computed.
    var otherTargetFolders: [TargetFolder]? {
        guard saysWhatItsTargetsAre, !manifests.contains(where: \.computesABinaryTargetPath) else { return nil }
        let compiled = manifests.flatMap { manifest in
            // A dependency, `.target(name: "Kit")`, gives neither the path nor the exclusions of the target it names.
            let declared = Set(manifest.targets.filter { !$0.isADependency }.map(\.name))
            return manifest.targets
                .filter { $0.kind != .test && !($0.isADependency && declared.contains($0.name)) }
                .compactMap { target in
                    widestFolder(of: target).map {
                        TargetFolder(path: $0, excluded: manifest.changesExclusions ? [] : target.excluded)
                    }
                }
        }
        let binary = manifests.flatMap(\.binaryTargetPaths).map { path in
            TargetFolder(path: XcodeBuildConditions.lexicallyNormalized(folder + "/" + path), excluded: [])
        }
        return compiled + binary
    }

    /// Whether it depends on a package that isn't local, whose own manifest can't be read here.
    var dependsOnARemotePackage: Bool {
        manifests.contains(where: \.dependsOnARemotePackage)
    }

    /// Whether it declares the product `name`.
    func declares(product name: String) -> Bool {
        manifests.contains { $0.products.contains(name) }
    }

    /// Whether xcodebuild may build something of it for a scheme that names `names` in it, when only a project's
    /// package reference or another package's manifest leads to it: a product of that name, or a target in a product.
    /// It builds no test target there. A target in no product counts too, though Xcode doesn't build it.
    func mayBuild(anyOf names: Set<String>) -> Bool {
        manifests.contains { manifest in
            manifest.computesAProduct || manifest.computesATarget || !manifest.products.isDisjoint(with: names)
                || manifest.targets.contains { $0.kind != .test && names.contains($0.name) }
        }
    }

    /// Whether it computes a product's name, so that it may have any.
    var computesAProduct: Bool {
        manifests.contains(where: \.computesAProduct)
    }

    /// Where the files of `target` are. One without a folder of its own in the folder SwiftPM looks in is taken to
    /// have that whole folder, as the only target of its kind has.
    private func targetFolder(of target: ManifestVisitor.Target) -> FilePath? {
        if let path = target.path {
            return XcodeBuildConditions.lexicallyNormalized(folder + "/" + path)
        }
        let tops = switch target.kind {
        case .test: ["Tests"] + Self.searched
        case .plugin: ["Plugins"]
        case .other: Self.searched
        }
        guard let top = tops.map({ folder + "/" + $0 }).first(where: Self.isAFolder) else { return nil }
        let own = top + "/" + target.name
        return Self.isAFolder(own) ? own : top
    }

    /// `targetFolder(of:)`, but the folder around it when only the case of its name differs from the target's: SwiftPM
    /// minds the case even on a disk that doesn't, and gives a manifest's one target the whole folder around it.
    private func widestFolder(of target: ManifestVisitor.Target) -> FilePath? {
        let found = targetFolder(of: target)
        guard let found, target.path == nil else { return found }
        let around = found.deletingLastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: around)) ?? []
        return names.contains(found.lastPathComponent) ? found : around
    }

    private static func isAFolder(_ path: FilePath) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }
}
