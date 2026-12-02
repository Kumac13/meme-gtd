import GRDB
import XCTest
@testable import MemeGTD

/// 同期前に開いたメモ（端末内の負数ID）が、同期後にサーバーIDで
/// Link を作成・再取得することを確認する。
@MainActor
final class MemoDetailViewModelTests: XCTestCase {
    func testLinkOperationsUseTheServerIDAfterTheMemoSynced() async throws {
        let database = try AppDatabase.makeInMemory()
        let memos = LocalMemoDataSource(database: database)
        let relations = RecordingRelationsStub()
        let draft = try await memos.createMemo(CreateMemoRequest(bodyMd: "Draft"))
        XCTAssertLessThan(draft.id, 0)

        let viewModel = MemoDetailViewModel(memoId: draft.id)
        viewModel.dataSources = DataSourceProvider(memos: memos, issueRelations: relations)
        viewModel.memo = draft
        XCTAssertEqual(viewModel.relationIssueId, draft.id)
        XCTAssertEqual(viewModel.metadataIssueId, draft.id)

        // 同期でサーバーIDが確定した状態にする。
        try await database.dbWriter.write { db in
            try db.execute(sql: "UPDATE issues SET server_id = 2155 WHERE rowid = ?", arguments: [-draft.id])
        }
        await viewModel.reloadSyncedBody()
        XCTAssertEqual(viewModel.memo?.id, 2155)
        XCTAssertEqual(viewModel.relationIssueId, 2155)
        XCTAssertEqual(viewModel.metadataIssueId, 2155)
        // 開いたままIDが確定した時点で、activity を確定したIDで取り直す。
        XCTAssertEqual(relations.activityIDs, [2155])

        await viewModel.createIssueLink(targetIssueId: 12, linkType: .relates)

        XCTAssertNil(viewModel.error)
        XCTAssertEqual(relations.createdRequests.map(\.sourceIssueId), [2155])
        XCTAssertEqual(relations.createdRequests.map(\.targetIssueId), [12])
        XCTAssertEqual(relations.listedIDs.last, 2155)
        XCTAssertEqual(relations.activityIDs.last, 2155)
    }
}

@MainActor
private final class RecordingRelationsStub: IssueRelationsDataSource {
    var createdRequests: [CreateLinkRequest] = []
    var listedIDs: [Int] = []
    var activityIDs: [Int] = []

    private struct UnexpectedRequest: Error {}

    func listLinks(issueId: Int) async throws -> [IssueLink] {
        listedIDs.append(issueId)
        return []
    }

    func createLink(_ request: CreateLinkRequest) async throws -> CreateLinkResponse {
        createdRequests.append(request)
        return CreateLinkResponse(
            id: 1, sourceIssueId: request.sourceIssueId, targetIssueId: request.targetIssueId,
            linkType: request.linkType, createdAt: ""
        )
    }

    func updateLink(linkId: Int, _ request: UpdateLinkRequest) async throws -> CreateLinkResponse { throw UnexpectedRequest() }
    func deleteLink(linkId: Int) async throws { throw UnexpectedRequest() }
    func listUrlLinks(issueId: Int) async throws -> [UrlLink] { [] }
    func createUrlLink(issueId: Int, _ request: CreateUrlLinkRequest) async throws -> UrlLink { throw UnexpectedRequest() }
    func deleteUrlLink(urlLinkId: Int) async throws { throw UnexpectedRequest() }

    func listActivityLog(issueId: Int) async throws -> [ActivityLogEntry] {
        activityIDs.append(issueId)
        return []
    }
}
