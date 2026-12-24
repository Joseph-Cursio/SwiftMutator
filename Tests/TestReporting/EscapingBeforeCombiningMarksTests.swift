@testable import muterCore
import XCTest

/// A character with a meaning, followed by a combining mark, is one `Character` with it, but a shell and Markdown read
/// it by itself, so it must be escaped as it is alone. The marks are an acute accent, and the one that makes an emoji.
/// The texts are compared by their scalars, as Swift would take some different ones as equal.
final class EscapingBeforeCombiningMarksTests: XCTestCase {
    private let marks = ["\u{301}", "\u{FE0F}"]

    func test_aQuote_isEscapedForAShell() {
        for mark in marks {
            assertSame(Logger.shellQuoted("q'\(mark).yml"), "'q'\\''\(mark).yml'")
            assertSame(Logger.shellWord("q'\(mark).yml"), "'q'\\''\(mark).yml'")
        }
    }

    // The shell itself says whether a command would paste.
    func test_aShellReadsTheTextBack() throws {
        for text in ["q'\u{301}.yml", "'\u{FE0F}'\u{301}", "it's", "a\\'\u{301} $HOME `b`"] {
            let output = Pipe()
            let shell = Process()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = ["-c", "printf %s \(Logger.shellQuoted(text))"]
            shell.standardOutput = output
            try shell.run()
            let data = try output.fileHandleForReading.readToEnd() ?? Data()
            shell.waitUntilExit()

            XCTAssertEqual(shell.terminationStatus, 0, text)
            XCTAssertEqual(data, Data(text.utf8), text)
        }
    }

    func test_formatting_isEscapedInMarkdown() {
        for mark in marks {
            assertSame(MarkdownText.plain("a|\(mark)b*\(mark)"), "a\\|\(mark)b\\*\(mark)")
            assertSame(MarkdownText.codeInCell("a|\(mark)b"), "`a\\|\(mark)b`")
            assertSame(MarkdownText.code("a`\(mark)b"), "``a`\(mark)b``")
            assertSame(MarkdownText.code("`\(mark)b"), "`` `\(mark)b ``")
        }
    }

    private func assertSame(_ text: String, _ expected: String, line: UInt = #line) {
        XCTAssertEqual(Array(text.unicodeScalars), Array(expected.unicodeScalars), "\(text) \(expected)", line: line)
    }
}
