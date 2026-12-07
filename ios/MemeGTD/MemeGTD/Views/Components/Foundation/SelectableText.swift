import SwiftUI
import UIKit

extension EnvironmentValues {
    @Entry var selectableTextDidSelect: ((UITextView) -> Void)? = nil
    @Entry var selectableTextDidRequestLinkAction: (() -> Void)? = nil
}

/// 読み取り専用の本文に、iOS 標準の範囲選択とコピーメニューを提供する。
struct SelectableText: UIViewRepresentable {
    let content: NSAttributedString
    var drawsMarkdownQuotes = false

    @Environment(\.openURL) private var openURL
    @Environment(\.selectableTextDidSelect) private var didSelect
    @Environment(\.selectableTextDidRequestLinkAction) private var didRequestLinkAction

    func makeUIView(context: Context) -> UITextView {
        let view: UITextView
        if drawsMarkdownQuotes {
            let layout = MarkdownQuoteLayoutManager()
            let container = NSTextContainer()
            let storage = NSTextStorage()
            storage.addLayoutManager(layout)
            layout.addTextContainer(container)
            view = UITextView(frame: .zero, textContainer: container)
        } else {
            view = UITextView()
        }
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.tintColor = UIColor(Color.accent)
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.linkTextAttributes = [
            .foregroundColor: UIColor(Color.accent),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.openURL = openURL
        context.coordinator.didSelect = didSelect
        context.coordinator.didRequestLinkAction = didRequestLinkAction
        // 親ビューが更新されても、本文が同じなら現在の選択範囲を保つ。
        context.coordinator.apply(content, to: view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let height = context.coordinator.fittingHeight(for: uiView, width: width)
        return CGSize(width: width, height: height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var openURL: OpenURLAction?
        var didSelect: ((UITextView) -> Void)?
        var didRequestLinkAction: (() -> Void)?

        private var appliedContent: NSAttributedString?
        private var measuredTraits: UITraitCollection?
        private var measuredDirection: UIUserInterfaceLayoutDirection?
        private var measuredHeights: [CGFloat: CGFloat] = [:]

        func apply(_ content: NSAttributedString, to view: UITextView) {
            if let appliedContent, appliedContent === content || appliedContent.isEqual(to: content) { return }
            let oldText = appliedContent?.string as NSString?
            let selection = oldText == content.string as NSString ? view.selectedRange : nil
            appliedContent = content
            measuredHeights.removeAll(keepingCapacity: true)
            view.attributedText = content
            if let selection, selection.length > 0 {
                view.selectedRange = selection
            }
        }

        func fittingHeight(for view: UITextView, width: CGFloat) -> CGFloat {
            let traits = view.traitCollection
            let direction = view.effectiveUserInterfaceLayoutDirection
            if measuredTraits != traits || measuredDirection != direction {
                measuredTraits = traits
                measuredDirection = direction
                measuredHeights.removeAll(keepingCapacity: true)
            }
            if let measured = measuredHeights[width] { return measured }

            let size = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            let height = ceil(size.height)
            if measuredHeights.count == 4 { measuredHeights.removeAll(keepingCapacity: true) }
            measuredHeights[width] = height
            return height
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if textView.selectedRange.length > 0 { didSelect?(textView) }
        }

        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case .link(let url) = textItem.content, let openURL else { return defaultAction }
            didRequestLinkAction?()
            return UIAction { _ in openURL(url) }
        }
    }
}

extension NSAttributedString.Key {
    static let markdownQuote = Self("MemeGTD.MarkdownQuote")
}

private final class MarkdownQuoteLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard glyphsToShow.length > 0, let storage = textStorage,
              let container = textContainer(forGlyphAt: glyphsToShow.location, effectiveRange: nil) else {
            return
        }

        // 引用の目印を文字列の外に描き、選択範囲やコピーした本文に混ぜない。
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        UIColor.systemGray3.setFill()
        storage.enumerateAttribute(.markdownQuote, in: characters) { value, range, _ in
            guard value != nil else { return }
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let bounds = boundingRect(forGlyphRange: glyphs, in: container)
            let bar = CGRect(x: origin.x, y: origin.y + bounds.minY, width: 3, height: bounds.height)
            UIBezierPath(roundedRect: bar, cornerRadius: 1.5).fill()
        }
    }
}
