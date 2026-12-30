import SwiftUI

/// 画面上部に一時表示する共通フィードバック。
struct FeedbackToast: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityAddTraits(.isStaticText)
    }
}

private struct FeedbackToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let message { FeedbackToast(message: message) }
            }
            .animation(.easeInOut(duration: 0.2), value: message)
            .task(id: message) {
                guard message != nil else { return }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { return }
                message = nil
            }
    }
}

extension View {
    /// `message` を設定すると `FeedbackToast` を出し、少し待って自動で消す。
    func feedbackToast(_ message: Binding<String?>) -> some View {
        modifier(FeedbackToastModifier(message: message))
    }
}

/// 一覧・詳細画面で共有するローディングオーバーレイ。
struct LoadingOverlay: View {
    let isPresented: Bool
    let message: String

    var body: some View {
        if isPresented {
            ProgressView(message)
                .foregroundColor(.textSecondary)
        }
    }
}
