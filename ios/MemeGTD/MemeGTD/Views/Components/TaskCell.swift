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
        IssueCellLayout(
            title: task.title,
            pending: pending,
            snippet: snippet,
            searchQuery: searchQuery,
            metadataFillsBottomInset: row.hasChildren
        ) {
            if row.hasChildren {
                TaskHierarchyDisclosure(
                    isCollapsed: row.isCollapsed, title: task.title, onToggle: onToggle, onSelect: onSelect
                ) {
                    identity
                }
            } else {
                identity
            }

            if let parentID = row.overflowParentID {
                Text("Child of #\(parentID)")
                    .font(.system(size: 11))
                    .foregroundColor(.textSecondary)
            }

            if !task.labels.isEmpty {
                IssueLabelChips(labels: task.labels)
            }
        }
        .padding(.leading, TaskHierarchyGeometry.titleInset(row))
        .background(alignment: .center) {
            // 展開領域の外側では行の詳細を開く。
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
