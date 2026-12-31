import Combine
import SwiftUI

@MainActor
class MemoListViewModel: ObservableObject, @MainActor IssueListFiltering {
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var loadError: String?
    @Published var loadMoreError: String?
    @Published var error: String?
    @Published var newMemoBody: String = ""
    @Published var isCreating: Bool = false
    @Published var searchQuery: String = ""
    @Published var bookmarkFilter: Bool = false
    @Published var labelFilters: Set<String> = []
    @Published var createdFrom: Date?
    @Published var createdTo: Date?
    @Published var projectFilters: Set<Int> = []
    @Published var includeNoProject: Bool = false
    @Published var allLabels: [IssueLabel] = []
    @Published var allProjects: [Project] = []

    @Published var searchMatchInfos: [Int: String] = [:]
    @Published var isExporting: Bool = false
    @Published var showCopiedFeedback: Bool = false

    struct ReferenceSource: Hashable {
        let memoID: Int
        let body: String

        init(_ memo: Memo) {
            memoID = memo.id
            body = memo.bodyMd
        }

        var hasReference: Bool {
            body.range(of: #"\[#([0-9]+)\]\(/(?:memos|tasks|articles)/\1\)"#, options: .regularExpression) != nil
        }
    }

    struct ReferenceLoad: Equatable {
        let revision: Int
        let memos: [Memo]
    }

    @Published private(set) var referenceTitles: [ReferenceSource: IssueReferenceTitles] = [:]
    @Published private(set) var referenceRevision = 0
    private var loadedReferenceRevision: Int?

    @Published var store: MemoStore? { didSet { if let store { loads = store.loads } } }

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `store`).
    var dataSources = DataSourceProvider()

    private(set) var loads = IssueListLoads()
    let exportType = "memos"

    /// Reload hook for Offline Sync: when a sync run changed data (push or
    /// pull), flag the store so MemoListView reloads through the usual
    /// `needsReload` path. Runs that change nothing post no notification, so
    /// the reload -> read -> sync chain terminates.
    private var syncObserver: (any NSObjectProtocol)?

    init() {
        syncObserver = NotificationCenter.default.addObserver(
            forName: .syncEngineDidChangeData,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor [weak self] in
                self?.store?.needsReload = true
            }
        }
    }

    deinit {
        if let syncObserver {
            NotificationCenter.default.removeObserver(syncObserver)
        }
    }

    func loadReferenceTitles(_ request: ReferenceLoad, using relations: IssueRelationsDataSource) async {
        if loadedReferenceRevision != request.revision {
            loadedReferenceRevision = request.revision
            referenceTitles = [:]
        }

        let sources = request.memos.map(ReferenceSource.init).filter(\.hasReference)
        let visible = Set(sources)
        referenceTitles = referenceTitles.filter { visible.contains($0.key) }
        let missing = sources.filter { referenceTitles[$0] == nil }
        let batchSize = 6

        for start in stride(from: 0, to: missing.count, by: batchSize) {
            guard !Task.isCancelled else { return }
            let batch = missing[start..<min(start + batchSize, missing.count)]
            await withTaskGroup(of: (ReferenceSource, [IssueLink]?).self) { group in
                for source in batch {
                    group.addTask { @MainActor in
                        let links = try? await relations.listLinks(issueId: source.memoID)
                        return (source, links)
                    }
                }
                for await (source, links) in group {
                    guard !Task.isCancelled,
                          loadedReferenceRevision == request.revision,
                          let links else { continue }
                    referenceTitles[source] = IssueReferenceTitles(links: links)
                }
            }
        }
    }

    // MARK: - Query parsing (matches Web UI queryParser.ts)

    private struct ParsedQuery {
        var labels: [String] = []
        var freeText: String = ""
    }

    private func parseSearchQuery(_ query: String) -> ParsedQuery {
        var result = ParsedQuery()
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return result }

        var freeTextParts: [String] = []

        for token in trimmed.components(separatedBy: .whitespaces) {
            let lower = token.lowercased()
            if lower.hasPrefix("label:") {
                let value = String(token.dropFirst(6))
                let labels = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                result.labels.append(contentsOf: labels)
            } else if !token.isEmpty {
                freeTextParts.append(token)
            }
        }

        result.freeText = freeTextParts.joined(separator: " ")
        return result
    }

    var searchedIssueID: Int? {
        IssueSearchQuery(parseSearchQuery(searchQuery).freeText).id
    }

    /// Whether a schedule (created date range) filter is active. Search ignores
    /// the date filter (see `query`), so this is false while searching.
    var isDateFiltered: Bool { query.loadsAll }

    /// 検索欄の `label:` も Label の条件に足す。
    var activeLabels: [String] {
        labelFilters.sorted() + parseSearchQuery(searchQuery).labels
    }

    // MARK: - Query

    var query: IssueListQuery {
        let text = parseSearchQuery(searchQuery).freeText
        // 検索中は日付で絞らない（意図した仕様）。ほかの条件は一覧と同じものを送る。
        guard text.isEmpty else { return IssueListQuery(searchText: text, filters: sharedFilterItems) }

        var filters = sharedFilterItems
        if let from = createdFrom {
            filters.append(URLQueryItem(name: "createdFrom", value: DateFilterHelpers.queryValue(from)))
        }
        if let to = createdTo {
            filters.append(URLQueryItem(name: "createdTo", value: DateFilterHelpers.queryValue(to)))
        }
        guard createdFrom != nil || createdTo != nil else { return IssueListQuery(filters: filters) }
        // Schedule の表示は古い順に全件を並べるので、昇順で全件を取得する。
        filters.append(URLQueryItem(name: "order", value: "asc"))
        return IssueListQuery(filters: filters, loadsAll: true)
    }

    // MARK: - Load

    var items: [Memo] { store?.memos ?? [] }
    var hasMore: Bool { store?.hasMore ?? false }

    func fetchPage(_ query: IssueListQuery, offset: Int) async throws -> IssueListPage<Memo> {
        if query.searchText != nil {
            return try await searchPage(query, type: "memo", offset: offset, isBodyVisible: true) { $0.toMemo() }
        }
        if query.loadsAll {
            let memos = try await dataSources.memos.listAllMemos(filters: query.filters)
            return IssueListPage(items: memos, total: memos.count)
        }
        let response = try await dataSources.memos.listMemos(queryItems: query.listItems(offset: offset))
        return IssueListPage(items: response.data, total: response.total)
    }

    func setItems(_ items: [Memo], total: Int) {
        store?.setItems(items, total: total)
        referenceRevision += 1
    }

    func appendItems(_ items: [Memo], total: Int) {
        store?.appendItems(items, total: total)
    }

    /// 引っ張って更新。古いメモが残っていれば続きを足し、なければ読み直す。
    func refreshTimeline() async -> Bool {
        guard hasMore else { return await refresh() }
        let generation = loads.generation
        let succeeded = await loadMore()
        // 同期が一覧を読み直して続きを捨てたら、読み直した一覧の続きを足す。
        guard succeeded, generation != loads.generation, hasMore else { return succeeded }
        return await loadMore()
    }

    @discardableResult
    func createMemo() async -> Bool {
        let body = newMemoBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }

        isCreating = true
        defer { isCreating = false }

        do {
            let request = CreateMemoRequest(projectIds: Array(projectFilters), bodyMd: body)
            let memo: Memo = try await dataSources.memos.createMemo(request)
            store?.insertItem(memo, at: 0)

            newMemoBody = ""
            HapticManager.notification(.success)
            return true
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
            return false
        }
    }

    func deleteMemo(_ id: Int) async {
        do {
            try await dataSources.memos.deleteMemo(id: id)
            store?.removeItem(id)
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Filter actions

    func setDateFilter(from: Date?, to: Date?) {
        guard from != createdFrom || to != createdTo else { return }
        createdFrom = from
        createdTo = to
        reload()
    }

    // MARK: - Copy

    var exportFilters: SearchExportFilters {
        var filters = sharedExportFilters
        filters.dateFrom = createdFrom.map(DateFilterHelpers.queryValue)
        filters.dateTo = createdTo.map(DateFilterHelpers.queryValue)
        return filters
    }
}
