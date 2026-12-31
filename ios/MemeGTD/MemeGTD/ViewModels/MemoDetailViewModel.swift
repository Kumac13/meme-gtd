import Combine
import SwiftUI

@MainActor
class MemoDetailViewModel: ObservableObject, IssueMetadataManaging, IssueCommentManaging, IssueBookmarkManaging, IssueCopyProvider, IssueJSONCopyProvider {
    var issueTypeLabel: String { "memo" }
    var isBookmarked: Bool { memo?.isBookmarked ?? false }
    var isIssueLoaded: Bool { memo != nil }
    var issueLabels: [String] { memo?.labels ?? [] }
    @Published var activityLogs: [ActivityLogEntry] = []
    @Published var memo: Memo?
    @Published var comments: [Comment] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    @Published var editingMode: IssueEditingMode = .none
    let replyDraft = IssueReplyDraft()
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
            applyCommentHistory(try await fetchCommentHistory())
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
        applyCommentHistory(comments)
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

    // MARK: - Shared detail hooks

    func saveBookmark(_ isBookmarked: Bool) async throws {
        let updated: Memo = isBookmarked
            ? try await dataSources.memos.bookmarkMemo(id: memoId)
            : try await dataSources.memos.unbookmarkMemo(id: memoId)
        memo = updated
        memoStore?.updateItem(updated)
        memoStore?.needsReload = true
    }

    var commentClient: IssueCommentClient {
        let source = dataSources.memos
        let id = memoId
        return IssueCommentClient(
            prepareHistory: { try await source.prepareCommentHistory(issueId: id) },
            list: { try await source.listComments(memoId: id) },
            create: { try await source.createComment(memoId: id, $0) },
            update: { try await source.updateComment(memoId: id, commentId: $0, $1) },
            delete: { try await source.deleteComment(memoId: id, commentId: $0) }
        )
    }

    /// Memo の時系列はリンクの履歴も並べるので、リンクと一緒に取り直す。
    func commentDidChange() async {
        await loadIssueLinks()
        await relationDidChange()
    }

    func saveEdit(_ mode: IssueEditingMode, text: String) async -> Bool {
        switch mode {
        case .body: await updateMemo(bodyMd: text)
        case .comment(let id): await updateComment(id, bodyMd: text)
        case .none, .title: false
        }
    }

    // MARK: - Update Memo

    func updateMemo(bodyMd: String) async -> Bool {
        await performSubmission {
            let updated = try await dataSources.memos.updateMemo(
                id: memoId,
                UpdateMemoRequest(bodyMd: bodyMd, isBookmarked: nil)
            )
            memo = updated
            memoStore?.updateItem(updated)
            Task { await commentDidChange() }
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

    var copyAllContentsText: String? {
        guard let memo else { return nil }
        return memo.bodyMd + commentsCopySection
    }

    var copyAllContentsJSONText: String? {
        guard let memo else { return nil }
        return IssueCopyJSONEncoder.string(item: memo, comments: comments)
    }
}
