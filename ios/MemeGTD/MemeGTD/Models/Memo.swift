import Foundation

struct Memo: Codable, Identifiable, Equatable {
    let id: Int
    let type: String
    let bodyMd: String
    let isBookmarked: Bool
    let isDeleted: Bool
    let createdAt: String
    let updatedAt: String
    let labels: [String]?
    let commentCount: Int?

    static func detailTitle(from body: String) -> String {
        // リンク・履歴の要約と同じ位置で切り、本文読込前後の表示をそろえる。
        let preview = TargetIssue.memoPreview(body).replacingOccurrences(
            of: #"^#{1,6} "#, with: "", options: .regularExpression
        )
        return preview.isEmpty ? "Memo" : preview
    }
}

struct MemoListResponse: Codable {
    let data: [Memo]
    let total: Int
    let limit: Int
    let offset: Int
}

struct CreateMemoRequest: Codable {
    var projectIds: [Int]? = nil
    let bodyMd: String
    var commentOrigin: CommentOrigin? = nil
}

struct PromotePreviewLinkTarget: Codable {
    let id: Int
    let type: String
    let title: String
}

struct PromotePreviewLink: Codable {
    let direction: String
    let linkType: String
    let targetIssue: PromotePreviewLinkTarget
}

struct PromotePreviewResponse: Codable {
    let bodyMd: String
    let labels: [String]
    let projectIds: [Int]
    let linkedIssues: [PromotePreviewLink]
}

struct UpdateMemoRequest: Codable {
    let bodyMd: String?
    let isBookmarked: Bool?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(bodyMd, forKey: .bodyMd)
        try container.encodeIfPresent(isBookmarked, forKey: .isBookmarked)
    }

    enum CodingKeys: String, CodingKey {
        case bodyMd, isBookmarked
    }
}
