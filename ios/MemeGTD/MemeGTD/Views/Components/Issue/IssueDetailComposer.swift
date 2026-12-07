import Combine
import SwiftUI

@MainActor
final class IssueReplyDraft: ObservableObject {
    @Published var text = ""
}

// The editor observes the draft; the thread observes only persisted changes.
struct IssueDetailComposer: View {
    @ObservedObject var draft: IssueReplyDraft
    @ObservedObject var imageAttachment: ImageAttachmentCoordinator
    let placeholder: String
    let disabled: Bool
    let submitting: Bool
    let notice: String?
    let onDismissNotice: () -> Void
    let onExpand: () -> Void
    let onSubmit: () -> Void

    var body: some View {
        FloatingComposer(
            text: $draft.text,
            placeholder: placeholder,
            disabled: disabled,
            submitting: submitting,
            notice: notice,
            onDismissNotice: onDismissNotice,
            onAttachImage: imageAttachment.presentImagePicker,
            isUploadingImage: imageAttachment.isUploading,
            onExpand: onExpand,
            onSubmit: onSubmit
        )
        .imageAttachmentPresentation(coordinator: imageAttachment, text: $draft.text)
    }
}
