import SwiftUI
import UIKit

/// Markdown の入力欄。記号を UIKit の入力時に変換しない（Smart Dashes 無効）。
struct MarkdownComposerInput: UIViewRepresentable {
    @Binding var text: String
    /// nil のときはフォーカスを外部から制御しない。
    var isFocused: Binding<Bool>? = nil
    let placeholder: String
    var fontSize: CGFloat = 14
    /// TextEditor と同じ余白にするときに指定する。
    var textContainerInset: UIEdgeInsets = .zero
    var lineFragmentPadding: CGFloat = 0
    /// nil のときは 2〜8 行に収める。
    var heightRange: ClosedRange<CGFloat>? = nil

    @Environment(\.isEnabled) private var isEnabled

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .systemFont(ofSize: fontSize)
        view.textColor = .label
        view.tintColor = UIColor(Color.accent)
        view.backgroundColor = .clear
        view.autocapitalizationType = .none
        view.autocorrectionType = .no
        view.smartDashesType = .no
        view.textContainerInset = textContainerInset
        view.textContainer.lineFragmentPadding = lineFragmentPadding
        view.accessibilityLabel = placeholder
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.input = self
        view.isEditable = isEnabled
        if view.text != text, view.markedTextRange == nil {
            let selection = view.selectedRange
            view.text = text
            let location = min(selection.location, text.utf16.count)
            view.selectedRange = NSRange(location: location, length: min(selection.length, text.utf16.count - location))
        }

        guard let isFocused = isFocused?.wrappedValue else {
            if !isEnabled, view.isFirstResponder { view.resignFirstResponder() }
            return
        }
        let requestedFocus = isFocused && isEnabled
        guard requestedFocus != context.coordinator.lastRequestedFocus else { return }
        context.coordinator.lastRequestedFocus = requestedFocus
        if requestedFocus, !view.isFirstResponder {
            if !view.becomeFirstResponder() {
                context.coordinator.updateFocus(view)
            }
        } else if !requestedFocus, view.isFirstResponder {
            view.resignFirstResponder()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0, let font = uiView.font else { return nil }
        let range = heightRange ?? (font.lineHeight * 2)...(font.lineHeight * 8)
        return CGSize(width: width, height: Self.fittedHeight(in: uiView, width: width, range: range))
    }

    static func fittedHeight(in view: UITextView, width: CGFloat, range: ClosedRange<CGFloat>) -> CGFloat {
        if fillsHeightWithExplicitLines(view, width: width, maximumHeight: range.upperBound) {
            return ceil(range.upperBound)
        }

        let fitted = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return ceil(min(max(fitted.height, range.lowerBound), range.upperBound))
    }

    private static func fillsHeightWithExplicitLines(_ view: UITextView, width: CGFloat, maximumHeight: CGFloat) -> Bool {
        let inset = view.textContainerInset
        let container = view.textContainer
        guard view.markedTextRange == nil,
              !view.allowsEditingTextAttributes,
              container.maximumNumberOfLines == 0,
              container.exclusionPaths.isEmpty,
              inset.top >= 0, inset.bottom >= 0,
              width - inset.left - inset.right - 2 * container.lineFragmentPadding > 0,
              maximumHeight.isFinite,
              let font = view.font, let text = view.text else { return false }

        // Use whole ascender/descent pixels only and count complete lines. Wrapping,
        // font leading and the current (possibly empty) final line can only add height.
        let minimumLineHeight = floor(min(font.lineHeight, font.ascender - font.descender))
        guard minimumLineHeight > 0 else { return false }
        let minimumInsets = floor(inset.top) + floor(inset.bottom)
        var completeLines: CGFloat = 0
        var previousWasCR = false

        // Stop early for large pastes, and leave long unbroken lines to UIKit.
        for byte in text.utf8.prefix(4096) {
            if byte == 13 || (byte == 10 && !previousWasCR) {
                completeLines += 1
                if completeLines * minimumLineHeight + minimumInsets >= maximumHeight {
                    return true
                }
            }
            previousWasCR = byte == 13
        }
        return false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(input: self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var input: MarkdownComposerInput
        var lastRequestedFocus: Bool?

        init(input: MarkdownComposerInput) {
            self.input = input
        }

        func textViewDidChange(_ textView: UITextView) {
            input.text = textView.text
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            updateFocus(textView)
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            updateFocus(textView)
        }

        func updateFocus(_ textView: UITextView) {
            // updateUIView がフォーカスを変更した場合にも、SwiftUI の更新後に通知する。
            Task { @MainActor [weak self, weak textView] in
                guard let self, let textView else { return }
                let focused = textView.isFirstResponder
                lastRequestedFocus = focused
                if let binding = input.isFocused, binding.wrappedValue != focused { binding.wrappedValue = focused }
            }
        }
    }
}
