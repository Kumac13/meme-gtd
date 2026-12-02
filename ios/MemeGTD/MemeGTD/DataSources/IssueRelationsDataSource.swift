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
        if let localPendingTasks {
            let relations = try await localPendingTasks.pendingTaskRelations(id: issueId)
            if let links = relations.links { return links }
            guard let id = relations.serverID else { return [] }
            return try await client.get(path: "/api/issues/\(id)/links")
        }
        return try await client.get(path: "/api/issues/\(issueId)/links")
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
        try await client.get(
            path: "/api/activity-log/issues/\(issueId)",
            queryItems: [URLQueryItem(name: "order", value: "asc")]
        )
    }
}
