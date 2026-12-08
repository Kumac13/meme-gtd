import Combine
import os
import SwiftUI

private let logger = Logger(subsystem: "name.kumac.MemeGTD", category: "TaskList")

@MainActor
class TaskListViewModel: ObservableObject, IssueListStateProviding {
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var error: String?

    // Filters
    @Published var statusFilter: TaskStatusFilter = .next
    @Published var labelFilters: Set<String> = []
    @Published var projectFilters: Set<Int> = []
    @Published var includeNoProject: Bool = false
    @Published var bookmarkFilter: Bool = false
    @Published var searchQuery: String = ""
    @Published var scheduledFrom: Date?
    @Published var scheduledTo: Date?

    // Labels for picker
    @Published var allLabels: [IssueLabel] = []

    // Projects for picker
    @Published var allProjects: [Project] = []

    @Published var searchMatchInfos: [Int: String] = [:]
    @Published var isExporting: Bool = false
    @Published var showCopiedFeedback: Bool = false

    // Search match info (issueId -> match label + snippet)

    var store: TaskStore?

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `store`).
    var dataSources = DataSourceProvider()

    enum PageSize: Int, CaseIterable {
        case fifty = 50
        case hundred = 100
    }

    @Published private(set) var pageSize: PageSize

    private static let pageSizeKey = "taskListPageSize"
    private let defaults: UserDefaults
    private var loadGeneration = 0
    private var loadedQuery: [URLQueryItem]?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pageSize = PageSize(rawValue: defaults.integer(forKey: Self.pageSizeKey)) ?? .fifty
    }

    func setPageSize(_ size: PageSize) async {
        guard pageSize != size else { return }
        pageSize = size
        defaults.set(size.rawValue, forKey: Self.pageSizeKey)
        store?.setItems([], total: 0)
        searchMatchInfos = [:]
        await loadTasks()
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    // MARK: - Query building

    /// Whether the current request should use a search API
    var isSearching: Bool { !searchQuery.isEmpty }

    private func buildListQueryItems(offset: Int) -> [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(pageSize.rawValue)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let apiValue = statusFilter.apiValue {
            items.append(URLQueryItem(name: "status", value: apiValue))
        }
        if !labelFilters.isEmpty {
            items.append(URLQueryItem(name: "label", value: labelFilters.sorted().joined(separator: ",")))
        }
        if !projectFilters.isEmpty || includeNoProject {
            var parts: [String] = []
            if includeNoProject { parts.append("none") }
            parts.append(contentsOf: projectFilters.sorted().map(String.init))
            items.append(URLQueryItem(name: "projectId", value: parts.joined(separator: ",")))
        }
        if bookmarkFilter {
            items.append(URLQueryItem(name: "bookmarked", value: "true"))
        }
        if let from = scheduledFrom {
            items.append(URLQueryItem(name: "scheduledFrom", value: Self.dateFormatter.string(from: from)))
        }
        if let to = scheduledTo {
            items.append(URLQueryItem(name: "scheduledTo", value: Self.dateFormatter.string(from: to)))
        }
        return items
    }

    private func buildSearchQueryItems(offset: Int) -> [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "q", value: searchQuery),
            URLQueryItem(name: "types", value: "task"),
            URLQueryItem(name: "limit", value: String(pageSize.rawValue)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let apiValue = statusFilter.apiValue {
            items.append(URLQueryItem(name: "status", value: apiValue))
        }
        if !labelFilters.isEmpty {
            items.append(URLQueryItem(name: "label", value: labelFilters.sorted().joined(separator: ",")))
        }
        if bookmarkFilter {
            items.append(URLQueryItem(name: "bookmarked", value: "true"))
        }
        return items
    }

    // MARK: - Load

    private func queryItems(offset: Int) -> [URLQueryItem] {
        isSearching ? buildSearchQueryItems(offset: offset) : buildListQueryItems(offset: offset)
    }

    private func fetchPage(
        query: [URLQueryItem], search: String
    ) async throws -> (response: TaskListResponse, matches: [Int: String]) {
        guard !search.isEmpty else {
            return (try await dataSources.tasks.listTasks(queryItems: query), [:])
        }

        let result = try await dataSources.search.keywordSearch(queryItems: query)
        var matches: [Int: String] = [:]
        for item in result.results {
            matches[item.id] = item.matchSnippet(searchQuery: search)
        }
        // 旧サーバーはページ内の件数を返す。区別できない満杯ページでは次のページを確認する。
        let total: Int
        if result.total == result.results.count {
            let hasPotentialNextPage = result.results.count == result.limit
            total = result.offset + result.results.count + (hasPotentialNextPage ? 1 : 0)
        } else {
            total = result.total
        }
        let response = TaskListResponse(
            data: result.results.map { $0.toTaskItem() },
            total: total,
            limit: result.limit,
            offset: result.offset
        )
        return (response, matches)
    }

    func loadTasks(ifNeeded: Bool = false) async {
        let query = queryItems(offset: 0)
        if ifNeeded, let store, !store.tasks.isEmpty, loadedQuery == query { return }
        loadGeneration += 1
        let generation = loadGeneration
        let search = searchQuery
        isLoading = true
        isLoadingMore = false
        error = nil
        defer {
            if generation == loadGeneration { isLoading = false }
        }

        do {
            let (response, matches) = try await fetchPage(query: query, search: search)
            guard generation == loadGeneration, query == queryItems(offset: 0), !Task.isCancelled else { return }
            loadedQuery = query
            searchMatchInfos = matches
            store?.setItems(response.data, total: response.total)
            logger.info("loadTasks done: count=\(response.data.count), total=\(response.total)")
        } catch is CancellationError {
            return
        } catch {
            guard generation == loadGeneration, query == queryItems(offset: 0) else { return }
            self.error = error.localizedDescription
            logger.error("loadTasks error: \(error.localizedDescription)")
        }
    }

    func loadOlderTasks() async {
        let firstPageQuery = queryItems(offset: 0)
        guard let store, store.hasMore, !isLoading, loadedQuery == firstPageQuery else { return }
        let generation = loadGeneration
        let offset = store.tasks.count
        let query = queryItems(offset: offset)
        let search = searchQuery
        await performLoadMore(isCurrent: { generation == self.loadGeneration }) {
            do {
                let (response, matches) = try await fetchPage(query: query, search: search)
                guard generation == loadGeneration, firstPageQuery == queryItems(offset: 0),
                      offset == store.tasks.count, !Task.isCancelled else { return }
                searchMatchInfos.merge(matches) { _, latest in latest }
                store.appendItems(response.data, total: response.total)
            } catch {
                guard firstPageQuery == queryItems(offset: 0) else { return }
                throw error
            }
        }
    }

    // MARK: - Load labels for filter picker

    func loadLabels() async {
        do {
            allLabels = try await dataSources.labels.listLabels()
        } catch {
            logger.error("loadLabels error: \(error.localizedDescription)")
        }
    }

    // MARK: - Load projects for filter picker

    func loadProjects() async {
        do {
            allProjects = try await dataSources.projects.listProjects()
        } catch {
            logger.error("loadProjects error: \(error.localizedDescription)")
        }
    }

    // MARK: - Filter actions

    func setStatusFilter(_ status: TaskStatusFilter) {
        statusFilter = status
        Task { await loadTasks() }
    }

    func setLabelFilters(_ labels: Set<String>) {
        labelFilters = labels
        Task { await loadTasks() }
    }

    func setProjectFilters(_ projectIds: Set<Int>, includeNone: Bool) {
        projectFilters = projectIds
        includeNoProject = includeNone
        Task { await loadTasks() }
    }

    func toggleBookmarkFilter() {
        bookmarkFilter.toggle()
        Task { await loadTasks() }
    }

    func setDateFilter(from: Date?, to: Date?) {
        scheduledFrom = from
        scheduledTo = to
        Task { await loadTasks() }
    }

    func clearDateFilter() {
        scheduledFrom = nil
        scheduledTo = nil
        Task { await loadTasks() }
    }

    func search() {
        Task { await loadTasks() }
    }

    // MARK: - Copy / export search results

    /// Calls `POST /api/search/export` with the currently loaded task IDs and
    /// filter snapshot, then writes the server's JSON response to the
    /// pasteboard. Also records a `search.exported` entry in activity_log.
    func exportAndCopy(includeComments: Bool) async {
        guard let store, !store.tasks.isEmpty else { return }
        let filters = SearchExportFilters(
            query: searchQuery.isEmpty ? nil : searchQuery,
            labels: labelFilters.isEmpty ? nil : Array(labelFilters),
            dateFrom: scheduledFrom.map { Self.dateFormatter.string(from: $0) },
            dateTo: scheduledTo.map { Self.dateFormatter.string(from: $0) },
            bookmarked: bookmarkFilter ? true : nil,
            projectIds: projectFilters.isEmpty ? nil : Array(projectFilters),
            includeNoProject: includeNoProject ? true : nil,
            status: statusFilter.apiValue
        )

        let matchedComments: [String: String]? = searchMatchInfos.isEmpty
            ? nil
            : Dictionary(
                uniqueKeysWithValues: searchMatchInfos.map { (String($0.key), $0.value) }
            )

        let request = SearchExportRequest(
            type: "tasks",
            filters: filters,
            itemIds: store.tasks.map { $0.id },
            matchedComments: matchedComments,
            includeComments: includeComments
        )

        await performSearchExport(request)
    }
}
