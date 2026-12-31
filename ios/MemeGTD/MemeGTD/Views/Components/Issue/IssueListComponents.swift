import SwiftUI
import UIKit

/// 上端から並ぶ標準的な Issue 一覧。
/// Memo は下端基準の timeline なので、このコンテナではなく周辺部品だけを共有する。
/// 続きの読み込みと、読み込みの失敗の表示も所有する。
struct StandardIssueList<ViewModel: IssueListStateProviding, Item: Identifiable, RowContent: View>: View {
    @ObservedObject var viewModel: ViewModel
    let items: [Item]
    var onSelect: ((Item) -> Void)? = nil
    var showsInsetDividers = true
    @ViewBuilder let rowContent: (Item) -> RowContent

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                IssueListLoadError(message: viewModel.loadError)

                ForEach(items) { item in
                    if let onSelect {
                        Button {
                            HapticManager.selection()
                            onSelect(item)
                        } label: {
                            rowContent(item).padding(.horizontal, 16)
                        }
                        .buttonStyle(.plain)
                    } else {
                        rowContent(item)
                    }

                    if showsInsetDividers {
                        Divider().padding(.horizontal, 16)
                    }
                }

                if viewModel.hasMore {
                    if let message = viewModel.loadMoreError {
                        IssueListLoadError(message: message)
                            .padding(.bottom, 12)
                            // 画面の外に出たら読み込み表示に戻し、もう一度末尾まで来たときに読み直す。
                            .onDisappear { viewModel.loadMoreError = nil }
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .onAppear {
                                Task { await viewModel.loadMore() }
                            }
                            // 読み直しや追加のあとも末尾が見えていれば、続きを読み込む。
                            .id(LoadMoreID(generation: viewModel.loads.generation, count: viewModel.items.count))
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectStyle(.soft, for: .vertical)
    }
}

private struct LoadMoreID: Hashable {
    let generation: Int
    let count: Int
}

/// 一覧の読み込みに失敗したときの案内。0件の一覧と区別する。
struct IssueListLoadError: View {
    let message: String?

    var body: some View {
        if let message { CreateIssueErrorBanner(message: message) }
    }
}

/// 一覧上部に置く filter pill 群の共通レイアウト。
struct IssueListFilterBar<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 8) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// 検索中は非表示になる標準の作成ボタン領域。
struct IssueListCreateBar: View {
    let isSearching: Bool
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        HStack {
            Spacer()
            FloatingCreateButton(disabled: disabled, action: action)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .opacity(isSearching ? 0 : 1)
        .allowsHitTesting(!isSearching)
    }
}

/// 検索・filter 結果をコピーする toolbar action。
struct IssueListExportButton<ViewModel: IssueListFiltering>: View {
    @ObservedObject var viewModel: ViewModel
    let action: () -> Void

    var body: some View {
        if !viewModel.items.isEmpty && viewModel.hasActiveFilters {
            Button {
                HapticManager.impact(.light)
                action()
            } label: {
                if viewModel.isExporting {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 14))
                        .foregroundColor(Color(.systemGray))
                }
            }
            .disabled(viewModel.isExporting)
        }
    }
}

private struct IssueListSearchLifecycleModifier: ViewModifier {
    let isSearching: Bool

    func body(content: Content) -> some View {
        content.onChange(of: isSearching) { _, newValue in
            guard !newValue else { return }
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil,
                from: nil,
                for: nil
            )
        }
    }
}

private struct IssueListCopyModifier<ViewModel: IssueListFiltering>: ViewModifier {
    @Binding var isPresented: Bool
    @ObservedObject var viewModel: ViewModel

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) {
                CopyOptionsSheet(
                    isPresented: $isPresented,
                    isExporting: viewModel.isExporting,
                    onCopyResults: { copy(includeComments: false) },
                    onCopyWithComments: { copy(includeComments: true) }
                )
                .presentationDetents([.height(220)])
            }
            .overlay(alignment: .top) {
                if viewModel.showCopiedFeedback {
                    FeedbackToast(message: "Copied!")
                }
            }
            .animation(.easeInOut(duration: 0.2), value: viewModel.showCopiedFeedback)
    }

    private func copy(includeComments: Bool) {
        isPresented = false
        Task { await viewModel.exportAndCopy(includeComments: includeComments) }
    }
}

extension View {
    /// 検索・filter 結果のコピーの選択シートと、完了の通知。
    func issueListCopy<ViewModel: IssueListFiltering>(
        isPresented: Binding<Bool>, viewModel: ViewModel
    ) -> some View {
        modifier(IssueListCopyModifier(isPresented: isPresented, viewModel: viewModel))
    }

    func issueListSearchLifecycle(isSearching: Bool) -> some View {
        modifier(IssueListSearchLifecycleModifier(isSearching: isSearching))
    }
}
