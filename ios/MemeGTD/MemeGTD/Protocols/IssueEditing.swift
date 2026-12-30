import UIKit

/// 詳細画面の編集と送信。4画面の ViewModel が使う。
@MainActor
protocol IssueEditing: ObservableObject {
    var editingMode: IssueEditingMode { get set }
    var replyBody: String { get set }
    var isSubmittingReply: Bool { get set }
    var error: String? { get set }
    /// 編集対象ごとの保存。保存できたら true。
    func saveEdit(_ mode: IssueEditingMode, text: String) async -> Bool
}

extension IssueEditing {
    func beginEditing(_ mode: IssueEditingMode, text: String) {
        replyBody = text
        editingMode = mode
    }

    func cancelEditing() {
        replyBody = ""
        editingMode = .none
    }

    /// 保存できたときだけ編集を終える。失敗時は入力と編集状態を残す。
    func submitEdit() async {
        let mode = editingMode
        let draft = replyBody
        guard mode != .none, await saveEdit(mode, text: draft) else { return }
        finishInput(mode: mode, draft: draft)
    }

    /// 送信中に別の編集へ移っていたら、その入力を消さない。
    func finishInput(mode: IssueEditingMode, draft: String) {
        guard editingMode == mode, replyBody == draft else { return }
        cancelEditing()
    }

    /// 送信を1件ずつ行う。送信中の呼び出しは何もせず false を返す。
    /// - Parameter haptics: 結果を触覚で知らせる。コメントの編集は知らせない。
    func performSubmission(haptics: Bool = true, _ operation: () async throws -> Void) async -> Bool {
        guard !isSubmittingReply else { return false }
        isSubmittingReply = true
        defer { isSubmittingReply = false }
        do {
            try await operation()
            if haptics { HapticManager.notification(.success) }
            return true
        } catch {
            self.error = error.localizedDescription
            if haptics { HapticManager.notification(.error) }
            return false
        }
    }
}
