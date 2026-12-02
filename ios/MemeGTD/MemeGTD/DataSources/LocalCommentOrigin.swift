import GRDB

nonisolated enum LocalCommentOrigin {
    static func insert(
        _ db: Database, origin: CommentOrigin?, issueUuid: String, now: String, cacheEndpoint: String? = nil
    ) throws -> SyncCommentOrigin? {
        guard let origin else { return nil }

        let issueColumn = origin.issueId > 0 ? "server_id" : "rowid"
        let localOriginIssue = try String.fetchOne(
            db,
            sql: "SELECT uuid FROM issues WHERE \(issueColumn) = ? AND is_deleted = 0",
            arguments: [abs(origin.issueId)]
        )
        let originIssueUuid = localOriginIssue ?? "server-id:\(origin.issueId)"
        let comment = try LocalCommentStore.fetchCommentRow(db, issueUuid: originIssueUuid, id: origin.commentId)
        let originCommentUuid: String
        if let comment, localOriginIssue != nil || cacheEndpoint != nil {
            originCommentUuid = comment["uuid"]
        } else if let cacheEndpoint,
                  origin.issueId > 0, origin.commentId > 0,
                  try ThreadDelivery.read(db, id: origin.issueId, endpoint: cacheEndpoint)
                    .comments.contains(where: { $0.id == origin.commentId }) {
            originCommentUuid = "server-id:\(origin.commentId)"
        } else {
            throw LocalMemoError.commentNotFound
        }
        try db.execute(
            sql: """
                INSERT INTO links (
                    uuid, source_issue_uuid, target_issue_uuid, link_type, created_at,
                    origin_issue_uuid, origin_comment_uuid, origin_comment_id
                ) VALUES (?, ?, ?, 'derived_from', ?, ?, ?, ?)
                """,
            arguments: [
                UUIDv7.generate(), issueUuid, originIssueUuid, now, originIssueUuid, originCommentUuid,
                origin.commentId
            ]
        )
        return SyncCommentOrigin(issueUuid: originIssueUuid, commentUuid: originCommentUuid)
    }
}
