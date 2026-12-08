import GRDB

nonisolated struct LocalIssueSearch {
    let query: IssueSearchQuery

    // A local row has a negative ID until it is assigned a server ID.
    var idPredicate: String {
        guard let id = query.id else { return "0" }
        return "COALESCE(i.server_id, -i.rowid) = \(id)"
    }

    var pattern: DatabaseValue {
        query.text.map { "%\($0)%".databaseValue } ?? .null
    }

    var priorityOrder: String {
        query.id == nil ? "" : "(\(idPredicate)) DESC, "
    }

    func predicate(matching textPredicate: String) -> String {
        "(\(idPredicate) OR \(textPredicate))"
    }
}
