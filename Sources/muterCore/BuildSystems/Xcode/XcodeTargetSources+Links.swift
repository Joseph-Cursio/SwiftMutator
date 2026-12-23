import Foundation

extension XcodeTargetSources {
    /// Adds to `listing` what the links in its folders lead to, wherever that is, as the walk of the project lists it
    /// by its own path. In a local package, only what the links in its targets' folders lead to: SwiftPM compiles
    /// nothing through another, as one in an example. In all of a package whose targets' folders can't be told.
    static func addWhatLinksInTheFoldersLeadTo(to listing: inout Listing, fileManager: FileSystemManager) {
        let packages = Set(listing.packagePaths.map(\.canonicalPath))
        for (folder, excluded) in listing.folders {
            let declared = packages.contains(folder) ? PackageDeclarations(ofPackageIn: folder) : nil
            guard let targets = declared?.targetFolders else {
                var seen: Set<FilePath> = [folder]
                addWhatLinksLeadTo(in: folder, excluding: excluded, to: &listing, seen: &seen, fileManager: fileManager)
                continue
            }
            var seen: Set<FilePath> = []
            for target in targets.map(\.canonicalPath) where fileManager.isDirectory(atPath: target) {
                // The target's folder can be a link itself, or be reached through one.
                if target != folder, !target.hasPrefix(folder + "/") {
                    listing.folders[target] = listing.folders[target] ?? []
                }
                guard seen.insert(target).inserted else { continue }
                addWhatLinksLeadTo(in: target, excluding: [], to: &listing, seen: &seen, fileManager: fileManager)
            }
        }
    }

    /// Adds to `listing` the Swift file each link in `folder` leads to, and each folder, with what the links in that
    /// one lead to in turn, but for the folders `seen`. Not through a link that is hidden, or in a hidden folder.
    private static func addWhatLinksLeadTo(
        in folder: FilePath,
        excluding excluded: Set<FilePath>,
        to listing: inout Listing,
        seen: inout Set<FilePath>,
        fileManager: FileSystemManager
    ) {
        for path in fileManager.subpaths(atPath: folder) ?? [] where !excluded.contains(path) {
            let link = folder + "/" + path
            guard isALink(link), !path.split(separator: "/").contains(where: { $0.hasPrefix(".") }) else { continue }
            let target = link.canonicalPath
            guard fileManager.isDirectory(atPath: target) else {
                if path.hasSuffix(".swift") {
                    listing.files.insert(target)
                }
                continue
            }
            listing.folders[target] = listing.folders[target] ?? []
            if seen.insert(target).inserted {
                addWhatLinksLeadTo(in: target, excluding: [], to: &listing, seen: &seen, fileManager: fileManager)
            }
        }
    }
}
