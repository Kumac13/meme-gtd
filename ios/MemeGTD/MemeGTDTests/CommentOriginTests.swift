import GRDB
import XCTest
@testable import MemeGTD

final class CommentOriginTests: XCTestCase {
    @MainActor
    func testCommentDraftFormattingWithInternalFence() {
        let original = "First\n\n```swift\nlet count = 1\n```"
        XCTAssertEqual(CommentCreationKind.task.initialBody(from: original, issueId: 12), "from: #12\n````md\n\(original)\n````")
        XCTAssertEqual(CommentCreationKind.memo.initialBody(from: "A\r\n\r\nB", issueId: 12), "> A\n> \n> B")
        XCTAssertEqual(CommentCreationKind.article.initialBody(from: original, issueId: 12), original)
    }

    @MainActor
    func testCreatingMemoFromPendingCommentPersistsBidirectionalProvenanceAndSyncPayload() async throws {
        let database = try AppDatabase.makeInMemory()
        let memos = OfflineFirstMemoDataSource(database: database, remote: RemoteMemoDataSource())
        let relations = LocalIssueRelationsDataSource(database: database)
        let original = try await memos.createMemo(CreateMemoRequest(bodyMd: "Original"))
        let comment = try await memos.createComment(memoId: original.id, CreateCommentRequest(bodyMd: "A comment"))
        let created = try await memos.createMemo(CreateMemoRequest(
            bodyMd: "Edited contents",
            commentOrigin: CommentOrigin(issueId: original.id, commentId: comment.id)
        ))

        let inbound = try await relations.listLinks(issueId: original.id)
        let outbound = try await relations.listLinks(issueId: created.id)
        XCTAssertEqual(inbound.first?.targetIssue.id, created.id)
        XCTAssertEqual(inbound.first?.originCommentId, comment.id)
        XCTAssertEqual(outbound.first?.targetIssue.id, original.id)
        XCTAssertEqual(outbound.first?.originIssueId, original.id)
        XCTAssertEqual(outbound.first?.originCommentId, comment.id)
        let activity = try await relations.listActivityLog(issueId: created.id)
        XCTAssertEqual(activity.first?.payload["origin_comment_id"]?.intValue, comment.id)

        let draft = try await database.dbWriter.read { db in
            try Row.fetchOne(db, sql: """
                SELECT o.payload, l.origin_issue_uuid, l.origin_comment_uuid
                FROM links l JOIN pending_operations o ON o.target_uuid = l.source_issue_uuid
                WHERE o.entity = 'memo'
                """)
        }
        let row = try XCTUnwrap(draft)
        let payload = try JSONDecoder().decode(SyncPushPayload.self, from: Data((row["payload"] as String).utf8))
        XCTAssertEqual(payload.bodyMd, "Edited contents")
        XCTAssertEqual(payload.commentOrigin?.issueUuid, row["origin_issue_uuid"] as String)
        XCTAssertEqual(payload.commentOrigin?.commentUuid, row["origin_comment_uuid"] as String)
    }

    @MainActor
    func testPullReplacesOptimisticLinkAndRetainsProvenanceWhenDirectionChanges() async throws {
        let database = try AppDatabase.makeInMemory()
        let memos = LocalMemoDataSource(database: database)
        let relations = LocalIssueRelationsDataSource(database: database)
        let original = try await memos.createMemo(CreateMemoRequest(bodyMd: "Original"))
        let comment = try await memos.createComment(memoId: original.id, CreateCommentRequest(bodyMd: "Source comment"))
        let created = try await memos.createMemo(CreateMemoRequest(
            bodyMd: "Derived",
            commentOrigin: CommentOrigin(issueId: original.id, commentId: comment.id)
        ))

        let now = ISO8601Millis.now()
        _ = try await database.dbWriter.write { db in
            let row = try XCTUnwrap(Row.fetchOne(db, sql: "SELECT * FROM links"))
            return try SyncChangeApplier.apply([SyncChange(
                serverSeq: 1, entity: .link, op: .upsert, data: [
                    "id": .number(71),
                    "sourceIssueUuid": .string(row["target_issue_uuid"]),
                    "targetIssueUuid": .string(row["source_issue_uuid"]),
                    "linkType": .string("parent"),
                    "createdAt": .string(now),
                    "originIssueUuid": .string(row["origin_issue_uuid"]),
                    "originCommentUuid": .string(row["origin_comment_uuid"])
                ]
            )], skippingUuids: [], in: db)
        }

        let links = try await relations.listLinks(issueId: created.id)
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual(links.first?.id, 71)
        XCTAssertEqual(links.first?.direction, .incoming)
        XCTAssertEqual(links.first?.originIssueId, original.id)
        XCTAssertEqual(links.first?.originCommentId, comment.id)

        _ = try await database.dbWriter.write { db in
            try SyncChangeApplier.apply([
                SyncChange(serverSeq: 2, entity: .link, op: .delete, data: ["id": .number(71)])
            ], skippingUuids: [], in: db)
        }
        let afterDelete = try await relations.listLinks(issueId: created.id)
        XCTAssertTrue(afterDelete.isEmpty)
    }

}
