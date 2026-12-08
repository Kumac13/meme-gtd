import XCTest
@testable import MemeGTD

final class TaskListViewModelTests: XCTestCase {
    @MainActor
    func testTaskListUsesSavedPageSizeAndRetainsStatusFilter() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let source = LocalTaskDataSource(database: try AppDatabase.makeInMemory())
        for number in 1...105 {
            _ = try await source.createTask(taskRequest(title: "Task \(number)"))
        }
        _ = try await source.createTask(taskRequest(title: "Inbox task", status: "inbox"))
        let store = TaskStore()
        let model = TaskListViewModel(defaults: defaults)
        model.store = store
        model.dataSources = DataSourceProvider(tasks: source)

        await model.loadTasks()
        XCTAssertEqual(model.pageSize, .fifty)
        XCTAssertEqual(store.tasks.count, 50)
        XCTAssertEqual(store.total, 105)
        await model.loadOlderTasks()
        XCTAssertEqual(store.tasks.count, 100)
        XCTAssertEqual(Set(store.tasks.map(\.id)).count, 100)
        await model.loadTasks(ifNeeded: true)
        XCTAssertEqual(store.tasks.count, 100)

        await model.setPageSize(.hundred)
        XCTAssertEqual(model.statusFilter, .next)
        XCTAssertEqual(store.tasks.count, 100)
        XCTAssertEqual(store.total, 105)
        await model.loadOlderTasks()
        XCTAssertEqual(store.tasks.count, 105)
        XCTAssertEqual(Set(store.tasks.map(\.id)).count, 105)
        XCTAssertFalse(store.hasMore)
        XCTAssertEqual(TaskListViewModel(defaults: defaults).pageSize, .hundred)

        await model.setPageSize(.fifty)
        XCTAssertEqual(store.tasks.count, 50)
        XCTAssertEqual(TaskListViewModel(defaults: defaults).pageSize, .fifty)
    }

    @MainActor
    func testSearchDiscardsOldAdditionalPageAfterPageSizeChanges() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let database = try AppDatabase.makeInMemory()
        let source = LocalTaskDataSource(database: database)
        for number in 1...105 {
            _ = try await source.createTask(taskRequest(title: "Task \(number)", bodyMd: "needle"))
        }
        let oldPageRequested = expectation(description: "50 件設定での追加ページ取得")
        let search = LegacyTaskSearch(database: database, oldPageRequested: oldPageRequested)
        let store = TaskStore()
        let model = TaskListViewModel(defaults: defaults)
        model.store = store
        model.dataSources = DataSourceProvider(search: search)
        model.searchQuery = "needle"

        await model.loadTasks()
        XCTAssertEqual(store.tasks.count, 50)
        let oldPage = Task { await model.loadOlderTasks() }
        await fulfillment(of: [oldPageRequested], timeout: 5)

        await model.setPageSize(.hundred)
        XCTAssertEqual(model.searchQuery, "needle")
        XCTAssertEqual(store.tasks.count, 100)
        await model.loadOlderTasks()
        XCTAssertEqual(store.tasks.count, 105)
        search.completeOldPage()
        await oldPage.value
        XCTAssertEqual(store.tasks.count, 105)
        XCTAssertEqual(Set(store.tasks.map(\.id)).count, 105)
        XCTAssertEqual(model.searchMatchInfos.count, 105)
        XCTAssertFalse(store.hasMore)
    }

    @MainActor
    func testSearchUsesOverallTotalWhenServerProvidesIt() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let database = try AppDatabase.makeInMemory()
        let source = LocalTaskDataSource(database: database)
        for number in 1...105 {
            _ = try await source.createTask(taskRequest(title: "Task \(number)", bodyMd: "needle"))
        }
        let store = TaskStore()
        let model = TaskListViewModel(defaults: defaults)
        model.store = store
        model.dataSources = DataSourceProvider(search: LocalSearchDataSource(database: database))
        model.searchQuery = "needle"

        await model.loadTasks()
        XCTAssertEqual(store.tasks.count, 50)
        XCTAssertEqual(store.total, 105)
        await model.loadOlderTasks()
        XCTAssertEqual(store.tasks.count, 100)
        XCTAssertEqual(store.total, 105)
        await model.loadOlderTasks()
        XCTAssertEqual(store.tasks.count, 105)
        XCTAssertEqual(store.total, 105)
        XCTAssertFalse(store.hasMore)
    }

    @MainActor
    private func taskRequest(title: String, bodyMd: String? = nil, status: String = "next") -> CreateTaskRequest {
        CreateTaskRequest(
            title: title,
            bodyMd: bodyMd,
            status: status,
            taskKind: nil,
            scheduledStart: nil,
            scheduledEnd: nil,
            isAllDay: nil
        )
    }

    private func makeDefaults() throws -> (UserDefaults, String) {
        let suiteName = "TaskListViewModelTests-\(UUID())"
        return (try XCTUnwrap(UserDefaults(suiteName: suiteName)), suiteName)
    }
}

@MainActor
private final class LegacyTaskSearch: SearchDataSource {
    private let source: LocalSearchDataSource
    private let oldPageRequested: XCTestExpectation
    private var oldPage: CheckedContinuation<Void, Never>?
    private var released = false

    init(database: AppDatabase, oldPageRequested: XCTestExpectation) {
        self.source = LocalSearchDataSource(database: database)
        self.oldPageRequested = oldPageRequested
    }

    func keywordSearch(queryItems: [URLQueryItem]) async throws -> KeywordSearchResponse {
        if !released, queryItems.contains(.init(name: "offset", value: "50")) {
            await withCheckedContinuation { continuation in
                oldPage = continuation
                oldPageRequested.fulfill()
            }
        }
        let page = try await source.keywordSearch(queryItems: queryItems)
        return KeywordSearchResponse(
            results: page.results, total: page.results.count, limit: page.limit, offset: page.offset
        )
    }

    func completeOldPage() {
        released = true
        oldPage?.resume()
        oldPage = nil
    }

    func exportSearchResults(_ request: SearchExportRequest) async throws -> String {
        try await source.exportSearchResults(request)
    }
}
