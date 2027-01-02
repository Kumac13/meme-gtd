# meme-gtd アーキテクチャガイド

> 目的: リポジトリ全体の構造・変更の波及範囲・設計判断を示す「地図」（エージェント・開発者向け）
> 読むタイミング: 実装に着手する前（必須）。変更の影響範囲を判断するとき
> 更新タイミング: パッケージ追加、アーキテクチャ変更、APIエンドポイント追加・変更、iOS Swiftモデル追加時

## コンセプト

GTD (Getting Things Done) ベースのローカルファースト個人タスク管理ツール。

- **Memo**: 頭の中のアイデア・未整理事項を素早く取り込む（Inboxに入る前の状態）
- **Task**: トリアージ後の実行可能なアクション（`inbox → open/next/waiting/scheduled/someday → done/canceled` の8ステータス）
- **Article**: ブラウザ拡張 / iOS Share Extension で保存したWeb記事のアーカイブ
- **ローカルファースト**: SQLiteでデータ完全ローカル保持
- **単一ユーザー前提**: 認証なし、閉域ネットワーク（Tailscale等）での運用

## 全体像

```
                    ┌─────────────────────────────┐
                    │   packages/shared            │  ドメイン型の唯一の定義元
                    │   (Memo / Task / Article 等) │  （依存なし・型のみ）
                    └──────────────┬──────────────┘
                                   │
        ┌──────────────┬───────────┼───────────────┐
        ▼              ▼           ▼               ▼
  packages/config  packages/   packages/db    packages/core
  (環境変数・       logger     (SQLite        (Service層・
   context.json)   (pino)      リポジトリ層・   ActivityLogger)
                               マイグレーション)
        │              │           │               │
        └──────────────┴─────┬─────┴───────────────┘
                             │
              ┌──────────────┴──────────────┐
              ▼                             ▼
        packages/cli                  packages/api
        (oclif, mgtd)                 (Fastify, REST API)
        ※HTTPを使わずcoreを直接呼ぶ      │ Zodスキーマ → openapi.yaml 自動生成
                                          │ Web UI (packages/web/dist) も配信
              ┌───────────────┬───────────┼───────────────┬───────────────┐
              ▼               ▼           ▼               ▼               ▼
        packages/web    ios/MemeGTD   ios/MemeGTD/   packages/extension  packages/mcp
        (React SPA,     (SwiftUI       ShareExtension (Chrome拡張 +      (MCPサーバー,
         OpenAPIから      アプリ)       (Safari共有)     iOS用JS抽出バンドル) APIを呼ぶ
         自動生成クライアント)                                              手書きツール定義)
```

### クライアントとバックエンドへの経路

| クライアント | 場所 | バックエンドへの経路 |
|-------------|------|---------------------|
| CLI `mgtd` | `packages/cli` | core サービス直接呼び出し（HTTP非経由） |
| Web UI | `packages/web` | REST API（OpenAPIから自動生成したクライアント） |
| iOS アプリ + Share Extension | `ios/MemeGTD` | REST API（手書きSwiftモデル・要手動同期） |
| Chrome 拡張 | `packages/extension` | REST API（`POST /api/articles`） |
| MCP サーバー（ChatGPT / Codex / Claude などの AI クライアント向け） | `packages/mcp` | REST API（手書きのツール入出力スキーマ・要手動同期） |

## パッケージ一覧と責務

| パッケージ | 責務 | 主要ファイル |
|-----------|------|-------------|
| `packages/shared` | ドメイン型の唯一の定義元（`Memo`/`Task`/`Article`/`Comment`/`Label`/`Link`/`Project`/ActivityLog型）。依存なし | `src/index.ts`, `src/types/` |
| `packages/config` | 設定解決（`MGTD_CONFIG_PATH`, `DB_PATH`, `~/.config/mgtd/context.json`）。Zodで検証 | `src/index.ts` |
| `packages/logger` | pinoロガーのラッパー | `src/index.ts` |
| `packages/db` | SQLiteリポジトリ層（`src/*Repository.ts`）とマイグレーション実行 | `src/*Repository.ts`, `src/migrate.ts` |
| `packages/core` | ドメインサービス（`MemoService`/`TaskService`/`LabelService`/`ArticleService` は `src/index.ts` 内、`LinkService`/`ProjectService`/`UrlLinkService` は個別ファイル）。全mutationで `ActivityLogger` によるイベント記録 | `src/index.ts`, `src/activity-log/` |
| `packages/api` | Fastify REST APIサーバー。Zodスキーマでバリデーション、OpenAPI specを自動生成。`packages/web/dist` をSPAとして配信 | `src/routes/`, `src/handlers/`, `src/schemas/`, `src/server.ts` |
| `packages/cli` | oclif製CLI `mgtd`。**APIサーバーを経由せず core のサービスを直接呼ぶ** | `src/commands/`, `src/index.ts` |
| `packages/web` | React 19 SPA。APIクライアントは openapi.yaml から自動生成（`src/api/` は生成物） | `src/App.tsx`, `src/pages/`, `src/components/` |
| `packages/extension` | Chrome拡張（記事保存）+ iOS ShareExtension用のJS抽出バンドルのソース | `src/background/`, `src/ios-extractor.ts` |
| `packages/mcp` | MCPサーバー。REST APIの操作をAI向けツールとして公開する（stdio / 127.0.0.1 の Streamable HTTP）。core / db には依存しない | `src/server.ts`, `src/tools/`, `src/schemas.ts` |
| `ios/MemeGTD` | SwiftUI iOSアプリ + Safari ShareExtension。**SwiftモデルはAPIスキーマの手書きミラー** | `MemeGTD/Models/`, `Shared/APIClient.swift` |
| `schema/` | SQLマイグレーションファイル（連番、`packages/db` が実行） | `NNN_*.sql` |

## データフローの重要事実

1. **CLIはHTTPを使わない**: `mgtd` は `packages/core` のサービスを直接インスタンス化してDBに書き込む。API経由ではない。よってAPIだけ直しても CLI には反映されない（逆も同様）。共通ロジックは core/db に置くこと。
2. **CLIとAPIは同一DBファイルを共有**: `MgtdConfig.dbPath` で解決（本番デフォルト: `~/.local/share/mgtd/issues.db`）。WALモードで同時アクセスに対応。
3. **Web UIはAPIサーバーが配信**: `packages/api/src/server.ts` が `packages/web/dist` を `@fastify/static` で配信。Webの変更を確認するには `pnpm build:web` が必要。 Task・Memo・Article詳細の直接GETでは先頭コメントをサーバー側で描画し、React起動後に通常の詳細へ引き継ぐ。描画済みHTMLは本文一致時のみ容量制限付きで再利用し、レンダラー更新時は破棄する。レンダラーが利用できない場合は通常のSPAにフォールバックする。詳細HTMLは `private, no-store` とし、対応クライアントにはgzipで返す。
4. **全mutationはActivityLogに記録**: coreのサービスがmutation時に `ActivityLogger` でイベント（`task.created` 等）を記録する。サービスを迂回してリポジトリを直接呼ぶとログが欠落するので禁止。
5. **issuesテーブルは4タイプ共用**: `type` カラムが `memo` / `task` / `article` / `template`。番号空間が共通なので `#id` 一つで一意に解決できる。

## API契約の同期チェーン（最重要）

Task と各コメントの書き込みでは、Web・iOS は `X-MGTD-Actor: human` を送り、CLI は環境変数 `MGTD_ACTOR` で決め、`ai` なら AI、未設定なら人間として扱う（AI のときのコマンド制限は `docs/cli-commands.md` の「AI からの利用」を参照）。MCP とヘッダーなしの REST 書き込みは AI として扱う。この識別は単一ユーザー環境で操作元を伝えるための取り決めで、活動ログの `source_type` とは独立する。権限と表示の仕様は `docs/requirement.md` の「4.2 タスク」を参照。

API契約は次の段階で伝播する。**上流を変えたら下流を全て更新するまで作業は完了していない。**
変更手順のチェックリストは api-schema-sync スキル（`.claude/skills/api-schema-sync/`）を使うこと。

```
[1] packages/api/src/schemas/*.ts   (Zodスキーマ = 契約の正)
     │  pnpm --filter meme-gtd-api openapi:generate
     ▼
[2] packages/api/docs/api/openapi.yaml   (自動生成・手編集禁止)
     │  pnpm --filter meme-gtd-web generate:api
     ▼
[3] packages/web/src/api/   (自動生成クライアント・手編集禁止)

[4] ios/MemeGTD/MemeGTD/Models/*.swift + ios/MemeGTD/Shared/ArticleModels.swift
     （手書き。自動生成されない。**手動で同期すること**）

[5] packages/mcp/src/schemas.ts + packages/mcp/src/tools/*.ts
     （手書き。MCPが公開している操作の入出力だけをミラーする。**手動で同期すること**）
```

### iOS Swiftモデル ↔ APIスキーマ対応表

| Swiftファイル（`ios/MemeGTD/MemeGTD/Models/`） | 対応するAPIスキーマ（`packages/api/src/schemas/`） |
|---|---|
| `Task.swift` | `taskSchemas.ts` |
| `Template.swift` | `templateSchemas.ts` |
| `Memo.swift` | `memoSchemas.ts` |
| `Article.swift`, `../Shared/ArticleModels.swift` | `articleSchemas.ts` |
| `Comment.swift` | `commentSchemas.ts` |
| `Label.swift` | `labelSchemas.ts` |
| `Link.swift`（IssueLink / UrlLink / LinkType） | `linkSchemas.ts`, `urlLinkSchemas.ts` |
| `Project.swift` | `projectSchemas.ts` |
| `KeywordSearch.swift`, `SearchExport.swift` | `searchSchemas.ts` |
| `ActivityLogEntry.swift` | `activityLogSchemas.ts` |
| `TimelineEntry.swift` | 対応なし（iOSローカルのUI型。Comment + ActivityLogEntry の合成） |
| `../Shared/SyncModels.swift` | `syncSchemas.ts` |

ステータス値・enum raw value（例: `"derived_from"`）は文字列で一致させる必要がある。

### iOS プレゼンテーション層

iOS の SwiftUI 実装は、リソース別画面を共通コンポーネントから合成する。画面全体を一つの汎用 View にせず、同じ意味と見た目を持つ安定した部品だけを `MemeGTD/Views/Components/` に置く。

- `Foundation/`: `ConfirmationRequest` / `.confirmationModal` による実行前確認、モーダルヘッダー、フィードバック、ローディング、作成ボタンなど、ドメインに依存しない画面プリミティブ
- `Issue/`: 相対時刻、ラベルチップ、Issue 種別バッジ、詳細カードなど、Memo / Task / Article / Template が共有する表示プリミティブ。Task / Article / Template の Detail のタイトルは `IssueDetailTitle` が描き、タイトルの末尾に `#id` を続ける。Task / Memo / Article / Template の詳細ツールバーは `.issueDetailToolbar` を使う。共通 modifier が左右のボタン、利用可能なタイトル幅、1行の末尾省略を所有し、各画面はタイトルと操作の callback を渡す。タイトルを持たない Memo は本文のプレビューと `issueId` を渡し、`ToolbarIssueID` が番号を表示する。端末内だけの行（負数の id）では番号を出さない
- `Forms/`: 作成フォームの遷移行、空選択表示、segmented picker。Task / Article / Template のフォームはこれらと共通の title / body / metadata section を合成する。metadata section が Label / Project 候補の取得、picker 表示、draft の確定・キャンセルを所有し、各作成画面は確定済みの選択値と保存処理だけを所有する
- `Pickers/`: 選択状態、セクション見出し、Issue 候補表示、外部 URL 入力。`IssueLinkPicker` が recent/search の非同期状態、debounce、空表示、URL 入力、処理中表示を一括所有する。保存済み Detail と作成待ち Task の差は selection / mutation callback のアダプターだけに限定する
- Issue 一覧: Task / Article / Template の上端基準一覧は `StandardIssueList` が行タップ、区切り線、追加読込、読み込みの失敗の表示を所有する。4種すべての filter bar、絞り込みボタンと選択シート、pull-to-refresh、検索終了処理は `IssueListFilterBar`、`Issue…FilterPill`、一覧用 View modifier を共有し（pull-to-refresh の手順と触覚は詳細画面の `.issueRefreshable` とも共通で、同期と取得の両方が成功したときだけ成功とする）、Memo / Task の検索モード切替、modal作成画面の作成ボタン領域、検索結果のcopy actionも同じ意味単位で共有する
- Memo の一覧: Memo は下端基準の時系列、日付区切り、作成後のscrollを持つため `StandardIssueList` の対象外とする。ただしfilter、refresh、search lifecycleなど意味が同じ周辺部品には参加させ、一覧全体をリソース種別の分岐で汎用化しない
- Memo の作成: Memo は title / metadata を先に入力する modal ではなく、一覧の `FloatingComposer` から即時作成するクイックキャプチャを維持する。`FloatingComposer` は Memo 作成と各 Detail のコメント入力で共有し、展開、入力可否、送信、画像添付入口の UI を一箇所に置く。Memo 固有の保存、Project filter からの関連付け、作成後の timeline scroll は `MemoListViewModel` / `MemoListView` に残す
- リソース別 View: データ取得、画面遷移、シート表示、リソース固有アクションを所有し、共通部品へ値と callback を渡す

`CreationPresentationCoordinator` は作成画面の presentation lifecycle を一箇所で管理する。Template chooser を使う Task / Article は chooser の dismissal 後に UUID 付きの作成要求を `sheet(item:)` へ渡し、Template の直接作成も同じ要求型を使う。選択・表示ごとに新しいフォーム identity を発行し、以前の blank / Template の `@State` を再利用させない。chooser のキャンセル時は保留 payload を破棄し、次回表示へ漏らさない。

`TemplateChooserSheet` は Blank／Template 選択だけでなく、Template を `IssueCreationDefaults` へ変換する責務も持つ。Task 一覧、Article 一覧、Task Detail は変換済み初期値だけを受け取り、本文・Label・Project の適用規則を呼び出し側へ複製しない。

Sheet 内の操作から親の navigation hierarchy を変更する場合は `DeferredSheetActionCoordinator` を使い、payload を保留して Sheet の `onDismiss` 後に遷移する。dismiss と `NavigationPath` 更新を同時に行うと空の遷移先が表示されるため、Detail 内のIssueリンクは必ずこの順序を通す。情報シートから出す確認とNew Taskも同じcoordinatorで保留する。

Detailのエラーは`.issueDetailErrorAlert`が表示する。シートの後ろで立てたalertは閉じた後も表示されないため、このmodifierがUIKitの表示状態を調べ、上に何もなくなってから出す。シートごとの`onDismiss`で状態を戻す方式は、シートを足したときに漏れるので採らない。

Issue IDからDetailへ遷移するroute判定は`IssueRouteDestination`を単一の正とする。activity payloadやIssue linkの`type`を`memo` / `task` / `article` / `template`へ明示的に対応させ、未知または欠落したtypeをTaskへfallbackさせない。

Issue link pickerの横断候補検索は`IssuePickerSearchService`を単一の正とする。Task / Memo / Articleの並列取得、表示用title整形、更新日時順、件数制限をserviceが所有し、Detailは自分自身、作成画面は追加済みlinkのIDを除外条件として渡す。

保存済みDetailのIssue Link / 外部URL操作は`IssueRelationService`を単一の正とし、ViewModel adapterは`IssueRelationManaging`のdefault implementationを使う。Memo / Task / Articleで共通する取得、追加後の再取得、削除後の配列更新、picker item変換、検索、error・haptic lifecycleを共有し、activity再取得などリソース固有の副作用だけをhookに残す。

DetailのLabel / Project操作は`IssueMetadataService`を単一の正とし、ViewModel adapterは`IssueMetadataManaging`のdefault implementationを使う。Memo / Task / Article / Templateで共通する候補の独立並列取得、選択差分の適用、新規Labelの候補整合、確定後の再取得順序を共有する。一部の候補取得やmutationが失敗しても他の処理を継続し、resource本体、store、activityの更新内容だけをhookに残す。

Detailの編集状態は`IssueEditingMode`としてViewModelが持ち、`IssueEditing`のdefault implementationが開始、取り消し、保存後の終了を所有する。保存に失敗したときと、保存中に別の編集へ移ったときは入力を残す。二重送信の防止、エラー、触覚は`performSubmission`の1箇所にあり、4種の本体の保存とコメントの追加・編集が通る。コメントは`IssueCommentManaging`、Bookmarkは`IssueBookmarkManaging`、コピーは`IssueCopyProvider` / `IssueJSONCopyProvider`のdefault implementationを使う。種類ごとに違うAPIの呼び出し、storeの更新、コピーする文面だけを各ViewModelに残し、Memoはリンクの履歴を時系列に並べるためコメントの保存後にその履歴も取り直す。

Issue一覧ViewModelの読み込み、続きの読み込み、失敗、検索の抜粋、export feedbackは`IssueListStateProviding`のdefault implementationを使う。Task / Memo / Article / TemplateはSwiftUIが直接監視する`@Published`状態、query構築、API response型、store適用を所有し、非同期lifecycleだけを共通実装へ渡す。Label / Project / Bookmarkの条件、選択肢の取得、コピーは、Templateを除く3種が`IssueListFiltering`で共有する。

- 先頭からの読み込みは、始めるたびに世代を進めて前の通信を取り消す。取り消しが間に合わずに届いた結果と失敗は、世代が違えば捨てる。続きの読み込みも同じ世代を見て、表示中の行を取得したときの条件で要求する（検索欄に入力した途中の語で続きを読むと、別の条件の行が混ざるため）
- 条件は`IssueListQuery`の1つの配列にまとめ、一覧とキーワード検索の両方に渡す。検索だけ条件が落ちるのを防ぐためで、Memoの日付だけは検索のときに外す
- 先頭からの読み込みに失敗したとき、条件が変わっていなければ前の行を残し、変わっていれば消す（前の条件の行が、いまの条件の結果に見えるため）
- 世代と表示中の行の条件は`IssueListLoads`にまとめ、行と同じStoreが持つ。Templates / Settingsへ移ると一覧のViewModelは作り直されるが行はStoreに残り、ViewModelに持たせると何の条件の行か分からなくなるため。画面は現れるたびに`loadIfNeeded`を呼び、開き直した画面の条件が行の条件と違えば、行を消して読み直す

Detailが共有UIへ公開する機能は`IssueMetadataProvider`、`IssueLinkProvider`、`IssueBookmarkProvider`、`IssueCopyProvider`へ分割する。`IssueInfoSheet`は`ModalHeader`を固定し、操作一覧を`ScrollView`へ収めてsheetの高さを超える項目へアクセス可能にする。Metadataだけを必須とし、LinksとBookmarkはoptional capabilityとして受け取る。TemplateはMetadataとCopyだけを実装し、未対応機能のno-opを持たない。保存先や接続によって失敗する操作は`IssueDetailAction`の集合で表し、操作ごとに無効にする（MemoのBookmarkは端末に保存できるなど、画面全体の読み取り専用では表せないため）。

Detailのscroll位置制御は`IssueDetailScrollShell`を使う。初期表示はinteraction policyとして指定し、Memoは最新位置、Task / Article / Templateは上端を正とする。composer展開とコメント投稿成功後の最下部移動は明示的なactionとしてshellへ渡し、非同期ロードやコメント件数の変化を投稿完了の代用にしない。

Task / Article / Templateの本文カードとTask / Articleのコメント・activity timelineは`IssueContentCard`、`IssueItemMenu`、`IssueTimeline`を使う。本文の編集可否、TaskのTodo toggle、Articleの抽出block除去などはcallbackまたは入力値として呼び出し側に残す。Memoは日付バケットを持つ独自timelineを維持しつつ、各項目の操作menuだけを`IssueItemMenu`と共有する。

Task / Article / Templateの一覧行は`IssueCellLayout`を使い、title、検索highlight、snippet、metadata行の配置を共有する。Label / Projectの複数選択modalは`MultiSelectPickerShell`を使い、header、scroll、固定search barを共有し、Label作成とNo Project行は各pickerに残す。

画像添付のpicker、サイズ選択、upload中状態、Markdown参照の追記は`ImageAttachmentCoordinator`と`imageAttachmentPresentation`を単一の正とする。Memo一覧とMemo / Task / Article DetailはcomposerのBindingだけを渡し、同じpresentation stateとupload処理を画面ごとに複製しない。

Memo は作成 sheet を表示しないため `CreationPresentationCoordinator` の対象外であり、上記の `FloatingComposer` 経路を正とする。この差はリソース名の分岐ではなく、modal form と quick capture という interaction capability の差として扱う。

共通部品にリソース種別の分岐を増やして万能画面にしない。リソース固有機能は呼び出し側の View に残し、複数画面で同じ意味を持つ表示だけを共通化する。

### Web プレゼンテーション層

Web の作成画面は `IssueForm` を共通フォーム境界とし、Task / Memo / Article / Template は保存処理とリソース固有フィールドだけをBindingとして持つ。作成・編集ページの外枠は `FormPageLayout`、右側オーバーレイは `SidePanel` を使い、ページやモーダルごとにbackdrop・header・close操作を複製しない。

Templateを使うTask新規、Article新規、Task DetailのNew Taskは`TemplateCreationFlow`を共通の入口とする。`TemplateChooser`が対象別一覧取得、絞り込み、Template詳細取得、Label名からIDへの変換、Blank初期値を所有し、各画面は変換済み初期値をフォームへ渡すだけにする。

Task / Memo / Article / Template一覧は`ListPageLayout`で検索、作成導線、filter、件数、empty、results、paginationの配置を共有する。各filterのtrigger、popover、Clearは`FilterDropdown`、選択toggleは`ToggleFilterButton`、documentの外側クリックlistenerは`useOutsideClick`が所有する。リソース固有のURL query、filter内容、ItemList、Memo mobile timelineは各一覧に残す。

ヘッダー、Issue 系ページ（Memo / Task / Article / Template の一覧・詳細・作成・編集と Links）、Projects の一覧・新規作成・詳細（Kanban / Lists）は同じ外枠を共有し、左右の端を揃える。外枠は sm 以上で画面幅の8割、8割が従来の枠（`max-w-7xl`）を下回る画面幅では従来の枠とする。幅の指定は `utils/pageWidth.ts` を単一の正とし、`Layout` のヘッダー、`ListPageLayout`、`FormPageLayout`（`wide` 指定時）、`ItemDetail`（page 表示時）、`ProjectsList`、`ProjectDetail` が使う（本文だけを広げるとヘッダーの枠からはみ出して端が揃わなくなるため、枠を個別に指定しない）。ヘッダーの枠は全ルートで同じ幅にする（タブを切り替えたときにロゴとタブの位置が動かないようにするため）。`Layout` は 共通の幅設定を使うルートで `main` の `max-w-7xl` 上限を外す。詳細の右サイドバーは幅固定（`lg:w-80`）のままとし、広がった分は本文・Links・コメントの列に割り当てる。`ItemDetailPanel` 内の `ItemDetail` と Calendar / Activity は従来の幅を使う。

Markdown画像のpaste / drop / upload / cursor挿入は`MarkdownTextarea`が所有する。Issue form、comment、editable content、Project formは本文Bindingだけを渡す。実行前の確認モーダルは`ConfirmationModal`を使い、native dialogのフォーカス制御・背景操作の抑止・キャンセル・処理中の多重実行防止・エラー表示を一箇所で所有する。呼び出し側は確認内容と実行callbackだけを渡す。DetailのCopy Allは`useCopyItemContent`、overflow操作は`ActionMenu`と`InlineDeleteConfirmation`を使い、画面ごとにclipboard feedback timerやbackdropを複製しない。

Issue 詳細ページのタイトルは `ItemDetail` が描き、GitHub と同じくタイトルの末尾に `#id` を続ける（PWA では URL が見えず、ID を知る手段がなくなるため）。タイトルがない Issue は代替表記（`Memo #id` など）が ID を含むので重ねて出さない。右パネルは `ItemDetailPanel` のヘッダーが `#id` を持つ。

Activity一覧と詳細タイムラインは、種別アイコン・ID・タイトルを1行に収める `ActivityTarget` と、リンク作成時のコメント起点を表示する `LinkedFromComment` を共有する。メモのリンクタイトルは本文を1行に整えた先頭30文字を使う。

Label / Project管理欄は`ManagementSection`、Task / Projectの編集可能な日付cardは`EditableSectionCard`、Taskの作成・詳細日時入力は`ScheduleDateTimeFields`を使う。Link追加は保存済みIssueと作成待ちTaskの両方で`LinkCreationEditor`を使い、永続化と重複検証だけをadapter callbackに残す。既存リンクの編集でも `LinkCreationEditor` の種類選択を使う。

Calendarを含むIssue詳細の右パネルは`ItemDetailPanel`を単一の正とし、リソース別の専用Detail panelを増やさない。

Links は `ListPageLayout` と一覧用フィルタを共有し、起点選択は `IssuePicker` を使う。詳細の `ItemDetail` と狭幅 Memo の操作欄は `ShowLinks` を共有する。グラフ左上の一覧は注目中（ホバー・長押し・キーボード）のノードを示し、注目がなければ選択中のノードを示す。一覧の Set as root は `ToggleFilterButton` で描き、起点の変更は Links ページの処理へ委ねる。選択中のノードを示している間だけ、一覧を `SidePanel` の背景より手前に置く（背景がグラフ全体を覆い、クリックを受け取るため）。起点・Depth・フィルタは URL が正。グラフコンポーネントは遅延読み込みし、描画と操作は Cytoscape.js の Canvas、配置は d3-force の力学シミュレーション（中心への力・斥力・リンクの引力・衝突回避）が担う。リンクのない Issue も同じシミュレーションに乗せる（格子や輪に整列させないため）。配置は表示前に静止するまで計算し、読み込み時に点を動かさない（位置を探して揺れる様子を見せないため）。ドラッグ中は、つかんだノードとリンクでつながる範囲だけを動かし、それ以外はその場に留める。Canvas・イベント・シミュレーションは画面離脱時に解放する。Link type・Orphans は取得済みグラフに対する表示の切替で、API には送らない。文字と丸の大きさは拡大率を段階に丸めてスタイルを差し替え、重なる名前の選び直しは拡大縮小が止まってから行う（名前の矩形は自前で計算する。Cytoscape の名前の寸法は描画後にしか更新されないため）。Issue ノードで `ItemDetailPanel` を開く処理と、パネルからの保存成功通知によるグラフの再取得を Links ページが所有する。

本節と「iOS プレゼンテーション層」の境界は、`packages/web/tests/unit/ComponentBoundaries.test.ts`（Web CI で自動実行、iOS ソースの走査を含む）と `ios/MemeGTD/MemeGTDTests/ComponentBoundaryTests.swift`（Xcode テスト）のディレクトリ走査型構造テストが検査する。共通境界を追加・変更したら、両テストと `packages/web/CLAUDE.md`・`ios/CLAUDE.md` の選択表も更新する。

## APIエンドポイントマップ

リソース単位の一覧（契約の正は `packages/api/docs/api/openapi.yaml`。パラメータ・レスポンス形式はそちらを参照）:

| リソース | パス |
|---|---|
| Health | `/api/health`（DB接続・スキーマバージョン。異常時503） |
| Memos | `/api/memos`, `/api/memos/{id}`, `/{id}/promote-preview`, `/{id}/bookmark`, `/{id}/unbookmark`, `/{memoId}/comments`, `/{memoId}/comments/{commentId}` |
| Tasks | `/api/tasks`, `/api/tasks/{id}`, `/{id}/close`, `/{id}/cancel`, `/{id}/reopen`, `/{id}/bookmark`, `/{id}/unbookmark`, `/{id}/demote`（旧コピー互換）, `/{id}/archive-to-article`, `/{id}/transfer-to-memo`, `/{taskId}/comments`, `/{taskId}/comments/{commentId}` |
| Labels | `/api/labels`, `/api/labels/{name}`, `/api/issues/{issueId}/labels`, `/api/issues/{issueId}/labels/{labelId}` |
| Links | `/api/links`, `/api/links/{id}`（PATCH で種別・向きを変更、DELETE で削除）, `/api/issues/{id}/links`, `/api/links/graph` |
| URL Links | `/api/issues/{id}/url-links`, `/api/url-links/{id}` |
| Projects | `/api/projects`, `/api/projects/{id}`, `/{id}/items`, `/{id}/items/{issueId}`, `/api/issues/{id}/projects` |
| Articles | `/api/articles`, `/api/articles/{id}`、`/{id}/bookmark`、`/{id}/unbookmark`、`/{articleId}/comments`、`/{articleId}/comments/{commentId}` |
| Templates | `/api/templates`, `/api/templates/{id}`（作成時テンプレートのCRUD。適用はクライアント側プリフィル） |
| Attachments | `/api/attachments`（multipart画像アップロード）, `/api/attachments/{filename}`（配信） |
| Activity Log | `/api/activity-log`, `/api/activity-log/{id}`（単件取得）, `/issues/{issueId}`, `/projects/{projectId}`, `/completed-tasks` |
| Search | `/api/search/keyword`, `/api/search/export` |
| Sync | `/api/sync/changes`（差分プル）, `/api/sync/push`（オフライン操作の適用） |

## 検索アーキテクチャ

| モード | 方式 | 検索対象 | 用途 |
|--------|------|---------|------|
| タイプ内一覧検索 | LIKE 部分一致 | Task のタイトル、Memo の本文、Article のタイトルと本文 | `mgtd task list --search`, `GET /api/tasks?search=` などの一覧フィルタ |
| Task の明示的なフィールド検索 | FTS5（`issues_fts`） | title, body_md | `mgtd task list --search-title`, `mgtd task list --search-body` |
| 横断キーワード検索 | LIKE部分一致 | title, body_md, comments | `mgtd search keyword`, `GET /api/search/keyword` |

一覧・リンク候補・Links グラフは、それぞれ異なる経路で Issue を取得する。ID の照合は各経路の件数制限より前に行い、複数種類の候補をクライアントで統合するときも ID 一致を優先する。iOS の端末内検索は画面に表示する Issue ID を使う。入力仕様は `docs/requirement.md` の「検索（keyword）」を参照。

### keyword検索の設計意図

- **FTS5ではなくLIKEを採用**: FTS5のunicode61トークナイザーは日本語の単語境界を認識しないため（`packages/db/src/searchRepository.ts`）。FTS5化の提案は不要
- コメントも検索対象: mgtdのコメントは「追記メモ」として重要情報を含む
- 結果は Issue 単位でグループ化してからページを切り出し、マッチ箇所（matches 配列）を切り詰めずに返す。ページングの応答仕様は `docs/api-filtering.md` を参照。
- title/bodyMdは常に返す: マッチ内容がどのissueに属するか判断するための文脈情報

### 検索結果コピー（`POST /api/search/export`）の設計意図

Web/iOS の「Copy Results」「Copy with Comments」は、表示中のフィルタ結果をサーバーが整形JSONにして返し、クライアントがそのままクリップボードに書き込む（クライアント側にフォーマット処理はない）。`includeComments=true` のとき各アイテムにコメント全文を同梱する。

- **scope で範囲を制御**（`scope: 'loaded' | 'all'`、既定 `loaded`）:
  - `loaded`: クライアントが送る `itemIds`（現在ページ／ロード済み範囲）だけを対象にする。従来の挙動。
  - `all`: `itemIds` を無視し、サーバーが `filters` から**同じ一覧／keyword検索クエリをページ制限なしで再実行**して全マッチを確定する。フィルタ→マッチの対応をサーバー単一の正とし、クライアント側でのフィルタ意味論の再実装（ドリフト）を避けるため。Webはページネーションで全件を保持しないため `all` を送る。iOSはフィルタ全件を事前ロードするため `loaded` のまま（`scope` 未指定）。
- **上限とtruncated**: `all` は暴発防止に安全上限（`EXPORT_ALL_CAP`）を持ち、超過時は切り詰めて `truncated: true` を返す（サイレントカットにしない。クライアントは警告を表示）。個人利用規模では通常到達しない。
- **keyword検索のスニペット**: `all` かつ keyword のときはサーバーが `searchByKeyword` の結果から `matchedComment` を再構築する（loaded と同じ情報を持たせるため）。articles の検索は一覧の LIKE 検索（`ArticleService.list`）でありkeyword検索エンドポイントを使わない点に注意。
- 実装は `packages/api/src/handlers/searchHandlers.ts` の `searchExportHandler` / `resolveAllMatchIds`。契約の正は `openapi.yaml`。

### Links の更新

`LinkService.update` は変更対象の1本を検証から除外し、作成時と同じ重複・循環チェックを適用する。更新と `link.updated` の記録は同一トランザクションで確定する。作成元の Issue・コメント ID はリンクの方向・種別とは独立して保存する。

Task・Memo・Article の作成 API は任意の `commentOrigin` を受け取る。非削除の Issue に指定コメントが属することを検証し、派生先を source、元 Issue を target とする `derived_from` を作成と同じトランザクションで保存する。リンク作成アクティビティにも元 Issue と元コメントの ID を記録する。

### Links の読み取り

`LinkService` は1つの SQLite 読み取りトランザクション内で起点を検証し、対象種別の保存済みリンクを入出両方向にたどる。探索の後に SQL で表示条件と上限を適用し、返す Issue を確定してから、その集合の辺とラベル付与を取得する。検索・上限の契約は [API フィルタリング](./api-filtering.md#links-エンドポイント) を参照。

## 同期アーキテクチャ（iOSオフライン同期）

iOSのオフライン対応（Phase 2で導入）。iOS側はローカルDB + 保留書き込みキュー（Outbox）を持ち、**push→pull** の順で同期する。データモデル側の基盤（uuid / server_seq / tombstone、SQLiteトリガによる打刻）は `docs/er-diagram.md` の「同期基盤」を参照。

- **差分プル**: `GET /api/sync/changes?since=<server_seq>` が issues / comments / labels / issue_labels の変更を serverSeq 昇順で返す。論理削除行（`isDeleted=true`）も含めて返すためクライアントは削除を検知できる（既存の一覧エンドポイントは従来どおり `is_deleted=0` のみ）。ハード削除される labels / issue_labels は `op:'delete'` のトンボストーンとして届く。issue は type 不問で全件返す（task/article の閲覧キャッシュも同じフィードで成立）。`includeLinks=true` では作成元を記録したリンクの upsert・delete も返す
- **push**: `POST /api/sync/push` がクライアントの保留操作（memo / comment の create / update / delete、Task の作成・status のみの更新、手動 Article の作成）をFIFOで適用する。op ごとに個別トランザクション（部分成功）。`opId` による冪等化（再送は記録済み結果を返す）。実装は `packages/core/src/syncService.ts`（`SyncService`）で、mutation は対象のドメインサービスを経由するため activity log は通常どおり記録される。コメント起点の作成では、元 Issue と元コメントを UUID で解決して派生リンクも同じ op で保存する
- **移行用 create entity**: push は `task` / `article` / `label` / `issue_label` / `link` の作成も受け付ける（iOS Standalone→Server の一方向移行用）。冪等: opId 台帳 + 自然キー（uuid / name / 組）で `alreadyApplied`、参照未解決は `skipped` + `reason`。iOS 側は `Shared/Sync/MigrationService.swift` が依存順（labels → issues → issue_labels → comments → links）・500件ページ分割・**決定的 opId**（`migrate-<entity>-<キー>`）で全件送信し、成功時のみ `appMode=server` + カーソル設定に切り替える（失敗時は Standalone のまま、再実行で重複しない）
- **競合ルール**:
  - 順序の正は `server_seq` のみ。`updatedAt` は**等値比較のみ**（大小比較禁止 — クロックスキューと秒/ミリ秒精度差を回避）
  - レコード単位 LWW。ただし**メモ本文の同時編集**はサーバー版を温存し、クライアント版を「conflicted copy」メモとして新規作成（Joplin方式・データ消失ゼロ）
  - **edit-beats-delete（双方向）**: 削除済み行への update は復活させて適用、編集済み行への stale な delete は `skipped`
  - コメントと Task の status は LWW。Task の実行時刻には status を変更した端末上の時刻を使う。status が送信待ちでもサーバーのタイトルと本文、削除は反映し、削除済み Task の status 更新は要確認として端末に保持する。
  - ブックマークのみの差分は LWW でクライアント値を適用
- クライアントは push 結果の `updatedAt` を次回編集の `baseUpdatedAt` として保存する

### iOS ローカル DB（GRDB）

- 接続先の URL ごとに DB・同期カーソル・未送信操作を分離する。既存端末では更新時の接続先が従来の DB を引き継ぐ。接続テストは設定を保存せず、実行中の同期は開始時の URL と DB を使い続ける。
- 既存 DB の配置: App Group `group.com.memegtd.app` コンテナ内 `Library/Application Support/MemeGTD/local.sqlite`（ShareExtension も同一 DB に書けるようにするため）。アクセス層は `ios/MemeGTD/Shared/Database/AppDatabase.swift`（`DatabasePool` + WAL、app / ShareExtension 両ターゲット所属）
- スキーマはサーバー `schema/` のテーブル・カラム名を 1:1 ミラー。ただし PK はクライアント生成 UUIDv7 の `uuid TEXT PRIMARY KEY`、`server_id INTEGER UNIQUE` を併設（オフライン作成時に ID が確定し、push 後の数値 ID 再マッピングが不要）
- マイグレーションは GRDB の `DatabaseMigrator` に `001_initial` 形式で番号登録（`schema/` と同じ「既存変更禁止・追加のみ」規約）
- Outbox は `pending_operations` テーブル、同期カーソル等は `sync_meta`。iOS のユニットテストは `MemeGTDTests` ターゲット（in-memory DB でテスト可能）
- Serverモードのメモ作成、通常の Task 作成・status 更新、手動 Article 作成、3種類の親へのコメント追加・編集は端末 DB と Outbox に一括保存する。Task 作成時のラベル、プロジェクト、Issue リンク、外部 URL は作成と同じ操作に含め、サーバーでも同じトランザクションで確定する。push は操作 ID を保って最大500件ずつ送る。REST キャッシュで開いた項目への変更は pull でサーバー ID を UUID へ解決するまで保留する。拒否されて要確認となった入力は設定画面の送信待ち一覧から回収できる。
- クライアントは `GET /api/health` の `supportsTaskSyncWrites` が有効な場合に Task のメタデータ付き作成と status 更新を送信する。旧サーバーには対応済みの操作を送り、Task の拡張操作と作成待ち Task への返信は更新後に送信する。
- プロジェクト所属は親UUIDとともに端末に保存し、記事・メモのサーバーID確定後に別APIで登録する。Template選択用の本文・ラベル・所属は接続先ごとに全ページ取得したスナップショットを利用する。TaskやArticleの本文変更など、オンライン専用の操作はサーバー不達時に制限する。
- **Storage Mode（Server / Standalone）**: iOS は App Group 設定 `appMode` で動作モードが決まる。初回解決は「インストール直後 = standalone。ただしアプリを消さずアップデートした既存端末（apiUrl が残存）= server」で、解決結果を永続化する。切替は Settings のピッカーで行う。Standalone→Server の切替は移行そのもの（確認後に端末内データを全件バルクアップロードし、成功時のみモード確定。失敗時は Standalone のまま。冪等・一方向で、端末内データが無ければ実質切替のみ）。Server→Standalone への切替は不可（遮断ダイアログを表示。開発ビルドのみ検証用に許可）。Standalone はサーバー通信ゼロで、メモ・タスク・キーワード検索・ラベル・リンクが端末内 DB で完結する。ローカル CRUD 本体は `LocalMemoStore` / `LocalTaskStore` / `LocalCommentStore`（Outbox を知らない純粋なローカル CRUD 層）として OfflineFirst 実装と共有する。未対応ドメイン（記事/プロジェクト）は空レスポンス + 英語エラーの安全実装。Standalone の削除はハード削除（サーバー到達経路がなく tombstone の回収先がないため — Standalone→Server 移行の設計時に要考慮）
- **Standalone のキーワード検索はサーバーの LIKE 実装をミラー**（コメント本文含む、issue 単位グルーピング）。FTS5 は採用しない — サーバー自身が日本語対応のため意図的に LIKE を使っている（`packages/db/CLAUDE.md`）ので、ローカルも同じ意味論に揃える
- projects / project_items は change-feed 対象外（サーバー側ハード削除）のため、REST レスポンスのスナップショットを別テーブルにキャッシュする（`GET /api/projects` 成功ごとに全量入れ替え、所属プロジェクトは issue 単位入れ替え）

### Issue のコピーと種別変更

`IssueBase` を継承する `Memo` / `Task` / `Article` と、その共用型 `Issue` を変換元の契約とする。`packages/db/src/issueConversionRepository.ts` が元Issueを変更しないコピーと、同じIssueの種別変更を所有する。関連コメント・ラベル・プロジェクト・Issueリンク・URLリンクの処理を、変換元の種別ごとに複製しない。トランザクションとactivity記録はcoreの `IssueConversionService`、元種別の検証と公開する操作の選択はリソース別の入口が所有する。

iOS Standalone では共通の `IssueRecord` を受け取る `LocalIssueConversionStore` が同じ責務を持つ。DataSourceは元種別の検証とトランザクションを担当する。現在公開するのはTaskの `Archive to Article` と `Transfer to Memo` のみで、他の組み合わせは公開しない。

## 設計意図（変更前に理解すべき判断）

- **activity_logはappend-only**: SQLiteトリガー（`schema/009_activity_log_immutability.sql`）でUPDATE/DELETEを禁止。イベントソーシングの監査ログとして設計。
- **promote-previewはサーバ側で生成（例外: iOS Standalone）**: memo→task昇格時の本文整形（メモ本文 + `## コメント` セクション inline）は `GET /api/memos/{id}/promote-preview` が正。Web/iOS（Serverモード）/CLIすべてこれを使ってフォーム/エディタの初期値を埋める。昇格の実行は、Web/iOSでは preview を初期値にしたタスク作成 + `derived_from` リンク作成で構成し、CLIは `mgtd memo promote`（core直接）で行う。**唯一の例外は iOS Standalone モード**: サーバーが存在しないため `ios/MemeGTD/Shared/Promote/PromoteEngine.swift` に同一仕様の Swift 実装を持つ（TS 実行出力とのパリティを XCTest で固定）。**promote 整形の仕様（`buildPromoteBody` 等）を変更するときは TS と Swift の両実装 + パリティテストを同時に更新すること。** `memo.promoted` イベントは `LinkService.create` の `isPromotion` オプション（`POST /api/links` の同名フィールド）で記録し、元メモをリンクの作成元に保存する。昇格経路だけがこれを渡し、手動リンク作成や sync 移行時のリンク再作成は渡さない（リンクの形状で判定すると手動 task→memo `derived_from` を昇格と誤検出するため、呼び出し元の意図で判定する）。
- **スケジュールフィールドは新形式を使う**: `scheduledStart`/`scheduledEnd`/`isAllDay`/`actualStart`/`actualEnd` が現行。`scheduledOn`/`startTime`/`endTime`/`endDate`/`duration` は非推奨（後方互換のため残存）。新規コードで旧形式を使わない。
- **Zodスキーマとsharedの型は意図的に別物**: sharedはドメイン型（純粋なinterface）、apiのZodはHTTP契約（バリデーションルール・ページネーション等を含む）。統合しないこと。
- **2つの Issue の間のリンクは1本だけ**: 種類（parent / child / relates / derived_from）・向きを問わず、すでにリンクがある2者への作成は `LinkService.create` がエラーにする。手動（Web / iOS / CLI）・MCP・同期のリンク作成はすべてここを通る。iOS Standalone はサーバーを通らないため `LocalIssueRelationsDataSource.createLink` に同じ検証を持つ。**この決まりを変えるときは両方を同時に更新すること。** DB の一意制約は持たない。
- **自動 `#id` メンション**: 本文・コメント保存時、`#123` は core サービス層（`rewriteIssueMentions`）が `[#123](/<type>/123)` に書き換え、同時に `relates` リンクを作成する（`LinkService.createOrIgnore`）。2者の間にすでにリンクがあれば作成しない。コードブロック・インラインコード・既存リンク内・`\#id`（エスケープ）・存在しないid・自己参照は変換対象外。一度作られたリンクは本文編集で `#id` が消えても残る（GitHubと同じ流儀）。
- **MCPはAPIのクライアントで、公開範囲を絞る**: `packages/mcp` は core を直接呼ばず REST API を呼ぶ（検証と activity log をAPIと同じ経路に通すため）。AIに任せる操作は Task とそのコメントの作成・変更までとし、Memo / Article / Project / Label / Template は読み取りと関連付け（リンク・外部URL・Project所属・既存Labelの付与）に限る。種別変更（アーカイブ・メモ化・降格）、検索エクスポート、添付、同期は公開しない。APIは `/api/issues/{id}/...` で種別や所属を確認しないため、Task限定の書き込みはMCP側でTaskであることと所属を確認してからAPIを呼ぶ。認証を持たないのでHTTPは127.0.0.1だけで待ち受け、外部からは OpenAI の Secure MCP Tunnel など同じマシン上のクライアント経由で使う。
- **インタラクティブMarkdownチェックボックス（Task限定）**: Taskの本文・コメント内の `- [ ]` / `- [x]` は表示画面のままトグルできる。書き換えはクライアント側完結（Web: `packages/web/src/utils/todoMarkdown.ts`、iOS: `ios/.../Utilities/TodoMarkdown.swift`）。トグル結果は既存の `PATCH /api/tasks/{id}` 等で全文置換保存される。**インタラクティブ操作は activity log を積まない** — core層の `isInteractiveTodoChange` が old/new bodyMd を比較してログ呼び出しを抑止する。Memo・Articleは対象外。

## テストと検証

| 対象 | 場所 | 実行コマンド |
|---|---|---|
| API統合テスト | `packages/api/test/integration/` 配下 | `pnpm --filter meme-gtd-api test` |
| CLI E2E/ユニット | `packages/cli/test/` | `pnpm --filter meme-gtd-cli test` |
| Webユニット（ユーティリティ中心） | `packages/web/tests/` | `pnpm --filter meme-gtd-web test` |
| iOS ユニットテスト（DB・同期層） | `ios/MemeGTD/MemeGTDTests/` | `xcodebuild test -project MemeGTD.xcodeproj -scheme MemeGTD -destination 'platform=iOS Simulator,name=iPhone 17'`（作業ディレクトリ `ios/MemeGTD/`） |
| MCP結合テスト（実APIを一時DBで起動） | `packages/mcp/test/` | `pnpm --filter meme-gtd-mcp test` |
| iOS UI | テストなし | `xcodebuild` でのビルド成功確認 + Simulator/実機での手動確認 |

Push前の必須チェックはルート `CLAUDE.md` を参照。
動作検証は必ずテスト環境で行うこと（手順: test-env スキル）。

## 変更種別ごとの影響マップ（コード追随）

| 変更内容 | 必須の追随作業（コード） | 手順 |
|---|---|---|
| DBスキーマ変更 | `schema/NNN_*.sql` 連番追加 → `packages/db` リポジトリ → `packages/shared` 型 → core → API契約チェーン | db-migration スキル |
| APIエンドポイント追加・変更 | 同期チェーンの全段階 + テスト | api-schema-sync スキル |
| CLIコマンド追加 | `MULTIWORD_COMMANDS` 登録 + テスト + 補完 | `packages/cli/CLAUDE.md` のチェックリスト |
| 記事抽出ロジック変更（`packages/extension/src/`） | iOS用 `extractor.bundle.js` 再ビルド | `packages/extension/CLAUDE.md` |
| 新機能・修正の完了時 | バージョンバンプ | release スキル |

ドキュメントの追随（どの変更でどのドキュメントを更新するか）は `docs/CLAUDE.md` の更新トリガー表を参照。
