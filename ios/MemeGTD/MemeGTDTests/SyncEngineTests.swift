import XCTest
import GRDB
@testable import MemeGTD

/// In-memory transport double. Push results and change pages are scripted per
/// test; requests are recorded for assertions.
private final class MockTransport: SyncTransport, @unchecked Sendable {
    private let lock = NSLock()

    var changePages: [SyncChangesResponse] = []
    var pushResponder: (@Sendable (SyncPushRequest) -> SyncPushResponse)?
    var pushError: Error?
    var taskSyncWritesSupported = true

    private(set) var pushedRequests: [SyncPushRequest] = []
    private(set) var fetchedSinces: [Int] = []

    func fetchChanges(since: Int, limit: Int) async throws -> SyncChangesResponse {
        lock.lock()
        defer { lock.unlock() }
        fetchedSinces.append(since)
        if changePages.isEmpty {
            return SyncChangesResponse(changes: [], latestSeq: since, hasMore: false)
        }
        return changePages.removeFirst()
    }

    func supportsTaskSyncWrites() async throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return taskSyncWritesSupported
    }

    func push(_ request: SyncPushRequest) async throws -> SyncPushResponse {
        lock.lock()
        defer { lock.unlock() }
        if let pushError { throw pushError }
        pushedRequests.append(request)
        let responder = pushResponder ?? { request in
            SyncPushResponse(
                results: request.operations.map {
                    SyncPushOperationResult(
                        opId: $0.opId,
                        status: .applied,
                        uuid: $0.uuid,
                        serverId: 100,
                        updatedAt: "2026-07-02T00:00:00.000Z",
                        conflictCopyUuid: nil
                    )
                },
                latestSeq: 1
            )
        }
        return responder(request)
    }
}

private enum TestTransportError: Error {
    case offline
}

final class SyncEngineTests: XCTestCase {
    private var database: AppDatabase!
    private var transport: MockTransport!
    private var engine: SyncEngine!
    private var dataSource: OfflineFirstMemoDataSource!

    override func setUpWithError() throws {
        database = try AppDatabase.makeInMemory()
        transport = MockTransport()
        engine = SyncEngine(database: database, transport: transport)
        dataSource = OfflineFirstMemoDataSource(
            database: database,
            remote: UnreachableRemote()
        )
    }

    // MARK: - Outbox behavior (writes through the offline-first data source)

    func testProjectMemoSurvivesParentAcknowledgementBeforeMembershipIsSent() async throws {
        let memo = try await dataSource.createMemo(CreateMemoRequest(projectIds: [7], bodyMd: "on the train"))
        let unassigned = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "loose"))
        try await database.dbWriter.write { db in
            try db.execute(sql: "UPDATE issues SET server_id = 41 WHERE rowid = ?", arguments: [-memo.id])
            try db.execute(sql: "DELETE FROM pending_operations WHERE target_uuid = (SELECT uuid FROM issues WHERE server_id = 41)")
        }
        for (value, ids) in [("7", [41]), ("none", [unassigned.id]), ("none,7", [41, unassigned.id])] {
            let response = try await dataSource.listMemos(queryItems: [URLQueryItem(name: "projectId", value: value)])
            XCTAssertEqual(Set(response.data.map(\.id)), Set(ids))
        }
    }

    func testPartialThreadAndConfirmedEmptyHistoryAreDifferent() async throws {
        let issue = issueChange(seq: 81, uuid: "parent", body: "parent")
        try await database.dbWriter.write { db in
            _ = try SyncChangeApplier.apply([issue], skippingUuids: [], in: db)
        }
        let before = try await database.dbWriter.read { db in try ThreadDelivery.read(db, id: 81, endpoint: "A") }
        XCTAssertFalse(before.historyAvailable)
        _ = await engine.syncNow()
        let after = try await database.dbWriter.read { db in try ThreadDelivery.read(db, id: 81, endpoint: "A") }
        XCTAssertTrue(after.historyAvailable)
        XCTAssertTrue(after.comments.isEmpty)
    }

    func testThreadShowsPendingThenAcceptedReplyOnSameRoute() async throws {
        let memo = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "parent"))
        _ = try await dataSource.createComment(memoId: memo.id, CreateCommentRequest(bodyMd: "reply"))
        let before = try await database.dbWriter.read { db in try ThreadDelivery.read(db, id: memo.id, endpoint: "A") }
        XCTAssertTrue(before.parentPending)
        XCTAssertEqual(before.pendingComments, Set(before.comments.map(\.id)))
        let list = try await database.dbWriter.read { try ThreadDelivery.pendingThreadIDs($0, kind: "memo", endpoint: "A") }
        XCTAssertEqual(list, [memo.id])
        XCTAssertEqual(before.comments.map(\.bodyMd), ["reply"])
        _ = await engine.syncNow()
        let after = try await database.dbWriter.read { db in try ThreadDelivery.read(db, id: memo.id, endpoint: "A") }
        XCTAssertFalse(after.hasPending)
        XCTAssertEqual(after.comments.map(\.bodyMd), ["reply"])
        XCTAssertGreaterThan(try XCTUnwrap(after.serverID), 0)
    }

    func testQueuedTaskStatusMarksHeaderWithoutMarkingUnchangedBody() async throws {
        try await database.dbWriter.write { db in
            _ = try SyncChangeApplier.apply([
                self.issueChange(seq: 41, uuid: "status-parent", type: "task", body: "Unchanged")
            ], skippingUuids: [], in: db)
        }
        let tasks = OfflineFirstTaskDataSource(database: database, remote: RemoteTaskDataSource())
        _ = try await tasks.updateTask(id: 41, UpdateTaskRequest(title: nil, bodyMd: nil, status: "waiting"))
        let delivery = try await database.dbWriter.read { db in
            try ThreadDelivery.read(db, id: 41, endpoint: "test")
        }
        XCTAssertTrue(delivery.hasPending)
        XCTAssertTrue(delivery.statusPending)
        XCTAssertFalse(delivery.parentPending)
        XCTAssertTrue(delivery.pendingComments.isEmpty)
    }

    func testOfflineTaskAndEditedRepliesSurviveReopenAndPartialDelivery() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("offline.sqlite").path
        let taskID: Int
        let articleID: Int
        do {
            let disk = try AppDatabase(DatabaseQueue(path: path))
            let tasks = OfflineFirstTaskDataSource(database: disk, remote: RemoteTaskDataSource())
            let articles = OfflineFirstArticleDataSource(database: disk, remote: RemoteArticleDataSource())
            let request = CreateTaskRequest(title: "Offline task", bodyMd: "Task body", status: "inbox",
                taskKind: "event", scheduledStart: nil, scheduledEnd: nil, isAllDay: false)
            let task = try await tasks.createTask(request, labels: ["selected"], projectIDs: [7],
                links: [PendingLink(targetIssueId: 44, linkType: .relates, title: "Existing issue")],
                urls: [PendingUrlLink(url: "https://example.com", title: "Reference")])
            taskID = task.id
            XCTAssertLessThan(taskID, 0)
            let updated = try await tasks.updateTask(id: taskID, UpdateTaskRequest(title: nil, bodyMd: nil, status: "next"))
            XCTAssertEqual(updated.status, "next")
            let reply = try await tasks.createComment(taskId: taskID, CreateCommentRequest(bodyMd: "Task draft"))
            _ = try await tasks.updateComment(taskId: taskID, commentId: reply.id, UpdateCommentRequest(bodyMd: "Task edited"))
            let article = try await articles.createArticle(CreateManualArticleRequest(title: "Offline article", bodyMd: "Body", labels: nil))
            articleID = article.id
            let articleReply = try await articles.createComment(articleId: articleID, CreateCommentRequest(bodyMd: "Article draft"))
            _ = try await articles.updateComment(articleId: articleID, commentId: articleReply.id, UpdateCommentRequest(bodyMd: "Article edited"))
        }

        let disk = try AppDatabase(DatabaseQueue(path: path))
        let tasks = OfflineFirstTaskDataSource(database: disk, remote: RemoteTaskDataSource())
        let task = try await tasks.getTask(id: taskID)
        XCTAssertEqual(task.status, "next")
        XCTAssertEqual(task.labels, ["selected"])
        let before = try await disk.dbWriter.read { db in try ThreadDelivery.read(db, id: taskID, endpoint: "test") }
        XCTAssertTrue(before.parentPending)
        XCTAssertEqual(before.pendingComments, Set(before.comments.map(\.id)))
        XCTAssertEqual(before.comments.map(\.bodyMd), ["Task edited"])

        transport.pushResponder = { request in
            let accepted = request.operations.filter { $0.payload?.bodyMd != "Article edited" }
            return SyncPushResponse(results: accepted.map { op in
                let id = op.entity == .task ? 41 : op.entity == .article ? 42 : 43
                return SyncPushOperationResult(opId: op.opId, status: .applied, uuid: op.uuid,
                    serverId: id, updatedAt: nil, conflictCopyUuid: nil)
            }, latestSeq: 0)
        }
        let sync = SyncEngine(database: disk, transport: transport)
        let partial = await sync.syncNow()
        XCTAssertEqual(partial.remainingOutboxCount, 1)
        let request = try XCTUnwrap(transport.pushedRequests.first)
        let created = try XCTUnwrap(request.operations.first)
        XCTAssertEqual(created.payload?.labels, ["selected"])
        XCTAssertEqual(created.payload?.projectIds, [7])
        XCTAssertEqual(created.payload?.links?.first?.targetId, 44)
        XCTAssertEqual(created.payload?.urlLinks?.first?.title, "Reference")
        XCTAssertEqual(request.operations.filter { $0.entity == .task }.map(\.type), [.create, .update])
        XCTAssertEqual(request.operations.filter { $0.entity == .comment }.map { $0.payload?.bodyMd }, ["Task edited", "Article edited"])
        let taskDelivered = try await disk.dbWriter.read { db in try ThreadDelivery.read(db, id: taskID, endpoint: "test") }
        let articlePartial = try await disk.dbWriter.read { db in try ThreadDelivery.read(db, id: articleID, endpoint: "test") }
        XCTAssertFalse(taskDelivered.hasPending)
        XCTAssertTrue(articlePartial.hasPending)
        XCTAssertEqual(articlePartial.comments.map(\.bodyMd), ["Article edited"])

        transport.pushResponder = nil
        let complete = await sync.syncNow()
        XCTAssertEqual(complete.remainingOutboxCount, 0)
        let articleDelivered = try await disk.dbWriter.read { db in try ThreadDelivery.read(db, id: articleID, endpoint: "test") }
        XCTAssertFalse(articleDelivered.hasPending)
        XCTAssertEqual(articleDelivered.comments.map(\.bodyMd), ["Article edited"])
        XCTAssertEqual(transport.pushedRequests.last?.operations.first?.opId, request.operations.last?.opId)
    }

    func testEditOfRESTCachedCommentWaitsForUUIDWithoutLosingDraft() async throws {
        let id = 80
        let commentID = 91
        let cached = Comment(id: commentID, issueId: id, bodyMd: "From REST", createdAt: "start",
                             updatedAt: "start", createdBy: .ai, lastEditedBy: .ai)
        let endpoint = "cached-thread"
        let threads = OfflineThreadStore(database: database, onLocalWrite: {}, endpoint: endpoint)
        let initial = try await threads.comments(id: id) { [cached] }
        XCTAssertEqual(initial.map(\.id), [commentID])
        let changed = try await threads.edit(id: id, commentID: commentID, body: "Edit after disconnect")
        XCTAssertEqual(changed.id, commentID)
        XCTAssertEqual(changed.createdBy, .ai)
        XCTAssertEqual(changed.lastEditedBy, .human)
        let before = try await database.dbWriter.read { db in try ThreadDelivery.read(db, id: id, endpoint: endpoint) }
        XCTAssertEqual(before.pendingComments, [commentID])
        XCTAssertEqual(before.comments.map(\.bodyMd), ["Edit after disconnect"])

        transport.changePages = [SyncChangesResponse(changes: [
            issueChange(seq: id, uuid: "parent-uuid", type: "task", body: "Parent"),
            SyncChange(serverSeq: 81, entity: .comment, op: .upsert, data: [
                "uuid": .string("comment-uuid"), "id": .number(Double(commentID)), "issueUuid": .string("parent-uuid"),
                "issueId": .number(Double(id)), "bodyMd": .string("From REST"), "createdAt": .string("start"),
                "updatedAt": .string("start"),
            ]),
        ], latestSeq: 81, hasMore: false)]
        let pulled = await engine.syncNow()
        XCTAssertEqual(pulled.remainingOutboxCount, 1)
        XCTAssertTrue(transport.pushedRequests.isEmpty)
        let afterPull = try await database.dbWriter.read { db in try ThreadDelivery.read(db, id: id, endpoint: endpoint) }
        XCTAssertEqual(afterPull.comments.map(\.bodyMd), ["Edit after disconnect"])
        XCTAssertEqual(afterPull.pendingComments, [commentID])
        XCTAssertEqual(afterPull.comments.first?.createdBy, .ai)
        XCTAssertEqual(afterPull.comments.first?.lastEditedBy, .human)

        transport.pushResponder = { request in
            SyncPushResponse(results: request.operations.map { op in
                SyncPushOperationResult(opId: op.opId, status: .applied, uuid: op.uuid,
                    serverId: commentID, updatedAt: nil, conflictCopyUuid: nil)
            }, latestSeq: 81)
        }
        let delivered = await engine.syncNow()
        XCTAssertEqual(delivered.remainingOutboxCount, 0)
        let operation = try XCTUnwrap(transport.pushedRequests.first?.operations.first)
        XCTAssertEqual(operation.uuid, "comment-uuid")
        XCTAssertEqual(operation.issueUuid, "parent-uuid")
        XCTAssertEqual(operation.payload?.bodyMd, "Edit after disconnect")
    }

    func testRevertedOfflineCommentEditRecoversAuthoritativeProvenanceOnPull() async throws {
        let parent = issueChange(seq: 70, uuid: "parent", type: "task", body: "Task")
        let original: [String: SyncJSONValue] = [
            "uuid": .string("comment"), "id": .number(76), "issueUuid": .string("parent"),
            "bodyMd": .string("- [ ] reply"), "createdAt": .string("created"),
            "updatedAt": .string("updated"), "createdBy": .string("ai"), "lastEditedBy": .string("ai")
        ]
        transport.changePages = [SyncChangesResponse(changes: [
            parent, SyncChange(serverSeq: 71, entity: .comment, op: .upsert, data: original)
        ], latestSeq: 71, hasMore: false)]
        _ = await engine.syncNow()

        let threads = OfflineThreadStore(database: database, onLocalWrite: {})
        _ = try await threads.edit(id: 70, commentID: 76, body: "- [x] reply")
        let reverted = try await threads.edit(id: 70, commentID: 76, body: "- [ ] reply")
        XCTAssertEqual(reverted.lastEditedBy, .human)

        // サーバーでは本文が既存行と同一のため、来歴を変えずに同期フィードに行を再掲載する。
        transport.pushResponder = { request in
            SyncPushResponse(results: request.operations.map {
                SyncPushOperationResult(opId: $0.opId, status: .applied, uuid: $0.uuid, serverId: 76,
                                        updatedAt: "updated", conflictCopyUuid: nil)
            }, latestSeq: 72)
        }
        transport.changePages = [SyncChangesResponse(changes: [
            SyncChange(serverSeq: 72, entity: .comment, op: .upsert, data: original)
        ], latestSeq: 72, hasMore: false)]
        let delivered = await engine.syncNow()
        XCTAssertEqual(delivered.remainingOutboxCount, 0)
        XCTAssertEqual(transport.pushedRequests.last?.operations.count, 1)
        XCTAssertEqual(transport.pushedRequests.last?.operations.first?.payload?.bodyMd, "- [ ] reply")
        let comments = try await threads.comments(id: 70) { [] }
        XCTAssertEqual(comments.first?.lastEditedBy, .ai)
    }

    func testLegacyServerKeepsExtendedTaskWritesAndDependentCommentWhileSyncingMemo() async throws {
        transport.taskSyncWritesSupported = false
        let tasks = OfflineFirstTaskDataSource(database: database, remote: RemoteTaskDataSource())
        let request = CreateTaskRequest(title: "Pending Task", bodyMd: "Task body", status: "inbox",
            taskKind: nil, scheduledStart: nil, scheduledEnd: nil, isAllDay: nil)
        let task = try await tasks.createTask(request, labels: ["kept"], projectIDs: [],
            links: [], urls: [PendingUrlLink(url: "https://example.com/keep", title: nil)])
        _ = try await tasks.updateTask(id: task.id, UpdateTaskRequest(title: nil, bodyMd: nil, status: "next"))
        _ = try await tasks.createComment(taskId: task.id, CreateCommentRequest(bodyMd: "Wait for parent"))
        _ = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "Sync on the legacy server"))

        let legacy = await engine.syncNow()
        XCTAssertTrue(legacy.errors.isEmpty)
        XCTAssertEqual(legacy.pushedCount, 1)
        XCTAssertEqual(legacy.remainingOutboxCount, 3)
        XCTAssertEqual(transport.pushedRequests.first?.operations.map(\.entity), [.memo])

        transport.taskSyncWritesSupported = true
        transport.pushResponder = { request in
            SyncPushResponse(results: request.operations.map { op in
                SyncPushOperationResult(opId: op.opId, status: .applied, uuid: op.uuid,
                    serverId: op.entity == .task ? 80 : 81, updatedAt: nil, conflictCopyUuid: nil)
            }, latestSeq: 0)
        }
        let upgraded = await engine.syncNow()
        XCTAssertEqual(upgraded.pushedCount, 3)
        XCTAssertEqual(upgraded.remainingOutboxCount, 0)
        let operations = try XCTUnwrap(transport.pushedRequests.last?.operations)
        XCTAssertEqual(operations.map(\.entity), [.task, .task, .comment])
        XCTAssertEqual(operations[0].payload?.labels, ["kept"])
        XCTAssertEqual(operations[0].payload?.urlLinks?.first?.url, "https://example.com/keep")
        XCTAssertEqual(operations[1].payload?.status, "next")
    }

    func testRejectedTaskCreationKeepsSelectedMetadataForReview() async throws {
        let tasks = OfflineFirstTaskDataSource(database: database, remote: RemoteTaskDataSource())
        let request = CreateTaskRequest(title: "Needs review", bodyMd: "Original draft", status: nil,
            taskKind: nil, scheduledStart: nil, scheduledEnd: nil, isAllDay: nil)
        let task = try await tasks.createTask(request, labels: ["removed-label"], projectIDs: [7],
            links: [], urls: [PendingUrlLink(url: "https://example.com/keep", title: nil)])
        transport.pushResponder = { request in
            SyncPushResponse(results: request.operations.map { op in
                SyncPushOperationResult(opId: op.opId, status: .skipped, uuid: op.uuid,
                    serverId: nil, updatedAt: nil, conflictCopyUuid: nil, reason: "Label removed")
            }, latestSeq: 0)
        }
        let result = await engine.syncNow()
        XCTAssertEqual(result.remainingOutboxCount, 0)
        let review = try await database.dbWriter.read { db in
            try PendingOperationRecord.fetchOne(db, sql: "SELECT * FROM pending_operations WHERE state = 'review'")
        }
        let payload = try JSONDecoder().decode(SyncPushPayload.self, from: Data(try XCTUnwrap(review?.payload).utf8))
        XCTAssertEqual(payload.bodyMd, "Original draft")
        XCTAssertEqual(payload.labels, ["removed-label"])
        XCTAssertEqual(payload.projectIds, [7])
        XCTAssertEqual(payload.urlLinks?.first?.url, "https://example.com/keep")
        let saved = try await tasks.getTask(id: task.id)
        XCTAssertEqual(saved.bodyMd, "Original draft")
    }

    func testWritesEnqueueInFIFOOrderAndUpdatesMerge() async throws {
        let memo = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "first"))
        _ = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "second"))

        // Two queued creates, FIFO by id
        var ops = try await database.dbWriter.read { db in
            try PendingOperationRecord.fetchAll(db, sql: "SELECT * FROM pending_operations ORDER BY id")
        }
        XCTAssertEqual(ops.map(\.opType), ["create", "create"])

        // An edit to the first memo merges into its queued create instead of
        // enqueuing a separate update (the server then sees one create with
        // the final body).
        _ = try await dataSource.updateMemo(id: memo.id, UpdateMemoRequest(bodyMd: "first edited", isBookmarked: nil))
        ops = try await database.dbWriter.read { db in
            try PendingOperationRecord.fetchAll(db, sql: "SELECT * FROM pending_operations ORDER BY id")
        }
        XCTAssertEqual(ops.count, 2)
        XCTAssertTrue(ops[0].payload?.contains("first edited") == true)
    }

    func testQueuedCreatePlusDeleteCancelBothOut() async throws {
        let memo = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "ephemeral"))
        try await dataSource.deleteMemo(id: memo.id)

        let opCount = try await database.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pending_operations") ?? -1
        }
        XCTAssertEqual(opCount, 0)

        let rowCount = try await database.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM issues") ?? -1
        }
        XCTAssertEqual(rowCount, 0, "The memo never reached the server, so nothing should remain")
    }

    // MARK: - Push result handling

    func testPushSplits501OperationsInOrder() async throws {
        try await database.dbWriter.write { db in
            for index in 0..<501 {
                try OfflineThreadStore.enqueue(db, entity: .memo, uuid: "memo-\(index)",
                    payload: SyncPushPayload(bodyMd: "memo"), now: ISO8601Millis.now())
            }
        }
        let summary = await engine.syncNow()
        XCTAssertTrue(summary.errors.isEmpty)
        XCTAssertEqual(transport.pushedRequests.map { $0.operations.count }, [500, 1])
        XCTAssertEqual(summary.remainingOutboxCount, 0)
        XCTAssertEqual(transport.pushedRequests.last?.operations.first?.uuid, "memo-500")
    }

    func testUnmirroredReplyResolvesParentAfterPull() async throws {
        _ = try await dataSource.createComment(memoId: 71, CreateCommentRequest(bodyMd: "still here"))
        transport.changePages = [SyncChangesResponse(changes: [SyncChange(serverSeq: 1, entity: .issue,
            op: .upsert, data: ["id": .number(71), "uuid": .string("parent-71"), "type": .string("memo")])],
            latestSeq: 1, hasMore: false)]
        _ = await engine.syncNow()
        XCTAssertTrue(transport.pushedRequests.isEmpty)
        let replies = try await dataSource.listComments(memoId: 71)
        XCTAssertEqual(replies.map(\.bodyMd), ["still here"])
        _ = await engine.syncNow()
        XCTAssertEqual(transport.pushedRequests.first?.operations.first?.issueUuid, "parent-71")
    }

    func testAppliedPushClearsOutboxAndStoresServerIdentity() async throws {
        let memo = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "to push"))
        XCTAssertLessThan(memo.id, 0, "Unsynced rows surface negative local ids")

        transport.pushResponder = { request in
            SyncPushResponse(
                results: request.operations.map {
                    SyncPushOperationResult(
                        opId: $0.opId,
                        status: .applied,
                        uuid: $0.uuid,
                        serverId: 42,
                        updatedAt: "2026-07-02T05:00:00.000Z",
                        conflictCopyUuid: nil
                    )
                },
                latestSeq: 10
            )
        }

        let summary = await engine.syncNow()
        XCTAssertEqual(summary.pushedCount, 1)
        XCTAssertTrue(summary.errors.isEmpty)

        let row = try await database.dbWriter.read { db in
            try Row.fetchOne(db, sql: "SELECT server_id, server_updated_at FROM issues")
        }
        XCTAssertEqual(row?["server_id"], 42)
        XCTAssertEqual(row?["server_updated_at"], "2026-07-02T05:00:00.000Z")

        let opCount = try await database.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pending_operations") ?? -1
        }
        XCTAssertEqual(opCount, 0)
    }

    func testTransportFailureMarksOpsFailedAndIncrementsRetry() async throws {
        _ = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "unreachable"))
        transport.pushError = TestTransportError.offline

        let summary = await engine.syncNow()
        XCTAssertEqual(summary.pushedCount, 0)
        XCTAssertFalse(summary.errors.isEmpty)

        let op = try await database.dbWriter.read { db in
            try PendingOperationRecord.fetchOne(db, sql: "SELECT * FROM pending_operations")
        }
        XCTAssertEqual(op?.state, "failed")
        XCTAssertEqual(op?.retryCount, 1)

        // The next run (connectivity back) retries the failed op.
        transport.pushError = nil
        let retry = await engine.syncNow()
        XCTAssertEqual(retry.pushedCount, 1)
    }

    // MARK: - Pull

    private func issueChange(seq: Int, uuid: String, type: String = "memo", body: String, deleted: Bool = false) -> SyncChange {
        SyncChange(
            serverSeq: seq,
            entity: .issue,
            op: .upsert,
            data: [
                "id": .number(Double(seq)),
                "uuid": .string(uuid),
                "type": .string(type),
                "bodyMd": .string(body),
                "isBookmarked": .bool(false),
                "isDeleted": .bool(deleted),
                "createdAt": .string("2026-07-01T00:00:00.000Z"),
                "updatedAt": .string("2026-07-01T00:00:00.000Z"),
            ]
        )
    }

    func testPushAcknowledgementDetachesReusedServerIDAndKeepsLocalDraft() async throws {
        let stale = issueChange(seq: 100, uuid: "old-issue", body: "Old cached content")
        try await database.dbWriter.write { db in
            _ = try SyncChangeApplier.apply([stale], skippingUuids: [], in: db)
            try db.execute(sql: "INSERT INTO pending_memberships VALUES ('old-issue', 3, 0)")
        }
        _ = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "New memo"))
        let summary = await engine.syncNow()
        XCTAssertTrue(summary.errors.isEmpty)
        XCTAssertEqual(summary.pushedCount, 1)
        XCTAssertEqual(summary.remainingOutboxCount, 0)
        try await database.dbWriter.read { db in
            XCTAssertEqual(try String.fetchOne(db, sql: "SELECT body_md FROM issues WHERE server_id = 100"), "New memo")
            XCTAssertEqual(try String.fetchOne(db, sql: "SELECT body_md FROM issues WHERE uuid = 'old-issue' AND server_id IS NULL"), "Old cached content")
            XCTAssertEqual(try String.fetchOne(db, sql: "SELECT issue_uuid FROM pending_memberships WHERE project_id = 3"), "old-issue")
        }
    }

    func testPullMergesPlaceholderReferencesIntoKnownUUID() async throws {
        let issue = issueChange(seq: 9, uuid: "known-issue", body: "Known issue")
        let comment = SyncChange(serverSeq: 10, entity: .comment, op: .upsert, data: [
            "id": .number(2), "uuid": .string("known-comment"), "issueUuid": .string("known-issue"),
        ])
        try await database.dbWriter.write { db in
            _ = try SyncChangeApplier.apply([issue, comment], skippingUuids: [], in: db)
            try db.execute(sql: """
                INSERT INTO issue_labels VALUES ('known-issue', 'same'), ('server-id:9', 'same'), ('server-id:9', 'new');
                INSERT INTO pending_memberships VALUES ('known-issue', 3, 1), ('server-id:9', 3, 0);
                INSERT INTO links (uuid, source_issue_uuid, target_issue_uuid, link_type, created_at,
                                   origin_issue_uuid, origin_comment_uuid)
                VALUES ('optimistic', 'server-id:9', 'draft', 'derived_from', '', 'server-id:9', 'server-id:2');
                INSERT INTO url_links (uuid, issue_uuid, url, created_at)
                VALUES ('url', 'server-id:9', 'https://example.com', '');
                INSERT INTO pending_operations (op_id, entity, op_type, target_uuid, payload, created_at, state)
                VALUES ('draft-op', 'task', 'create', 'draft',
                        '{"bodyMd":"server-id:9","commentOrigin":{"issueUuid":"server-id:9","commentUuid":"server-id:2"},"links":[{"targetUuid":"server-id:9","linkType":"relates"}]}',
                        '', 'review');
                """)
        }
        transport.changePages = [SyncChangesResponse(changes: [issue, comment], latestSeq: 10, hasMore: false)]
        let summary = await engine.syncNow()
        XCTAssertTrue(summary.errors.isEmpty)
        try await database.dbWriter.read { db in
            XCTAssertEqual(try String.fetchAll(db, sql: "SELECT label_name FROM issue_labels WHERE issue_uuid = 'known-issue' ORDER BY label_name"), ["new", "same"])
            XCTAssertEqual(try Int.fetchOne(db, sql: "SELECT needs_review FROM pending_memberships WHERE issue_uuid = 'known-issue'"), 0)
            XCTAssertEqual(try String.fetchOne(db, sql: "SELECT issue_uuid FROM url_links WHERE uuid = 'url'"), "known-issue")
            let link = try Row.fetchOne(db, sql: "SELECT * FROM links WHERE uuid = 'optimistic'")
            XCTAssertEqual(link?["source_issue_uuid"] as String?, "known-issue")
            XCTAssertEqual(link?["origin_issue_uuid"] as String?, "known-issue")
            XCTAssertEqual(link?["origin_comment_uuid"] as String?, "known-comment")
            let payload = try XCTUnwrap(String.fetchOne(db, sql: "SELECT payload FROM pending_operations WHERE op_id = 'draft-op'"))
            let decoded = try JSONDecoder().decode(SyncPushPayload.self, from: Data(payload.utf8))
            XCTAssertEqual(decoded.commentOrigin?.issueUuid, "known-issue")
            XCTAssertEqual(decoded.commentOrigin?.commentUuid, "known-comment")
            XCTAssertEqual(decoded.links?.first?.targetUuid, "known-issue")
            XCTAssertEqual(decoded.bodyMd, "server-id:9")
        }
    }

    func testReplayDetachesReusedServerIDsWithoutMovingLocalContentOrReferences() async throws {
        let oldIssue = issueChange(seq: 5, uuid: "old-issue", body: "Local tombstone", deleted: true)
        let liveIssue = issueChange(seq: 6, uuid: "live-issue", body: "Local draft")
        let oldComment = SyncChange(serverSeq: 3, entity: .comment, op: .upsert, data: [
            "id": .number(5), "uuid": .string("old-comment"), "issueUuid": .string("old-issue"),
            "bodyMd": .string("Local comment"), "isDeleted": .bool(true),
        ])
        try await database.dbWriter.write { db in
            _ = try SyncChangeApplier.apply([oldIssue, liveIssue, oldComment], skippingUuids: [], in: db)
            try db.execute(sql: "INSERT INTO issue_labels VALUES ('old-issue', 'local')")
            try db.execute(sql: "INSERT INTO pending_memberships VALUES ('old-issue', 13, 0)")
            try db.execute(sql: """
                INSERT INTO links (uuid, source_issue_uuid, target_issue_uuid, link_type, created_at,
                                   origin_issue_uuid, origin_comment_uuid)
                VALUES ('local-link', 'old-issue', 'live-issue', 'derived_from', '', 'old-issue', 'old-comment')
                """)
        }
        let serverComment = SyncChange(serverSeq: 8, entity: .comment, op: .upsert, data: [
            "id": .number(5), "uuid": .string("server-comment"), "issueUuid": .string("server-issue"),
            "bodyMd": .string("Current server comment"), "isDeleted": .bool(true),
        ])
        let pages = [
            SyncChangesResponse(changes: [
                issueChange(seq: 5, uuid: "server-issue", body: "Current tombstone", deleted: true),
                issueChange(seq: 6, uuid: "server-task", type: "task", body: "Current task"),
                serverComment,
            ], latestSeq: 15, hasMore: true),
            SyncChangesResponse(changes: [
                issueChange(seq: 15, uuid: "old-issue", body: "Current original issue", deleted: true),
            ], latestSeq: 15, hasMore: false),
        ]

        for _ in 0..<2 {
            try await database.dbWriter.write { db in
                try db.execute(sql: "DELETE FROM sync_meta WHERE key = 'last_server_seq'")
            }
            transport.changePages = pages
            let summary = await engine.syncNow()
            XCTAssertTrue(summary.errors.isEmpty)
            XCTAssertEqual(summary.pulledCount, 4)
            try await database.dbWriter.read { db in
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT uuid FROM issues WHERE server_id = 5"), "server-issue")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT uuid FROM issues WHERE server_id = 6"), "server-task")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT uuid FROM issues WHERE server_id = 15"), "old-issue")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT uuid FROM comments WHERE server_id = 5"), "server-comment")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT body_md FROM issues WHERE uuid = 'live-issue' AND server_id IS NULL"), "Local draft")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT issue_uuid FROM comments WHERE uuid = 'old-comment' AND server_id IS NULL AND is_deleted = 1"), "old-issue")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT issue_uuid FROM issue_labels WHERE label_name = 'local'"), "old-issue")
                XCTAssertEqual(try String.fetchOne(db, sql: "SELECT issue_uuid FROM pending_memberships WHERE project_id = 13"), "old-issue")
                let link = try Row.fetchOne(db, sql: "SELECT * FROM links WHERE uuid = 'local-link'")
                XCTAssertEqual(link?["source_issue_uuid"] as String?, "old-issue")
                XCTAssertEqual(link?["target_issue_uuid"] as String?, "live-issue")
                XCTAssertEqual(link?["origin_issue_uuid"] as String?, "old-issue")
                XCTAssertEqual(link?["origin_comment_uuid"] as String?, "old-comment")
            }
        }
        XCTAssertEqual(transport.fetchedSinces, [0, 8, 0, 8])
    }

    func testPullAppliesPagesAndAdvancesCursor() async throws {
        transport.changePages = [
            SyncChangesResponse(
                changes: [
                    issueChange(seq: 1, uuid: "u-1", body: "memo one"),
                    issueChange(seq: 2, uuid: "u-2", type: "task", body: "task row"),
                ],
                latestSeq: 3,
                hasMore: true
            ),
            SyncChangesResponse(
                changes: [issueChange(seq: 3, uuid: "u-3", body: "memo three")],
                latestSeq: 3,
                hasMore: false
            ),
        ]

        let summary = await engine.syncNow()
        XCTAssertEqual(summary.pulledCount, 3)
        XCTAssertEqual(transport.fetchedSinces, [0, 2], "Second page resumes from the first page's max serverSeq")

        let counts = try await database.dbWriter.read { db in
            (
                memos: try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM issues WHERE type = 'memo'") ?? -1,
                tasks: try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM issues WHERE type = 'task'") ?? -1
            )
        }
        XCTAssertEqual(counts.memos, 2)
        XCTAssertEqual(counts.tasks, 1, "task rows are stored as-is (Phase 7 read cache seed)")

        let cursor = try database.syncMetaValue(for: SyncEngine.lastServerSeqKey)
        XCTAssertEqual(cursor, "3")
    }

    func testPullSkipsUuidsWithPendingOperations() async throws {
        let memo = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "local intent"))
        let uuid = try await database.dbWriter.read { db in
            try String.fetchOne(db, sql: "SELECT uuid FROM issues") ?? ""
        }
        XCTAssertLessThan(memo.id, 0)

        // Make push fail so the outbox row survives into the pull phase.
        transport.pushError = TestTransportError.offline
        _ = await engine.syncNow()

        // A remote change for the same uuid must NOT clobber local intent.
        transport.pushError = nil
        transport.pushResponder = { request in
            SyncPushResponse(results: [], latestSeq: 5) // no verdicts: op stays
        }
        transport.changePages = [
            SyncChangesResponse(
                changes: [issueChange(seq: 5, uuid: uuid, body: "remote clobber")],
                latestSeq: 5,
                hasMore: false
            ),
        ]
        _ = await engine.syncNow()

        let body = try await database.dbWriter.read { db in
            try String.fetchOne(db, sql: "SELECT body_md FROM issues WHERE uuid = ?", arguments: [uuid])
        }
        XCTAssertEqual(body, "local intent")
    }

    // MARK: - Offline-first list reads

    func testListMemosHonorsBookmarkAndSearchFilters() async throws {
        let plain = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "plain haystack memo"))
        let bookmarked = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "needle memo"))
        _ = try await dataSource.updateMemo(id: bookmarked.id, UpdateMemoRequest(bodyMd: nil, isBookmarked: true))

        let bookmarkedPage = try await dataSource.listMemos(queryItems: [
            URLQueryItem(name: "bookmarked", value: "true"),
        ])
        XCTAssertEqual(bookmarkedPage.data.map(\.id), [bookmarked.id])

        let searchPage = try await dataSource.listMemos(queryItems: [
            URLQueryItem(name: "search", value: "haystack"),
        ])
        XCTAssertEqual(searchPage.data.map(\.id), [plain.id])
        XCTAssertEqual(searchPage.total, 1)
    }

    // MARK: - Retry after failed runs

    func testSummaryReportsRemainingOutboxAfterTransportFailure() async throws {
        _ = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "stranded"))
        transport.pushError = TestTransportError.offline

        let failed = await engine.syncNow()
        XCTAssertEqual(failed.remainingOutboxCount, 1)
        XCTAssertFalse(failed.errors.isEmpty)

        transport.pushError = nil
        let recovered = await engine.syncNow()
        XCTAssertEqual(recovered.remainingOutboxCount, 0)
        XCTAssertTrue(recovered.errors.isEmpty)
        XCTAssertEqual(recovered.pushedCount, 1)
    }

    /// The regression behind the "offline memo never reached the server" bug:
    /// a push that fails right after connectivity returns (e.g. the VPN
    /// tunnel is not up yet) must retry on its own — no further external
    /// trigger arrives while the user stays on one screen.
    @MainActor
    func testSchedulerRetriesWithBackoffUntilOutboxDrains() async throws {
        _ = try await dataSource.createMemo(CreateMemoRequest(bodyMd: "retry me"))
        transport.pushError = TestTransportError.offline

        let scheduler = SyncScheduler(engine: engine, retryDelays: [0.05])
        scheduler.requestSync()

        // Wait for the first run to fail (its op transitions to 'failed').
        try await pollUntil("first run marks the op failed") { [database] in
            try await database!.dbWriter.read { db in
                try Int.fetchOne(
                    db,
                    sql: "SELECT COUNT(*) FROM pending_operations WHERE state = 'failed'"
                ) ?? 0
            } > 0
        }

        // Server becomes reachable; the scheduled retry must drain the outbox
        // without any external trigger.
        transport.pushError = nil
        try await pollUntil("retry drains the outbox") { [database] in
            try await database!.dbWriter.read { db in
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pending_operations") ?? -1
            } == 0
        }
    }

    /// Polls the condition every 50ms for up to 5s.
    private func pollUntil(
        _ what: String,
        _ condition: () async throws -> Bool
    ) async throws {
        for _ in 0..<100 {
            if try await condition() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("Timed out waiting for: \(what)")
    }
}

/// Remote stub that fails every call: guarantees the offline paths under test
/// never silently fall back to the network.
private struct UnreachableRemote: MemoDataSource {
    struct Unreachable: Error {}
    func listMemos(queryItems: [URLQueryItem]) async throws -> MemoListResponse { throw Unreachable() }
    func getMemo(id: Int) async throws -> Memo { throw Unreachable() }
    func createMemo(_ request: CreateMemoRequest) async throws -> Memo { throw Unreachable() }
    func updateMemo(id: Int, _ request: UpdateMemoRequest) async throws -> Memo { throw Unreachable() }
    func deleteMemo(id: Int) async throws { throw Unreachable() }
    func bookmarkMemo(id: Int) async throws -> Memo { throw Unreachable() }
    func unbookmarkMemo(id: Int) async throws -> Memo { throw Unreachable() }
    func promotePreview(memoId: Int) async throws -> PromotePreviewResponse { throw Unreachable() }
    func listComments(memoId: Int) async throws -> [Comment] { throw Unreachable() }
    func createComment(memoId: Int, _ request: CreateCommentRequest) async throws -> Comment { throw Unreachable() }
    func updateComment(memoId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment { throw Unreachable() }
    func deleteComment(memoId: Int, commentId: Int) async throws { throw Unreachable() }
}
