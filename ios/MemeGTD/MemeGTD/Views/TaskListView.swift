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
    @State private var showStatusPicker: Bool = false
    @State private var showLabelPicker: Bool = false
    @State private var selectedLabelNames: Set<String> = []
    @State private var showProjectPicker: Bool = false
    @State private var selectedProjectIds: Set<Int> = []
    @State private var selectedNoProject: Bool = false
    @State private var showDateRangePicker: Bool = false
    @State private var dateFrom: Date?
    @State private var dateTo: Date?
    @State private var showCopyDialog: Bool = false
    private var hasActiveFilters: Bool {
        !viewModel.searchQuery.isEmpty ||
        !viewModel.labelFilters.isEmpty ||
        !viewModel.projectFilters.isEmpty ||
        viewModel.includeNoProject ||
        viewModel.bookmarkFilter ||
        viewModel.scheduledFrom != nil ||
        viewModel.scheduledTo != nil
    }

    var body: some View {
        StandardIssueList(
            items: taskStore.tasks,
            hasMore: taskStore.hasMore && !viewModel.isLoading,
            onSelect: { task in
                navigationPath.append(
                    TaskRoute(taskId: task.id, initialTitle: task.title)
                )
            },
            onLoadMore: {
                await viewModel.loadOlderTasks()
            }
        ) { task in
            VStack(alignment: .leading, spacing: 0) {
                TaskCell(
                    task: task,
                    pending: pendingThreads.contains(task.id),
                    snippet: viewModel.searchMatchInfos[task.id],
                    searchQuery: !viewModel.searchQuery.isEmpty ? viewModel.searchQuery : nil
                )
            }
        }
        .id(viewModel.pageSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            pageSizeMenu
                .padding(.bottom, IssueListSwitcher.height)
        }
        .issueListRefreshable(scheduler: dataSources.syncScheduler) {
            await viewModel.loadTasks()
        }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 0) {

                IssueListFilterBar {
                    FilterPill(
                        label: viewModel.statusFilter.displayLabel,
                        isActive: true
                    ) {
                        showStatusPicker = true
                    }

                    FilterPill(
                        label: labelFilterDisplayLabel,
                        isActive: !viewModel.labelFilters.isEmpty
                    ) {
                        selectedLabelNames = viewModel.labelFilters
                        showLabelPicker = true
                    }

                    FilterPill(
                        label: projectFilterDisplayLabel,
                        isActive: !viewModel.projectFilters.isEmpty || viewModel.includeNoProject
                    ) {
                        selectedProjectIds = viewModel.projectFilters
                        selectedNoProject = viewModel.includeNoProject
                        showProjectPicker = true
                    }

                    FilterPill(
                        label: scheduleFilterDisplayLabel,
                        isActive: viewModel.scheduledFrom != nil || viewModel.scheduledTo != nil
                    ) {
                        dateFrom = viewModel.scheduledFrom
                        dateTo = viewModel.scheduledTo
                        showDateRangePicker = true
                    }

                    FilterPill(
                        label: viewModel.bookmarkFilter ? "Bookmarked" : "Bookmark",
                        isActive: viewModel.bookmarkFilter,
                        activeColor: .accent
                    ) {
                        viewModel.toggleBookmarkFilter()
                    }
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
                    IssueListExportButton(
                        isVisible: !taskStore.tasks.isEmpty && hasActiveFilters,
                        isExporting: viewModel.isExporting,
                        action: {
                            showCopyDialog = true
                        }
                    )
                }
            )
        }
        .sheet(isPresented: $showCopyDialog) {
            CopyOptionsSheet(
                isPresented: $showCopyDialog,
                isExporting: viewModel.isExporting,
                onCopyResults: {
                    showCopyDialog = false
                    Task { await viewModel.exportAndCopy(includeComments: false) }
                },
                onCopyWithComments: {
                    showCopyDialog = false
                    Task { await viewModel.exportAndCopy(includeComments: true) }
                }
            )
            .presentationDetents([.height(220)])
        }
        .overlay(alignment: .top) {
            if viewModel.showCopiedFeedback {
                FeedbackToast(message: "Copied!")
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.showCopiedFeedback)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: taskStore.needsReload) { _, needsReload in
            if needsReload {
                taskStore.needsReload = false
                Task { await viewModel.loadTasks() }
            }
        }
        .issueListSearchLifecycle(isSearching: isSearching)
        .sheet(isPresented: $showStatusPicker) {
            statusPickerSheet
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showLabelPicker, onDismiss: {
            viewModel.setLabelFilters(selectedLabelNames)
        }) {
            LabelPickerModal(
                allLabels: viewModel.allLabels,
                selectedNames: $selectedLabelNames,
                onDismiss: { showLabelPicker = false },
                showClear: true,
                countFor: { $0.taskCount },
                onLabelCreated: { newLabel in
                    viewModel.allLabels.append(newLabel)
                    selectedLabelNames.insert(newLabel.name)
                }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showProjectPicker, onDismiss: {
            viewModel.setProjectFilters(selectedProjectIds, includeNone: selectedNoProject)
        }) {
            ProjectPickerModal(
                allProjects: viewModel.allProjects,
                selectedIds: $selectedProjectIds,
                onDismiss: { showProjectPicker = false },
                showClear: true,
                includeNoProject: $selectedNoProject
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showDateRangePicker, onDismiss: {
            viewModel.setDateFilter(from: dateFrom, to: dateTo)
        }) {
            DateRangePickerModal(
                dateFrom: $dateFrom,
                dateTo: $dateTo,
                onDismiss: { showDateRangePicker = false }
            )
        }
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
                    Task { await viewModel.loadTasks() }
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
            Task { await viewModel.loadTasks() }
        }
        .task {
            viewModel.store = taskStore
            viewModel.dataSources = dataSources
            // Tasks render first; labels/projects only feed the filter
            // pickers and must not block the list (see MemoListView).
            await viewModel.loadTasks(ifNeeded: true)
            async let labels: Void = viewModel.loadLabels()
            async let projects: Void = viewModel.loadProjects()
            _ = await (labels, projects)
        }
    }

    private var pageSizeMenu: some View {
        HStack {
            Spacer()
            Menu {
                ForEach(TaskListViewModel.PageSize.allCases, id: \.self) { size in
                    Button {
                        Task { await viewModel.setPageSize(size) }
                    } label: {
                        if viewModel.pageSize == size {
                            Label("\(size.rawValue) per load", systemImage: "checkmark")
                        } else {
                            Text("\(size.rawValue) per load")
                        }
                    }
                }
            } label: {
                Label("\(viewModel.pageSize.rawValue) per load", systemImage: "chevron.up.chevron.down")
                    .font(.subheadline)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
            }
        }
        .background(.bar)
    }

    // MARK: - Filter Display Labels

    private var labelFilterDisplayLabel: String {
        let count = viewModel.labelFilters.count
        if count == 0 { return "Label" }
        if count == 1 { return viewModel.labelFilters.first! }
        return "\(count) Labels"
    }

    private var projectFilterDisplayLabel: String {
        let count = viewModel.projectFilters.count + (viewModel.includeNoProject ? 1 : 0)
        if count == 0 { return "Project" }
        return "\(count) Projects"
    }

    private var scheduleFilterDisplayLabel: String {
        DateFilterHelpers.displayLabel(from: viewModel.scheduledFrom, to: viewModel.scheduledTo)
    }


    // MARK: - Status Picker Sheet

    private var statusPickerSheet: some View {
        SingleChoiceFilterSheet(
            title: "Status",
            options: TaskStatusFilter.allCases,
            selected: viewModel.statusFilter,
            label: { $0.displayLabel },
            onSelect: { status in
                viewModel.setStatusFilter(status)
                showStatusPicker = false
            },
            onDismiss: { showStatusPicker = false }
        )
    }

}
