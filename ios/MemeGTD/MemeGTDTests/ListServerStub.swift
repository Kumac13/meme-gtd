import Foundation
@testable import MemeGTD

struct ListRequestError: LocalizedError {
    var errorDescription: String? { "Request failed" }
}

/// 4つの一覧の取得先を兼ねるサーバー。受けた条件を記録し、失敗と応答の順番を切り替える。
@MainActor
final class ListServerStub {
    struct Request {
        let kind: String
        let items: [URLQueryItem]

        var isSearch: Bool { kind == "search" }
        var offset: Int { Int(self["offset"] ?? "") ?? 0 }
        /// ページと検索語を除いた条件。
        var filters: [String: String] {
            var values: [String: String] = [:]
            for item in items where !["limit", "offset", "q", "types"].contains(item.name) { values[item.name] = item.value }
            return values
        }

        subscript(_ name: String) -> String? { items.first { $0.name == name }?.value }
    }

    enum Reply {
        case ids([Int], total: Int)
        case failure
    }

    /// 応答を待たせている要求。取り消しを無視して、遅れて届く応答を再現する。
    final class Held {
        let request: Request
        private var continuation: CheckedContinuation<Reply, Never>?

        init(_ request: Request, _ continuation: CheckedContinuation<Reply, Never>) {
            self.request = request
            self.continuation = continuation
        }

        func reply(_ reply: Reply) {
            continuation?.resume(returning: reply)
            continuation = nil
        }
    }

    var requests: [Request] = []
    var held: [Held] = []
    var holds = false
    var fails = false
    var failsLoadMore = false
    var total = 45
    /// 1ページに返す件数の上限。末尾まで画面に収めて描画するときに減らす。
    var maximumPageSize = 1_000
    var labels: [IssueLabel]?
    var projects: [Project]?
    var exported: SearchExportRequest?

    private func ids(_ kind: String, _ items: [URLQueryItem]) async throws -> (ids: [Int], total: Int) {
        let request = Request(kind: kind, items: items)
        requests.append(request)
        let reply: Reply
        if holds {
            reply = await withCheckedContinuation { held.append(Held(request, $0)) }
        } else if fails || (failsLoadMore && request.offset > 0) {
            reply = .failure
        } else {
            let limit = min(Int(request["limit"] ?? "") ?? total, maximumPageSize)
            let end = max(request.offset, min(request.offset + limit, total))
            reply = .ids(Array((request.offset + 1)..<(end + 1)), total: total)
        }
        switch reply {
        case .ids(let ids, let total): return (ids, total)
        case .failure: throw ListRequestError()
        }
    }

    /// 要求が `count` 件届くまで待つ。
    func waitForHeld(_ count: Int) async {
        for _ in 0..<500 where held.count < count {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }
}

extension ListServerStub: SearchDataSource {
    /// 一致箇所は `match <id>`。どの行の抜粋かを確かめられる。
    func keywordSearch(queryItems: [URLQueryItem]) async throws -> KeywordSearchResponse {
        let page = try await ids("search", queryItems)
        let type = Request(kind: "search", items: queryItems)["types"] ?? ""
        return KeywordSearchResponse(
            results: page.ids.map { id in
                KeywordSearchResultItem(
                    id: id, type: type, title: "Title \(id)", bodyMd: "Body \(id)", status: "next", isBookmarked: false,
                    labels: [], commentCount: 1, createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z",
                    matches: [KeywordMatch(field: "comment", commentId: 1, text: "match \(id)")]
                )
            },
            total: page.total, limit: 20, offset: 0
        )
    }

    func exportSearchResults(_ request: SearchExportRequest) async throws -> String {
        exported = request
        throw ListRequestError()
    }
}

extension ListServerStub: LabelDataSource, ProjectDataSource {
    func listLabels() async throws -> [IssueLabel] { if let labels { return labels }; throw ListRequestError() }
    func createLabel(_ request: CreateLabelRequest) async throws -> IssueLabel { throw ListRequestError() }
    func assignLabel(issueId: Int, _ request: AssignLabelRequest) async throws -> AssignLabelResponse { throw ListRequestError() }
    func removeLabel(issueId: Int, labelId: Int) async throws { throw ListRequestError() }
    func listProjects() async throws -> [Project] { if let projects { return projects }; throw ListRequestError() }
    func listIssueProjects(issueId: Int) async throws -> [Project] { throw ListRequestError() }
    func addProjectItem(projectId: Int, _ request: AddProjectItemRequest) async throws -> ProjectItem { throw ListRequestError() }
    func removeProjectItem(projectId: Int, issueId: Int) async throws { throw ListRequestError() }
}

extension ListServerStub: MemoDataSource {
    func listMemos(queryItems: [URLQueryItem]) async throws -> MemoListResponse {
        let page = try await ids("memo", queryItems)
        let memos = page.ids.map { id in
            Memo(
                id: id, type: "memo", bodyMd: "Memo \(id)", isBookmarked: false, isDeleted: false,
                createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", labels: [], commentCount: 0
            )
        }
        return MemoListResponse(data: memos, total: page.total, limit: 20, offset: 0)
    }
    func listAllMemos(filters: [URLQueryItem]) async throws -> [Memo] { try await listMemos(queryItems: filters).data }
    func getMemo(id: Int) async throws -> Memo { throw ListRequestError() }
    func createMemo(_ request: CreateMemoRequest) async throws -> Memo { throw ListRequestError() }
    func updateMemo(id: Int, _ request: UpdateMemoRequest) async throws -> Memo { throw ListRequestError() }
    func deleteMemo(id: Int) async throws { throw ListRequestError() }
    func bookmarkMemo(id: Int) async throws -> Memo { throw ListRequestError() }
    func unbookmarkMemo(id: Int) async throws -> Memo { throw ListRequestError() }
    func promotePreview(memoId: Int) async throws -> PromotePreviewResponse { throw ListRequestError() }
    func listComments(memoId: Int) async throws -> [Comment] { throw ListRequestError() }
    func createComment(memoId: Int, _ request: CreateCommentRequest) async throws -> Comment { throw ListRequestError() }
    func updateComment(memoId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment { throw ListRequestError() }
    func deleteComment(memoId: Int, commentId: Int) async throws { throw ListRequestError() }
}

extension ListServerStub: TaskDataSource {
    func listTasks(queryItems: [URLQueryItem]) async throws -> TaskListResponse {
        let page = try await ids("task", queryItems)
        let tasks = page.ids.map { id in
            TaskItem(
                id: id, type: "task", title: "Task \(id)", bodyMd: "", status: "next", taskKind: "action",
                scheduledStart: nil, scheduledEnd: nil, isAllDay: false, actualStart: nil, actualEnd: nil,
                scheduledOn: nil, startTime: nil, endDate: nil, endTime: nil, duration: nil,
                isBookmarked: false, isDeleted: false, createdAt: "2026-01-01T00:00:00Z",
                updatedAt: "2026-01-01T00:00:00Z", labels: [], commentCount: 0, preview: nil, projectIds: nil, linkIds: nil
            )
        }
        return TaskListResponse(data: tasks, total: page.total, limit: 20, offset: 0)
    }
    func searchTasks(queryItems: [URLQueryItem]) async throws -> SearchTasksResponse { throw ListRequestError() }
    func getTask(id: Int) async throws -> TaskItem { throw ListRequestError() }
    func createTask(_ request: CreateTaskRequest) async throws -> TaskItem { throw ListRequestError() }
    func updateTask(id: Int, _ request: UpdateTaskRequest) async throws -> TaskItem { throw ListRequestError() }
    func deleteTask(id: Int) async throws { throw ListRequestError() }
    func archiveToArticle(id: Int) async throws -> Int { throw ListRequestError() }
    func transferToMemo(id: Int) async throws -> Int { throw ListRequestError() }
    func bookmarkTask(id: Int) async throws -> TaskItem { throw ListRequestError() }
    func unbookmarkTask(id: Int) async throws -> TaskItem { throw ListRequestError() }
    func listComments(taskId: Int) async throws -> [Comment] { throw ListRequestError() }
    func createComment(taskId: Int, _ request: CreateCommentRequest) async throws -> Comment { throw ListRequestError() }
    func updateComment(taskId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment { throw ListRequestError() }
    func deleteComment(taskId: Int, commentId: Int) async throws { throw ListRequestError() }
}

extension ListServerStub: ArticleDataSource {
    func listArticles(queryItems: [URLQueryItem]) async throws -> ArticleListResponse {
        let page = try await ids("article", queryItems)
        let articles = page.ids.map { id in
            Article(
                id: id, type: "article", title: "Article \(id)", bodyMd: "", origin: .manual, meta: nil,
                createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z",
                isBookmarked: false, isDeleted: false, labels: [], commentCount: 0
            )
        }
        return ArticleListResponse(data: articles, total: page.total, limit: 20, offset: 0)
    }
    func searchArticles(queryItems: [URLQueryItem]) async throws -> SearchArticlesResponse { throw ListRequestError() }
    func getArticle(id: Int) async throws -> Article { throw ListRequestError() }
    func deleteArticle(id: Int) async throws { throw ListRequestError() }
}

extension ListServerStub: TemplateDataSource {
    func listTemplates(queryItems: [URLQueryItem]) async throws -> TemplateListResponse {
        let page = try await ids("template", queryItems)
        let templates = page.ids.map { id in
            Template(
                id: id, type: "template", templateTarget: "task", title: "Template \(id)", bodyMd: "",
                createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z",
                isBookmarked: false, isDeleted: false, labels: [], projectIds: []
            )
        }
        return TemplateListResponse(data: templates, total: page.total, limit: 20, offset: 0)
    }
    func getTemplate(id: Int) async throws -> Template { throw ListRequestError() }
    func createTemplate(_ request: CreateTemplateRequest) async throws -> Template { throw ListRequestError() }
    func updateTemplate(id: Int, _ request: UpdateTemplateRequest) async throws -> Template { throw ListRequestError() }
    func deleteTemplate(id: Int) async throws { throw ListRequestError() }
}

extension ListServerStub: IssueRelationsDataSource {
    func listLinks(issueId: Int) async throws -> [IssueLink] { [] }
    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse { throw ListRequestError() }
    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse { throw ListRequestError() }
    func deleteLink(linkId: Int) async throws { throw ListRequestError() }
    func listUrlLinks(issueId: Int) async throws -> [UrlLink] { [] }
    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink { throw ListRequestError() }
    func deleteUrlLink(urlLinkId: Int) async throws { throw ListRequestError() }
    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry] { [] }
}

extension ListServerStub {
    var provider: DataSourceProvider {
        DataSourceProvider(
            memos: self, tasks: self, articles: self, search: self, projects: self, labels: self,
            issueRelations: self, templates: self
        )
    }
}
