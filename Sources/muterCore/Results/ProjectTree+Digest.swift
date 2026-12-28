import Foundation

extension ProjectTree {
    /// A file's SHA-256, or a symbolic link's "link:" + the SHA-256 of where it points; nil for anything else, and
    /// for something that isn't there.
    static func digest(of url: URL) -> String? {
        switch (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType {
        case .typeRegular:
            return FileDigest.sha256(of: url)

        case .typeSymbolicLink:
            return (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path))
                .map { FileDigest.sha256(of: Data($0.utf8)) }
                .map { linkPrefix + $0 }

        default:
            return nil
        }
    }
}
