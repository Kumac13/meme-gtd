import SwiftUI
import XCTest
@testable import MemeGTD

/// 4つの詳細画面へ同じ内容で当てる、編集・コメント・Bookmark・コピーの挙動。
/// 画面を増やすときは `editors()` などに足す。
@MainActor
final class DetailScreenSharedBehaviorTests: XCTestCase {
    private let server = DetailServerStub()

    // MARK: - 編集

    func testFailedEditKeepsTheInputAndTheEditingMode() async {
        for screen in editors() {
            for mode in screen.modes {
                server.fails = true
                screen.viewModel.beginEditing(mode, text: "Unsaved draft")

                await screen.viewModel.submitEdit()

                XCTAssertEqual(screen.viewModel.replyBody, "Unsaved draft", "\(screen.name) \(mode)")
                XCTAssertEqual(screen.viewModel.editingMode, mode, screen.name)
                XCTAssertEqual(screen.viewModel.error, "Request failed", "\(screen.name) \(mode)")
                XCTAssertFalse(screen.viewModel.isSubmittingReply, "\(screen.name) \(mode)")
            }
        }
    }

    func testSavedEditSendsTheInputAndEndsTheEditing() async {
        for screen in editors() {
            for mode in screen.modes {
                server.written = []
                screen.viewModel.beginEditing(mode, text: "New text")

                await screen.viewModel.submitEdit()

                XCTAssertEqual(server.written, ["New text"], "\(screen.name) \(mode)")
                XCTAssertEqual(screen.viewModel.replyBody, "", "\(screen.name) \(mode)")
                XCTAssertEqual(screen.viewModel.editingMode, .none, "\(screen.name) \(mode)")
                XCTAssertNil(screen.viewModel.error, "\(screen.name) \(mode)")
            }
        }
    }

    func testSecondEditIsIgnoredWhileTheFirstIsBeingSaved() async {
        for screen in editors() {
            for mode in screen.modes {
                server.written = []
                screen.viewModel.beginEditing(mode, text: "Edited")
                server.isHeld = true
                let first = Task { await screen.viewModel.submitEdit() }
                await waitForWrite()
                XCTAssertTrue(screen.viewModel.isSubmittingReply, "\(screen.name) \(mode)")

                await screen.viewModel.submitEdit()
                server.isHeld = false
                await first.value

                XCTAssertEqual(server.written.count, 1, "\(screen.name) \(mode)")
                XCTAssertFalse(screen.viewModel.isSubmittingReply, "\(screen.name) \(mode)")
            }
        }
    }

    /// 送信を待つ間に別の編集を始めたら、前の保存が終わっても新しい入力を残す。
    func testInputOfAnotherEditSurvivesTheSave() async {
        for screen in editors() {
            for mode in screen.modes {
                let next: IssueEditingMode = mode == .body ? (screen.modes.first { $0 != .body } ?? .none) : .body
                server.written = []
                screen.viewModel.beginEditing(mode, text: "First")
                server.isHeld = true
                let first = Task { await screen.viewModel.submitEdit() }
                await waitForWrite()

                screen.viewModel.beginEditing(next, text: "Second")
                server.isHeld = false
                await first.value

                XCTAssertEqual(server.written, ["First"], "\(screen.name) \(mode)")
                XCTAssertEqual(screen.viewModel.editingMode, next, "\(screen.name) \(mode)")
                XCTAssertEqual(screen.viewModel.replyBody, "Second", "\(screen.name) \(mode)")
            }
        }
    }

    func testCancelClearsTheInput() {
        for screen in editors() {
            screen.viewModel.beginEditing(.body, text: "Draft")
            screen.viewModel.cancelEditing()
            XCTAssertEqual(screen.viewModel.editingMode, .none, screen.name)
            XCTAssertEqual(screen.viewModel.replyBody, "", screen.name)
        }
    }

    func testNoticesNameTheEditedPart() {
        XCTAssertNil(IssueEditingMode.none.notice)
        XCTAssertEqual(IssueEditingMode.title.notice, "Editing title")
        XCTAssertEqual(IssueEditingMode.body.notice, "Editing body")
        XCTAssertEqual(IssueEditingMode.comment(5).notice, "Editing comment")
    }

    /// Target の変更も Template の保存なので、同じ二重送信の防止が効く。
    func testTemplateTargetChangeIsIgnoredWhileSaving() async {
        let viewModel = TemplateDetailViewModel(templateId: 1)
        viewModel.dataSources = dataSources()
        server.isHeld = true
        let first = Task { await viewModel.updateTemplate(bodyMd: "Edited") }
        await waitForWrite()

        let second = await viewModel.updateTemplate(templateTarget: "article")
        server.isHeld = false
        let firstSaved = await first.value

        XCTAssertTrue(firstSaved)
        XCTAssertFalse(second)
        XCTAssertEqual(server.written.count, 1)
    }

    // MARK: - コメント

    func testAddedCommentIsTrimmedAndClearsTheInput() async {
        for screen in commenters() {
            server.written = []
            screen.viewModel.replyBody = "  Hello \n"

            let added = await screen.viewModel.addComment()

            XCTAssertTrue(added, screen.name)
            XCTAssertEqual(server.written, ["Hello"], screen.name)
            XCTAssertEqual(screen.viewModel.replyBody, "", screen.name)
            // 同期するモードでは、表示は端末の読み取りから来る。
            let shown = screen.viewModel.dataSources.syncScheduler == nil ? ["Hello"] : []
            XCTAssertEqual(screen.viewModel.comments.map(\.bodyMd), shown, screen.name)
        }
    }

    func testAddCommentIgnoresBlankAndRepeatedSubmissions() async {
        for screen in commenters() {
            server.written = []
            screen.viewModel.replyBody = " \n"
            let blank = await screen.viewModel.addComment()
            XCTAssertFalse(blank, screen.name)
            XCTAssertEqual(server.written, [], screen.name)

            screen.viewModel.replyBody = "Hello"
            server.isHeld = true
            let first = Task { await screen.viewModel.addComment() }
            await waitForWrite()
            let second = await screen.viewModel.addComment()
            server.isHeld = false
            let firstAdded = await first.value

            XCTAssertTrue(firstAdded, screen.name)
            XCTAssertFalse(second, screen.name)
            XCTAssertEqual(server.written, ["Hello"], screen.name)
        }
    }

    func testFailedCommentKeepsTheInput() async {
        for screen in commenters() {
            server.fails = true
            screen.viewModel.replyBody = "Hello"
            let added = await screen.viewModel.addComment()
            XCTAssertFalse(added, screen.name)
            XCTAssertEqual(screen.viewModel.replyBody, "Hello", screen.name)
            XCTAssertEqual(screen.viewModel.error, "Request failed", screen.name)
        }
    }

    func testStartingAnEditWhileACommentIsSentKeepsTheEdit() async {
        for screen in commenters() {
            server.written = []
            screen.viewModel.replyBody = "Hello"
            server.isHeld = true
            let first = Task { await screen.viewModel.addComment() }
            await waitForWrite()
            screen.viewModel.beginEditing(.body, text: "Body draft")
            server.isHeld = false
            _ = await first.value

            XCTAssertEqual(screen.viewModel.editingMode, .body, screen.name)
            XCTAssertEqual(screen.viewModel.replyBody, "Body draft", screen.name)
        }
    }

    func testEditedAndDeletedCommentsAreReflectedOnlyOnSuccess() async {
        for screen in commenters() {
            screen.viewModel.comments = [DetailServerStub.comment(5, "Old"), DetailServerStub.comment(6, "Other")]

            server.fails = true
            let failed = await screen.viewModel.updateComment(5, bodyMd: "New")
            await screen.viewModel.deleteComment(5)
            XCTAssertFalse(failed, screen.name)
            XCTAssertEqual(screen.viewModel.comments.map(\.bodyMd), ["Old", "Other"], screen.name)
            XCTAssertEqual(screen.viewModel.error, "Request failed", screen.name)

            server.fails = false
            let saved = await screen.viewModel.updateComment(5, bodyMd: "New")
            XCTAssertTrue(saved, screen.name)
            XCTAssertEqual(screen.viewModel.comments.map(\.bodyMd), ["New", "Other"], screen.name)
            await screen.viewModel.deleteComment(5)
            XCTAssertEqual(screen.viewModel.comments.map(\.bodyMd), ["Other"], screen.name)
        }
    }

    // MARK: - Bookmark

    func testBookmarkTogglesBothWaysAndStaysWhenItFails() async {
        let (memo, task, article) = (memoViewModel(), taskViewModel(), articleViewModel())
        let screens: [(String, any IssueBookmarkManaging)] = [("Memo", memo), ("Task", task), ("Article", article)]
        for (name, viewModel) in screens {
            await viewModel.toggleBookmark()
            XCTAssertTrue(viewModel.isBookmarked, name)

            server.fails = true
            await viewModel.toggleBookmark()
            XCTAssertTrue(viewModel.isBookmarked, name)
            XCTAssertEqual(viewModel.error, "Request failed", name)
            XCTAssertFalse(viewModel.isBookmarking, name)

            server.fails = false
            await viewModel.toggleBookmark()
            XCTAssertFalse(viewModel.isBookmarked, name)
        }
    }

    // MARK: - コピー

    func testCopiedTextKeepsTheFormatOfEachScreen() {
        let (memo, task, article) = (memoViewModel(), taskViewModel(), articleViewModel())
        let template = TemplateDetailViewModel(templateId: 1)
        XCTAssertNil(template.copyAllContentsText)
        XCTAssertFalse(template.copyAllContents())
        template.template = DetailServerStub.template(body: "Body")

        XCTAssertEqual(memo.copyAllContentsText, "Body")
        XCTAssertEqual(task.copyAllContentsText, "# Title\n\nBody")
        XCTAssertEqual(article.copyAllContentsText, "# Title\n\nBody")
        XCTAssertEqual(template.copyAllContentsText, "# Title\n\nBody")

        let comments = [DetailServerStub.comment(5, "One"), DetailServerStub.comment(6, "Two")]
        memo.comments = comments
        task.comments = comments
        article.comments = comments
        XCTAssertEqual(memo.copyAllContentsText, "Body\n\n## Comments\n\n---\n\nOne\n---\n\nTwo")
        XCTAssertEqual(task.copyAllContentsText, "# Title\n\nBody\n\n## Comments\n\n---\n\nOne\n---\n\nTwo")
        XCTAssertEqual(article.copyAllContentsText, "# Title\n\nBody\n\n## Comments\n\nOne\n\n---\n\nTwo")

        let copying: [(String, any IssueCopyProvider & IssueJSONCopyProvider)] = [
            ("Memo", memo), ("Task", task), ("Article", article),
        ]
        for (name, viewModel) in copying {
            XCTAssertTrue(viewModel.copyAllContents(), name)
            XCTAssertTrue(viewModel.copyAllContentsWithJSON(), name)
            XCTAssertTrue(viewModel.copyAllContentsJSONText?.contains("Two") == true, name)
        }
        XCTAssertTrue(template.copyAllContents())
    }

    // MARK: - リンク先への移動

    func testLinkOpensTheOriginCommentOnlyWhenItIsOnTheTarget() {
        func link(originIssueId: Int?) -> IssueLink {
            IssueLink(
                id: 1, sourceIssueId: 1, targetIssueId: 2, linkType: .relates, createdAt: "", direction: .outgoing,
                targetIssue: TargetIssue(id: 2, type: "task", title: "Target", status: "open"),
                originIssueId: originIssueId, originCommentId: 9
            )
        }
        var opened: [Int?] = []
        for origin in [2, 1, nil] {
            link(originIssueId: origin).open { id, type, title, commentId in
                XCTAssertEqual([String(id), type, title], ["2", "task", "Target"])
                opened.append(commentId)
            }
        }
        XCTAssertEqual(opened, [9, nil, nil])
    }

    // MARK: - 対象の画面

    private struct Editor {
        let name: String
        let viewModel: any IssueEditing
        let modes: [IssueEditingMode]
    }

    private struct Commenter {
        let name: String
        let viewModel: any IssueCommentManaging
    }

    private func editors() -> [Editor] {
        server.reset()
        let template = TemplateDetailViewModel(templateId: 1)
        template.dataSources = dataSources()
        return [
            Editor(name: "Memo", viewModel: memoViewModel(), modes: [.body, .comment(5)]),
            Editor(name: "Task", viewModel: taskViewModel(), modes: [.title, .body, .comment(5)]),
            Editor(name: "Article", viewModel: articleViewModel(), modes: [.title, .body, .comment(5)]),
            Editor(name: "Template", viewModel: template, modes: [.title, .body]),
        ]
    }

    private func commenters() -> [Commenter] {
        server.reset()
        return [
            Commenter(name: "Memo", viewModel: memoViewModel()),
            Commenter(name: "Task", viewModel: taskViewModel()),
            Commenter(name: "Article", viewModel: articleViewModel()),
        ]
    }

    private func memoViewModel() -> MemoDetailViewModel {
        let viewModel = MemoDetailViewModel(memoId: 1)
        viewModel.dataSources = dataSources()
        viewModel.memo = DetailServerStub.memo(body: "Body")
        return viewModel
    }

    private func taskViewModel() -> TaskDetailViewModel {
        let viewModel = TaskDetailViewModel(taskId: 1)
        viewModel.dataSources = dataSources()
        viewModel.task = DetailServerStub.task(body: "Body")
        return viewModel
    }

    private func articleViewModel() -> ArticleDetailViewModel {
        let viewModel = ArticleDetailViewModel(articleId: 1)
        viewModel.dataSources = dataSources()
        viewModel.article = DetailServerStub.article(body: "Body")
        return viewModel
    }

    private func dataSources() -> DataSourceProvider {
        DataSourceProvider(memos: server, tasks: server, articles: server, issueRelations: server, templates: server)
    }

    private func waitForWrite() async {
        for _ in 0..<500 where server.written.isEmpty {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        XCTAssertFalse(server.written.isEmpty, "The first submission must reach the server")
    }
}

// MARK: - Stub

private struct RequestError: LocalizedError {
    var errorDescription: String? { "Request failed" }
}

/// 4種類の保存先を兼ねるサーバー。送られた文面を記録し、失敗と待ちを切り替える。
@MainActor
private final class DetailServerStub {
    var written: [String] = []
    var fails = false
    var isHeld = false

    func reset() {
        written = []
        fails = false
        isHeld = false
    }

    private func write(_ text: String) async throws {
        written.append(text)
        // 二重送信が届いたときに、待ち合わせたまま固まらず失敗として終わらせる。
        for _ in 0..<200 where isHeld { try await Task.sleep(nanoseconds: 2_000_000) }
        try check()
    }

    private func check() throws {
        if fails { throw RequestError() }
    }

    static func comment(_ id: Int, _ body: String) -> Comment {
        Comment(id: id, issueId: 1, bodyMd: body, createdAt: "", updatedAt: "")
    }

    static func memo(body: String, isBookmarked: Bool = false) -> Memo {
        Memo(
            id: 1, type: "memo", bodyMd: body, isBookmarked: isBookmarked, isDeleted: false,
            createdAt: "", updatedAt: "", labels: [], commentCount: 0
        )
    }

    static func task(body: String, isBookmarked: Bool = false) -> TaskItem {
        TaskItem(
            id: 1, type: "task", title: "Title", bodyMd: body, status: "open", taskKind: "task",
            scheduledStart: nil, scheduledEnd: nil, isAllDay: false, actualStart: nil, actualEnd: nil,
            scheduledOn: nil, startTime: nil, endDate: nil, endTime: nil, duration: nil,
            isBookmarked: isBookmarked, isDeleted: false, createdAt: "", updatedAt: "", labels: [],
            commentCount: 0, preview: nil, projectIds: [], linkIds: []
        )
    }

    static func article(body: String, isBookmarked: Bool = false) -> Article {
        Article(
            id: 1, type: "article", title: "Title", bodyMd: body, origin: .manual, meta: nil,
            createdAt: "", updatedAt: "", isBookmarked: isBookmarked, isDeleted: false, labels: [], commentCount: 0
        )
    }

    static func template(body: String) -> Template {
        Template(
            id: 1, type: "template", templateTarget: "task", title: "Title", bodyMd: body,
            createdAt: "", updatedAt: "", isBookmarked: false, isDeleted: false, labels: [], projectIds: []
        )
    }
}

extension DetailServerStub: MemoDataSource {
    func updateMemo(id: Int, _ request: UpdateMemoRequest) async throws -> Memo {
        try await write(request.bodyMd ?? "")
        return Self.memo(body: request.bodyMd ?? "")
    }
    func bookmarkMemo(id: Int) async throws -> Memo { try check(); return Self.memo(body: "Body", isBookmarked: true) }
    func unbookmarkMemo(id: Int) async throws -> Memo { try check(); return Self.memo(body: "Body") }
    func createComment(memoId: Int, _ request: CreateCommentRequest) async throws -> Comment {
        try await write(request.bodyMd)
        return Self.comment(7, request.bodyMd)
    }
    func updateComment(memoId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment {
        try await write(request.bodyMd)
        return Self.comment(commentId, request.bodyMd)
    }
    func deleteComment(memoId: Int, commentId: Int) async throws { try check() }
    func listComments(memoId: Int) async throws -> [Comment] { [] }
    func listMemos(queryItems: [URLQueryItem]) async throws -> MemoListResponse { throw RequestError() }
    func getMemo(id: Int) async throws -> Memo { throw RequestError() }
    func createMemo(_ request: CreateMemoRequest) async throws -> Memo { throw RequestError() }
    func deleteMemo(id: Int) async throws { throw RequestError() }
    func promotePreview(memoId: Int) async throws -> PromotePreviewResponse { throw RequestError() }
}

extension DetailServerStub: TaskDataSource {
    func updateTask(id: Int, _ request: UpdateTaskRequest) async throws -> TaskItem {
        try await write(request.title ?? request.bodyMd ?? "")
        return Self.task(body: request.bodyMd ?? "Body")
    }
    func bookmarkTask(id: Int) async throws -> TaskItem { try check(); return Self.task(body: "Body", isBookmarked: true) }
    func unbookmarkTask(id: Int) async throws -> TaskItem { try check(); return Self.task(body: "Body") }
    func createComment(taskId: Int, _ request: CreateCommentRequest) async throws -> Comment {
        try await write(request.bodyMd)
        return Self.comment(7, request.bodyMd)
    }
    func updateComment(taskId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment {
        try await write(request.bodyMd)
        return Self.comment(commentId, request.bodyMd)
    }
    func deleteComment(taskId: Int, commentId: Int) async throws { try check() }
    func listComments(taskId: Int) async throws -> [Comment] { [] }
    func listTasks(queryItems: [URLQueryItem]) async throws -> TaskListResponse { throw RequestError() }
    func searchTasks(queryItems: [URLQueryItem]) async throws -> SearchTasksResponse { throw RequestError() }
    func getTask(id: Int) async throws -> TaskItem { throw RequestError() }
    func createTask(_ request: CreateTaskRequest) async throws -> TaskItem { throw RequestError() }
    func createOnlineTask(_ request: CreateTaskRequest) async throws -> TaskItem { throw RequestError() }
    func deleteTask(id: Int) async throws { throw RequestError() }
    func archiveToArticle(id: Int) async throws -> Int { throw RequestError() }
    func transferToMemo(id: Int) async throws -> Int { throw RequestError() }
}

extension DetailServerStub: ArticleDataSource {
    func updateArticle(id: Int, _ request: UpdateArticleRequest) async throws -> Article {
        try await write(request.title ?? request.bodyMd ?? "")
        return Self.article(body: request.bodyMd ?? "Body")
    }
    func bookmarkArticle(id: Int) async throws -> Article { try check(); return Self.article(body: "Body", isBookmarked: true) }
    func unbookmarkArticle(id: Int) async throws -> Article { try check(); return Self.article(body: "Body") }
    func createComment(articleId: Int, _ request: CreateCommentRequest) async throws -> Comment {
        try await write(request.bodyMd)
        return Self.comment(7, request.bodyMd)
    }
    func updateComment(articleId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment {
        try await write(request.bodyMd)
        return Self.comment(commentId, request.bodyMd)
    }
    func deleteComment(articleId: Int, commentId: Int) async throws { try check() }
    func listComments(articleId: Int) async throws -> [Comment] { [] }
    func listArticles(queryItems: [URLQueryItem]) async throws -> ArticleListResponse { throw RequestError() }
    func searchArticles(queryItems: [URLQueryItem]) async throws -> SearchArticlesResponse { throw RequestError() }
    func getArticle(id: Int) async throws -> Article { throw RequestError() }
    func createArticle(_ request: CreateManualArticleRequest) async throws -> Article { throw RequestError() }
    func deleteArticle(id: Int) async throws { throw RequestError() }
}

extension DetailServerStub: TemplateDataSource {
    func updateTemplate(id: Int, _ request: UpdateTemplateRequest) async throws -> Template {
        try await write(request.title ?? request.bodyMd ?? "")
        return Self.template(body: request.bodyMd ?? "Body")
    }
    func listTemplates(queryItems: [URLQueryItem]) async throws -> TemplateListResponse { throw RequestError() }
    func getTemplate(id: Int) async throws -> Template { throw RequestError() }
    func createTemplate(_ request: CreateTemplateRequest) async throws -> Template { throw RequestError() }
    func deleteTemplate(id: Int) async throws { throw RequestError() }
}

extension DetailServerStub: IssueRelationsDataSource {
    func listLinks(issueId: Int) async throws -> [IssueLink] { [] }
    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse { throw RequestError() }
    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse { throw RequestError() }
    func deleteLink(linkId: Int) async throws { throw RequestError() }
    func listUrlLinks(issueId: Int) async throws -> [UrlLink] { [] }
    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink { throw RequestError() }
    func deleteUrlLink(urlLinkId: Int) async throws { throw RequestError() }
    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry] { [] }
}
