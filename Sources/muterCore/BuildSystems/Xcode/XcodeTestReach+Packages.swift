import Foundation

extension XcodeTestReach {
    /// The package products that targets use.
    struct ProductsUsed: Equatable {
        /// The package references, by their objects' IDs, that the products are said to be of, local and remote.
        var references: Set<XcodeTargetKey> = []
        /// The names of those said to be of no package, as Xcode writes a product of a package that the workspace or a
        /// folder opens: xcodebuild looks for it by its name among the packages it opened.
        var unplaced: Set<String> = []
        /// Whether one is of a remote package.
        var areOfARemotePackage = false
    }

    /// The package products the targets in `reached` use.
    static func productsUsed(by reached: Set<XcodeTargetKey>, in projects: Projects) -> ProductsUsed {
        var used = ProductsUsed()
        for key in reached {
            guard let file = projects[key.project], let target = file.objects[key.id] else { continue }
            var products = target["packageProductDependencies"] as? [String] ?? []
            for id in (target["dependencies"] as? [String] ?? []) + (target["buildPhases"] as? [String] ?? []) {
                let object = file.objects[id] ?? [:]
                products += (object["productRef"] as? String).map { [$0] } ?? []
                products += (object["files"] as? [String] ?? []).compactMap { buildFile in
                    file.objects[buildFile]?["productRef"] as? String
                }
            }
            for dependency in products.compactMap({ file.objects[$0] }) {
                if let id = dependency["package"] as? String, let package = file.objects[id] {
                    used.references.insert(XcodeTargetKey(project: key.project, id: id))
                    if package["isa"] as? String == "XCRemoteSwiftPackageReference" {
                        used.areOfARemotePackage = true
                    }
                } else {
                    // A plugin's is named `plugin:` and its name.
                    let name = dependency["productName"] as? String ?? ""
                    used.unplaced.insert(name.hasPrefix("plugin:") ? String(name.dropFirst("plugin:".count)) : name)
                }
            }
        }
        return used
    }
}
