import SwiftUI

enum TaskHierarchyGeometry {
    static let titleY: CGFloat = 18
    static let rowInset: CGFloat = 16
    static let hitWidth: CGFloat = 44

    static func laneX(_ depth: Int) -> CGFloat { 4 + 14 * CGFloat(depth) }

    static func usesTrailingDisclosure(_ row: TaskHierarchyRow) -> Bool {
        row.depth == 0 && row.isCollapsed
    }

    static func titleInset(_ row: TaskHierarchyRow) -> CGFloat {
        guard !usesTrailingDisclosure(row), row.treeDepth > 0 || row.hasChildren else { return 0 }
        return 16 + 14 * CGFloat(row.treeDepth)
    }

    static func trailingInset(_ row: TaskHierarchyRow) -> CGFloat {
        usesTrailingDisclosure(row) ? hitWidth : 0
    }
}

struct TaskHierarchyGuide: View {
    let row: TaskHierarchyRow

    var body: some View {
        GeometryReader { bounds in
            let bottom = bounds.size.height + 0.5
            let y = TaskHierarchyGeometry.titleY
            Path { path in
                for lane in row.ancestorLanes {
                    let x = TaskHierarchyGeometry.laneX(lane)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: bottom))
                }
                if row.connectsToChildren {
                    let x = TaskHierarchyGeometry.laneX(row.depth)
                    path.move(to: CGPoint(x: x, y: y + 9))
                    path.addLine(to: CGPoint(x: x, y: bottom))
                }
                if row.depth > 0 {
                    let x = TaskHierarchyGeometry.laneX(row.depth - 1)
                    let end = row.hasChildren ? TaskHierarchyGeometry.laneX(row.depth) - 7
                                              : TaskHierarchyGeometry.titleInset(row) - 7
                    path.move(to: CGPoint(x: x, y: 0))
                    if row.hasFollowingSibling {
                        path.addLine(to: CGPoint(x: x, y: bottom))
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y - 3))
                        path.addQuadCurve(to: CGPoint(x: x + 3, y: y), control: CGPoint(x: x, y: y))
                    }
                    path.addLine(to: CGPoint(x: end, y: y))
                }
            }
            .stroke(.separator, style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct TaskHierarchyDisclosure: View {
    let row: TaskHierarchyRow
    let onToggle: () -> Void

    var body: some View {
        GeometryReader { bounds in
            let (iconX, center, width) = buttonLayout(rowWidth: bounds.size.width)
            Button(action: onToggle) {
                Image(systemName: row.isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.textSecondary)
                    .offset(x: iconX - center,
                            y: TaskHierarchyGeometry.titleY - TaskHierarchyGeometry.hitWidth / 2)
                    .frame(width: width, height: TaskHierarchyGeometry.hitWidth)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isCollapsed ? "Expand subtasks" : "Collapse subtasks")
            .accessibilityHint(row.task.title)
            .position(x: center, y: TaskHierarchyGeometry.hitWidth / 2)
        }
    }

    private func buttonLayout(rowWidth: CGFloat) -> (iconX: CGFloat, center: CGFloat, width: CGFloat) {
        let geometry = TaskHierarchyGeometry.self
        if geometry.usesTrailingDisclosure(row) {
            let center = rowWidth - geometry.rowInset - geometry.hitWidth / 2
            return (center, center, geometry.hitWidth)
        }

        let iconX = geometry.rowInset + geometry.laneX(row.depth)
        let edge = min(geometry.rowInset + geometry.titleInset(row),
                       max(iconX + geometry.hitWidth / 2, geometry.hitWidth))
        let start = max(0, iconX - geometry.hitWidth / 2)
        return (iconX, (start + edge) / 2, edge - start)
    }
}
