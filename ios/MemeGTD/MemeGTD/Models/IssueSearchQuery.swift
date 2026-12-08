import Foundation

nonisolated struct IssueSearchQuery {
    let id: Int?
    let text: String?

    init(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasPrefix = trimmed.hasPrefix("#")
        let idText = hasPrefix ? trimmed.dropFirst() : trimmed[...]
        let digits = idText.hasPrefix("-") ? idText.dropFirst() : idText
        let isID = !digits.isEmpty && digits.utf8.allSatisfy { (48...57).contains($0) }

        id = isID ? Int(idText) : nil
        text = hasPrefix && isID ? nil : query
    }
}
