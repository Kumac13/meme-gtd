import Combine
import SwiftUI

@MainActor
final class IssueReplyDraft: ObservableObject {
    @Published var text = ""
}

/// コメントを持つ詳細画面の入力欄。新しいコメントと編集の送信、案内、取り消しを所有する。
// The editor observes the draft; the thread observes only persisted changes.
struct IssueDetailComposer<VM: IssueCommentManaging>: View {
    @ObservedObject private var viewModel: VM
    @ObservedObject private var draft: IssueReplyDraft
    @ObservedObject private var imageAttachment: ImageAttachmentCoordinator
    private let disabled: Bool
    private let onExpand: () -> Void
    private let onCommentPosted: () -> Void

    init(
        viewModel: VM,
        imageAttachment: ImageAttachmentCoordinator,
        disabled: Bool,
        onExpand: @escaping () -> Void,
        onCommentPosted: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.draft = viewModel.replyDraft
        self.imageAttachment = imageAttachment
        self.disabled = disabled
        self.onExpand = onExpand
        self.onCommentPosted = onCommentPosted
    }

    var body: some View {
        FloatingComposer(
            text: $draft.text,
            placeholder: viewModel.editingMode.placeholder,
            disabled: disabled,
            submitting: viewModel.isSubmittingReply,
            notice: viewModel.editingMode.notice,
            onDismissNotice: viewModel.cancelEditing,
            onAttachImage: imageAttachment.presentImagePicker,
            isUploadingImage: imageAttachment.isUploading,
            onExpand: onExpand,
            onSubmit: submit
        )
        .imageAttachmentPresentation(coordinator: imageAttachment, text: $draft.text)
    }

    private func submit() {
        Task {
            if viewModel.editingMode != .none {
                await viewModel.submitEdit()
            } else if await viewModel.addComment() {
                onCommentPosted()
            }
        }
    }
}
