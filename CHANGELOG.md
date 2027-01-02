# Changelog

## 0.83.0 - 2027-01-02

### New Features

- 環境変数 `MGTD_ACTOR=ai` を付けて `mgtd` を動かすと、書き込みを AI の操作として記録し、使えるコマンドを限るようにした。未設定なら、これまでどおり人間の操作として扱う。
  - 人間が作った Task の本文とコメントは AI から変えられない。Memo は閲覧だけができ、エディタは起動しない。本文の無い Task は作れない。
- `mgtd task comment set` を追加した。題ごとに1件のコメントを上書きして使える。
- `mgtd task comment view` を追加し、`mgtd task view` にコメントの目録を足した。目録は `--json` では常に、文章では AI のときに出る。
- `mgtd article list` と `mgtd article view` を追加した。
- `mgtd link add --url` で外部の URL を付けられるようにした。同じ URL は重複して付けない。一覧は `mgtd link list` の `--urls` で見られる。
- `mgtd task list` に `--project` と `--offset`、`mgtd memo list` に `--offset` を追加し、続きがあるときは次の `--offset` を表示するようにした。

### Bug Fixes

- `mgtd link add` のようなスペース区切りのリンク操作が、ヘルプを表示するだけで動かなかったのを直した。
- Task の一覧で、検索と Project の絞り込みを併用すると Project の条件が効かなかったのを直した。REST API の `GET /api/tasks` にも効く。
- Task の一覧で、タイトルか本文を指定した検索の総件数が、検索前の件数になっていたのを直した。

### Tests

- AI として動かしたときの記録、コマンドの制限、Memo が閲覧だけになることと、追加したコマンドのテストを CLI と core に追加した。

## 0.82.0 - 2026-12-31

### New Features

- `GET /api/search/keyword` に、一覧と同じ条件の `projectId`、`scheduledFrom`、`scheduledTo`、`origin` を追加した。MCP の `keyword_search` でも、Project、予定日、Article の出所で絞り込める。

### Bug Fixes

- iOS の Memo / Task / Article / Template の一覧で、読み込みに失敗したことを表示するようにした。0件の一覧と区別できる。続きの読み込みに失敗したときも、末尾の読み込み表示を残さない。
- iOS の一覧で、検索中も絞り込みが効くようにした。Article の Label・Project・Bookmark・Origin、Task の Project と日付、Memo の Project が対象。Memo の日付は、これまでどおり検索中は使わない。
  - 接続先のサーバーが古いと、検索中の Project・日付・Origin は無視される。先にサーバーを更新する。
- iOS の検索で続きを読み込んでも、先に表示した行の抜粋が消えないようにした。
- iOS の一覧で条件を続けて変えたとき、遅れて届いた前の条件の結果や失敗が、新しい一覧に出ないようにした。
- iOS の一覧で絞り込んだまま Templates や Settings を開いて戻ったとき、絞り込みが外れた一覧に、前に絞り込んだ行が残らないようにした。
- iOS の一覧の絞り込みボタンの文言を、「2 Labels」「1 Project」の形に統一した。

### Tests

- 4つの一覧に同じ内容で当てる、失敗の表示、条件の引き渡し、古い結果の破棄、抜粋の維持のテストと、共通部品を使わない実装を検出する構造チェックを iOS と Web に追加した。
- 検索 API と一覧 API が同じ条件で同じ結果を返すことのテストを追加した。
- シミュレーターで失敗、0件、絞り込みボタンの表示を画像で確認した。

## 0.81.2 - 2026-12-30

### Bug Fixes

- iOS の Memo / Task / Article / Template の詳細画面で、編集、更新、確認、エラーの動きを揃えた。
  - Template の保存に失敗しても入力が消えず、エラーを表示する。
  - 編集の保存を待つ間に別の編集を始めても、新しい入力が消えない。保存中の二重送信も防ぐ。
  - 編集中の案内を「Editing title / Editing body / Editing comment」に統一した。
  - 引っ張って更新したとき、同期と取得の両方が成功した場合だけ成功の触覚を返す。
- iOS の情報シートで、接続や保存先によって必ず失敗する操作を押せないようにした。オフラインの Memo と Template、Standalone の記事が対象。オフラインでも Memo の Bookmark は使え、コピーはどの画面でも使える。
- iOS の情報シートからコピーしたとき、シートが閉じた後の画面に「Copied!」を表示するようにした。
- iOS の情報シートを開いている間に起きたエラーを、シートを閉じた後に表示するようにした。

### Tests

- 4つの詳細画面に同じ内容で当てる編集・コメント・Bookmark・コピーのテストと、共通部品を使わない実装を検出する構造チェックを iOS と Web に追加した。
- シミュレーターで、編集の保存と失敗、オフラインと Standalone の情報シート、Server への切り替えを確認した。情報シートの後ろで起きたエラーの表示は単体テストだけで確認し、触覚は未確認。

## 0.81.1 - 2026-12-30

### Bug Fixes

- TestFlight への自動配信で、Mac の画面がロックされている間は `xcodebuild` を始めず、解除後に送るようにした。
  - ロック中はキーチェーンを読めずに失敗し、さらに Xcode 27.0 がアカウントを設定から消すとみられ、ロックを解除しても配信が失敗し続けるおそれがあった。
  - ロックによる待ちは失敗に数えず、通知もしない。ロックの状態を確認できないときは送らず、約15分続くと通知する。

### Tests

- ロック中、再試行の待ちとロック、archive 中のロック、判定できない場合のテストを、偽の `ioreg` で追加した。実際に画面をロックした状態での動作は未確認。

## 0.81.0 - 2026-12-30

### New Features

- iOS の日常版（Mëmo）を、`ios/` を変更した PR が main に入るか、前回の送信から7日たつと、Mac の LaunchAgent が自動で TestFlight に送るようにした。
  - 登録は `ios/scripts/install-testflight-agent.sh`、解除は `--uninstall` を付けて実行する。
  - 失敗すると Mac に通知し、間隔を延ばしながら新しいビルド番号でやり直す。Xcode の再サインインが必要なときは、通知で分かる。
- 継続配信の手順を、Xcode Cloud からこの方式に置き換えた。

### Tests

- 配信の判定、再試行、二重送信の防止、登録のテストを、偽の `xcodebuild` とローカルの git で追加した。macOS でだけ実行する。実際の LaunchAgent からの送信は未確認。

## 0.80.1 - 2026-12-29

### Bug Fixes

- iOS の日常版の共有拡張の表示名を、ターゲット名の ShareExtension から本体と同じ Mëmo に直した。
- iOS の本体に輸出コンプライアンスの申告（免除対象外の暗号を使わない）を追加し、TestFlight への配信ごとの質問をなくした。
- Xcode Cloud の手順に、PR 用と内部配信用の起点、ビルド番号の決め方、自動起動の確認を追記した。

### Tests

- ソースを読む iOS の構造チェックを、ソースが丸ごと無い環境では skip にした。一部だけが無い場合は失敗する。

## 0.80.0 - 2026-12-26

### New Features

- iOS アプリの開発版（Mëmo Dev）と日常版（Mëmo）で、本体と共有拡張の Bundle ID、設定、SQLite の保存先を分離した。開発版の接続先はテスト環境に限定する。
- 既存データの退避、TestFlight での初回の内部配信、Xcode Cloud からの継続配信の手順をまとめた。

### Tests

- シミュレータで開発版の保存先と通信先の分離を検証した。クラウドからの実配信と iPhone でのデータ引き継ぎは未確認。

## 0.79.2 - 2026-12-24

### Bug Fixes

- iOS のメモ一覧を末尾までスクロールした直後に、最下段のメモを短くタップしてスレッドを開けるようにした。

## 0.79.1 - 2026-12-16

### Bug Fixes

- Web と iOS でコメントから Task を作成すると、本文の `from:` に引用元の Issue ID を入れ、コメントを Markdown のコードブロックとして引用する。

## 0.79.0 - 2026-12-16

### New Features

- Web の Tasks 一覧と検索結果で、件数行の右端から表示中のタスクの枝を一括で開閉できる。

## 0.78.3 - 2026-12-16

### Bug Fixes

- iOS の Task・Memo・Article・Template の詳細ツールバーを共通化し、長いタイトルをメニューと詳細情報ボタンの間で1行に省略する。

## 0.78.2 - 2026-12-16

### Bug Fixes

- iOS のタスクツリーでは途中の子への枝線を幹と直角に接続し、最後の子への角は丸みを保つ。

## 0.78.1 - 2026-12-16

### Bug Fixes

- iOS の Tasks 一覧では初期表示で親を閉じ、番号と経過時間の下の濃緑の実線から直下の子を開閉する。枝線の角の丸みを小さくした。

## 0.78.0 - 2026-12-15

### New Features

- iOS の Tasks 一覧で表示中の親子を枝線と字下げで示し、番号と経過時間から枝を開閉する。5段を超えた子孫は通常行に置き、直接の親の番号を表示する。

## 0.77.4 - 2026-12-16

### Bug Fixes

- Web のタスクツリーでは途中の子への枝線を幹と直角に接続し、最後の子への角は丸みを保つ。

## 0.77.3 - 2026-12-16

### Bug Fixes

- Web の Tasks 一覧、検索結果、プロジェクトの List で、すべての画面幅の親子表示を統一した。親は初期表示で閉じ、番号と経過時間の下の緑線から子を開閉する。

## 0.77.2 - 2026-12-16

### Bug Fixes

- 狭い画面の Web Tasks 一覧では初期表示で親を閉じ、番号と経過時間の下の濃緑の実線から直下の子を開閉する。枝線の角の丸みを小さくした。

## 0.77.1 - 2026-12-15

### Bug Fixes

- 狭い画面の Web Tasks 一覧で、親の番号と経過時間から子を開閉し、枝線と字下げで階層を表示する。5段を超えた行には直接の親の番号を表示する。

## 0.77.0 - 2026-12-15

### New Features

- Web の Tasks 一覧で、All や検索結果を含めて同じページの親子をステータスに関係なく、行の区切りと同じ色の枝線と字下げで表示し、親の矢印で枝を開閉できるようにした。矢印の先端と幹の中心は同じ縦軸に揃う。狭い画面では枝線と矢印で階層を示し、同じ木の件名と番号の左端を揃える。深い子孫は親を含む5段ごとに独立した木で表示する。

## 0.76.4 - 2026-12-14

### Bug Fixes

- iOS のメモ一覧で期間を指定したときに、該当するメモを20件ずつ繰り返し取得していた処理をまとめ、全件が表示されるまでの待ち時間を短縮した。
- iOS のメモ一覧で、期間内のメモが多いと Schedule を開き直す際に画面が固まる問題を修正した。検索結果は全件保持し、画面に近い行から描画する。

## 0.76.3 - 2026-12-14

### Bug Fixes

- iOS の Task で空の本文の「Edit」を選んだ直後に「Editing body」を表示する。

## 0.76.1 - 2026-12-10

### Bug Fixes

- Web PWA の更新が開いている画面に阻まれないようにし、オンラインで開き直すと最新版を読み込むようにした。

## 0.76.0 - 2026-12-10

### New Features

- Web の Mermaid 図を本文内と専用ビューで拡大・縮小、移動し、図全体を高解像度 PNG または SVG で保存できるようにした。

## 0.74.1 - 2026-12-09

### Bug Fixes

- iOS の Task 一覧と検索結果を従来の表示と読み込みに戻した。

## 0.74.0 - 2026-12-09

### New Features

- Task 一覧と検索結果の取得件数を50件または100件に切り替えられるようにした。Web はページ送り横の「Items per page」、iOS は一覧下部のメニューで変更でき、次回も選んだ件数で開く。

### Bug Fixes

- キーワード検索で、1ページ分を超える結果があっても最初のページで一覧が終わる問題を修正した。検索条件に一致した Issue の総件数を返す。

## 0.73.0 - 2026-12-08

### New Features

- Web・iOS の Task・Memo・Article 一覧とリンク候補で、数字だけを入力して Issue ID を検索できる。ID 一致を先頭に表示し、同じ数字を含むほかの検索結果も表示する。
- Web の Links グラフで、Issue ID を使って起点を選んだり、グラフを絞り込んだりできる。

## 0.72.7 - 2026-12-07

### Bug Fixes

- iOSのArticle・Task・Memoで、コメント入力中に過去の本文まで描画し直す問題を修正した。長文の貼り付けでは、入力欄が最大の高さに達したときに全文の高さ計測を省く。
- iOSで長いコメントをスクロールしたり開き直したりするときに、Markdownの表示結果・コードの色付け・本文の高さを再利用する。同期時は、内容に変化のない履歴の更新通知を省く。

## 0.72.6 - 2026-12-07

### Bug Fixes

- Web詳細画面の初回読み込みを軽量化し、先頭コメントを先行表示する。通常画面への移行後も表示・編集・コピーを維持する。
- 長文コメントは安全な平文の解析を省き、色付きコードを必要に応じて読み込む。画面資産を分割・圧縮して転送量を減らす。

## 0.72.2 - 2026-12-07

### Bug Fixes

- Webのコメントを追加・編集した際、保存結果や活動履歴を受け取るたびに既存の本文まで描画し直す問題を修正した。
- 長いスクリプトを含むコメントでは、Markdownの解析とコードの配色計算を高速化した。表示済みのコメントを再び開くときは、本文が同じ場合に解析結果を再利用する。
- 複数行の日本語コメントで、各行が画面幅に収まる場合に画面外の配置計算を遅らせ、長い記事を開く際の待ち時間を短縮した。

## 0.72.1 - 2026-12-07

### Bug Fixes

- Web の詳細画面で、新しいコメントを入力するたびに過去の長文コメントを描画し直していた問題を修正した。
- Web でコメントを追加・編集した際に、保存結果をそのまま一覧に反映するようにした。関連リンクと活動履歴の更新中もコメントを読み続けられる。

## 0.72.0 - 2026-12-04

### New Features

- iOS の Memo・Task・Article 一覧を画面下のアイコンで切り替えられるようにした。Task・Article の新規作成は同じ行の右端に配置した。Memo 入力中は切り替え列を隠し、入力終了後に戻す。

### Bug Fixes

- iOSのMemo入力を閉じるとき、入力欄の高さと下余白が一緒にゆっくり元に戻るようにした。

- iOSの一覧切り替え中にArticleと追加ボタンが重なる問題、Memoへ戻ると閲覧位置が末尾に飛ぶ問題、入力フォーカス取得に失敗してもフッターが隠れ続ける問題を修正した。スクロール中のヘッダーのぼかしを復元し、フッターの文字重なり対策は操作アイコンの直下に限定した。

## 0.71.2 - 2026-12-04

### Bug Fixes

- PWA のヘッダーを白い背景でステータスバーの下に固定し、スクロール時のにじみを抑えた。
- 更新前から開いている PWA で Links などの追加 JavaScript が読み込めなくなる問題を修正した。

## 0.71.1 - 2026-12-04

### Bug Fixes

- iOS で端末に残った古いサーバー ID が原因で同期が停止し、タスクの状態やコメントが更新されなくなる問題を修正した。タスク詳細を開いている間も、同期後の状態を表示する。

## 0.71.0 - 2026-12-03

### New Features

- iOS で、見出し・本文・引用・箇条書きをまたいでテキストを選択し、コピーできるようにした。

### Bug Fixes

- iOS のメモ一覧で、短い縦ドラッグや行の余白の長押しでスレッドが開く問題を修正した。タップでスレッドを開いたときの振動を強めた。

## 0.70.0 - 2026-12-02

### New Features

- Web・iOS の Task・Memo・Article のコメントメニューから、コメントをもとに Task・Memo・Article を作成できる。作成後は詳細のリンクから元コメントへ移動できる。派生リンクを親子関係に変更した直後も同じコメントを開ける。
- Web の Task・Article と iOS の Task は、コメントからの作成時に、保存前の Links に派生元の Issue 番号とコメント番号を表示する。

## 0.69.2 - 2026-12-02

### Bug Fixes

- Web の Links グラフと Issue 詳細で、派生リンクの矢印を由来元から派生先へ向けるようにした。

## 0.69.1 - 2026-12-02

### Bug Fixes

- Web の Activity で、選択期間の記録が100件を超えても最新まで表示するようにした。画面を開いたままでも相対期間を更新し、Custom の開始日・終了日はローカル時刻で判定する。

## 0.69.0 - 2026-12-02

### New Features

- Web・iOS の Task・Memo・Article 詳細で、Links の既存リンクの種類と向きを変更できる。変更してもリンクの ID と作成日時は維持される。
- iOS のリンク種類の選択時に、リンク先から見た関係も表示する。

## 0.68.2 - 2026-12-02

### Bug Fixes

- Web の Memo 詳細ページ・右パネル・ブラウザタブで、本文から作るタイトルを統一した。
- iOS の Memo 詳細で、一覧・リンク・履歴から開いたときに本文の読み込み前後でタイトルが変わりにくくなり、長いタイトルもツールバーのボタンに重ならないようにした。

## 0.68.1 - 2026-12-02

### Bug Fixes

- Web・iOS の Memo 一覧で、本文中の Issue 参照を詳細画面と同じ `#番号: タイトル` の形式で表示する。

## 0.68.0 - 2026-12-02

### New Features

- Web・iOS の Task・Memo・Article 詳細で、コメントのメニューから `Copy as quote` を選べるようにした。コメントを Markdown の引用としてコピーし、末尾に所属アイテムの `#id` を付ける。

## 0.67.0 - 2026-12-01

### New Features

- Web・iOS の Task 詳細で、AI が作成した本文は `(AI created)`、コメントは `(AI commented)` と時刻の横に表示する。人間が加筆すると `(AI and Human edited)`、AI が再編集すると `(AI edited)` と表示する。
- AI はすべての Task のタイトルを編集できる。本文の編集と Task の削除は AI 作成の Task、コメントの編集・削除は AI 作成のコメントに限る。人間が加筆した後も、権限は最初の作成者で決まる。

### Breaking Changes

- MCP と操作元を指定しない REST クライアントの書き込みを AI として扱う。既存の Task・コメントは人間作成として保護する。人間による入力を送る REST クライアントは `X-MGTD-Actor: human` を付ける。Web と iOS は API とあわせて更新する。
- サーバーの更新時は既存 DB にマイグレーション 019・020 を適用する。既存の文章とタイムスタンプは引き継ぐ。

## 0.66.2 - 2026-12-01

### Bug Fixes

- Web の右側詳細パネルで、`#id` の縦位置をタイトルの中央に揃えた。

## 0.66.1 - 2026-12-01

### Bug Fixes

- Web で、番号リストの間に別の行が入ると、続きの番号が `1.` に戻って表示される問題を修正した。記載したとおりの番号で表示する。
  - `1.` と `2.` の間に `- ` の箇条書きや段落が入ると、Markdown としては番号リストがそこで区切られ、続きは `2.` から始まる別のリストになる。Web はこの開始番号を捨てていたため、区切られたリストがすべて `1.` から始まっていた。箇条書きに限らず、間に入るものの種類を問わず起きていた。
  - `5.` のように 1 以外から書き始めたリストも、書いた番号から始まる。

### Tests

- 番号リストの間に箇条書き・段落が入った場合と、1 以外から始まる場合に、記載どおりの番号で始まることを確認するテストを追加した。

## 0.66.0 - 2026-11-30

### New Features

- 詳細画面のタイトルの末尾に、GitHub と同じく `#id` を表示するようにした。Web と iOS の両方で、Task / Article / Template / Memo が対象。
  - これまで Web では URL を見ないと ID がわからず、PWA として開いていると確認する手段がなかった。
  - iOS の Memo はタイトルを持たないため、ツールバーの本文プレビューの後ろに表示する。プレビューが省略されても番号は残る。
  - iOS では、まだサーバーの番号を持たない端末内だけの項目には表示しない。

### Tests

- iOS の Detail のタイトルが共通部品 `IssueDetailTitle` を使うことを確認する境界チェックを追加した。

## 0.65.2 - 2026-11-30

### Bug Fixes

- 2つの Issue の間に、リンクを2本以上作れてしまう問題を修正した。2者の間に持てるリンクは、種類（parent / child / relates / derived_from）・向きを問わず1本だけになる。
  - これまでは同じ向き・同じ種類のリンクだけを重複として扱っていたため、child と relates のように種類の違うリンクや、逆向きの relates を並べて作れた。
  - すでにリンクがある2者へ作成しようとすると、Web・iOS・CLI・MCP のいずれからでも `Link already exists` のエラーになる。iOS の Standalone モードも同じ。
  - 本文・コメントの `#id` からの自動作成は、リンクがなければ relates を作り、すでにあれば作成しない。
  - すでに登録されている重複は残る。

### Tests

- 既存のリンクの種類・向きと、新しく作るリンクの種類のすべての組み合わせで、作成がエラーになることを確認するテストを追加した。
- すでにリンクがある2者では、`#id` から relates が追加されないことを確認するテストを追加した。
- すでにリンクがある2者への作成がエラーになったとき、リンクと activity log が変わらないことを確認するテストを追加した。
- iOS の Standalone モードで、すでにリンクがある2者への作成がエラーになることを確認するテストを追加した。

## 0.65.1 - 2026-11-29

### Bug Fixes

- iOS のメモ詳細で、Memos の一覧から開いたメモに Link を追加できないことがある問題を修正した。link type を選んでも追加されなかった。
  - 一覧が同期前の端末内 ID を持ったままのメモを開くと、その ID で Link・Label・Project の操作と Promote to Task をサーバーへ送り、拒否されていた。同期で確定した ID を使う。
  - Promote to Task で作る Task から元のメモへの Derived from の Link も、確定した ID で作る。
- iOS のメモ詳細で、Memos の一覧から開いたメモに Link の activity が表示されないことがある問題を修正した。Link をたどって開いた場合は表示されていた。
  - 原因は上と同じで、端末内の ID で activity を取得していた。開いている間に同期が終わった場合も、確定した ID で activity と外部 URL を取り直す。
  - メモと Task の詳細で、Link の activity に相手ではなく自分自身が表示される場合があったため、相手の判定にも確定した ID を使う。
- iOS の Memos 一覧が、同期しても更新されなくなることがある問題を修正した。新しく作ったメモが同期前の状態のまま一覧に残り、他の端末での変更も反映されなかった。
  - Memos 一覧を表示していない間に再読込の予約が入ると（例: Tasks から Link をたどって開いたメモで Bookmark を切り替える）、予約が消費されずに残り、以後の同期完了でも再読込が始まらなかった。一覧を表示し直したときに残っていた予約を消費して再読込する。

### Tests

- 同期前に開いたメモが、同期後にサーバーの ID で Link を作成することを確認する iOS テストを追加した。

## 0.65.0 - 2026-11-29

### New Features

- Web の Links タブで、グラフ左上の一覧の右下に Set as root ボタンを追加し、一覧に出ている Issue をそのままグラフの起点にできるようにした。詳細を開いている間は、ポインターを外しても選択中の Issue のつながりと一覧を表示し続ける。

## 0.64.0 - 2026-11-29

### New Features

- Web の Links タブで、グラフの起点と絞り込みを維持したまま右側パネルから Task を作成できるようにした。保存後はグラフを更新し、作成した Task の詳細を表示する。

## 0.63.1 - 2026-11-29

### Bug Fixes

- Web の Links で Orphans を既定でオフにし、表示中のリンクを持たない Issue を隠す。選択した起点は表示する。

## 0.63.0 - 2026-11-28

### New Features

- MCP サーバー（`packages/mcp`）を追加した。ChatGPT・Codex・Claude などの MCP クライアントから、既存の REST API を通して meme-gtd を操作できる。
  - Task は一覧・取得・作成・更新・削除・完了・キャンセル・再開・ブックマークができ、Task のコメントは一覧・追加・編集・削除ができる。
  - Memo・Article・Project・Label・Template・Activity は読み取りに限る。Issue 間リンクと外部 URL の追加、Project への追加、既存 Label の付与は種別を問わずできる。リンクと外部 URL の解除・表示名変更、Project 内の並び替え・所属解除、Label の解除は Task に限り、その Task のものであることを確認してから実行する。
  - 起動方式は stdio と Streamable HTTP（`127.0.0.1` のみで待ち受け、認証なし）。`MGTD_MCP_READ_ONLY=true` で読み取りツールだけを公開する。接続先 API は `MGTD_API_URL` で必ず指定する。
  - ツール一覧は `README.md` の「MCP サーバー」、Claude Code・Codex・ChatGPT への接続設定は `docs/mcp-setup.md` を参照。
- API に `GET /api/activity-log/{id}` を追加した。アクティビティの1件を ID で取得する。

### Tests

- MCP の全ツールを、一時 DB で起動した実 API に対して実行する結合テストを追加。CI（MCP CI）でも実行する。

## 0.62.2 - 2026-11-28

### Bug Fixes

- Web の Projects 一覧・新規作成・詳細（Kanban / Lists）の横幅を、Tasks・Links と揃えた。

## 0.62.1 - 2026-11-28

### Bug Fixes

- iOS の Task 一覧から、同じステータスの中の親子を一段下げて表示する機能を取り除いた。iOS では不要なため。最初に一覧を開いたときは字下げされず、引っ張って更新した後にだけ字下げされていた。
  - iOS の Task 一覧は、親子に関わらず通常の並びと行で表示する。Web の Task 一覧の親子表示は変えない。

## 0.62.0 - 2026-11-28

### New Features

- Web の Issue 系ページ（Memo / Task / Article / Template の一覧・詳細・作成・編集）の横幅を、Links と同じく画面幅の8割まで広げた。
  - ヘッダーも同じ枠に広げ、ロゴ・タブと本文の左右の端を揃えた。ヘッダーの枠は全ページで共通。
  - 詳細の右サイドバーは幅を変えず（320px 固定）、広がった分は本文・Links・コメントの列に割り当てる。
  - 画面幅の8割が従来の枠（1280px）を下回る場合は従来の枠のまま。スマートフォン幅の表示、右パネルで開く詳細、Project / Calendar / Activity の本文の幅は変えない。

### Tests

- 画面幅の8割へ広げる指定を `utils/pageWidth.ts` だけが持つことを `ComponentBoundaries.test.ts` で検査。

## 0.61.2 - 2026-11-28

### Bug Fixes

- iOS の Markdown 表のセル内でも、内部番号リンクに本文と同じ条件で参照先のタイトルを表示する。

## 0.61.1 - 2026-11-28

### Bug Fixes

- iOS の引用やリスト内でも Markdown 表を表示する。4連バッククォートで囲んだコード例の直後にある表も独立して表示する。
- iOS と Web で、区切り行が em dash（U+2014）または em dash にハイフンが続く形の保存済み Markdown も表として表示する。
- iOS の本文・コメントの入力欄と、Task・Article・Template 新規作成の本文欄では、連続するハイフンを自動変換せず Markdown の記号として入力できる（Smart Dashes を無効化）。

## 0.61.0 - 2026-11-27

### New Features

- iOS と Web の Task 詳細で、本文とコメントの Markdown 表を表示する。長いセルは折り返し、表示幅に収まらないときは表の内側を横にスクロールできる。

## 0.60.1 - 2026-11-27

### Bug Fixes

- Web の狭幅 Memo で、本文の保存中に別のメモを開いても、新しく開いた詳細を表示し続ける。
- Web・iOS の内部参照に、`(deleted)` を含む正常なタイトルや、`Issue #123` のような Memo・Article の実際の表示名を表示する。

## 0.60.0 - 2026-11-27

### New Features

- Web・iOS の Task・Memo・Article 詳細で、本文とコメントの内部番号リンクに Links と同じタイトルを表示する。Memo への参照は本文の短いプレビューを表示し、タイトルが不明な参照は番号で表示する。

## 0.59.0 - 2026-11-27

### New Features

- Web と iOS の Task 一覧で、同じステータスの中の親子がわかるようにした。ステータスで絞っているとき、直接の親が同じ一覧に出ている Task を、その親の直下に一段下げて表示する（孫は子の下にさらに一段）。
  - 親が同じ一覧に出ていない Task は、これまで通りの行のまま。All は並びも字下げも変えない。
  - 一覧に出る Task と件数は変わらない。API の変更はなく、既存の Issue リンク取得を使う。

### Tests

- 親子の並べ替えの単体テストを Web（`taskHierarchy.test.ts`）と iOS（`TaskHierarchyTests.swift`）に追加。

## 0.58.0 - 2026-11-27

### New Features

- Web に Links タブを追加し、Task・Memo・Article の保存済みリンクをグラフでたどれるようにした。詳細の Show Links、起点と Depth、検索と絞り込み、リンクの種類での絞り込み、リンクのない Issue の表示切替、ラベル付与の表示に対応。拡大すると重なっていた名前が読めるようになり、タッチ操作では長押しでつながりを確認できる。グラフは力学シミュレーションで配置して静止した状態で表示し、ノードをドラッグするとつながる Issue だけが追従する。
- 狭い画面で長い Article 題名を折り返し、グラフ上でノードが近い場合もタップした位置に最も近いノードを選ぶ。

## 0.57.5 - 2026-11-26

### Bug Fixes

- Web・iOSのMemo・Task・Articleの詳細では、解除したリンクの追加・解除履歴を両方の項目から非表示にする。全体のActivity Logには両方の履歴を残す。

## 0.57.4 - 2026-11-25

### Bug Fixes

- iOSのTask・Article詳細で、タイトル周りの余白を保ち、初期表示のタイトルの滲みとヘッダー下端の横線を解消。スクロール中もナビゲーションバーの段階的なぼかしを維持。

## 0.57.3 - 2026-11-25

### Bug Fixes

- テンプレートの初期値に設定したプロジェクトで、Task・メモ・記事の所属項目を取得できるように修正。
- iOSで個別のAPIがサーバーエラーを返しても、ヘルスチェックで稼働状況を確認し、サーバーが利用可能ならTaskの編集を続けられるように修正。
- iOSで通信が切れても、通常のTask作成とステータス変更、Task・記事のコメント編集を端末に保存し、再接続時に同期。Task作成時に選んだラベル、プロジェクト、Issueリンク、URLも保持。
- オフライン時に操作したTaskの開始・完了日時を同期後も保持。ステータス変更だけが同期待ちの場合は、上部に状態を表示し、未変更の本文には緑の丸を付けない。
- iOSで取得済みのTaskテンプレートを端末に保存し、オフラインでも本文・ラベル・プロジェクトを作成フォームに適用できるように修正。
- オフラインで作成したTaskが、同期前や再起動後も所属プロジェクトで絞り込んだ一覧に表示されるように修正。

## 0.57.1 - 2026-11-24

### Bug Fixes

- iOSのActivityで、ラベル等のアイコンがタイムラインの縦線の裏に隠れていた問題を修正。0.57.0で縦線を各行の背景に伸ばした際、透過のアイコンに線が重なっていた。
- Web・iOSのActivityで、リンク先ブロックのタイトルが太字で表示されていた問題を修正。

## 0.57.0 - 2026-11-24

### New Features

- Web・iOSのActivityにリンク先の種別アイコン、ID、タイトルを固定高の1行で表示。メモの本文から30文字のタイトルを作り、リンク欄と過去の履歴にも表示。
- iOS・モバイルWebのメモ詳細で、返信とリンク履歴を時系列で確認できるようにした。

## 0.56.3 - 2026-11-24

### Bug Fixes

- iOSのメモ・Task・Articleの一覧とスレッドで、オフラインアイコンをタイトル左に配置。同期待ちはタイトル下にまとめ、該当する項目の文頭に緑の丸を表示。

## 0.56.2 - 2026-11-24

### Bug Fixes

- iOSのスレッドから送信状態の表示行を削除し、未送信・要確認の詳細を設定画面から確認できるようにした。

## 0.56.1 - 2026-11-24

### Bug Fixes

- iOSのスレッドで、同期済みの返信ごとに表示されていた「Synced」とその表示行を削除。

## 0.56.0 - 2026-11-22

### New Features

- iOSのServerモードでメモ・Task・Articleにオフラインでコメントを追加し、白紙・取得済みTemplateから手動Articleを作成できるようにした。接続回復時に再送し、送信待ちの本文と要確認の所属は一覧から確認できる。

### Bug Fixes

- 補助通信による入力待ちと、501操作以上の送信待ちが解消しない問題を修正。削除済みの親への返信を端末に保持する。
- 接続先ごとに送信待ちを分離し、同期中に開いた記事の編集、オフラインの絞り込み、返信ごとの送信状態と未取得履歴の表示、一覧の手動同期、HTTPエラー表示を修正。

## 0.55.0 - 2026-11-21

### New Features

- iOS のメモ一覧やメモ・タスク・コメントの詳細画面で、本文を長押しして必要な範囲だけ選択・コピーできるようにした。

## 0.53.1 - 2026-11-19

### Bug Fixes
- iOSの一覧・詳細画面で、ヘッダー側にも段階的なぼかしを明示し、OSの自動選択によってグラス表現が一様になる問題を修正。フッターと同じsoftスタイルを上下に適用する。

## 0.53.0 - 2026-11-19

### New Features
- Taskの `Archive to Memo` を `Archive to Article` に置き換え、Taskを残したまま手動Articleと独立したコメントを操作日時でコピーできるようにした。
- `Transfer to Memo` を追加。同じIssueのID・UUID・コメント・日時・関連情報を保ってMemoへ移す。
- Webの通常詳細・サイドパネルとiOSのServer / Standaloneモードに両操作を追加。変換処理は共通のIssue契約を利用する。
- Standaloneで作った手動ArticleをServerへ移行できるよう、同期のArticle作成にoriginを追加。

### Bug Fixes
- iOS情報シートのArchive / Transferに混入していた標準の青とEditの緑を既存の共通テキスト色へ統一。削除操作の赤は維持。
- iOSの情報シートで項目数が多いと上端・下端が見切れる問題を修正。共通ヘッダーを固定し、操作一覧をスクロール可能にした。
- Web / iOSのArchive / Transferを各プラットフォーム共通の確認モーダル経由に変更。影響を表示し、キャンセル・二重送信防止・失敗時の再試行に対応。
- Transfer時にタイトルへMarkdown見出しの `#` を追加せず、元の文字列をそのまま移すようDB層で修正。

### Tests
- コピー・移動・日時・関連情報・トランザクションのAPIテスト、Web操作テスト、iOSローカル変換テストを追加。

## 0.52.1 - 2026-08-10

### Bug Fixes

- iOS のオフライン判定を端末のネットワーク状態ではなくサーバー到達性で行うよう修正。
  - 従来は NWPathMonitor（端末のネットワーク経路の有無）だけで判定していたため、端末はオンラインでもサーバーに届かない状況（Tailscale トンネル断・サーバー停止など）で Read-only 表示が出ず、編集操作が失敗していた。
  - 判定は「サーバーに届くか」のみで行う。実際の API リクエストの結果を主シグナルとし（HTTP レスポンス受信 = 到達可、トランスポート失敗 = 到達不能。リクエストキャンセルは判定に使わない）、単発の失敗では反転せず `GET /api/health` プローブの失敗で確認してからオフラインに切り替える（遅いサーバーへのタイムアウト 1 回で全体が Read-only にならないように）。
  - オフライン中は 30 秒間隔の自走ループで復帰を検知し、端末のネットワーク経路の変化（機内モード・Wi-Fi 切断/復帰・起動直後）では即時にプローブを撃つ。経路状態はプローブのトリガーとしてのみ使い、判定には使わない。
  - あわせて、`APIClient.delete` がトランスポート失敗時に生の `URLError` を投げるため、オフライン時の削除操作が Read-only エラーに分類されない問題を修正（キャンセルはネットワーク障害として分類しない）。JSON コピー機能で応答の整形失敗が「Network error」と表示される誤分類も修正。

## 0.52.0 - 2026-08-07

### New Features

- Web / iOS の Task・Memo・Article 詳細に「Copy All Contents with JSON」を追加。
  - 詳細データと全コメントを `{ item, comments }` 形式の整形済みJSONとしてコピーし、作成・更新日時、Taskのスケジュール日時、コメント日時などを保持する。
  - 既存のMarkdown文字列による「Copy All Contents」は引き続き利用できる。

### Tests

- Web / iOS のJSONコピーがTask・Memo・Article本体とコメントの日時データを保持することを検証するユニットテストを追加。

## 0.51.0 - 2026-08-05

### Breaking Changes

- セマンティック検索（ベクトル検索）機能を削除。
  - 削除対象: `mgtd search semantic` / `mgtd embedding sync` コマンド、`GET /api/search/semantic`、Web / iOS の検索モード切替（keyword/Semantic トグル）と関連度スコア表示、export API の `searchMode` / `matchedScores` / `matchedScore` フィールド。
  - マイグレーション 018 で `issue_embeddings` テーブルを削除する（`mgtd db migrate` での適用時に自動バックアップが作成される）。
  - 移行手順: `~/.config/mgtd/.env` の `MGTD_EMBEDDING_URL` / `MGTD_EMBEDDING_MODEL` / `MGTD_EMBEDDING_API_KEY` / `MGTD_EMBEDDING_QUERY_PREFIX` は不要になったため削除してよい。
  - キーワード検索（`mgtd search keyword` / `GET /api/search/keyword` / 各一覧の `--search`）は従来どおり利用できる。

## 0.50.11 - 2026-08-03

### Bug Fixes

- iOS の Schedule フィルターで日付のドラムロールを開くとシートを自動的に画面上端まで展開し、操作中は大きい表示を維持するよう修正。通常時は Label / Project と同様に中・大の高さを手動で切り替えられるようにした。

## 0.50.10 - 2026-07-28

### Bug Fixes

- Web / iOS の Article Detail にある「Copy All Contents」が記事本文以外の内容を完全にはコピーできない問題を修正し、タイトル、Source URL、本文、全コメントをコピーするようにした。Web の一覧から開く共通 Detail Panel にも同じ操作を追加した。

### Tests

- Web / iOS の Article 全内容コピーにタイトル、Source URL、本文、複数コメントが含まれることを検証するユニットテストを追加。

## 0.50.9 - 2026-07-22

### Bug Fixes

- Web / iOS の Blank／Template 選択からフォーム初期値への変換までを共通の作成フローに集約し、Task 一覧・Task Detail・Article 一覧で同じコンポーネント境界を通るよう修正。
- Web の Task / Memo / Article / Template に重複していた一覧ページ枠、作成・編集ページ枠、フィルター、アクションメニュー、スケジュール入力、Label / Project 管理欄、リンク追加、コピー操作、サイドパネルを共通コンポーネントへ集約。Calendar の Task 専用詳細パネルを廃止し、共通 Item Detail パネルを利用するようにした（Calendar からも Copy All / Archive to Memo / コメント表示が使えるようになる）。
- iOS の Task / Memo / Article / Template に重複していた一覧セル、複数選択 picker、詳細画面の Label / Project / リンク操作、一覧の追加読込・エクスポートを共通実装へ集約。Memo 詳細で Project を変更しても memo 一覧に反映されない問題を修正（挙動を他リソースと統一）。

### Tests

- Blank／Template 適用と作成画面への遷移を検証するユニットテストを追加。
- 共通コンポーネント境界の構造テストをディレクトリ走査型で追加（Web・iOS 両対象、新規追加ファイルも自動検査）。Xcode 側にも同等の構造テスト（ComponentBoundaryTests）を追加し、新設の Web CI で境界チェックを自動実行するようにした。

## 0.50.8 - 2026-07-21

### Bug Fixes

- Web / iOS の Task Detail から New Task を開いた場合も、一覧からの新規作成と同じ Blank／Template chooser を経由するよう修正。元タスクへの `relates` リンクを維持したまま、テンプレートの本文・ラベル・プロジェクトを引き継ぐようにした。
- Web の Task / Article / Task Detail に重複していたテンプレート一覧取得、絞り込み、フォーム初期値への変換を共通 `TemplateChooser` に集約した。

### Tests

- Web の共通 Template chooser が対象別テンプレートを取得し、Blank 選択とテンプレートのラベル・プロジェクト変換を行うことを検証するテストを追加。

## 0.50.7 - 2026-07-13

### Bug Fixes

- iOS Article Detail が初回ロード時のタイムライン更新で記事末尾へ自動スクロールし、長い記事で真っ白な領域を表示する問題を修正。初回表示は先頭を維持し、コメント送信時とComposer展開時だけ末尾へ移動するようにした。

## 0.50.6 - 2026-07-13

### Bug Fixes

- iOS の New Article でラベルとプロジェクトを選択できるようにし、作成時に選択内容を反映するよう修正。Task と Article の作成画面は、ヘッダー、Title/Description、Label/Project picker、エラー表示の共通コンポーネントを利用して UI の再乖離を防ぐ構造にした。

## 0.50.5 - 2026-07-12

### Bug Fixes

- iOS Article Details の編集操作と本文レイアウトを Task Details と同じ構造に統一。タイトル編集を右上の情報 sheet、本文編集を本文カードのメニューへ移し、手動ArticleではURLがない `Open` ボタンを表示しないようにした。
- Webのリンク先パネルとiOS Article Detailsで、抽出処理用の内部マーカー `{#block-N}` が本文に露出する問題を修正。保存データは変更せず、各Article表示経路でマーカーを除去するようにした。

## 0.50.4 - 2026-07-12

### Bug Fixes

- iOS Articles が手動作成Articleの `meta.originalUrl` 欠落時に一覧レスポンス全体のデコードに失敗し、何も表示されなくなる問題を修正。API契約どおり `originalUrl` を optional として扱うようにした。

### Tests

- `originalUrl` を持たない手動Articleを含む一覧レスポンスのデコードテストを追加。

## 0.50.3 - 2026-07-12

### Bug Fixes

- Knip が未使用として検出していた Web 内部型の不要な export を削除し、Claude hook を root entry として登録して、必須の `pnpm knip` チェックを成功させた。

## 0.50.2 - 2026-07-12

### Bug Fixes

- iOS Article の Origin フィルタを独自 `confirmationDialog` から、Task Status と共有する単一選択 sheet コンポーネントへ変更。
- Article の Labels / Projects フィルタで既存の共通 picker modal を Task と同じ設定で利用し、右上の Clear 操作を表示。

## 0.50.1 - 2026-07-12

### Bug Fixes

- iOS Articles 一覧の New ボタンを Task 一覧と同じ画面右下の丸いフローティングボタンへ移動。
- iOS Article Detail の背景を Task Detail と同じ `menuBackground` に統一。
- iOS Articles の Origin / Labels / Projects / Bookmark フィルタを、Task 一覧と同じ固定フィルタバーとして常時表示。

## 0.50.0 - 2026-07-12

### New Features

- 作成時テンプレートを Web / iOS に追加。Task / Article 用テンプレートを作成・編集し、新規作成時に Blank またはテンプレートを選択して本文・ラベル・プロジェクトを引き継げるようにした。
- Article を Web 保存専用から一般化し、Web / iOS から手動作成、本文編集、コメント CRUD、ブックマーク、ラベル・プロジェクト・origin フィルタを利用可能にした。Web 保存記事の本文はアーカイブとして read-only のまま維持する。

### Tests

- テンプレート CRUD・生成、手動記事、origin、Web 記事の更新拒否、記事コメント・フィルタを API 統合テストで検証。Web と iOS の既存テスト、および Simulator / 実機ビルドも通過。

## 0.47.3 - 2026-07-09

### Bug Fixes

- **Webの入力欄で長文入力時にカーソルが画面下へ押し出される問題を修正**: 自動拡張（`useAutoGrow`）が上限なしで textarea を伸ばし続け、かつ `overflow-hidden` で内部スクロールも無効だったため、Task/Memo・body/comment を問わず、内容が長くなるほどキャレットがビューポート下端へ押し出されて入力位置が見づらくなっていた。GitHubのコメント欄や autosize 系ライブラリと同じ一般的な方式に変更:
  - 自動拡張はビューポート比の max-height まで（フォーム・コメント欄は 60vh、モバイルのフローティング入力欄は 40vh、メモスレッドのインライン編集は 50vh）。上限到達後は textarea の内部スクロール（`overflow-y: auto`）に切り替え、以降のキャレット追従はブラウザ標準挙動に任せる。
  - 上限到達前の伸長中も、JSによる高さ変更ではブラウザがページをスクロールしないため、フォーカス中に高さが変わったら `scrollIntoView({ block: 'nearest' })` で入力欄下端を可視域に保つようにした。
  - あわせて、border 付き textarea（border-box）で高さが上下 border 分だけ不足していた計算を補正。

### Tests

- `useAutoGrow` のユニットテストを追加: scrollHeight への高さ追従、max-height クランプ時の内部スクロール有効化（非クランプ時は無効のまま）、フォーカス中の高さ変化時の追従スクロール（非フォーカス時・高さ不変時はスクロールしないこと）、値変更時の再計算を検証。

## 0.47.2 - 2026-07-08

### Bug Fixes

- **Webのリスト表示でマーカーと本文がずれる問題を修正**: Markdownのリストを `list-style-position: inside`（`list-inside`）+ `li` へのマージンで描画していたため、長文の折り返し行がマーカー（・や番号）の真下に回り込み、箇条書きの中に番号リストをネストした場合などにインデントが崩れて見えていた（Taskコメント等で顕在化。iOS版は元から問題なし）。GitHubと同様の `list-style-position: outside` + リスト側のパディングに変更し、折り返し行が本文の開始位置に揃うようにした。
- **Memo一覧で `>` 引用がイタリック表示になり、引用以降の本文が表示されない問題を修正**: 一覧プレビュー（`InlineMarkdownRenderer`）が blockquote をイタリックの span として描画しており、さらにプレビュー抽出が本文の1行目（最大150文字）しか対象にしていなかったため、引用で始まるメモは引用の続きや後続段落が一覧に一切表示されなかった。引用は Detail と同様の左ボーダー付き（非イタリック）スタイルで描画し、プレビューは改行を保持したまま先頭300文字を表示するようにした（超過分は `...` で切り詰め）。

### Tests

- Webユニットテストを追加: リストのマーカー位置（`list-outside` + パディング、`li` に余分なマージンがないこと）、ネストリストの構造、一覧プレビューの引用スタイル（非イタリック・左ボーダー）と引用後の段落表示、`extractPreview` の改行保持・切り詰め挙動を検証。

## 0.47.1 - 2026-07-07

### Bug Fixes

- **Web の「Copy Results / Copy with Comments」でボタンが "Copied" になってもクリップボードに何も入らない問題を修正**: 取得（scope=all は全件でコメント込みだと数百KB・数秒かかる）を待ってから `navigator.clipboard.writeText` を呼ぶ実装だったため、Chrome では書き込み時にドキュメントがフォーカス条件を満たさないと **promise は解決する（＝"Copied" 表示になる）のに実際のシステムクリップボードには書き込まれない**ことがあった（貼り付け不可・クリップボード履歴にも現れない）。旧来の少件数コピーでは取得が速く顕在化しなかったが、0.47.0 の `scope=all` で取得が重くなり露呈した。
  - 取得を待ってから書く方式をやめ、**クリックのジェスチャ内で `navigator.clipboard.write()` を Promise 付き `ClipboardItem`（`text/plain`）で同期発行**するように変更。ブラウザが書き込みをジェスチャに束ねたまま取得完了時に確定するため、取得が遅くても実クリップボードへ確実に書き込まれる。`ClipboardItem` 非対応ブラウザは従来の `writeText` にフォールバック。
  - macOS の実システムクリップボード（`pbpaste`）で before/after を検証: 旧実装は書き込まれず、新実装は全件（例: 1067 件・約570KB）が書き込まれることを確認。

## 0.47.0 - 2026-07-07

### New Features

- **Web の「Copy Results」「Copy with Comments」がフィルタ全件をコピーできるように**: これまで Web はページネーション（タスク一覧の離散ページ、メモ一覧の無限スクロール）のせいで、コピーに送られるのは画面にロード済みのアイテムだけで、フィルタ期間の全メモを一括コピーできなかった（iOS はフィルタ全件を事前ロードするため一発でコピーできていた）。
  - `POST /api/search/export` に `scope`（`loaded` | `all`、既定 `loaded`）を追加。`all` のときサーバーが `filters` から同じ一覧／keyword 検索クエリをページ制限なしで再実行して全マッチを確定し、コメント全文込みで返す。フィルタ→マッチの対応をサーバー単一の正とし、クライアント側でフィルタ意味論を再実装しない設計。
  - Web は semantic 検索以外で `scope: 'all'` を送る。semantic 検索は類似度ランキングの top-K で「全件」が定義できないため、従来どおり表示中のアイテムを対象にする。
  - 暴発防止に上限（5000件）を設け、超過時は切り詰めて `truncated: true` を返し、Web は「Copied first N」警告を表示する（サイレントカットにしない）。
  - iOS はフィルタ全件を事前ロードするため挙動は変わらない（`scope` 未指定 = `loaded`）。

### Tests

- `scope="all"` の統合テストを追加: ラベル・日付・ステータスフィルタで itemIds を無視して全マッチを返すこと、コメント同梱、keyword 検索時のサーバー側スニペット再構築、semantic 検索の loaded フォールバック、`scope` 省略時の loaded 既定、アクティビティログの全件カウント記録を検証。

## 0.46.2 - 2026-07-06

### Bug Fixes

- **Web の三点リーダーメニューが操作後に開いたままになる問題を修正**: タスク・メモ詳細の本文カード（EditableContent）で Copy を実行してもメニューが閉じず、出っぱなしになっていた。Edit/Delete と同様に実行後メニューを閉じるようにした。
  - あわせて、外側クリックで閉じる仕組みがなかった三点リーダーメニュー（EditableContent / LinkItem / UrlLinkItem）に、ItemList・MemoDetail と同じバックドロップ方式のクリックアウトサイド処理を追加し、フロントエンド全体で挙動を統一した。

## 0.46.1 - 2026-07-06

### Bug Fixes

- **memo 昇格時に `memo.promoted` アクティビティログが記録されない退行を修正**: 昇格処理が `promotePreview`（本文整形）+ `TaskService.create` + `LinkService.create`（`derived_from` リンク作成）の合成に分解された際、`ActivityLogger.logMemoPromoted()` の呼び出し元が消失し、昇格しても `memo.promoted` イベントが記録されなくなっていた（Web/iOS のタイムラインに昇格が出ない状態）。
  - `LinkService.create` に `isPromotion` オプションを追加し、昇格経路（CLI `memo promote` / Web・iOS の昇格フロー）がこれを明示的に渡したときにのみ `memo.promoted` を1件記録するようにした。API 契約にも `POST /api/links` の任意フィールド `isPromotion` を追加。
  - リンクの「形状」（task→memo の `derived_from`）ではなく呼び出し元の意図で判定するため、手動リンク作成（`mgtd link add` / Web・iOS の add-link UI）や iOS Standalone→Server 移行時のリンク再作成では `memo.promoted` を誤って記録しない。

### Tests

- `LinkService.create` で `isPromotion` 指定時のみ `memo.promoted` が1件記録され、未指定の task→memo `derived_from`（手動リンク相当）や非該当リンク（task→task の `derived_from`、`relates`）では記録されないことを検証する回帰テストを core / API 両層に追加。

## 0.46.0 - 2026-07-06

### New Features

- **iOS Server モードは常時オフライン同期に**: 「Offline Sync (Beta)」トグルを廃止した。Server モード = ローカルミラー + 自動同期そのもので、メモはオフラインで読み書き（復帰時同期）、タスク・記事・プロジェクトはオフライン閲覧専用。前提はサーバーが同期API対応版（v0.35以降）であること — 旧サーバー相手では同期のみ失敗・再試行になり、オンライン機能は従来どおり動く。
- **Server→Standalone の遮断ダイアログを全ビルドで表示**: 製品挙動が実機で確認できるようにした。開発ビルドに限り、検証用の "Switch (Dev Only)" ボタンをダイアログ内に表示する。

## 0.45.5 - 2026-07-06

### New Features

- **iOS インストール直後は Standalone で開始**: 新しくインストールしたアプリはセットアップなしで端末内保存モードとして即使える。アプリを消さずにアップデートした既存端末（API URL 設定が残っている = サーバー利用者）は従来どおり Server モードを維持する（挙動変更なし）。サーバー利用者がアプリを入れ直した場合は、Settings の Storage Mode で Server を選んで URL を設定するだけで従来どおり使える。Standalone から Server への切り替え = 端末内データの移行。トグル操作で確認ダイアログを表示し、全データのアップロードが成功したときだけモードが Server に確定する（失敗・キャンセルなら何も変わらず、再実行しても重複しない）。Migrate ボタンは存在しない。Server から Standalone への切り替えはできない（試みると遮断ダイアログを表示。開発ビルドのみ検証用に許可）。
- **サーバー未登録アイテムの内部IDを非表示に**: Standalone や未同期のアイテムで内部の負数ID（例 `#-3`）が一覧・タイトルに露出していたのをやめ、サーバーに存在するアイテムだけ `#ID` を表示する。

### Tests

- Storage Mode の初回解決（新規=Standalone / apiUrl設定済み=Server / 明示設定優先 / 後からURLを入れても変わらない）を検証する4テストを追加（iOS 計126件）。

## 0.44.0 - 2026-07-04

### New Features

- **iOS Standalone→Server 一方向移行（オフライン同期 Phase 12）**: 設定の「Migrate to Server」で、Standalone で蓄積した端末内データ（メモ・タスク・記事・コメント・ラベル・リンク）をサーバーへ一括アップロードし、以後 Server モード（Offline Sync ON）として動作させられるようになった。これで iOS オフライン対応の全12フェーズが完成。
  - フロー: Server URL 入力 → 接続確認 → 非可逆確認ダイアログ → 進捗表示付きアップロード → 完了時に自動でモード切替 + 同期開始。失敗・中断時は Standalone のまま残り、再実行しても重複しない（決定的 opId + サーバー側の冪等台帳・自然キー判定の二重防御）。
  - サーバー側: `POST /api/sync/push` が移行用の create-only entity（task / article / label / issue_label / link）を受け付けるようになった。作成日時・実行打刻・記事 meta は端末の値を保持したまま登録され、activity log も通常どおり記録される。参照が解決できない操作は理由付きで skip され、他の操作を巻き込まない。
  - 既存の memo / comment 同期セマンティクス、既存エンドポイントは無変更。

### Tests

- サーバー: 移行 entity の適用・冪等再送・参照解決・依存順フルセット・上限バリデーションの統合テスト15件 + db テスト4件を追加（api 計419件 / db 計140件）。
- iOS: MigrationService の依存順・削除行除外・部分失敗からの再実行（同一 opId）・skip 集計・カーソル/ID 記録を検証する6テストを追加（iOS 計122件）。

## 0.43.0 - 2026-07-04

### New Features

- **iOS Standalone モードの promote（オフライン同期 Phase 11）**: Standalone でメモ→タスクの promote（プレビュー + 実行）がサーバーなしで動作するようになった。
  - サーバーの promote-preview 整形ロジック（本文 + `## コメント` セクション、ラベル、関連リンク）を Swift（`PromoteEngine`）に移植。TS 実装を実際に実行して得た出力との完全一致をテストで固定しており、両実装の乖離を防ぐ。整形仕様を変更する際は両実装とパリティテストを同時更新する（ルールを docs に明記）。
  - promote 実行（タスク作成 + `derived_from` リンク）は既存のローカル実装で完結する。
  - Server モードの promote は従来どおりサーバーの preview API を使用（挙動不変）。

### Tests

- PromoteEngine の TS 出力パリティ（16件）と、ローカル promotePreview の統合テスト（9件）を追加（iOS 計116件）。

## 0.42.0 - 2026-07-04

### New Features

- **iOS Standalone モードの記事機能 + ShareExtension のローカル保存（オフライン同期 Phase 10）**: Standalone で Safari の共有シートから記事を保存すると、サーバーではなく端末内データベースに保存され、記事タブで閲覧・検索・削除できるようになった。
  - 記事の meta（originalUrl / siteName / archivedAt）はサーバーの保存形式と同一の JSON で格納され、将来の Server モード移行（Phase 12）で無損失に引き継げる。
  - ShareExtension は Storage Mode を読んで保存先を切り替える。Server モードの共有は従来どおりサーバーへ POST（挙動不変）。
  - 記事本文の `#ID` メンション書き換えはサーバー ID 前提のため Standalone では行わない（本文はそのまま保存）。

### Tests

- 記事のローカル insert→meta round-trip（サーバー形式との厳密一致含む）、検索、ハード削除、空タイトル拒否を検証する6テストを追加（iOS 計92件）。

## 0.41.1 - 2026-07-04

### New Features

- **iOS Standalone モードのタスク機能 + ローカルキーワード検索（オフライン同期 Phase 9）**: Standalone でタスクタブと検索がサーバーなしで動作するようになった。
  - タスクの作成・編集・削除・ブックマーク・コメント・ステータス遷移・スケジュール日付・ラベル付与が端末内データベースで完結する。デフォルト値やステータス遷移時の打刻（next 移行時の actual_start 等）はサーバーと同じ意味論。
  - ラベルの新規作成・付け外しも Standalone でローカル動作するようになった（Phase 8 では未対応だった）。
  - キーワード検索はメモ・タスク横断で、コメント本文も対象。サーバーと同じ LIKE 部分一致（日本語の途中一致も同じ挙動）。セマンティック検索はサーバー専用のため、Standalone では検索モード切替を出さずキーワード検索のみになる。
  - タスク詳細の関連リンク（issue リンク・URL リンク）もローカルで作成・表示できる（GRDBマイグレーション `003_links`）。
  - Server モードと Offline Sync の挙動は完全に従来どおり。

### Tests

- Standalone のタスクCRUD・ステータス遷移・ラベル・コメント、キーワード検索（横断ヒット・日本語途中一致・コメント一致・グルーピング・フィルタ・ページング）、リンクのローカルCRUDを検証するテストを追加（iOS 計86件）。

## 0.40.0 - 2026-07-03

### New Features

- **iOS Standalone モード（オフライン同期 Phase 8）**: 設定の「Storage Mode」ピッカーで Server / Standalone を切り替えられるようになった。Standalone はサーバー不要で、API URL 未設定・ネットワーク完全遮断でもメモ機能（作成・編集・削除・ブックマーク・コメント・一覧フィルタ）が端末内データベースで完結する。
  - ラベルフィルタはローカルのラベルデータで動作する（ラベルの新規作成・付け外しは未対応）。
  - タスク・記事・検索・プロジェクトは Standalone では未対応（Phase 9〜11 で段階対応予定）。各画面はクラッシュせず、空一覧に "Tasks are not available in Standalone mode." 等の案内を表示する。
  - Standalone から Server への切り替えは可能だが、端末内データのアップロード（移行）は未対応（Phase 12 で対応予定。設定画面に注記あり）。
  - Server モード（デフォルト・設定キー未設定の既存ユーザー）の挙動は完全に従来どおり。

### Tests

- Standalone 用 `LocalMemoDataSource` の CRUD・コメント・フィルタ・Outbox 非使用・promote 不可を検証する10テストを追加（iOS 計49件）。

## 0.39.6 - 2026-07-03

### New Features

- **iOS タスク・記事・プロジェクトのオフライン閲覧（オフライン同期 Phase 7）**: Offline Sync ON時、タスク・記事・プロジェクトの最終取得データをオフラインで閲覧できるようになった（編集は不可）。これでケース2（サーバー連携モードのオフライン対応）のスコープが完成。
  - 読み取りはサーバー優先で、サーバー到達不能（ネットワークエラー）のときだけローカルGRDBミラーにフォールバックする。タスク/記事の行は差分プルが `issues` に保存済みのため、追加の取得処理なしでキャッシュが最新に保たれる。
  - ローカル一覧はサーバーと同じフィルタ意味論を再現: タスクは status / label / bookmarked / タイトル検索 / スケジュール日付範囲、記事はタイトル・本文検索。
  - プロジェクトは同期フィード対象外のため、GRDBマイグレーション `002_projects_cache` によるスナップショットキャッシュ（`GET /api/projects` 成功ごとに全量入れ替え）。
  - オフライン時は「Read-only」ピル（wifi.slashアイコン付き）を表示し、編集UI（タスク作成・ステータス変更・コメント投稿・Info シートの各書き込み操作）を無効化。一覧画面ではタイトルバー直下（フィルタ行の上）、詳細画面ではステータスチップの隣に出る。オンライン復帰で自動的に解除される。メモは従来どおりオフラインでも編集可。
  - Offline Sync OFF（デフォルト）時の挙動は完全に従来どおり。
- **iOS 同期の自動再試行**: 同期の push/pull が失敗した場合や未送信操作が残っている場合、指数バックオフ（5秒〜上限120秒）で自動的に再試行する。ネットワーク経路の変化（VPNトンネル確立など）を検知した場合は待たずに即時再実行。オフライン編集がオンライン復帰後に確実にサーバーへ届くことを保証する。

### Tests

- オフライン閲覧（フォールバック読み・フィルタ再現・readonly エラー・projects スナップショット）と同期自動再試行を検証するテストを追加(iOS 計39件)。

## 0.38.1 - 2026-07-03

### Bug Fixes

- **iOS: タブ復帰時にメモ一覧が空白になる問題を修正**: `defaultScrollAnchor(.bottom)` のチャット型レイアウトで LazyVStack がデータを持った状態で再生成されるとセルを実体化しない iOS 26 の描画問題が原因。タブ復帰時も初回起動と同じ「空→挿入」の描画経路を通すことで回避した。

## 0.38.0 - 2026-07-03

### New Features

- **iOS コメントのオフライン対応 + 競合の可視化（オフライン同期 Phase 6）**: Offline Sync ON時、メモへのコメント追加・編集・削除がオフラインで動作するようになった（未同期メモへのコメントも可。Outbox の FIFO 順で親メモの create が必ず先にサーバーへ届く）。
  - コメントもメモと同じID規約（同期済み = server_id、未同期 = 負のローカルID）と Outbox 圧縮規則（連続編集のマージ、create+delete 相殺）に従う。
  - 同期で conflicted copy が生成された場合、メモ一覧上部にトースト（"N conflicted copy created"）を4秒間表示する。
  - 競合ルール自体はサーバー側（Phase 2）で確定済み: メモ本文の同時編集はサーバー版温存 + クライアント版を複製保存、edit-beats-delete 双方向、コメントは LWW のみ。

### Bug Fixes

- **メモ・タスク一覧が接続再確立時に長時間表示されない問題を修正**: 一覧の初期ロードがラベル・プロジェクト取得（各タイムアウト60秒）の完了を待ってから走る直列構成だったため、Tailscale 再接続時などに画面が最大2分間空白になっていた（pull-to-refresh はこの経路を通らないため即表示され、症状の再現条件と一致）。一覧を最優先で取得し、ラベル・プロジェクトはその後に並行取得へ変更。あわせて GET 系リクエストのタイムアウトを15秒に短縮（更新系・画像アップロードは従来どおり）。

### Tests

- コメントの FIFO push 順序と issueUuid 対応、圧縮規則、push 結果の server_id 反映、conflictCopied 受領（サーバー版復元 + copy 取得 + 計数）、skipped delete の pull 復元、ローカル listComments を検証する8テストを追加（iOS 計29件）。

## 0.37.0 - 2026-07-02

### New Features

- **iOS メモのオフライン対応（Offline Sync Beta、オフライン同期 Phase 5）**: 設定画面の「Offline Sync (Beta)」トグル（デフォルトOFF）をONにすると、メモの作成・編集・削除・ブックマークがオフラインで動作し、オンライン復帰時にサーバーと自動同期される。OFFのままなら従来のオンライン専用挙動と完全に同一（既存ユーザー無影響）。
  - 書き込みはローカルGRDB更新 + Outbox（`pending_operations`）追記を単一トランザクションで行い、UIは即時反映。同一メモへの連続編集はOutbox内でマージ圧縮、送信前のcreate+deleteは相殺。
  - `SyncEngine`（actor）が push→pull の順で同期。push結果の `serverId` / `updatedAt` をローカルに記録し、pullは `server_seq` カーソルでページングして1ページ=1トランザクションで適用。Outboxに未送信操作が残るuuidへのリモート変更適用はスキップ（ローカル編集の保護・同期ループ防止）。
  - 同期トリガは4系統: アプリのフォアグラウンド復帰 / ネットワーク復帰（NWPathMonitor）/ ローカル書き込み直後 / pull-to-refresh。多重実行はactor+スケジューラで直列化。
  - 未同期のローカル行は負の整数IDでUI層に露出し、push後は自動的にサーバーIDへ切り替わる（ID再マッピング不要のUUID主キー設計）。
  - このフェーズのスコープ: メモ本体のみ。コメント・promote-preview・プロジェクトフィルタはオンライン時にサーバーへ委譲（コメントのオフライン化はPhase 6、タスク/記事の閲覧キャッシュはPhase 7）。画像添付はオフライン対象外。

### Tests

- `MemeGTDTests` に SyncEngine / OfflineFirstMemoDataSource のテストを追加（in-memory GRDB + MockTransport、7件）: Outbox FIFO・マージ圧縮・create+delete相殺、push成功時のserver_id記録とOutbox消化、通信失敗時のfailed遷移とリトライ、pullのページング・カーソル前進・task行の保存、pending中uuidの保護、ローカル一覧のbookmark/searchフィルタ。

## 0.36.2 - 2026-07-02

### Implementation Details

- **iOS ローカル DB 基盤 + テスト基盤（オフライン同期 Phase 4、UI 挙動変更なし）**: GRDB.swift 6.29.3 を SPM で導入（app / ShareExtension 両ターゲット）。App Group コンテナに `local.sqlite`（WAL）を起動時に生成する `AppDatabase` を新設。まだどの画面からも使われない。
  - スキーマ（`001_initial`）: issues / comments / labels / issue_labels / pending_operations（Outbox）/ sync_meta。サーバースキーマを 1:1 ミラーしつつ、PK はクライアント生成 UUIDv7 の `uuid`、`server_id` を併設。
  - GRDB Record 型（Issue / Comment / Label / IssueLabel / PendingOperation）、UUIDv7 生成器（RFC 9562、単調カウンタ付き）、DeviceID（初回生成 → sync_meta 永続化）を追加。
  - **iOS 初のユニットテストターゲット `MemeGTDTests` を新設**（共有スキームの Test アクション含む）。マイグレーション・Record round-trip・UUIDv7 形式/単調性・sync_meta・Outbox FIFO の14テスト。

## 0.36.1 - 2026-07-02

### Implementation Details

- **iOS DataSource シーム導入（オフライン同期 Phase 3、挙動変更ゼロ）**: 全 ViewModel の `APIClient.shared` 直呼びを protocol ベースの DataSource 経由に差し替えた。以降のオフライン対応フェーズは `DataSourceProvider` での実装差し替えだけで済む構造になる。
  - `ios/MemeGTD/MemeGTD/DataSources/` に 7 protocol + Remote 実装を新設（Memo / Task / Article / Search / Project / Label / IssueRelations）。Remote 実装は従来の APIClient 呼び出し（パス・メソッド・型）をそのまま移動したもの。
  - `DataSourceProvider`（ObservableObject、現時点は Remote 固定）を `MemeGTDApp` から environmentObject 注入し、各 View が既存の `store` 配線と同じ箇所で ViewModel にセットする。
  - 例外として据え置き: `SettingsView` の接続テスト、画像アップロード（オフライン恒久対象外）、ShareExtension（直POSTのまま）、レガシー `ContentView`。

## 0.36.0 - 2026-07-02

### New Features

- **同期API（iOS オフライン同期 Phase 2）**: 差分プルとオフライン操作適用の2エンドポイントを追加した。実装は `packages/core/src/syncService.ts`（`SyncService`）で、mutation は `MemoService` を経由するため activity log は通常どおり記録される。
  - `GET /api/sync/changes?since=<serverSeq>&limit=`: issues / comments / labels / issue_labels の変更を serverSeq 昇順で返す差分フィード。論理削除行（`isDeleted=true`）も含めて返すためクライアントが削除を検知できる。ハード削除される labels / issue_labels は `op:'delete'` のトンボストーンとして届く。`hasMore` によるカーソルページング付き。
  - `POST /api/sync/push`: クライアントの保留操作（memo / comment の create / update / delete）を FIFO で適用する。op ごとに個別トランザクション（部分成功）、クライアント採番の `opId` で冪等（再送は記録済み結果を `alreadyApplied` として返す）。
  - 競合解決: `updatedAt` は等値比較のみ（クロックスキュー・精度差対策）。レコード単位 LWW、ただしメモ本文の同時編集はサーバー版を温存しクライアント版を「Conflicted copy」メモとして保存（データ消失ゼロ）。edit-beats-delete を双方向で適用（削除済み行への編集は復活、編集済み行への stale な削除はスキップ）。
  - オフライン作成メモは `payload.createdAt` で執筆時刻を保持したままサーバーに登録される。
  - iOS 用 Swift ミラー `ios/MemeGTD/Shared/SyncModels.swift` を追加（Phase 5 の SyncEngine が使用予定。現時点では未使用）。

### Tests

- 同期APIの統合テストを `packages/api/test/integration/sync.test.ts` に追加（19件）: 差分フィードのカーソル/limit/hasMore/削除行包含/トンボストーン、push の4ステータス（applied / alreadyApplied / conflictCopied / skipped）、冪等再送、コメントの issueUuid 解決と FIFO、edit-beats-delete 両方向、ブックマークのみの LWW、activity log 記録。

## 0.35.0 - 2026-07-02

### New Features

- **iOS オフライン同期の基盤（Phase 1 / サーバー DB）**: 差分同期に必要な識別子・順序・削除記録・冪等性の土台を migration 014 で導入した。既存 API のレスポンス形は不変（クライアントへの影響なし）。
  - `issues` / `comments` に `uuid` 列を追加（同期用の恒久 ID）。新規行はリポジトリが UUIDv7 を採番し、リポジトリを経由しない INSERT にはトリガが UUIDv4 をフォールバック付与。既存行はマイグレーション内でバックフィル。
  - `issues` / `comments` / `labels` / `issue_labels` に `server_seq` 列を追加。`sync_sequence`（シングルトンカウンタ）から全書き込みにグローバル単調連番を SQLite トリガで打刻する。CLI は HTTP を通らず core→db 直書きのため、全書き込み経路をカバーできる層がトリガのみであることが採用理由。既存行には重複しない連番をバックフィルし、初回差分取得（`since=0`）で全行が返せる状態にした。
  - `sync_tombstones` を追加。ハード削除される `labels` / `issue_labels` の削除を記録する（CASCADE 削除でも発火することを検証済み）。論理削除の issues / comments は `is_deleted` 行自体がトンボストーンを兼ねるため対象外。
  - `sync_applied_ops` を追加。Phase 2 で実装する `POST /api/sync/push` の冪等性台帳（クライアント採番の `op_id` が主キー）。
  - `packages/shared` に `uuidv7()` ユーティリティと、`IssueBase` / `Comment` / `Label` への `uuid` / `serverSeq` フィールドを追加。CLI の `--json` 出力にはこれらのフィールドが追加で現れる（後方互換の追加変更）。

### Tests

- migration 014 の適用、CLI / API 両経路での server_seq 打刻、uuid の一意性とトリガフォールバック、ラベル削除（直接 / CASCADE）のトンボストーン生成、既存 FTS・activity_log トリガの無破壊、既存データへのバックフィルを検証するテストを `packages/db/test/syncSupport.test.ts` に追加。

## 0.34.0 - 2026-06-29

### New Features

- **インタラクティブな Markdown チェックボックス**: Task の本文・Task のコメント内に書いた `- [ ]` / `- [x]` を、Edit モードに入らず表示画面のままトグルできるようにした。GitHub の task list と同じ操作感。
  - **Web**: チェックボックスをクリックすると即時 `PATCH /api/tasks/{id}` または `PUT /api/tasks/{taskId}/comments/{commentId}` で保存。連続トグルは promise chain で直列化し、失敗時は楽観 UI をロールバックする。さらに各 todo の左に grip handle (常時表示・低彩度) があり、ドラッグ＆ドロップで順序を入れ替え可能。ネストした子項目は親と一緒に移動し、異なる親をまたぐ移動は弾いて警告を表示する（`@dnd-kit/sortable` ベース）。
  - **iOS**: SwiftUI の SF Symbol（`square` / `checkmark.square.fill`）として描画し、タップで即トグル + Haptic + PATCH。並べ替えは Web のみのスコープのため iOS では非対応。
  - **対象範囲は Task のみ**: Memo の本文・コメント・Article の本文では従来通り静的表示。スコープ外ではトグル UI も出ない。
  - コードブロック・blockquote 内の `- [ ]` はインデックス対象外（誤って触らない）。書き換えは行範囲ベースの 1 文字置換で、原文の整形を壊さない。
  - **インタラクティブ操作（トグル + 並べ替え）は activity log を積まない**: `core` の `isInteractiveTodoChange` が old/new bodyMd を比較し、変更が「`[ ]` ↔ `[x]` トグル」または「task list item の並べ替え（ネスト子も含む）」だけなら `task.updated` / `memo.updated` / `comment.updated` のログを抑止する。timeline が toggle/reorder の度に膨らまない。
  - **`task.updated` の title 誤計上を修正**: Web は toggle 時に現タイトルを丸ごと PATCH に乗せるため、サーバーが `input.title !== undefined` だけを見て log を作る挙動だと毎回 task.updated が積まれていた。サーバー側で `input.title !== beforeTask.title` の実差分チェックを追加し、変更がない場合は title diff も body diff も発行しない。

## 0.33.0 - 2026-06-29

### New Features

- **GitHub 風 `#id` 自動リンク**: メモ・タスク・記事の本文／コメントを保存すると、文章中の `#123` のような表記が `[#123](/<type>/123)` という Markdown リンクに書き換えられ、同時に参照先と `relates` 型の link が作成される。
  - 対象は `issues` テーブル（memo / task / article）。番号空間が共通なので `#id` 一つで一意に解決される。`projects` は別テーブルのため対象外。
  - 検出は core 層（`rewriteIssueMentions`）に集約。CLI / REST API / Share Extension いずれの保存パスからも同じ処理が走る。
  - コードブロック・インラインコード・既存 Markdown リンク内・`\#id`（エスケープ）・存在しない id・自己参照は変換対象外。同じ `#id` を複数回書いても link は 1 本にデデュープ。
  - 本文編集で `#id` を削除しても link は残る（GitHub と同じ。手動 link と自動 link を区別できないため）。不要なら従来通り LinkSection の × で個別削除可能。
  - Web: `react-markdown` の `a` レンダラが内部 URL を React Router `Link` に分岐させ、SPA 遷移する。
  - iOS: `MarkdownBody.onIssueTap` クロージャと `OpenURLAction` で内部 URL を `navigateToIssue` 経由の画面遷移にインターセプトする。

## 0.32.1 - 2026-06-23

### Bug Fixes

- **iOS Memo Loading Indicator Stuck**: `loadMemos` / `loadAllMemos` left `isLoading` at `true` when cancelled, on the assumption that a replacement reload task would take over the spinner. Cancellations from outside that path (e.g. SwiftUI tearing down the `.task` when the `ScrollView` `.id` flips, or any other view-driven `.task` cancel) had no replacement, so the "Loading memos…" overlay could remain on screen indefinitely. Both methods now clear `isLoading` via `defer` so the spinner is always released.

## 0.32.0 - 2026-06-18

### New Features

- **`GET /api/memos` accepts `order=asc|desc`**: Lets clients fetch memos in ascending creation order. Default remains `desc` (newest first) so existing consumers are unaffected.

### Behavior Changes

- **iOS Memo Schedule Filter**: When a schedule (created-date range) filter is active, the memo timeline now fetches the range in ascending order (oldest first) and loads the full filtered range. The oldest entry is the natural top of the list — no programmatic scrolling, so wide ranges open instantly instead of waiting for an animated scroll through hundreds of cells. Pull-to-refresh while the filter is active reloads the full range. Loading the whole range trades a short delay for completeness.

### Reliability

- **iOS Memo Reload Race Fix**: Filter changes while a full-range load is in flight now cancel the prior load to keep the timeline consistent. When the server reports a higher `total` than it actually returns, the list now settles `hasMore` to false so "No older memos" appears correctly.

## 0.31.0 - 2026-06-13

### New Features

- **Production DB safety guards** (Issue #48 follow-up):
  - `MGTD_ENV=test` now refuses to run when the resolved DB path is inside the production data directory (`~/.local/share/mgtd/`). `pnpm mgtd:test` and `pnpm server:dev` set it automatically.
  - `DB_PATH` is now honored even when the config file is missing (previously this silently fell back to the production database).
- **Database backup**:
  - New `mgtd db backup` command using SQLite's online backup API (WAL-safe, generation-managed pruning via `--keep`, `--list`, `--output`).
  - The API server now takes automatic periodic backups (`MGTD_BACKUP_ENABLED` / `MGTD_BACKUP_INTERVAL_HOURS` / `MGTD_BACKUP_KEEP` / `MGTD_BACKUP_DIR`).
  - `mgtd db migrate` pre-migration backups now use the online backup API instead of a plain file copy (which missed uncheckpointed WAL content) and are stored in `<db dir>/backups`.
- **Health check**: New `GET /api/health` endpoint reporting server version, uptime, and database connectivity (503 when the database is unreachable).
- **Log file output**: Optional `MGTD_LOG_FILE` writes JSON logs to a file with daily rotation (7 generations kept) in addition to stdout.
- **Process management**: systemd user unit template at `deploy/systemd/mgtd-api.service`; operational runbook in `docs/operations.md`.

### Behavior Changes

- `mgtd init --force` on an existing database now requires `--yes` in non-interactive mode (scripts, CI, AI agents) and shows a confirmation prompt on a TTY. Non-interactive overwrites without `--yes` exit with status 1.

## 0.30.0 - 2026-04-24

### New Features

- **Memo-to-Task Promotion (Web + iOS + CLI + API)**: Promote an existing memo to a task with all its context preserved
  - New `GET /api/memos/{id}/promote-preview` endpoint returns the task body that would be produced by promotion (memo body with comments inlined under a `## コメント` section). Web UI, iOS, and the `mgtd memo promote` CLI all use this single server-owned formatter to pre-fill the promotion editor.
  - `POST /api/memos/{id}/promote` now accepts optional `bodyMd`, `taskKind`, `scheduledStart`, `scheduledEnd`, `isAllDay`, and the full `TaskStatus` enum (including `done` and `canceled`). When `bodyMd` is omitted, the server builds the body via the same formatter as the preview; when supplied, the caller's body is used verbatim.
  - Promotion automatically carries over memo labels, project memberships, and outgoing/incoming links to the new task.
  - iOS "Promote to Task" action in the memo detail bottom sheet is a single atomic POST (no more two-step POST+PATCH).

## 0.29.0 - 2026-04-03

### New Features

- **Date Range Filtering**: Filter memos and tasks by date range across Web, iOS, and API
  - 8 presets: Today, Yesterday, This/Last Week, This/Last Month, This/Last Year
  - Custom range with wheel picker (iOS) and date inputs (Web)
  - New `createdFrom`/`createdTo` query parameters for memo API
  - URL-persisted filters for bookmarkable/shareable filtered views

## 0.27.1 - 2026-04-01

### Improvements

- **Web UI Status Filter**: Revert status filter from dropdown back to horizontal buttons for better usability (TasksList and ListView)

## 0.27.0 - 2026-03-23

### New Features

- **Semantic Search**: Vector-based search using Ollama embeddings (cosine similarity KNN)
  - New `issue_embeddings` table for storing vector embeddings as BLOBs
  - `GET /api/search/semantic` endpoint for semantic search
  - `mgtd embedding sync` CLI command for batch embedding generation
  - Support for `qwen3-embedding:4b` model (2560 dimensions, Japanese-capable)
  - SHA-256 content hash for staleness detection
  - Batch processing (50 items per request)

## 0.26.0 - 2026-03-05

### Improvements

- **iOS Toolbar Search**: Move search from bottom bar to navigation toolbar with animated expand/collapse (GitHub iOS style)
- **iOS MemoDetail**: Move info button from bottom bar to toolbar as ellipsis icon, making FloatingComposer full-width
- **iOS Input Areas**: ComposePill and FAB button now use full width without competing with search controls
- **AutoFocusTextField**: New UIViewRepresentable component for reliable keyboard focus in toolbar context

## 0.21.0 - 2026-02-28

### New Features

- **iOS Liquid Glass**: Replace opaque PillSurface with `.glassEffect(.regular)` for iOS 26 Liquid Glass appearance on all floating UI elements
- **iOS Depth Effects**: Replace ZStack bottom bar layout with `.safeAreaBar` + `.scrollEdgeEffectStyle(.soft)` for progressive scroll blur in MemoListView and MemoDetailView
- **iOS Side Menu Redesign**: Cream background with dedicated menu colors and content opacity fade

### Documentation

- Add Design System section to `ios/README.md` documenting PillSurface, safeAreaBar pattern, and side menu design

## 0.20.2 - 2026-02-14

### Bug Fixes

- **Mobile Memo Composer**: Adjusted mobile composer spacing/alignment and corrected send icon orientation.

## 0.20.1 - 2026-02-07

### Bug Fixes

- **Markdown Textarea**: Auto-grow textarea based on content, fixing mobile/PWA where resize handle is unavailable. Manual resize on PC is preserved. Write/Preview tab switch restores correct height.

## 0.20.0 - 2026-01-20

### New Features

- **Task Kind**: Distinguish between events (time-fixed appointments) and actions (tasks to do).
  - **Database**: New `task_kind` column with values `event` or `action` (default: `action`)
  - **Calendar Visual Distinction**:
    - Event: Green border only (hollow style)
    - Action: Left green border + light green background + checkbox (○/●)
  - **Web UI**: Kind toggle buttons in TaskForm and Schedule section
  - **CLI**: New `--kind` option for `task create` and `task edit` commands
  - **Migration**: Existing tasks with `mtg` label automatically set to `event`

## 0.19.1 - 2025-12-22

### Bug Fixes

- **Search Console**: Fixed critical issues with search functionality.
  - Resolved a race condition where search input was ignored/cleared immediately.
  - Fixed filtering logic to correctly search across all statuses (e.g. Inbox) when a label or search term is present, instead of being restricted to "Next" tasks by default.
  - Removed strict blocking on validation errors to allow forced search submission.

## 0.18.0 - 2025-12-11

### New Features

- **Activity Log (Event Sourcing)**: Track all user actions as immutable event log.
  - **Database**: New `activity_log` table with append-only design
    - Generated columns for efficient filtering (`issue_id`, `project_id`, `label_id`)
    - SQLite triggers enforce immutability (UPDATE/DELETE blocked)
  - **Event Types**: 20+ event types covering all entities
    - Task: `task.created`, `task.updated`, `task.status_changed`, `task.deleted`, `task.bookmarked`
    - Memo: `memo.created`, `memo.updated`, `memo.promoted`, `memo.deleted`, `memo.bookmarked`
    - Project: `project.created`, `project.updated`, `project.deleted`, `project.item_added`, `project.item_removed`
    - Label: `label.created`, `label.deleted`, `label.assigned`, `label.removed`
    - Link: `link.created`, `link.deleted`
    - Comment: `comment.created`, `comment.updated`, `comment.deleted`
  - **Diff Logging**: Update events capture `{ old, new }` values for change tracking
  - **Full Text Storage**: Complete body text stored (no truncation)
  - **Snapshotting**: Related entity names captured at event time
  - **API**: New `GET /api/activity-log` endpoint with filtering
    - Filter by: `issueId`, `projectId`, `labelId`, `eventType`, `sourceType`
    - Date range: `from`, `to`
    - Pagination: `limit`, `offset`, `order`
  - **Core Integration**: ActivityLogger integrated into all services
    - MemoService, TaskService, ProjectService, LabelService, LinkService
    - Transaction boundaries ensure consistency

## 0.17.0 - 2025-12-07

### New Features

- **Calendar Datetime Separation**: Separate scheduled (planned) times from actual (executed) times.
  - **Database Migration**: New fields in `issues` table:
    - `scheduled_start`, `scheduled_end` (ISO 8601 datetime): Planned schedule
    - `is_all_day` (boolean): All-day event flag
    - `actual_start`, `actual_end` (ISO 8601 datetime): Actual execution times
    - `notify_before_minutes` (integer): Future notification support
  - **Auto-migration**: Existing `scheduled_on`/`start_time` data automatically migrated
  - **Legacy Support**: Old fields kept for backward compatibility but deprecated
  - **CLI**: New scheduling options for `task create` and `task edit`
    - `--scheduled-start`, `--scheduled-end`: Set planned times (ISO 8601)
    - `--actual-start`, `--actual-end`: Record execution times
    - `--all-day`, `--no-all-day`: Toggle all-day event
  - **Web UI**:
    - TaskForm and ScheduleSection updated for new datetime fields
    - Calendar displays scheduled time with fallback to actual time
    - Completed tasks shown at their scheduled position
  - **Calendar Display Rules**:
    - Priority: scheduled_start > actual_start
    - Fallback: If no scheduled_end, use actual_end
    - All-day events displayed as date range without time

- **Safe Database Migration Command**: `mgtd db migrate` for applying migrations without data loss.
  - Automatic timestamped backup before migration
  - Dry-run mode with `--dry-run`
  - JSON output for scripting with `--json`
  - Skip backup with `--no-backup`
  - Idempotent: already applied migrations are skipped

### Bug Fixes

- **iOS Safari datetime input**: Fixed current time auto-fill issue with `autoComplete="off"` and unique input names

## 0.16.0 - 2025-12-06

### New Features

- **Image Attachments**: Upload and attach images to memos, tasks, and projects.
  - **Storage**: Images stored in flat structure at `~/.mgtd/attachments/{uuid}.{ext}` (PNG, JPEG, GIF, WebP supported, max 10MB)
  - **Web UI**: Paste images (Cmd+V) or drag & drop directly onto any textarea
    - Supported in MemoForm, TaskForm, ProjectForm, EditableContent, CommentSection
    - Visual feedback during drag and upload progress indicator
  - **API**: New attachment endpoints
    - `POST /api/attachments`: Upload image file
    - `GET /api/attachments/:filename`: Download image file
  - **CLI**: Absolute paths in markdown output for Claude Code compatibility

## 0.15.0 - 2025-11-29

### New Features

- **Task Demote to Memo**: Copy a task's content to create a new memo while keeping the original task unchanged.
  - **Database**: Added `demoteTask` function that creates a memo from task content (title, body, comments).
    - Auto-generates memo body with title as heading and comments in chronological order
    - Creates `derived_from` link from new memo to original task
    - Inherits labels, projects, and existing links from the original task
  - **CLI**: New `mgtd task demote` command with editor support.
    - `mgtd task demote <id>`: Opens editor with auto-generated content
    - `mgtd task demote <id> --no-editor`: Skip editor, use auto-generated content
    - `mgtd task demote <id> --body "content"`: Provide custom body
    - `mgtd task demote <id> --body-file notes.md`: Load body from file
    - `mgtd task demote <id> --label doc`: Override labels
  - **Web UI**: Added "Archive to Memo" button to TaskDetail page.
    - Navigate to editing screen before saving (like Promote to Task pattern)
    - Inherit labels, projects, and links with option to remove before saving
  - **API**: New `POST /api/tasks/:id/demote` endpoint.
    - Optional `bodyMd` and `labels` parameters
    - Returns original task and new memo ID
    - Automatically copies all existing links to the new memo

### Bug Fixes

- **API**: Added missing `endDate` parameter to `CreateTaskRequestSchema`.
- **Tests**: Fixed incorrect default status assertion in task creation test (expected `inbox`, not `open`).

## 0.14.0 - 2025-11-24

### New Features

- **Project Status and Schedule Management**: Complete project lifecycle tracking with status and date management.
  - **Database**: Added `status`, `start_date`, `end_date` columns to `projects` table.
    - Status options: `planned`, `active`, `paused`, `done`, `canceled`
    - Date validation triggers ensure `start_date <= end_date`
  - **CLI**: Enhanced project commands with status and schedule support.
    - `mgtd project create --status active --start-date 2025-01-01 --end-date 2025-12-31`
    - `mgtd project update <id> --status done`: New command for updating projects
    - `mgtd project list --status active`: Filter projects by status
    - `mgtd project view`: Display status and schedule information
  - **Web UI**:
    - Status selector in ProjectDetail header with custom dropdown styling
    - ProjectScheduleSection component matching TaskDetail UX pattern
    - ProjectsList status filter (defaults to 'active')
    - Removed bookmark filter from projects (not applicable to projects)
    - Shared StatusSelector component for consistent UI across Project/Task forms
  - **API**:
    - Updated project schemas with Zod validation for status and dates
    - PATCH `/api/projects/:id` supports status and schedule updates
    - OpenAPI specification updated with new fields

### Improvements

- **UI Consistency**: Created shared StatusSelector component used across ProjectDetail, TaskDetail, and forms
- **Better UX**: Status dropdown icon properly positioned with `pr-2` spacing
- **Code Quality**: Eliminated duplicate status selector implementations

## 0.13.0 - 2025-11-20

### New Features

- **Task Scheduling Enhancement**: Support for start time, end time, and duration.
  - **Database**: Added `start_time`, `end_time`, `duration` columns to `issues` table.
  - **CLI**: Added `--start`, `--end`, `--duration` flags to `task create` and `task edit`.
    - Auto-calculation of end time based on start time and duration.
    - `task view` displays formatted schedule (e.g., "2025-11-20 10:00 - 11:00 (60 min)").
  - **Web UI**:
    - `ScheduleSection` now supports time and duration inputs.
    - Visual display of full schedule details.
  - **API**:
    - Updated `Task` schema to include time fields.
    - Auto-calculation logic implemented in backend.

## 0.12.0 - 2025-11-19

### New Features

- **Inbox and Someday Task Statuses (#81)**: Complete GTD workflow support with two new task statuses
  - **New Statuses**:
    - `inbox`: For newly captured, unprocessed tasks (GTD capture phase)
    - `someday`: For deferred, non-actionable ideas (GTD someday/maybe list)
  - **CLI Enhancements**:
    - `mgtd task create --status inbox`: Create tasks in inbox for later triage
    - `mgtd task edit <id> --status someday`: Defer tasks to someday list
    - `mgtd task list --status inbox`: Filter by inbox or someday status
    - All 8 statuses now available: inbox, open, next, waiting, scheduled, someday, done, canceled
  - **Web UI**:
    - Status dropdown includes Inbox and Someday options in task edit/create forms
    - Status filter bar includes Inbox and Someday filter buttons
    - Project kanban view includes Inbox and Someday columns
    - Task list status labels include Inbox and Someday
    - Search input supports status:inbox and status:someday queries
    - URL filtering: `/tasks?status=inbox` and `/tasks?status=someday`
    - Memo promotion now defaults to status='inbox' (was 'open')
    - All validation functions updated to accept inbox/someday
  - **API**:
    - All endpoints accept inbox/someday: POST/PUT/GET `/api/tasks`
    - OpenAPI specification updated with new status values
    - Backward compatible: Existing 'open' tasks preserved unchanged
  - **GTD Workflow Order**: inbox → open → next → waiting → scheduled → someday → done → canceled
  - **User Benefits**:
    - Separate task capture from processing (inbox)
    - Park future ideas without cluttering active lists (someday)
    - Full GTD workflow compliance
    - No automatic migration (existing data unchanged)

---

## 0.11.0 - 2025-11-11

### New Features

- **Keyboard Shortcuts for Save and Comment Actions (#78)**: Add Cmd/Ctrl+Enter shortcuts for improved productivity
  - **Web UI Enhancements**:
    - Cmd+Enter (macOS) / Ctrl+Enter (Windows/Linux) keyboard shortcuts for all Save and Comment buttons
    - Works across all forms: TaskForm, MemoForm, ProjectForm, EditableContent, CommentSection
    - OS-aware tooltips showing correct shortcut (⌘+Enter or Ctrl+Enter)
    - `aria-keyshortcuts` attributes for screen reader accessibility
    - Prevents duplicate submissions during form submission
    - Respects existing form validation
  - **Core Infrastructure**:
    - Reusable `keyboard.ts` utilities for OS detection and shortcut handling
    - `useKeyboardShortcut` custom React hook for DRY implementation
    - Comprehensive test coverage (20 tests, all passing)
  - **User Benefits**:
    - Keyboard-focused workflow without mouse interaction
    - Faster task, memo, and project creation
    - Quick comment submission
    - Improved productivity for power users

### Bug Fixes

- Fixed KanbanView TypeError when navigating to newly created projects (undefined `project.items`)

### Documentation

- Added comprehensive feature specification in `specs/026-webui-save-comment/`
- Updated developer quickstart guide with keyboard shortcut implementation patterns

### Breaking Changes

None. All changes are backward compatible and additive only.

---

## 0.10.0 - 2025-11-04

### New Features

- **Label and Status Search (#71)**: Unified search and filtering across all interfaces with GitHub-style syntax
  - **Web UI**:
    - GitHub-style search input component with `label:value` and `status:value` syntax
    - Enter key submission for explicit search execution
    - Real-time syntax validation with helpful hints
    - Support for comma-separated labels with OR logic (`label:bug,enhancement`)
    - React Icons integration (IoSearch, IoClose)
    - Absolute positioning for hints to prevent layout shifts
    - Warning when using status filters on memos
    - Horizontal layout matching GitHub's design
    - English-only UI text
  - **CLI Commands**:
    - `mgtd task list --label bug,enhancement --status open` - Filter tasks by multiple labels and status
    - `mgtd memo list --label idea,meeting-notes` - Filter memos by multiple labels
    - Comma-separated labels for OR logic
    - Full backward compatibility
  - **API Endpoints**:
    - `GET /api/tasks?label=bug,enhancement&status=open` - Query parameter filtering for tasks
    - `GET /api/memos?label=idea,meeting-notes` - Query parameter filtering for memos
    - Comma-separated label parameters
    - Query parameter validation
  - **Database Layer**:
    - Multi-label filtering with OR logic using SQL `IN` clauses
    - Case-insensitive label matching
    - Efficient query optimization

### Documentation

- Added comprehensive filtering documentation:
  - `docs/cli-commands.md` - CLI filtering reference with examples
  - `docs/api-filtering.md` - API filtering guide with integration examples (Python, JavaScript, Shell)
  - `README.md` - Search and filtering section covering all interfaces
  - Feature specification in `specs/024-tasks-memos-label/`

### Bug Fixes

- Fixed infinite loop in TasksList component by using primitive dependency in useEffect
- Changed from auto-search to explicit Enter key submission to prevent focus loss
- Fixed layout shifts when validation hints appear by using absolute positioning

### Breaking Changes

None. All changes are backward compatible.

## 0.9.0 - 2025-10-25

### New Features

- **Project Management System (#19)**: Complete project management with CLI commands and API endpoints
  - **CLI Commands**:
    - `mgtd project create <name>` - Create projects with board or table views
    - `mgtd project list` - List all projects
    - `mgtd project view <id>` - View project details with items ordered by position
    - `mgtd project add <project-id> <issue-id>` - Add tasks/memos to projects
    - `mgtd project remove <project-id> <issue-id>` - Remove items from projects (with confirmation)
    - `mgtd project move <project-id> <issue-id>` - Reorder items with fractional positioning
    - `mgtd project delete <id>` - Delete projects (with confirmation)
  - **API Endpoints**:
    - `POST /api/projects` - Create project (201/409)
    - `GET /api/projects` - List all projects (200)
    - `GET /api/projects/:id` - Get project with items (200/404)
    - `POST /api/projects/:id/items` - Add item to project (201/404/409)
    - `PATCH /api/projects/:id/items/:issueId` - Update item position/column (200/404)
    - `DELETE /api/projects/:id/items/:issueId` - Remove item from project (204/404)
    - `DELETE /api/projects/:id` - Delete project (204/404)
  - **Features**:
    - Board view with customizable columns (default: To Do, In Progress, Done)
    - Table view for simple list organization
    - Fractional positioning for flexible item ordering (1.0, 1.5, 2.0, etc.)
    - Cascade deletion: deleting projects removes items but preserves issues
    - Interactive confirmation prompts with TTY detection
    - `--yes` flag for non-interactive mode (CI/CD friendly)
    - Full JSON output support for all CLI commands
    - Comprehensive error handling (duplicate names, not found, etc.)
    - OpenAPI 3.0 documentation in Swagger UI

### Database

- **Migration 002**: Added `view_meta` column to `projects` table
  - Stores JSON configuration for board/table views
  - Auto-applied on first command execution via `ensureDatabase()`

### API Changes

- Added "Projects" tag to OpenAPI documentation
- All project endpoints follow existing error response patterns

## 0.8.0 - 2025-10-24

### New Features

- **Link Management Web Interface (#43)**: Added complete link management UI to Web application
  - **View existing links (US1)**: Display all links for tasks and memos inline with collapsible section
    - Shows link type with icons (parent, child, related, derived from)
    - Displays direction indicators (outgoing/incoming)
    - Renders target issue titles as clickable links
    - Handles deleted issues with grayed-out styling
    - Auto-expand/collapse based on link count
    - Loading states and error handling with retry button
  - **Create new links (US2)**: Inline form for creating links without modal dialogs
    - Multi-step flow: Select link type → Enter target issue ID
    - Four link types: parent, child, relates, derived_from
    - Client-side validation (numeric ID, no self-reference)
    - API error handling with inline error messages
    - Disabled state during submission with loading indicator
  - **Delete links (US3)**: Inline confirmation for link deletion
    - Click [×] button to show confirmation prompt
    - Inline "Delete this link? [Confirm] [Cancel]" prompt
    - Loading state during deletion
    - Auto-refresh link list after deletion
    - Updates link count in section header
  - **Edge case handling**:
    - Deleted target issues displayed in gray without navigation link
    - Long titles truncated at 100 characters with hover tooltip
    - Empty states with appropriate messaging
    - Concurrent operation handling with disabled states

### Implementation Details

- **New Components** (packages/web/src/components/):
  - `LinkSection.tsx`: Main container for link management
  - `LinkItem.tsx`: Individual link display with delete functionality
  - `AddLinkInline.tsx`: Multi-step inline form for link creation
- **New Types** (packages/web/src/types/links.ts):
  - `LinkDisplayItem`: Link data with target issue info and direction
  - `LinkCreationState`: Form state management for creation flow
  - `LinkType`, `Direction`: Type definitions for link types and directions
- **New Utilities** (packages/web/src/utils/linkIcons.tsx):
  - `getLinkIcon()`: SVG icon components for each link type and direction
  - `getLinkLabel()`: Human-readable labels for link types
  - `getDirectionArrow()`: Direction indicator arrows
- **Integration** (packages/web/src/components/ItemDetail.tsx):
  - Added `LinkSection` between Labels and Body sections
  - Self-contained component following CommentSection pattern

### User Experience

- **GitHub-inspired UX**: Follows GitHub's sub-issues pattern with inline interactions
- **No modals**: All operations (create, delete) use inline forms and confirmations
- **Consistent styling**: Matches existing Web UI design with TailwindCSS
- **Mobile responsive**: Responsive flex layouts for all screen sizes
- **Performance**: Optimized with React hooks and minimal re-renders

### API Requirements

- Requires API server with link management endpoints (added in v0.6.0)
- Uses `/api/issues/:id/links` with target issue information (v0.7.0)
- Compatible with link type filtering and validation (v0.7.0)

## 0.7.0 - 2025-10-22

### New Features

- **Link Validation Enhancements (FR-013, FR-014)**: Enhanced link creation with hierarchy integrity validations
  - **Circular hierarchy detection (FR-013)**: Prevents creating cycles in parent-child relationships
    - Blocks circular links like A→B→C→A that would corrupt task hierarchies
    - Uses Recursive CTE to traverse ancestor chains up to 10 levels deep
    - Only applies to `parent` and `child` link types; `relates` and `derived_from` can still form cycles
    - Error message: "Circular relationship detected: Creating this link would form a cycle in the parent-child hierarchy"
  - **Inverse duplicate prevention (FR-014)**: Prevents bidirectional parent-child relationships
    - Blocks inverse links like A parent of B + B parent of A
    - Provides more specific error for 2-node cycles than circular detection
    - Only applies to `parent` and `child` link types; `relates` links remain bidirectional by nature
    - Error message: "Cannot create inverse parent-child link: Issue #X is already a Y of Issue #Z"
  - **Validation order**: Self-ref → Source exists → Target exists → Duplicate → Inverse (V5) → Circular (V6)

- **API Feature Parity: Link Type Filtering**: Added `?type=` query parameter to `GET /api/issues/:id/links`
  - Filter links by type: `?type=parent`, `?type=child`, `?type=relates`, `?type=derived_from`
  - Returns 400 error for invalid type values (validated by Zod schema)
  - Achieves full feature parity with CLI `mgtd link list --type` command
  - Example: `GET /api/issues/5/links?type=parent` returns only parent links

- **API Enhancement: Target Issue Information**: Enhanced `GET /api/issues/:id/links` to include target issue details
  - Response now includes `targetIssue` object with `id`, `type`, and `title` fields
  - Eliminates need for additional API calls to fetch target issue information
  - Uses optimized single SQL query to fetch all target issues (avoids N+1 problem)
  - For tasks: title is taken from the task's title field
  - For memos: title is taken from first 100 characters of body_md
  - Enables Web UI to display linked issues with titles without separate API calls

### Implementation Details

- **Database Layer** (packages/db/src/linkRepository.ts):
  - Added `findInverseParentChildLink()`: Detects inverse parent-child relationships
  - Added `hasAncestor()`: Uses Recursive CTE to detect circular hierarchies with depth limit
  - Exported new validation functions from index.ts

- **Service Layer** (packages/core/src/linkService.ts):
  - Enhanced `create()` method with two new validations (V5, V6)
  - Validation runs only for hierarchical types (`parent`, `child`)
  - Non-hierarchical types (`relates`, `derived_from`) skip new validations

- **API Layer** (packages/api):
  - Added `ListLinksQuerySchema` for type filtering
  - Updated `listLinksHandler` to accept and apply query filters
  - Updated route schema with querystring validation and 400 error case
  - Enhanced `LinkWithDirectionSchema` to include `targetIssue` object
  - Modified `listLinksHandler` to fetch target issue information in single SQL query
  - SQL query uses `COALESCE(title, SUBSTR(body_md, 1, 100))` to handle both tasks and memos

### Tests

- **Database Layer**: 47 tests passing (added 3 hasAncestor unit tests)
- **Core Layer**: 33 tests passing (added 8 validation tests)
- **CLI Layer**: 7 tests passing
- **API Layer**: 107 tests passing (added 5 type filtering tests, 1 targetIssue test)
- **Total**: 194 tests passing ✅

### Performance

- Circular detection adds ~20-50ms per parent/child link creation (Recursive CTE query)
- Inverse duplicate check adds <5ms per parent/child link creation (direct SQL query)
- Non-hierarchical links (`relates`, `derived_from`) have no performance impact

### Breaking Changes

None. All enhancements are backward compatible:
- Existing links are grandfathered (not retroactively validated)
- New validations only apply to newly created parent/child links
- API query parameter is optional (defaults to no filtering)

## 0.6.0 - 2025-10-21

### New Features

- **Comment count in list endpoints**: Added `commentCount` field to GET /api/memos and GET /api/tasks responses
  - List endpoints now include the number of non-deleted comments for each memo/task
  - Individual endpoints (GET /api/memos/:id) do not include commentCount as comments are fetched separately
  - Implemented using efficient SQL subquery aggregation to avoid N+1 queries
  - Database layer: Updated `listMemos()` and `listTasks()` to calculate commentCount
  - API layer: Created separate schemas (`MemoListItemSchema`, `TaskListItemSchema`) for list responses
  - All tests passing (DB: 44, Core: 25, API: 101)

## 0.5.0 - 2025-10-18

### New Features

- **リンクコマンドの実装**: タスク・メモ間の関係性を管理する `mgtd link` コマンドを追加しました。
  - `mgtd link add --type <type> --source <id> --target <id>`: issue間のリンクを作成
    - 4つのリンクタイプをサポート: `parent` (親子階層), `child` (逆方向), `relates` (関連性), `derived_from` (派生)
    - バリデーション: 自己参照チェック、重複チェック、ID存在確認
    - `--json` フラグで作成されたリンク情報をJSON形式で出力
  - `mgtd link list <issue-id>`: 指定issueのリンク一覧を表示
    - 双方向検索（sourceとtargetの両方から検索）
    - 方向矢印付き表示（`→` outgoing, `←` incoming）
    - `--type <type>` フラグで特定タイプのみフィルタ
    - `--json` フラグで `direction` フィールド付きJSON配列を出力
  - `mgtd link remove <link-id>`: リンクをIDで削除
    - 対話的な確認プロンプト（リンク内容のプレビュー表示）
    - `--yes` フラグで確認プロンプトをスキップ
    - `--json` フラグで削除結果をJSON形式で出力

### Documentation

- README.md にlinkコマンドを追加
- docs/cli_requirement.md にlink add/list/remove の仕様を追加
- specs/008-https-github-com/ に詳細な設計ドキュメントを追加
  - spec.md: ユーザーストーリーと受け入れ基準
  - plan.md: 技術的実装計画
  - tasks.md: 25タスクの詳細な実装計画（23タスク完了）
  - quickstart.md: 手動テストシナリオ

### Tests

- Repository層テスト（packages/db/test/linkRepository.test.ts）: 14テスト
- Service層テスト（packages/core/test/linkService.test.ts）: 8テスト
- すべてのテストが合格 ✅

## 0.3.0 - 2025-10-15

### Breaking Changes

- **統合ラベル管理システム**: `memo label` および `task label` コマンドを廃止し、統合された `mgtd label` コマンドに置き換えました。
  - 削除されたコマンド: `memo label`, `memo label add`, `memo label set`, `memo label remove`, `task label`, `task label add`, `task label set`, `task label remove`
  - 新しいコマンド: `mgtd label list`, `mgtd label create`, `mgtd label set`, `mgtd label delete`
  - ラベルは memo と task の両方で共通して使用できるようになりました。

### New Features

- **`mgtd label list`**: データベース内の全ラベルを一覧表示します。
  - `--json` フラグで JSON 形式の出力をサポート
- **`mgtd label create <name>`**: 新しいラベルを作成します。
  - `--description` フラグでラベルの説明を追加可能
  - `--json` フラグで作成されたラベル情報を JSON 形式で出力
- **`mgtd label set <issue-id> <label-id>`**: memo または task にラベルを割り当てます。
  - issue-id は memo/task を自動判別
  - 冪等性を保証（重複割り当てでもエラーにならない）
  - `--json` フラグでラベル割り当て情報を JSON 形式で出力
- **`mgtd label delete <name>`**: ラベルを削除します。
  - CASCADE 削除により、関連する全ての issue からラベルが自動的に解除されます
  - `--json` フラグで削除結果を JSON 形式で出力

### Bug Fixes

- **`mgtd label list`**: ラベル ID を表示するように修正しました。
  - 以前は名前のみが表示されており、`mgtd label set` で必要な ID を確認できない問題がありました
  - 現在は `<id>\t<name>` の形式で表示されます（例: `1	bug`）

### Documentation

- README.md に統合ラベルコマンドを追加
- docs/cli_requirement.md のコマンドツリーを更新
- CLAUDE.md に「意味のある単位で小まめにコミットする」「ドキュメント（README.md、docs/）を更新する」の原則を追加

## 0.2.0 - 2025-10-14

### New Features

- **バージョン確認コマンドの追加**: CLIのバージョンを確認する機能を実装しました。
  - `mgtd --version` / `mgtd -v`: バージョン番号を表示
  - `mgtd version`: 詳細なバージョン情報を表示（Node.jsバージョン、プラットフォーム情報）
  - `mgtd version --json`: JSON形式で環境情報を出力

- **バージョン管理戦略のドキュメント化**: Fixed Versioning採用、SemVerルール、リリースプロセスを `docs/versioning.md` に記載しました。
  - README.mdから参照可能

### Tests

- バージョンコマンドの統合テスト（5テスト）を追加
- パフォーマンス検証：すべてのバージョンコマンドが100ms以内で完了

## 0.1.1 - 2025-10-14

### Breaking Changes

- **kebab-case フラグへの統一**: すべての memo コマンドのフラグを GitHub CLI 準拠の kebab-case に変更しました。
  - `--bodyFile` → `--body-file`
  - `--addLabel` → `--add-label`
  - `--removeLabel` → `--remove-label`
  - 旧 camelCase フラグを使用すると、適切なエラーメッセージと新しいフラグ名が表示されます。

- **`memo edit --set-label` の削除**: ラベルの完全置換は `memo label set` コマンドを使用してください。
  - `--setLabel` / `--set-label` を使用すると、移行ガイダンス付きのエラーメッセージが表示されます。

### New Features

- **エディタ起動の明示的制御**: `memo create`, `memo edit`, `memo comment add` に `--editor` / `--no-editor` フラグを追加しました。
  - `--editor`: body が指定されている場合でも強制的にエディタを起動します。
  - `--no-editor`: body が指定されていない場合でもエディタの起動を抑止します（エラーになります）。
  - 両フラグは相互排他的です。

### Tests

- kebab-case フラグの動作確認テスト（7テスト）を追加
- `--editor` / `--no-editor` フラグのテスト（13テスト）を追加
- `memo label set` コマンドの動作確認テスト（6テスト）を追加
- 全30テストが合格

## 0.1.0 - 2025-10-13

- 初期リリース: `mgtd init` / `mgtd memo` CLI を実装し、ローカル SQLite とメモ操作をサポート。
- CLI ヘルプを gh コマンド準拠のセクション構成に刷新し、スペース区切りのサブコマンドでも `--help` が動作するよう改善。
- `mgtd completion` コマンドと bash / zsh / fish 向けスクリプトを同梱し、コマンドから直接導入できるようにした。
- README とドキュメントを更新し、インストール手順・補完導入手順・テスト実行方法・パッケージ作成フローを明記。
- CLI の help / e2e テストを追加し、主要なコマンドと補完スクリプト生成を自動検証。
