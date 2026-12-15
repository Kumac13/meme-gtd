import SwiftUI

enum TaskHierarchyGeometry {
    static let titleY: CGFloat = IssueCellLayoutMetrics.verticalInset + 8
    static let step: CGFloat = 18
    static let radius: CGFloat = 6

    static func laneX(_ depth: Int) -> CGFloat { step * CGFloat(depth) + 6 }
    static func titleInset(_ row: TaskHierarchyRow) -> CGFloat { step * CGFloat(row.depth) }
}

struct TaskHierarchyGuide: View {
    let row: TaskHierarchyRow
    let disclosure: Anchor<CGRect>?

    var body: some View {
        GeometryReader { bounds in
            let bottom = bounds.size.height
            let y = TaskHierarchyGeometry.titleY
            let radius = TaskHierarchyGeometry.radius
            Path { path in
                for lane in row.ancestorLanes {
                    let x = TaskHierarchyGeometry.laneX(lane)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: bottom))
                }
                if row.connectsToChildren, let disclosure {
                    let underline = bounds[disclosure]
                    let x = underline.minX + 6
                    path.move(to: CGPoint(x: x, y: underline.maxY))
                    path.addLine(to: CGPoint(x: x, y: bottom))
                }
                if row.depth > 0 {
                    let x = TaskHierarchyGeometry.laneX(row.depth - 1)
                    if row.hasFollowingSibling {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: bottom))
                    }
                    path.move(to: CGPoint(x: x, y: row.hasFollowingSibling ? y - radius : 0))
                    path.addArc(
                        tangent1End: CGPoint(x: x, y: y),
                        tangent2End: CGPoint(x: x + radius, y: y),
                        radius: radius
                    )
                    path.addLine(to: CGPoint(x: TaskHierarchyGeometry.titleInset(row) - 3, y: y))
                }
            }
            .stroke(.separator, style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct TaskHierarchyDisclosureBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct TaskHierarchyDisclosure<Metadata: View>: View {
    let isCollapsed: Bool
    let title: String
    let onToggle: () -> Void
    @ViewBuilder let metadata: () -> Metadata

    var body: some View {
        Button(action: onToggle) {
            VStack(alignment: .leading, spacing: 2) {
                metadata()
                GeometryReader { bounds in
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 0.5))
                        path.addLine(to: CGPoint(x: bounds.size.width, y: 0.5))
                    }
                    .stroke(Color.textSecondary.opacity(0.6), style: StrokeStyle(
                        lineWidth: 1,
                        lineCap: isCollapsed ? .round : .butt,
                        dash: isCollapsed ? [0.1, 4] : []
                    ))
                }
                .frame(height: 1)
                .anchorPreference(key: TaskHierarchyDisclosureBounds.self, value: .bounds) { $0 }
                .accessibilityHidden(true)
            }
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, -3)
        .accessibilityLabel(isCollapsed ? "Expand subtasks" : "Collapse subtasks")
        .accessibilityHint(title)
    }
}
