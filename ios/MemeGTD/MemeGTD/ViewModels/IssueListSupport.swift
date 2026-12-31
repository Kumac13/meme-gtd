import SwiftUI
import os

private let logger = Logger(subsystem: "name.kumac.MemeGTD", category: "IssueList")

/// 一覧を1回読み込むための条件。
/// 一覧とキーワード検索に同じ `filters` を渡し、検索のときだけ条件が落ちるのを防ぐ。
struct IssueListQuery: Equatable {
    static let pageSize = 20

    /// キーワード検索の語。nil なら一覧を読み込む。
    var searchText: String?
    var filters: [URLQueryItem]
    /// ページに分けず、該当する全件を一度に読み込む。
    var loadsAll = false

    func listItems(offset: Int) -> [URLQueryItem] {
        [
            URLQueryItem(name: "limit", value: String(Self.pageSize)),
            URLQueryItem(name: "offset", value: String(offset)),
        ] + filters
    }

    func searchItems(type: String, offset: Int) -> [URLQueryItem] {
        [URLQueryItem(name: "q", value: searchText), URLQueryItem(name: "types", value: type)] + listItems(offset: offset)
    }
}

struct IssueListPage<Item> {
    let items: [Item]
    let total: Int
    /// 一致箇所の抜粋（Issue ID ごと）。検索のときだけ入る。
    var snippets: [Int: String] = [:]
}

/// 一覧の読み込みの順番と、表示中の行を取得した条件。`IssueListStateProviding` の default implementation だけが書き換える。
/// 画面を開き直すと ViewModel は作り直されるが行は Store に残るので、行と同じ Store が持つ。
@MainActor
final class IssueListLoads {
    /// 先頭からの読み込みを始めるか、画面を開き直すたびに増える。始めたときの値と違えば、その結果はもう古い。
    fileprivate(set) var generation = 0
    fileprivate var task: Task<Bool, Never>?
    fileprivate var isRunning = false
    fileprivate var shownQuery: IssueListQuery?
    /// 最後に一覧を開いた ViewModel。別のものになったら、開き直したと分かる。
    fileprivate weak var viewModel: AnyObject?
}

/// 一覧の読み込み、続きの読み込み、失敗の表示、検索の抜粋、コピーの共通実装。
/// ViewModel は条件（`query`）、取得（`fetchPage`）、保存先への反映だけを持つ。
@MainActor
protocol IssueListStateProviding: ObservableObject {
    associatedtype Item

    var isLoading: Bool { get set }
    var isLoadingMore: Bool { get set }
    /// 先頭からの読み込みの失敗。
    var loadError: String? { get set }
    /// 続きの読み込みの失敗。
    var loadMoreError: String? { get set }
    /// 読み込み以外の操作の失敗。
    var error: String? { get set }
    var searchMatchInfos: [Int: String] { get set }
    var isExporting: Bool { get set }
    var showCopiedFeedback: Bool { get set }
    var dataSources: DataSourceProvider { get }
    var loads: IssueListLoads { get }

    /// いま画面で選んでいる条件。
    var query: IssueListQuery { get }
    var items: [Item] { get }
    var hasMore: Bool { get }
    func fetchPage(_ query: IssueListQuery, offset: Int) async throws -> IssueListPage<Item>
    func setItems(_ items: [Item], total: Int)
    func appendItems(_ items: [Item], total: Int)
}

extension IssueListStateProviding {
    // MARK: - 先頭からの読み込み

    /// 画面が現れたときに、必要なら読み込む。読み込んだら true を返す。
    /// 開き直した画面は条件が初期値に戻るので、前の画面の条件で取得した行は残さない。
    @discardableResult
    func loadIfNeeded() async -> Bool {
        let isReopened = loads.viewModel !== self
        if isReopened {
            loads.viewModel = self
            // 前の画面で始めた続きの読み込みを捨てる。
            loads.generation += 1
        }
        let showsOtherQuery = isReopened && loads.shownQuery != query
        guard items.isEmpty || showsOtherQuery || (isReopened && loads.isRunning) else { return false }
        if showsOtherQuery { clearItems(for: query) }
        await load()
        return true
    }

    /// 条件の変更や同期のあとに読み直す。
    func reload() {
        startLoad(showsProgress: true)
    }

    /// 読み直しが終わるまで待ち、最新の条件で取得できたかを返す。
    @discardableResult
    func load() async -> Bool {
        await finish(startLoad(showsProgress: true))
    }

    /// 引っ張って更新。更新の表示は `issueListRefreshable` が出す。
    func refresh() async -> Bool {
        await finish(startLoad(showsProgress: false))
    }

    /// 前の読み込みを取り消し、遅れて届く結果も捨てられるように世代を進める。
    @discardableResult
    private func startLoad(showsProgress: Bool) -> Task<Bool, Never> {
        loads.task?.cancel()
        loads.generation += 1
        let generation = loads.generation
        let query = query

        isLoadingMore = false
        loadMoreError = nil
        if showsProgress {
            isLoading = true
            loadError = nil
        }
        if query.loadsAll, query != loads.shownQuery {
            // 全件の取得は時間がかかるので、前の条件の行を先に隠す。
            clearItems(for: query)
        }

        loads.isRunning = true
        let task = Task { [weak self] in
            await self?.runLoad(query, generation: generation) ?? false
        }
        loads.task = task
        return task
    }

    private func runLoad(_ query: IssueListQuery, generation: Int) async -> Bool {
        do {
            let page = try await fetchPage(query, offset: 0)
            guard generation == loads.generation else { return false }
            loads.isRunning = false
            isLoading = false
            loadError = nil
            loads.shownQuery = query
            searchMatchInfos = page.snippets
            setItems(page.items, total: page.total)
            return true
        } catch {
            guard generation == loads.generation else { return false }
            loads.isRunning = false
            isLoading = false
            guard !isCancellation(error) else { return false }
            logger.error("load failed (\(String(describing: Self.self))): \(error.localizedDescription)")
            // 前の条件の行を、いまの条件の結果に見せない。
            if query != loads.shownQuery { clearItems(for: query) }
            loadError = error.localizedDescription
            return false
        }
    }

    /// 前の条件の行を消す。このあと足した行（作成したメモなど）は `query` の行として扱う。
    private func clearItems(for query: IssueListQuery) {
        loads.shownQuery = query
        searchMatchInfos = [:]
        setItems([], total: 0)
    }

    /// 呼び出し元が取り消されたら読み込みも取り消す。別の読み込みに置き換わったら、その結果を返す。
    private func finish(_ task: Task<Bool, Never>) async -> Bool {
        await withTaskCancellationHandler {
            _ = await task.value
            return await latestResult()
        } onCancel: {
            task.cancel()
        }
    }

    private func latestResult() async -> Bool {
        while let task = loads.task {
            let succeeded = await task.value
            if task == loads.task { return succeeded }
        }
        return true
    }

    // MARK: - 続きの読み込み

    /// 表示中の行と同じ条件で続きを足す。途中で読み直しが始まったら結果を捨てる。
    @discardableResult
    func loadMore() async -> Bool {
        _ = await latestResult()
        guard hasMore, !isLoadingMore else { return false }
        let generation = loads.generation
        let query = loads.shownQuery ?? query
        isLoadingMore = true
        loadMoreError = nil
        do {
            let page = try await fetchPage(query, offset: items.count)
            guard generation == loads.generation else { return await latestResult() }
            isLoadingMore = false
            searchMatchInfos.merge(page.snippets) { _, new in new }
            appendItems(page.items, total: page.total)
            return true
        } catch {
            guard generation == loads.generation else { return await latestResult() }
            isLoadingMore = false
            guard !isCancellation(error) else { return false }
            logger.error("loadMore failed (\(String(describing: Self.self))): \(error.localizedDescription)")
            loadMoreError = error.localizedDescription
            return false
        }
    }

    /// 通信の取り消しは `URLError` を包んだエラーで届くこともあるので、Task の状態も見る。
    private func isCancellation(_ error: Error) -> Bool {
        Task.isCancelled || error is CancellationError
    }

    // MARK: - キーワード検索

    func searchPage(
        _ query: IssueListQuery,
        type: String,
        offset: Int,
        isBodyVisible: Bool = false,
        convert: (KeywordSearchResultItem) -> Item
    ) async throws -> IssueListPage<Item> {
        let response = try await dataSources.search.keywordSearch(
            queryItems: query.searchItems(type: type, offset: offset)
        )
        var snippets: [Int: String] = [:]
        for item in response.results {
            snippets[item.id] = item.matchSnippet(searchQuery: query.searchText ?? "", isBodyVisible: isBodyVisible)
        }
        return IssueListPage(items: response.results.map(convert), total: response.total, snippets: snippets)
    }

    // MARK: - コピー

    func performSearchExport(_ request: SearchExportRequest) async {
        isExporting = true
        defer { isExporting = false }
        do {
            UIPasteboard.general.string = try await dataSources.search.exportSearchResults(request)
            HapticManager.notification(.success)
            showCopiedFeedback = true
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                showCopiedFeedback = false
            }
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
        }
    }
}
