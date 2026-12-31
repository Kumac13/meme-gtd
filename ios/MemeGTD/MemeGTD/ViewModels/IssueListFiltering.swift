import Foundation
import os

private let logger = Logger(subsystem: "name.kumac.MemeGTD", category: "IssueList")

/// Label・Project・Bookmark で絞り込め、結果をコピーできる一覧（Memo / Task / Article）の共通実装。
@MainActor
protocol IssueListFiltering: IssueListStateProviding where Item: Identifiable, Item.ID == Int {
    var searchQuery: String { get set }
    var labelFilters: Set<String> { get set }
    var projectFilters: Set<Int> { get set }
    var includeNoProject: Bool { get set }
    var bookmarkFilter: Bool { get set }
    var allLabels: [IssueLabel] { get set }
    var allProjects: [Project] { get set }

    /// 絞り込みに使う Label 名。検索欄でも指定できる一覧は、その分を足す。
    var activeLabels: [String] { get }
    /// `POST /api/search/export` の type。
    var exportType: String { get }
    /// コピーに添える条件。共通の条件に、一覧固有の条件を足す。
    var exportFilters: SearchExportFilters { get }
}

extension IssueListFiltering {
    var activeLabels: [String] { labelFilters.sorted() }
    var exportFilters: SearchExportFilters { sharedExportFilters }

    /// 一覧 API とキーワード検索 API に共通の条件。
    var sharedFilterItems: [URLQueryItem] {
        var items: [URLQueryItem] = []
        if !activeLabels.isEmpty {
            items.append(URLQueryItem(name: "label", value: activeLabels.joined(separator: ",")))
        }
        let projects = (includeNoProject ? ["none"] : []) + projectFilters.sorted().map(String.init)
        if !projects.isEmpty {
            items.append(URLQueryItem(name: "projectId", value: projects.joined(separator: ",")))
        }
        if bookmarkFilter {
            items.append(URLQueryItem(name: "bookmarked", value: "true"))
        }
        return items
    }

    /// 検索か絞り込みをしているか。Task の status は常に選ばれているので数えない。
    var hasActiveFilters: Bool {
        query.searchText != nil || query.filters.contains { $0.name != "status" }
    }

    // MARK: - 条件の変更

    func search() {
        reload()
    }

    func setLabelFilters(_ labels: Set<String>) {
        labelFilters = labels
        reload()
    }

    func setProjectFilters(_ projectIds: Set<Int>, includeNone: Bool) {
        projectFilters = projectIds
        includeNoProject = includeNone
        reload()
    }

    func toggleBookmarkFilter() {
        bookmarkFilter.toggle()
        reload()
    }

    // MARK: - 選択肢

    /// 選択シートの Label と Project を取得する。失敗したら前の選択肢を残す。
    func loadFilterOptions() async {
        async let labels = dataSources.labels.listLabels()
        async let projects = dataSources.projects.listProjects()
        do { allLabels = try await labels } catch {
            logger.error("loading labels failed: \(error.localizedDescription)")
        }
        do { allProjects = try await projects } catch {
            logger.error("loading projects failed: \(error.localizedDescription)")
        }
    }

    // MARK: - コピー

    var sharedExportFilters: SearchExportFilters {
        SearchExportFilters(
            query: query.searchText,
            labels: activeLabels.isEmpty ? nil : activeLabels,
            bookmarked: bookmarkFilter ? true : nil,
            projectIds: projectFilters.isEmpty ? nil : projectFilters.sorted(),
            includeNoProject: includeNoProject ? true : nil
        )
    }

    /// 読み込み済みの行と条件を `POST /api/search/export` に送り、返った JSON をコピーする。
    /// サーバーは activity log に `search.exported` を残す。
    func exportAndCopy(includeComments: Bool) async {
        guard !items.isEmpty else { return }
        let matchedComments = Dictionary(uniqueKeysWithValues: searchMatchInfos.map { (String($0.key), $0.value) })
        await performSearchExport(SearchExportRequest(
            type: exportType,
            filters: exportFilters,
            itemIds: items.map(\.id),
            matchedComments: matchedComments.isEmpty ? nil : matchedComments,
            includeComments: includeComments
        ))
    }
}
