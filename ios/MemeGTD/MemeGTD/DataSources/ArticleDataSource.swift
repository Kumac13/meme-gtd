import Foundation

/// Data access seam for articles.
protocol ArticleDataSource: CommentHistoryPreparing {
    func listArticles(queryItems: [URLQueryItem]) async throws -> ArticleListResponse
    /// Same `/api/articles` endpoint as `listArticles`, but decoded into the
    /// slim shape the link-picker search uses.
    func searchArticles(queryItems: [URLQueryItem]) async throws -> SearchArticlesResponse
    func getArticle(id: Int) async throws -> Article
    func createArticle(_ request: CreateManualArticleRequest) async throws -> Article
    func updateArticle(id: Int, _ request: UpdateArticleRequest) async throws -> Article
    func bookmarkArticle(id: Int) async throws -> Article
    func unbookmarkArticle(id: Int) async throws -> Article
    func listComments(articleId: Int) async throws -> [Comment]
    func createComment(articleId: Int, _ request: CreateCommentRequest) async throws -> Comment
    func updateComment(articleId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment
    func deleteComment(articleId: Int, commentId: Int) async throws
    func deleteArticle(id: Int) async throws
}

/// Standalone の記事は保存・閲覧・削除だけに対応する。`LocalArticleDataSource` が
/// 実装しない操作はここに落ちるので、接続ではなくモードが理由だと伝える。
extension ArticleDataSource {
    private var unsupported: Error {
        StandaloneUnavailableError("This action is not available for articles in Standalone mode.")
    }

    func createArticle(_ request: CreateManualArticleRequest) async throws -> Article { throw unsupported }
    func updateArticle(id: Int, _ request: UpdateArticleRequest) async throws -> Article { throw unsupported }
    func bookmarkArticle(id: Int) async throws -> Article { throw unsupported }
    func unbookmarkArticle(id: Int) async throws -> Article { throw unsupported }
    func listComments(articleId: Int) async throws -> [Comment] { throw unsupported }
    func createComment(articleId: Int, _ request: CreateCommentRequest) async throws -> Comment { throw unsupported }
    func updateComment(articleId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment { throw unsupported }
    func deleteComment(articleId: Int, commentId: Int) async throws { throw unsupported }
}

/// Server-backed implementation: a thin wrapper around `APIClient`.
struct RemoteArticleDataSource: ArticleDataSource {
    var client = APIClient.shared

    func listArticles(queryItems: [URLQueryItem]) async throws -> ArticleListResponse {
        try await client.get(path: "/api/articles", queryItems: queryItems)
    }

    func searchArticles(queryItems: [URLQueryItem]) async throws -> SearchArticlesResponse {
        try await client.get(path: "/api/articles", queryItems: queryItems)
    }

    func getArticle(id: Int) async throws -> Article {
        try await client.get(path: "/api/articles/\(id)")
    }

    func createArticle(_ request: CreateManualArticleRequest) async throws -> Article {
        try await client.post(path: "/api/articles", body: request)
    }

    func updateArticle(id: Int, _ request: UpdateArticleRequest) async throws -> Article {
        try await client.patch(path: "/api/articles/\(id)", body: request)
    }

    func bookmarkArticle(id: Int) async throws -> Article {
        try await client.postReturning(path: "/api/articles/\(id)/bookmark")
    }

    func unbookmarkArticle(id: Int) async throws -> Article {
        try await client.postReturning(path: "/api/articles/\(id)/unbookmark")
    }

    func listComments(articleId: Int) async throws -> [Comment] {
        try await client.get(path: "/api/articles/\(articleId)/comments")
    }

    func createComment(articleId: Int, _ request: CreateCommentRequest) async throws -> Comment {
        try await client.post(path: "/api/articles/\(articleId)/comments", body: request)
    }

    func updateComment(articleId: Int, commentId: Int, _ request: UpdateCommentRequest) async throws -> Comment {
        try await client.patch(path: "/api/articles/\(articleId)/comments/\(commentId)", body: request)
    }

    func deleteComment(articleId: Int, commentId: Int) async throws {
        try await client.delete(path: "/api/articles/\(articleId)/comments/\(commentId)")
    }

    func deleteArticle(id: Int) async throws {
        try await client.delete(path: "/api/articles/\(id)")
    }
}
