import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct MemoTimelineItem: View {
    let memo: Memo
    var pending = false
    var snippet: String? = nil
    var searchQuery: String? = nil
    var issueReferenceTitles = IssueReferenceTitles()
    var onIssueTap: ((Int, String) -> Void)?
    let onOpen: () -> Void
    @State private var interaction = ThreadInteraction()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                MemoBody(
                    bodyMd: memo.bodyMd,
                    labels: memo.labels,
                    searchQuery: searchQuery,
                    onIssueTap: onIssueTap,
                    issueReferenceTitles: issueReferenceTitles
                )
                    .pendingSyncDot(pending)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

                // Comment count (right edge)
                if let count = memo.commentCount, count > 0 {
                    Image(systemName: "bubble.right")
                        .font(.system(size: 11))
                        .foregroundColor(.textSecondary)
                        .padding(.top, 2)
                }
            }

            if let snippet = snippet, let query = searchQuery, !query.isEmpty {
                Text(highlightKeyword(in: snippet, query: query))
                    .lineLimit(2)
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .environment(\.selectableTextDidSelect) { interaction.selectedText = $0 }
        .environment(\.selectableTextDidRequestLinkAction) {
            interaction.lastLinkActionRequest = ProcessInfo.processInfo.systemUptime
        }
        .gesture(MemoThreadTap(interaction: interaction, action: onOpen))
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open Memo"), onOpen)
    }
}

private final class ThreadInteraction {
    weak var selectedText: UITextView?
    var lastLinkActionRequest: TimeInterval = -.infinity

    var hasSelection: Bool {
        (selectedText?.selectedRange.length ?? 0) > 0
    }
}

private struct MemoThreadTap: UIGestureRecognizerRepresentable {
    let interaction: ThreadInteraction
    let action: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(interaction: interaction)
    }

    func makeUIGestureRecognizer(context: Context) -> ShortTapRecognizer {
        let recognizer = ShortTapRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = false
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: ShortTapRecognizer, context: Context) {
        guard recognizer.state == .recognized, !interaction.hasSelection else { return }
        // UIKit は行のデリゲートより先にリンクアクションを求めることがある。
        if let textTouchBeganAt = context.coordinator.textTouchBeganAt,
           interaction.lastLinkActionRequest >= textTouchBeganAt { return }
        action()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let interaction: ThreadInteraction
        private(set) var textTouchBeganAt: TimeInterval?

        init(interaction: ThreadInteraction) {
            self.interaction = interaction
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // 編集メニューへのタップも行の座標に重なるため、行全体の選択状態を見る。
            guard !interaction.hasSelection else { return false }
            // 減速停止のタッチはスクロール側に任せる。
            textTouchBeganAt = nil
            var view = touch.view
            while let candidate = view {
                if let scrollView = candidate as? UIScrollView,
                   scrollView.isDragging || scrollView.isDecelerating {
                    return false
                }
                if candidate is UITextView { textTouchBeganAt = touch.timestamp }
                view = candidate.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // 本文の短いタップを開く一方、パンは UIKit の通常の優先順位に任せる。
            guard !(otherGestureRecognizer is UIPanGestureRecognizer) else { return false }
            var view = otherGestureRecognizer.view
            while let candidate = view {
                if candidate is UITextView { return true }
                view = candidate.superview
            }
            return false
        }
    }

    final class ShortTapRecognizer: UITapGestureRecognizer {
        private var beganAt: TimeInterval?
        private let longPressDuration = UILongPressGestureRecognizer().minimumPressDuration

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            beganAt = beganAt ?? touches.first?.timestamp
            super.touchesBegan(touches, with: event)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            // テキスト選択の対象外となる余白でも、長押しから詳細を開かない。
            if let beganAt, touches.contains(where: { $0.timestamp - beganAt >= longPressDuration }) {
                state = .failed
                return
            }
            super.touchesEnded(touches, with: event)
        }

        override func reset() {
            super.reset()
            beganAt = nil
        }
    }
}
