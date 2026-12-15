import XCTest
@testable import MemeGTD

@MainActor
final class TaskHierarchyTests: XCTestCase {
    private func task(_ id: Int, status: String = "next") throws -> TaskItem {
        let data = Data("""
        {"id":\(id),"type":"task","title":"Test","bodyMd":"","status":"\(status)",
         "taskKind":"standard","isAllDay":false,"isBookmarked":false,"isDeleted":false,
         "createdAt":"","updatedAt":"","labels":[]}
        """.utf8)
        return try JSONDecoder().decode(TaskItem.self, from: data)
    }

    func testLoadedParentCanHaveDifferentStatus() throws {
        let tasks = try [task(-1), task(-2), task(-3, status: "done"), task(-4), task(-5)]
        let parents = [-1: [-3, -2], -4: [-99], -5: [-5]]
        let rows = TaskHierarchy.rows(tasks, parentIDs: parents, collapsedIDs: [], exactID: nil)
        XCTAssertEqual(rows.map(\.id), [-2, -3, -1, -4, -5])
        XCTAssertEqual(rows.map(\.depth), [0, 0, 1, 0, 0])
    }

    func testChildrenStayWithExactMatchAtTop() throws {
        let tasks = try [task(1), task(2), task(3), task(4), task(5)]
        let rows = TaskHierarchy.rows(tasks, parentIDs: [3: [2], 4: [3]], collapsedIDs: [], exactID: 3)
        XCTAssertEqual(rows.map(\.id), [3, 4, 1, 2, 5])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 0, 0, 0])
    }

    func testDepthCutsFollowOriginalTreeAndCollapseHidesContinuation() throws {
        let tasks = try (1...8).map { try task($0) }
        let parents = [2: [1], 3: [2], 4: [3], 5: [4], 6: [5], 7: [1]]
        let rows = TaskHierarchy.rows(tasks, parentIDs: parents, collapsedIDs: [], exactID: nil)
        XCTAssertEqual(rows.map(\.id), [1, 2, 3, 4, 5, 7, 6, 8])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 2, 3, 4, 1, 0, 0])
        XCTAssertEqual(rows.first { $0.id == 5 }?.ancestorLanes, [0])
        XCTAssertTrue(rows.first { $0.id == 5 }?.hasChildren == true)
        XCTAssertFalse(rows.first { $0.id == 5 }?.connectsToChildren == true)
        XCTAssertTrue(rows.first { $0.id == 6 }?.ancestorLanes.isEmpty == true)

        let collapsed = TaskHierarchy.rows(tasks, parentIDs: parents, collapsedIDs: [5], exactID: nil)
        XCTAssertEqual(collapsed.map(\.id), [1, 2, 3, 4, 5, 7, 8])
        XCTAssertEqual(collapsed.first?.treeDepth, rows.first?.treeDepth)
        XCTAssertTrue(collapsed.first { $0.id == 5 }?.isCollapsed == true)
    }

    func testCycleDoesNotDuplicateOrDropTasks() throws {
        let tasks = try [task(1), task(2), task(3)]
        let rows = TaskHierarchy.rows(tasks, parentIDs: [1: [2], 2: [1], 3: [2]], collapsedIDs: [], exactID: nil)
        XCTAssertEqual(rows.map(\.id), [1, 2, 3])
    }

    func testStandaloneHierarchyResolvesEitherLinkDirectionAcrossPages() async throws {
        let db = try AppDatabase.makeInMemory()
        let tasks = LocalTaskDataSource(database: db)
        let relations = LocalIssueRelationsDataSource(database: db)
        func create(_ title: String) async throws -> TaskItem {
            try await tasks.createTask(CreateTaskRequest(
                title: title, bodyMd: nil, status: "next", taskKind: nil,
                scheduledStart: nil, scheduledEnd: nil, isAllDay: nil
            ))
        }
        let parent = try await create("Parent")
        let child = try await create("Child")
        let otherChild = try await create("Other child")
        _ = try await relations.createLink(CreateLinkRequest(
            sourceIssueId: parent.id, targetIssueId: child.id, linkType: .parent))
        _ = try await relations.createLink(CreateLinkRequest(
            sourceIssueId: otherChild.id, targetIssueId: parent.id, linkType: .child))

        let store = TaskStore()
        store.setItems([child, otherChild], total: 3)
        let viewModel = TaskListViewModel()
        viewModel.store = store
        viewModel.dataSources = DataSourceProvider(issueRelations: relations)
        await viewModel.loadTaskHierarchy(viewModel.hierarchyRequest(for: store.tasks))
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [child.id, otherChild.id])

        store.appendItems([parent], total: 3)
        await viewModel.loadTaskHierarchy(viewModel.hierarchyRequest(for: store.tasks))
        XCTAssertLessThan(parent.id, 0)
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [parent.id, child.id, otherChild.id])

        viewModel.toggleTaskTree(parent.id)
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [parent.id])
        XCTAssertEqual(store.tasks.map(\.id), [child.id, otherChild.id, parent.id])
        XCTAssertEqual(store.total, 3)
    }

    func testCollapsedRootAlignsWithStandaloneAndNestedParentKeepsItsLane() throws {
        let tasks = try (1...4).map { try task($0) }
        let parents = [3: [2], 4: [3]]
        let expanded = TaskHierarchy.rows(tasks, parentIDs: parents, collapsedIDs: [], exactID: nil)
        XCTAssertEqual(TaskHierarchyGeometry.titleInset(expanded[1]), 44)
        XCTAssertEqual(TaskHierarchyGeometry.trailingInset(expanded[1]), 0)

        let closedRoot = TaskHierarchy.rows(tasks, parentIDs: parents, collapsedIDs: [2], exactID: nil)
        XCTAssertEqual(closedRoot.map(\.id), [1, 2])
        XCTAssertEqual(TaskHierarchyGeometry.titleInset(closedRoot[0]), 0)
        XCTAssertEqual(TaskHierarchyGeometry.titleInset(closedRoot[1]), 0)
        XCTAssertEqual(TaskHierarchyGeometry.trailingInset(closedRoot[0]), 0)
        XCTAssertEqual(TaskHierarchyGeometry.trailingInset(closedRoot[1]), 44)

        let closedNested = TaskHierarchy.rows(tasks, parentIDs: parents, collapsedIDs: [3], exactID: nil)
        XCTAssertEqual(closedNested.map(\.id), [1, 2, 3])
        XCTAssertEqual(TaskHierarchyGeometry.titleInset(closedNested[2]), 44)
        XCTAssertEqual(TaskHierarchyGeometry.trailingInset(closedNested[2]), 0)
        XCTAssertEqual(closedNested[2].depth, 1)
    }

    func testAllLoadsMixedStatusLinksAndKeepsExactMatchWithChild() async throws {
        let db = try AppDatabase.makeInMemory()
        let tasks = LocalTaskDataSource(database: db)
        let relations = LocalIssueRelationsDataSource(database: db)
        func create(_ title: String, status: String) async throws -> TaskItem {
            try await tasks.createTask(CreateTaskRequest(
                title: title, bodyMd: nil, status: status, taskKind: nil,
                scheduledStart: nil, scheduledEnd: nil, isAllDay: nil
            ))
        }
        let parent = try await create("Parent", status: "waiting")
        let child = try await create("Child", status: "next")
        let sibling = try await create("Sibling", status: "someday")
        _ = try await relations.createLink(CreateLinkRequest(
            sourceIssueId: child.id, targetIssueId: parent.id, linkType: .child))
        let store = TaskStore()
        let viewModel = TaskListViewModel()
        viewModel.store = store
        viewModel.dataSources = DataSourceProvider(issueRelations: relations)
        store.setItems([sibling, child], total: 3)

        viewModel.statusFilter = .all
        await viewModel.loadTaskHierarchy(viewModel.hierarchyRequest(for: store.tasks))
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [sibling.id, child.id])

        store.appendItems([parent], total: 3)
        await viewModel.loadTaskHierarchy(viewModel.hierarchyRequest(for: store.tasks))
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [sibling.id, parent.id, child.id])
        viewModel.searchQuery = "#\(parent.id)"
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [parent.id, child.id, sibling.id])

        viewModel.toggleTaskTree(parent.id)
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [parent.id, sibling.id])
        XCTAssertEqual(store.tasks.map(\.id), [sibling.id, child.id, parent.id])

        viewModel.statusFilter = .next
        viewModel.searchQuery = ""
        store.setItems([child], total: 1)
        XCTAssertEqual(viewModel.hierarchyRows(for: store.tasks).map(\.id), [child.id])
    }
}
