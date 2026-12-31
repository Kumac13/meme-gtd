import SwiftUI
import UIKit

/// 一覧と詳細で共有する、引っ張って更新の手順。
enum IssueRefresh {
    /// 同期 → 取得 → 反映の順に行い、最後に返す触覚を決める。
    /// 同期と取得の両方が成功したときだけ `.success` になる。
    static func run<Value>(
        minimumDuration: TimeInterval = 0.75,
        sync: (() async -> SyncSummary)?,
        fetch: () async -> Value?,
        apply: (Value) -> Void
    ) async -> UINotificationFeedbackGenerator.FeedbackType {
        let start = Date()
        let summary = await sync?()
        let value = await fetch()

        let remaining = minimumDuration - Date().timeIntervalSince(start)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }

        guard let value else { return .error }
        apply(value)
        return summary?.errors.isEmpty == false ? .error : .success
    }
}

private struct IssueRefreshModifier<Value>: ViewModifier {
    let scheduler: SyncScheduler?
    let fetch: @MainActor () async -> Value?
    let apply: @MainActor (Value) -> Void

    func body(content: Content) -> some View {
        content.refreshable {
            // 更新中の再描画で refreshable の Task が取り消されても、取得を最後まで続ける。
            await Task { @MainActor in
                HapticManager.impact(.medium)
                let feedback = await IssueRefresh.run(
                    sync: scheduler.map { scheduler in { await scheduler.refresh() } },
                    fetch: fetch,
                    apply: apply
                )
                HapticManager.notification(feedback)
            }.value
        }
    }
}

extension View {
    /// 詳細用。`fetch` は失敗したら nil を返し、`apply` は更新表示の最短時間が過ぎてから呼ばれる。
    func issueRefreshable<Value>(
        scheduler: SyncScheduler?,
        fetch: @escaping @MainActor () async -> Value?,
        apply: @escaping @MainActor (Value) -> Void
    ) -> some View {
        modifier(IssueRefreshModifier(scheduler: scheduler, fetch: fetch, apply: apply))
    }

    /// 一覧用。`action` は取得と反映を行い、取得できたかを返す。
    func issueListRefreshable(
        scheduler: SyncScheduler? = nil,
        action: @escaping @MainActor () async -> Bool
    ) -> some View {
        issueRefreshable(scheduler: scheduler, fetch: { await action() ? true : nil }, apply: { _ in })
    }
}
