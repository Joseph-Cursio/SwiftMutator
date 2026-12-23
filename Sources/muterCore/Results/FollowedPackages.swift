/// The local packages a search through manifests has followed, by the paths they were reached by, so that it follows
/// each once, but for one it has to follow again.
///
/// A manifest's text can name packages in a circle, in a branch that isn't taken, and through a link each time round
/// one is a new path. So a search doesn't follow a package that led to the manifest it reads. What it then misses below
/// a package depends on the way it came: coming another way, that doesn't lead through the package it stopped at, it
/// has to go on there. So each package is kept with those the search stopped at below it, and one is done with only
/// for a way that leads through all of them.
struct FollowedPackages {
    /// How many times a package is followed from one path at most. Packages that all name each other have more ways
    /// through them than could ever be followed.
    static let limit = 50

    /// For each path followed, the packages the search stopped at below it, by `identity(of:)`, each time.
    private var stops: [FilePath: [Set<String>]] = [:]

    /// The package at `path`: its folder, and the name it is reached by, in any case, which is how SwiftPM tells local
    /// packages apart.
    static func identity(of path: FilePath) -> String {
        "\(path.canonicalPath)/\(path.lastPathComponent.lowercased())"
    }

    /// The packages the search stopped at below the one at `path`, if it needn't be followed again for a way there
    /// through the packages `within`; nil if it has to be.
    func stops(below path: FilePath, within: Set<String>) -> Set<String>? {
        guard let earlier = stops[path] else { return nil }
        return earlier.first { $0.isSubset(of: within) } ?? (earlier.count < Self.limit ? nil : earlier.first)
    }

    /// Records that the package at `path` was followed, and the search stopped at the packages `stopped` below it.
    mutating func follow(_ path: FilePath, stoppingAt stopped: Set<String>) {
        stops[path, default: []].append(stopped)
    }
}
