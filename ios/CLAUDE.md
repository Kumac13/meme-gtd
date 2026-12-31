# iOS開発ガイド

## 報告前のビルド確認

ユーザーへ報告・確認を求める前に、`ios/MemeGTD/` で必ずビルドとユニットテストを通す:

```bash
xcodebuild -project MemeGTD.xcodeproj -scheme MemeGTD -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild test -project MemeGTD.xcodeproj -scheme MemeGTD -destination 'platform=iOS Simulator,name=iPhone 17'
```

ビルド・デプロイは ios-deploy スキルを使う。開発時のインストール・起動・終了は Debug（Mëmo Dev）のみ。Archive と Profile は Release のため、日常利用端末で Profile を実行しない。TestFlight 初回配信時は同スキルの署名照合・データ退避を先に行う。

iOS の変更をユーザーが試す場合は ios-deploy の対象指定に従い、指定がなければ到達可能な実機へのインストールまで進める。UI 変更はシミュレーターで該当操作を行い、同じ画面の既存表示と見比べる。ユーザーの判断に必要な画面をスクリーンショットで提示する。

## ファイル追加とターゲット所属

- Xcodeプロジェクトは synchronized folders 方式。フォルダに .swift を置くだけで対応ターゲットに入る（pbxproj の手編集・Xcode GUI での追加は不要）
- 同じ理由で、synchronized folder 配下（`MemeGTD/` `Shared/` `ShareExtension/`）に置いた .md 等の非ソースファイルはリソースとしてアプリバンドルに混入する。CLAUDE.md 類のドキュメントはアプリフォルダ内に置かず、この `ios/CLAUDE.md` に集約する
- 所属はフォルダで決まる: `MemeGTD/` = アプリのみ、`Shared/` = アプリ + ShareExtension 両方、`ShareExtension/` = 拡張のみ、`MemeGTDTests/` = テストのみ
- `Shared/` に置いたファイルは ShareExtension でも必ずコンパイルされる。アプリ専用の型（View / ViewModel / ConnectivityMonitor 等）を参照するコードは `Shared/` に置けない。逆に ShareExtension も使う型（AppDatabase / Settings / LocalArticleStore の書き込み側）は `Shared/` に置く（`LocalArticleStore` が Shared の insert 側と `MemeGTD/DataSources/LocalArticleStore+App.swift` の読み取り側に分割されているのはこのため）
- MainActor のデフォルト分離はアプリターゲットだけの設定。ShareExtension と MemeGTDTests は nonisolated が既定なので、`Shared/` とDB・同期層の型は明示的に `nonisolated` か actor で宣言する
- テストターゲットは既定 nonisolated。アプリの `@MainActor` 型（ViewModel / ConnectivityMonitor）に触るテストはメソッド/クラスに `@MainActor` を付ける

## 共通コンポーネント境界（新規画面・ViewModel実装前に必ず確認）

新しい画面・ViewModel を作るとき、以下は共通実装を必ず使う。既存リソースからのコピーは禁止。所有権ルールの正は `docs/architecture.md`、構造チェックは `MemeGTDTests/ComponentBoundaryTests.swift`（Xcodeテスト）と Web側 `ComponentBoundaries.test.ts`（Web CI）が実行する:

- Issue情報シート: `IssueInfoSheet` の `ModalHeader` を固定し、操作一覧を `ScrollView` に収める（項目追加でsheetの上下が見切れるのを防ぐ）。行は `IssueInfoRows.swift` の `IssueInfoRow` / `IssueInfoIconLabel` / `IssueInfoEditLabel` / `IssueInfoDivider` で組む
- 実行前の確認モーダル: `ConfirmationRequest` と `.confirmationModal` を使う（確認文と確定時のcallbackを渡す）。独自の `.alert` や `.confirmationDialog` で確認を書かない
- 情報シートを閉じてから行う操作（確認・リンク先への移動・New Task）: `DeferredSheetActionCoordinator<() -> Void>` の `requestAfterDismiss` に渡す。画面ごとに保留用の `@State` を持たない。リンク先への移動は `IssueLink.open(with:)` を使う
- 保存先や接続によって失敗する操作の無効化: `Set<IssueDetailAction>` の `unavailableFor…` で決め、`IssueInfoSheet` の `disabledActions` に渡す。DataSource の対応範囲を変えたらここも更新する
- 引っ張って更新: 一覧は `.issueListRefreshable`、詳細は `.issueRefreshable` を使う。取得の成否を返すと、同期と取得の結果から触覚を決める
- 詳細画面の一時的な通知: `.feedbackToast` を使う（コピーの完了は、閉じる情報シートではなく親画面に出す）
- 詳細画面のエラー: `.issueDetailErrorAlert($viewModel.error)` を使う。シート表示中の親画面の `.alert` は表示されず、閉じた後も出ないため、この modifier が画面の空くのを待ってから出す。シートを足しても画面側の対応は要らない
- 詳細VMの編集と送信: `IssueEditing` に準拠し、`editingMode`（`IssueEditingMode`）を ViewModel に置く。編集は `beginEditing`、保存は `saveEdit` だけを実装し、本体の保存は `performSubmission` で包む（二重送信の防止・エラー・触覚を所有する）。案内と placeholder の文言は `IssueEditingMode` が持つ
- 詳細VMのコメント・Bookmark・コピー: `IssueCommentManaging`（`commentClient` を渡す）、`IssueBookmarkManaging`（`saveBookmark`）、`IssueCopyProvider` / `IssueJSONCopyProvider`（コピーする文字列）の default implementation を使う
- コメントを持つ詳細画面の入力欄: `IssueDetailComposer`。過去のコメントが未取得の案内: `IssueHistoryNotice`
- Issue 詳細のツールバー: `.issueDetailToolbar` が左右のボタン、タイトル幅、1行の末尾省略を所有する。Memo は本文プレビューと `issueId` を渡す
- Detail 本文のタイトル: `IssueDetailTitle`（タイトル末尾の `#id` を所有する）
- 一覧セル（title・検索highlight・snippet・metadata行の配置）: `IssueCellLayout`
- Label / Project の複数選択modal: `MultiSelectPickerShell`
- 一覧VMの読み込み・続きの読み込み・失敗・検索の抜粋: `IssueListStateProviding` に準拠し、条件（`query`）、取得（`fetchPage`）、store への反映だけを実装する。`loads` は Store が持つものを使い、画面の `.task` は `loadIfNeeded` を呼ぶ（画面を開き直すと ViewModel だけが作り直されるため）。条件を変えたら `reload` を呼ぶ（遅れて届いた古い結果は共通実装が捨てる）
- 一覧VMの Label / Project / Bookmark の条件、選択肢の取得、コピー: `IssueListFiltering` に準拠する。条件は `sharedFilterItems` に一覧固有のものを足し、一覧と検索に同じものを渡す
- 一覧の読み込みの失敗: `StandardIssueList` が表示する。これを使わない一覧は `IssueListLoadError` に `loadError` と `loadMoreError` を渡す
- 一覧の絞り込みボタンと選択シート: `IssueListFilterPills.swift` の `Issue…FilterPill` を使う。文言は `IssueFilterText` が持つ。コピーの選択シートと完了の通知は `.issueListCopy`
- 詳細VMのLabel/Project操作: `IssueMetadataManaging`、Issue Link/URL操作: `IssueRelationManaging` の default implementation を使う（`IssueMetadataService` / `IssueRelationService` の直接構築は `Protocols/IssueDetailManaging.swift` のみ）
- `*ListViewModel.swift` / `*DetailViewModel.swift` / `*Cell.swift` の命名は走査型チェックの対象になる前提で付ける

## DataSource層

- ViewModel は `APIClient.shared` を直接呼ばず、`DataSources/` の protocol 経由でデータにアクセスする（オフライン対応・Standalone モードで実装を差し替えるためのシーム）。新しいAPI呼び出しは該当 protocol にメソッドを追加し、`Remote*DataSource` に実装する
- 例外（直呼びのまま）: ShareExtension・添付画像アップロード（`uploadImage`）・接続テスト（`testConnection`）

## APIスキーマとの手動同期

- SwiftモデルはTypeScript APIスキーマの手書きミラーで自動生成されない。API契約が変わったら対応するSwiftモデルを手動更新する（手順: api-schema-sync スキル、対応表: `docs/architecture.md`）。enum の raw value と ISO日付形式（`yyyy-MM-dd` / `yyyy-MM-dd'T'HH:mm:ss`）は文字列でバックエンドと一致させる
- 検索の `label:xxx` クエリ構文は `MemoListViewModel.parseSearchQuery` の iOS 独自実装（Web は free-text 専用に簡素化済み）。iOS の検索 UI を Web と揃える際はここを更新する

## Storage Mode（appMode）の規約

- `appMode` は初回読み取り時に解決して永続化する: インストール直後 = `standalone`、アプリを消さずアップデートした既存端末（apiUrl 残存）のみ `server`。この解決順を変えない
- Server モードは常時同期で、設定トグルはない。前提はサーバーが同期API対応版（migration 014 適用済み）であること — 旧サーバー相手では同期だけが失敗・再試行になる
- Server への切替は移行そのもの: 端末内データの全件アップロードが成功したときだけモードが確定する（失敗時は Standalone のまま。決定的 opId により再実行しても重複しない）

## ローカルDB（GRDB）と同期の規約

- GRDBマイグレーションは `001_initial` 形式の番号で `DatabaseMigrator` に登録。登録済みマイグレーションは変更せず追加のみ（サーバー `schema/` と同じ規約）
- ID規約: ViewModel が扱う整数IDは、同期済み行 = `server_id`、未同期ローカル行 = `-rowid`（負数）。UI層にこの区別を持ち込まない
- Standalone のキーワード検索はサーバーと同じ LIKE 部分一致。FTS5 にしない（unicode61 が日本語の単語境界を扱えず、サーバー側も同じ理由で LIKE を採用 — `packages/db/CLAUDE.md`）
- Serverモードの保存・再送範囲は `docs/architecture.md` の「iOS ローカル DB」を参照。通常の Task 作成と status 更新、手動 Article 作成、コメントの入力と編集を読み取り専用判定で無効にしない。
- オンライン専用操作の可否は `ConnectivityMonitor.isOfflineReadOnly` に従う。端末経路は表示と再送のきっかけに使い、サーバー到達性は実リクエストとhealthの応答で判定する。

## 記事抽出バンドル

`packages/extension/src/` の抽出ロジックを変更したら iOS 用 `extractor.bundle.js` の再生成が必要（手順: `packages/extension/CLAUDE.md`）。忘れると iOS だけ古い抽出ロジックで動く。

## 環境メモ

- デプロイメントターゲット iOS 26.2 / Swift 5 言語モード
- Bundle ID と App Group は構成ごとに [README](README.md#開発版と日常版) を参照。本体・共有拡張で同一構成の設定とDBを共有する。Debug の接続先は既定で `localhost:3001` だけ。ビルド時に `MEMEGTD_TEST_SERVER_URL` で明示した接続先も使える。
- カラーは `Shared/Colors.swift` の定義を使用、UI文言は英語（Webと統一）
- ShareExtension のメモリ上限 120MB。実機での API 接続は Tailscale VPN が前提
- Simulator の DB 確認: `xcrun simctl get_app_container "iPhone 17" name.kumac.MemeGTD.dev groups` でコンテナパスを取得し `sqlite3 <path>/Library/Application\ Support/MemeGTD/local.sqlite ".tables"`
