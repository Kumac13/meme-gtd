import Combine
import SwiftUI

@MainActor
class ArticleDetailViewModel: ObservableObject, IssueMetadataManaging, IssueRelationManaging, IssueBookmarkProvider, IssueCopyProvider, IssueJSONCopyProvider {
    enum EditingMode: Equatable {
        case none
        case title
        case body
        case comment(Int)
    }

    @Published var editingMode: EditingMode = .none

    @Published var article: Article?
    @Published var isLoading: Bool = false
    @Published var error: String?
    @Published var isBookmarking: Bool = false
    @Published var activityLogs: [ActivityLogEntry] = []
    @Published var comments: [Comment] = []
    let replyDraft = IssueReplyDraft()
    var replyBody: String {
        get { replyDraft.text }
        set { replyDraft.text = newValue }
    }
    @Published var isSubmittingReply: Bool = false

    // Activity event types to display in timeline
    private static let displayedEventTypes: Set<String> = [
        "label.assigned", "label.removed",
        "link.created", "link.updated", "link.deleted",
        "project.item_added", "project.item_removed",
    ]

    var timelineEntries: [TimelineEntry] {
        let activities = activityLogs
            .filter { Self.displayedEventTypes.contains($0.eventType) }
            .map { TimelineEntry.activity($0) }
        return (activities + comments.map { TimelineEntry.comment($0) })
            .sorted { $0.timestamp < $1.timestamp }
    }

    // Projects & Labels
    @Published var associatedProjects: [Project] = []
    @Published var allProjects: [Project] = []
    @Published var allLabels: [IssueLabel] = []

    // Links
    @Published var issueLinks: [IssueLink] = []
    var issueLinksLoadID: UUID?
    @Published var urlLinks: [UrlLink] = []

    // Shared detail capabilities
    var issueTypeLabel: String { "article" }
    var isBookmarked: Bool { article?.isBookmarked ?? false }
    var issueLabels: [String] { article?.labels ?? [] }

    private let routeId: Int
    @Published var resolvedID: Int?
    var articleId: Int { resolvedID ?? article?.id ?? routeId }
    var metadataIssueId: Int { articleId }
    var relationIssueId: Int { articleId }
    var articleStore: ArticleStore?

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `articleStore`).
    var dataSources = DataSourceProvider()

    init(articleId: Int) {
        self.routeId = articleId
    }

    // MARK: - Load

    func loadArticle() async {
        isLoading = true
        error = nil

        do {
            article = try await dataSources.articles.getArticle(id: articleId)
        } catch {
            self.error = error.localizedDescription
        }

        // Load metadata, links & activity in parallel
        await loadComments()
        isLoading = false
        async let metadataResult: () = loadMetadataOptions()
        async let linksResult: () = loadIssueLinks()
        async let urlLinksResult: () = loadUrlLinks()
        async let activityResult: () = loadActivityLog()
        _ = await (metadataResult, linksResult, urlLinksResult, activityResult)
    }

    // MARK: - Fetch without UI update (for pull-to-refresh)

    func fetchArticle() async -> (Article, [Comment], [ActivityLogEntry])? {
        do {
            let article: Article = try await dataSources.articles.getArticle(id: articleId)
            let activities = (try? await dataSources.issueRelations.listActivityLog(issueId: articleId)) ?? activityLogs
            let comments = try await fetchCommentHistory()
            return (article, comments, activities)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func applyArticle(_ article: Article, comments: [Comment], activities: [ActivityLogEntry]) {
        self.article = article
        if dataSources.syncScheduler == nil { self.comments = comments }
        self.activityLogs = activities
    }

    // MARK: - Activity Log

    private func loadActivityLog() async {
        do {
            activityLogs = try await dataSources.issueRelations.listActivityLog(issueId: articleId)
        } catch {
            // Non-critical
        }
    }

    func relationDidChange() async { await loadActivityLog() }

    // MARK: - Bookmark

    func toggleBookmark() async {
        guard let current = article else { return }
        isBookmarking = true
        defer { isBookmarking = false }
        do {
            let updated = current.isBookmarked
                ? try await dataSources.articles.unbookmarkArticle(id: articleId)
                : try await dataSources.articles.bookmarkArticle(id: articleId)
            article = updated
            articleStore?.needsReload = true
            HapticManager.impact(.light)
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
        }
    }

    // MARK: - Article and comments

    func submitEdit() async {
        let draft = replyBody
        let mode = editingMode
        let saved: Bool
        switch mode {
        case .title: saved = await updateArticle(title: draft)
        case .body: saved = await updateArticle(bodyMd: draft)
        case .comment(let id): saved = await updateComment(id, bodyMd: draft)
        case .none: return
        }
        if saved, editingMode == mode, replyBody == draft {
            replyBody = ""
            editingMode = .none
        }
    }

    @discardableResult
    func updateArticle(title: String? = nil, bodyMd: String? = nil) async -> Bool {
        guard !isSubmittingReply else { return false }
        isSubmittingReply = true
        defer { isSubmittingReply = false }
        do {
            let updated = try await dataSources.articles.updateArticle(
                id: articleId,
                UpdateArticleRequest(title: title, bodyMd: bodyMd)
            )
            article = updated
            articleStore?.needsReload = true
            if bodyMd != nil { Task { await loadIssueLinks() } }
            HapticManager.notification(.success)
            return true
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
            return false
        }
    }

    private func fetchCommentHistory() async throws -> [Comment] {
        if dataSources.syncScheduler != nil {
            try await dataSources.articles.prepareCommentHistory(issueId: articleId)
            return []
        }
        return try await dataSources.articles.listComments(articleId: articleId)
    }

    private func loadComments() async {
        do {
            let history = try await fetchCommentHistory()
            if dataSources.syncScheduler == nil { comments = history }
        } catch {
            // Non-critical in offline read-only mode.
        }
    }

    func addComment() async -> Bool {
        let body = replyBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSubmittingReply, !body.isEmpty else { return false }
        isSubmittingReply = true
        defer { isSubmittingReply = false }
        do {
            let comment = try await dataSources.articles.createComment(
                articleId: articleId,
                CreateCommentRequest(bodyMd: body)
            )
            if dataSources.syncScheduler == nil { comments.append(comment) }
            replyBody = ""
            Task { await loadIssueLinks() }
            HapticManager.notification(.success)
            return true
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
            return false
        }
    }

    @discardableResult
    func updateComment(_ commentId: Int, bodyMd: String) async -> Bool {
        guard !isSubmittingReply else { return false }
        isSubmittingReply = true
        defer { isSubmittingReply = false }
        do {
            let updated = try await dataSources.articles.updateComment(
                articleId: articleId,
                commentId: commentId,
                UpdateCommentRequest(bodyMd: bodyMd)
            )
            if let index = comments.firstIndex(where: { $0.id == commentId }), comments[index] != updated {
                comments[index] = updated
            }
            Task { await loadIssueLinks() }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func deleteComment(_ commentId: Int) async {
        do {
            try await dataSources.articles.deleteComment(articleId: articleId, commentId: commentId)
            comments.removeAll { $0.id == commentId }
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Delete

    func deleteArticle() async -> Bool {
        do {
            try await dataSources.articles.deleteArticle(id: articleId)
            articleStore?.removeItem(articleId)
            articleStore?.needsReload = true
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func reloadMetadataIssue() async {
        do {
            let updated: Article = try await dataSources.articles.getArticle(id: articleId)
            article = updated
            articleStore?.updateItem(updated)
        } catch { self.error = error.localizedDescription }
    }

    func metadataDidChange() async {
        await loadActivityLog()
        articleStore?.needsReload = true
    }

    // MARK: - Copy All Contents

    var copyAllContentsText: String? {
        guard let article else { return nil }

        var sections = ["# \(article.title)"]
        if let originalUrl = article.meta?.originalUrl, !originalUrl.isEmpty {
            sections.append("Source: \(originalUrl)")
        }
        if !article.bodyMd.isEmpty {
            sections.append(article.bodyMd)
        }
        if !comments.isEmpty {
            let commentsText = comments.map(\.bodyMd).joined(separator: "\n\n---\n\n")
            sections.append("## Comments\n\n\(commentsText)")
        }

        return sections.joined(separator: "\n\n")
    }

    func copyAllContents() -> Bool {
        guard let text = copyAllContentsText else { return false }
        UIPasteboard.general.string = text
        HapticManager.notification(.success)
        return true
    }

    var copyAllContentsJSONText: String? {
        guard let article else { return nil }
        return IssueCopyJSONEncoder.string(item: article, comments: comments)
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
