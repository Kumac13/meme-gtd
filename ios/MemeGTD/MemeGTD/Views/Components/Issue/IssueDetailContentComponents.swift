import SwiftUI

struct IssueItemMenu: View {
    var onCopy: (() -> Void)?
    var commentQuote: CommentQuote?
    var onCreateFromComment: ((CommentCreationKind) -> Void)?
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?
    var mutationsDisabled = false
    var deletionDisabled = false
    var onOpen: (() -> Void)?

    var body: some View {
        Menu {
            if let onOpen {
                Button(action: onOpen) {
                    Label("Open task", systemImage: "arrow.right")
                }
            }
            if let onCopy {
                Button(action: onCopy) {
                    Label("Copy", systemImage: "doc.on.doc")
                }
            }
            if let commentQuote, commentQuote.issueId > 0 {
                Button {
                    UIPasteboard.general.string = commentQuote.markdown
                    HapticManager.notification(.success)
                } label: {
                    Label("Copy as quote", systemImage: "quote.bubble")
                }
            }
            if let onCreateFromComment {
                ForEach(CommentCreationKind.allCases, id: \.self) { kind in
                    Button { onCreateFromComment(kind) } label: {
                        Label(kind.menuTitle, systemImage: kind.icon)
                    }
                }
            }
            if let onEdit {
                Button(action: onEdit) {
                    Label("Edit", systemImage: "pencil")
                }
                .disabled(mutationsDisabled)
            }
            if let onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                }
                .disabled(mutationsDisabled || deletionDisabled)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .frame(width: 28, height: 20)
                .contentShape(Rectangle())
        }
    }
}

struct CommentQuote {
    let bodyMd: String
    let issueId: Int

    var markdown: String {
        let lines = bodyMd
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        return lines.map { "> " + $0 }.joined(separator: "\n") + " #\(issueId)"
    }
}

struct IssueContentCard: View {
    let bodyMd: String
    let createdAt: String
    let updatedAt: String
    var pending = false
    let emptyText: String
    var authorship: ContentAuthorship?
    var copyText: String? = nil
    var commentQuote: CommentQuote?
    var onCreateFromComment: ((CommentCreationKind) -> Void)?
    var mutationsDisabled = false
    var deletionDisabled = false
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?
    var onIssueTap: ((Int, String) -> Void)?
    var issueReferenceTitles = IssueReferenceTitles()
    var onTodoToggle: ((Int, Bool) -> Void)?

    var body: some View {
        IssueAreaCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    IssueContentTimestamp(createdAt: createdAt, updatedAt: updatedAt, authorship: authorship)
                    Spacer()
                    IssueItemMenu(
                        onCopy: {
                            UIPasteboard.general.string = copyText ?? bodyMd
                            HapticManager.notification(.success)
                        },
                        commentQuote: commentQuote,
                        onCreateFromComment: onCreateFromComment,
                        onEdit: onEdit,
                        onDelete: onDelete,
                        mutationsDisabled: mutationsDisabled,
                        deletionDisabled: deletionDisabled
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, -2)

                if bodyMd.isEmpty {
                    Text(emptyText)
                        .font(.system(size: 14))
                        .foregroundColor(.textSecondary)
                        .italic()
                        .pendingSyncDot(pending)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)
                } else {
                    ThreadItem(
                        bodyMd: bodyMd,
                        pending: pending,
                        labels: nil,
                        showMenu: false,
                        onIssueTap: onIssueTap,
                        issueReferenceTitles: issueReferenceTitles,
                        onTodoToggle: onTodoToggle
                    )
                }
            }
        }
    }
}

struct IssueTimeline: View {
    let entries: [TimelineEntry]
    let issueId: Int
    var pendingComments: Set<Int> = []
    var mutationsDisabled = false
    var deletionDisabled = false
    let onEditComment: (Comment) -> Void
    let onDeleteComment: (Comment) -> Void
    var onCreateFromComment: ((Comment, CommentCreationKind) -> Void)?
    var onIssueTap: ((Int, String) -> Void)?
    var issueReferenceTitles = IssueReferenceTitles()
    var onTodoToggle: ((Comment, Int, Bool) -> Void)?
    var issueLinks: [IssueLink] = []
    var onOriginCommentTap: ((Int) -> Void)?

    var body: some View {
        ForEach(entries) { entry in
            VStack(spacing: 0) {
                IssueSectionConnector()

                switch entry {
                case .comment(let comment):
                    IssueContentCard(
                        bodyMd: comment.bodyMd,
                        createdAt: comment.createdAt,
                        updatedAt: comment.updatedAt,
                        pending: pendingComments.contains(comment.id),
                        emptyText: "No comment provided.",
                        authorship: ContentAuthorship(
                            createdBy: comment.createdBy, lastEditedBy: comment.lastEditedBy, isComment: true
                        ),
                        commentQuote: CommentQuote(bodyMd: comment.bodyMd, issueId: issueId),
                        onCreateFromComment: onCreateFromComment.map { create in
                            { kind in create(comment, kind) }
                        },
                        mutationsDisabled: mutationsDisabled,
                        deletionDisabled: deletionDisabled,
                        onEdit: { onEditComment(comment) },
                        onDelete: { onDeleteComment(comment) },
                        onIssueTap: onIssueTap,
                        issueReferenceTitles: issueReferenceTitles,
                        onTodoToggle: onTodoToggle.map { toggle in
                            { index, checked in toggle(comment, index, checked) }
                        }
                    )
                case .activity(let activity):
                    ActivityItemView(
                        activity: activity, issueId: issueId, isLast: entry.id == entries.last?.id,
                        issueLinks: issueLinks, onOriginCommentTap: onOriginCommentTap
                    )
                }
            }
            .id(entry.id)
        }
    }
}

private struct IssueContentTimestamp: View {
    let createdAt: String
    let updatedAt: String
    let authorship: ContentAuthorship?

    var body: some View {
        HStack(spacing: 4) {
            let isEdited = authorship?.isEdited ?? (updatedAt != createdAt)
            Text(TimelineHelpers.relativeTimeString(iso: isEdited ? updatedAt : createdAt))
            if let authorship {
                Text("(\(authorship.label))")
            } else if isEdited {
                Text("(edited)")
            }
        }
        .font(.system(size: 11))
        .foregroundColor(Color(.systemGray))
    }
}

/// 端末にまだ過去のコメントがないときの案内。
struct IssueHistoryNotice: View {
    let delivery: ThreadDelivery

    var body: some View {
        if !delivery.historyAvailable {
            Text("Earlier replies have not been downloaded.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

/// Detail のタイトルと、その末尾に続く `#id`。
struct IssueDetailTitle: View {
    let title: String
    /// 負数（端末内だけの行）と nil では番号を出さない。
    var id: Int?

    var body: some View {
        Group {
            if let id, id > 0 {
                Text("\(Text(title)) \(Text(verbatim: "#\(id)").fontWeight(.regular).foregroundColor(.textSecondary))")
            } else {
                Text(title)
            }
        }
        .font(.system(size: 18, weight: .semibold))
        .foregroundColor(.textPrimary)
    }
}

/// ツールバーのタイトルに続く `#id`。タイトルが省略されても番号は残す。
struct ToolbarIssueID: View {
    let id: Int?

    var body: some View {
        if let id, id > 0 {
            Text(verbatim: "#\(id)")
                .font(.headline.weight(.regular))
                .foregroundStyle(Color.textSecondary)
                .fixedSize()
        }
    }
}
