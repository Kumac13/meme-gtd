import Combine
import SwiftUI

struct ArticleListView: View {
    @State private var pendingThreads: Set<Int> = []
    @Binding var isSearching: Bool
    @ObservedObject var creation: CreationPresentationCoordinator<IssueCreationDefaults>
    let onMenuTap: () -> Void
    @Binding var navigationPath: NavigationPath

    @EnvironmentObject var articleStore: ArticleStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel = ArticleListViewModel()
    @State private var showCopyDialog: Bool = false

    var body: some View {
        StandardIssueList(
            viewModel: viewModel,
            items: articleStore.articles,
            onSelect: { article in
                navigationPath.append(
                    ArticleRoute(articleId: article.id, initialTitle: article.title)
                )
            }
        ) { article in
            ArticleCell(
                article: article,
                pending: pendingThreads.contains(article.id),
                snippet: viewModel.searchMatchInfos[article.id],
                searchQuery: viewModel.searchQuery.isEmpty ? nil : viewModel.searchQuery
            )
        }
        .contentMargins(.bottom, IssueListSwitcher.height, for: .scrollContent)
        .issueListRefreshable(scheduler: dataSources.syncScheduler, action: viewModel.refresh)
        .safeAreaInset(edge: .top) {
            VStack(spacing: 0) {
                IssueListFilterBar {
                    IssueChoiceFilterPill(
                        title: "Origin",
                        options: ["all", "web", "manual"],
                        selected: viewModel.originFilter,
                        pillLabel: viewModel.originFilter == "all" ? "Origin" : nil,
                        isActive: viewModel.originFilter != "all",
                        label: { $0.capitalized },
                        onSelect: viewModel.setOriginFilter
                    )
                    IssueLabelFilterPill(viewModel: viewModel, countFor: \.articleCount)
                    IssueProjectFilterPill(viewModel: viewModel)
                    IssueBookmarkFilterPill(viewModel: viewModel)
                }
            }
        }
        .observePendingThreads(kind: "article") { pendingThreads = $0 }
        .toolbar {
            AppToolbar(
                title: "Articles",
                showsPending: !pendingThreads.isEmpty,
                onMenuTap: onMenuTap,
                isSearching: $isSearching,
                searchQuery: $viewModel.searchQuery,
                searchPlaceholder: "Search articles...",
                onSearch: { viewModel.search() },
                searchBarAction: {
                    IssueListExportButton(viewModel: viewModel) { showCopyDialog = true }
                }
            )
        }
        .issueListCopy(isPresented: $showCopyDialog, viewModel: viewModel)
        .sheet(isPresented: $creation.isChooserPresented, onDismiss: creation.chooserDidDismiss) {
            TemplateChooserSheet(
                target: .article,
                onSelect: { initialValues in
                    creation.choose(initialValues)
                },
                onDismiss: creation.cancelChooser
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $creation.activeRequest) { request in
            CreateArticleModal(
                initialValues: request.payload,
                initialLabels: viewModel.allLabels,
                initialProjects: viewModel.allProjects,
                onCreated: { article in
                    creation.dismissForm()
                    articleStore.needsReload = true
                    navigationPath.append(ArticleRoute(articleId: article.id, initialTitle: article.title))
                },
                onDismiss: creation.dismissForm
            )
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: articleStore.needsReload) { _, needsReload in
            if needsReload {
                articleStore.needsReload = false
                viewModel.reload()
            }
        }
        .issueListSearchLifecycle(isSearching: isSearching)
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && articleStore.articles.isEmpty,
                message: "Loading articles..."
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .syncEngineDidChangeData).receive(on: DispatchQueue.main)) { _ in
            viewModel.reload()
        }
        .task {
            viewModel.store = articleStore
            viewModel.dataSources = dataSources
            await viewModel.loadIfNeeded()
            await viewModel.loadFilterOptions()
        }
    }
}
