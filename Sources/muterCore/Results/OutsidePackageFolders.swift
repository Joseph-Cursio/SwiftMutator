/// The folders of the local packages outside the project, by which a reuse tells a package's own tests from its other
/// files. A file there is judged by its path in its package: the folders that lead to the package say nothing about
/// it, even when one's name ends in `Tests`, as in `../SharedTests/Net`.
///
/// Every folder with a package manifest in it counts, not only the packages the project is known to build: one that
/// another package holds may be named by a path that manifest computes, or be gone since the recorded session. So a
/// package that is a fixture of another's tests counts too, which only tests more again.
struct OutsidePackageFolders {
    /// By their paths relative to the project, which start with `../`.
    private let folders: Set<String>

    /// The folders in `paths`, the files of both of the trees a reuse compares, relative to the project.
    init(in paths: some Sequence<String>) {
        folders = Set(
            paths
                .filter { Self.isOutside($0) && $0.hasSuffix(".swift") && LocalPackageDependencies.isManifest($0) }
                .map(\.deletingLastPathComponent)
        )
    }

    /// Whether `path`, relative to the project, is outside it.
    static func isOutside(_ path: String) -> Bool {
        path.hasPrefix("../")
    }

    /// The path by which to judge whether the file at `path`, relative to the project, is in a test folder: `path`
    /// itself in the project, and outside it, the path from the innermost package that holds the file. One that no
    /// package is known to hold is judged by its name alone, so it isn't taken to be in a test folder.
    func pathToJudge(_ path: String) -> String {
        guard Self.isOutside(path) else { return path }
        var folder = path.deletingLastPathComponent
        while !folder.isEmpty {
            if folders.contains(folder) {
                return String(path.dropFirst(folder.count + 1))
            }
            folder = folder.deletingLastPathComponent
        }
        return path.lastPathComponent
    }
}
