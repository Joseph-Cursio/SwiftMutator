@testable import muterCore
import SwiftParser
import SwiftSyntax
import XCTest

extension ReplaceNilCoalescingOperatorTests {
    // A chain of operators folds into a tree as deep as the chain is long. A generated one mustn't overflow the stack
    // of the thread that looks at its file, which would end the whole run. A detached task has a thread like that one,
    // whose stack is 512 KB on macOS, where the main thread's is 8 MB.
    func test_aLongChainOfOperators_doesNotOverflowTheStack() async {
        for (term, takesItsType) in [("0", true), ("name", false)] {
            let chain = repeatElement(term, count: 3_000).joined(separator: " + ")
            for code in [chain, "(\(chain))", "(unsafe \(chain))"] {
                let answer = await Task.detached {
                    let item = Parser.parse(source: code).statements.first?.item
                    return item?.as(ExprSyntax.self)?.takesItsTypeFromItsContext
                }.value
                XCTAssertEqual(answer, takesItsType, String(code.prefix(20)))
            }
        }
    }
}
