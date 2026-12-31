import XCTest
@testable import MemeGTD

/// 4つの一覧（Memo / Task / Article / Template）へ同じ内容で当てる、読み込み・検索・絞り込み・コピーの挙動。
/// 一覧を増やすときは `screenNames` に足す。
@MainActor
final class ListScreenSharedBehaviorTests: XCTestCase {
    private static let filteringScreenNames = ["Memo", "Task", "Article"]
    private static let screenNames = filteringScreenNames + ["Template"]

    /// 直前に開いた一覧の取得先。一覧を開くたびに作り直す。
    private var server = ListServerStub()
    private var stores: (memo: MemoStore, task: TaskStore, article: ArticleStore, template: TemplateStore)
        = (MemoStore(), TaskStore(), ArticleStore(), TemplateStore())
    private var keepsStores = false

    // MARK: - 失敗の表示

    func testFailedFirstLoadIsDistinctFromAnEmptyList() async {
        for name in Self.screenNames {
            let screen = open(name)
            server.fails = true
            let failed = await screen.list.load()
            XCTAssertFalse(failed, screen.name)
            XCTAssertEqual(screen.list.loadError, "Request failed", screen.name)
            XCTAssertEqual(screen.ids(), [], screen.name)
            XCTAssertFalse(screen.list.isLoading, screen.name)

            server.fails = false
            server.total = 0
            let empty = await screen.list.load()
            XCTAssertTrue(empty, screen.name)
            XCTAssertNil(screen.list.loadError, screen.name)
            XCTAssertEqual(screen.ids(), [], screen.name)
        }
    }

    func testFailedLoadMoreEndsTheProgressAndCanBeRetried() async {
        for name in Self.screenNames {
            let screen = open(name)
            await screen.list.load()
            server.fails = true
            let failed = await screen.list.loadMore()
            XCTAssertFalse(failed, screen.name)
            XCTAssertEqual(screen.list.loadMoreError, "Request failed", screen.name)
            XCTAssertNil(screen.list.loadError, screen.name)
            XCTAssertFalse(screen.list.isLoadingMore, screen.name)
            XCTAssertEqual(screen.ids(), Array(1...20), screen.name)

            server.fails = false
            let retried = await screen.list.loadMore()
            XCTAssertTrue(retried, screen.name)
            XCTAssertNil(screen.list.loadMoreError, screen.name)
            XCTAssertEqual(screen.ids(), Array(1...40), screen.name)
        }
    }

    /// 失敗しても、同じ条件の行は残す。別の条件の行は、いまの条件の結果に見えるので残さない。
    func testFailedReloadKeepsRowsOnlyForTheSameConditions() async {
        for name in Self.screenNames {
            let screen = open(name)
            await screen.list.load()
            server.fails = true
            let refreshed = await screen.list.refresh()
            XCTAssertFalse(refreshed, screen.name)
            XCTAssertEqual(screen.ids(), Array(1...20), screen.name)
            XCTAssertEqual(screen.list.loadError, "Request failed", screen.name)

            screen.setSearch("other")
            await screen.list.load()
            XCTAssertEqual(screen.ids(), [], screen.name)
            XCTAssertFalse(screen.list.hasMore, screen.name)
            XCTAssertEqual(screen.list.loadError, "Request failed", screen.name)
        }
    }

    // MARK: - 絞り込みの引き渡し

    func testSearchSendsTheSameFiltersAsTheList() async throws {
        let shared = ["label": "a,b", "projectId": "none,3,7", "bookmarked": "true"]
        let expected = [
            "Memo": shared,
            "Task": shared.merging([
                "status": "waiting", "scheduledFrom": "2026-03-01", "scheduledTo": "2026-03-31",
            ]) { $1 },
            "Article": shared.merging(["origin": "manual"]) { $1 },
        ]
        for name in Self.filteringScreenNames {
            let screen = openFiltering(name)
            screen.selectEveryFilter()
            await screen.list.load()
            var list = try XCTUnwrap(server.requests.last, screen.name)
            XCTAssertFalse(list.isSearch, screen.name)
            if screen.name == "Memo" {
                // Memo の検索は日付で絞らない（意図した仕様）。
                XCTAssertEqual(list["createdFrom"], "2026-03-01")
                XCTAssertEqual(list["createdTo"], "2026-03-31")
                list = .init(kind: list.kind, items: list.items.filter {
                    !["createdFrom", "createdTo", "order"].contains($0.name)
                })
            }

            screen.setSearch("needle")
            await screen.list.load()
            let search = try XCTUnwrap(server.requests.last, screen.name)
            XCTAssertTrue(search.isSearch, screen.name)
            XCTAssertEqual(search["q"], "needle", screen.name)
            XCTAssertEqual(search["types"], screen.name.lowercased(), screen.name)
            XCTAssertEqual(search.filters, list.filters, screen.name)
            XCTAssertEqual(search.filters, expected[screen.name], screen.name)
            XCTAssertTrue(screen.list.hasActiveFilters, screen.name)

            // 続きの読み込みでも同じ条件を送る。
            await screen.list.loadMore()
            XCTAssertEqual(server.requests.last?.filters, expected[screen.name], screen.name)
            XCTAssertEqual(server.requests.last?.offset, 20, screen.name)
        }
    }

    func testTemplateSearchKeepsTheTarget() async {
        let viewModel = templateList()
        viewModel.targetFilter = .article
        viewModel.searchQuery = "needle"
        await viewModel.load()
        XCTAssertEqual(server.requests.last?.filters, ["search": "needle", "target": "article"])
    }

    func testMemoSearchFieldLabelsAreAddedToTheFilter() async {
        let viewModel = memoList()
        viewModel.labelFilters = ["picked"]
        viewModel.searchQuery = "label:typed needle"
        await viewModel.load()
        XCTAssertEqual(server.requests.last?["q"], "needle")
        XCTAssertEqual(server.requests.last?["label"], "picked,typed")
        XCTAssertEqual(viewModel.searchMatchInfos[1], "match 1")
    }

    // MARK: - 抜粋

    func testSnippetsOfEarlierRowsSurviveLoadMore() async {
        for name in Self.filteringScreenNames {
            let screen = openFiltering(name)
            screen.setSearch("match")
            await screen.list.load()
            XCTAssertEqual(screen.list.searchMatchInfos.count, 20, screen.name)

            await screen.list.loadMore()
            XCTAssertEqual(screen.ids().count, 40, screen.name)
            for id in screen.ids() {
                XCTAssertEqual(screen.list.searchMatchInfos[id], "match \(id)", "\(screen.name) \(id)")
            }

            screen.setSearch("")
            await screen.list.load()
            XCTAssertEqual(screen.list.searchMatchInfos, [:], screen.name)
        }
    }

    // MARK: - 古い結果の破棄

    func testLateReplyForPreviousConditionsIsDiscarded() async {
        for lateReply in [ListServerStub.Reply.ids([1, 2], total: 2), .failure] {
            for name in Self.screenNames {
                let screen = open(name)
                server.holds = true
                screen.list.reload()
                await server.waitForHeld(1)
                screen.setSearch("newer")
                screen.list.reload()
                await server.waitForHeld(2)
                XCTAssertEqual(server.held.count, 2, screen.name)

                // 新しい条件の結果が先に届き、古い条件の応答が後から届く。
                server.held[1].reply(.ids([9], total: 1))
                await settle { screen.ids() == [9] }
                server.held[0].reply(lateReply)
                await settle()

                XCTAssertEqual(screen.ids(), [9], "\(screen.name) \(lateReply)")
                XCTAssertNil(screen.list.loadError, "\(screen.name) \(lateReply)")
                XCTAssertFalse(screen.list.isLoading, "\(screen.name) \(lateReply)")
            }
        }
    }

    func testEarlyReplyForPreviousConditionsDoesNotEndTheNewLoad() async {
        for reply in [ListServerStub.Reply.ids([1, 2], total: 2), .failure] {
            for name in Self.screenNames {
                let screen = open(name)
                server.holds = true
                screen.list.reload()
                await server.waitForHeld(1)
                screen.setSearch("newer")
                screen.list.reload()
                await server.waitForHeld(2)

                server.held[0].reply(reply)
                await settle()
                XCTAssertEqual(screen.ids(), [], "\(screen.name) \(reply)")
                XCTAssertNil(screen.list.loadError, "\(screen.name) \(reply)")
                XCTAssertTrue(screen.list.isLoading, "\(screen.name) \(reply)")

                server.held[1].reply(.ids([9], total: 1))
                await settle { screen.ids() == [9] }
                XCTAssertEqual(screen.ids(), [9], screen.name)
                XCTAssertFalse(screen.list.isLoading, screen.name)
            }
        }
    }

    func testLoadMoreForPreviousConditionsIsDiscarded() async {
        for lateReply in [ListServerStub.Reply.ids([21, 22], total: 45), .failure] {
            for name in Self.screenNames {
                let screen = open(name)
                await screen.list.load()
                server.holds = true
                let more = Task { await screen.list.loadMore() }
                await server.waitForHeld(1)
                XCTAssertTrue(screen.list.isLoadingMore, screen.name)

                screen.setSearch("newer")
                screen.list.reload()
                XCTAssertFalse(screen.list.isLoadingMore, screen.name)
                await server.waitForHeld(2)
                server.held[1].reply(.ids([9], total: 2))
                await settle { screen.ids() == [9] }
                server.held[0].reply(lateReply)
                _ = await more.value

                XCTAssertEqual(screen.ids(), [9], "\(screen.name) \(lateReply)")
                XCTAssertNil(screen.list.loadMoreError, "\(screen.name) \(lateReply)")

                // 捨てたあとも、新しい条件の続きは読み込める。
                server.holds = false
                server.total = 2
                await screen.list.loadMore()
                XCTAssertEqual(screen.ids(), [9, 2], "\(screen.name) \(lateReply)")
            }
        }
    }

    /// 検索欄に入力した途中の語で続きを読み込むと、別の条件の行が混ざる。
    func testLoadMoreUsesTheConditionsOfTheShownRows() async {
        for name in Self.screenNames {
            let screen = open(name)
            await screen.list.load()
            let shown = server.requests.last?.filters
            screen.setSearch("typing")
            await screen.list.loadMore()
            XCTAssertEqual(server.requests.last?.isSearch, false, screen.name)
            XCTAssertEqual(server.requests.last?.filters, shown, screen.name)
            XCTAssertEqual(server.requests.last?.offset, 20, screen.name)
        }
    }

    func testRefreshReplacedByAReloadReportsTheNewestResult() async {
        for name in Self.screenNames {
            let screen = open(name)
            server.holds = true
            let refresh = Task { await screen.list.refresh() }
            await server.waitForHeld(1)
            screen.list.reload()
            await server.waitForHeld(2)
            server.held[0].reply(.failure)
            server.held[1].reply(.ids([9], total: 1))
            let succeeded = await refresh.value
            XCTAssertTrue(succeeded, screen.name)
            XCTAssertEqual(screen.ids(), [9], screen.name)
        }
    }

    func testCancelledLoadShowsNoError() async {
        for name in Self.screenNames {
            let screen = open(name)
            server.holds = true
            let load = Task { await screen.list.load() }
            await server.waitForHeld(1)
            load.cancel()
            server.held[0].reply(.failure)
            _ = await load.value
            XCTAssertNil(screen.list.loadError, screen.name)
            XCTAssertFalse(screen.list.isLoading, screen.name)
        }
    }

    /// Memo は引っ張って更新で古いメモを足す。同期の読み直しと重なっても、続きを足し終える。
    func testMemoTimelineRefreshAddsOlderMemosAfterASyncReload() async {
        let viewModel = memoList()
        await viewModel.load()
        server.holds = true
        let refresh = Task { await viewModel.refreshTimeline() }
        await server.waitForHeld(1)
        viewModel.reload()
        await server.waitForHeld(2)
        server.holds = false
        server.held[1].reply(.ids(Array(1...20), total: 45))
        await settle { !viewModel.isLoading }
        server.held[0].reply(.ids(Array(21...40), total: 45))
        let succeeded = await refresh.value
        XCTAssertTrue(succeeded)
        XCTAssertEqual(viewModel.items.map(\.id), Array(1...40))
    }

    func testMemoScheduleHidesPreviousRowsWhileLoadingEverything() async {
        let viewModel = memoList()
        await viewModel.load()
        server.holds = true
        viewModel.setDateFilter(from: Self.date("2026-03-01"), to: nil)
        XCTAssertEqual(viewModel.items.count, 0)
        XCTAssertTrue(viewModel.isLoading)
        await server.waitForHeld(1)
        XCTAssertNil(server.held[0].request["limit"])
        XCTAssertEqual(server.held[0].request["order"], "asc")
        server.held[0].reply(.failure)
        await settle { !viewModel.isLoading }
        XCTAssertEqual(viewModel.loadError, "Request failed")
    }

    // MARK: - 開き直した一覧（Store は残り、ViewModel は作り直される）

    func testReopenedListKeepsRowsWhenReloadFailsForTheSameConditions() async {
        for name in Self.screenNames {
            await open(name).list.loadIfNeeded()
            let screen = reopen(name)
            server.fails = true
            let loaded = await screen.list.loadIfNeeded()
            XCTAssertFalse(loaded, "\(name) must show the remaining rows")
            let refreshed = await screen.list.refresh()
            XCTAssertFalse(refreshed, name)
            XCTAssertEqual(screen.ids(), Array(1...20), name)
            XCTAssertEqual(screen.list.loadError, "Request failed", name)

            await screen.list.load()
            XCTAssertEqual(screen.ids(), Array(1...20), name)

            screen.setSearch("other")
            await screen.list.load()
            XCTAssertEqual(screen.ids(), [], name)
        }
    }

    /// 開き直すと条件は初期値に戻る。前の画面で絞り込んだ行を、絞り込みなしの結果に見せない。
    func testReopenedListReplacesRowsOfThePreviousConditions() async {
        for succeeds in [true, false] {
            for name in Self.screenNames {
                let previous = open(name)
                await previous.list.loadIfNeeded()
                let initialFilters = server.requests.last?.filters
                previous.setSearch("previous")
                await previous.list.load()

                let screen = reopen(name)
                server.holds = true
                let load = Task { await screen.list.loadIfNeeded() }
                await server.waitForHeld(1)
                XCTAssertEqual(screen.ids(), [], name)
                XCTAssertEqual(server.held[0].request.isSearch, false, name)
                XCTAssertEqual(server.held[0].request.filters, initialFilters, name)
                XCTAssertEqual(server.held[0].request.offset, 0, name)
                server.held[0].reply(succeeds ? .ids([9], total: 1) : .failure)
                _ = await load.value
                XCTAssertEqual(screen.ids(), succeeds ? [9] : [], name)
                XCTAssertEqual(screen.list.loadError, succeeds ? nil : "Request failed", name)
            }
        }
    }

    func testReopenedListLoadsMoreWithTheConditionsOfTheShownRows() async {
        for name in Self.screenNames {
            await open(name).list.loadIfNeeded()
            let shown = server.requests.last?.filters
            let screen = reopen(name)
            await screen.list.loadIfNeeded()
            screen.setSearch("typing")
            await screen.list.loadMore()
            XCTAssertEqual(server.requests.map(\.offset), [0, 20], name)
            XCTAssertEqual(server.requests.last?.isSearch, false, name)
            XCTAssertEqual(server.requests.last?.filters, shown, name)
            XCTAssertEqual(screen.ids(), Array(1...40), name)
        }
    }

    func testRepliesForThePreviousScreenAreDiscardedAfterReopening() async {
        for lateReply in [ListServerStub.Reply.ids([1, 2], total: 2), .failure] {
            for name in Self.screenNames {
                let previous = open(name)
                await previous.list.loadIfNeeded()
                server.holds = true
                let more = Task { await previous.list.loadMore() }
                await server.waitForHeld(1)
                let reopened = reopen(name)
                await reopened.list.loadIfNeeded()
                server.held[0].reply(lateReply)
                await settle()
                XCTAssertEqual(reopened.ids(), Array(1...20), "\(name) \(lateReply)")
                _ = await more.value

                // 前の画面で条件を変えた直後に離れ、戻ったあとに結果が届く。
                reopened.setSearch("previous")
                reopened.list.reload()
                await server.waitForHeld(2)
                let screen = reopen(name)
                let load = Task { await screen.list.loadIfNeeded() }
                await server.waitForHeld(3)
                server.held[2].reply(.ids([9], total: 1))
                _ = await load.value
                server.held[1].reply(lateReply)
                await settle()
                XCTAssertEqual(screen.ids(), [9], "\(name) \(lateReply)")
                XCTAssertNil(screen.list.loadError, "\(name) \(lateReply)")
            }
        }
    }

    /// 詳細から戻ったときも画面は現れ直す。入力途中の語で読み直さない。
    func testReturningToTheSameListDoesNotReload() async {
        for name in Self.screenNames {
            let screen = open(name)
            await screen.list.loadIfNeeded()
            screen.setSearch("typing")
            let loaded = await screen.list.loadIfNeeded()
            XCTAssertFalse(loaded, name)
            XCTAssertEqual(server.requests.count, 1, name)
        }
    }

    // MARK: - 選択肢・コピー・文言

    func testFilterOptionsKeepThePreviousOnesWhenLoadingFails() async {
        for name in Self.filteringScreenNames {
            let screen = openFiltering(name)
            server.labels = [IssueLabel(
                id: 1, name: "a", description: nil, createdAt: "", memoCount: 0, taskCount: 0, articleCount: 0
            )]
            server.projects = nil
            await screen.list.loadFilterOptions()
            XCTAssertEqual(screen.list.allLabels.map(\.name), ["a"], screen.name)

            server.labels = nil
            server.projects = [Project(
                id: 7, name: "P", description: nil, status: "active", startDate: nil, endDate: nil, createdAt: ""
            )]
            await screen.list.loadFilterOptions()
            XCTAssertEqual(screen.list.allLabels.map(\.name), ["a"], screen.name)
            XCTAssertEqual(screen.list.allProjects.map(\.id), [7], screen.name)
        }
    }

    func testCopySendsTheLoadedRowsWithTheirConditions() async throws {
        for name in Self.filteringScreenNames {
            let screen = openFiltering(name)
            server.exported = nil
            screen.selectEveryFilter()
            screen.setSearch("match")
            await screen.list.load()
            await screen.list.exportAndCopy(includeComments: true)

            let request = try XCTUnwrap(server.exported, screen.name)
            XCTAssertEqual(request.type, screen.name.lowercased() + "s")
            XCTAssertEqual(request.itemIds, Array(1...20), screen.name)
            XCTAssertEqual(request.matchedComments?["20"], "match 20", screen.name)
            XCTAssertTrue(request.includeComments, screen.name)
            XCTAssertEqual(request.filters.query, "match", screen.name)
            XCTAssertEqual(request.filters.labels, ["a", "b"], screen.name)
            XCTAssertEqual(request.filters.projectIds, [3, 7], screen.name)
            XCTAssertEqual(request.filters.includeNoProject, true, screen.name)
            XCTAssertEqual(request.filters.bookmarked, true, screen.name)
            XCTAssertEqual(request.filters.status, screen.name == "Task" ? "waiting" : nil, screen.name)
            XCTAssertEqual(request.filters.dateFrom, screen.name == "Article" ? nil : "2026-03-01", screen.name)
        }
    }

    func testFilterButtonTextCountsTheSelection() {
        XCTAssertEqual(IssueFilterText.labels([]), "Label")
        XCTAssertEqual(IssueFilterText.labels(["work"]), "work")
        XCTAssertEqual(IssueFilterText.labels(["work", "home"]), "2 Labels")
        XCTAssertEqual(IssueFilterText.projects([], includeNoProject: false), "Project")
        XCTAssertEqual(IssueFilterText.projects([1], includeNoProject: false), "1 Project")
        XCTAssertEqual(IssueFilterText.projects([], includeNoProject: true), "1 Project")
        XCTAssertEqual(IssueFilterText.projects([1], includeNoProject: true), "2 Projects")
    }

    // MARK: - 対象の一覧

    @MainActor
    private struct Screen {
        let name: String
        let list: any IssueListStateProviding
        let ids: () -> [Int]
        let setSearch: (String) -> Void
    }

    @MainActor
    private struct FilteringScreen {
        let name: String
        let list: any IssueListFiltering
        /// 一覧固有の条件を選ぶ。
        let selectOwnFilters: () -> Void
        let ids: () -> [Int]

        func setSearch(_ text: String) { list.searchQuery = text }

        func selectEveryFilter() {
            list.labelFilters = ["b", "a"]
            list.projectFilters = [7, 3]
            list.includeNoProject = true
            list.bookmarkFilter = true
            selectOwnFilters()
        }
    }

    private func open(_ name: String) -> Screen {
        guard name == "Template" else {
            let screen = openFiltering(name)
            return Screen(name: name, list: screen.list, ids: screen.ids, setSearch: { screen.setSearch($0) })
        }
        let list = templateList()
        return Screen(name: name, list: list, ids: { list.items.map(\.id) }, setSearch: { list.searchQuery = $0 })
    }

    private func openFiltering(_ name: String) -> FilteringScreen {
        switch name {
        case "Memo":
            let list = memoList()
            return FilteringScreen(name: name, list: list, selectOwnFilters: {
                list.createdFrom = Self.date("2026-03-01")
                list.createdTo = Self.date("2026-03-31")
            }, ids: { list.items.map(\.id) })
        case "Task":
            let list = taskList()
            return FilteringScreen(name: name, list: list, selectOwnFilters: {
                list.statusFilter = .waiting
                list.scheduledFrom = Self.date("2026-03-01")
                list.scheduledTo = Self.date("2026-03-31")
            }, ids: { list.items.map(\.id) })
        default:
            let list = articleList()
            return FilteringScreen(name: name, list: list, selectOwnFilters: {
                list.originFilter = "manual"
            }, ids: { list.items.map(\.id) })
        }
    }

    /// Templates や Settings へ移って戻ったときと同じく、行の残った Store に新しい ViewModel をつなぐ。
    private func reopen(_ name: String) -> Screen {
        keepsStores = true
        defer { keepsStores = false }
        return open(name)
    }

    private func prepareStores() {
        guard !keepsStores else { return }
        server = ListServerStub()
        stores = (MemoStore(), TaskStore(), ArticleStore(), TemplateStore())
    }

    private func memoList() -> MemoListViewModel {
        prepareStores()
        let list = MemoListViewModel()
        list.store = stores.memo
        list.dataSources = server.provider
        return list
    }

    private func taskList() -> TaskListViewModel {
        prepareStores()
        let list = TaskListViewModel()
        list.store = stores.task
        list.dataSources = server.provider
        return list
    }

    private func articleList() -> ArticleListViewModel {
        prepareStores()
        let list = ArticleListViewModel()
        list.store = stores.article
        list.dataSources = server.provider
        return list
    }

    private func templateList() -> TemplateListViewModel {
        prepareStores()
        let list = TemplateListViewModel()
        list.store = stores.template
        list.dataSources = server.provider
        return list
    }

    private static func date(_ value: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)!
    }

    /// `condition` が成り立つまで待つ。
    private func settle(until condition: () -> Bool) async {
        for _ in 0..<500 where !condition() {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }

    /// 捨てられるはずの応答が処理されるのを待つ。
    private func settle() async {
        try? await Task.sleep(nanoseconds: 20_000_000)
    }
}
