import Foundation

/// The file manager of a scenario's run in `folder`. The current folder is the whole process's, which other scenarios
/// use at the same time, so a run that asks for another stays in this one.
final class FileManagerOfAScenario: FileManager, @unchecked Sendable {
    private let folder: URL

    override var currentDirectoryPath: String { folder.path }

    init(_ folder: URL) {
        self.folder = folder
        super.init()
    }

    override func changeCurrentDirectoryPath(_: String) -> Bool { true }
}
