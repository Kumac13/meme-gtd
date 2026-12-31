import Combine
import SwiftUI

@MainActor
class ArticleListViewModel: ObservableObject, @MainActor IssueListFiltering {
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var loadError: String?
    @Published var loadMoreError: String?
    @Published var error: String?

    // Search
    @Published var searchQuery: String = ""
    @Published var originFilter: String = "all"
    @Published var labelFilters: Set<String> = []
    @Published var projectFilters: Set<Int> = []
    @Published var includeNoProject = false
    @Published var bookmarkFilter = false
    @Published var allLabels: [IssueLabel] = []
    @Published var allProjects: [Project] = []

    @Published var searchMatchInfos: [Int: String] = [:]
    @Published var isExporting: Bool = false
    @Published var showCopiedFeedback: Bool = false

    @Published var store: ArticleStore? { didSet { if let store { loads = store.loads } } }

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `store`).
    var dataSources = DataSourceProvider()
    private(set) var loads = IssueListLoads()
    let exportType = "articles"

    // MARK: - Query

    var query: IssueListQuery {
        var filters = sharedFilterItems
        if originFilter != "all" { filters.append(URLQueryItem(name: "origin", value: originFilter)) }
        return IssueListQuery(searchText: searchQuery.isEmpty ? nil : searchQuery, filters: filters)
    }

    func setOriginFilter(_ origin: String) {
        originFilter = origin
        reload()
    }

    // MARK: - Load

    var items: [Article] { store?.articles ?? [] }
    var hasMore: Bool { store?.hasMore ?? false }

    func fetchPage(_ query: IssueListQuery, offset: Int) async throws -> IssueListPage<Article> {
        if query.searchText != nil {
            return try await searchPage(query, type: "article", offset: offset) { $0.toArticle() }
        }
        let response = try await dataSources.articles.listArticles(queryItems: query.listItems(offset: offset))
        return IssueListPage(items: response.data, total: response.total)
    }

    func setItems(_ items: [Article], total: Int) {
        store?.setItems(items, total: total)
    }

    func appendItems(_ items: [Article], total: Int) {
        store?.appendItems(items, total: total)
    }
}
