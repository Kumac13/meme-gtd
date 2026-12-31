# iOS MemeGTD

> 目的: iOSアプリのセットアップ・開発版とTestFlight版の使い分け・デザインシステムのガイド
> 読むタイミング: iOSアプリの環境構築・実機デプロイ・デザイン変更時
> 更新タイミング: iOSのビルド要件・署名・配信・プロジェクト構成・デザインシステム変更時

meme-gtd のネイティブiOSアプリ。メモのタイムライン・スレッド詳細ビュー・記事保存用のSafari Share Extensionを含む。

## 動作要件

- Xcode（iOS 26.2 SDK を含むバージョン）
- iOS 26.2 以上（デプロイメントターゲット。`project.pbxproj` の `IPHONEOS_DEPLOYMENT_TARGET`）
- 実機からプライベートなAPIサーバーへ接続する場合は Tailscale。Standalone では接続不要

## プロジェクト構成

```
ios/MemeGTD/
├── MemeGTD/
│   ├── Models/             # APIレスポンスのCodableモデル（手書き・要同期）
│   ├── ViewModels/         # MemoListViewModel, MemoDetailViewModel 等
│   ├── Views/
│   │   ├── Components/     # 再利用UI
│   │   │   ├── Foundation/ # モーダル、フィードバック、作成ボタン等
│   │   │   ├── Forms/      # 作成フォームの行とsegmented picker
│   │   │   ├── Issue/      # Issue共通の時刻、ラベル、バッジ、詳細カード等
│   │   │   └── Pickers/    # 選択状態、Issue候補、外部URL入力等
│   │   ├── RootView.swift  # スライドアウトサイドメニュー付きルートコンテナ
│   │   ├── MemoListView.swift
│   │   ├── MemoDetailView.swift
│   │   ├── SettingsView.swift
│   │   └── SideMenuView.swift
│   └── Utilities/          # TimelineHelpers, HapticManager, LabelColorHelper 等
├── ShareExtension/         # Safari Share Extension
└── Shared/                 # 両ターゲット共有コード（APIClient, Settings, Colors）
```

## 主な機能

- **メモタイムライン**: 日付バケット・タイムスタンプ付きのチャット風時系列ビュー
- **スレッド詳細**: メモ本文 + コメントスレッド、ラベル/プロジェクトの情報モーダル
- **サイドメニュー**: スライドアウトドロワー
- **検索**: フリーテキスト + `label:xxx` プレフィックス検索（iOS独自実装）
- **ブックマークフィルタ**: ブックマーク済みメモのみ表示
- **Markdownレンダリング**: 見出し・強調・コードブロック・リンク・リスト
- **Safari Share Extension**: Safariから記事を直接保存

## 開発版と日常版

共有スキーム `MemeGTD` で開発する。本体と Safari 共有拡張は同じ Team で自動署名し、各構成で対応する [App Group](https://developer.apple.com/documentation/xcode/configuring-app-groups) のみを両方に割り当てる。

| 構成 | 本体 | 共有拡張 | 設定と SQLite の App Group |
|---|---|---|---|
| Debug（Mëmo Dev） | `name.kumac.MemeGTD.dev` | `name.kumac.MemeGTD.dev.ShareExtension` | `group.com.memegtd.app.dev` |
| Release（Mëmo） | `name.kumac.MemeGTD` | `name.kumac.MemeGTD.ShareExtension` | `group.com.memegtd.app` |

- **開発用**　Run / Test は Debug。実機は Xcode でペアリングしてデベロッパモードを有効にする。新規インストールは Standalone で始まり、Server への切替で端末内データを送信する。接続先は `localhost:3001` と、ビルド時に `MEMEGTD_TEST_SERVER_URL` で明示したサーバーに限る。実機の `localhost` は iPhone 自身を指す。
- **日常用**　Archive は Release。App Store Connect のアプリ登録は日常版の本体用。Profile も Release で動くため、計測は専用の端末またはシミュレータで行う。日常利用中の iPhone で Profile を実行するとインストール済みのアプリを置き換えるおそれがある。
- **自動配信**　`ios/` を変更した PR が main に入るか、前回の送信から7日たつと、Mac の LaunchAgent が Release を archive して TestFlight に送る。処理は `ios/scripts/testflight-deliver.sh`、登録は `ios/scripts/install-testflight-agent.sh`。
- **初回移行**　従来の開発ビルドを日常利用している場合、そのデータは Release 側の App Group にある。移行前に既存版を削除しない。署名と退避を確認してから Xcode で初回の内部配信を行う。

[開発版のビルドとインストール](../.claude/skills/ios-deploy/SKILL.md) · [データ退避・初回の内部配信](../.claude/skills/ios-deploy/SKILL.md#初回の内部配信) · [TestFlight への自動配信](../.claude/skills/ios-deploy/SKILL.md#testflight-への自動配信)

## 開発版を試す

1. `ios/MemeGTD/MemeGTD.xcodeproj` を開く。シミュレータなら iPhone 17、実機なら USB でペアリングした iPhone を選ぶ。実機では「設定 → プライバシーとセキュリティ → デベロッパモード」をオンにし、画面の案内に従って再起動する。
2. 実機では MemeGTD と ShareExtension の Signing & Capabilities で Team と開発用 App Group を確認する。Cmd+R で Mëmo Dev を起動し、Cmd+U でテストする。CLI のビルド・インストールには [ios-deploy](../.claude/skills/ios-deploy/SKILL.md) を使う。
3. Server の検証では [test-env](../.claude/skills/test-env/SKILL.md) に従ってテスト用 API を起動する。シミュレータでは `http://localhost:3001` が使える。実機ではテスト用ホストへの接続をビルド時に許可する。下記の例のホスト名を iPhone から到達できるテスト用サーバーに置き換える。

   ```bash
   cd ios/MemeGTD
   xcodebuild -scheme MemeGTD -configuration Debug -derivedDataPath "$PWD/build/Device" -destination 'generic/platform=iOS' -allowProvisioningUpdates MEMEGTD_TEST_SERVER_URL='https://test-mac.example.ts.net:3001' build
   ```

   この製品は [実機へのインストール手順のステップ 3](../.claude/skills/ios-deploy/SKILL.md#実機) から使う。Xcode で直接実行する場合はプロジェクトの Build Settings → User-Defined → `MEMEGTD_TEST_SERVER_URL` の Debug に同じ URL を指定する。ポートは問わない。認証情報・パス・クエリ・フラグメントは含めない。普段使いのサーバーを指定すると、Server への切替で端末内のデータがそこへ送られ、以後の編集も反映される。個人のホスト名をコミットしない。
4. Settings で Server に切り替える場合は、送信前に Server URL がテスト用の接続先と一致することを確認する。タイムラインでメモを開き、コメント追加と `label:book` の検索を試せる。Safari から共有する場合は Mëmo Dev を選ぶ。

## デザインシステム

### コンポーネントの責務

同じ意味と見た目を持つ UI は `Views/Components/` の一箇所を正とする。現在の基礎コンポーネントは次の責務に分かれる。

- `Foundation/ModalHeader`: dismiss / confirm / create のモーダルヘッダー
- `Foundation/FloatingCreateButton`: 一覧画面の作成ボタン
- `Foundation/FeedbackViews`: 一時フィードバックとローディング表示
- `Forms/FormComponents`: フォーム遷移行、空選択表示、segmented picker
- `Issue/IssueVisualComponents`: 相対時刻、ラベルチップ、Issue 種別バッジ、詳細カード、タイムライン接続線
- `Issue/IssueDetailContentComponents`: 本文・コメントカード、操作メニュー、コメントとactivityの混在timeline
- `Issue/IssueListComponents`: 標準一覧、filter bar、検索モード、作成領域、copy action、refreshと検索終了のlifecycle
- `Pickers/PickerComponents`: 選択インジケーター、セクション見出し、Issue 候補、外部 URL 入力
- `ImageAttachmentPresentation`: 画像picker、サイズ選択、upload、Markdown参照追記のpresentation coordinator

リソース別画面は共通部品を合成し、データ取得、画面遷移、シートの状態、リソース固有操作を所有する。共通部品へ `task` / `article` 等の分岐を追加して画面全体を汎用化せず、固有部分は `@ViewBuilder` の呼び出し側か個別 View に残す。

Task / Article / Template の一覧は `StandardIssueList` を使い、行タップ、横padding、区切り線、追加読込を一箇所で管理する。Memo は下端基準のtimelineと日付区切りを持つため一覧本体を共通化せず、`IssueListFilterBar`、`IssueSearchModePicker`、pull-to-refresh、検索終了処理など意味が同じ周辺部品だけを共有する。各画面には取得・filter適用・navigationとセル内容を残す。

Task / Article / Template の作成画面は `CreateIssueModalHeader`、`CreateIssueTextFields`、`CreateIssueMetadataSection` を共有する。`CreateIssueMetadataSection` が Label / Project 候補の取得、picker 表示、draft の確定・キャンセルを所有し、各作成画面は確定済みの選択値と保存処理だけを受け持つ。Task の schedule / links や Template の target など、リソース固有フィールドは共通フォームの間へ個別 View として差し込む。単一選択は `SingleChoiceFilterSheet`、複数選択は Label / Project picker を使い、独自のシート行をコピーしない。

Memo の作成は modal form ではなく、一覧下部のクイックキャプチャを正とする。入力 UI は各 Detail のコメント入力と同じ `FloatingComposer` を使い、展開、送信可否、画像添付入口を共有する。Memo 固有の保存処理、Project filter からの自動関連付け、作成後の timeline scroll は呼び出し側に残す。作成 sheet がないため `CreationPresentationCoordinator` は使わない。

作成画面の表示は `CreationPresentationCoordinator` を使う。Template chooser を使う Task / Article は chooser を閉じた後に UUID 付きの作成要求を `sheet(item:)` へ渡し、Template の直接作成も同じ要求型を使う。blank / Template の選択や直接表示ごとにフォームを新規生成し、キャンセルした payload や以前の入力状態を引き継がない。

Sheet内から親の`NavigationPath`を変更するときは、`DeferredSheetActionCoordinator`で遷移payloadを保留し、Sheetの`onDismiss`後に実行する。Memo / Task / Article DetailのIssueリンクはこの共通経路を使い、dismissとnavigationを同時実行しない。

Issue IDの遷移先は`IssueRouteDestination`で解決する。activity payloadを含むすべての呼び出し側は`memo` / `task` / `article` / `template`のtypeを渡し、未知typeをTaskとして扱わない。

リンク選択は保存済み Detail と未保存 Task のどちらも `IssueLinkPicker` を使う。recent/search、300ms debounce、loading/empty、外部 URL フォーム、mutation の処理中表示は同コンポーネントだけが所有する。呼び出し側には現在の selection と、永続化または保留配列を変更する callback だけを置く。

link pickerのTask / Memo / Article横断検索は`IssuePickerSearchService`を使う。検索結果の取得・整形・並び順・上限はserviceに置き、呼び出し側には画面固有の除外IDだけを残す。

保存済みDetailのIssue Link / 外部URL操作は`IssueRelationService`を使う。取得、追加後の再取得、削除後の配列更新、picker item変換はserviceに置き、Task / Articleのactivity再取得など画面固有の副作用は各ViewModelに残す。

DetailのLabel / Project操作は`IssueMetadataService`を使う。候補の独立並列取得、選択差分の適用、新規Labelの候補整合はserviceに置き、resource本体、store、activityの再取得は各ViewModelに残す。Memo / Task / Articleだけでなく、同じMetadata capabilityを持つTemplateもこの経路を使う。

Detailの共通interfaceはMetadata、Links、Bookmark、Copyのcapability別protocolで構成する。`IssueInfoSheet`はMetadata以外をoptionalとして扱うため、Templateは対応しないLinks・Bookmarkの空実装を持たない。新しいリソースも、実際に提供するcapabilityだけへ適合させる。

Memo / Task / Article / TemplateのDetailは`IssueDetailScrollShell`で位置制御を共有する。Memoは初期ロード後に最新位置、Task / Article / Templateは上端から表示する。composer展開とコメント投稿成功後だけ明示的に最下部へ移動し、refresh、コメント編集・削除、初期ロード時の件数変化では現在位置を変更しない。

Task / Article / Templateの本文は`IssueContentCard`、Task / Articleのコメントとactivityは`IssueTimeline`、各項目のCopy / Edit / Deleteは`IssueItemMenu`を使う。Memoの日付バケットtimelineは固有構造として残し、項目menuだけを共有する。TaskのTodo操作、Articleのoriginによる編集可否などはcallbackと入力値で差し込む。

Memo一覧とMemo / Task / Article Detailの画像添付は`ImageAttachmentCoordinator`と`imageAttachmentPresentation`を使う。画面側はcomposerの`Binding`だけを渡し、picker、サイズ選択、upload状態、Markdown追記を個別実装しない。

一時的な UI 状態は、それを必要とする View 群の最小共通祖先が所有する。子 View へは読み取り値、`Binding`、操作 callback の順に必要最小限だけ渡す。

### Liquid Glass（iOS 26）

浮遊UI要素はすべて iOS 26 の Liquid Glass 深度エフェクトを使う。2つのプリミティブで構成:

#### `PillSurface`（ViewModifier）

浮遊要素の外観の単一情報源。任意のビューに `.modifier(PillSurface(radius:))` で適用する。

- `.glassEffect(.regular)` を使用 — 背景ブラー・エッジハイライト・深度を自動で提供
- 背景色・ボーダー・シャドウの手動指定は不要
- 適用済み: `FloatingComposer`、`BottomBar` のピル、情報サークルボタン

新しい浮遊要素（Taskアクションボタン、Projectカード等）を追加する際は `PillSurface` を使って視覚的一貫性を保つこと。

#### `safeAreaBar` + `scrollEdgeEffectStyle`（レイアウトパターン）

ボトムバーは `ZStack` オーバーレイではなく `.safeAreaBar(edge: .bottom)` 内に置く。これにより safe area インセットの自動管理・スクロールエッジの漸進ブラー・下層コンテンツの適切な背景ブラーが得られる。

新しいリストビュー（TaskListView, ProjectListView 等）を作る際はこのパターンに従う:

```swift
ScrollView {
    LazyVStack(spacing: 0) {
        // ... content ...
        Color.clear.frame(height: 1).id("bottom")
    }
}
.scrollEdgeEffectStyle(.soft, for: .bottom)
.safeAreaBar(edge: .bottom) {
    // bottom bar content here
    YourBottomBar()
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
}
```

### サイドメニュー

クリーム背景（`#F5F0E8`）とコンテンツの不透明度フェードを持つスライドアウトドロワー。`SideMenuView.swift` と `RootView.swift` に実装。

## 注意事項

- **Share Extensionのメモリ制限**: 120MB
- **ダークモード**: 非対応（ライトモード固定）

## JavaScript Bundleの更新

記事抽出ロジック（`packages/extension/src/` 配下）を変更した場合は、iOS用バンドルの再ビルドが必要。手順は `packages/extension/CLAUDE.md` を参照。

## トラブルシューティング

### 「信頼されていないデベロッパ」

設定 → 一般 → VPNとデバイス管理 → デベロッパApp → 信頼

### 「API URL is not configured」

対象の版を確認して Settings で API URL を設定する。開発版にはテスト用の URL を指定する。

### 「Network error」

- iPhoneでTailscale VPNが接続されているか確認
- APIサーバーが起動しているか確認
- URLが正しいか確認（`http://` プレフィックスを含める）

### 共有メニューにExtensionが出ない

設定 → 一般 → 共有シート → MemeGTD を有効化
