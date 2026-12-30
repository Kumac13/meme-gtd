import SwiftUI

/// Template detail. Same screen anatomy as TaskDetailView (glass area cards,
/// body ThreadItem, FloatingComposer edits, "..." info sheet), minus the
/// task-only parts (status, schedule, comments/activity timeline, links) and
/// plus a Target pill (issues.template_target) in the title area.
struct TemplateDetailView: View {
    let templateId: Int
    let initialTitle: String?
    let onMenuTap: () -> Void

    @EnvironmentObject var templateStore: TemplateStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel: TemplateDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation: ConfirmationRequest?
    /// 情報シートが閉じてから出す確認。閉じる途中に重ねて出さない。
    @State private var pendingConfirmation: ConfirmationRequest?
    @State private var showInfoSheet: Bool = false
    @State private var toastMessage: String?
    @State private var showTargetPicker: Bool = false
    /// 閉じるアニメーションが終わるまで true。
    @State private var isCoveredBySheet: Bool = false
    @ObservedObject private var connectivity = ConnectivityMonitor.shared

    init(templateId: Int, initialTitle: String? = nil, onMenuTap: @escaping () -> Void) {
        self.templateId = templateId
        self.initialTitle = initialTitle
        self.onMenuTap = onMenuTap
        self._viewModel = StateObject(wrappedValue: TemplateDetailViewModel(templateId: templateId))
    }

    var body: some View {
        GeometryReader { geo in
        IssueDetailScrollShell(
            policy: IssueDetailScrollPolicy(initialPosition: .top),
            isContentReady: viewModel.template != nil
        ) { _ in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let template = viewModel.template {
                        // === Title Area (glass, extends to top of screen) ===
                        IssueAreaCard {
                            VStack(alignment: .leading, spacing: 8) {
                                // タイトルがない場合は代替表記がすでに #id を含む
                                IssueDetailTitle(
                                    title: template.title ?? "Template #\(template.id)",
                                    id: template.title == nil ? nil : template.id
                                )

                                // Target pill (issues.template_target), same
                                // idiom as the task status pill.
                                Button(action: {
                                    HapticManager.impact(.light)
                                    showTargetPicker = true
                                }) {
                                    HStack(spacing: 4) {
                                        Text(template.templateTarget == "article" ? "Article" : "Task")
                                            .font(.system(size: 12, weight: .medium))
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 8, weight: .semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.accent.opacity(0.15))
                                    .foregroundColor(.accent)
                                    .clipShape(Capsule())
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 16)
                            .padding(.top, geo.safeAreaInsets.top)
                        }

                        IssueSectionConnector()

                        // === Body Area (glass, full width) ===
                        IssueContentCard(
                            bodyMd: template.bodyMd,
                            createdAt: template.createdAt,
                            updatedAt: template.updatedAt,
                            emptyText: "No body provided.",
                            onEdit: {
                                viewModel.replyBody = template.bodyMd
                                viewModel.editingMode = .body
                            }
                        )
                    }

                    IssueDetailBottomAnchor()
                }
            }
            .background(Color.menuBackground)
            .scrollDismissesKeyboard(.immediately)
            .ignoresSafeArea(edges: .top)
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .issueRefreshable(
                scheduler: nil,
                fetch: viewModel.fetchTemplate,
                apply: viewModel.applyTemplate
            )
            .safeAreaBar(edge: .bottom) {
                if viewModel.editingMode != .none {
                    FloatingComposer(
                        text: $viewModel.replyBody,
                        placeholder: composerPlaceholder,
                        disabled: viewModel.isLoading,
                        submitting: viewModel.isSubmittingReply,
                        notice: composerNotice,
                        onDismissNotice: {
                            viewModel.editingMode = .none
                            viewModel.replyBody = ""
                        },
                        onSubmit: {
                            Task { await viewModel.submitEdit() }
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
            }
            .issueDetailToolbar(
                title: toolbarTitle,
                onMenuTap: onMenuTap,
                onInfoTap: { showInfoSheet = true }
            )
            .issueDetailErrorAlert($viewModel.error, isCovered: isCoveredBySheet)
            .onChange(of: showInfoSheet || showTargetPicker) { _, isPresented in
                if isPresented { isCoveredBySheet = true }
            }
            .sheet(
                isPresented: $showInfoSheet,
                onDismiss: {
                    isCoveredBySheet = false
                    confirmation = pendingConfirmation
                    pendingConfirmation = nil
                }
            ) {
                IssueInfoSheet(
                    viewModel: viewModel,
                    bookmarkProvider: nil,
                    linkProvider: nil,
                    copyProvider: viewModel,
                    disabledActions: .unavailableForTemplate(isOffline: connectivity.isOfflineReadOnly),
                    onCopied: { toastMessage = "Copied!" },
                    onEditTitle: {
                        if let template = viewModel.template {
                            viewModel.replyBody = template.title ?? ""
                            viewModel.editingMode = .title
                        }
                    },
                    onDelete: { pendingConfirmation = deleteConfirmation },
                    labelCountKeyPath: \.taskCount
                )
                .presentationDetents([.fraction(0.7), .large])
            }
            .sheet(isPresented: $showTargetPicker, onDismiss: { isCoveredBySheet = false }) {
                targetPickerSheet
                    .presentationDetents([.medium])
            }
            .confirmationModal($confirmation)
            .feedbackToast($toastMessage)
            .overlay {
                LoadingOverlay(
                    isPresented: viewModel.isLoading && viewModel.template == nil,
                    message: "Loading..."
                )
            }
            .task {
                viewModel.templateStore = templateStore
                viewModel.dataSources = dataSources
                await viewModel.loadTemplate()
            }
        }
        }
    }

    private var deleteConfirmation: ConfirmationRequest {
        ConfirmationRequest(
            title: "Delete Template",
            message: "Are you sure you want to delete this template? This action cannot be undone.",
            confirmLabel: "Delete",
            role: .destructive
        ) {
            Task {
                if await viewModel.deleteTemplate() {
                    dismiss()
                }
            }
        }
    }

    // MARK: - Toolbar title

    private var toolbarTitle: String {
        viewModel.template?.title ?? initialTitle ?? (templateId > 0 ? "#\(templateId)" : "")
    }

    // MARK: - Composer helpers

    private var composerPlaceholder: String {
        switch viewModel.editingMode {
        case .title: return "Edit title..."
        case .body: return "Edit body..."
        case .none: return ""
        }
    }

    private var composerNotice: String? {
        switch viewModel.editingMode {
        case .title: return "Editing title"
        case .body: return "Editing body"
        case .none: return nil
        }
    }

    // MARK: - Target Picker Sheet (issues.template_target)

    private var targetPickerSheet: some View {
        SingleChoiceFilterSheet(
            title: "Target",
            options: ["task", "article"],
            selected: viewModel.template?.templateTarget ?? "task",
            label: { $0 == "article" ? "Article" : "Task" },
            onSelect: { target in
                Task { await viewModel.updateTemplate(templateTarget: target) }
                showTargetPicker = false
            },
            onDismiss: { showTargetPicker = false }
        )
    }
}
