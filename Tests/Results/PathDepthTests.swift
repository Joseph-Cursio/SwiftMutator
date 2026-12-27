@testable import muterCore
import XCTest

final class PathDepthTests: XCTestCase {
    /// With its own links resolved, so that they don't count.
    private lazy var folder: String = {
        let path = XCTestCase.unusedTemporaryPath()
        try? FileManager.default.createDirectory(atPath: path + "/a/b", withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: path) }
        return path.canonicalPath
    }()

    func test_aPathsLinks_areCounted_withThoseThatLinksLeadThrough() throws {
        let links = ["one": "a", "two": "./one/../one", "a/b/up": "../../two", "absolute": folder + "/two"]
        for (link, target) in links {
            try FileManager.default.createSymbolicLink(atPath: "\(folder)/\(link)", withDestinationPath: target)
        }

        for (path, count) in ["a/b": 0, "gone/c": 0, "one/b": 1, "two/b": 3, "a/b/up/b": 4, "absolute/b/up": 8] {
            XCTAssertEqual(PathDepth(of: "\(folder)/\(path)").links, count, path)
        }
    }

    func test_aPathsLength_isTheLongestItGets() throws {
        let long = "a/" + String(repeating: "./", count: 200) + "b"
        try FileManager.default.createSymbolicLink(atPath: folder + "/long", withDestinationPath: long)

        XCTAssertEqual(PathDepth(of: folder + "/a/b").length, folder.utf8.count + 4)
        XCTAssertEqual(PathDepth(of: folder + "/long/c/d").length, long.utf8.count + 4)
    }

    func test_aCircleOfLinks_ends() throws {
        try FileManager.default.createSymbolicLink(atPath: folder + "/self", withDestinationPath: "self")

        XCTAssertGreaterThan(PathDepth(of: folder + "/self/c").links, 40)
    }
}
