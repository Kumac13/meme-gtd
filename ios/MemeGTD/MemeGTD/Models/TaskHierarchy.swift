import Foundation

struct TaskHierarchyRow: Identifiable {
    let task: TaskItem
    let depth: Int
    let ancestorLanes: [Int]
    let hasFollowingSibling: Bool
    let hasChildren: Bool
    let connectsToChildren: Bool
    let isCollapsed: Bool
    let overflowParentID: Int?

    var id: Int { task.id }
}

enum TaskHierarchy {
    private static let maxDepth = 4

    private struct Placement {
        let task: TaskItem
        let depth: Int
        let ancestorLanes: [Int]
        let hasFollowingSibling: Bool
        let overflowParentID: Int?
        let isHidden: Bool
    }

    static func rows(
        _ tasks: [TaskItem],
        parentIDs: [Int: [Int]],
        collapsedIDs: Set<Int>,
        exactID: Int?
    ) -> [TaskHierarchyRow] {
        var taskByID: [Int: TaskItem] = [:]
        for task in tasks where taskByID[task.id] == nil { taskByID[task.id] = task }

        var children: [Int: [TaskItem]] = [:]
        var hasParent = Set<Int>()
        for task in tasks where task.id != exactID {
            let parent = parentIDs[task.id]?.first { id in
                id != task.id && taskByID[id] != nil
            }
            if let parent, hasParent.insert(task.id).inserted {
                children[parent, default: []].append(task)
            }
        }

        var rows: [TaskHierarchyRow] = []
        var visited = Set<Int>()

        func rootPlacement(_ task: TaskItem, overflowParentID: Int? = nil, isHidden: Bool = false) -> Placement {
            Placement(task: task, depth: 0, ancestorLanes: [], hasFollowingSibling: false,
                      overflowParentID: overflowParentID, isHidden: isHidden)
        }

        func place(_ root: TaskItem) {
            // 字下げの上限を超えた行は、元の木の直後に独立して表示する。
            var roots = [rootPlacement(root)]
            var nextRoot = 0
            while nextRoot < roots.count {
                var stack = [roots[nextRoot]]
                nextRoot += 1
                while let row = stack.popLast() {
                    guard visited.insert(row.task.id).inserted else { continue }
                    let descendants = (children[row.task.id] ?? []).filter { !visited.contains($0.id) }
                    let depth = row.depth
                    let isDetached = depth == maxDepth || row.overflowParentID != nil
                    let hasChildren = !descendants.isEmpty && !isDetached
                    let collapsed = hasChildren && collapsedIDs.contains(row.task.id)
                    if !row.isHidden {
                        rows.append(TaskHierarchyRow(
                            task: row.task, depth: depth, ancestorLanes: row.ancestorLanes,
                            hasFollowingSibling: row.hasFollowingSibling, hasChildren: hasChildren,
                            connectsToChildren: hasChildren && !collapsed, isCollapsed: collapsed,
                            overflowParentID: row.overflowParentID
                        ))
                    }

                    if isDetached {
                        roots.append(contentsOf: descendants.map {
                            rootPlacement($0, overflowParentID: row.task.id, isHidden: row.isHidden)
                        })
                        continue
                    }

                    var lanes = row.ancestorLanes
                    if row.hasFollowingSibling { lanes.append(depth - 1) }
                    for (index, child) in descendants.enumerated().reversed() {
                        stack.append(Placement(
                            task: child, depth: depth + 1, ancestorLanes: lanes,
                            hasFollowingSibling: index + 1 < descendants.count,
                            overflowParentID: nil, isHidden: row.isHidden || collapsed
                        ))
                    }
                }
            }
        }

        if let exactID, let exact = taskByID[exactID] { place(exact) }
        for task in tasks where !hasParent.contains(task.id) { place(task) }
        // 保存済みリンクが循環しても最後まで描画する。
        for task in tasks where !visited.contains(task.id) { place(task) }

        return rows
    }
}
