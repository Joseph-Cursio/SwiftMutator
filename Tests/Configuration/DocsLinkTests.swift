import XCTest

/// The links and headings of a Markdown file, but for links in code and headings in code blocks.
private struct MarkdownPage {
    /// The targets of the links and images that name no site, with the line each is on.
    private(set) var relativeLinks: [(line: Int, target: String)] = []
    /// What a link can put after `#` to lead to one of its headings.
    private(set) var anchors: Set<String> = []

    init(_ text: String) {
        // The backticks or tildes that opened the code block a line is in. A line of as many or more closes it.
        var fence: String?
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let content = line.trimmingCharacters(in: .whitespaces)
            if let opened = fence {
                if content.hasPrefix(opened), Set(content).count == 1 {
                    fence = nil
                }
            } else if content.hasPrefix("```") || content.hasPrefix("~~~") {
                fence = String(content.prefix { $0 == content.first })
            } else {
                addLinks(of: line, number: index + 1)
                addAnchor(of: line)
            }
        }
    }

    private mutating func addLinks(of line: String, number: Int) {
        // Most lines hold none, and the search below is slow.
        guard line.contains("](") || line.contains("=\"") else {
            return
        }
        // Inline code can look like a link, as `[UInt8](data)` does.
        let text = line.replacing(#/`[^`]*`/#, with: "``")
        for match in text.matches(of: #/\]\(([^)\s]+)|\b(?:src|srcset|href)="([^"\s]+)/#) {
            let target = String(match.output.1 ?? match.output.2 ?? "")
            if target.firstMatch(of: #/^[A-Za-z][A-Za-z0-9+.-]*:/#) == nil {
                relativeLinks.append((number, target))
            }
        }
    }

    /// GitHub's: in lower case, without punctuation, with hyphens for spaces, and a number after a repeated one.
    private mutating func addAnchor(of line: String) {
        guard line.hasPrefix("#"), let heading = line.firstMatch(of: #/^#{1,6}\s+(.+)$/#)?.output.1 else {
            return
        }
        let anchor = String(heading.replacing(#/\[([^\]]*)\]\([^)]*\)/#) { $0.output.1 }
            .trimmingCharacters(in: .whitespaces)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber || "_- ".contains($0) }
            .map { $0 == " " ? "-" : $0 })
        var unique = anchor
        var repeats = 0
        while anchors.contains(unique) {
            repeats += 1
            unique = "\(anchor)-\(repeats)"
        }
        anchors.insert(unique)
    }
}

/// Every relative link in the docs leads to a file or folder that exists and, in a Markdown file, to a heading it has.
/// Otherwise renaming one breaks the links to it, and nothing says so (#395). Links to other sites aren't checked.
final class DocsLinkTests: XCTestCase {
    func test_everyRelativeLink_leadsToAFileAndHeadingThatExist() throws {
        let files = try Self.markdownFiles()
        // So that it can't pass by reading nothing, or only some of the folders.
        for expected in ["README.md", "Docs/Architecture.md", "Specs/README.md"] {
            XCTAssertTrue(files.contains(Self.root.appendingPathComponent(expected).path), "\(expected) wasn't read.")
        }

        var pages: [String: MarkdownPage] = [:]
        for file in files {
            pages[file] = MarkdownPage(try String(contentsOfFile: file, encoding: .utf8))
        }
        for file in files {
            for link in pages[file]?.relativeLinks ?? [] {
                if let problem = try Self.problem(with: link.target, in: file, pages: &pages) {
                    let name = file.dropFirst(Self.root.path.count + 1)
                    XCTFail("\(name):\(link.line): the link to \(link.target) is broken: \(problem).")
                }
            }
        }
    }

    func test_aLinkToNoFile_orToNoHeading_isBroken() throws {
        let readme = Self.root.appendingPathComponent("README.md").path
        let checks = Self.root.appendingPathComponent("Docs/ci-checks.md").path
        var pages = [readme: MarkdownPage("## Install"), checks: MarkdownPage("## Exit status")]

        XCTAssertNil(try Self.problem(with: "#install", in: readme, pages: &pages))
        XCTAssertNil(try Self.problem(with: "Docs", in: readme, pages: &pages))
        XCTAssertNil(try Self.problem(with: "Docs/ci-checks.md#exit-status", in: readme, pages: &pages))
        // Only a Markdown file's headings are known.
        XCTAssertNil(try Self.problem(with: "Package.swift#L1", in: readme, pages: &pages))

        XCTAssertEqual(try Self.problem(with: "Docs/none.md", in: readme, pages: &pages), "there is no Docs/none.md")
        XCTAssertEqual(try Self.problem(with: "#none", in: readme, pages: &pages), "README.md has no heading for #none")
        XCTAssertEqual(
            try Self.problem(with: "Docs/ci-checks.md#none", in: readme, pages: &pages),
            "ci-checks.md has no heading for #none"
        )
    }

    func test_links_areReadOutsideCode_withTheirLines() {
        let page = MarkdownPage(
            """
            [One](a.md) and [`two`](b.md#c), not [a site](https://example.com) or [mail](mailto:a@example.com).
            `[UInt8](data)` is code.
            <source srcset="h.png 2x">
            ````markdown
            [In a block](d.md)
            ```
            [Still in it](e.md)
            ````swift
            [And here](g.md)
            ````
            <img alt="An image" src="f.png">
            """
        )

        XCTAssertEqual(
            page.relativeLinks.map { "\($0.line) \($0.target)" },
            ["1 a.md", "1 b.md#c", "3 h.png", "11 f.png"]
        )
    }

    // As GitHub makes them.
    func test_anchors_areTheHeadingsInLowerCase_withoutPunctuation() {
        let page = MarkdownPage(
            """
            # Code an `#if` leaves out
            ## Mutants that don't compile
            ### A [link](a.md) in_a heading
            ## Same
            ## Same
            ```
            # A comment in a block
            ```
            """
        )

        XCTAssertEqual(page.anchors, [
            "code-an-if-leaves-out", "mutants-that-dont-compile", "a-link-in_a-heading", "same", "same-1",
        ])
    }

    /// What is wrong with a link to `target` in `file`, or nil if it leads somewhere. `pages` keeps the pages it reads.
    private static func problem(
        with target: String,
        in file: String,
        pages: inout [String: MarkdownPage]
    ) throws -> String? {
        let parts = target.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let path = parts[0].removingPercentEncoding ?? parts[0]
        let folder = URL(fileURLWithPath: file).deletingLastPathComponent()
        let linked = path.isEmpty ? file : folder.appendingPathComponent(path).standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: linked) else {
            return "there is no \(path)"
        }
        guard parts.count == 2, linked.hasSuffix(".md") else {
            return nil
        }
        let page = try pages[linked] ?? MarkdownPage(String(contentsOfFile: linked, encoding: .utf8))
        pages[linked] = page
        let name = URL(fileURLWithPath: linked).lastPathComponent
        return page.anchors.contains(parts[1]) ? nil : "\(name) has no heading for #\(parts[1])"
    }

    /// The project's own Markdown files: those at the root, and all in Docs, Specs and AcceptanceTests/slow. The
    /// projects in Repositories have docs of their own.
    private static func markdownFiles() throws -> [String] {
        let atTheRoot = try FileManager.default.contentsOfDirectory(atPath: root.path)
        let inFolders = try ["Docs", "Specs", "AcceptanceTests/slow"].flatMap { folder in
            try FileManager.default.subpathsOfDirectory(atPath: root.appendingPathComponent(folder).path)
                .map { "\(folder)/\($0)" }
        }
        return (atTheRoot + inFolders)
            .filter { $0.hasSuffix(".md") }
            .sorted()
            .map { root.appendingPathComponent($0).path }
    }

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // Configuration
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent()
}
