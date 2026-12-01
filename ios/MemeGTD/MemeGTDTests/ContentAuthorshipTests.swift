import GRDB
import XCTest
@testable import MemeGTD

final class ContentAuthorshipTests: XCTestCase {
    func testLabelsFollowTheCreatorAndLatestEditor() {
        XCTAssertNil(ContentAuthorship(createdBy: nil, lastEditedBy: nil, isComment: true))
        XCTAssertNil(ContentAuthorship(createdBy: .human, lastEditedBy: .human, isComment: false))
        XCTAssertEqual(ContentAuthorship(createdBy: .ai, lastEditedBy: nil, isComment: false)?.label, "AI created")
        XCTAssertEqual(ContentAuthorship(createdBy: .ai, lastEditedBy: nil, isComment: true)?.label, "AI commented")
        XCTAssertEqual(ContentAuthorship(createdBy: .ai, lastEditedBy: .human, isComment: false)?.label, "AI and Human edited")
        XCTAssertEqual(ContentAuthorship(createdBy: .ai, lastEditedBy: .ai, isComment: true)?.label, "AI edited")
    }

    @MainActor
    func testLegacyCommentPayloadDecodesWithoutAnAIBadge() throws {
        let payload = """
            {"id":1,"issueId":2,"bodyMd":"legacy","createdAt":"start","updatedAt":"start"}
            """
        let comment = try JSONDecoder().decode(Comment.self, from: Data(payload.utf8))
        XCTAssertNil(ContentAuthorship(createdBy: comment.createdBy, lastEditedBy: comment.lastEditedBy, isComment: true))
    }

    func testPulledProvenanceSurvivesStatusAndNoOpBodyEdits() throws {
        let database = try AppDatabase.makeInMemory()
        try database.dbWriter.write { db in
            let task = SyncChange(serverSeq: 1, entity: .issue, op: .upsert, data: [
                "uuid": .string("task"), "id": .number(1), "type": .string("task"),
                "title": .string("title"), "bodyMd": .string("- [ ] item"),
                "createdBy": .string("ai"), "titleLastEditedBy": .string("human"),
                "bodyLastEditedBy": .string("ai")
            ])
            let comment = SyncChange(serverSeq: 2, entity: .comment, op: .upsert, data: [
                "uuid": .string("comment"), "id": .number(2), "issueUuid": .string("task"),
                "bodyMd": .string("- [ ] reply"), "createdBy": .string("ai"), "lastEditedBy": .string("ai")
            ])
            _ = try SyncChangeApplier.apply([task, comment], skippingUuids: [], in: db)
            try LocalTaskStore.updateTaskFields(db, uuid: "task", currentStatus: nil, title: nil,
                                                bodyMd: "- [ ] item", status: "waiting", now: "status-change")
            try LocalCommentStore.updateCommentBody(db, uuid: "comment", bodyMd: "- [ ] reply", now: "no-op")
            let taskRow = try XCTUnwrap(LocalTaskStore.fetchTaskRow(db, id: 1))
            let initialTask = try LocalTaskStore.taskItem(from: taskRow, db: db)
            XCTAssertEqual(initialTask.createdBy, .ai)
            XCTAssertEqual(initialTask.titleLastEditedBy, .human)
            XCTAssertEqual(initialTask.bodyLastEditedBy, .ai)
            let initialComment = try XCTUnwrap(LocalCommentStore.listComments(db, issueUuid: "task", issueId: 1).first)
            XCTAssertEqual(initialComment.createdBy, .ai)
            XCTAssertEqual(initialComment.lastEditedBy, .ai)

            try LocalTaskStore.updateTaskFields(db, uuid: "task", currentStatus: "waiting", title: nil,
                                                bodyMd: "- [x] item", status: nil, now: "checkbox-change")
            try LocalCommentStore.updateCommentBody(db, uuid: "comment", bodyMd: "- [x] reply", now: "checkbox-change")
            let editedTaskRow = try XCTUnwrap(LocalTaskStore.fetchTaskRow(db, id: 1))
            let editedTask = try LocalTaskStore.taskItem(from: editedTaskRow, db: db)
            let editedComment = try XCTUnwrap(LocalCommentStore.listComments(db, issueUuid: "task", issueId: 1).first)
            XCTAssertEqual(editedTask.createdBy, .ai)
            XCTAssertEqual(editedTask.bodyLastEditedBy, .human)
            XCTAssertEqual(editedComment.createdBy, .ai)
            XCTAssertEqual(editedComment.lastEditedBy, .human)
        }
    }
}
