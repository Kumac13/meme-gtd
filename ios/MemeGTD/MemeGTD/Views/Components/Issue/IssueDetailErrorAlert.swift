import SwiftUI

extension View {
    /// 詳細画面で失敗した操作のエラー。
    /// シートが出ている間は親画面の alert を表示できず、閉じた後も出ないまま残る。
    /// `isCovered` の間は待ち、シートが閉じ切ってから表示する。
    func issueDetailErrorAlert(_ error: Binding<String?>, isCovered: Bool) -> some View {
        alert("Could not complete the action", isPresented: Binding(
            get: { error.wrappedValue != nil && !isCovered },
            set: { if !$0 { error.wrappedValue = nil } }
        )) {
            Button("OK") { error.wrappedValue = nil }
        } message: {
            Text(error.wrappedValue ?? "")
        }
    }
}
