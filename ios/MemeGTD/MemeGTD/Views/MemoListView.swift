import Combine
import SwiftUI

struct MemoListView: View {
    @State private var pendingThreads: Set<Int> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var inputActive: Bool
    @State private var composerHeight: CGFloat = 52
    let onMenuTap: () -> Void
    @Binding var navigationPath: NavigationPath

    @EnvironmentObject var memoStore: MemoStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel = MemoListViewModel()
    @State private var isSearching: Bool = false
    @State private var showLabelPicker: Bool = false
    @State private var selectedLabelNames: Set<String> = []
    @State private var showProjectPicker: Bool = false
    @State private var selectedProjectIds: Set<Int> = []
    @State private var selectedNoProject: Bool = false
    @State private var showDateRangePicker: Bool = false
    @State private var dateFrom: Date?
    @State private var dateTo: Date?
    @StateObject private var imageAttachment = ImageAttachmentCoordinator()
    @State private var showCopyDialog: Bool = false
    @State private var conflictToastMessage: String?
    @State private var conflictToastDismissTask: Task<Void, Never>?

    private var composerReturnAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.32)
    }

    private var composerBottomSpacing: CGFloat {
        8 + (inputActive ? 0 : IssueListSwitcher.height)
    }

    private var hasActiveFilters: Bool {
        !viewModel.searchQuery.isEmpty ||
        !viewModel.labelFilters.isEmpty ||
        !viewModel.projectFilters.isEmpty ||
        viewModel.includeNoProject ||
        viewModel.bookmarkFilter ||
        viewModel.createdFrom != nil ||
        viewModel.createdTo != nil
    }

    private var exactMemoMatch: Memo? {
        guard let id = viewModel.searchedIssueID else { return nil }
        return memoStore.memos.first { $0.id == id }
    }

    private var displayedMemos: [Memo] {
        // Keep the timeline's oldest-first order for the other results.
        if viewModel.isDateFiltered {
            return memoStore.memos
        }
        let chronological = memoStore.memos.reversed()
        guard let exactMemoMatch else { return Array(chronological) }
        return [exactMemoMatch] + chronological.filter { $0.id != exactMemoMatch.id }
    }

    private var referenceLoad: MemoListViewModel.ReferenceLoad {
        .init(
            revision: viewModel.referenceRevision,
            memos: memoStore.memos
        )
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if !memoStore.hasMore && !memoStore.memos.isEmpty {
                        Text("No older memos")
                            .font(.caption)
                            .foregroundColor(Color(.systemGray))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }

                    let memos = displayedMemos
                    ForEach(memos.enumerated(), id: \.element.id) { index, memo in
                        let previousMemo = index > 0 ? memos[index - 1] : nil

                        let currentBucket = TimelineHelpers.getTimelineDateBucket(iso: memo.createdAt)
                        let previousBucket = previousMemo.map { TimelineHelpers.getTimelineDateBucket(iso: $0.createdAt) }
                        let bucketChanged = previousBucket == nil || currentBucket != previousBucket

                        let showTimestamp = bucketChanged || TimelineHelpers.shouldShowGapTimestamp(
                            previousIso: previousMemo?.createdAt,
                            currentIso: memo.createdAt
                        )

                        VStack(spacing: 0) {
                            if bucketChanged {
                                TimelineDateHeader(bucket: currentBucket)
                            }
                            if showTimestamp {
                                TimelineTimestamp(text: TimelineHelpers.formatTimelineTime(iso: memo.createdAt))
                            }
                            let openMemo = {
                                HapticManager.impact(.medium)
                                navigationPath.append(MemoRoute(
                                    memoId: memo.id,
                                    initialTitle: Memo.detailTitle(from: memo.bodyMd)
                                ))
                            }
                            MemoTimelineItem(
                                memo: memo,
                                pending: pendingThreads.contains(memo.id),
                                snippet: viewModel.searchMatchInfos[memo.id],
                                searchQuery: !viewModel.searchQuery.isEmpty ? viewModel.searchQuery : nil,
                                issueReferenceTitles: viewModel.referenceTitles[.init(memo)] ?? .init(),
                                onIssueTap: { id, type in
                                    IssueRouteDestination(id: id, type: type, title: "")?.append(to: &navigationPath)
                                },
                                isLastMemo: index == memos.count - 1,
                                onOpen: openMemo
                            )
                            .padding(.horizontal, 16)
                        }
                        .id(memo.id)
                    }

                    Color.clear.frame(height: 1)
                        .id("bottom")
                }
            }
            .contentMargins(.bottom, composerHeight + composerBottomSpacing, for: .scrollContent)
            .onChange(of: exactMemoMatch?.id) { _, id in
                guard let id else { return }
                proxy.scrollTo(id, anchor: .top)
            }
            .scrollDismissesKeyboard(.immediately)
            .onScrollPhaseChange { _, phase in
                if phase == .interacting && inputActive { inputActive = false }
            }
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .defaultScrollAnchor(viewModel.isDateFiltered ? .top : .bottom)
            // Recreate the ScrollView when the filter mode toggles so the
            // initial scroll offset is taken from defaultScrollAnchor again
            // (.top for filtered → oldest at top; .bottom for the chat-style
            // unfiltered feed). Without this, the prior mode's pixel offset
            // bleeds into the new mode and lands the user mid-list.
            .id(viewModel.isDateFiltered ? "filtered" : "feed")
            .issueListRefreshable(scheduler: dataSources.syncScheduler) {
                if viewModel.isDateFiltered {
                    await viewModel.loadAllMemos()
                    return
                }

                let hasMore = memoStore.hasMore
                let response = hasMore
                    ? await viewModel.fetchOlderMemos()
                    : await viewModel.fetchMemos()

                if let response {
                    if hasMore {
                        viewModel.applyOlderMemos(response)
                    } else {
                        viewModel.applyMemos(response)
                    }
                }
            }
            .task {
                viewModel.store = memoStore
                viewModel.dataSources = dataSources
                // Memos render first: labels/projects only feed the filter
                // pickers, and awaiting them before the list fetch left the
                // screen blank for up to two 60s request timeouts whenever the
                // connection was re-establishing (e.g. Tailscale after app
                // relaunch). They now load concurrently after the list kicks
                // off.
                // 一覧を表示していない間に立った needsReload は onChange に届かず、
                // true のまま残ると以後の同期でも再読込されなくなる。ここで受け取る。
                let hadPendingReload = memoStore.needsReload
                memoStore.needsReload = false
                if memoStore.memos.isEmpty {
                    await viewModel.loadMemos()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation {
                            proxy.scrollTo("bottom", anchor: .bottom)
                        }
                    }
                } else if hadPendingReload {
                    await viewModel.reloadMemos()
                }
                async let labels: Void = viewModel.loadLabels()
                async let projects: Void = viewModel.loadProjects()
                _ = await (labels, projects)
            }
            .overlay(alignment: .bottom) {
                FloatingComposer(
                    text: $viewModel.newMemoBody,
                    placeholder: "Write a memo...",
                    disabled: viewModel.isLoading,
                    submitting: viewModel.isCreating,
                    onAttachImage: imageAttachment.presentImagePicker,
                    isUploadingImage: imageAttachment.isUploading,
                    focus: $inputActive,
                    collapseAnimation: composerReturnAnimation,
                    onSubmit: {
                        Task {
                            guard await viewModel.createMemo() else { return }
                            inputActive = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                withAnimation {
                                    proxy.scrollTo("bottom", anchor: .bottom)
                                }
                            }
                        }
                    }
                )
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { composerHeight = $0 }
                .padding(.horizontal, 16)
                .padding(.bottom, composerBottomSpacing)
                .animation(inputActive ? nil : composerReturnAnimation, value: inputActive)
                .opacity(isSearching ? 0 : 1)
                .allowsHitTesting(!isSearching)
            }
        }
        .onDisappear { inputActive = false }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 4) {
                IssueListFilterBar {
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
                        isActive: viewModel.createdFrom != nil || viewModel.createdTo != nil
                    ) {
                        dateFrom = viewModel.createdFrom
                        dateTo = viewModel.createdTo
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
        .task(id: referenceLoad) { [referenceLoad] in
            await viewModel.loadReferenceTitles(referenceLoad, using: dataSources.issueRelations)
        }
        .observePendingThreads(kind: "memo") { pendingThreads = $0 }
        .toolbar {
            AppToolbar(
                title: "Memos",
                showsPending: !pendingThreads.isEmpty,
                onMenuTap: onMenuTap,
                isSearching: $isSearching,
                searchQuery: $viewModel.searchQuery,
                searchPlaceholder: "Search memos...",
                onSearch: { viewModel.search() },
                searchBarAction: {
                    IssueListExportButton(
                        isVisible: !memoStore.memos.isEmpty && hasActiveFilters,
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
        .overlay(alignment: .top) {
            if let conflictToastMessage {
                FeedbackToast(message: conflictToastMessage)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: conflictToastMessage)
        .onReceive(
            NotificationCenter.default
                .publisher(for: .syncEngineDidChangeData)
                .receive(on: DispatchQueue.main)
        ) { notification in
            // Conflict surfacing: a sync run whose push produced conflicted
            // copies announces the count via userInfo; the copies themselves
            // arrive through the run's pull and the regular list reload.
            guard let count = notification.userInfo?[SyncEngine.conflictCopiedUserInfoKey] as? Int,
                  count > 0 else { return }
            conflictToastMessage = count == 1
                ? "1 conflicted copy created"
                : "\(count) conflicted copies created"
            conflictToastDismissTask?.cancel()
            conflictToastDismissTask = Task {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled else { return }
                conflictToastMessage = nil
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: memoStore.needsReload) { _, needsReload in
            if needsReload {
                memoStore.needsReload = false
                viewModel.reload()
            }
        }
        .issueListSearchLifecycle(isSearching: isSearching)
        .sheet(isPresented: $showLabelPicker, onDismiss: {
            viewModel.setLabelFilters(selectedLabelNames)
        }) {
            LabelPickerModal(
                allLabels: viewModel.allLabels,
                selectedNames: $selectedLabelNames,
                onDismiss: { showLabelPicker = false },
                showClear: true,
                countFor: { $0.memoCount },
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
        .imageAttachmentPresentation(coordinator: imageAttachment, text: $viewModel.newMemoBody)
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && memoStore.memos.isEmpty,
                message: "Loading memos..."
            )
        }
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
        DateFilterHelpers.displayLabel(from: viewModel.createdFrom, to: viewModel.createdTo)
    }


}
