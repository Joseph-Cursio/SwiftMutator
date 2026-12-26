import Foundation
@testable import muterCore
import XCTest

/// Which changes to a local package outside the project a reuse is handed.
extension FingerprintProjectTreeTests {
    // The package's files are listed with its manifest, which says where it is. Its source changes were once taken for
    // its tests' when a folder that led to it was named as a test folder is, so wrong results were kept (#441).
    func test_onReuse_aPackageUnderAFolderNamedTests_isJudgedByItsOwnFolder() async throws {
        let projectFiles = ["Package.swift": #".package(path: "../SharedTests/Net")"#]
        let package = [
            "../SharedTests/Net/Package.swift": "net",
            "../SharedTests/Net/Sources/Net.swift": "import XCTest // now",
            "../SharedTests/Net/Tests/NetTests.swift": "import XCTest // now",
        ]
        for root in [project, copyPath] {
            try write(projectFiles, in: root)
        }
        try write(package, in: project)
        current.listProjectFiles = { _ in nil }
        state.runOptions = .make(reuseURL: URL(fileURLWithPath: resultsPath))
        let earlier = projectFiles.merging(package) { $1 }.merging([
            "../SharedTests/Net/Sources/Net.swift": "as it was",
            "../SharedTests/Net/Tests/NetTests.swift": "as it was",
        ]) { $1 }
        state.resumeState = try ResumeState.make(
            lines: [ResultsHeader.make(project: projectTree(of: earlier))],
            file: nil,
            path: resultsPath
        )

        state.apply(try await sut.run(with: state))

        let changes = try XCTUnwrap(state.reuseChanges?[1])
        XCTAssertEqual(changes.otherFiles, [.init(path: "../SharedTests/Net/Sources/Net.swift", kind: .changed)])
        XCTAssertEqual(changes.testFiles, [])
        XCTAssertEqual(changes.waived, [])
    }
}
