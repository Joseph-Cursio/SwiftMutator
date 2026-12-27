/// The local packages a search through manifests has followed, by the paths they were reached by, or by another key
/// that stands for several paths, so that it follows each once, but for one it has to follow again.
///
/// A manifest's text can name packages in a circle, in a branch that isn't taken, and through a link each time round
/// one is a new path. So a search doesn't follow a package that led to the manifest it reads. What it then misses below
/// a package depends on the way it came: coming another way, that doesn't lead through the package it stopped at, it
/// has to go on there. So each package is kept with those the search stopped at below it, and one is done with only
/// for a way that leads through all of them.
struct FollowedPackages {
    /// How many times a package is followed at most, but for one that stopped at the same package every time, or that
    /// was cut short. Packages that all name each other have more ways through them than could ever be followed.
    static let limit = 50

    /// What following a package once came to.
    struct Visit {
        /// The packages the search stopped at below it, by `identity(of:)`.
        let stopped: Set<String>
        /// How deep the path it was followed from is, if one that starts from there was too deep to open: a path that
        /// isn't as deep may lead further.
        var cutShortAt: PathDepth?
    }

    /// For each key followed, what each time came to.
    private var visits: [String: [Visit]] = [:]

    /// The package at `path`: its folder, and the name it is reached by, in any case, which is how SwiftPM tells local
    /// packages apart.
    static func identity(of path: FilePath) -> String {
        "\(path.canonicalPath)/\(path.lastPathComponent.lowercased())"
    }

    /// What following the package at `key` came to, if it needn't be followed again for a way there through the
    /// packages `within`, by a path as deep as `depth`; nil if it has to be. Past the limit it needn't be when all it
    /// stopped at every time are in `within`: at each other package the search has gone on, one time or another.
    func visit(to key: String, within: Set<String>, from depth: () -> PathDepth) -> Visit? {
        guard var earlier = visits[key] else { return nil }
        if earlier.contains(where: { $0.cutShortAt != nil }) {
            let depthNow = depth()
            earlier.removeAll { visit in visit.cutShortAt.map { !depthNow.isAtLeast($0) } ?? false }
        }
        if let holding = earlier.first(where: { $0.stopped.isSubset(of: within) }) {
            return holding
        }
        guard earlier.count >= Self.limit else { return nil }
        let always = earlier.dropFirst().reduce(earlier[0].stopped) { $0.intersection($1.stopped) }
        let cutShortAt = earlier.lazy.compactMap(\.cutShortAt).first
        return always.isSubset(of: within) ? Visit(stopped: always, cutShortAt: cutShortAt) : nil
    }

    /// The packages the search stopped at below the one at `path`, if it needn't be followed again for a way there
    /// through the packages `within`; nil if it has to be. What is too deep to open from a path always is.
    func stops(below path: FilePath, within: Set<String>) -> Set<String>? {
        visit(to: path, within: within) { PathDepth(of: path) }?.stopped
    }

    /// Records what following the package at `key` came to.
    mutating func follow(_ key: String, cameTo visit: Visit) {
        visits[key, default: []].append(visit)
    }

    /// Records that the package at `path` was followed, and the search stopped at the packages `stopped` below it.
    mutating func follow(_ path: FilePath, stoppingAt stopped: Set<String>) {
        follow(path, cameTo: Visit(stopped: stopped))
    }
}
