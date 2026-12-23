import Foundation
import SwiftParser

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
        manifests = texts.map { text in
            let visitor = ManifestVisitor(viewMode: .sourceAccurate)
            visitor.walk(Parser.parse(source: text))
            return visitor
        }
    }

    /// The folders of its targets, which SwiftPM compiles each from alone. Nil when a manifest's text doesn't say: it
    /// declares no target, or computes one's name or path.
    var targetFolders: Set<FilePath>? {
        guard manifests.allSatisfy({ !$0.computesATarget && !$0.targets.isEmpty }) else { return nil }
        return Set(manifests.flatMap(\.targets).compactMap(targetFolder))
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

    private static func isAFolder(_ path: FilePath) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }
}
