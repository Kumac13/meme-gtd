/// 詳細画面の入力欄で、いま何を編集しているか。`none` は新しいコメントの入力。
enum IssueEditingMode: Equatable {
    case none
    case title
    case body
    case comment(Int)

    /// 入力欄の上に出す案内。
    var notice: String? {
        switch self {
        case .none: nil
        case .title: "Editing title"
        case .body: "Editing body"
        case .comment: "Editing comment"
        }
    }

    var placeholder: String {
        switch self {
        case .none: "Add a comment..."
        case .title: "Edit title..."
        case .body: "Edit body..."
        case .comment: "Edit..."
        }
    }

    /// 送信に必要な操作。保存先と接続で使えないときは入力欄を無効にする。
    var action: IssueDetailAction {
        switch self {
        case .none: .addComment
        case .title: .editTitle
        case .body: .editBody
        case .comment: .editComment
        }
    }
}
