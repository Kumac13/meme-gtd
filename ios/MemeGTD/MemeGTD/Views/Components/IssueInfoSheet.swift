import SwiftUI

struct IssueInfoSheet<VM: IssueMetadataProvider>: View {
    @ObservedObject var viewModel: VM
    var bookmarkProvider: (any IssueBookmarkProvider)?
    var linkProvider: (any IssueLinkProvider)?
    let copyProvider: any IssueCopyProvider
    var jsonCopyProvider: (any IssueJSONCopyProvider)? = nil
    /// いまの保存先と接続では失敗するため無効にする操作。コピーとリンク先への移動は常に使える。
    var disabledActions: Set<IssueDetailAction> = []
    /// コピーに成功したとき。シートは直後に閉じるので、完了は親画面で知らせる。
    let onCopied: () -> Void
    var onEditTitle: (() -> Void)?
    var onDelete: (() -> Void)?
    var onNewTask: (() -> Void)?
    var onAddChild: (() -> Void)?
    var onArchiveToArticle: (() -> Void)?
    var onTransferToMemo: (() -> Void)?
    var onPromoteToTask: (() -> Void)?
    var onNavigateToIssue: ((IssueLink) -> Void)?
    var labelCountKeyPath: KeyPath<IssueLabel, Int> = \.memoCount
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showLabelPicker = false
    @State private var showProjectPicker = false
    @State private var showLinkPicker = false
    @State private var changingLinkIDs: Set<Int> = []
    @State private var linkUpdateError: String?
    @State private var selectedLabelNames: Set<String> = []
    @State private var selectedProjectIds: Set<Int> = []

    /// シートを閉じて、続きを親画面に任せる行。
    private func closingRow(
        _ title: String,
        icon: String,
        requires requiredAction: IssueDetailAction,
        action: @escaping () -> Void
    ) -> some View {
        IssueInfoRow(disabled: disabledActions.contains(requiredAction), action: {
            dismiss()
            action()
        }) {
            IssueInfoIconLabel(title: title, icon: icon)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ModalHeader(title: "Details", onDismiss: {
                HapticManager.impact(.light)
                dismiss()
            })
            .fixedSize(horizontal: false, vertical: true)

            Divider()

            // 操作一覧だけをスクロールさせ、ヘッダーは常に画面内に固定する。
            ScrollView {
                VStack(spacing: 0) {
                    // Bookmark
                    if let bookmarkProvider {
                        IssueInfoRow(disabled: bookmarkProvider.isBookmarking || disabledActions.contains(.bookmark), action: {
                            Task { await bookmarkProvider.toggleBookmark() }
                        }) {
                            IssueInfoIconLabel(
                                title: "Bookmark",
                                icon: bookmarkProvider.isBookmarked ? "bookmark.fill" : "bookmark",
                                iconColor: bookmarkProvider.isBookmarked ? .accent : .textSecondary,
                                iconSize: 18
                            )
                        }
                        IssueInfoDivider()
                    }

                    // New Task (optional, for tasks)
                    if let onNewTask {
                        closingRow("New Task", icon: "plus.square", requires: .newTask, action: onNewTask)
                        IssueInfoDivider()
                    }

                    if let onArchiveToArticle {
                        closingRow("Archive to Article", icon: "archivebox", requires: .convert, action: onArchiveToArticle)
                        IssueInfoDivider()
                    }
                    if let onTransferToMemo {
                        closingRow("Transfer to Memo", icon: "note.text", requires: .convert, action: onTransferToMemo)
                        IssueInfoDivider()
                    }

                    // Add Child (optional, for tasks)
                    if let onAddChild {
                        closingRow("Add Child", icon: "arrow.turn.down.right", requires: .addChild, action: onAddChild)
                        IssueInfoDivider()
                    }

                    // Edit Title (optional)
                    if let onEditTitle {
                        IssueInfoRow(disabled: disabledActions.contains(.editTitle), action: {
                            dismiss()
                            onEditTitle()
                        }) {
                            IssueInfoEditLabel(title: "Title")
                        }
                        IssueInfoDivider()
                    }

                    // Labels
                    IssueInfoRow(disabled: disabledActions.contains(.labels), action: {
                        selectedLabelNames = Set(viewModel.issueLabels)
                        showLabelPicker = true
                    }) {
                        VStack(alignment: .leading, spacing: 0) {
                            IssueInfoEditLabel(title: "Labels")

                            if !viewModel.issueLabels.isEmpty {
                                FlowLayout(spacing: 6) {
                                    ForEach(viewModel.issueLabels, id: \.self) { name in
                                        Text(name)
                                            .font(.system(size: 12, weight: .medium))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(LabelColorHelper.bgColor(for: name))
                                            .foregroundColor(LabelColorHelper.textColor(for: name))
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(.top, 8)
                            } else {
                                IssueInfoNoneLabel()
                            }
                        }
                    }

                    IssueInfoDivider()

                    // Projects
                    IssueInfoRow(disabled: disabledActions.contains(.projects), action: {
                        selectedProjectIds = Set(viewModel.associatedProjects.map(\.id))
                        showProjectPicker = true
                    }) {
                        VStack(alignment: .leading, spacing: 0) {
                            IssueInfoEditLabel(title: "Projects")

                            if !viewModel.associatedProjects.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(viewModel.associatedProjects) { project in
                                        Text(project.name)
                                            .font(.system(size: 13))
                                            .foregroundColor(.textSecondary)
                                    }
                                }
                                .padding(.top, 6)
                            } else {
                                IssueInfoNoneLabel()
                            }
                        }
                    }

                    IssueInfoDivider()

                    // Links
                    if let linkProvider {
                    VStack(alignment: .leading, spacing: 0) {
                        Button(action: { showLinkPicker = true }) {
                            IssueInfoEditLabel(title: "Links")
                        }
                        .disabled(disabledActions.contains(.links))

                        if !linkProvider.issueLinks.isEmpty || !linkProvider.urlLinks.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(linkProvider.issueLinks) { link in
                                    HStack(spacing: 8) {
                                        Button(action: {
                                            if let onNavigateToIssue {
                                                onNavigateToIssue(link)
                                            } else {
                                                dismiss()
                                            }
                                        }) {
                                            HStack(spacing: 6) {
                                                Image(systemName: link.iconName)
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundColor(.textPrimary)
                                                    .frame(width: 12)
                                                    .accessibilityHidden(true)

                                                IssueTypeBadge(type: link.targetIssue.type)

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(link.targetIssue.displayTitle)
                                                        .font(.system(size: 13))
                                                        .foregroundColor(.textPrimary)
                                                        .lineLimit(1)
                                                    if let commentId = link.originCommentId {
                                                        Text(commentId > 0
                                                             ? "From comment #\(commentId)" : "From comment")
                                                            .font(.caption)
                                                            .foregroundStyle(Color.textSecondary)
                                                    }
                                                }
                                            }
                                        }
                                        .accessibilityValue(link.displayLabel)
                                        Spacer()
                                        if !disabledActions.contains(.links) {
                                            linkActions(link, provider: linkProvider)
                                        }
                                    }
                                }

                                ForEach(linkProvider.urlLinks) { urlLink in
                                    Button(action: {
                                        if let url = URL(string: urlLink.url) {
                                            openURL(url)
                                        }
                                    }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "link")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundColor(.accent)
                                                .frame(width: 12)

                                            Text(urlLink.displayLabel)
                                                .font(.system(size: 13))
                                                .foregroundColor(.accent)
                                                .lineLimit(1)

                                            Image(systemName: "arrow.up.right")
                                                .font(.system(size: 9, weight: .medium))
                                                .foregroundColor(.accent)
                                        }
                                    }
                                }
                            }
                            .padding(.top, 6)
                        } else {
                            IssueInfoNoneLabel()
                        }
                    }
                    .issueInfoRowPadding()

                    IssueInfoDivider()
                    }

                    // Copy All Contents
                    IssueInfoRow(action: {
                        if copyProvider.copyAllContents() { onCopied() }
                        dismiss()
                    }) {
                        IssueInfoIconLabel(title: "Copy All Contents", icon: "doc.on.doc")
                    }

                    if let jsonCopyProvider {
                        IssueInfoDivider()
                        IssueInfoRow(action: {
                            if jsonCopyProvider.copyAllContentsWithJSON() { onCopied() }
                            dismiss()
                        }) {
                            IssueInfoIconLabel(title: "Copy All Contents with JSON", icon: "curlybraces.square")
                        }
                    }

                    // Promote to Task (optional, for memos)
                    if let onPromoteToTask {
                        IssueInfoDivider()
                        closingRow("Promote to Task", icon: "arrow.up.forward.square", requires: .promoteToTask, action: onPromoteToTask)
                    }

                    // Delete (optional)
                    if let onDelete {
                        IssueInfoDivider()
                        IssueInfoRow(disabled: disabledActions.contains(.delete), action: {
                            dismiss()
                            onDelete()
                        }) {
                            IssueInfoIconLabel(title: "Delete", icon: "trash", titleColor: .red, iconColor: .red)
                        }
                    }
                }
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(.systemBackground))
        .alert("Could not change link type", isPresented: Binding(
            get: { linkUpdateError != nil },
            set: { if !$0 { linkUpdateError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(linkUpdateError ?? "")
        }
        .sheet(isPresented: $showLinkPicker) {
            if let linkProvider {
                IssueLinkPicker(
                    issueTypeLabel: linkProvider.issueTypeLabel,
                    selectedIssues: selectedIssues(for: linkProvider),
                    selectedURLs: linkProvider.urlLinks.map {
                        LinkPickerURLSelection(id: .persisted($0.id), url: $0.url, title: $0.title)
                    },
                    search: { query in await linkProvider.searchIssues(query: query) },
                    addIssue: { item, type in
                        await linkProvider.createIssueLink(targetIssueId: item.id, linkType: type)
                    },
                    removeIssue: { selection in
                        guard case .persisted(let id) = selection.id else { return }
                        await linkProvider.deleteIssueLink(id)
                    },
                    addURL: { url, title in
                        await linkProvider.createUrlLink(url: url, title: title)
                    },
                    removeURL: { selection in
                        guard case .persisted(let id) = selection.id else { return }
                        await linkProvider.deleteUrlLink(id)
                    },
                    onDismiss: { showLinkPicker = false }
                )
                .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showLabelPicker) {
            LabelPickerModal(
                allLabels: viewModel.allLabels,
                selectedNames: $selectedLabelNames,
                onDismiss: { showLabelPicker = false },
                countFor: { $0[keyPath: labelCountKeyPath] },
                onLabelCreated: { newLabel in
                    viewModel.addNewLabel(newLabel)
                    selectedLabelNames.insert(newLabel.name)
                }
            )
            .presentationDetents([.medium, .large])
        }
        .onChange(of: selectedLabelNames) { _, newValue in
            viewModel.confirmLabels(newValue)
        }
        .sheet(isPresented: $showProjectPicker) {
            ProjectPickerModal(
                allProjects: viewModel.allProjects,
                selectedIds: $selectedProjectIds,
                onDismiss: { showProjectPicker = false },
                onConfirm: { ids in
                    viewModel.confirmProjects(ids)
                    showProjectPicker = false
                },
                includeNoProject: .constant(false)
            )
            .presentationDetents([.medium, .large])
        }
    }

    private func linkActions(_ link: IssueLink, provider: any IssueLinkProvider) -> some View {
        Menu {
            Menu("Change type", systemImage: "arrow.trianglehead.clockwise.rotate.90") {
                IssueLinkTypeOptions(
                    issueTypeLabel: provider.issueTypeLabel,
                    selection: link.typeFromCurrentIssue
                ) { type in
                    guard changingLinkIDs.insert(link.id).inserted else { return }
                    Task {
                        defer { changingLinkIDs.remove(link.id) }
                        do {
                            try await provider.updateIssueLink(link.id, linkType: type)
                            HapticManager.notification(.success)
                        } catch {
                            linkUpdateError = error.localizedDescription
                            HapticManager.notification(.error)
                        }
                    }
                }
            }
        } label: {
            if changingLinkIDs.contains(link.id) {
                ProgressView()
            } else {
                Image(systemName: "ellipsis")
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .accessibilityLabel("Actions for \(link.targetIssue.displayTitle)")
        .disabled(changingLinkIDs.contains(link.id))
    }

    private func selectedIssues(
        for provider: any IssueLinkProvider
    ) -> [LinkPickerIssueSelection] {
        provider.issueLinks.map { link in
            LinkPickerIssueSelection(
                id: .persisted(link.id),
                targetIssueId: link.targetIssue.id,
                title: link.targetIssue.displayTitle,
                item: provider.linkedPickerItems.first { $0.id == link.targetIssue.id },
                iconName: link.iconName,
                displayLabel: link.displayLabel
            )
        }
    }

}
