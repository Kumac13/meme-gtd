import SwiftUI

/// 情報シートの、行全体が1つの操作になる行。
struct IssueInfoRow<Content: View>: View {
    var disabled = false
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            content.issueInfoRowPadding()
        }
        .disabled(disabled)
    }
}

/// 項目名と、右端のアイコン。
struct IssueInfoIconLabel: View {
    let title: String
    let icon: String
    var titleColor: Color = .textPrimary
    var iconColor: Color = .textSecondary
    var iconSize: CGFloat = 15

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(titleColor)
            Spacer()
            Image(systemName: icon)
                .font(.system(size: iconSize))
                .foregroundColor(iconColor)
        }
    }
}

/// 項目名と、右端の "Edit"。Title・Labels・Projects・Links が使う。
struct IssueInfoEditLabel: View {
    let title: String

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(.textPrimary)
            Spacer()
            Text("Edit")
                .font(.system(size: 15))
                .foregroundColor(.textSecondary)
        }
    }
}

/// 項目に値がないとき。
struct IssueInfoNoneLabel: View {
    var body: some View {
        Text("None")
            .font(.system(size: 13))
            .foregroundColor(.textSecondary)
            .padding(.top, 4)
    }
}

struct IssueInfoDivider: View {
    var body: some View {
        Divider().padding(.leading, 16)
    }
}

extension View {
    func issueInfoRowPadding() -> some View {
        padding(.horizontal, 16).padding(.vertical, 14)
    }
}
