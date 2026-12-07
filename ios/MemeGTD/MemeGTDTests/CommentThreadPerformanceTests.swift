import Combine
import GRDB
import XCTest
@testable import MemeGTD

final class CommentThreadPerformanceTests: XCTestCase {
    @MainActor
    func testReplyDraftChangesDoNotPublishDetailChanges() {
        let article = ArticleDetailViewModel(articleId: 1)
        let task = TaskDetailViewModel(taskId: 1)
        let memo = MemoDetailViewModel(memoId: 1)
        var detailChanges = 0
        var draftChanges = 0
        let detailObservers = [
            article.objectWillChange.sink { _ in detailChanges += 1 },
            task.objectWillChange.sink { _ in detailChanges += 1 },
            memo.objectWillChange.sink { _ in detailChanges += 1 },
        ]
        let draftObservers = [article.replyDraft, task.replyDraft, memo.replyDraft].map { draft in
            draft.objectWillChange.sink { _ in draftChanges += 1 }
        }

        article.replyBody = "Adding an article comment"
        task.replyDraft.text = "Editing a task comment"
        memo.replyBody = "Adding a memo comment"

        withExtendedLifetime((detailObservers, draftObservers)) {
            XCTAssertEqual(detailChanges, 0)
            XCTAssertEqual(draftChanges, 3)
            XCTAssertEqual(task.replyBody, "Editing a task comment")
        }
    }

    func testPreparingHistoryStillSeedsObservedThreadBeforeSync() async throws {
        let database = try AppDatabase.makeInMemory()
        let endpoint = "http://localhost:3001"
        let store = OfflineThreadStore(database: database, onLocalWrite: {}, endpoint: endpoint)
        let original = comment(id: 701, body: "Original remote comment")
        var remoteFetches = 0

        try await store.prepareComments(id: 700) {
            remoteFetches += 1
            return [original]
        }
        try await store.prepareComments(id: 700) {
            remoteFetches += 1
            return []
        }

        let seeded = try await database.dbWriter.read { db in
            try ThreadDelivery.read(db, id: 700, endpoint: endpoint)
        }
        XCTAssertTrue(seeded.historyAvailable)
        XCTAssertEqual(seeded.comments, [original])
        XCTAssertEqual(remoteFetches, 1)

        try await database.dbWriter.write { db in
            let date = "2026-01-01T00:00:00.000Z"
            try IssueRecord(
                uuid: "issue-700", serverId: 700, type: "task", title: "Task",
                bodyMd: "", status: "next", taskKind: "action", createdAt: date, updatedAt: date
            ).insert(db)
            try CommentRecord(
                uuid: "comment-701", serverId: 701, issueUuid: "issue-700",
                bodyMd: "Updated by another device", createdAt: date, updatedAt: date
            ).insert(db)
        }
        try database.setSyncMetaValue("1", for: "initial_pull_complete")

        try await store.prepareComments(id: 700) {
            remoteFetches += 1
            return []
        }
        let synced = try await database.dbWriter.read { db in
            try ThreadDelivery.read(db, id: 700, endpoint: endpoint)
        }
        XCTAssertEqual(remoteFetches, 1)
        XCTAssertEqual(synced.comments.map(\.bodyMd), ["Updated by another device"])
        XCTAssertNotEqual(seeded, synced)
    }

    private func comment(id: Int, body: String) -> Comment {
        Comment(id: id, issueId: 700, bodyMd: body,
                createdAt: "2026-01-01T00:00:00.000Z", updatedAt: "2026-01-01T00:00:00.000Z")
    }
}
