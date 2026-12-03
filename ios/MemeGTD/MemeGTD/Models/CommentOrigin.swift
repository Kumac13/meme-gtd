import Foundation

nonisolated struct CommentOrigin: Codable, Equatable {
    let issueId: Int
    let commentId: Int
}
