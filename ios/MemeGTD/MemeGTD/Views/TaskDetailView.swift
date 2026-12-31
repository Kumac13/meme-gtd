import Combine
import SwiftUI

struct TaskDetailView: View {
    @State private var commentCreationDraft: CommentCreationDraft?
    @State private var delivery = ThreadDelivery()
    let taskId: Int
    let initialTitle: String?
    let commentId: Int?
    let onMenuTap: () -> Void
    var onTransferredToMemo: ((Int) -> Void)?
    var onNavigateToLinkedIssue: ((Int, String, String, Int?) -> Void)?

    @EnvironmentObject var taskStore: TaskStore
    @EnvironmentObject var memoStore: MemoStore
    @EnvironmentObject var articleStore: ArticleStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel: TaskDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation: ConfirmationRequest?
    /// 情報シート。確認・移動・New Task は、閉じ切ってから行う。
    @StateObject private var infoSheet = DeferredSheetActionCoordinator<() -> Void>()
    @State private var toastMessage: String?
    @State private var showStatusPicker: Bool = false
    @State private var createTaskMode: CreateTaskMode? = nil
    @StateObject private var newTaskCreation = CreationPresentationCoordinator<CreateTaskModeKind>()
    @State private var imageAttachment = ImageAttachmentCoordinator()
    @ObservedObject private var connectivity = ConnectivityMonitor.shared

    private var isOfflineReadOnly: Bool {
        connectivity.isOfflineReadOnly || (Settings.shared.appMode == .server && taskId < 0 && delivery.serverID == nil)
    }

    /// 変換中は情報シートの操作だけを止める。入力欄は接続だけで決める。
    private var unavailableActions: Set<IssueDetailAction> {
        .unavailableForTask(isReadOnly: isOfflineReadOnly)
    }

    init(taskId: Int, initialTitle: String? = nil, commentId: Int? = nil, onMenuTap: @escaping () -> Void, onNavigateToLinkedIssue: ((Int, String, String, Int?) -> Void)? = nil, onTransferredToMemo: ((Int) -> Void)? = nil) {
        self.taskId = taskId
        self.initialTitle = initialTitle
        self.commentId = commentId
        self.onMenuTap = onMenuTap
        self.onNavigateToLinkedIssue = onNavigateToLinkedIssue
        self.onTransferredToMemo = onTransferredToMemo
        self._viewModel = StateObject(wrappedValue: TaskDetailViewModel(taskId: taskId))
    }

    var body: some View {
        GeometryReader { geometry in
            detail(topInset: geometry.safeAreaInsets.top)
        }
    }

    private func detail(topInset: CGFloat) -> some View {
        IssueDetailScrollShell(
            policy: IssueDetailScrollPolicy(initialPosition: .top),
            isContentReady: viewModel.task != nil,
            targetCommentId: commentId,
            isTargetCommentReady: viewModel.comments.contains { $0.id == commentId }
        ) { scrollActions in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let task = viewModel.task {
                        let issueReferenceTitles = viewModel.issueReferenceTitles
                        // === Title Area (glass) ===
                        IssueAreaCard(glassTopExtension: topInset) {
                            TaskTitleSection(
                                title: task.title,
                                id: task.id,
                                status: task.status,
                                isReadOnly: viewModel.isConverting,
                                onStatusTap: { showStatusPicker = true }
                            )
                        }

                        // --- Connector line ---
                        IssueSectionConnector()

                        // === Body Area (glass, full width) ===
                        IssueContentCard(
                            bodyMd: task.bodyMd,
                            createdAt: task.createdAt,
                            updatedAt: task.updatedAt,
                            pending: delivery.parentPending,
                            emptyText: "No description provided.",
                            authorship: ContentAuthorship(
                                createdBy: task.createdBy, lastEditedBy: task.bodyLastEditedBy, isComment: false
                            ),
                            mutationsDisabled: isOfflineReadOnly,
                            onEdit: {
                                viewModel.beginEditing(.body, text: task.bodyMd)
                            },
                            onIssueTap: { id, type in
                                onNavigateToLinkedIssue?(id, type, "", nil)
                            },
                            issueReferenceTitles: issueReferenceTitles,
                            onTodoToggle: { todoIndex, _ in
                                guard !isOfflineReadOnly else { return }
                                Task { await viewModel.toggleBodyTodo(at: todoIndex) }
                            }
                        )

                        // === Timeline: Comments + Activities interleaved ===
                        IssueHistoryNotice(delivery: delivery)
                        IssueTimeline(
                            entries: viewModel.timelineEntries,
                            issueId: viewModel.relationIssueId,
                            pendingComments: delivery.pendingComments,
                            deletionDisabled: isOfflineReadOnly,
                            onEditComment: { comment in
                                viewModel.beginEditing(.comment(comment.id), text: comment.bodyMd)
                            },
                            onDeleteComment: { comment in
                                Task { await viewModel.deleteComment(comment.id) }
                            },
                            onCreateFromComment: { comment, kind in
                                commentCreationDraft = CommentCreationDraft(
                                    kind: kind,
                                    origin: CommentOrigin(issueId: task.id, commentId: comment.id),
                                    bodyMd: comment.bodyMd
                                )
                            },
                            onIssueTap: { id, type in
                                onNavigateToLinkedIssue?(id, type, "", nil)
                            },
                            issueReferenceTitles: issueReferenceTitles,
                            onTodoToggle: { comment, todoIndex, _ in
                                Task { await viewModel.toggleCommentTodo(commentId: comment.id, todoIndex: todoIndex) }
                            },
                            issueLinks: viewModel.issueLinks,
                            onOriginCommentTap: scrollActions.scrollToComment
                        )
                    }

                    IssueDetailBottomAnchor()
                }
            }
            .background(Color.menuBackground)
            .scrollDismissesKeyboard(.immediately)
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .issueRefreshable(
                scheduler: dataSources.syncScheduler,
                fetch: viewModel.fetchTask,
                apply: { task, comments, activities in viewModel.applyTask(task, comments: comments, activities: activities) }
            )
            .safeAreaBar(edge: .bottom) {
                IssueDetailComposer(
                    viewModel: viewModel,
                    imageAttachment: imageAttachment,
                    disabled: viewModel.task == nil || unavailableActions.contains(viewModel.editingMode.action),
                    onExpand: { scrollActions.composerDidExpand() },
                    onCommentPosted: { scrollActions.submissionDidComplete() }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
        .issueDetailToolbar(
            title: toolbarTitle,
            showsPending: delivery.hasPending,
            onMenuTap: onMenuTap,
            onInfoTap: { infoSheet.present() }
        )
        .issueDetailErrorAlert($viewModel.error)
        .commentCreationSheet(draft: $commentCreationDraft) {
            Task { await viewModel.loadTask() }
        }
        .sheet(
            isPresented: $infoSheet.isPresented,
            onDismiss: { infoSheet.performPending { $0() } }
        ) {
            IssueInfoSheet(
                viewModel: viewModel,
                bookmarkProvider: viewModel,
                linkProvider: viewModel,
                copyProvider: viewModel,
                jsonCopyProvider: viewModel,
                disabledActions: .unavailableForTask(isReadOnly: isOfflineReadOnly || viewModel.isConverting),
                onCopied: { toastMessage = "Copied!" },
                onEditTitle: {
                    if let task = viewModel.task {
                        viewModel.beginEditing(.title, text: task.title)
                    }
                },
                onDelete: { infoSheet.requestAfterDismiss { confirmation = deleteConfirmation } },
                onNewTask: { infoSheet.requestAfterDismiss { newTaskCreation.beginChoosing() } },
                onAddChild: {
                    if let task = viewModel.task {
                        createTaskMode = CreateTaskMode(kind: .quickChild(
                            parentTask: task,
                            parentProjects: viewModel.associatedProjects,
                            parentLabels: task.labels
                        ))
                    }
                },
                onArchiveToArticle: { infoSheet.requestAfterDismiss { confirmation = conversionConfirmation(to: "article") } },
                onTransferToMemo: { infoSheet.requestAfterDismiss { confirmation = conversionConfirmation(to: "memo") } },
                onNavigateToIssue: { link in
                    infoSheet.requestAfterDismiss { link.open(with: onNavigateToLinkedIssue) }
                },
                labelCountKeyPath: \.taskCount
            )
            .presentationDetents([.fraction(0.7), .large])
        }
        .sheet(isPresented: $showStatusPicker) {
            statusPickerSheet
                .presentationDetents([.medium])
        }
        .sheet(
            isPresented: $newTaskCreation.isChooserPresented,
            onDismiss: newTaskCreation.chooserDidDismiss
        ) {
            TemplateChooserSheet(
                target: .task,
                onSelect: { initialValues in
                    newTaskCreation.choose(.linkedTo(
                        sourceTaskId: taskId,
                        initialValues: initialValues
                    ))
                },
                onDismiss: newTaskCreation.cancelChooser
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $newTaskCreation.activeRequest) { request in
            CreateTaskModal(
                mode: request.payload,
                onCreated: { _ in
                    Task { await viewModel.loadTask() }
                },
                onDismiss: newTaskCreation.dismissForm
            )
            .presentationDetents([.large])
        }
        .sheet(item: $createTaskMode) { mode in
            CreateTaskModal(
                mode: mode.kind,
                onCreated: { _ in
                    Task { await viewModel.loadTask() }
                },
                onDismiss: { createTaskMode = nil }
            )
            .presentationDetents([.large])
        }
        .confirmationModal($confirmation)
        .feedbackToast($toastMessage)
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && viewModel.task == nil,
                message: "Loading..."
            )
        }
        .observeThread(id: taskId) { snapshot in
            let justSynced = taskId < 0 && delivery.serverID == nil && snapshot.serverID != nil
            let previousDelivery = delivery
            delivery = snapshot
            if viewModel.comments != snapshot.comments { viewModel.comments = snapshot.comments }
            Task {
                await viewModel.refreshIssueLinksAfterCommentDelivery(from: previousDelivery, to: snapshot)
            }
            if justSynced, viewModel.task != nil {
                Task { await viewModel.loadTask() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .syncEngineDidChangeData).receive(on: DispatchQueue.main)) { _ in
            Task {
                await viewModel.reloadMetadataIssue()
                await viewModel.loadIssueLinks()
                await viewModel.relationDidChange()
            }
        }
        .task {
            viewModel.taskStore = taskStore
            viewModel.dataSources = dataSources
            await viewModel.loadTask()
        }
    }

    private func conversionConfirmation(to target: String) -> ConfirmationRequest {
        ConfirmationRequest(
            title: target == "article" ? "Archive to Article?" : "Transfer to Memo?",
            message: target == "article"
                ? "Copy this task and its comments to a new article? The original task will remain unchanged. The article and copied comments will use the current date and time."
                : "Change this task itself into a memo? It will no longer appear as a task. Original dates, comments, and relationships will be kept. Task status and scheduling will be removed.",
            confirmLabel: target == "article" ? "Archive to Article" : "Transfer to Memo",
            onConfirm: { performConversion(target) }
        )
    }

    private func performConversion(_ target: String) {
        guard !isOfflineReadOnly else { return }
        Task {
            if target == "article", let id = await viewModel.archiveToArticle() {
                articleStore.needsReload = true
                onNavigateToLinkedIssue?(id, "article", viewModel.task?.title ?? "Article", nil)
            } else if target == "memo", let id = await viewModel.transferToMemo() {
                memoStore.needsReload = true
                onTransferredToMemo?(id)
            }
        }
    }

    private var deleteConfirmation: ConfirmationRequest {
        ConfirmationRequest(
            title: "Delete Task",
            message: "Are you sure you want to delete this task? This action cannot be undone.",
            confirmLabel: "Delete",
            role: .destructive
        ) {
            Task {
                if await viewModel.deleteTask() {
                    dismiss()
                }
            }
        }
    }

    // MARK: - Toolbar title

    private var toolbarTitle: String {
        // Negative ids are device-local rows with no server identity — not a
        // number to surface.
        let title = viewModel.task?.title ?? initialTitle.flatMap { $0.isEmpty ? nil : $0 } ?? (taskId > 0 ? "#\(taskId)" : "Task")
        return title
    }

    // MARK: - Status Picker Sheet

    private var statusPickerSheet: some View {
        let statuses: [TaskStatusFilter] = [
            .inbox, .open, .next, .waiting, .scheduled, .someday, .done, .canceled,
        ]

        return SingleChoiceFilterSheet(
            title: "Status",
            options: statuses,
            selected: TaskStatusFilter(rawValue: viewModel.task?.status ?? "") ?? .inbox,
            label: { $0.displayLabel },
            onSelect: { status in
                Task { await viewModel.updateTask(status: status.rawValue) }
                showStatusPicker = false
            },
            onDismiss: { showStatusPicker = false }
        )
    }
}
