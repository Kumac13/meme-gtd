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
    let isLastMemo: Bool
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
        .gesture(MemoThreadTap(interaction: interaction, isLastMemo: isLastMemo, action: onOpen))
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
    let isLastMemo: Bool
    let action: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(interaction: interaction, isLastMemo: isLastMemo)
    }

    func makeUIGestureRecognizer(context: Context) -> ShortTapRecognizer {
        let recognizer = ShortTapRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = false
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: ShortTapRecognizer, context: Context) {
        context.coordinator.isLastMemo = isLastMemo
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
        var isLastMemo: Bool
        private(set) var textTouchBeganAt: TimeInterval?

        init(interaction: ThreadInteraction, isLastMemo: Bool) {
            self.interaction = interaction
            self.isLastMemo = isLastMemo
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // 編集メニューへのタップも行の座標に重なるため、行全体の選択状態を見る。
            guard !interaction.hasSelection else { return false }
            // 一覧が移動中のタッチはスクロール側に任せる。
            textTouchBeganAt = nil
            var reboundPan: UIPanGestureRecognizer?
            var view = touch.view
            while let candidate = view {
                if let scrollView = candidate as? UIScrollView,
                   scrollView.isDragging || scrollView.isDecelerating {
                    guard isReboundingAtBottom(scrollView) else { return false }
                    reboundPan = scrollView.panGestureRecognizer
                }
                if candidate is UITextView { textTouchBeganAt = touch.timestamp }
                view = candidate.superview
            }
            (gestureRecognizer as? ShortTapRecognizer)?.reboundPan = reboundPan
            return true
        }

        private func isReboundingAtBottom(_ scrollView: UIScrollView) -> Bool {
            // 末尾に到達して指が離れた後の反動中も、表示中の最後のメモは開ける。
            guard isLastMemo, scrollView.isDecelerating,
                  scrollView.panGestureRecognizer.state == .possible else { return false }
            let insets = scrollView.adjustedContentInset
            let bottom = max(-insets.top, scrollView.contentSize.height - scrollView.bounds.height + insets.bottom)
            return scrollView.contentOffset.y >= bottom
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // 一覧のパンとの同時認識は、末尾の反動を止める接触に限る。
            if otherGestureRecognizer is UIPanGestureRecognizer {
                return otherGestureRecognizer === (gestureRecognizer as? ShortTapRecognizer)?.reboundPan
            }
            var view = otherGestureRecognizer.view
            while let candidate = view {
                if candidate is UITextView { return true }
                view = candidate.superview
            }
            return false
        }
    }

    final class ShortTapRecognizer: UITapGestureRecognizer {
        weak var reboundPan: UIPanGestureRecognizer?
        private var beganAt: TimeInterval?
        private var reboundTapOrigin: CGPoint?
        private let maximumReboundMovement: CGFloat = 10
        private let longPressDuration = UILongPressGestureRecognizer().minimumPressDuration

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            beganAt = beganAt ?? touches.first?.timestamp
            if reboundPan != nil, reboundTapOrigin == nil {
                reboundTapOrigin = touches.first?.location(in: nil)
            }
            super.touchesBegan(touches, with: event)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            if movedTooFarDuringRebound(touches) {
                state = .failed
                return
            }
            super.touchesMoved(touches, with: event)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            if movedTooFarDuringRebound(touches) {
                state = .failed
                return
            }
            // テキスト選択の対象外となる余白でも、長押しから詳細を開かない。
            if let beganAt, touches.contains(where: { $0.timestamp - beganAt >= longPressDuration }) {
                state = .failed
                return
            }
            super.touchesEnded(touches, with: event)
        }

        private func movedTooFarDuringRebound(_ touches: Set<UITouch>) -> Bool {
            guard let reboundTapOrigin else { return false }
            // パンと同時認識する場合も、指が移動した操作はタップにしない。
            return touches.contains { touch in
                let location = touch.location(in: nil)
                return hypot(location.x - reboundTapOrigin.x, location.y - reboundTapOrigin.y) >= maximumReboundMovement
            }
        }

        override func reset() {
            super.reset()
            beganAt = nil
            reboundPan = nil
            reboundTapOrigin = nil
        }
    }
}
