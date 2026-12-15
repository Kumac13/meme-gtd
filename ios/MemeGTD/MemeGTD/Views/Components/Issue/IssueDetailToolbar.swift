import SwiftUI

private struct IssueDetailToolbar: ViewModifier {
    let title: String
    let issueId: Int?
    let showsPending: Bool?
    let onMenuTap: () -> Void
    let onInfoTap: () -> Void

    @State private var detailWidth: CGFloat = 320

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { detailWidth = $0 }
            .enableSwipeBack()
            .navigationBarBackButtonHidden(true)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbar(
                    title: title,
                    issueId: issueId,
                    showsPending: showsPending,
                    onMenuTap: onMenuTap,
                    titleLineLimit: 1,
                    // 中央のタイトルは左右のナビゲーションボタンの領域を避ける。
                    titleMaxWidth: max(0, detailWidth - 144),
                    trailing: {
                        Button(action: {
                            HapticManager.impact(.light)
                            onInfoTap()
                        }) {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(.textPrimary)
                        }
                        .accessibilityLabel("Issue info")
                    }
                )
            }
    }
}

extension View {
    func issueDetailToolbar(
        title: String,
        issueId: Int? = nil,
        showsPending: Bool? = nil,
        onMenuTap: @escaping () -> Void,
        onInfoTap: @escaping () -> Void
    ) -> some View {
        modifier(IssueDetailToolbar(
            title: title,
            issueId: issueId,
            showsPending: showsPending,
            onMenuTap: onMenuTap,
            onInfoTap: onInfoTap
        ))
    }
}
