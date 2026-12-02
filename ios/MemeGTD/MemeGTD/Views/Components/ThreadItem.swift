import SwiftUI

/// Thread item matching MemoTimelineItem layout. Uses shared MemoBody.
/// Timestamps and date bucket headers are rendered externally in MemoDetailView.
struct ThreadItem: View {
    let bodyMd: String
    var pending = false
    var labels: [String]?
    var showMenu: Bool = true
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?
    var onCopy: (() -> Void)?
    var commentQuote: CommentQuote?
    var onCreateFromComment: ((CommentCreationKind) -> Void)?
    var onIssueTap: ((Int, String) -> Void)?
    var issueReferenceTitles = IssueReferenceTitles()
    var onTodoToggle: ((Int, Bool) -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            MemoBody(bodyMd: bodyMd, labels: labels, onIssueTap: onIssueTap, issueReferenceTitles: issueReferenceTitles, onTodoToggle: onTodoToggle)
                .pendingSyncDot(pending)
                .frame(maxWidth: .infinity, alignment: .leading)

            if showMenu {
                IssueItemMenu(onCopy: onCopy, commentQuote: commentQuote, onCreateFromComment: onCreateFromComment, onEdit: onEdit, onDelete: onDelete)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
