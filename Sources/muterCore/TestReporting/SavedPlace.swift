import Foundation

/// Where a file saved at a path goes, to tell whether two paths a command is given save one file, there yet or not.
///
/// Saving replaces a link at the path itself, and leaves what the link led to alone (`ReportWriter.save`). So a path's
/// place has the links in its folder followed, and its own name kept: a link and the file it leads to are two places,
/// while `r.md`, `./r.md` and `r.md` in a link to this folder are one.
enum SavedPlace {
    /// The place of a file saved at `path`, absolute.
    static func of(_ path: String) -> String {
        // Made absolute first: a name alone has no folder to follow.
        let absolute = URL(fileURLWithPath: path).path
        return reached(by: absolute.deletingLastPathComponent).appendingPathComponent(absolute.lastPathComponent)
    }

    /// Whether files saved at `one` and `other` are one: in one place, or, once a file is there, under two names for
    /// it, as two that differ only in case are on a volume that ignores it.
    static func isOne(_ one: String, _ other: String) -> Bool {
        if of(one) == of(other) {
            return true
        }
        guard let oneIdentity = identity(of: one), let otherIdentity = identity(of: other) else { return false }
        return oneIdentity == otherIdentity
    }

    /// Where reading `path` ends up, absolute: every link followed, its own name's too, and one that leads to nothing
    /// yet, as `latest` does to an `out` that saving a report makes. `links` is how many of those last are followed,
    /// so two that lead to each other end.
    static func reached(by path: String, links: Int = 32) -> String {
        var existing = URL(fileURLWithPath: path).standardizedFileURL.path
        var missing: [String] = []
        while existing != "/", identity(of: existing) == nil {
            missing.insert(existing.lastPathComponent, at: 0)
            existing = existing.deletingLastPathComponent
        }
        let leadsNowhere = !FileManager.default.fileExists(atPath: existing)
        if links > 0, leadsNowhere, let target = try? FileManager.default.destinationOfSymbolicLink(atPath: existing) {
            let folder = existing.deletingLastPathComponent.canonicalPath
            let start = target.hasPrefix("/") ? target : folder.appendingPathComponent(target)
            return reached(by: missing.reduce(start) { $0.appendingPathComponent($1) }, links: links - 1)
        }
        return missing.reduce(existing.canonicalPath) { $0.appendingPathComponent($1) }
    }

    /// The device and inode of what is at `path`, a link there included and not followed; nil if nothing is.
    private static func identity(of path: String) -> (device: dev_t, inode: ino_t)? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return (info.st_dev, info.st_ino)
    }
}
