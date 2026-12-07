import UIKit
import XCTest
@testable import MemeGTD

final class MarkdownComposerInputTests: XCTestCase {
    @MainActor
    func testManyExplicitLinesMatchUIKitWithoutMeasuringTheWholeText() {
        for separator in ["\n", "\r\n", "\r"] {
            let editor = makeEditor(String(repeating: "日本語のメモ・Markdown" + separator, count: 60))
            editor.font = .systemFont(ofSize: 19)
            editor.textContainerInset = UIEdgeInsets(top: 7, left: 5, bottom: 9, right: 5)
            editor.textContainer.lineFragmentPadding = 4
            let range: ClosedRange<CGFloat> = 80...160
            let expected = legacyHeight(editor, width: 230, range: range)

            editor.fitCalls = 0
            XCTAssertEqual(expected, 160)
            XCTAssertEqual(MarkdownComposerInput.fittedHeight(in: editor, width: 230, range: range), expected)
            XCTAssertEqual(editor.fitCalls, 0, "Separator: \(separator.debugDescription)")
        }
    }

    @MainActor
    func testFewCRLFLinesAndDeletionKeepTheNativeHeight() {
        let width: CGFloat = 300
        let range: ClosedRange<CGFloat> = 34...110
        let editor = makeEditor(String(repeating: "short\r\n", count: 30))
        XCTAssertEqual(MarkdownComposerInput.fittedHeight(in: editor, width: width, range: range), 110)
        XCTAssertEqual(editor.fitCalls, 0)

        editor.text = "one\r\ntwo\r\nthree\r\nfour"
        let expected = legacyHeight(editor, width: width, range: range)
        editor.fitCalls = 0
        XCTAssertLessThan(expected, range.upperBound)
        XCTAssertEqual(MarkdownComposerInput.fittedHeight(in: editor, width: width, range: range), expected)
        XCTAssertEqual(editor.fitCalls, 1)

        editor.text = ""
        XCTAssertEqual(MarkdownComposerInput.fittedHeight(in: editor, width: width, range: range), range.lowerBound)
    }

    @MainActor
    func testWrappedLinesAndJapaneseCompositionUseNativeMeasurement() {
        let width: CGFloat = 220
        let range: ClosedRange<CGFloat> = 34...140
        let editor = makeEditor(String(repeating: "長い改行なしの入力", count: 100))
        let wrapped = legacyHeight(editor, width: width, range: range)
        editor.fitCalls = 0
        XCTAssertEqual(MarkdownComposerInput.fittedHeight(in: editor, width: width, range: range), wrapped)
        XCTAssertEqual(editor.fitCalls, 1)

        editor.text = String(repeating: "日本語\n", count: 60)
        editor.composing = true
        let composing = legacyHeight(editor, width: width, range: range)
        editor.fitCalls = 0
        XCTAssertEqual(MarkdownComposerInput.fittedHeight(in: editor, width: width, range: range), composing)
        XCTAssertEqual(editor.fitCalls, 1)
    }

    @MainActor
    func testLargePasteReturnsSameHeightWithOneLessNativeMeasurement() {
        let paste = String(repeating: "SELECT value FROM items WHERE active = 1; 日本語のメモ\n", count: 4_000)
        let width: CGFloat = 320
        let editor = makeEditor("")
        let range = (editor.font!.lineHeight * 2)...(editor.font!.lineHeight * 8)
        let reference = makeEditor("")
        editor.insertText(paste)
        reference.insertText(paste)

        let before = ProcessInfo.processInfo.systemUptime
        let expected = legacyHeight(reference, width: width, range: range)
        let legacyTime = ProcessInfo.processInfo.systemUptime - before
        let start = ProcessInfo.processInfo.systemUptime
        let height = MarkdownComposerInput.fittedHeight(in: editor, width: width, range: range)
        let fastTime = ProcessInfo.processInfo.systemUptime - start

        XCTAssertEqual(editor.text, paste)
        XCTAssertEqual(height, expected)
        XCTAssertEqual(reference.fitCalls, 1)
        XCTAssertEqual(editor.fitCalls, 0)
        print("Composer fitted height after \(paste.utf8.count) UTF-8 bytes: native \(legacyTime * 1_000) ms, explicit lines \(fastTime * 1_000) ms")
    }

    @MainActor
    private func makeEditor(_ text: String) -> CountingTextView {
        let editor = CountingTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 140))
        editor.font = .systemFont(ofSize: 14)
        editor.textContainerInset = .zero
        editor.textContainer.lineFragmentPadding = 0
        editor.text = text
        return editor
    }

    @MainActor
    private func legacyHeight(_ editor: UITextView, width: CGFloat, range: ClosedRange<CGFloat>) -> CGFloat {
        let height = editor.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return ceil(min(max(height, range.lowerBound), range.upperBound))
    }
}

@MainActor
private final class CountingTextView: UITextView {
    var fitCalls = 0
    var composing = false

    override var markedTextRange: UITextRange? {
        composing ? textRange(from: beginningOfDocument, to: beginningOfDocument) : super.markedTextRange
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        fitCalls += 1
        return super.sizeThatFits(size)
    }
}
