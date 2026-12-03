import Foundation
import GRDB

/// Error carrying the server's validation messages for local link operations
/// (English, user-facing, same wording as LinkService / urlLinkRepository).
nonisolated struct LocalIssueRelationsError: Error, LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// Standalone-mode `IssueRelationsDataSource` (offline support plan Phase 9),
/// active while Storage Mode is "Standalone".
///
/// Issue-to-issue links and URL links live in the local `links` / `url_links`
/// tables (AppDatabase migration 003_links); reads and mutations
/// work fully locally. Links are not part of the sync change feed, so these
/// tables only ever contain rows created in Standalone mode.
///
/// createLink ports the LinkService validations that need no graph traversal
/// (self-reference, existence, one link per issue pair). The inverse parent-child and
/// circular-hierarchy checks are NOT ported — the recursive ancestor walk is
/// server logic out of scope for this phase.
///
/// The activity log is server-computed and answers an empty timeline.
nonisolated final class LocalIssueRelationsDataSource: IssueRelationsDataSource {
    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    // MARK: - Issue resolution

    /// Minimal issue row for link purposes: local uuid + the integer id the
    /// protocol speaks (server_id or -rowid) + display fields.
    private struct IssueRef {
        let uuid: String
        let id: Int
        let type: String
        let title: String
        let status: String?
    }

    private static let issueSelect = """
        SELECT i.rowid AS local_rowid, i.uuid, i.server_id, i.type, i.status,
          COALESCE(i.title, SUBSTR(i.body_md, 1, 100)) AS display_title
        FROM issues i
        """

    private static func issueRef(from row: Row) -> IssueRef {
        let serverId: Int? = row["server_id"]
        let rowid: Int64 = row["local_rowid"]
        return IssueRef(
            uuid: row["uuid"],
            id: serverId ?? -Int(rowid),
            type: row["type"],
            title: row["display_title"] ?? "",
            status: row["status"]
        )
    }

    /// Resolves the protocol's integer issue id (positive = server_id,
    /// negative = -rowid), excluding deleted rows — the same visibility rule
    /// LinkService applies.
    private static func fetchIssue(_ db: Database, id: Int) throws -> IssueRef? {
        let row: Row?
        if id > 0 {
            row = try Row.fetchOne(
                db,
                sql: issueSelect + " WHERE i.server_id = ? AND i.is_deleted = 0",
                arguments: [id]
            )
        } else {
            row = try Row.fetchOne(
                db,
                sql: issueSelect + " WHERE i.rowid = ? AND i.is_deleted = 0",
                arguments: [-id]
            )
        }
        return row.map(issueRef(from:))
    }

    private static func fetchIssue(_ db: Database, uuid: String) throws -> IssueRef? {
        let row = try Row.fetchOne(
            db,
            sql: issueSelect + " WHERE i.uuid = ? AND i.is_deleted = 0",
            arguments: [uuid]
        )
        return row.map(issueRef(from:))
    }

    nonisolated struct PendingTaskRelations {
        let serverID: Int?
        let links: [IssueLink]?
        let urls: [UrlLink]?
    }

    // The Task create operation owns the complete offline relation draft.
    // Once acknowledged it disappears and reads use ordinary server relations.
    func pendingTaskRelations(id: Int) async throws -> PendingTaskRelations {
        try await database.dbWriter.read { db in
            guard let issue = try Self.fetchIssue(db, id: id) else {
                return PendingTaskRelations(serverID: id > 0 ? id : nil, links: nil, urls: nil)
            }
            let serverID = issue.id > 0 ? issue.id : nil
            guard issue.type == "task", let op = try PendingOperationRecord.fetchOne(db, sql: """
                SELECT * FROM pending_operations
                WHERE entity = 'task' AND op_type = 'create' AND target_uuid = ?
                """, arguments: [issue.uuid]), let data = op.payload?.data(using: .utf8) else {
                return PendingTaskRelations(serverID: serverID, links: nil, urls: nil)
            }
            let payload = try JSONDecoder().decode(SyncPushPayload.self, from: data)
            let links = try (payload.links ?? []).enumerated().compactMap { (index, link) -> IssueLink? in
                guard let linkType = LinkType(rawValue: link.linkType) else { return nil }
                let target: IssueRef?
                if let targetUuid = link.targetUuid {
                    target = try Self.fetchIssue(db, uuid: targetUuid)
                } else if let targetId = link.targetId {
                    target = try Self.fetchIssue(db, id: targetId)
                } else {
                    target = nil
                }
                let display: TargetIssue
                if let target {
                    display = TargetIssue(id: target.id, type: target.type, title: target.title, status: target.status)
                } else if let targetId = link.targetId, let type = link.targetType, let title = link.targetTitle {
                    display = TargetIssue(id: targetId, type: type, title: title, status: nil)
                } else {
                    return nil
                }
                return IssueLink(id: -index - 1, sourceIssueId: issue.id, targetIssueId: display.id,
                    linkType: linkType, createdAt: op.createdAt, direction: .outgoing, targetIssue: display)
            }
            let urls = (payload.urlLinks ?? []).enumerated().map { (index, link) in
                UrlLink(id: -index - 1, issueId: issue.id, url: link.url, title: link.title, createdAt: op.createdAt)
            }
            return PendingTaskRelations(serverID: serverID, links: links, urls: urls)
        }
    }

    // MARK: - Issue links

    func listLinks(issueId: Int) async throws -> [IssueLink] {
        try await database.dbWriter.read { db in
            guard let issue = try Self.fetchIssue(db, id: issueId) else { return [] }

            // Same order as linkRepository.listLinks: created_at ASC, both
            // directions.
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT l.rowid AS local_rowid, l.*,
                           COALESCE(c.server_id, -c.rowid, l.origin_comment_id) AS resolved_origin_comment_id
                    FROM links l LEFT JOIN comments c ON c.uuid = l.origin_comment_uuid
                    WHERE l.source_issue_uuid = ? OR l.target_issue_uuid = ?
                    ORDER BY l.created_at ASC
                    """,
                arguments: [issue.uuid, issue.uuid]
            )

            return try rows.compactMap { row -> IssueLink? in
                let sourceUuid: String = row["source_issue_uuid"]
                let targetUuid: String = row["target_issue_uuid"]
                let direction: LinkDirection = sourceUuid == issue.uuid ? .outgoing : .incoming
                let otherUuid = direction == .outgoing ? targetUuid : sourceUuid

                // A dangling link (counterpart hard-deleted) has no integer
                // id to surface; drop it from the list.
                guard let other = try Self.fetchIssue(db, uuid: otherUuid) else { return nil }

                let serverId: Int? = row["server_id"]
                let rowid: Int64 = row["local_rowid"]
                let rawType: String = row["link_type"]
                guard let linkType = LinkType(rawValue: rawType) else { return nil }

                let originIssueUuid: String? = row["origin_issue_uuid"]
                let originIssue = try originIssueUuid.flatMap { try Self.fetchIssue(db, uuid: $0) }

                return IssueLink(
                    id: serverId ?? -Int(rowid),
                    sourceIssueId: direction == .outgoing ? issue.id : other.id,
                    targetIssueId: direction == .outgoing ? other.id : issue.id,
                    linkType: linkType,
                    createdAt: row["created_at"],
                    direction: direction,
                    targetIssue: TargetIssue(
                        id: other.id,
                        type: other.type,
                        title: other.title,
                        status: other.status
                    ),
                    originIssueId: originIssue?.id,
                    originCommentId: row["resolved_origin_comment_id"]
                )
            }
        }
    }

    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse {
        let uuid = UUIDv7.generate()
        let now = ISO8601Millis.now()

        return try await database.dbWriter.write { db in
            // LinkService validations 1-4 (same messages).
            if request.sourceIssueId == request.targetIssueId {
                throw LocalIssueRelationsError("Cannot link issue to itself (ID: \(request.sourceIssueId))")
            }
            guard let source = try Self.fetchIssue(db, id: request.sourceIssueId) else {
                throw LocalIssueRelationsError("Issue #\(request.sourceIssueId) not found")
            }
            guard let target = try Self.fetchIssue(db, id: request.targetIssueId) else {
                throw LocalIssueRelationsError("Issue #\(request.targetIssueId) not found")
            }
            // 2つの Issue の間の関係は1種類のみ。種類・向きを問わず、
            // すでにリンクがあれば作成しない（LinkService と同じ決まり）。
            let existing = try Row.fetchOne(
                db,
                sql: """
                    SELECT source_issue_uuid, link_type FROM links
                    WHERE (source_issue_uuid = ? AND target_issue_uuid = ?)
                       OR (source_issue_uuid = ? AND target_issue_uuid = ?)
                    ORDER BY rowid
                    LIMIT 1
                    """,
                arguments: [source.uuid, target.uuid, target.uuid, source.uuid]
            )
            if let existing {
                let existingSourceUuid: String = existing["source_issue_uuid"]
                let existingType: String = existing["link_type"]
                let sameDirection = existingSourceUuid == source.uuid
                let existingSourceId = sameDirection ? request.sourceIssueId : request.targetIssueId
                let existingTargetId = sameDirection ? request.targetIssueId : request.sourceIssueId
                throw LocalIssueRelationsError(
                    "Link already exists (source: \(existingSourceId), target: \(existingTargetId), type: \(existingType))"
                )
            }

            try db.execute(
                sql: """
                    INSERT INTO links (uuid, server_id, source_issue_uuid, target_issue_uuid, link_type, created_at)
                    VALUES (?, NULL, ?, ?, ?, ?)
                    """,
                arguments: [uuid, source.uuid, target.uuid, request.linkType.rawValue, now]
            )
            let rowid = try Int64.fetchOne(
                db,
                sql: "SELECT rowid FROM links WHERE uuid = ?",
                arguments: [uuid]
            ) ?? 0

            return CreateLinkResponse(
                id: -Int(rowid),
                sourceIssueId: request.sourceIssueId,
                targetIssueId: request.targetIssueId,
                linkType: request.linkType,
                createdAt: now
            )
        }
    }

    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse {
        try await database.dbWriter.write { db in
            let idColumn = linkId > 0 ? "server_id" : "rowid"
            let storedID = linkId > 0 ? linkId : -linkId
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT rowid AS local_rowid, * FROM links WHERE \(idColumn) = ?",
                arguments: [storedID]
            ) else {
                throw LocalIssueRelationsError("Link #\(linkId) not found")
            }

            let sourceUUID: String = row["source_issue_uuid"]
            let targetUUID: String = row["target_issue_uuid"]
            guard let source = try Self.fetchIssue(db, id: request.sourceIssueId),
                  let target = try Self.fetchIssue(db, id: request.targetIssueId),
                  source.uuid != target.uuid,
                  Set([source.uuid, target.uuid]) == Set([sourceUUID, targetUUID]) else {
                throw LocalIssueRelationsError("The linked issues cannot be changed")
            }

            let rowID: Int64 = row["local_rowid"]
            if request.linkType == .parent || request.linkType == .child {
                let ancestor = request.linkType == .parent ? source : target
                let descendant = request.linkType == .parent ? target : source
                let closesCycle = try Bool.fetchOne(db, sql: """
                    WITH RECURSIVE descendants(uuid) AS (
                        SELECT ?
                        UNION
                        SELECT CASE WHEN links.link_type = 'parent'
                            THEN links.target_issue_uuid ELSE links.source_issue_uuid END
                        FROM links JOIN descendants ON
                            (links.link_type = 'parent' AND links.source_issue_uuid = descendants.uuid) OR
                            (links.link_type = 'child' AND links.target_issue_uuid = descendants.uuid)
                        WHERE links.rowid != ?
                    )
                    SELECT EXISTS(SELECT 1 FROM descendants WHERE uuid = ?)
                    """, arguments: [descendant.uuid, rowID, ancestor.uuid]) ?? false
                if closesCycle {
                    throw LocalIssueRelationsError("Circular relationship detected: This change would form a cycle in the parent-child hierarchy")
                }
            }

            try db.execute(
                sql: """
                    UPDATE links SET source_issue_uuid = ?, target_issue_uuid = ?, link_type = ?
                    WHERE \(idColumn) = ?
                    """,
                arguments: [source.uuid, target.uuid, request.linkType.rawValue, storedID]
            )
            return CreateLinkResponse(
                id: linkId,
                sourceIssueId: source.id,
                targetIssueId: target.id,
                linkType: request.linkType,
                createdAt: row["created_at"]
            )
        }
    }

    func deleteLink(linkId: Int) async throws {
        try await database.dbWriter.write { db in
            if linkId > 0 {
                try db.execute(sql: "DELETE FROM links WHERE server_id = ?", arguments: [linkId])
            } else {
                try db.execute(sql: "DELETE FROM links WHERE rowid = ?", arguments: [-linkId])
            }
            if db.changesCount == 0 {
                throw LocalIssueRelationsError("Link #\(linkId) not found")
            }
        }
    }

    // MARK: - URL links

    func listUrlLinks(issueId: Int) async throws -> [UrlLink] {
        try await database.dbWriter.read { db in
            guard let issue = try Self.fetchIssue(db, id: issueId) else { return [] }

            // Same order as urlLinkRepository.listUrlLinks: created_at ASC.
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT u.rowid AS local_rowid, u.*
                    FROM url_links u
                    WHERE u.issue_uuid = ?
                    ORDER BY u.created_at ASC
                    """,
                arguments: [issue.uuid]
            )
            return rows.map { row in
                let serverId: Int? = row["server_id"]
                let rowid: Int64 = row["local_rowid"]
                return UrlLink(
                    id: serverId ?? -Int(rowid),
                    issueId: issueId,
                    url: row["url"],
                    title: row["title"],
                    createdAt: row["created_at"]
                )
            }
        }
    }

    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink {
        let uuid = UUIDv7.generate()
        let now = ISO8601Millis.now()

        return try await database.dbWriter.write { db in
            guard let issue = try Self.fetchIssue(db, id: issueId) else {
                throw LocalIssueRelationsError("Issue #\(issueId) not found")
            }
            try db.execute(
                sql: """
                    INSERT INTO url_links (uuid, server_id, issue_uuid, url, title, created_at)
                    VALUES (?, NULL, ?, ?, ?, ?)
                    """,
                arguments: [uuid, issue.uuid, request.url, request.title, now]
            )
            let rowid = try Int64.fetchOne(
                db,
                sql: "SELECT rowid FROM url_links WHERE uuid = ?",
                arguments: [uuid]
            ) ?? 0

            return UrlLink(
                id: -Int(rowid),
                issueId: issueId,
                url: request.url,
                title: request.title,
                createdAt: now
            )
        }
    }

    func deleteUrlLink(urlLinkId: Int) async throws {
        try await database.dbWriter.write { db in
            if urlLinkId > 0 {
                try db.execute(sql: "DELETE FROM url_links WHERE server_id = ?", arguments: [urlLinkId])
            } else {
                try db.execute(sql: "DELETE FROM url_links WHERE rowid = ?", arguments: [-urlLinkId])
            }
            if db.changesCount == 0 {
                throw LocalIssueRelationsError("URL link #\(urlLinkId) not found")
            }
        }
    }

    // MARK: - Activity log (server-only)

    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry] {
        try await listLinks(issueId: issueId).compactMap { link in
            guard let originIssueId = link.originIssueId, let originCommentId = link.originCommentId else {
                return nil
            }
            let side = link.direction == .outgoing ? "target" : "source"
            return ActivityLogEntry(
                id: link.id > 0 ? -link.id : Int.min - link.id,
                eventType: "link.created", occurredAt: link.createdAt, sourceType: "sync",
                payload: [
                    "source_issue_id": .int(link.sourceIssueId),
                    "target_issue_id": .int(link.targetIssueId),
                    "\(side)_issue_type": .string(link.targetIssue.type),
                    "\(side)_issue_title": .string(link.targetIssue.title),
                    "origin_issue_id": .int(originIssueId),
                    "origin_comment_id": .int(originCommentId),
                    "link_id": .int(link.id)
                ],
                issueId: issueId, projectId: nil, labelId: nil
            )
        }
    }
}
