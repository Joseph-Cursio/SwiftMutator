@testable import muterCore
import XCTest

final class FollowedPackagesTests: XCTestCase {
    private let limit = FollowedPackages.limit

    func test_aPackageIsDone_forAWayThroughAllItStoppedAt() {
        var followed = FollowedPackages()
        followed.follow("Core", stoppingAt: ["/A", "/B"])

        XCTAssertEqual(followed.stops(below: "Core", within: ["/A", "/B", "/C"]), ["/A", "/B"])
        XCTAssertNil(followed.stops(below: "Core", within: ["/A"]))
        XCTAssertNil(followed.stops(below: "Other", within: ["/A", "/B"]))
    }

    func test_pastTheLimit_aPackageIsDone_whenEachItStoppedAtWasFollowedOnce() {
        var followed = FollowedPackages()
        for index in 1..<limit {
            followed.follow("Core", stoppingAt: ["/Always", "/\(index)"])
        }

        XCTAssertNil(followed.stops(below: "Core", within: ["/Always"]))
        followed.follow("Core", stoppingAt: ["/Always", "/\(limit)"])

        XCTAssertNotNil(followed.stops(below: "Core", within: ["/Always"]))
        XCTAssertNil(followed.stops(below: "Core", within: ["/1"]), "Nothing went on at /Always yet")
    }

    // However often: a path that isn't as deep may lead further.
    func test_aPackageCutShort_isDone_onlyForAPathAsDeep() {
        let depth = PathDepth(links: 20, length: 300)
        var followed = FollowedPackages()
        for _ in 0..<limit {
            followed.follow("Core", cameTo: .init(stopped: [], cutShortAt: depth))
        }

        for deeper in [depth, PathDepth(links: 21, length: 300), PathDepth(links: 20, length: 301)] {
            XCTAssertEqual(followed.visit(to: "Core", within: []) { deeper }?.cutShortAt, depth)
        }
        for other in [PathDepth(links: 19, length: 400), PathDepth(links: 30, length: 299)] {
            XCTAssertNil(followed.visit(to: "Core", within: []) { other })
        }
    }
}
