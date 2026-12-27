import Foundation

/// The symbolic links on disk, by the folder they were looked for in, each looked through once: a reuse compares the
/// trees of several sessions, and a project can hold a very large folder that git ignores.
final class LinksOnDisk {
    private var found: [FilePath: [FilePath]] = [:]

    /// The paths of the links in `folder`, at any depth, but for those in folders that no outcome is read from.
    func links(in folder: FilePath) -> [FilePath] {
        if let known = found[folder] {
            return known
        }
        let links = Self.look(in: folder)
        found[folder] = links
        return links
    }

    private static func look(in folder: FilePath) -> [FilePath] {
        guard let enumerator = FileManager.default.enumerator(atPath: folder) else { return [] }
        var links: [FilePath] = []
        while let path = enumerator.nextObject() as? String {
            let type = enumerator.fileAttributes?[.type] as? FileAttributeType
            if type == .typeDirectory, ProjectTree.prunedComponents.contains(path.lastPathComponent) {
                enumerator.skipDescendants()
            } else if type == .typeSymbolicLink {
                links.append(folder + "/" + path)
            }
        }
        return links
    }
}
