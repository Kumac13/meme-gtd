import Combine
import SwiftUI

struct MemoDetailView: View {
    @State private var commentCreationDraft: CommentCreationDraft?
    @State private var delivery = ThreadDelivery()
    @State private var detailWidth: CGFloat = 320
    let memoId: Int
    let initialTitle: String?
    let commentId: Int?
    let onMenuTap: () -> Void
    var onNavigateToLinkedIssue: ((Int, String, String, Int?) -> Void)?

    @EnvironmentObject var memoStore: MemoStore
    @EnvironmentObject var dataSources: DataSourceProvider
    @StateObject private var viewModel: MemoDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm: Bool = false
    @StateObject private var linkedIssueNavigation = DeferredSheetActionCoordinator<IssueLink>()
    @State private var showCopiedFeedback: Bool = false
    @State private var editingMemo: Bool = false
    @State private var editingCommentId: Int? = nil
    @State private var imageAttachment = ImageAttachmentCoordinator()
    @State private var createTaskMode: CreateTaskMode? = nil

    init(memoId: Int, initialTitle: String? = nil, commentId: Int? = nil, onMenuTap: @escaping () -> Void, onNavigateToLinkedIssue: ((Int, String, String, Int?) -> Void)? = nil) {
        self.memoId = memoId
        self.initialTitle = initialTitle
        self.commentId = commentId
        self.onMenuTap = onMenuTap
        self.onNavigateToLinkedIssue = onNavigateToLinkedIssue
        self._viewModel = StateObject(wrappedValue: MemoDetailViewModel(memoId: memoId))
    }

    var body: some View {
        IssueDetailScrollShell(
            policy: IssueDetailScrollPolicy(initialPosition: .bottom),
            isContentReady: viewModel.memo != nil,
            targetCommentId: commentId,
            isTargetCommentReady: viewModel.comments.contains { $0.id == commentId }
        ) { scrollActions in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if !delivery.historyAvailable {
                        Text("Earlier replies have not been downloaded.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let memo = viewModel.memo {
                        let issueReferenceTitles = viewModel.issueReferenceTitles
                        let allItems = buildTimelineItems(memo: memo, comments: viewModel.comments)

                        ForEach(Array(allItems.enumerated()), id: \.element.id) { index, item in
                            VStack(spacing: 0) {
                                let previousItem = index > 0 ? allItems[index - 1] : nil

                                let currentBucket = TimelineHelpers.getTimelineDateBucket(iso: item.createdAt)
                                let previousBucket = previousItem.map { TimelineHelpers.getTimelineDateBucket(iso: $0.createdAt) }
                                let bucketChanged = previousBucket == nil || currentBucket != previousBucket

                                if bucketChanged {
                                    TimelineDateHeader(bucket: currentBucket)
                                }

                                let showTimestamp = bucketChanged || TimelineHelpers.shouldShowGapTimestamp(
                                    previousIso: previousItem?.createdAt,
                                    currentIso: item.createdAt
                                )

                                if showTimestamp {
                                    TimelineTimestamp(text: TimelineHelpers.formatTimelineTime(iso: item.createdAt))
                                }

                                if let activity = item.activity {
                                    ActivityItemView(
                                        activity: activity, issueId: viewModel.relationIssueId,
                                        isLast: index == allItems.count - 1, issueLinks: viewModel.issueLinks,
                                        onOriginCommentTap: scrollActions.scrollToComment
                                    )
                                } else {
                                    ThreadItem(
                                        bodyMd: item.bodyMd,
                                        pending: item.commentId.map(delivery.pendingComments.contains) ?? delivery.parentPending,
                                        labels: nil,
                                        onEdit: {
                                            viewModel.replyBody = item.bodyMd
                                            if item.isOriginal {
                                                editingMemo = true
                                                editingCommentId = nil
                                            } else {
                                                editingMemo = false
                                                editingCommentId = item.commentId
                                            }
                                        },
                                        onDelete: {
                                            if item.isOriginal {
                                                showDeleteConfirm = true
                                            } else {
                                                Task { await viewModel.deleteComment(item.commentId!) }
                                            }
                                        },
                                        onCopy: {
                                            UIPasteboard.general.string = item.bodyMd
                                            HapticManager.notification(.success)
                                        },
                                        commentQuote: item.commentId.map { _ in
                                            CommentQuote(bodyMd: item.bodyMd, issueId: memo.id)
                                        },
                                        onCreateFromComment: item.commentId.map { commentId in
                                            { kind in
                                                commentCreationDraft = CommentCreationDraft(
                                                    kind: kind,
                                                    origin: CommentOrigin(issueId: memo.id, commentId: commentId),
                                                    bodyMd: item.bodyMd
                                                )
                                            }
                                        },
                                        onIssueTap: { id, type in
                                            onNavigateToLinkedIssue?(id, type, "", nil)
                                        },
                                        issueReferenceTitles: issueReferenceTitles
                                    )
                                }
                            }
                            .id(item.id)
                        }
                    }

                    IssueDetailBottomAnchor(height: 1)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .refreshable {
                await withCheckedContinuation { continuation in
                    Task { @MainActor in
                        HapticManager.impact(.medium)

                        let start = Date()
                        let result = await viewModel.fetchMemo()

                        let elapsed = Date().timeIntervalSince(start)
                        let remaining = 0.75 - elapsed
                        if remaining > 0 {
                            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
                        }

                        if let (memo, comments) = result {
                            viewModel.applyMemo(memo, comments: comments)
                        }
                        HapticManager.notification(.success)
                        continuation.resume()
                    }
                }
            }
            .safeAreaBar(edge: .bottom) {
                IssueDetailComposer(
                    draft: viewModel.replyDraft,
                    imageAttachment: imageAttachment,
                    placeholder: (editingMemo || editingCommentId != nil) ? "Edit..." : "Add a comment...",
                    disabled: viewModel.memo == nil,
                    submitting: viewModel.isSubmittingReply,
                    notice: editingMemo ? "Editing this memo" : editingCommentId != nil ? "Editing this comment" : nil,
                    onDismissNotice: {
                        editingMemo = false
                        editingCommentId = nil
                        viewModel.replyBody = ""
                    },
                    onExpand: {
                        scrollActions.composerDidExpand()
                    },
                    onSubmit: {
                        if editingMemo {
                            Task {
                                guard await viewModel.updateMemo(bodyMd: viewModel.replyBody) else { return }
                                editingMemo = false
                                viewModel.replyBody = ""
                            }
                        } else if let commentId = editingCommentId {
                            Task {
                                guard await viewModel.updateComment(commentId, bodyMd: viewModel.replyBody) else { return }
                                editingCommentId = nil
                                viewModel.replyBody = ""
                            }
                        } else {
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
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { detailWidth = $0 }
        .enableSwipeBack()
        .navigationBarBackButtonHidden(true)
        .toolbar {
            AppToolbar(
                title: memoTitlePreview,
                issueId: viewModel.relationIssueId,
                showsPending: delivery.hasPending,
                onMenuTap: onMenuTap,
                titleLineLimit: 1,
                // 中央のタイトルは左右のナビゲーションボタンの領域を避ける。
                titleMaxWidth: max(0, detailWidth - 144),
                trailing: {
                    Button(action: {
                        HapticManager.impact(.light)
                        linkedIssueNavigation.present()
                    }) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.textPrimary)
                    }
                }
            )
        }
        .alert("Could not complete the action", isPresented: Binding(
            get: { viewModel.error != nil },
            set: { if !$0 { viewModel.error = nil } }
        )) { Button("OK") { viewModel.error = nil } } message: { Text(viewModel.error ?? "") }
        .navigationBarTitleDisplayMode(.inline)
        .commentCreationSheet(draft: $commentCreationDraft) {
            Task { await viewModel.loadMemo() }
        }
        .sheet(
            isPresented: $linkedIssueNavigation.isPresented,
            onDismiss: {
                linkedIssueNavigation.performPending { link in
                    let target = link.targetIssue
                    let commentId = link.originIssueId == target.id ? link.originCommentId : nil
                    onNavigateToLinkedIssue?(target.id, target.type, target.title, commentId)
                }
            }
        ) {
            IssueInfoSheet(
                viewModel: viewModel,
                showCopiedFeedback: $showCopiedFeedback,
                bookmarkProvider: viewModel,
                linkProvider: viewModel,
                copyProvider: viewModel,
                jsonCopyProvider: viewModel,
                onPromoteToTask: {
                    let fallback = viewModel.memo?.bodyMd ?? ""
                    Task { @MainActor in
                        var resolvedBody = fallback
                        var initialLabelNames: [String] = []
                        var initialProjectIds: [Int] = []
                        var carriedLinks: [PendingLink] = []
                        do {
                            let preview: PromotePreviewResponse = try await viewModel.promotePreview()
                            resolvedBody = preview.bodyMd
                            initialLabelNames = preview.labels
                            initialProjectIds = preview.projectIds
                            carriedLinks = preview.linkedIssues.compactMap { link in
                                guard let linkType = LinkType(rawValue: link.linkType) else { return nil }
                                return PendingLink(
                                    targetIssueId: link.targetIssue.id,
                                    linkType: linkType,
                                    title: link.targetIssue.type == "memo" ? TargetIssue.memoPreview(link.targetIssue.title) : link.targetIssue.title
                                )
                            }
                        } catch {
                            // Fall back to raw memo body on preview failure
                        }
                        // Show the derived_from link to the source memo as a regular pending link
                        // so it appears in the Links picker alongside the carried-over links.
                        let memoTitleSnippet: String = {
                            let body = viewModel.memo?.bodyMd ?? resolvedBody
                            let snippet = TargetIssue.memoPreview(body)
                            return snippet.isEmpty ? "Memo #\(viewModel.relationIssueId)" : snippet
                        }()
                        let derivedFromLink = PendingLink(
                            targetIssueId: viewModel.relationIssueId,
                            linkType: .derivedFrom,
                            title: memoTitleSnippet,
                            isPromotion: true
                        )
                        createTaskMode = CreateTaskMode(kind: .promoteFromMemo(
                            memoId: viewModel.relationIssueId,
                            memoBody: resolvedBody,
                            initialLabelNames: initialLabelNames,
                            initialProjectIds: initialProjectIds,
                            initialLinks: [derivedFromLink] + carriedLinks
                        ))
                    }
                },
                onNavigateToIssue: { target in
                    linkedIssueNavigation.requestAfterDismiss(target)
                }
            )
            .presentationDetents([.fraction(0.6), .large])
        }
        .sheet(item: $createTaskMode) { mode in
            CreateTaskModal(
                mode: mode.kind,
                onCreated: { _ in
                    createTaskMode = nil
                    Task { await viewModel.loadMemo() }
                },
                onDismiss: { createTaskMode = nil }
            )
            .presentationDetents([.large])
        }
        .alert("Delete Memo", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task {
                    if await viewModel.deleteMemo() {
                        dismiss()
                    }
                }
            }
        } message: {
            Text("Are you sure you want to delete this memo? This action cannot be undone.")
        }
        .overlay {
            LoadingOverlay(
                isPresented: viewModel.isLoading && viewModel.memo == nil,
                message: "Loading..."
            )
        }
        .observeThread(id: memoId) { snapshot in
            let previousDelivery = delivery
            delivery = snapshot
            if viewModel.comments != snapshot.comments { viewModel.comments = snapshot.comments }
            Task {
                await viewModel.refreshIssueLinksAfterCommentDelivery(from: previousDelivery, to: snapshot)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .syncEngineDidChangeData).receive(on: DispatchQueue.main)) { _ in
            Task {
                await viewModel.reloadSyncedBody()
                await viewModel.loadIssueLinks()
                await viewModel.relationDidChange()
            }
        }
        .task {
            viewModel.memoStore = memoStore
            viewModel.dataSources = dataSources
            await viewModel.loadMemo()
        }
    }

    // MARK: - Title preview

    private var memoTitlePreview: String {
        if let memo = viewModel.memo {
            return Memo.detailTitle(from: memo.bodyMd)
        }
        return initialTitle ?? "Memo"
    }

    // MARK: - Build unified timeline items

    private func buildTimelineItems(memo: Memo, comments: [Comment]) -> [ThreadTimelineItem] {
        var items: [ThreadTimelineItem] = []

        items.append(ThreadTimelineItem(
            id: "memo-\(memo.id)",
            bodyMd: memo.bodyMd,
            createdAt: memo.createdAt,
            labels: memo.labels,
            isOriginal: true,
            commentId: nil
        ))

        for comment in comments {
            items.append(ThreadTimelineItem(
                id: "comment-\(comment.id)",
                bodyMd: comment.bodyMd,
                createdAt: comment.createdAt,
                labels: nil,
                isOriginal: false,
                commentId: comment.id
            ))
        }

        for activity in viewModel.activityLogs {
            items.append(ThreadTimelineItem(
                id: "activity-\(activity.id)", bodyMd: "", createdAt: activity.occurredAt,
                labels: nil, isOriginal: false, commentId: nil, activity: activity
            ))
        }
        return items.sorted { $0.createdAt < $1.createdAt }
    }
}

// MARK: - Thread timeline item

private struct ThreadTimelineItem: Identifiable {
    let id: String
    let bodyMd: String
    let createdAt: String
    let labels: [String]?
    let isOriginal: Bool
    let commentId: Int?
    var activity: ActivityLogEntry? = nil
}
