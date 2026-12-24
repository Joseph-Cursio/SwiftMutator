import Foundation

/// The file manager of a command run in `folder`.
final class FileManagerInFolder: FileManager {
    private let folder: String

    override var currentDirectoryPath: String { folder }

    init(_ folder: String) {
        self.folder = folder
        super.init()
    }
}
