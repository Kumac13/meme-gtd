import Foundation

/// 種類ごとに名前の違うコメント API を、対象の Issue に結び付けて同じ形にしたもの。
struct IssueCommentClient {
    let prepareHistory: () async throws -> Void
    let list: () async throws -> [Comment]
    let create: (CreateCommentRequest) async throws -> Comment
    let update: (Int, UpdateCommentRequest) async throws -> Comment
    let delete: (Int) async throws -> Void
}

/// コメントを持つ詳細画面（Memo / Task / Article）の取得と書き込み。
@MainActor
protocol IssueCommentManaging: IssueEditing, IssueRelationManaging {
    var replyDraft: IssueReplyDraft { get }
    var comments: [Comment] { get set }
    var commentClient: IssueCommentClient { get }
    /// 書き込みの後の取り直し。本文の `#id` からサーバーがリンクを作ることがある。
    func commentDidChange() async
}

extension IssueCommentManaging {
    var replyBody: String {
        get { replyDraft.text }
        set { replyDraft.text = newValue }
    }

    func commentDidChange() async { await loadIssueLinks() }

    /// Memo と Task の Copy All Contents の末尾に付けるコメント。Article は区切り方が違う。
    var commentsCopySection: String {
        guard !comments.isEmpty else { return "" }
        return "\n\n## Comments\n" + comments.map { "\n---\n\n\($0.bodyMd)" }.joined()
    }

    /// 同期するモードでは端末への準備だけを行う。表示は `observeThread` が端末から読む。
    func fetchCommentHistory() async throws -> [Comment] {
        if dataSources.syncScheduler != nil {
            try await commentClient.prepareHistory()
            return []
        }
        return try await commentClient.list()
    }

    func applyCommentHistory(_ history: [Comment]) {
        if dataSources.syncScheduler == nil { comments = history }
    }

    func addComment() async -> Bool {
        let draft = replyBody
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }
        return await performSubmission {
            let comment = try await commentClient.create(CreateCommentRequest(bodyMd: body))
            if dataSources.syncScheduler == nil { comments.append(comment) }
            finishInput(mode: .none, draft: draft)
            Task { await commentDidChange() }
        }
    }

    @discardableResult
    func updateComment(_ commentId: Int, bodyMd: String) async -> Bool {
        await performSubmission(haptics: false) {
            let updated = try await commentClient.update(commentId, UpdateCommentRequest(bodyMd: bodyMd))
            if let index = comments.firstIndex(where: { $0.id == commentId }), comments[index] != updated {
                comments[index] = updated
            }
            Task { await commentDidChange() }
        }
    }

    func deleteComment(_ commentId: Int) async {
        do {
            try await commentClient.delete(commentId)
            comments.removeAll { $0.id == commentId }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
