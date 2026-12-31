import XCTest

/// 共通コンポーネントの所有権ルール（docs/architecture.md が正）の構造チェック。
/// Web 側の packages/web/tests/unit/ComponentBoundaries.test.ts と同じルールを
/// Xcode のテスト実行でも検証する。ディレクトリ走査ベースなので新規ファイルも対象に入る。
final class ComponentBoundaryTests: XCTestCase {
    private func swiftFiles() throws -> [(path: String, contents: String)] {
        try SourceTree.requireAvailable()
        let root = SourceTree.projectDirectory.appendingPathComponent("MemeGTD")
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            XCTFail("Cannot enumerate \(root.path)")
            return []
        }
        var files: [(String, String)] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let relative = url.pathComponents.suffix(enumerator.level).joined(separator: "/")
            files.append((relative, try String(contentsOf: url, encoding: .utf8)))
        }
        XCTAssertGreaterThan(files.count, 50, "source scan looks broken")
        return files
    }

    /// 実行前の確認は必ず Cancel を持つ。独自の .alert や .confirmationDialog で確認を書かせない。
    func testConfirmationsUseSharedConfirmationModal() throws {
        let files = try swiftFiles()
        for file in files where file.path != "Views/Components/Foundation/ConfirmationModal.swift" {
            for pattern in ["Button(\"Cancel\", role: .cancel)", ".confirmationDialog("] {
                XCTAssertFalse(file.contents.contains(pattern), "\(file.path) must confirm via .confirmationModal")
            }
        }
        let confirming = files.filter {
            ($0.path.hasPrefix("Views/") && $0.path.hasSuffix("DetailView.swift")) || $0.path == "Views/SettingsView.swift"
        }
        XCTAssertGreaterThanOrEqual(confirming.count, 5)
        for file in confirming {
            XCTAssertTrue(file.contents.contains(".confirmationModal("), "\(file.path) must use .confirmationModal")
            XCTAssertTrue(file.contents.contains("ConfirmationRequest("), "\(file.path) must use ConfirmationRequest")
        }
    }

    func testPullToRefreshUsesSharedModifier() throws {
        for file in try swiftFiles() where file.path != "Views/Components/Issue/IssueRefreshable.swift" {
            XCTAssertFalse(file.contents.contains(".refreshable {"), "\(file.path) must use the shared refresh modifiers")
        }
    }

    /// 情報シートはコピー直後に閉じるので、完了は親の詳細画面のトーストで知らせる。
    func testIssueDetailViewsShowCopyFeedbackOutsideTheSheet() throws {
        let files = try swiftFiles()
        let sheet = try XCTUnwrap(files.first { $0.path == "Views/Components/IssueInfoSheet.swift" })
        XCTAssertFalse(sheet.contents.contains("Copied!"))
        let targets = files.filter { $0.path.hasPrefix("Views/") && $0.path.hasSuffix("DetailView.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(file.contents.contains(".feedbackToast("), "\(file.path) must use .feedbackToast")
        }
    }

    /// 読み込みの順番、失敗、検索の抜粋、選択肢、コピーは共通の default implementation が所有する。
    func testListViewModelsDoNotReimplementSharedLoading() throws {
        let targets = try swiftFiles().filter { $0.path.hasSuffix("ListViewModel.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(
                file.contents.contains("IssueListFiltering {") || file.contents.contains("IssueListStateProviding {"),
                "\(file.path) must adopt IssueListFiltering or IssueListStateProviding"
            )
            for pattern in [
                "func reload(", "func load(", "func refresh(", "func loadMore(", "func search(", "func exportAndCopy(",
                "isLoading = true", "isLoadingMore = true", "keywordSearch(", "listLabels(", "listProjects(",
                "\"label\"", "\"projectId\"", "\"bookmarked\"", "UIPasteboard",
            ] {
                XCTAssertFalse(file.contents.contains(pattern), "\(file.path) must not own '\(pattern)' — use the shared protocols")
            }
        }
    }

    /// 失敗の表示、絞り込みボタンと選択シート、コピーは共通部品が所有する。
    func testIssueListViewsUseSharedFiltersErrorsAndCopy() throws {
        let targets = try swiftFiles().filter { $0.path.hasPrefix("Views/") && $0.path.hasSuffix("ListView.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(file.contents.contains("IssueListFilterBar {"), "\(file.path) must use IssueListFilterBar")
            XCTAssertTrue(
                file.contents.contains("StandardIssueList(") || (
                    file.contents.contains("IssueListLoadError(message: viewModel.loadError)")
                        && file.contents.contains("IssueListLoadError(message: viewModel.loadMoreError)")
                ),
                "\(file.path) must show load failures"
            )
            for pattern in [
                " FilterPill(", "LabelPickerModal(", "ProjectPickerModal(", "DateRangePickerModal(",
                "SingleChoiceFilterSheet(", "CopyOptionsSheet(", "\"Copied!\"",
            ] {
                XCTAssertFalse(file.contents.contains(pattern), "\(file.path) must not own '\(pattern)' — use the shared list components")
            }
        }
    }

    func testDetailViewModelsAdoptIssueMetadataManaging() throws {
        let targets = try swiftFiles().filter { $0.path.hasSuffix("DetailViewModel.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(file.contents.contains("IssueMetadataManaging"), "\(file.path) must adopt IssueMetadataManaging")
        }
    }

    /// 編集・コメント・Bookmark・コピーは Protocols/ の default implementation が所有する。
    func testDetailViewModelsDoNotReimplementSharedActions() throws {
        let targets = try swiftFiles().filter { $0.path.hasSuffix("DetailViewModel.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(
                file.contents.contains("IssueEditing,") || file.contents.contains("IssueCommentManaging"),
                "\(file.path) must adopt IssueEditing or IssueCommentManaging"
            )
            for pattern in [
                "func submitEdit(", "func addComment(", "func updateComment(", "func deleteComment(",
                "func fetchCommentHistory(", "func toggleBookmark(", "func copyAllContents", "UIPasteboard",
                "isSubmittingReply = true", "enum EditingMode",
            ] {
                XCTAssertFalse(file.contents.contains(pattern), "\(file.path) must not own '\(pattern)' — use the shared protocols")
            }
        }
    }

    /// 編集状態は ViewModel、エラー・履歴の案内・リンク先への移動は共通部品が所有する。
    func testIssueDetailViewsDelegateEditingErrorsAndNotices() throws {
        let targets = try swiftFiles().filter { $0.path.hasPrefix("Views/") && $0.path.hasSuffix("DetailView.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(file.contents.contains(".issueDetailErrorAlert("), "\(file.path) must use .issueDetailErrorAlert")
            for pattern in [
                ".alert(", "enum EditingMode", "@State private var editing", "\"Editing ", "\"Edit title",
                "Earlier replies have not", "originCommentId",
            ] {
                XCTAssertFalse(file.contents.contains(pattern), "\(file.path) must not own '\(pattern)'")
            }
        }
    }

    func testInfoSheetRowsUseSharedRows() throws {
        let files = try swiftFiles()
        let sheet = try XCTUnwrap(files.first { $0.path == "Views/Components/IssueInfoSheet.swift" })
        for pattern in ["IssueInfoRow(", "IssueInfoIconLabel(", "IssueInfoEditLabel("] {
            XCTAssertTrue(sheet.contents.contains(pattern), "IssueInfoSheet must use \(pattern)")
        }
        for pattern in [".padding(.vertical, 14)", "Divider().padding(", "Text(\"Edit\")", "Text(\"None\")"] {
            XCTAssertFalse(sheet.contents.contains(pattern), "IssueInfoSheet must not own '\(pattern)' — use IssueInfoRows.swift")
        }
    }

    func testMetadataAndRelationServicesAreOnlyConstructedInSharedProtocols() throws {
        let allowlist = ["Protocols/IssueDetailManaging.swift"]
        for file in try swiftFiles() where !allowlist.contains(file.path) {
            for pattern in ["IssueMetadataService(", "IssueRelationService("] {
                XCTAssertFalse(
                    file.contents.contains(pattern),
                    "\(file.path) must not construct \(pattern)...) — use the IssueDetailManaging default implementations"
                )
            }
        }
    }

    func testIssueCellsUseIssueCellLayout() throws {
        let targets = try swiftFiles().filter { $0.path.contains("Views/Components/") && $0.path.hasSuffix("Cell.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 3)
        for file in targets {
            XCTAssertTrue(file.contents.contains("IssueCellLayout"), "\(file.path) must use IssueCellLayout")
        }
    }

    func testMultiSelectPickersUseMultiSelectPickerShell() throws {
        let files = try swiftFiles()
        for path in ["Views/Components/LabelPickerModal.swift", "Views/Components/ProjectPickerModal.swift"] {
            let file = files.first { $0.path == path }
            XCTAssertNotNil(file, "\(path) is missing")
            XCTAssertTrue(file?.contents.contains("MultiSelectPickerShell") == true, "\(path) must use MultiSelectPickerShell")
        }
    }

    func testIssueDetailViewsUseSharedToolbar() throws {
        let targets = try swiftFiles().filter { $0.path.hasPrefix("Views/") && $0.path.hasSuffix("DetailView.swift") }
        XCTAssertGreaterThanOrEqual(targets.count, 4)
        for file in targets {
            XCTAssertTrue(file.contents.contains(".issueDetailToolbar("), "\(file.path) must use .issueDetailToolbar")
            XCTAssertFalse(file.contents.contains(".toolbar {"), "\(file.path) must delegate the toolbar layout")
        }
    }

    func testDetailTitlesUseIssueDetailTitle() throws {
        let files = try swiftFiles()
        for path in ["Views/Components/TaskTitleSection.swift", "Views/ArticleDetailView.swift", "Views/TemplateDetailView.swift"] {
            let file = files.first { $0.path == path }
            XCTAssertNotNil(file, "\(path) is missing")
            XCTAssertTrue(file?.contents.contains("IssueDetailTitle(") == true, "\(path) must use IssueDetailTitle")
        }
    }
}
