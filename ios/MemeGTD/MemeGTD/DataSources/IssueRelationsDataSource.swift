import Foundation

/// Data access seam for the cross-issue relations shown on detail screens:
/// issue-to-issue links, URL links, and the activity log timeline.
protocol IssueRelationsDataSource {
    // Issue links
    func listLinks(issueId: Int) async throws -> [IssueLink]
    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse
    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse
    func deleteLink(linkId: Int) async throws

    // URL links
    func listUrlLinks(issueId: Int) async throws -> [UrlLink]
    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink
    func deleteUrlLink(urlLinkId: Int) async throws

    // Activity log (always fetched oldest-first for the timeline)
    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry]
}

/// Server-backed implementation: a thin wrapper around `APIClient`.
struct RemoteIssueRelationsDataSource: IssueRelationsDataSource {
    var client = APIClient.shared
    var localPendingTasks: LocalIssueRelationsDataSource?

    // MARK: - Issue links

    func listLinks(issueId: Int) async throws -> [IssueLink] {
        guard let localPendingTasks else {
            return try await client.get(path: "/api/issues/\(issueId)/links")
        }

        let relations = try await localPendingTasks.pendingTaskRelations(id: issueId)
        let local = try await localPendingTasks.listLinks(issueId: issueId)
        guard let id = relations.serverID else {
            let counterpartIDs = Set(local.filter { $0.direction == .outgoing }.map(\.targetIssueId))
            return local + (relations.links ?? []).filter { !counterpartIDs.contains($0.targetIssueId) }
        }
        do {
            let remote: [IssueLink] = try await client.get(path: "/api/issues/\(id)/links")
            let remoteCounterparts = Set(remote.map { $0.targetIssue.id })
            return remote + local.filter { $0.id < 0 && !remoteCounterparts.contains($0.targetIssue.id) }
        } catch where OfflineFirstSupport.isNetworkError(error) {
            return local
        }
    }

    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse {
        try await client.post(path: "/api/links", body: request)
    }

    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse {
        try await client.patch(path: "/api/links/\(linkId)", body: request)
    }

    func deleteLink(linkId: Int) async throws {
        try await client.delete(path: "/api/links/\(linkId)")
    }

    // MARK: - URL links

    func listUrlLinks(issueId: Int) async throws -> [UrlLink] {
        if let localPendingTasks {
            let relations = try await localPendingTasks.pendingTaskRelations(id: issueId)
            if let urls = relations.urls { return urls }
            guard let id = relations.serverID else { return [] }
            return try await client.get(path: "/api/issues/\(id)/url-links")
        }
        return try await client.get(path: "/api/issues/\(issueId)/url-links")
    }

    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink {
        try await client.post(path: "/api/issues/\(issueId)/url-links", body: request)
    }

    func deleteUrlLink(urlLinkId: Int) async throws {
        try await client.delete(path: "/api/url-links/\(urlLinkId)")
    }

    // MARK: - Activity log

    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry] {
        let relations = try await localPendingTasks?.pendingTaskRelations(id: issueId)
        let resolvedID = relations?.serverID ?? issueId
        let local = try await localPendingTasks?.listActivityLog(issueId: resolvedID) ?? []
        guard resolvedID > 0 else { return local }

        do {
            let remote: [ActivityLogEntry] = try await client.get(
                path: "/api/activity-log/issues/\(resolvedID)",
                queryItems: [URLQueryItem(name: "order", value: "asc")]
            )
            let counterpartIDs = Set(remote.filter { $0.eventType == "link.created" }.map {
                $0.payload[$0.payload["source_issue_id"]?.intValue == resolvedID
                    ? "target_issue_id" : "source_issue_id"]?.intValue
            })
            return remote + local.filter {
                !counterpartIDs.contains($0.payload[$0.payload["source_issue_id"]?.intValue == resolvedID
                    ? "target_issue_id" : "source_issue_id"]?.intValue)
            }
        } catch where OfflineFirstSupport.isNetworkError(error) {
            return local
        }
    }
}
