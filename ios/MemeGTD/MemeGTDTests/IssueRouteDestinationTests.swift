import XCTest

@testable import MemeGTD

final class IssueRouteDestinationTests: XCTestCase {
    func testResolvesEverySupportedIssueType() {
        XCTAssertEqual(
            IssueRouteDestination(id: 1, type: "memo", title: "Memo"),
            .memo(MemoRoute(memoId: 1, initialTitle: "Memo"))
        )
        XCTAssertEqual(
            IssueRouteDestination(id: 2, type: "task", title: "Task"),
            .task(TaskRoute(taskId: 2, initialTitle: "Task"))
        )
        XCTAssertEqual(
            IssueRouteDestination(id: 3, type: "article", title: "Article"),
            .article(ArticleRoute(articleId: 3, initialTitle: "Article"))
        )
        XCTAssertEqual(
            IssueRouteDestination(id: 4, type: "template", title: "Template"),
            .template(TemplateRoute(templateId: 4, initialTitle: "Template"))
        )
    }

    @MainActor
    func testMemoLinkPreviewMatchesLoadedBodyTitle() {
        let body = "\n  # Heading\n" + String(repeating: "あ", count: 40)
        let linkPreview = TargetIssue.memoPreview(body)
        let title = "Heading " + String(repeating: "あ", count: 20) + "…"
        XCTAssertEqual(
            IssueRouteDestination(id: 1, type: "memo", title: linkPreview),
            .memo(MemoRoute(memoId: 1, initialTitle: title))
        )
        XCTAssertEqual(Memo.detailTitle(from: body), title)
        XCTAssertEqual(Memo.detailTitle(from: " \n\t "), "Memo")
    }

    func testUnknownOrMissingTypeDoesNotFallBackToTask() {
        XCTAssertNil(IssueRouteDestination(id: 5, type: "unknown", title: "Unknown"))
        XCTAssertNil(IssueRouteDestination(id: 6, type: nil, title: "Missing"))
    }
}
