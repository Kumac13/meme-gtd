import SwiftUI

/// Templates list. Same screen anatomy as the Tasks list (rows + filter pill
/// row + floating + button + toolbar search), scoped to what templates have:
/// a target filter (issues.template_target) instead of the task filters.
struct TemplateListView: View {
    let onMenuTap: () -> Void
    @Binding var navigationPath: NavigationPath

    @EnvironmentObject var templateStore: TemplateStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel = TemplateListViewModel()
    @State private var isSearching: Bool = false
    @StateObject private var creation = CreationPresentationCoordinator<Void>()

    var body: some View {
        StandardIssueList(
            viewModel: viewModel,
            items: templateStore.templates,
            onSelect: { template in
                navigationPath.append(
                    TemplateRoute(templateId: template.id, initialTitle: template.title ?? "")
                )
            }
        ) { template in
            TemplateCell(template: template)
        }
        .issueListRefreshable(action: viewModel.refresh)
        .safeAreaInset(edge: .top) {
            IssueListFilterBar {
                IssueChoiceFilterPill(
                    title: "Target",
                    options: TemplateTargetFilter.allCases,
                    selected: viewModel.targetFilter,
                    isActive: viewModel.targetFilter != .all,
                    label: \.displayLabel,
                    onSelect: viewModel.setTargetFilter
                )
            }
        }
        .safeAreaBar(edge: .bottom) {
            IssueListCreateBar(isSearching: isSearching) {
                creation.present(())
            }
        }
        .toolbar {
            AppToolbar(
                title: "Templates",
                onMenuTap: onMenuTap,
                isSearching: $isSearching,
                searchQuery: $viewModel.searchQuery,
                searchPlaceholder: "Search templates...",
                onSearch: viewModel.reload
            )
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: templateStore.needsReload) { _, needsReload in
            if needsReload {
                templateStore.needsReload = false
                viewModel.reload()
            }
        }
        .issueListSearchLifecycle(isSearching: isSearching)
        .sheet(item: $creation.activeRequest) { _ in
            CreateTemplateModal(
                onCreated: { _ in
                    viewModel.reload()
                },
                onDismiss: creation.dismissForm
            )
            .presentationDetents([.large])
        }
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && templateStore.templates.isEmpty,
                message: "Loading templates..."
            )
        }
        .task {
            viewModel.store = templateStore
            viewModel.dataSources = dataSources
            await viewModel.loadIfNeeded()
        }
    }
}
