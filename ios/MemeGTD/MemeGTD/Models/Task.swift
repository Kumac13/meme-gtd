import Foundation

/// Filter option for task status. Includes `.all` for showing all statuses.
/// The API-compatible raw values are used for query building; `.all` is UI-only.
enum TaskStatusFilter: String, CaseIterable {
    case all
    case inbox
    case open
    case next
    case waiting
    case scheduled
    case someday
    case done
    case canceled

    var displayLabel: String {
        switch self {
        case .all: return "All"
        case .inbox: return "Inbox"
        case .open: return "Open"
        case .next: return "Next"
        case .waiting: return "Waiting"
        case .scheduled: return "Scheduled"
        case .someday: return "Someday"
        case .done: return "Done"
        case .canceled: return "Canceled"
        }
    }

    /// The API query value. Returns nil for `.all` (omit status param).
    var apiValue: String? {
        self == .all ? nil : rawValue
    }
}

struct TaskItem: Codable, Identifiable {
    let id: Int
    let type: String
    let title: String
    let bodyMd: String
    let status: String
    let taskKind: String
    let scheduledStart: String?
    let scheduledEnd: String?
    let isAllDay: Bool
    let actualStart: String?
    let actualEnd: String?
    let scheduledOn: String?
    let startTime: String?
    let endDate: String?
    let endTime: String?
    let duration: Int?
    let isBookmarked: Bool
    let isDeleted: Bool
    let createdAt: String
    let updatedAt: String
    let labels: [String]
    let commentCount: Int?
    let preview: String?
    let projectIds: [Int]?
    let linkIds: [Int]?

    // 旧サーバーでは作成者の項目がなく、人間として扱う。
    var createdBy: ContentActor?
    var bodyLastEditedBy: ContentActor?
    var titleLastEditedBy: ContentActor?

    // Exclude meta from decoding (not needed for list display)
    private enum CodingKeys: String, CodingKey {
        case id, type, title, bodyMd, status, taskKind
        case scheduledStart, scheduledEnd, isAllDay
        case actualStart, actualEnd
        case scheduledOn, startTime, endDate, endTime, duration
        case isBookmarked, isDeleted, createdAt, updatedAt
        case labels, commentCount, preview, projectIds, linkIds
        case createdBy, bodyLastEditedBy, titleLastEditedBy
    }
}

struct UpdateTaskRequest: Codable {
    let title: String?
    let bodyMd: String?
    let status: String?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(bodyMd, forKey: .bodyMd)
        try container.encodeIfPresent(status, forKey: .status)
    }

    enum CodingKeys: String, CodingKey {
        case title, bodyMd, status
    }
}

struct TaskListResponse: Codable {
    let data: [TaskItem]
    let total: Int
    let limit: Int
    let offset: Int
}

// MARK: - Create Task

struct CreateTaskRequest: Codable {
    let title: String
    let bodyMd: String?
    let status: String?
    let taskKind: String?
    let scheduledStart: String?
    let scheduledEnd: String?
    let isAllDay: Bool?
    var commentOrigin: CommentOrigin? = nil
}

enum TaskStatus: String, CaseIterable {
    case inbox, open, next, waiting, scheduled, someday, done, canceled

    var displayLabel: String {
        rawValue.capitalized
    }
}

enum TaskKind: String, CaseIterable {
    case action, event

    var displayLabel: String {
        rawValue.capitalized
    }
}

struct CreateTaskMode: Identifiable {
    let id = UUID()
    let kind: CreateTaskModeKind
}

enum CreateTaskModeKind {
    /// Full form with Blank／Template defaults.
    case standard(initialValues: IssueCreationDefaults)
    /// Full form with Blank／Template defaults and a relates link to the source task.
    case linkedTo(sourceTaskId: Int, initialValues: IssueCreationDefaults)
    /// Full form, inherit parent's projects/labels/status, auto-create child link
    case quickChild(parentTask: TaskItem, parentProjects: [Project], parentLabels: [String])
    /// Promote a memo to a task. The form is the same as `.standard`; pickers are pre-seeded
    /// from the memo's labels/projects/links, and a derived_from link is created on submit.
    case promoteFromMemo(
        memoId: Int,
        memoBody: String,
        initialLabelNames: [String],
        initialProjectIds: [Int],
        initialLinks: [PendingLink]
    )
}

struct PendingLink: Identifiable {
    let id = UUID()
    let targetIssueId: Int
    let linkType: LinkType
    let title: String
    var targetType: String? = nil
    /// True only for the `derived_from` link to the source memo of a promotion,
    /// so the API records a `memo.promoted` event. False for every other link.
    var isPromotion: Bool = false
}

struct PendingUrlLink: Identifiable {
    let id = UUID()
    let url: String
    let title: String?
}

struct ArchiveTaskToArticleResponse: Decodable {
    let articleId: Int
}

struct TransferTaskToMemoResponse: Decodable {
    let memoId: Int
}
