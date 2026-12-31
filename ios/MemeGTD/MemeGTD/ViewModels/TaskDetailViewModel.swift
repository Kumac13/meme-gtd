import Combine
import SwiftUI

@MainActor
class TaskDetailViewModel: ObservableObject, IssueMetadataManaging, IssueCommentManaging, IssueBookmarkManaging, IssueCopyProvider, IssueJSONCopyProvider {
    @Published var task: TaskItem?
    @Published var comments: [Comment] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    @Published var editingMode: IssueEditingMode = .none
    let replyDraft = IssueReplyDraft()
    @Published var isSubmittingReply: Bool = false
    @Published var isBookmarking: Bool = false
    @Published var activityLogs: [ActivityLogEntry] = []

    // Activity event types to display in timeline
    private static let displayedEventTypes: Set<String> = [
        "label.assigned", "label.removed",
        "link.created", "link.updated", "link.deleted",
        "task.status_changed",
        "project.item_added", "project.item_removed",
    ]

    var timelineEntries: [TimelineEntry] {
        let commentEntries = comments.map { TimelineEntry.comment($0) }
        let activityEntries = activityLogs
            .filter { Self.displayedEventTypes.contains($0.eventType) }
            .map { TimelineEntry.activity($0) }
        return (commentEntries + activityEntries)
            .sorted { $0.timestamp < $1.timestamp }
    }

    // Projects & Labels
    @Published var associatedProjects: [Project] = []
    @Published var allProjects: [Project] = []
    @Published var allLabels: [IssueLabel] = []

    // Links
    @Published var issueLinks: [IssueLink] = []
    var issueLinksLoadID: UUID?
    @Published var urlLinks: [UrlLink] = []

    // Shared detail capabilities
    var issueTypeLabel: String { "task" }
    var isBookmarked: Bool { task?.isBookmarked ?? false }
    var isIssueLoaded: Bool { task != nil }
    var issueLabels: [String] { task?.labels ?? [] }

    let taskId: Int
    var metadataIssueId: Int { task?.id ?? taskId }
    var relationIssueId: Int { task?.id ?? taskId }
    var taskStore: TaskStore?

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment (same wiring point as `taskStore`).
    var dataSources = DataSourceProvider()

    init(taskId: Int) {
        self.taskId = taskId
    }

    // MARK: - Load

    func loadTask() async {
        isLoading = true
        error = nil

        do {
            task = try await dataSources.tasks.getTask(id: taskId)
            applyCommentHistory(try await fetchCommentHistory())
        } catch {
            self.error = error.localizedDescription
        }

        // Load metadata, links & activity in parallel
        isLoading = false
        async let metadataResult: () = loadMetadataOptions()
        async let linksResult: () = loadIssueLinks()
        async let urlLinksResult: () = loadUrlLinks()
        async let activityResult: () = loadActivityLog()
        _ = await (metadataResult, linksResult, urlLinksResult, activityResult)
    }

    // MARK: - Fetch without UI update (for pull-to-refresh)

    func fetchTask() async -> (TaskItem, [Comment], [ActivityLogEntry])? {
        do {
            let task: TaskItem = try await dataSources.tasks.getTask(id: taskId)
            let commentList = try await fetchCommentHistory()
            let activities = (try? await dataSources.issueRelations.listActivityLog(issueId: relationIssueId)) ?? activityLogs
            return (task, commentList, activities)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func applyTask(_ task: TaskItem, comments: [Comment], activities: [ActivityLogEntry]) {
        self.task = task
        applyCommentHistory(comments)
        self.activityLogs = activities
    }

    // MARK: - Activity Log

    private func loadActivityLog() async {
        do {
            activityLogs = try await dataSources.issueRelations.listActivityLog(issueId: relationIssueId)
        } catch {
            // Non-critical
        }
    }

    func relationDidChange() async { await loadActivityLog() }

    // MARK: - Shared detail hooks

    func saveBookmark(_ isBookmarked: Bool) async throws {
        let updated: TaskItem = isBookmarked
            ? try await dataSources.tasks.bookmarkTask(id: taskId)
            : try await dataSources.tasks.unbookmarkTask(id: taskId)
        task = updated
        taskStore?.updateItem(updated)
        taskStore?.needsReload = true
    }

    var commentClient: IssueCommentClient {
        let source = dataSources.tasks
        let id = taskId
        return IssueCommentClient(
            prepareHistory: { try await source.prepareCommentHistory(issueId: id) },
            list: { try await source.listComments(taskId: id) },
            create: { try await source.createComment(taskId: id, $0) },
            update: { try await source.updateComment(taskId: id, commentId: $0, $1) },
            delete: { try await source.deleteComment(taskId: id, commentId: $0) }
        )
    }

    func saveEdit(_ mode: IssueEditingMode, text: String) async -> Bool {
        switch mode {
        case .title: await updateTask(title: text)
        case .body: await updateTask(bodyMd: text)
        case .comment(let id): await updateComment(id, bodyMd: text)
        case .none: false
        }
    }

    // MARK: - Update Task

    @discardableResult
    func updateTask(title: String? = nil, bodyMd: String? = nil, status: String? = nil) async -> Bool {
        await performSubmission {
            let request = UpdateTaskRequest(title: title, bodyMd: bodyMd, status: status)
            let updated: TaskItem = try await dataSources.tasks.updateTask(
                id: taskId,
                request
            )
            task = updated
            if status != nil {
                taskStore?.removeItem(taskId)
                taskStore?.needsReload = true
            } else {
                taskStore?.updateItem(updated)
            }
            if status != nil, title == nil, bodyMd == nil, dataSources.syncScheduler != nil {
                Task { await loadActivityLog() }
            } else {
                await loadActivityLog()
            }
            if bodyMd != nil {
                await loadIssueLinks()
            }
        }
    }

    // MARK: - Interactive todo toggle

    /// Toggle the N-th `- [ ]` / `- [x]` in the task body, persisting via PATCH.
    /// Optimistically updates `task` and rolls back on error.
    func toggleBodyTodo(at todoIndex: Int) async {
        guard let current = task else { return }
        guard let next = TodoMarkdown.toggleTodo(current.bodyMd, at: todoIndex) else { return }
        guard next != current.bodyMd else { return }

        // Optimistic update
        let previousBody = current.bodyMd
        task = current.withBody(next)

        do {
            let request = UpdateTaskRequest(title: nil, bodyMd: next, status: nil)
            let updated: TaskItem = try await dataSources.tasks.updateTask(
                id: taskId,
                request
            )
            task = updated
            taskStore?.updateItem(updated)
            await loadActivityLog()
        } catch {
            // Rollback
            task = current.withBody(previousBody)
            self.error = error.localizedDescription
            HapticManager.notification(.error)
        }
    }

    /// Toggle the N-th `- [ ]` / `- [x]` in a comment body.
    func toggleCommentTodo(commentId: Int, todoIndex: Int) async {
        guard let index = comments.firstIndex(where: { $0.id == commentId }) else { return }
        let original = comments[index]
        guard let next = TodoMarkdown.toggleTodo(original.bodyMd, at: todoIndex) else { return }
        guard next != original.bodyMd else { return }

        // Optimistic update
        comments[index] = original.withBody(next)

        do {
            let updated = try await commentClient.update(commentId, UpdateCommentRequest(bodyMd: next))
            if let idx = comments.firstIndex(where: { $0.id == commentId }) {
                comments[idx] = updated
            }
        } catch {
            comments[index] = original
            self.error = error.localizedDescription
            HapticManager.notification(.error)
        }
    }

    @Published var isConverting = false

    func archiveToArticle() async -> Int? {
        guard !isConverting else { return nil }
        isConverting = true
        defer { isConverting = false }
        do {
            return try await dataSources.tasks.archiveToArticle(id: taskId)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func transferToMemo() async -> Int? {
        guard !isConverting else { return nil }
        isConverting = true
        defer { isConverting = false }
        do {
            let memoId = try await dataSources.tasks.transferToMemo(id: taskId)
            taskStore?.removeItem(taskId)
            taskStore?.needsReload = true
            return memoId
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func deleteTask() async -> Bool {
        do {
            try await dataSources.tasks.deleteTask(id: taskId)
            taskStore?.removeItem(taskId)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func reloadMetadataIssue() async {
        do {
            let updated: TaskItem = try await dataSources.tasks.getTask(id: taskId)
            task = updated
            taskStore?.updateItem(updated)
        } catch { self.error = error.localizedDescription }
    }

    func metadataDidChange() async {
        await loadActivityLog()
        taskStore?.needsReload = true
    }

    // MARK: - Copy All Contents

    var copyAllContentsText: String? {
        guard let task else { return nil }
        return "# \(task.title)\n\n" + task.bodyMd + commentsCopySection
    }

    var copyAllContentsJSONText: String? {
        guard let task else { return nil }
        return IssueCopyJSONEncoder.string(item: task, comments: comments)
    }
}
