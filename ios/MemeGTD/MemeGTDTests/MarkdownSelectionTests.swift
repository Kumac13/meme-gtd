import SwiftUI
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

    func testLongPlainTextAndInlineSyntaxMatchTheReferenceParser() throws {
        let japanese = Array(repeating: "午前の会議で資料を確認しました。", count: 800).joined(separator: "\n")
        let inputs = [
            japanese,
            "SELECT customer, name FROM customers\nWHERE date BETWEEN 2024 AND 2026",
            "SELECT a_b, f(x) FROM users WHERE x <= 1 AND s = '&amp;'",
            "Keep https://example.com and www.example.com and me@example.com clickable",
            "Hard break  \nNext line and **bold**",
        ]
        for text in inputs {
            let reference = try AttributedString(
                markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
            XCTAssertEqual(renderInlineMarkdown(text), reference)
        }
    }

    func testPlainBlockFastPathPreservesWhitespaceAndNormalizesOnlyLineEndings() throws {
        let text = "\r\n\n次回   会議\t\r午後\r\n\r\n"
        let blocks = parseBlocks(text)
        XCTAssertEqual(blocks.count, 1)
        guard case .text(let plain) = try XCTUnwrap(blocks.first) else {
            return XCTFail("Expected plain block")
        }
        XCTAssertEqual(plain, "次回   会議\t\n午後\n\n")
        XCTAssertTrue(parseBlocks("\r\n\n").isEmpty)
    }

    func testSegmentCacheUsesExactRenderSettingsAndPreservesLongText() throws {
        let cache = MarkdownBody.RenderCache()
        let markdown = Array(repeating: "午前の会議で資料を確認しました。", count: 800).joined(separator: "\n")
        func rendered(_ body: MarkdownBody, scheme: ColorScheme = .light) throws -> NSAttributedString {
            guard case .text(let text) = try XCTUnwrap(body.cachedSegments(in: cache, colorScheme: scheme).first) else {
                XCTFail("Expected selectable text")
                return NSAttributedString()
            }
            return text
        }

        let initial = try rendered(MarkdownBody(markdown))
        XCTAssertEqual(initial.string, markdown)
        XCTAssertTrue(initial === (try rendered(MarkdownBody(markdown))))
        let reopened = MarkdownBody(markdown).cachedSegments(in: .init(), colorScheme: .light)
        guard case .text(let cached) = try XCTUnwrap(reopened.first) else {
            return XCTFail("Expected cached selectable text")
        }
        XCTAssertTrue(initial === cached)
        let resized = try rendered(MarkdownBody(markdown, fontSize: 20))
        XCTAssertFalse(initial === resized)
        XCTAssertEqual((resized.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize, 20)
        let dark = try rendered(MarkdownBody(markdown, fontSize: 20), scheme: .dark)
        XCTAssertFalse(resized === dark)
        let searched = try rendered(MarkdownBody(markdown, searchQuery: "会議"))
        let hit = (searched.string as NSString).range(of: "会議")
        XCTAssertNotEqual(searched.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor,
                          searched.attribute(.foregroundColor, at: hit.location, effectiveRange: nil) as? UIColor)
    }

    func testReopenedLinkLabelsUseCurrentReferenceTitles() throws {
        let markdown = "See [#42](/tasks/42)"
        func titles(named title: String) -> IssueReferenceTitles {
            IssueReferenceTitles(links: [
                IssueLink(
                    id: 1, sourceIssueId: 1, targetIssueId: 42, linkType: .relates, createdAt: "",
                    direction: .outgoing, targetIssue: TargetIssue(id: 42, type: "task", title: title, status: "open")
                ),
            ])
        }
        func render(_ title: String) throws -> NSAttributedString {
            let body = MarkdownBody(markdown, issueReferenceTitles: titles(named: title))
            guard case .text(let text) = try XCTUnwrap(body.cachedSegments(in: .init(), colorScheme: .light).first) else {
                XCTFail("Expected selectable issue reference")
                return NSAttributedString()
            }
            return text
        }
        let first = try render("Old title")
        let changed = try render("Current title")
        XCTAssertEqual(first.string, "See #42: Old title")
        XCTAssertEqual(changed.string, "See #42: Current title")
        let link = changed.attribute(.link, at: 4, effectiveRange: nil) as? URL
        XCTAssertEqual(link.flatMap { parseInternalIssueURL($0)?.id }, 42)
    }

    func testCodeHighlightKeepsTextColorsAndReadyToDisplayResult() async throws {
        let code = "const answer = 42;"
        let input = CodeHighlightCache.Input(code: code as NSString, language: "javascript", size: 14)
        let result = await CodeHighlightCache.highlight(input)
        let highlighted = try XCTUnwrap(result)
        XCTAssertEqual(highlighted.string, code)
        XCTAssertTrue(CodeHighlightCache.cached(input) === highlighted)
        XCTAssertEqual((highlighted.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize, 13)

        var colors: Set<UIColor> = []
        highlighted.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: highlighted.length)) {
            color, _, _ in
            if let color = color as? UIColor { colors.insert(color) }
        }
        XCTAssertGreaterThan(colors.count, 1)
        XCTAssertNil(CodeHighlightCache.cached(.init(code: code as NSString, language: "javascript", size: 20)))
    }

    func testSelectableLayoutCachesEachWidthAndKeepsSelectionOnStyleChanges() {
        let view = MeasuringTextView()
        let coordinator = SelectableText.Coordinator()
        let text = NSAttributedString(string: "選択できる本文")
        coordinator.apply(text, to: view)
        XCTAssertEqual(coordinator.fittingHeight(for: view, width: 300), 103)
        XCTAssertEqual(coordinator.fittingHeight(for: view, width: 300), 103)
        XCTAssertEqual(coordinator.fittingHeight(for: view, width: 400), 104)
        XCTAssertEqual(coordinator.fittingHeight(for: view, width: 300), 103)
        XCTAssertEqual(view.measurements, 2)

        let selection = NSRange(location: 0, length: 2)
        view.selectedRange = selection
        let recolored = NSAttributedString(string: text.string, attributes: [.foregroundColor: UIColor.red])
        coordinator.apply(recolored, to: view)
        XCTAssertEqual(view.selectedRange, selection)
        XCTAssertEqual(coordinator.fittingHeight(for: view, width: 300), 103)
        XCTAssertEqual(view.measurements, 3)
    }

    private final class MeasuringTextView: UITextView {
        private(set) var measurements = 0

        override func sizeThatFits(_ size: CGSize) -> CGSize {
            measurements += 1
            return CGSize(width: size.width, height: 99.5 + size.width / 100)
        }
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
