import SwiftUI

extension View {
    /// 詳細画面で失敗した操作のエラー。
    /// シートが出ている間は親画面の alert を表示できず、閉じた後も出ないまま残る。
    /// 上に何か出ている間は待ち、閉じ切ってから表示する。画面側でシートの状態を渡す必要はない。
    func issueDetailErrorAlert(_ error: Binding<String?>) -> some View {
        modifier(IssueDetailErrorAlert(error: error))
    }
}

private struct IssueDetailErrorAlert: ViewModifier {
    @Binding var error: String?
    @State private var isShown = false
    @State private var probe = PresentationProbe()

    func body(content: Content) -> some View {
        content
            .background { PresentationProbeView(probe: probe).frame(width: 0, height: 0).accessibilityHidden(true) }
            .alert("Could not complete the action", isPresented: Binding(
                get: { isShown && error != nil },
                set: { if !$0 { error = nil; isShown = false } }
            )) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
            .task(id: error) {
                guard error != nil else {
                    isShown = false
                    return
                }
                if !isShown, await probe.waitUntilUncovered() { isShown = true }
            }
    }
}

/// 画面の上にシート・確認・メニューが出ているかを UIKit から調べる。
/// SwiftUI では、閉じるアニメーションの終わりをシートごとの `onDismiss` でしか知れない。
@MainActor
private final class PresentationProbe {
    weak var view: UIView?

    private var isCovered: Bool {
        guard let view, view.window != nil else { return true }
        var responder: UIResponder? = view
        while let current = responder {
            // 親の階層が出しているものも返る。
            if let controller = current as? UIViewController { return controller.presentedViewController != nil }
            responder = current.next
        }
        return true
    }

    /// 画面が空くまで待つ。待つ間に取り消されたら false。
    func waitUntilUncovered() async -> Bool {
        var needsRecheck = false
        while isCovered || needsRecheck {
            // 閉じた直後に onDismiss が出す確認を先に通すため、空いた後もう一度だけ確かめる。
            needsRecheck = isCovered
            do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return false }
        }
        return true
    }
}

private struct PresentationProbeView: UIViewRepresentable {
    let probe: PresentationProbe

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        probe.view = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
