import Foundation

/// 詳細画面と情報シートで、保存先や接続によって失敗する操作。
/// コピーやリンク先への移動は端末内で済むので含めない。
nonisolated enum IssueDetailAction: CaseIterable {
    case bookmark
    case newTask
    case convert
    case addChild
    case editTitle
    case editBody
    case labels
    case projects
    case links
    case promoteToTask
    case delete
    case addComment
    case editComment
    case deleteComment
}

/// いまの保存先と接続では必ず失敗するため、無効にする操作。
/// 根拠は `DataSources/` の実装。保存先の対応範囲を変えたらここも更新する。
nonisolated extension Set where Element == IssueDetailAction {
    /// 端末への保存で完了するコメントの追加と編集以外は、サーバーが要る。
    private static var serverOnly: Self {
        Set(IssueDetailAction.allCases).subtracting([.addComment, .editComment])
    }

    /// Memo は本文・コメント・ブックマーク・削除を端末に保存する。
    static func unavailableForMemo(isOffline: Bool) -> Self {
        isOffline ? [.labels, .projects, .links, .promoteToTask] : []
    }

    static func unavailableForTask(isReadOnly: Bool) -> Self {
        isReadOnly ? serverOnly : []
    }

    /// Standalone の記事は保存・閲覧・削除と、共通の Label・Link だけに対応する。
    static func unavailableForArticle(isReadOnly: Bool, appMode: AppMode) -> Self {
        if appMode == .standalone {
            return [.bookmark, .editTitle, .editBody, .addComment, .editComment, .deleteComment]
        }
        return isReadOnly ? serverOnly : []
    }

    /// Template は端末に保存しない。
    static func unavailableForTemplate(isOffline: Bool) -> Self {
        isOffline ? serverOnly : []
    }
}
