import SwiftUI

struct TaskCell: View {
    let row: TaskHierarchyRow
    var pending = false
    var snippet: String? = nil
    var searchQuery: String? = nil
    let onSelect: () -> Void
    let onToggle: () -> Void

    private var task: TaskItem { row.task }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            IssueCellLayout(title: task.title, pending: pending, snippet: snippet, searchQuery: searchQuery) {
                if row.hasChildren {
                    HStack(spacing: 0) {
                        TaskHierarchyDisclosure(isCollapsed: row.isCollapsed, title: task.title, onToggle: onToggle) {
                            identity
                        }
                        if !task.labels.isEmpty {
                            IssueLabelChips(labels: task.labels)
                                .padding(.horizontal, IssueCellLayoutMetrics.metadataSpacing)
                        }
                        Button(action: onToggle) {
                            identity
                                .hidden()
                                .frame(width: 0)
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                    }
                } else {
                    identity
                }

                if let parentID = row.overflowParentID {
                    Text("Child of #\(parentID)")
                        .font(.system(size: 11))
                        .foregroundColor(.textSecondary)
                }

                if !row.hasChildren && !task.labels.isEmpty {
                    IssueLabelChips(labels: task.labels)
                }
            }
            .padding(.leading, TaskHierarchyGeometry.titleInset(row))

            IssueItemMenu(onOpen: onSelect)
                .padding(.top, 8)
                .accessibilityLabel("More options")
        }
        .background(alignment: .center) {
            // 行を開く操作と、展開・メニューの操作は独立したボタンにする。
            Button(action: onSelect) {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.title)
        }
        .overlayPreferenceValue(TaskHierarchyDisclosureBounds.self) { disclosure in
            TaskHierarchyGuide(row: row, disclosure: disclosure)
        }
        .padding(.horizontal, 16)
        .background(alignment: .bottom) {
            Divider()
        }
    }

    private var identity: some View {
        HStack(spacing: 6) {
            // ローカルだけにある行の仮 ID は表示しない。
            if task.id > 0 {
                Text(verbatim: "#\(task.id)")
            }
            CompactRelativeTimeText(iso: task.createdAt)
        }
        .font(.system(size: 11))
        .foregroundColor(.textSecondary)
        .lineLimit(1)
    }
}
