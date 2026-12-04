import SwiftUI

struct IssueListSwitcher: View {
    static let height: CGFloat = 44

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: AppTab
    var onCreate: (() -> Void)? = nil

    var body: some View {
        GlassEffectContainer {
            controls
        }
        .padding(.horizontal, 12)
    }

    private var controls: some View {
        IssueFooterLayout(columns: onCreate == nil ? 3 : 4) {
            HStack(spacing: 0) {
                tab(.memos, "Memo", "doc.text")
                tab(.tasks, "Task", "checklist")
                tab(.articles, "Article", "doc.richtext")
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isTabBar)

            if let onCreate {
                Button(action: onCreate) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .glassEffect(.regular.tint(Color.accent).interactive(), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Create new item")
                .transition(.scale(scale: 0.5))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: onCreate != nil)
    }

    private func tab(_ tab: AppTab, _ title: String, _ symbol: String) -> some View {
        Button {
            guard selection != tab else { return }
            selection = tab
        } label: {
            Image(systemName: symbol)
        }
        .buttonStyle(IssueTabStyle(selected: selection == tab))
        .accessibilityLabel(title)
        .accessibilityAddTraits(selection == tab ? .isSelected : [])
        .frame(maxWidth: .infinity)
    }
}

/// 追加ボタンの出入りでも既存の3ボタンの位置を連続的に補間する。
private struct IssueFooterLayout: Layout {
    var columns: CGFloat
    var animatableData: CGFloat {
        get { columns }
        set { columns = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.replacingUnspecifiedDimensions().width, height: IssueListSwitcher.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = bounds.width / columns
        guard let tabs = subviews.first else { return }
        tabs.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                   proposal: ProposedViewSize(width: 3 * width, height: bounds.height))
        if subviews.count == 2 {
            // 3列から動き始める瞬間も、Articleのタップ領域の外に＋を置く。
            let center = max(bounds.width * 7 / 8, width * 2.5 + 48)
            subviews[1].place(at: CGPoint(x: bounds.minX + center, y: bounds.midY),
                              anchor: .center, proposal: .unspecified)
        }
    }
}

private struct IssueTabStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let highlighted = selected || configuration.isPressed
        return configuration.label
            .font(.system(size: 18, weight: highlighted ? .bold : .regular))
            .foregroundStyle(highlighted ? Color.textPrimary : Color.textSecondary)
            .frame(width: 48, height: 32)
            .glassEffect(
                selected ? .regular.tint(.secondary.opacity(0.16)).interactive() : .identity,
                in: Capsule()
            )
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .frame(height: IssueListSwitcher.height)
            .background {
                // 背後の本文はアイコンの直下だけぼかし、列全体に帯を敷かない。
                Rectangle().fill(.regularMaterial)
                    .mask {
                        RadialGradient(colors: [.black, .clear], center: .center,
                                       startRadius: 12, endRadius: 24)
                    }
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .transaction { $0.animation = nil }
    }
}
