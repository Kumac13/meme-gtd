import Foundation
import XCTest

/// ソースを #filePath から読む構造チェックの共通入口。
/// Xcode Cloud のテスト環境にはビルド成果物だけが渡り、ソースは存在しない。
enum SourceTree {
    /// ios/MemeGTD/
    static let projectDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // MemeGTDTests/
        .deletingLastPathComponent()

    /// ソースが丸ごと無い環境だけ skip する。1つでも残っていれば検査を続け、
    /// 一部のファイルやフォルダの欠落は呼び出し側の読み取り・件数チェックで失敗させる。
    static func requireAvailable() throws {
        let entries = ["Config", "MemeGTD", "MemeGTD.xcodeproj", "MemeGTDTests", "Shared", "ShareExtension"]
        let exists = entries.contains {
            FileManager.default.fileExists(atPath: projectDirectory.appendingPathComponent($0).path)
        }
        try XCTSkipUnless(exists, "Source tree is not available at \(projectDirectory.path)")
    }
}
