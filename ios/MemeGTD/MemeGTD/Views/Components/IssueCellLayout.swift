import SwiftUI

enum IssueCellLayoutMetrics {
    static let verticalInset: CGFloat = 10
}

/// Shared title/snippet/metadata anatomy for issue list rows.
struct IssueCellLayout<Metadata: View>: View {
    let title: String
    var pending = false
    var snippet: String? = nil
    var searchQuery: String? = nil
    var metadataFillsBottomInset = false
    @ViewBuilder let metadata: () -> Metadata

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let searchQuery, !searchQuery.isEmpty {
                    Text(highlightKeyword(in: title, query: searchQuery, fontSize: 14, baseColor: .textPrimary))
                        .lineLimit(2)
                } else {
                    Text(title)
                        .font(.system(size: 14))
                        .foregroundColor(.textPrimary)
                        .lineLimit(2)
                }
            }
            .pendingSyncDot(pending)

            if let snippet, let searchQuery, !searchQuery.isEmpty {
                Text(highlightKeyword(in: snippet, query: searchQuery))
                    .lineLimit(2)
                    .padding(.top, 4)
            }

            HStack(spacing: 6) { metadata() }
                .padding(.top, metadataFillsBottomInset ? 0 : 6)
        }
        .padding(.top, IssueCellLayoutMetrics.verticalInset)
        .padding(.bottom, metadataFillsBottomInset ? 0 : IssueCellLayoutMetrics.verticalInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
