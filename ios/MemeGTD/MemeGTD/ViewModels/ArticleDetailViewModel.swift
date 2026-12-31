import Combine
import SwiftUI

@MainActor
class ArticleDetailViewModel: ObservableObject, IssueMetadataManaging, IssueCommentManaging, IssueBookmarkManaging, IssueCopyProvider, IssueJSONCopyProvider {
    @Published var editingMode: IssueEditingMode = .none

    @Published var article: Article?
    @Published var isLoading: Bool = false
    @Published var error: String?
    @Published var isBookmarking: Bool = false
    @Published var activityLogs: [ActivityLogEntry] = []
    @Published var comments: [Comment] = []
    let replyDraft = IssueReplyDraft()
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
    var isIssueLoaded: Bool { article != nil }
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
        applyCommentHistory(comments)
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

    // MARK: - Shared detail hooks

    func saveBookmark(_ isBookmarked: Bool) async throws {
        article = isBookmarked
            ? try await dataSources.articles.bookmarkArticle(id: articleId)
            : try await dataSources.articles.unbookmarkArticle(id: articleId)
        articleStore?.needsReload = true
    }

    var commentClient: IssueCommentClient {
        let source = dataSources.articles
        let id = articleId
        return IssueCommentClient(
            prepareHistory: { try await source.prepareCommentHistory(issueId: id) },
            list: { try await source.listComments(articleId: id) },
            create: { try await source.createComment(articleId: id, $0) },
            update: { try await source.updateComment(articleId: id, commentId: $0, $1) },
            delete: { try await source.deleteComment(articleId: id, commentId: $0) }
        )
    }

    func saveEdit(_ mode: IssueEditingMode, text: String) async -> Bool {
        switch mode {
        case .title: await updateArticle(title: text)
        case .body: await updateArticle(bodyMd: text)
        case .comment(let id): await updateComment(id, bodyMd: text)
        case .none: false
        }
    }

    // MARK: - Article and comments

    @discardableResult
    func updateArticle(title: String? = nil, bodyMd: String? = nil) async -> Bool {
        await performSubmission {
            let updated = try await dataSources.articles.updateArticle(
                id: articleId,
                UpdateArticleRequest(title: title, bodyMd: bodyMd)
            )
            article = updated
            articleStore?.needsReload = true
            if bodyMd != nil { Task { await loadIssueLinks() } }
        }
    }

    private func loadComments() async {
        do {
            applyCommentHistory(try await fetchCommentHistory())
        } catch {
            // Non-critical in offline read-only mode.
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

    var copyAllContentsJSONText: String? {
        guard let article else { return nil }
        return IssueCopyJSONEncoder.string(item: article, comments: comments)
    }
}
