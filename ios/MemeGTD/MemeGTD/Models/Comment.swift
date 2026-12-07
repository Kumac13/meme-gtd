import Foundation

nonisolated enum ContentActor: String, Codable {
    case human, ai
}

nonisolated struct ContentAuthorship {
    let label: String
    let isEdited: Bool

    init?(createdBy: ContentActor?, lastEditedBy: ContentActor?, isComment: Bool) {
        guard createdBy == .ai else { return nil }

        isEdited = lastEditedBy != nil
        switch lastEditedBy {
        case .ai:
            label = "AI edited"
        case .human:
            label = "AI and Human edited"
        case nil:
            label = isComment ? "AI commented" : "AI created"
        }
    }
}

nonisolated struct Comment: Codable, Equatable, Identifiable {
    let id: Int
    let issueId: Int
    let bodyMd: String
    let createdAt: String
    let updatedAt: String
    var createdBy: ContentActor?
    var lastEditedBy: ContentActor?
}

struct CreateCommentRequest: Codable {
    let bodyMd: String
}

struct UpdateCommentRequest: Codable {
    let bodyMd: String
}
