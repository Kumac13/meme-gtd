import Combine
import SwiftUI

@MainActor
class CreateTaskViewModel: ObservableObject {
    let mode: CreateTaskModeKind

    @Published var title: String = ""
    @Published var bodyMd: String = ""
    @Published var status: TaskStatus = .inbox
    @Published var taskKind: TaskKind = .action
    @Published var isAllDay: Bool = false
    @Published var scheduledStart: Date? = nil
    @Published var scheduledEnd: Date? = nil
    @Published var selectedLabelNames: Set<String> = []
    @Published var selectedProjectIds: Set<Int> = []
    @Published var pendingLinks: [PendingLink] = []
    @Published var pendingUrlLinks: [PendingUrlLink] = []

    @Published var allLabels: [IssueLabel] = []
    @Published var allProjects: [Project] = []

    @Published var isSubmitting: Bool = false
    @Published var error: String?
    @Published var createdTask: TaskItem?

    /// Data source seam. Views overwrite this with the app-wide provider from
    /// the environment before calling `loadData()`.
    var dataSources = DataSourceProvider()

    let commentOriginLink: PendingLink?
    var displayedLinks: [PendingLink] {
        (commentOriginLink.map { [$0] } ?? []) + pendingLinks
    }

    private let commentOrigin: CommentOrigin?

    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    init(mode: CreateTaskModeKind) {
        self.mode = mode
        switch mode {
        case .standard(let initialValues), .linkedTo(_, let initialValues):
            self.commentOrigin = initialValues.commentOrigin
            self.bodyMd = initialValues.bodyMd
            self.selectedLabelNames = Set(initialValues.labelNames)
            self.selectedProjectIds = Set(initialValues.projectIds)
        case .quickChild(let parent, let parentProjects, let parentLabels):
            self.commentOrigin = nil
            if let parentStatus = TaskStatus(rawValue: parent.status) {
                self.status = parentStatus
            }
            self.selectedLabelNames = Set(parentLabels)
            self.selectedProjectIds = Set(parentProjects.map(\.id))
            self.allProjects = parentProjects
        case .promoteFromMemo(_, let body, let labelNames, let projectIds, let links):
            self.commentOrigin = nil
            self.bodyMd = body
            self.selectedLabelNames = Set(labelNames)
            self.selectedProjectIds = Set(projectIds)
            self.pendingLinks = links
        }
        self.commentOriginLink = commentOrigin.map { origin in
            PendingLink(targetIssueId: origin.issueId, linkType: .derivedFrom,
                        title: "Issue #\(origin.issueId) · Comment #\(origin.commentId)")
        }
    }

    // MARK: - Load Data

    func loadData() async {
        // linkedTo 系モードでは検索からタイトルを取得して初期リンクを設定する
        let linkedSourceTaskId: Int? = switch mode {
        case .linkedTo(let sourceTaskId, _):
            sourceTaskId
        default:
            nil
        }

        if let sourceTaskId = linkedSourceTaskId {
            do {
                let task: TaskItem = try await dataSources.tasks.getTask(id: sourceTaskId)
                pendingLinks.append(PendingLink(
                    targetIssueId: sourceTaskId,
                    linkType: .relates,
                    title: task.title
                ))
            } catch {
                // Still add with a placeholder title. Negative ids are
                // device-local rows with no server identity to show.
                pendingLinks.append(PendingLink(
                    targetIssueId: sourceTaskId,
                    linkType: .relates,
                    title: sourceTaskId > 0 ? "#\(sourceTaskId)" : "Untitled"
                ))
            }
        }

        // Set up child link for quickChild mode
        if case .quickChild(let parent, _, _) = mode {
            pendingLinks.append(PendingLink(
                targetIssueId: parent.id,
                linkType: .child,
                title: parent.title
            ))
        }
    }

    // MARK: - Create Task

    func createTask() async -> TaskItem? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }

        isSubmitting = true
        error = nil

        do {
            // Standard create flow for all modes.
            let request = CreateTaskRequest(
                title: trimmedTitle,
                bodyMd: bodyMd.isEmpty ? nil : bodyMd,
                status: status.rawValue,
                taskKind: taskKind.rawValue,
                scheduledStart: scheduledStart.map { Self.isoFormatter.string(from: $0) },
                scheduledEnd: scheduledEnd.map { Self.isoFormatter.string(from: $0) },
                isAllDay: isAllDay ? true : nil,
                commentOrigin: commentOrigin
            )
            let task: TaskItem
            if case .standard = mode, let source = dataSources.tasks as? OfflineFirstTaskDataSource {
                task = try await source.createTask(request, labels: selectedLabelNames.sorted(),
                    projectIDs: selectedProjectIds.sorted(), links: pendingLinks, urls: pendingUrlLinks)
            } else {
                task = try await dataSources.tasks.createOnlineTask(request)
                await attachMetadata(to: task)
            }

            createdTask = task
            HapticManager.notification(.success)
            isSubmitting = false
            return task
        } catch {
            self.error = error.localizedDescription
            HapticManager.notification(.error)
            isSubmitting = false
            return nil
        }
    }

    private func attachMetadata(to task: TaskItem) async {
        let dataSources = dataSources
        await withTaskGroup(of: Void.self) { group in
            for name in selectedLabelNames {
                if let label = allLabels.first(where: { $0.name == name }) {
                    group.addTask {
                        let _: AssignLabelResponse? = try? await dataSources.labels.assignLabel(
                            issueId: task.id,
                            AssignLabelRequest(labelId: label.id)
                        )
                    }
                }
            }

            for projectId in selectedProjectIds {
                group.addTask {
                    let _: ProjectItem? = try? await dataSources.projects.addProjectItem(
                        projectId: projectId,
                        AddProjectItemRequest(issueId: task.id)
                    )
                }
            }

            for link in pendingLinks {
                group.addTask {
                    let _: CreateLinkResponse? = try? await dataSources.issueRelations.createLink(
                        CreateLinkRequest(
                            sourceIssueId: task.id,
                            targetIssueId: link.targetIssueId,
                            linkType: link.linkType,
                            isPromotion: link.isPromotion ? true : nil
                        )
                    )
                }
            }

            for urlLink in pendingUrlLinks {
                group.addTask {
                    let _: UrlLink? = try? await dataSources.issueRelations.createUrlLink(
                        issueId: task.id,
                        CreateUrlLinkRequest(url: urlLink.url, title: urlLink.title)
                    )
                }
            }
        }
    }

    // MARK: - Pending Links

    func removePendingLink(_ link: PendingLink) {
        pendingLinks.removeAll { $0.id == link.id }
    }

    func addPendingLink(targetIssueId: Int, linkType: LinkType, title: String, targetType: String) {
        // Avoid duplicates
        guard targetIssueId != commentOrigin?.issueId,
              !pendingLinks.contains(where: { $0.targetIssueId == targetIssueId }) else { return }
        pendingLinks.append(PendingLink(
            targetIssueId: targetIssueId,
            linkType: linkType,
            title: title,
            targetType: targetType
        ))
    }

    // MARK: - Pending URL Links

    func addPendingUrlLink(url: String, title: String?) {
        guard !pendingUrlLinks.contains(where: { $0.url == url }) else { return }
        pendingUrlLinks.append(PendingUrlLink(url: url, title: title))
    }

    func removePendingUrlLink(_ link: PendingUrlLink) {
        pendingUrlLinks.removeAll { $0.id == link.id }
    }

    // MARK: - Search Issues (for link picker)

    func searchIssues(query: String) async -> [IssuePickerItem] {
        let linkedIds = Set(pendingLinks.map(\.targetIssueId))
        return await IssuePickerSearchService(dataSources: dataSources).search(
            query: query,
            excludingIDs: commentOrigin.map { linkedIds.union([$0.issueId]) } ?? linkedIds
        )
    }
}
