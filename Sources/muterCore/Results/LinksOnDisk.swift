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

    /// Where the link at `path` leads, with the links in that resolved. What it leads to may be gone.
    static func destination(ofLinkAt path: FilePath) -> FilePath {
        guard !FileManager.default.fileExists(atPath: path),
              let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: path)
        else {
            return path.canonicalPath
        }
        let folder = path.deletingLastPathComponent.canonicalPath
        return ProjectTree.resolved(destination.hasPrefix("/") ? destination : folder + "/" + destination)
    }

    /// Where the link at `path` leads, step by step: each link on the way, and the end, with the links in its folder's
    /// path resolved.
    static func steps(fromLinkAt path: FilePath) -> [FilePath] {
        var steps: [FilePath] = []
        var link = path
        while let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: link) {
            let absolute = destination.hasPrefix("/") ? destination : link.deletingLastPathComponent + "/" + destination
            // A `..` at the end is no link, and is a folder's name to nothing that compares paths.
            let step = ["..", "."].contains(absolute.lastPathComponent)
                ? absolute.canonicalPath
                : absolute.deletingLastPathComponent.canonicalPath + "/" + absolute.lastPathComponent
            // Links can go round in a circle.
            guard !steps.contains(step) else { break }
            steps.append(step)
            link = step
        }
        return steps + [Self.destination(ofLinkAt: path)]
    }
}
