import SwiftUI
import XCTest

@testable import MemeGTD

/// 一覧の失敗、0件、絞り込みボタンを実際の画面で描き、App Group のコンテナに PNG を残す。
/// 描画は目で確かめる。ここでは、画面が末尾で続きを読みに行くことと、失敗のあとに繰り返さないことを検査する。
@MainActor
final class ListScreenRenderTests: XCTestCase {
    private static let screenNames = ["memo", "task", "article", "template"]

    func testRenderFailedFirstLoad() async throws {
        for name in Self.screenNames {
            let server = ListServerStub()
            server.fails = true
            try await render(screen(name, server: server), name: "list-\(name)-load-failed")
            XCTAssertEqual(server.requests.filter { $0.offset == 0 }.count, 1, name)
        }
    }

    func testRenderFailedLoadMore() async throws {
        for name in Self.screenNames where name != "memo" {
            let server = ListServerStub()
            server.maximumPageSize = 3
            server.failsLoadMore = true
            try await render(screen(name, server: server), name: "list-\(name)-load-more-failed")
            XCTAssertEqual(server.requests.filter { $0.offset == 3 }.count, 1, "\(name) must stop after the failure")
        }
    }

    /// Memo は引っ張って更新で続きを足す。失敗は、足すはずだった一番上に出す。
    func testRenderFailedMemoLoadMore() async throws {
        let server = ListServerStub()
        server.maximumPageSize = 3
        server.failsLoadMore = true
        try await render(screen("memo", server: server), name: "list-memo-load-more-failed") { window in
            let scrollView = try XCTUnwrap(Self.refreshableScrollView(in: window))
            scrollView.refreshControl?.sendActions(for: .valueChanged)
        }
        XCTAssertEqual(server.requests.filter { $0.offset == 3 }.count, 1)
    }

    /// 開き直した画面でも、残った行の続きを読みに行く。
    func testReopenedListLoadsMoreAtTheEnd() async throws {
        for name in Self.screenNames where name != "memo" {
            let server = ListServerStub()
            server.maximumPageSize = 3
            server.total = 6
            server.failsLoadMore = true
            let stores = Stores()
            try await render(screen(name, server: server, stores: stores), name: "list-\(name)-before-reopening")
            server.failsLoadMore = false
            server.requests = []
            try await render(screen(name, server: server, stores: stores), name: "list-\(name)-reopened")
            XCTAssertEqual(server.requests.map(\.offset), [3], name)
        }
    }

    func testRenderEmptyList() async throws {
        for name in Self.screenNames {
            let server = ListServerStub()
            server.total = 0
            try await render(screen(name, server: server), name: "list-\(name)-empty")
        }
    }

    func testRenderFilterButtons() async throws {
        let (memo, task, article) = (MemoListViewModel(), TaskListViewModel(), ArticleListViewModel())
        func pills<ViewModel: IssueListFiltering>(_ list: ViewModel) -> some View {
            IssueListFilterBar {
                IssueLabelFilterPill(viewModel: list, countFor: { _ in 0 })
                IssueProjectFilterPill(viewModel: list)
                IssueBookmarkFilterPill(viewModel: list)
            }
        }
        for list in [memo, task, article] as [any IssueListFiltering] {
            list.labelFilters = ["work", "home"]
            list.projectFilters = [1]
            list.includeNoProject = true
            list.bookmarkFilter = true
        }
        let view = VStack(alignment: .leading) {
            pills(TaskListViewModel())
            pills(memo)
            pills(task)
            pills(article)
        }
        try await render(view, name: "list-filter-buttons", height: 260)
    }

    // MARK: - Helpers

    /// アプリ全体で残る Store。
    @MainActor
    private struct Stores {
        let memo = MemoStore()
        let task = TaskStore()
        let article = ArticleStore()
        let template = TemplateStore()
    }

    private static func refreshableScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView, scrollView.refreshControl != nil { return scrollView }
        return view.subviews.lazy.compactMap { refreshableScrollView(in: $0) }.first
    }

    private func screen(_ name: String, server: ListServerStub) -> AnyView {
        screen(name, server: server, stores: Stores())
    }

    private func screen(_ name: String, server: ListServerStub, stores: Stores) -> AnyView {
        let path = Binding.constant(NavigationPath())
        let content: AnyView
        switch name {
        case "memo":
            content = AnyView(MemoListView(inputActive: .constant(false), onMenuTap: {}, navigationPath: path))
        case "task":
            content = AnyView(TaskListView(
                isSearching: .constant(false), creation: CreationPresentationCoordinator(), onMenuTap: {}, navigationPath: path
            ))
        case "article":
            content = AnyView(ArticleListView(
                isSearching: .constant(false), creation: CreationPresentationCoordinator(), onMenuTap: {}, navigationPath: path
            ))
        default:
            content = AnyView(TemplateListView(onMenuTap: {}, navigationPath: path))
        }
        return AnyView(
            NavigationStack { content }
                .environmentObject(stores.memo)
                .environmentObject(stores.task)
                .environmentObject(stores.article)
                .environmentObject(stores.template)
                .environmentObject(server.provider)
        )
    }

    /// アプリの window scene に載せて描く。ボタンの背景も写り、引っ張って更新も使える。
    /// iOS 26.2 では同期のテストメソッドで MainActor の型が解放されると落ちるので、async にする。
    private func render<Content: View>(
        _ view: Content, name: String, height: CGFloat = 844,
        operation: ((UIWindow) throws -> Void)? = nil
    ) async throws {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: AppEnvironment.current.appGroupIdentifier
        ) else { throw XCTSkip("App Group container unavailable") }
        let size = CGSize(width: 390, height: height)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        try await Task.sleep(nanoseconds: 1_000_000_000)
        if let operation {
            try operation(window)
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        window.layoutIfNeeded()
        let data = UIGraphicsImageRenderer(size: size).pngData { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let url = container.appendingPathComponent("render-\(name).png")
        try data.write(to: url)
        print("RENDERED: \(url.path)")
    }
}
