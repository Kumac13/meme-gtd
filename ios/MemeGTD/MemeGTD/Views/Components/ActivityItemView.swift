import SwiftUI

struct ActivityItemView: View {
    let activity: ActivityLogEntry
    var issueId: Int?

    var isLast = false
    var issueLinks: [IssueLink] = []
    var onOriginCommentTap: ((Int) -> Void)?
    @EnvironmentObject private var dataSources: DataSourceProvider
    @State private var memoPreview: String?
    @State private var transferredMemo: TargetIssue?

    var body: some View {
        Group {
            if ["link.created", "link.updated", "link.deleted"].contains(activity.eventType) {
                linkRow
            } else {
                compactRow
            }
        }
        .background(alignment: .topLeading) {
            Rectangle().fill(Color(.systemGray3))
                .frame(width: 2)
                .frame(height: isLast ? 12 : nil)
                .padding(.leading, 24)
        }
    }

    private var linkActivityTitle: String {
        switch activity.eventType {
        case "link.created":
            return activity.payload["origin_comment_id"]?.intValue == nil ? "Linked" : "Linked from comment"
        case "link.updated": return "Changed link type"
        default: return "Unlinked"
        }
    }

    private var linkRow: some View {
        let payload = activity.payload
        let side = payload["source_issue_id"]?.intValue == issueId ? "target_issue_" : "source_issue_"
        let id = payload[side + "id"]?.intValue
        let originIssueId = payload["origin_issue_id"]?.intValue
        let originCommentId = payload["origin_comment_id"]?.intValue
        let linkedIssue = originCommentId.flatMap { _ in
            issueLinks.first(where: { $0.targetIssue.id == id })?.targetIssue
        }
        let currentIssue = linkedIssue ?? transferredMemo
        let type = currentIssue?.type ?? payload[side + "type"]?.stringValue
        let snapshot = currentIssue?.displayTitle ?? payload[side + "title"]?.stringValue
        let title = snapshot ?? memoPreview ?? ""
        let destination = id.flatMap {
            IssueRouteDestination(id: $0, type: type, title: title,
                                  commentId: $0 == originIssueId ? originCommentId : nil)
        }
        return HStack(alignment: .top, spacing: 0) {
            Image(systemName: "link")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .frame(width: 18, height: 18).background(Color(.systemBackground), in: Circle())
                .frame(width: 50, height: 16)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    if let originIssueId, originIssueId == issueId, let originCommentId, let onOriginCommentTap {
                        Button(linkActivityTitle) { onOriginCommentTap(originCommentId) }
                            .foregroundStyle(Color.accentDark)
                    } else if originCommentId != nil, id == originIssueId {
                        issueLink(destination) {
                            Text(linkActivityTitle).foregroundStyle(Color.accentDark)
                        }
                    } else {
                        Text(linkActivityTitle)
                    }
                    Spacer()
                    Text(TimelineHelpers.relativeTimeString(iso: activity.occurredAt))
                }.font(.system(size: 11)).foregroundStyle(.secondary)
                if let id {
                    issueLink(destination) { targetLabel(id: id, type: type, title: title) }
                }
            }.padding(.trailing, 16)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
        .task(id: id) {
            memoPreview = nil
            transferredMemo = nil
            guard let id else { return }
            if type == "memo", snapshot == nil,
               let memo = try? await dataSources.memos.getMemo(id: id), !Task.isCancelled {
                memoPreview = TargetIssue.memoPreview(memo.bodyMd)
            } else if id == originIssueId, originCommentId != nil, linkedIssue == nil, type == "task",
                      let memo = try? await dataSources.memos.getMemo(id: id), !Task.isCancelled {
                transferredMemo = TargetIssue(id: id, type: "memo", title: memo.bodyMd, status: nil)
            }
        }
    }

    @ViewBuilder
    private func issueLink<Label: View>(_ destination: IssueRouteDestination?, @ViewBuilder label: () -> Label) -> some View {
        switch destination {
        case .memo(let route): NavigationLink(value: route, label: label)
        case .task(let route): NavigationLink(value: route, label: label)
        case .article(let route): NavigationLink(value: route, label: label)
        case .template(let route): NavigationLink(value: route, label: label)
        case nil: label()
        }
    }

    private func targetLabel(id: Int, type: String?, title: String) -> some View {
        let symbol: String
        switch type {
        case "memo": symbol = "note.text"
        case "article": symbol = "newspaper"
        case "task": symbol = "checkmark.square"
        default: symbol = "doc"
        }
        return HStack(spacing: 7) {
            Image(systemName: symbol).foregroundStyle(Color.accentDark)
            Text(verbatim: "#\(id)").font(.caption.monospacedDigit()).fixedSize()
            Text(title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .foregroundStyle(Color.textPrimary)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.border))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(type ?? "Item") #\(id) \(title)")
    }

    private var compactRow: some View {
        HStack(spacing: 0) {
            // Icon area: centered on the connector line (leading 24pt = center of 2pt line)
            Image(systemName: iconName)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color(.systemGray2))
                // 背景の接続線がグリフを透過しないよう、線の上に不透明な円を敷く
                .frame(width: 18, height: 18)
                .background(Color(.systemBackground), in: Circle())
                .frame(width: 50, alignment: .center)

            // Description
            descriptionView
                .lineLimit(1)

            Spacer(minLength: 4)

            // Timestamp
            Text(TimelineHelpers.relativeTimeString(iso: activity.occurredAt))
                .font(.system(size: 11))
                .foregroundColor(Color(.systemGray3))
                .padding(.trailing, 16)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Icon

    private var iconName: String {
        switch activity.eventType {
        case "label.assigned": return "tag"
        case "label.removed": return "tag.slash"
        case "link.created": return "link"
        case "link.deleted": return "link"
        case "task.status_changed": return "arrow.triangle.2.circlepath"
        case "project.item_added": return "folder.badge.plus"
        case "project.item_removed": return "folder.badge.minus"
        default: return "circle"
        }
    }

    // MARK: - Description

    @ViewBuilder
    private var descriptionView: some View {
        let p = activity.payload
        switch activity.eventType {
        case "label.assigned":
            let name = p["label_name"]?.stringValue ?? "label"
            HStack(spacing: 4) {
                Text("added")
                    .font(.system(size: 12))
                    .foregroundColor(Color(.systemGray))
                labelBadge(name)
                Text("label")
                    .font(.system(size: 12))
                    .foregroundColor(Color(.systemGray))
            }
        case "label.removed":
            let name = p["label_name"]?.stringValue ?? "label"
            HStack(spacing: 4) {
                Text("removed")
                    .font(.system(size: 12))
                    .foregroundColor(Color(.systemGray))
                labelBadge(name)
                Text("label")
                    .font(.system(size: 12))
                    .foregroundColor(Color(.systemGray))
            }
        case "task.status_changed":
            let from = p["from_status"]?.stringValue ?? "?"
            let to = p["to_status"]?.stringValue ?? "?"
            Text("changed status \(from) \u{2192} \(to)")
                .font(.system(size: 12))
                .foregroundColor(Color(.systemGray))
        case "project.item_added":
            let name = p["project_name"]?.stringValue ?? "project"
            Text("added to \(name)")
                .font(.system(size: 12))
                .foregroundColor(Color(.systemGray))
        case "project.item_removed":
            let name = p["project_name"]?.stringValue ?? "project"
            Text("removed from \(name)")
                .font(.system(size: 12))
                .foregroundColor(Color(.systemGray))
        case "issue.transferred":
            Text("Transferred to Memo")
                .font(.system(size: 12))
                .foregroundColor(Color(.systemGray))
        default:
            Text(activity.eventType)
                .font(.system(size: 12))
                .foregroundColor(Color(.systemGray))
        }
    }

    // MARK: - Helpers

    private func labelBadge(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(LabelColorHelper.textColor(for: name))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(LabelColorHelper.bgColor(for: name))
            .clipShape(Capsule())
    }

}
