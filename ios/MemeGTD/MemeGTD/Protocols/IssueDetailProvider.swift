import Foundation
import UIKit

@MainActor
protocol IssueMetadataProvider: ObservableObject {
    var issueLabels: [String] { get }
    var allLabels: [IssueLabel] { get }
    func confirmLabels(_ selectedNames: Set<String>)
    func addNewLabel(_ label: IssueLabel)

    var associatedProjects: [Project] { get }
    var allProjects: [Project] { get }
    func confirmProjects(_ selectedIds: Set<Int>)
}

@MainActor
protocol IssueLinkProvider: ObservableObject {
    var issueTypeLabel: String { get }
    var issueLinks: [IssueLink] { get }
    var linkedPickerItems: [IssuePickerItem] { get }
    func searchIssues(query: String) async -> [IssuePickerItem]
    func createIssueLink(targetIssueId: Int, linkType: LinkType) async
    func updateIssueLink(_ linkId: Int, linkType: LinkType) async throws
    func deleteIssueLink(_ linkId: Int) async

    var urlLinks: [UrlLink] { get }
    func createUrlLink(url: String, title: String?) async
    func deleteUrlLink(_ urlLinkId: Int) async
}

@MainActor
protocol IssueBookmarkProvider: ObservableObject {
    var isBookmarking: Bool { get }
    var isBookmarked: Bool { get }
    func toggleBookmark() async
}

@MainActor
protocol IssueCopyProvider: ObservableObject {
    /// コピーする文面。まだ読み込めていなければ nil。
    var copyAllContentsText: String? { get }
}

extension IssueCopyProvider {
    /// コピーできたら true。
    func copyAllContents() -> Bool {
        guard let text = copyAllContentsText else { return false }
        UIPasteboard.general.string = text
        HapticManager.notification(.success)
        return true
    }
}

@MainActor
protocol IssueJSONCopyProvider: ObservableObject {
    /// コピーする JSON。まだ読み込めていなければ nil。
    var copyAllContentsJSONText: String? { get }
}

extension IssueJSONCopyProvider {
    /// コピーできたら true。
    func copyAllContentsWithJSON() -> Bool {
        guard let text = copyAllContentsJSONText else {
            HapticManager.notification(.error)
            return false
        }
        UIPasteboard.general.string = text
        HapticManager.notification(.success)
        return true
    }
}
