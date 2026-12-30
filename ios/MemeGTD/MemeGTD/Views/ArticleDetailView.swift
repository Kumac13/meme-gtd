import Combine
import SwiftUI

struct ArticleDetailView: View {
    @State private var commentCreationDraft: CommentCreationDraft?
    @State private var delivery = ThreadDelivery()
    let articleId: Int
    let initialTitle: String?
    let commentId: Int?
    let onMenuTap: () -> Void
    var onNavigateToLinkedIssue: ((Int, String, String, Int?) -> Void)?

    @EnvironmentObject var articleStore: ArticleStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel: ArticleDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var confirmation: ConfirmationRequest?
    /// 情報シートが閉じてから出す確認。閉じる途中に重ねて出さない。
    @State private var pendingConfirmation: ConfirmationRequest?
    @StateObject private var linkedIssueNavigation = DeferredSheetActionCoordinator<IssueLink>()
    @State private var toastMessage: String?
    @State private var imageAttachment = ImageAttachmentCoordinator()
    @ObservedObject private var connectivity = ConnectivityMonitor.shared

    /// Server mode + Offline Sync ON + offline: the article is served from
    /// the local read cache and cannot be edited (offline support plan
    /// Phase 7). Never true in Standalone.
    private var isOfflineReadOnly: Bool {
        connectivity.isOfflineReadOnly || (Settings.shared.appMode == .server && delivery.serverID == nil)
    }

    init(articleId: Int, initialTitle: String? = nil, commentId: Int? = nil, onMenuTap: @escaping () -> Void, onNavigateToLinkedIssue: ((Int, String, String, Int?) -> Void)? = nil) {
        self.articleId = articleId
        self.initialTitle = initialTitle
        self.commentId = commentId
        self.onMenuTap = onMenuTap
        self.onNavigateToLinkedIssue = onNavigateToLinkedIssue
        self._viewModel = StateObject(wrappedValue: ArticleDetailViewModel(articleId: articleId))
    }

    private var unavailableActions: Set<IssueDetailAction> {
        .unavailableForArticle(isReadOnly: isOfflineReadOnly, appMode: Settings.shared.appMode)
    }

    private var composerAction: IssueDetailAction {
        switch viewModel.editingMode {
        case .none: .addComment
        case .title: .editTitle
        case .body: .editBody
        case .comment: .editComment
        }
    }

    var body: some View {
        GeometryReader { geometry in
            detail(topInset: geometry.safeAreaInsets.top)
        }
    }

    private func detail(topInset: CGFloat) -> some View {
        IssueDetailScrollShell(
            policy: IssueDetailScrollPolicy(initialPosition: .top),
            isContentReady: viewModel.article != nil,
            targetCommentId: commentId,
            isTargetCommentReady: viewModel.comments.contains { $0.id == commentId }
        ) { scrollActions in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let article = viewModel.article {
                        let issueReferenceTitles = viewModel.issueReferenceTitles
                        // === Header Area (glass card): Title + Meta ===
                        IssueAreaCard(glassTopExtension: topInset) {
                            VStack(alignment: .leading, spacing: 8) {
                                IssueDetailTitle(title: article.title, id: article.id)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                // Meta info row
                                HStack(spacing: 8) {
                                    if let siteName = siteDisplayName(for: article) {
                                        Text(siteName)
                                            .font(.system(size: 12))
                                            .foregroundColor(.textSecondary)
                                    }

                                    Text("Saved \(TimelineHelpers.relativeTimeString(iso: article.createdAt))")
                                        .font(.system(size: 12))
                                        .foregroundColor(Color(.systemGray))

                                    Spacer()

                                    if let originalUrl = article.meta?.originalUrl,
                                       !originalUrl.isEmpty,
                                       let url = URL(string: originalUrl) {
                                        Button(action: { openURL(url) }) {
                                            HStack(spacing: 3) {
                                                Image(systemName: "safari")
                                                    .font(.system(size: 12))
                                                Text("Open")
                                                    .font(.system(size: 12))
                                            }
                                            .foregroundColor(.accent)
                                        }
                                    }
                                }

                                // Labels
                                if let labels = article.labels, !labels.isEmpty {
                                    FlowLayout(spacing: 6) {
                                        ForEach(labels, id: \.self) { name in
                                            Text(name)
                                                .font(.system(size: 11, weight: .medium))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(LabelColorHelper.bgColor(for: name))
                                                .foregroundColor(LabelColorHelper.textColor(for: name))
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 12)
                        }

                        IssueSectionConnector()

                        // === Body Area (same card/menu structure as Task Details) ===
                        let displayBody = article.bodyMd.replacingOccurrences(
                            of: "\\{#block-\\d+\\}",
                            with: "",
                            options: .regularExpression
                        )
                        IssueContentCard(
                            bodyMd: displayBody,
                            createdAt: article.createdAt,
                            updatedAt: article.updatedAt,
                            pending: delivery.parentPending,
                            emptyText: "No content available.",
                            copyText: article.bodyMd,
                            mutationsDisabled: unavailableActions.contains(.editBody),
                            onEdit: article.origin == .manual ? {
                                viewModel.replyBody = article.bodyMd
                                viewModel.editingMode = .body
                            } : nil,
                            onIssueTap: { id, type in
                                onNavigateToLinkedIssue?(id, type, "", nil)
                            },
                            issueReferenceTitles: issueReferenceTitles
                        )

                        // === Timeline: Comments + activities interleaved ===
                        if !delivery.historyAvailable {
                            Text("Earlier replies have not been downloaded.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        IssueTimeline(
                            entries: viewModel.timelineEntries,
                            issueId: viewModel.articleId,
                            pendingComments: delivery.pendingComments,
                            mutationsDisabled: unavailableActions.contains(.editComment),
                            deletionDisabled: unavailableActions.contains(.deleteComment),
                            onEditComment: { comment in
                                viewModel.replyBody = comment.bodyMd
                                viewModel.editingMode = .comment(comment.id)
                            },
                            onDeleteComment: { comment in
                                Task { await viewModel.deleteComment(comment.id) }
                            },
                            onCreateFromComment: { comment, kind in
                                commentCreationDraft = CommentCreationDraft(
                                    kind: kind,
                                    origin: CommentOrigin(issueId: article.id, commentId: comment.id),
                                    bodyMd: comment.bodyMd
                                )
                            },
                            onIssueTap: { id, type in
                                onNavigateToLinkedIssue?(id, type, "", nil)
                            },
                            issueReferenceTitles: issueReferenceTitles,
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
                fetch: viewModel.fetchArticle,
                apply: { article, comments, activities in viewModel.applyArticle(article, comments: comments, activities: activities) }
            )
            .safeAreaBar(edge: .bottom) {
                IssueDetailComposer(
                    draft: viewModel.replyDraft,
                    imageAttachment: imageAttachment,
                    placeholder: viewModel.editingMode == .none ? "Add a comment..." : "Edit...",
                    disabled: viewModel.article == nil || unavailableActions.contains(composerAction),
                    submitting: viewModel.isSubmittingReply,
                    notice: viewModel.editingMode == .none ? nil : "Editing",
                    onDismissNotice: {
                        viewModel.editingMode = .none
                        viewModel.replyBody = ""
                    },
                    onExpand: {
                        scrollActions.composerDidExpand()
                    },
                    onSubmit: {
                        switch viewModel.editingMode {
                        case .title, .body, .comment:
                            Task { await viewModel.submitEdit() }
                        case .none:
                            Task {
                                if await viewModel.addComment() {
                                    scrollActions.submissionDidComplete()
                                }
                            }
                        }
                    }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
        .issueDetailToolbar(
            title: toolbarTitle,
            showsPending: delivery.hasPending,
            onMenuTap: onMenuTap,
            onInfoTap: { linkedIssueNavigation.present() }
        )
        .alert("Could not complete the action", isPresented: Binding(
            get: { viewModel.error != nil },
            set: { if !$0 { viewModel.error = nil } }
        )) { Button("OK") { viewModel.error = nil } } message: { Text(viewModel.error ?? "") }
        .commentCreationSheet(draft: $commentCreationDraft) {
            Task { await viewModel.loadArticle() }
        }
        .sheet(
            isPresented: $linkedIssueNavigation.isPresented,
            onDismiss: {
                linkedIssueNavigation.performPending { link in
                    let target = link.targetIssue
                    let commentId = link.originIssueId == target.id ? link.originCommentId : nil
                    onNavigateToLinkedIssue?(target.id, target.type, target.title, commentId)
                }
                confirmation = pendingConfirmation
                pendingConfirmation = nil
            }
        ) {
            IssueInfoSheet(
                viewModel: viewModel,
                bookmarkProvider: viewModel,
                linkProvider: viewModel,
                copyProvider: viewModel,
                jsonCopyProvider: viewModel,
                disabledActions: unavailableActions,
                onCopied: { toastMessage = "Copied!" },
                onEditTitle: editTitleAction,
                onDelete: { pendingConfirmation = deleteConfirmation },
                onNavigateToIssue: { target in
                    linkedIssueNavigation.requestAfterDismiss(target)
                },
                labelCountKeyPath: \.articleCount
            )
            .presentationDetents([.fraction(0.7), .large])
        }
        .confirmationModal($confirmation)
        .feedbackToast($toastMessage)
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && viewModel.article == nil,
                message: "Loading..."
            )
        }
        .observeThread(id: articleId) { snapshot in
            if let resolved = snapshot.serverID, viewModel.resolvedID != resolved { viewModel.resolvedID = resolved }
            let previousDelivery = delivery
            delivery = snapshot
            if viewModel.comments != snapshot.comments { viewModel.comments = snapshot.comments }
            Task {
                await viewModel.refreshIssueLinksAfterCommentDelivery(from: previousDelivery, to: snapshot)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .syncEngineDidChangeData).receive(on: DispatchQueue.main)) { _ in
            Task {
                await viewModel.loadIssueLinks()
                await viewModel.relationDidChange()
            }
        }
        .task {
            viewModel.articleStore = articleStore
            viewModel.dataSources = dataSources
            await viewModel.loadArticle()
        }
    }

    private var deleteConfirmation: ConfirmationRequest {
        ConfirmationRequest(
            title: "Delete Article",
            message: "Are you sure you want to delete this article? This action cannot be undone.",
            confirmLabel: "Delete",
            role: .destructive
        ) {
            Task {
                if await viewModel.deleteArticle() {
                    dismiss()
                }
            }
        }
    }

    // MARK: - Toolbar title

    private var toolbarTitle: String {
        // Negative ids are device-local rows with no server identity — not a
        // number to surface.
        viewModel.article?.title ?? initialTitle.flatMap { $0.isEmpty ? nil : $0 } ?? (articleId > 0 ? "#\(articleId)" : "Article")
    }

    private var editTitleAction: (() -> Void)? {
        guard viewModel.article?.origin == .manual else { return nil }
        return {
            guard let article = viewModel.article else { return }
            viewModel.replyBody = article.title
            viewModel.editingMode = .title
        }
    }

    // MARK: - Site display name

    private func siteDisplayName(for article: Article) -> String? {
        if let siteName = article.meta?.siteName, !siteName.isEmpty {
            return siteName
        }
        guard let url = URL(string: article.meta?.originalUrl ?? ""),
              let host = url.host else {
            return nil
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

}
