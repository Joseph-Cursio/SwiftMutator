import Foundation

extension ProjectTree {
    /// The files in `project` that `packages`, outside it, build from there (`ProjectSourcesUsedOutside`), hashed as
    /// they are there, by the project's path from `copy`, a test plan's: `../App/Sources/Side.swift`; nil when they
    /// build none. Those whose paths in the project `isKept` says no to are left out, and so is every
    /// `Package.resolved`: SwiftPM and Xcode write it when they build the project, and the copy's is the one used.
    static func filesBuiltOutside(
        in project: URL,
        copy: URL,
        by packages: [LocalPackageDependencies.Dependency],
        list: ProjectFileListing,
        keeping isKept: (String) -> Bool
    ) async -> [String: String]? {
        let places = ProjectSourcesUsedOutside(project: project, copy: copy)
            .placesInTheProject(builtByPackagesAt: packages.map(\.url.path))
        guard !places.isEmpty else { return nil }
        let projectFromTheCopy = path(of: project, from: copy)
        var hashes: [String: String] = [:]
        for place in places {
            for path in await files(at: place, in: project, list: list)
                where isKept(path) && path.lastPathComponent != "Package.resolved" {
                hashes[projectFromTheCopy + "/" + path] = digest(of: project.appendingPathComponent(path))
            }
        }
        return hashes
    }

    /// The path of `project` from its `copy`, as `../App`, by which a test plan's tree holds the files that packages
    /// outside build from the project.
    static func path(of project: URL, from copy: URL) -> String {
        LocalPackageDependencies.relativePath(
            of: project.standardizedFileURL.pathComponents,
            from: copy.standardizedFileURL.pathComponents
        )
    }

    /// The file at `place`, a path relative to `root`, which can be a link, or those in the folder there, by their
    /// paths relative to `root`.
    private static func files(at place: String, in root: URL, list: ProjectFileListing) async -> [String] {
        let url = place.isEmpty ? root : root.appendingPathComponent(place)
        let type = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
        guard type == .typeDirectory else { return [place] }
        return paths(listed: await list(url), under: url).map { place.isEmpty ? $0 : place + "/" + $0 }
    }
}
