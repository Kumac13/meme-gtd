import UIKit
import XCTest
@testable import MemeGTD

@MainActor
final class MarkdownSelectionTests: XCTestCase {
    func testAdjacentBlocksShareTextAndPreserveInlineFormatting() throws {
        let markdown = """
        # Heading
        First paragraph

        Second paragraph with **bold** and [#42](/memos/42).
        - Item
          - Nested
        > Quoted
        - [x] Done
        """
        let segments = MarkdownBody(markdown, searchQuery: "Second").segments()
        XCTAssertEqual(segments.count, 1)
        guard case .text(let text) = try XCTUnwrap(segments.first) else {
            return XCTFail("Expected one selectable text segment")
        }
        XCTAssertEqual(text.string, """
        Heading
        First paragraph

        Second paragraph with bold and #42.
        •	Item
        •	Nested
        Quoted
        •	[x] Done
        """)

        let plain = text.string as NSString
        func attribute(_ key: NSAttributedString.Key, at word: String) -> Any? {
            let range = plain.range(of: word)
            guard range.location != NSNotFound else { return nil }
            return text.attribute(key, at: range.location, effectiveRange: nil)
        }
        let headingFont = try XCTUnwrap(attribute(.font, at: "Heading") as? UIFont)
        let bodyFont = try XCTUnwrap(attribute(.font, at: "First") as? UIFont)
        let boldFont = try XCTUnwrap(attribute(.font, at: "bold") as? UIFont)
        XCTAssertGreaterThan(headingFont.pointSize, bodyFont.pointSize)
        XCTAssertTrue(boldFont.fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertNotEqual(attribute(.foregroundColor, at: "Second") as? UIColor,
                          attribute(.foregroundColor, at: "First") as? UIColor)
        let memoLink = try XCTUnwrap(attribute(.link, at: "#42") as? URL)
        XCTAssertEqual(parseInternalIssueURL(memoLink)?.id, 42)
        XCTAssertNotNil(attribute(.markdownQuote, at: "Quoted"))
        let itemStyle = try XCTUnwrap(attribute(.paragraphStyle, at: "Item") as? NSParagraphStyle)
        let nestedStyle = try XCTUnwrap(attribute(.paragraphStyle, at: "Nested") as? NSParagraphStyle)
        XCTAssertGreaterThan(itemStyle.headIndent, itemStyle.firstLineHeadIndent)
        XCTAssertEqual(nestedStyle.headIndent - itemStyle.headIndent, 16)
    }

    func testInteractiveAndStandaloneBlocksSplitSelection() {
        let markdown = """
        Before
        - [ ] Interactive
        After checkbox

        | Header |
        | --- |
        | Cell |

        After table
        ```swift
        let a = 0
        ```
        After code
        ![Image](https://example.com/image.png)
        After image
        ```mermaid
        graph TD
        ```
        After diagram
        """
        let segments = MarkdownBody(markdown, onTodoToggle: { _, _ in }).segments()
        let kinds = segments.map { segment in
            switch segment {
            case .text(let text): return text.string
            case .block(.todoItem): return "checkbox"
            case .block(.table): return "table"
            case .block(.codeBlock): return "code"
            case .block(.image): return "image"
            case .block(.mermaidBlock): return "diagram"
            case .block: return "unexpected"
            }
        }
        XCTAssertEqual(kinds, [
            "Before", "checkbox", "After checkbox\n", "table", "After table", "code",
            "After code", "image", "After image", "diagram", "After diagram",
        ])
    }
}
