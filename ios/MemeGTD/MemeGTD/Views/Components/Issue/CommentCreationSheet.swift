import SwiftUI

enum CommentCreationKind: String, CaseIterable {
    case task, memo, article

    var menuTitle: String { "Create \(rawValue)" }

    var icon: String {
        switch self {
        case .task: "checkmark.square"
        case .memo: "note.text"
        case .article: "newspaper"
        }
    }

    func initialBody(from bodyMd: String, issueId: Int) -> String {
        switch self {
        case .task:
            let longestRun = bodyMd.split(whereSeparator: { $0 != "`" }).map(\.count).max() ?? 0
            let fence = String(repeating: "`", count: max(3, longestRun + 1))
            return "from: #\(issueId)\n\(fence)md\n\(bodyMd)\n\(fence)"
        case .memo:
            return bodyMd.replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
        case .article:
            return bodyMd
        }
    }
}

struct CommentCreationDraft: Identifiable {
    let id = UUID()
    let kind: CommentCreationKind
    let origin: CommentOrigin
    let bodyMd: String
}

struct CommentCreationSheet: View {
    let draft: CommentCreationDraft
    let onCreated: () -> Void
    let onDismiss: () -> Void

    @EnvironmentObject private var taskStore: TaskStore
    @EnvironmentObject private var articleStore: ArticleStore

    var body: some View {
        let defaults = IssueCreationDefaults(
            bodyMd: draft.kind.initialBody(from: draft.bodyMd, issueId: draft.origin.issueId),
            labelNames: [], projectIds: [], commentOrigin: draft.origin
        )
        switch draft.kind {
        case .task:
            CreateTaskModal(mode: .standard(initialValues: defaults), onCreated: { _ in
                taskStore.needsReload = true
                onCreated()
            },
                            onDismiss: onDismiss)
        case .memo:
            CreateCommentMemoForm(defaults: defaults, onCreated: onCreated, onDismiss: onDismiss)
        case .article:
            CreateArticleModal(initialValues: defaults, onCreated: { _ in
                articleStore.needsReload = true
                onCreated()
            },
                               onDismiss: onDismiss)
        }
    }
}

private struct CreateCommentMemoForm: View {
    let defaults: IssueCreationDefaults
    let onCreated: () -> Void
    let onDismiss: () -> Void

    @EnvironmentObject private var dataSources: DataSourceProvider
    @EnvironmentObject private var memoStore: MemoStore
    @StateObject private var imageAttachment = ImageAttachmentCoordinator()
    @State private var bodyMd: String
    @State private var submitting = false
    @State private var error: String?

    init(defaults: IssueCreationDefaults, onCreated: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.defaults = defaults
        self.onCreated = onCreated
        self.onDismiss = onDismiss
        _bodyMd = State(initialValue: defaults.bodyMd)
    }

    var body: some View {
        VStack(spacing: 0) {
            ModalHeader(title: "New Memo", onDismiss: onDismiss)
            Divider()
            if let error { CreateIssueErrorBanner(message: error) }
            Spacer()
            FloatingComposer(
                text: $bodyMd,
                placeholder: "Write a memo...",
                submitting: submitting,
                onAttachImage: imageAttachment.presentImagePicker,
                isUploadingImage: imageAttachment.isUploading,
                onSubmit: submit
            )
            .padding(16)
        }
        .imageAttachmentPresentation(coordinator: imageAttachment, text: $bodyMd)
    }

    private func submit() {
        submitting = true
        error = nil
        Task {
            defer { submitting = false }
            do {
                _ = try await dataSources.memos.createMemo(
                    CreateMemoRequest(bodyMd: bodyMd, commentOrigin: defaults.commentOrigin)
                )
                memoStore.needsReload = true
                HapticManager.notification(.success)
                onCreated()
            } catch {
                self.error = error.localizedDescription
                HapticManager.notification(.error)
            }
        }
    }
}

extension View {
    func commentCreationSheet(
        draft: Binding<CommentCreationDraft?>, onCreated: @escaping () -> Void
    ) -> some View {
        sheet(item: draft) { item in
            CommentCreationSheet(draft: item, onCreated: {
                draft.wrappedValue = nil
                onCreated()
            }, onDismiss: {
                draft.wrappedValue = nil
            })
            .presentationDetents([.large])
        }
    }
}
