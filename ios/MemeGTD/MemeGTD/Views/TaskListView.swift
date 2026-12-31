import Combine
import SwiftUI

struct TaskListView: View {
    @State private var pendingThreads: Set<Int> = []
    @Binding var isSearching: Bool
    @ObservedObject var creation: CreationPresentationCoordinator<CreateTaskModeKind>
    let onMenuTap: () -> Void
    @Binding var navigationPath: NavigationPath

    @EnvironmentObject var taskStore: TaskStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel = TaskListViewModel()
    @State private var showCopyDialog: Bool = false

    var body: some View {
        let hierarchyRequest = viewModel.hierarchyRequest(for: taskStore.tasks)
        StandardIssueList(
            viewModel: viewModel,
            items: viewModel.hierarchyRows(for: taskStore.tasks),
            showsInsetDividers: false
        ) { row in
            TaskCell(
                row: row,
                pending: pendingThreads.contains(row.id),
                snippet: viewModel.searchMatchInfos[row.id],
                searchQuery: viewModel.searchQuery.isEmpty ? nil : viewModel.searchQuery,
                onSelect: {
                    HapticManager.selection()
                    navigationPath.append(TaskRoute(taskId: row.id, initialTitle: row.task.title))
                },
                onToggle: {
                    HapticManager.selection()
                    viewModel.toggleTaskTree(row.id)
                }
            )
        }
        .task(id: hierarchyRequest) {
            viewModel.store = taskStore
            viewModel.dataSources = dataSources
            await viewModel.loadTaskHierarchy(hierarchyRequest)
        }
        .onChange(of: navigationPath.count) { oldCount, newCount in
            if newCount < oldCount { viewModel.refreshTaskHierarchy() }
        }
        .contentMargins(.bottom, IssueListSwitcher.height, for: .scrollContent)
        .issueListRefreshable(scheduler: dataSources.syncScheduler, action: viewModel.refresh)
        .safeAreaInset(edge: .top) {
            VStack(spacing: 0) {

                IssueListFilterBar {
                    IssueChoiceFilterPill(
                        title: "Status",
                        options: TaskStatusFilter.allCases,
                        selected: viewModel.statusFilter,
                        isActive: true,
                        label: \.displayLabel,
                        onSelect: viewModel.setStatusFilter
                    )
                    IssueLabelFilterPill(viewModel: viewModel, countFor: \.taskCount)
                    IssueProjectFilterPill(viewModel: viewModel)
                    IssueDateFilterPill(
                        from: viewModel.scheduledFrom,
                        to: viewModel.scheduledTo,
                        onChange: viewModel.setDateFilter
                    )
                    IssueBookmarkFilterPill(viewModel: viewModel)
                }
            }
        }
        .observePendingThreads(kind: "task") { pendingThreads = $0 }
        .toolbar {
            AppToolbar(
                title: "Tasks",
                showsPending: !pendingThreads.isEmpty,
                onMenuTap: onMenuTap,
                isSearching: $isSearching,
                searchQuery: $viewModel.searchQuery,
                searchPlaceholder: "Search tasks...",
                onSearch: { viewModel.search() },
                searchBarAction: {
                    IssueListExportButton(viewModel: viewModel) { showCopyDialog = true }
                }
            )
        }
        .issueListCopy(isPresented: $showCopyDialog, viewModel: viewModel)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: taskStore.needsReload) { _, needsReload in
            if needsReload {
                taskStore.needsReload = false
                viewModel.reload()
            }
        }
        .issueListSearchLifecycle(isSearching: isSearching)
        .sheet(isPresented: $creation.isChooserPresented, onDismiss: creation.chooserDidDismiss) {
            TemplateChooserSheet(
                target: .task,
                onSelect: { initialValues in
                    creation.choose(.standard(initialValues: initialValues))
                },
                onDismiss: creation.cancelChooser
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $creation.activeRequest) { request in
            CreateTaskModal(
                mode: request.payload,
                onCreated: { _ in
                    viewModel.reload()
                },
                onDismiss: creation.dismissForm
            )
            .presentationDetents([.large])
        }
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && taskStore.tasks.isEmpty,
                message: "Loading tasks..."
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .syncEngineDidChangeData).receive(on: DispatchQueue.main)) { _ in
            viewModel.reload()
        }
        .task {
            viewModel.store = taskStore
            viewModel.dataSources = dataSources
            // Tasks render first; labels/projects only feed the filter
            // pickers and must not block the list (see MemoListView).
            await viewModel.loadIfNeeded()
            await viewModel.loadFilterOptions()
        }
    }
}
