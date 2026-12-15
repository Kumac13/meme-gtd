import Foundation

struct TaskHierarchyRow: Identifiable {
    let task: TaskItem
    let depth: Int
    let treeDepth: Int
    let ancestorLanes: [Int]
    let hasFollowingSibling: Bool
    let hasChildren: Bool
    let connectsToChildren: Bool
    let isCollapsed: Bool

    var id: Int { task.id }
}

enum TaskHierarchy {
    private static let maxDepth = 4

    private struct Placement {
        let task: TaskItem
        let treeID: Int
        let depth: Int
        let ancestorLanes: [Int]
        let hasFollowingSibling: Bool
        let hasChildren: Bool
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

        var placements: [Placement] = []
        var treeDepths: [Int: Int] = [:]
        var visited = Set<Int>()

        func rootPlacement(_ task: TaskItem, isHidden: Bool = false) -> Placement {
            Placement(task: task, treeID: task.id, depth: 0, ancestorLanes: [],
                      hasFollowingSibling: false, hasChildren: false, isHidden: isHidden)
        }

        func place(_ root: TaskItem) {
            // 元の木の兄弟まで描画してから、5段を超えた部分を独立した木として続ける。
            var roots = [rootPlacement(root)]
            var nextRoot = 0
            while nextRoot < roots.count {
                var stack = [roots[nextRoot]]
                nextRoot += 1
                while let row = stack.popLast() {
                    guard visited.insert(row.task.id).inserted else { continue }
                    let descendants = (children[row.task.id] ?? []).filter { !visited.contains($0.id) }
                    let depth = row.depth
                    treeDepths[row.treeID] = max(treeDepths[row.treeID, default: 0], depth)
                    placements.append(Placement(
                        task: row.task, treeID: row.treeID, depth: depth, ancestorLanes: row.ancestorLanes,
                        hasFollowingSibling: row.hasFollowingSibling, hasChildren: !descendants.isEmpty,
                        isHidden: row.isHidden
                    ))

                    let hideChildren = row.isHidden || collapsedIDs.contains(row.task.id)
                    if depth == maxDepth {
                        roots.append(contentsOf: descendants.map { rootPlacement($0, isHidden: hideChildren) })
                        continue
                    }

                    var lanes = row.ancestorLanes
                    if row.hasFollowingSibling { lanes.append(depth - 1) }
                    for (index, child) in descendants.enumerated().reversed() {
                        stack.append(Placement(
                            task: child, treeID: row.treeID, depth: depth + 1, ancestorLanes: lanes,
                            hasFollowingSibling: index + 1 < descendants.count,
                            hasChildren: false, isHidden: hideChildren
                        ))
                    }
                }
            }
        }

        if let exactID, let exact = taskByID[exactID] { place(exact) }
        for task in tasks where !hasParent.contains(task.id) { place(task) }
        // 保存済みリンクが循環しても最後まで描画する。
        for task in tasks where !visited.contains(task.id) { place(task) }

        return placements.compactMap { row in
            guard !row.isHidden else { return nil }
            let isCollapsed = row.hasChildren && collapsedIDs.contains(row.task.id)
            return TaskHierarchyRow(
                task: row.task, depth: row.depth, treeDepth: treeDepths[row.treeID, default: 0],
                ancestorLanes: row.ancestorLanes, hasFollowingSibling: row.hasFollowingSibling,
                hasChildren: row.hasChildren, connectsToChildren: row.hasChildren && row.depth < maxDepth && !isCollapsed,
                isCollapsed: isCollapsed
            )
        }
    }
}
