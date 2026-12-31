import SwiftUI
import XCTest
@testable import MemeGTD

/// 4つの詳細画面で揃える、編集・更新・コピー・操作可否の挙動。
@MainActor
final class DetailScreenBehaviorTests: XCTestCase {
    // MARK: - Template の編集

    func testTemplateEditKeepsTheInputWhenSavingFails() async {
        for mode in [IssueEditingMode.title, .body] {
            let viewModel = TemplateDetailViewModel(templateId: 1)
            viewModel.dataSources = DataSourceProvider(templates: TemplateStub(failsToUpdate: true))
            viewModel.editingMode = mode
            viewModel.replyBody = "Unsaved draft"

            await viewModel.submitEdit()

            XCTAssertEqual(viewModel.replyBody, "Unsaved draft")
            XCTAssertEqual(viewModel.editingMode, mode)
            XCTAssertEqual(viewModel.error, "Update failed")
            XCTAssertFalse(viewModel.isSubmittingReply)
        }
    }

    func testTemplateEditEndsWhenSavingSucceeds() async {
        let viewModel = TemplateDetailViewModel(templateId: 1)
        viewModel.dataSources = DataSourceProvider(templates: TemplateStub(failsToUpdate: false))
        viewModel.editingMode = .body
        viewModel.replyBody = "New body"

        await viewModel.submitEdit()

        XCTAssertEqual(viewModel.template?.bodyMd, "New body")
        XCTAssertEqual(viewModel.replyBody, "")
        XCTAssertEqual(viewModel.editingMode, .none)
        XCTAssertNil(viewModel.error)
    }

    // MARK: - Memo の二重送信

    func testMemoEditsIgnoreASecondSubmissionWhileSaving() async throws {
        let edits: [(MemoDetailViewModel) async -> Bool] = [
            { await $0.updateMemo(bodyMd: "Edited") },
            { await $0.updateComment(5, bodyMd: "Edited") },
        ]
        for edit in edits {
            let memos = SlowMemoStub()
            let viewModel = MemoDetailViewModel(memoId: 1)
            viewModel.dataSources = DataSourceProvider(memos: memos, issueRelations: EmptyRelationsStub())

            async let first = edit(viewModel)
            while memos.updateCount == 0 { await Task.yield() }
            XCTAssertTrue(viewModel.isSubmittingReply, "The send button must be disabled while saving")

            let second = await edit(viewModel)
            let firstSaved = await first

            XCTAssertTrue(firstSaved)
            XCTAssertFalse(second)
            XCTAssertEqual(memos.updateCount, 1)
            XCTAssertFalse(viewModel.isSubmittingReply)
        }
    }

    // MARK: - 使えない操作

    func testOfflineMemoKeepsActionsThatAreSavedOnTheDevice() {
        XCTAssertEqual(
            Set.unavailableForMemo(isOffline: true),
            [.labels, .projects, .links, .promoteToTask]
        )
        XCTAssertEqual(Set.unavailableForMemo(isOffline: false), [])
    }

    func testOfflineTemplateDisablesEverySheetAction() {
        XCTAssertTrue(Set.unavailableForTemplate(isOffline: true).isSuperset(of: [.editTitle, .labels, .projects, .delete]))
        XCTAssertEqual(Set.unavailableForTemplate(isOffline: false), [])
    }

    func testReadOnlyTaskAndServerArticleKeepOnlyCommentWriting() {
        let expected = Set(IssueDetailAction.allCases).subtracting([.addComment, .editComment])
        XCTAssertEqual(Set.unavailableForTask(isReadOnly: true), expected)
        XCTAssertEqual(Set.unavailableForArticle(isReadOnly: true, appMode: .server), expected)
        XCTAssertEqual(Set.unavailableForTask(isReadOnly: false), [])
        XCTAssertEqual(Set.unavailableForArticle(isReadOnly: false, appMode: .server), [])
    }

    /// 無効にする操作と、`LocalArticleDataSource` が実際に断る操作を一致させる。
    func testStandaloneArticleDisablesExactlyWhatTheDataSourceRejects() async throws {
        let articles = LocalArticleDataSource(database: try AppDatabase.makeInMemory())
        let article = try await articles.createArticle(CreateManualArticleRequest(title: "Saved", bodyMd: "Body", labels: nil))
        let id = article.id
        let operations: [(IssueDetailAction, () async throws -> Void)] = [
            (.bookmark, { _ = try await articles.bookmarkArticle(id: id) }),
            (.bookmark, { _ = try await articles.unbookmarkArticle(id: id) }),
            (.editTitle, { _ = try await articles.updateArticle(id: id, UpdateArticleRequest(title: "New", bodyMd: nil)) }),
            (.editBody, { _ = try await articles.updateArticle(id: id, UpdateArticleRequest(title: nil, bodyMd: "New")) }),
            (.addComment, { _ = try await articles.createComment(articleId: id, CreateCommentRequest(bodyMd: "Hi")) }),
            (.editComment, { _ = try await articles.updateComment(articleId: id, commentId: 1, UpdateCommentRequest(bodyMd: "Hi")) }),
            (.deleteComment, { try await articles.deleteComment(articleId: id, commentId: 1) }),
            (.delete, { try await articles.deleteArticle(id: id) }),
        ]
        var rejected: Set<IssueDetailAction> = []
        for (action, operation) in operations {
            do {
                try await operation()
            } catch {
                rejected.insert(action)
                XCTAssertEqual(
                    error.localizedDescription,
                    "This action is not available for articles in Standalone mode."
                )
            }
        }
        XCTAssertEqual(Set.unavailableForArticle(isReadOnly: false, appMode: .standalone), rejected)
    }

    // MARK: - 引っ張って更新

    func testRefreshReportsSuccessOnlyWhenSyncAndFetchBothSucceed() async {
        let synced = SyncSummary()
        let syncFailed = SyncSummary(errors: ["Unreachable"])
        let cases: [(sync: SyncSummary?, fetched: Int?, expected: UINotificationFeedbackGenerator.FeedbackType)] = [
            (synced, 1, .success), (nil, 1, .success),
            (synced, nil, .error), (nil, nil, .error),
            (syncFailed, 1, .error), (syncFailed, nil, .error),
        ]
        for item in cases {
            var applied: Int?
            let feedback = await IssueRefresh.run(
                minimumDuration: 0,
                sync: item.sync.map { summary in { summary } },
                fetch: { item.fetched },
                apply: { applied = $0 }
            )
            XCTAssertEqual(feedback, item.expected, "sync: \(String(describing: item.sync)), fetched: \(String(describing: item.fetched))")
            // 同期に失敗しても、取得できた端末内の内容は表示する。
            XCTAssertEqual(applied, item.fetched)
        }
    }

    // MARK: - コピーの完了

    func testCopyReportsWhetherThereWasContentToCopy() {
        let empty = MemoDetailViewModel(memoId: 1)
        XCTAssertFalse(empty.copyAllContents())
        XCTAssertFalse(empty.copyAllContentsWithJSON())

        let loaded = MemoDetailViewModel(memoId: 1)
        loaded.memo = SlowMemoStub.memo(body: "Body")
        XCTAssertTrue(loaded.copyAllContents())
        XCTAssertTrue(loaded.copyAllContentsWithJSON())
    }

    // MARK: - シートと親画面の表示の順序

    /// シートを閉じる操作で決めた確認とトーストが、閉じた後の親画面に出る。
    func testConfirmationAndToastAppearAfterTheSheetCloses() async throws {
        let model = SheetProbeModel()
        let root = try show(SheetProbe(model: model))
        try await waitUntil("sheet opens") { root.presentedViewController != nil }

        model.toast = "Copied!"
        model.pending = ConfirmationRequest(title: "Delete Memo", message: "", confirmLabel: "Delete", onConfirm: {})
        model.isSheetPresented = false

        try await waitUntil("confirmation appears") {
            (root.presentedViewController as? UIAlertController)?.title == "Delete Memo"
        }
        XCTAssertEqual(model.toast, "Copied!", "The toast must outlive the sheet")
        try await waitUntil("toast disappears") { model.toast == nil }
    }

    /// シートを開いたまま Label・Project の変更に失敗しても、エラーを見落とさない。
    func testErrorRaisedBehindTheSheetIsShown() async throws {
        let model = SheetProbeModel()
        let root = try show(SheetProbe(model: model))
        try await waitUntil("sheet opens") { root.presentedViewController != nil }

        model.error = "Update failed"
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertFalse(root.presentedViewController is UIAlertController)
        model.isSheetPresented = false

        try await waitUntil("error appears") { root.presentedViewController is UIAlertController }
        XCTAssertEqual(model.error, "Update failed")
    }

    /// 閉じるときに確認も出る場合は、確認を先に通し、それが終わってからエラーを出す。
    /// 実際の詳細画面と同じく NavigationStack の中で確かめる。
    func testErrorWaitsForTheConfirmationThatFollowsTheSheet() async throws {
        let model = SheetProbeModel()
        let root = try show(NavigationStack { SheetProbe(model: model) })
        try await waitUntil("sheet opens") { root.presentedViewController != nil }

        model.error = "Update failed"
        model.pending = ConfirmationRequest(title: "Delete Memo", message: "", confirmLabel: "Delete", onConfirm: {})
        model.isSheetPresented = false

        func alertTitle() -> String? { (root.presentedViewController as? UIAlertController)?.title }
        try await waitUntil("confirmation appears") { alertTitle() == "Delete Memo" }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(alertTitle(), "Delete Memo")

        model.confirmation = nil
        try await waitUntil("error appears") { alertTitle() == "Could not complete the action" }
        XCTAssertEqual(model.error, "Update failed")
    }

    /// シートがないときのエラーと、1件目を閉じた後の2件目も出る。
    func testErrorIsShownAgainAfterTheFirstIsDismissed() async throws {
        let model = SheetProbeModel()
        model.isSheetPresented = false
        let root = try show(SheetProbe(model: model))

        for message in ["First", "Second"] {
            model.error = message
            try await waitUntil("\(message) appears") {
                (root.presentedViewController as? UIAlertController)?.message == message
            }
            model.error = nil
            try await waitUntil("\(message) closes") { root.presentedViewController == nil }
        }
    }

    private var window: UIWindow?

    private func show(_ view: some View) throws -> UIViewController {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIHostingController(rootView: view)
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window
        addTeardownBlock { @MainActor in
            self.window?.isHidden = true
            self.window = nil
        }
        return root
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("Timed out: \(what)")
    }
}

// MARK: - 表示順の確認用の画面（詳細画面と同じ modifier の組み合わせ）

@Observable
@MainActor
private final class SheetProbeModel {
    var isSheetPresented = true
    var pending: ConfirmationRequest?
    var confirmation: ConfirmationRequest?
    var toast: String?
    var error: String?
}

private struct SheetProbe: View {
    @Bindable var model: SheetProbeModel

    var body: some View {
        Text("Detail")
            .issueDetailErrorAlert($model.error)
            .sheet(isPresented: $model.isSheetPresented, onDismiss: {
                model.confirmation = model.pending
                model.pending = nil
            }) { Text("Sheet") }
            .confirmationModal($model.confirmation)
            .feedbackToast($model.toast)
    }
}

// MARK: - Stubs

private struct StubError: LocalizedError {
    var errorDescription: String? { "Update failed" }
}

private struct TemplateStub: TemplateDataSource {
    let failsToUpdate: Bool

    func updateTemplate(id: Int, _ request: UpdateTemplateRequest) async throws -> Template {
        if failsToUpdate { throw StubError() }
        return Template(
            id: id, type: "template", templateTarget: "task", title: request.title, bodyMd: request.bodyMd ?? "",
            createdAt: "", updatedAt: "", isBookmarked: false, isDeleted: false, labels: [], projectIds: []
        )
    }

    func listTemplates(queryItems: [URLQueryItem]) async throws -> TemplateListResponse { throw StubError() }
    func getTemplate(id: Int) async throws -> Template { throw StubError() }
    func createTemplate(_ request: CreateTemplateRequest) async throws -> Template { throw StubError() }
    func deleteTemplate(id: Int) async throws { throw StubError() }
}

/// 保存に時間がかかるサーバー。2回目の送信が届くかを数える。
@MainActor
private final class SlowMemoStub: MemoDataSource {
    private(set) var updateCount = 0

    static func memo(body: String) -> Memo {
        Memo(
            id: 1, type: "memo", bodyMd: body, isBookmarked: false, isDeleted: false,
            createdAt: "", updatedAt: "", labels: [], commentCount: 0
        )
    }

    func updateMemo(id: Int, _ request: UpdateMemoRequest) async throws -> Memo {
        updateCount += 1
        try await Task.sleep(nanoseconds: 100_000_000)
        return Self.memo(body: request.bodyMd ?? "")
    }

    func updateComment(memoId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment {
        updateCount += 1
        try await Task.sleep(nanoseconds: 100_000_000)
        return Comment(id: commentId, issueId: memoId, bodyMd: request.bodyMd, createdAt: "", updatedAt: "")
    }

    func listMemos(queryItems: [URLQueryItem]) async throws -> MemoListResponse { throw StubError() }
    func getMemo(id: Int) async throws -> Memo { throw StubError() }
    func createMemo(_ request: CreateMemoRequest) async throws -> Memo { throw StubError() }
    func deleteMemo(id: Int) async throws { throw StubError() }
    func bookmarkMemo(id: Int) async throws -> Memo { throw StubError() }
    func unbookmarkMemo(id: Int) async throws -> Memo { throw StubError() }
    func promotePreview(memoId: Int) async throws -> PromotePreviewResponse { throw StubError() }
    func listComments(memoId: Int) async throws -> [Comment] { throw StubError() }
    func createComment(memoId: Int, _ request: CreateCommentRequest) async throws -> Comment { throw StubError() }
    func deleteComment(memoId: Int, commentId: Int) async throws { throw StubError() }
}

private struct EmptyRelationsStub: IssueRelationsDataSource {
    func listLinks(issueId: Int) async throws -> [IssueLink] { [] }
    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse { throw StubError() }
    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse { throw StubError() }
    func deleteLink(linkId: Int) async throws { throw StubError() }
    func listUrlLinks(issueId: Int) async throws -> [UrlLink] { [] }
    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink { throw StubError() }
    func deleteUrlLink(urlLinkId: Int) async throws { throw StubError() }
    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry] { [] }
}
