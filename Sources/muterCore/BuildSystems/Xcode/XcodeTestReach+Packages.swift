import Foundation

extension XcodeTestReach {
    /// The package products that targets use.
    struct ProductsUsed: Equatable {
        /// The names of the products said to be of each package reference, local or remote, by its object's ID. One can
        /// be left from before the product moved to another package, which xcodebuild then finds by its name.
        var placed: [XcodeTargetKey: Set<String>] = [:]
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
                // A plugin's is named `plugin:` and its name.
                let written = dependency["productName"] as? String ?? ""
                let name = written.hasPrefix("plugin:") ? String(written.dropFirst("plugin:".count)) : written
                if let id = dependency["package"] as? String, let package = file.objects[id] {
                    used.placed[XcodeTargetKey(project: key.project, id: id), default: []].insert(name)
                    if package["isa"] as? String == "XCRemoteSwiftPackageReference" {
                        used.areOfARemotePackage = true
                    }
                } else {
                    used.unplaced.insert(name)
                }
            }
        }
        return used
    }
}
