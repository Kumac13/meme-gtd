import Combine
import os
import SwiftUI

private let logger = Logger(subsystem: "name.kumac.MemeGTD", category: "TaskList")

@MainActor
class TaskListViewModel: ObservableObject, @MainActor IssueListFiltering {
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var loadError: String?
    @Published var loadMoreError: String?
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

    @Published var store: TaskStore? { didSet { if let store { loads = store.loads } } }

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `store`).
    var dataSources = DataSourceProvider()

    private(set) var loads = IssueListLoads()
    let exportType = "tasks"

    // MARK: - Query

    var query: IssueListQuery {
        var filters = sharedFilterItems
        if let status = statusFilter.apiValue {
            filters.append(URLQueryItem(name: "status", value: status))
        }
        if let from = scheduledFrom {
            filters.append(URLQueryItem(name: "scheduledFrom", value: DateFilterHelpers.queryValue(from)))
        }
        if let to = scheduledTo {
            filters.append(URLQueryItem(name: "scheduledTo", value: DateFilterHelpers.queryValue(to)))
        }
        return IssueListQuery(searchText: searchQuery.isEmpty ? nil : searchQuery, filters: filters)
    }

    func setStatusFilter(_ status: TaskStatusFilter) {
        statusFilter = status
        reload()
    }

    func setDateFilter(from: Date?, to: Date?) {
        scheduledFrom = from
        scheduledTo = to
        reload()
    }

    // MARK: - Load

    var items: [TaskItem] { store?.tasks ?? [] }
    var hasMore: Bool { store?.hasMore ?? false }

    func fetchPage(_ query: IssueListQuery, offset: Int) async throws -> IssueListPage<TaskItem> {
        if query.searchText != nil {
            return try await searchPage(query, type: "task", offset: offset) { $0.toTaskItem() }
        }
        let response = try await dataSources.tasks.listTasks(queryItems: query.listItems(offset: offset))
        return IssueListPage(items: response.data, total: response.total)
    }

    func setItems(_ items: [TaskItem], total: Int) {
        refreshTaskHierarchy()
        store?.setItems(items, total: total)
    }

    func appendItems(_ items: [TaskItem], total: Int) {
        store?.appendItems(items, total: total)
    }

    // MARK: - Copy

    var exportFilters: SearchExportFilters {
        var filters = sharedExportFilters
        filters.dateFrom = scheduledFrom.map(DateFilterHelpers.queryValue)
        filters.dateTo = scheduledTo.map(DateFilterHelpers.queryValue)
        filters.status = statusFilter.apiValue
        return filters
    }
}
