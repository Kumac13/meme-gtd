import Combine
import SwiftUI

@MainActor
class MemoDetailViewModel: ObservableObject, IssueMetadataManaging, IssueRelationManaging, IssueBookmarkProvider, IssueCopyProvider, IssueJSONCopyProvider {
    var issueTypeLabel: String { "memo" }
    var isBookmarked: Bool { memo?.isBookmarked ?? false }
    var issueLabels: [String] { memo?.labels ?? [] }
    @Published var activityLogs: [ActivityLogEntry] = []
    @Published var memo: Memo?
    @Published var comments: [Comment] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    let replyDraft = IssueReplyDraft()
    var replyBody: String {
        get { replyDraft.text }
        set { replyDraft.text = newValue }
    }
    @Published var isSubmittingReply: Bool = false
    @Published var isBookmarking: Bool = false

    // Projects & Labels
    @Published var associatedProjects: [Project] = []
    @Published var allProjects: [Project] = []
    @Published var allLabels: [IssueLabel] = []

    // Links
    @Published var issueLinks: [IssueLink] = []
    var issueLinksLoadID: UUID?
    @Published var urlLinks: [UrlLink] = []

    let memoId: Int
    // 同期前に開いたメモは memoId が端末内の負数IDのままになる。
    // サーバーへ送る Label / Project / Link の操作には、同期後に確定したIDを使う。
    var metadataIssueId: Int { memo?.id ?? memoId }
    var relationIssueId: Int { memo?.id ?? memoId }
    var memoStore: MemoStore?

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `memoStore`).
    var dataSources = DataSourceProvider()

    init(memoId: Int) {
        self.memoId = memoId
    }

    // MARK: - Load

    func loadMemo() async {
        isLoading = true
        error = nil

        do {
            memo = try await dataSources.memos.getMemo(id: memoId)
            let commentList = try await fetchCommentHistory()
            if dataSources.syncScheduler == nil { comments = commentList }
        } catch {
            self.error = error.localizedDescription
        }

        // Load metadata & links in parallel
        isLoading = false
        async let metadataResult: () = loadMetadataOptions()
        async let linksResult: () = loadIssueLinks()
        async let urlLinksResult: () = loadUrlLinks()
        async let activityResult: () = relationDidChange()
        _ = await (metadataResult, linksResult, urlLinksResult, activityResult)
    }

    // MARK: - Fetch without UI update (for pull-to-refresh)

    func fetchMemo() async -> (Memo, [Comment])? {
        do {
            let memo: Memo = try await dataSources.memos.getMemo(id: memoId)
            let commentList = try await fetchCommentHistory()
            await relationDidChange()
            return (memo, commentList)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func applyMemo(_ memo: Memo, comments: [Comment]) {
        self.memo = memo
        if dataSources.syncScheduler == nil { self.comments = comments }
    }

    func reloadSyncedBody() async {
        guard let current = memo,
              let synced = try? await dataSources.memos.getMemo(id: memoId),
              memo?.bodyMd == current.bodyMd,
              synced.id != current.id || synced.bodyMd != current.bodyMd else { return }
        memo = synced
        await loadIssueLinks()
        // 同期でIDが確定した直後は、端末内IDでは取得できなかった関係も取り直す。
        if synced.id != current.id {
            await loadUrlLinks()
            await relationDidChange()
        }
    }

    func relationDidChange() async {
        if let logs = try? await dataSources.issueRelations.listActivityLog(issueId: relationIssueId) {
            activityLogs = logs.filter { ["link.created", "link.updated", "link.deleted"].contains($0.eventType) }
        }
    }

    // MARK: - Promote

    /// Server-computed preview of promoting this memo to a task (resolved
    /// body, labels, projects, and carried-over links).
    func promotePreview() async throws -> PromotePreviewResponse {
        try await dataSources.memos.promotePreview(memoId: relationIssueId)
    }

    // MARK: - Bookmark

    func toggleBookmark() async {
        guard let currentMemo = memo else { return }
        isBookmarking = true

        do {
            let updated: Memo = currentMemo.isBookmarked
                ? try await dataSources.memos.unbookmarkMemo(id: memoId)
                : try await dataSources.memos.bookmarkMemo(id: memoId)
            memo = updated
            memoStore?.updateItem(updated)
            memoStore?.needsReload = true
            HapticManager.impact(.light)
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
        }

        isBookmarking = false
    }

    private func fetchCommentHistory() async throws -> [Comment] {
        if dataSources.syncScheduler != nil {
            try await dataSources.memos.prepareCommentHistory(issueId: memoId)
            return []
        }
        return try await dataSources.memos.listComments(memoId: memoId)
    }

    // MARK: - Comments

    func addComment() async -> Bool {
        let body = replyBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSubmittingReply, !body.isEmpty else { return false }

        isSubmittingReply = true

        do {
            let request = CreateCommentRequest(bodyMd: body)
            let comment: Comment = try await dataSources.memos.createComment(
                memoId: memoId,
                request
            )
            if dataSources.syncScheduler == nil { comments.append(comment) }
            replyBody = ""
            HapticManager.notification(.success)
            // Server may have created relates links from `#id` mentions.
            Task { await loadIssueLinks(); await relationDidChange() }
            isSubmittingReply = false
            return true
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
            isSubmittingReply = false
            return false
        }
    }

    func updateComment(_ commentId: Int, bodyMd: String) async -> Bool {
        guard !isSubmittingReply else { return false }
        isSubmittingReply = true
        defer { isSubmittingReply = false }
        do {
            let request = UpdateCommentRequest(bodyMd: bodyMd)
            let updated: Comment = try await dataSources.memos.updateComment(
                memoId: memoId,
                commentId: commentId,
                request
            )
            if let index = comments.firstIndex(where: { $0.id == commentId }), comments[index] != updated {
                comments[index] = updated
            }
            Task { await loadIssueLinks(); await relationDidChange() }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    // MARK: - Update Memo

    func updateMemo(bodyMd: String) async -> Bool {
        guard !isSubmittingReply else { return false }
        isSubmittingReply = true
        defer { isSubmittingReply = false }
        do {
            let request = UpdateMemoRequest(bodyMd: bodyMd, isBookmarked: nil)
            let updated: Memo = try await dataSources.memos.updateMemo(
                id: memoId,
                request
            )
            memo = updated
            memoStore?.updateItem(updated)
            HapticManager.notification(.success)
            Task { await loadIssueLinks(); await relationDidChange() }
            return true
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
            return false
        }
    }

    func deleteComment(_ commentId: Int) async {
        do {
            try await dataSources.memos.deleteComment(
                memoId: memoId,
                commentId: commentId
            )
            comments.removeAll { $0.id == commentId }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func deleteMemo() async -> Bool {
        do {
            try await dataSources.memos.deleteMemo(id: memoId)
            memoStore?.removeItem(memoId)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func reloadMetadataIssue() async {
        do {
            let updated: Memo = try await dataSources.memos.getMemo(id: memoId)
            memo = updated
            memoStore?.updateItem(updated)
        } catch { self.error = error.localizedDescription }
    }

    func metadataDidChange() async { memoStore?.needsReload = true }

    // MARK: - Copy All Contents

    func copyAllContents() -> Bool {
        guard let memo = memo else { return false }

        var text = memo.bodyMd

        if !comments.isEmpty {
            text += "\n\n## Comments\n"
            for comment in comments {
                text += "\n---\n\n\(comment.bodyMd)"
            }
        }

        UIPasteboard.general.string = text
        HapticManager.notification(.success)
        return true
    }

    var copyAllContentsJSONText: String? {
        guard let memo else { return nil }
        return IssueCopyJSONEncoder.string(item: memo, comments: comments)
    }

    func copyAllContentsWithJSON() -> Bool {
        guard let text = copyAllContentsJSONText else {
            HapticManager.notification(.error)
            return false
        }
        UIPasteboard.general.string = text
        HapticManager.notification(.success)
        return true
    }
}
