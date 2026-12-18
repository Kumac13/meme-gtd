import SwiftUI

enum TaskHierarchyGeometry {
    static let titleY: CGFloat = IssueCellLayoutMetrics.verticalInset + 8
    static let step: CGFloat = 18
    static let radius: CGFloat = 3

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
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addArc(
                            tangent1End: CGPoint(x: x, y: y),
                            tangent2End: CGPoint(x: x + radius, y: y),
                            radius: radius
                        )
                    }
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
    let onSelect: () -> Void
    @ViewBuilder let metadata: () -> Metadata

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            metadata()
            GeometryReader { bounds in
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 1))
                    path.addLine(to: CGPoint(x: bounds.size.width, y: 1))
                }
                .stroke(Color.accentDark, lineWidth: 2)
            }
            .frame(height: 2)
            .anchorPreference(key: TaskHierarchyDisclosureBounds.self, value: .bounds) { $0 }
            .accessibilityHidden(true)
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(minHeight: 44)
        .overlay {
            GeometryReader { bounds in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        let target = CGRect(origin: .zero, size: bounds.size)
                        if target.contains(tap.location) {
                            onToggle()
                        } else {
                            onSelect()
                        }
                    })
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
        .accessibilityLabel(isCollapsed ? "Expand subtasks" : "Collapse subtasks")
        .accessibilityHint(title)
    }
}
