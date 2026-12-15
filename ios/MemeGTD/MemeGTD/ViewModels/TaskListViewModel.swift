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

    private struct TaskRelationship: Hashable, Sendable {
        let parentID: Int
        let childID: Int
        let createdAt: String
    }

    @Published private var relationships: [Int: [TaskRelationship]] = [:]
    @Published private(set) var hierarchyGeneration = 0
    @Published private var expandedTaskIDs: Set<Int> = []

    struct HierarchyRequest: Hashable {
        let status: TaskStatusFilter
        let generation: Int
        let taskIDs: [Int]
    }

    func hierarchyRequest(for tasks: [TaskItem]) -> HierarchyRequest {
        HierarchyRequest(status: statusFilter, generation: hierarchyGeneration,
                         taskIDs: tasks.map(\.id))
    }

    func hierarchyRows(for tasks: [TaskItem]) -> [TaskHierarchyRow] {
        let search = IssueSearchQuery(searchQuery)
        return TaskHierarchy.rows(
            tasks, parentIDs: hierarchyParentIDs,
            collapsedIDs: Set(tasks.map(\.id)).subtracting(expandedTaskIDs), exactID: search.id
        )
    }

    private var hierarchyParentIDs: [Int: [Int]] {
        let links = Set(relationships.values.joined()).sorted {
            ($0.createdAt, $0.parentID) < ($1.createdAt, $1.parentID)
        }
        return Dictionary(grouping: links, by: \.childID).mapValues { $0.map(\.parentID) }
    }

    func toggleTaskTree(_ id: Int) {
        if expandedTaskIDs.remove(id) == nil { expandedTaskIDs.insert(id) }
    }

    func refreshTaskHierarchy() {
        relationships = [:]
        hierarchyGeneration += 1
    }

    func loadTaskHierarchy(_ request: HierarchyRequest) async {
        guard let store, request == hierarchyRequest(for: store.tasks) else { return }
        let loadedIDs = Set(request.taskIDs)
        var loadedLinks = relationships.filter { loadedIDs.contains($0.key) }
        let ids = request.taskIDs.filter { loadedLinks[$0] == nil }
        guard !ids.isEmpty else { return }
        // 一覧を先に表示し、リンク取得の同時リクエストを6件に抑える。
        for start in stride(from: 0, to: ids.count, by: 6) {
            guard !Task.isCancelled else { return }
            await withTaskGroup(of: (Int, [TaskRelationship]?).self) { group in
                for id in ids[start..<min(start + 6, ids.count)] {
                    group.addTask { await (id, self.loadTaskRelationships(for: id)) }
                }
                for await (id, links) in group { loadedLinks[id] = links }
            }
        }
        guard !Task.isCancelled, request == hierarchyRequest(for: store.tasks) else { return }
        relationships = loadedLinks
    }

    private func loadTaskRelationships(for id: Int) async -> [TaskRelationship]? {
        do {
            let links = try await dataSources.issueRelations.listLinks(issueId: id)
            return links.compactMap { link in
                guard link.targetIssue.type == "task" else { return nil }
                switch link.typeFromCurrentIssue {
                case .child:
                    return TaskRelationship(parentID: link.targetIssue.id, childID: id, createdAt: link.createdAt)
                case .parent:
                    return TaskRelationship(parentID: id, childID: link.targetIssue.id, createdAt: link.createdAt)
                default:
                    return nil
                }
            }
        } catch {
            logger.debug("Task hierarchy links unavailable: \(error.localizedDescription)")
            return nil
        }
    }

    var store: TaskStore?

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `store`).
    var dataSources = DataSourceProvider()

    private let pageSize = 20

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
            URLQueryItem(name: "limit", value: String(pageSize)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let apiValue = statusFilter.apiValue {
            items.append(URLQueryItem(name: "status", value: apiValue))
        }
        if !labelFilters.isEmpty {
            items.append(URLQueryItem(name: "label", value: labelFilters.joined(separator: ",")))
        }
        if !projectFilters.isEmpty || includeNoProject {
            var parts: [String] = []
            if includeNoProject { parts.append("none") }
            parts.append(contentsOf: projectFilters.map(String.init))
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
            URLQueryItem(name: "limit", value: String(pageSize)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let apiValue = statusFilter.apiValue {
            items.append(URLQueryItem(name: "status", value: apiValue))
        }
        if !labelFilters.isEmpty {
            items.append(URLQueryItem(name: "label", value: labelFilters.joined(separator: ",")))
        }
        if bookmarkFilter {
            items.append(URLQueryItem(name: "bookmarked", value: "true"))
        }
        return items
    }

    // MARK: - Load

    // MARK: - Keyword search helpers

    private func fetchKeywordSearch(offset: Int) async throws -> TaskListResponse {
        let response: KeywordSearchResponse = try await dataSources.search.keywordSearch(
            queryItems: buildSearchQueryItems(offset: offset)
        )
        var infos: [Int: String] = [:]
        for item in response.results {
            if let snippet = item.matchSnippet(searchQuery: searchQuery) {
                infos[item.id] = snippet
            }
        }
        searchMatchInfos = infos
        let tasks = response.results.map { $0.toTaskItem() }
        return TaskListResponse(data: tasks, total: response.total, limit: response.limit, offset: response.offset)
    }

    // MARK: - Load

    func loadTasks() async {
        logger.info("loadTasks called")
        isLoading = true
        error = nil

        do {
            let response: TaskListResponse
            if isSearching {
                response = try await fetchKeywordSearch(offset: 0)
            } else {
                searchMatchInfos = [:]
                response = try await dataSources.tasks.listTasks(
                    queryItems: buildListQueryItems(offset: 0)
                )
            }
            applyTasks(response)
            logger.info("loadTasks done: count=\(response.data.count), total=\(response.total)")
        } catch {
            self.error = error.localizedDescription
            logger.error("loadTasks error: \(error.localizedDescription)")
        }

        isLoading = false
    }

    // MARK: - Fetch without UI update (for pull-to-refresh)

    func fetchTasks() async -> TaskListResponse? {
        do {
            if isSearching {
                return try await fetchKeywordSearch(offset: 0)
            }
            return try await dataSources.tasks.listTasks(
                queryItems: buildListQueryItems(offset: 0)
            )
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func fetchOlderTasks() async -> TaskListResponse? {
        guard let store, store.hasMore, !isLoadingMore else { return nil }
        do {
            if isSearching {
                return try await fetchKeywordSearch(offset: store.tasks.count)
            }
            return try await dataSources.tasks.listTasks(
                queryItems: buildListQueryItems(offset: store.tasks.count)
            )
        } catch is CancellationError {
            return nil
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func applyTasks(_ response: TaskListResponse) {
        refreshTaskHierarchy()
        store?.setItems(response.data, total: response.total)
    }

    func applyOlderTasks(_ response: TaskListResponse) {
        store?.appendItems(response.data, total: response.total)
    }

    func loadOlderTasks() async {
        guard let store else { return }
        logger.info("loadOlderTasks: hasMore=\(store.hasMore), isLoadingMore=\(self.isLoadingMore), count=\(store.tasks.count), total=\(store.total)")
        guard store.hasMore else {
            logger.info("loadOlderTasks skipped")
            return
        }
        await performLoadMore {
            let response: TaskListResponse
            if isSearching {
                response = try await fetchKeywordSearch(offset: store.tasks.count)
            } else {
                response = try await dataSources.tasks.listTasks(
                    queryItems: buildListQueryItems(offset: store.tasks.count)
                )
            }
            store.appendItems(response.data, total: response.total)
            logger.info("loadOlderTasks done: count=\(store.tasks.count), total=\(store.total)")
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
