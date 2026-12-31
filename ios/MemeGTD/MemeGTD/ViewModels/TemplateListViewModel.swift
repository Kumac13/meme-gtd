import Combine
import SwiftUI

/// Target filter for the templates list (issues.template_target).
enum TemplateTargetFilter: String, CaseIterable {
    case all
    case task
    case article

    var displayLabel: String {
        switch self {
        case .all: return "All"
        case .task: return "Task"
        case .article: return "Article"
        }
    }
}

@MainActor
class TemplateListViewModel: ObservableObject, IssueListStateProviding {
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var loadError: String?
    @Published var loadMoreError: String?
    @Published var error: String?

    // Search (server-side ?search= on /api/templates)
    @Published var searchQuery: String = ""
    @Published var searchMatchInfos: [Int: String] = [:]
    @Published var isExporting: Bool = false
    @Published var showCopiedFeedback: Bool = false
    // Target filter (?target=)
    @Published var targetFilter: TemplateTargetFilter = .all

    @Published var store: TemplateStore? { didSet { if let store { loads = store.loads } } }

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `store`).
    var dataSources = DataSourceProvider()

    private(set) var loads = IssueListLoads()

    // MARK: - Query

    /// Template はキーワード検索の対象外なので、検索語も一覧 API の条件として送る。
    var query: IssueListQuery {
        var filters: [URLQueryItem] = []
        if !searchQuery.isEmpty { filters.append(URLQueryItem(name: "search", value: searchQuery)) }
        if targetFilter != .all { filters.append(URLQueryItem(name: "target", value: targetFilter.rawValue)) }
        return IssueListQuery(filters: filters)
    }

    func setTargetFilter(_ filter: TemplateTargetFilter) {
        targetFilter = filter
        reload()
    }

    // MARK: - Load

    var items: [Template] { store?.templates ?? [] }
    var hasMore: Bool { store?.hasMore ?? false }

    func fetchPage(_ query: IssueListQuery, offset: Int) async throws -> IssueListPage<Template> {
        let response = try await dataSources.templates.listTemplates(queryItems: query.listItems(offset: offset))
        return IssueListPage(items: response.data, total: response.total)
    }

    func setItems(_ items: [Template], total: Int) {
        store?.setItems(items, total: total)
    }

    func appendItems(_ items: [Template], total: Int) {
        store?.appendItems(items, total: total)
    }
}
