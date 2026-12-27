import Foundation

/// How near a path is to being too deep for the system to open: by its links, of which macOS follows 32 in one path and
/// Linux 40, and by its length. What starts from either of two paths to a folder adds as much to each.
struct PathDepth: Equatable {
    /// How many links the path leads through.
    let links: Int
    /// The longest the path gets, in bytes, as the system puts what each link leads to in its place.
    let length: Int

    /// More links than any system follows, which a circle of links would reach.
    private static let mostLinks = 100

    init(links: Int, length: Int) {
        self.links = links
        self.length = length
    }

    /// Whether what is too deep to open from a path as deep as `other` is too deep from this one.
    func isAtLeast(_ other: Self) -> Bool {
        links >= other.links && length >= other.length
    }

    init(of path: FilePath) {
        var linkCount = 0
        var longest = path.utf8.count
        var folder = "/"
        // The path's steps from `folder` on, last first.
        var steps = Self.stepsLastFirst(of: path)
        while linkCount < Self.mostLinks, let step = steps.popLast() {
            let next = step == ".."
                ? folder.deletingLastPathComponent
                : folder.appendingPathComponent(step)
            guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: next) else {
                folder = next
                continue
            }
            linkCount += 1
            longest = max(longest, target.utf8.count + steps.reduce(0) { $0 + 1 + $1.utf8.count })
            folder = target.hasPrefix("/") ? "/" : folder
            steps += Self.stepsLastFirst(of: target)
        }
        self.init(links: linkCount, length: longest)
    }

    private static func stepsLastFirst(of path: FilePath) -> [String] {
        path.split(separator: "/").map(String.init).filter { $0 != "." }.reversed()
    }
}
