import Foundation

extension FilePath {
    /// This path with every symbolic link in it resolved, or the path unchanged if it is relative or
    /// doesn't exist.
    ///
    /// SwiftMutator and the coverage tools can spell the same file differently, so paths from one are
    /// compared with paths from the other in this form. SwiftMutator takes the project's path from
    /// `getcwd()`, which has symbolic links resolved: a project in `/tmp` is at `/private/tmp/…`.
    /// xcodebuild spells it with `/private` dropped, even when handed `/private/tmp/…`, and xccov and
    /// llvm-cov then report every file in the project as `/tmp/…`.
    ///
    /// Foundation's `resolvingSymlinksInPath()` and `standardizingPath` can't undo that: on Darwin they
    /// drop `/private` the same way. A relative path is left alone rather than resolved against whatever
    /// the working directory happens to be.
    var canonicalPath: FilePath {
        guard hasPrefix("/"), let resolved = realpath(self, nil) else {
            return self
        }
        defer { free(resolved) }

        return String(cString: resolved)
    }

    /// This path, absolute, with the name of each file and folder in it in the case the disk has it in, and no link in
    /// it followed. On a disk that ignores case, as macOS's does, `../core` names the folder `Core`: `canonicalPath`
    /// spells it `Core`, so the path as given can't be compared with that to tell whether a link is in it. What isn't
    /// there keeps its spelling. A path with a `..` in it has it taken off first, by name.
    var inTheCaseOnDisk: FilePath {
        guard hasPrefix("/") else { return self }
        var spelled = ""
        for name in XcodeBuildConditions.lexicallyNormalized(self).split(separator: "/").map(String.init) {
            spelled += "/" + Self.nameOnDisk(of: name, in: spelled.isEmpty ? "/" : spelled)
        }
        return spelled.isEmpty ? "/" : spelled
    }

    /// The name on disk of what `name` names in `folder`, whatever its case; `name` if nothing does.
    private static func nameOnDisk(of name: String, in folder: FilePath) -> String {
        let path = folder.hasSuffix("/") ? folder + name : folder + "/" + name
        var status = stat()
        guard lstat(path, &status) == 0 else { return name }
        guard status.st_mode & S_IFMT == S_IFLNK else { return path.canonicalPath.lastPathComponent }
        // Resolving a link would give the name of what it leads to.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return names.contains(name) ? name : names.first { $0.lowercased() == name.lowercased() } ?? name
    }
}
