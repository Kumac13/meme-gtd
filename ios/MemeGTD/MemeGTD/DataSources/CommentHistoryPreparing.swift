/// Seeds the comment snapshot for an observed thread before its first sync pull.
protocol CommentHistoryPreparing {
    func prepareCommentHistory(issueId: Int) async throws
}

extension CommentHistoryPreparing {
    func prepareCommentHistory(issueId: Int) async throws {}
}
