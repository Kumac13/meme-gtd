---
name: ios-deploy
description: Build or install MemeGTD Debug, migrate to internal TestFlight, or manage automatic TestFlight delivery for iOS.
---

# iOS Deploy

通常の開発は Debug（Mëmo Dev）だけをデプロイする。「実機」の指定は実機のみ。指定がなければ実機とシミュレータを並行で進め、各対象のビルドが成功した時点でその対象にインストールする。

TestFlight は「初回の内部配信」「TestFlight への自動配信」を使う。日常版を削除したり、Profile・Release を日常利用端末に直接入れたりしない。

このファイルがデプロイ手順と設定値の正。`.codex` 側のスキルはこのファイルを参照する。

## Configuration

| Key | Value |
|-----|-------|
| Project dir | `ios/MemeGTD/` |
| Scheme | `MemeGTD` |
| Simulator | `iPhone 17` |
| Device ID | `711DF058-2471-5314-A487-F8682231A5F6` |
| Bundle ID | `name.kumac.MemeGTD.dev` |
| DerivedData | 実機 `build/Device`、シミュレータ `build/Simulator` |

作業ツリーごとに `ios/MemeGTD/build/` 配下で出力先を分け、並行ビルドの競合を防ぐ。ビルド/インストールが「パスが存在しない」系で失敗した場合のみ、以下で再取得して本表を更新する:

```bash
# DerivedData のビルド出力パス（ios/MemeGTD/ で実行）
xcodebuild -scheme MemeGTD -configuration Debug -derivedDataPath "$PWD/build/Device" -showBuildSettings 2>/dev/null | grep -E '\bBUILD_DIR ='

# 接続中デバイスのID一覧
xcrun devicectl list devices

# 利用可能なシミュレータ一覧
xcrun simctl list devices available | grep iPhone
```

## 実行環境

`open -a Xcode`、`xcodebuild`、`xcrun devicectl`、`xcrun simctl` は最初から Mac ホスト上で実行する。サンドボックス内からは Xcode の署名環境や CoreDevice にアクセスできない。

Codex では、既存の許可ルールが適用されると分かっているコマンドはそのまま実行する。それ以外は初回から対象のコマンドだけ `exec_command` の `sandbox_permissions: "require_escalated"` で実行する。各コードブロックの作業ディレクトリはツールの `workdir` で指定する。

## 実機

1. リポジトリルートで Xcode にプロジェクトを開かせる。

   ```bash
   open -a Xcode ios/MemeGTD/MemeGTD.xcodeproj
   ```

2. `ios/MemeGTD/` で、本体と Share Extension のプロファイルを自動更新できるようにしてビルドする。実機で Server を使う場合は [開発版の接続設定](../../../ios/README.md#開発版を試す) に従い、下の build にも `MEMEGTD_TEST_SERVER_URL` を指定する。

   ```bash
   set -o pipefail
   xcodebuild -scheme MemeGTD -configuration Debug -derivedDataPath "$PWD/build/Device" -destination 'platform=iOS,id=711DF058-2471-5314-A487-F8682231A5F6' -allowProvisioningUpdates build 2>&1 | rg 'error:|BUILD|FAILED'
   ```

   初回が `No Accounts` または `No profiles` なら、Xcode のプロジェクト読み込みを待ち、同じビルドを一度再試行する。画面で読み込み完了を確認できない場合は20秒待って再試行する。このCLIエラーだけでアカウントの状態を判断せず、再試行後も止まる場合は Xcode 側の署名エラーを確認する。

3. 同じディレクトリで本体と拡張の ID を照合して実機にインストールする。`App installed:` を確認できた時点でインストール成功。

   ```bash
   set -e
   app=build/Device/Build/Products/Debug-iphoneos/MemeGTD.app
   test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = name.kumac.MemeGTD.dev
   test "$(plutil -extract CFBundleIdentifier raw "$app/PlugIns/ShareExtension.appex/Info.plist")" = name.kumac.MemeGTD.dev.ShareExtension
   for product in "$app" "$app/PlugIns/ShareExtension.appex"; do
     test "$(plutil -extract MemeGTDAppGroup raw "$product/Info.plist")" = group.com.memegtd.app.dev
     test "$(plutil -extract MemeGTDServerPolicy raw "$product/Info.plist")" = testOnly
   done
   xcrun devicectl device install app --device 711DF058-2471-5314-A487-F8682231A5F6 "$app"
   ```

   `CoreDeviceService` の初期化タイムアウトが出たら、実行結果がサンドボックス内からのものかを確認し、該当すればホスト上で同じインストールを実行する。

4. 起動確認も依頼された場合は以下を実行し、インストールと起動の結果をそれぞれ報告する。

   ```bash
   xcrun devicectl device process launch --device 711DF058-2471-5314-A487-F8682231A5F6 name.kumac.MemeGTD.dev
   ```

## シミュレータ

`ios/MemeGTD/` でビルドする。

```bash
set -o pipefail
xcodebuild -scheme MemeGTD -configuration Debug -derivedDataPath "$PWD/build/Simulator" -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E '(error:|BUILD|FAILED)'
```

ビルドが成功したら、以下を順に実行する。

```bash
set -e
app=build/Simulator/Build/Products/Debug-iphonesimulator/MemeGTD.app
test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = name.kumac.MemeGTD.dev
test "$(plutil -extract CFBundleIdentifier raw "$app/PlugIns/ShareExtension.appex/Info.plist")" = name.kumac.MemeGTD.dev.ShareExtension
for product in "$app" "$app/PlugIns/ShareExtension.appex"; do
  test "$(plutil -extract MemeGTDAppGroup raw "$product/Info.plist")" = group.com.memegtd.app.dev
  test "$(plutil -extract MemeGTDServerPolicy raw "$product/Info.plist")" = testOnly
done
xcrun simctl install "iPhone 17" "$app"
xcrun simctl terminate "iPhone 17" name.kumac.MemeGTD.dev 2>/dev/null || true
xcrun simctl launch "iPhone 17" name.kumac.MemeGTD.dev
```

## 初回の内部配信

### 署名と既存データ

1. [構成別の ID](../../../ios/README.md#開発版と日常版) と、既存の実機版の署名を照合する。Xcode の Accounts で加入後の Team を確認し、Apple Developer の Certificates, Identifiers & Profiles で本体・拡張の各 App ID と App Groups の割り当てを確認する。両ターゲットで Automatically manage signing を使う。既存版と Release の Team、application-identifier のプレフィックス、両 Bundle ID、App Group のいずれかが異なる場合は上書きを保留する。識別子を揃えるだけでは移行を保証できない。
2. 既存版がある場合、利用モード・接続先・代表データを端末で確認し、Finder で暗号化したローカルバックアップを作る。Standalone → Server は全件送信を伴うので退避のために切り替えない。日常版と共有拡張を終了して書き込みを止める。
3. 旧開発版で App Group にアクセスできる間に、リポジトリ外の保護されたローカルの退避先で次を実行する。設定と DB（WAL、SHM を含む）を一緒に保存する。アプリ本体のコンテナだけでは足りない。

```bash
set -e
umask 077
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then exit 1; fi
backup=$(mktemp -d "$PWD/MemeGTD-backup.XXXXXXXX")
xcrun devicectl device copy from --device 711DF058-2471-5314-A487-F8682231A5F6 \
  --domain-type appGroupDataContainer --domain-identifier group.com.memegtd.app \
  --source Library --destination "$backup/Library"
cp -R "$backup/Library" "$backup/check"
plutil -lint "$backup/check/Preferences/group.com.memegtd.app.plist"
cd "$backup/check/Application Support/MemeGTD"
find . -name '*.sqlite' -print
```

4. `local.sqlite` と各 `server-*.sqlite` についてコピー上で検査する。直前の手順で移動したディレクトリで実行する。整合性、Issue 数とサーバー ID のない Issue 数、未送信操作数、未送信の所属数を順に確認する。DB がない、設定が取得できない、整合性が `ok` でない、未送信分や端末のみのデータを復元できる見通しが立たない場合は入れ替えを止める。元の退避データを保ち、必要なら旧署名で動く版にエクスポートを用意して復元を別環境で検証する。データ本体や設定値を Git やログに残さない。

```bash
set -e
test -f local.sqlite
for db in ./*.sqlite; do
  test -f "$db"
  echo "$db"
  test "$(sqlite3 -readonly -bail "$db" 'PRAGMA integrity_check;')" = ok
  sqlite3 -readonly -bail "$db" 'SELECT count(*), count(*) FILTER (WHERE server_id IS NULL) FROM issues;
    SELECT count(*) FROM pending_operations;
    SELECT count(*) FROM pending_memberships;'
done
```

### 初回アップロードと更新

1. App Store Connect の「マイApp」で Release 本体の既存レコードを探す。未登録なら iOS、アプリ名、主言語、本体の Bundle ID、固有の SKU を指定して追加する。TestFlight の内部テスト用グループを作り、アプリへのアクセス権を持つ自分だけを追加する。
2. テスト済みのコミットから、Xcode の共有スキーム MemeGTD、Any iOS Device、Product → Archive を実行する。Organizer で Release の本体と拡張の署名・App Group、バージョンとビルド番号の一致を確認する。Validate App の問題を解消し、Distribute App → TestFlight Internal Only でアップロードする。処理完了後に輸出コンプライアンスの質問があれば実装に沿って回答する。
3. 内部グループに対象ビルドを割り当て、iPhone の TestFlight で招待を受諾する。退避・署名確認後に既存版を削除せずインストールする。削除を求められた場合は中止する。初回起動はオフラインでモード・接続先・保存データを照合し、空になっていれば同期させず停止する。復帰後は通常利用での同期を確認し、TestFlight の自動アップデートを有効にする。
4. Mëmo Dev と Mëmo の共存を確認する。開発版の保存・共有拡張からテスト用データを作成し、日常版に混入しないことを確かめる。次の自動配信でビルド番号が変わり、更新前のデータを読み出せることも確認する。

[Apple の配信方法](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases) ・ [内部テスター](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/)

## TestFlight への自動配信

GitHub の `main` が更新されると、Xcode Cloud が日常版 Mëmo を archive し、既存の TestFlight 内部グループへ配信する。配信ワークフローの設定は App Store Connect に保存する。

### ワークフロー設定

Xcode で `ios/MemeGTD/MemeGTD.xcodeproj` を開き、Report navigator の Cloud を選ぶ。

- **初回接続**　Get Started → Select Product で既存の Mëmo（`name.kumac.MemeGTD`）とその Team を選ぶ。Connect Source Code Repository で GitHub の `Kumac13/meme-gtd` へのアクセスを許可する。Setup Complete の Workflow 行にある Details を開き、Actions を Build のみにする。Archive と TestFlight の Post-Actions が無いことを確認してから Start First Build を押す。Xcode がプロジェクト内に `xcshareddata/xcodecloud/manifest.json` を作成したら、移行 PR に含める。
- **接続済み**　Cloud に表示された Mëmo またはワークフローを Control キーを押しながらクリックし、Manage Workflows を選ぶ。既存のワークフローはダブルクリックで編集し、新規作成は `+` を使う。配信用の設定は下表を使い、有効化は切り替え手順4で行う。

App Store Connect 最上段の「Xcode Cloud」は全体画面の入口。Mëmo のビルドと内部グループを確認するには、App Store Connect で Mëmo の詳細画面を開き、アプリ名と同じ段の「アナリティクス」の右にある「TestFlight」を選ぶ。

[Apple の初回接続手順](https://developer.apple.com/documentation/xcode/getting-started-with-xcode-cloud) ・ [Xcode でのワークフロー管理](https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow)

| 項目 | 設定 |
|---|---|
| Workflow | `TestFlight main`（既存の配信用ワークフローがあれば同じ用途に更新） |
| Environment | iOS 26.2 以上の SDK を含む Xcode と、それに対応する macOS |
| Start Conditions | Branch Changes の対象を `main` のみにする。ファイル・フォルダ条件を指定せず、Auto-cancel Builds をオフにする |
| Actions | Archive → iOS → 共有スキーム `MemeGTD` → Deployment Preparation → TestFlight (Internal Testing Only) |
| Post-Actions | TestFlight Internal Testing → 日常版を配っている既存の内部グループ |

共有スキームの Archive は Release で、本体と Safari 共有拡張は同じ Team の自動署名と `group.com.memegtd.app` を使う。両方の App ID にこの App Group が割り当てられていることを Apple Developer の Identifiers で確認する。SwiftPM の `Package.resolved` と共有拡張の `extractor.bundle.js` は Git に含まれるため、Cloud は標準の依存物解決と Archive を使う。GitHub Actions の Web CI は `ios/` の変更も検査する。iOS アプリのテストは従来どおり push 前に行う。

[Apple の開始条件](https://developer.apple.com/documentation/xcode/configuring-start-conditions) ・ [Archive の設定](https://developer.apple.com/documentation/xcode/configuring-your-xcode-cloud-workflow-s-actions#Add-an-archive-action) ・ [内部グループへの配信](https://developer.apple.com/documentation/xcode/distributing-your-xcode-cloud-builds-through-testflight)

### 旧 Mac 配信から切り替える

1. 既存内部グループにインストール可能なビルドがある状態で、上のワークフローの準備を済ませる。旧 LaunchAgent の稼働中に初回接続する場合は Build のみで確認し、配信用 Archive の開始条件と手動実行は手順4まで待つ。移行 PR のマージと前後して別の変更が `main` に入らないよう、切り替えの時刻を調整する。
2. 旧 LaunchAgent を登録した Mac の同じログインユーザで、**移行 PR をマージする前に**リポジトリルートから以下を実行する。旧スクリプトは専用 clone で更新前に実行されるため、マージ後の解除では移行コミットを送信することがある。`A delivery is running` と出たら現在の送信が終わってから同じコマンドをやり直す。`Unregistered` と、`launchctl print` のサービス未登録、plist が無いことを確認する。作業フォルダ内の履歴と archive は残る。

   ```bash
   ios/scripts/install-testflight-agent.sh --uninstall
   launchctl print "gui/$(id -u)/name.kumac.memegtd.testflight"
   test ! -e "$HOME/Library/LaunchAgents/name.kumac.memegtd.testflight.plist"
   ```

3. 旧 Mac の `~/Library/Application Support/meme-gtd-testflight/state/` にある `sent` と、あれば `pending` の先頭2項目（SHA とビルド番号）を、App Store Connect の Mëmo の詳細画面でアプリ名と同じ段の「アナリティクス」の右にある「TestFlight」のビルドとアップロード履歴に照合する。`pending` でも Apple が受け取っている場合がある。`sent` の番号欄にある `-` は、旧 agent を登録した時点で実際の送信が無かったことを表す。ログには Team ID などが含まれるため、共有や commit をしない。

   旧番号は UTC の `YYYYMMDD.経過分`。Cloud の番号は、TestFlight と旧 Mac の記録にあるビルド番号のうち、最大の先頭成分に 1 を足した整数以上にする。たとえば最大が `20261231.975` なら `20261232` 以上とし、既に表示されている番号の方が大きければそのまま使う。Apple の手順では、Admin または App Manager が App Store Connect のアプリ別 Xcode Cloud 設定で Settings → Build Number → Next Build Number を編集する。Mëmo 用の設定を開いて番号を確認できてから手順4に進む。旧経路で未送信の変更は、移行 PR のマージ後の `main` からまとめて配信する。
4. 旧 agent の解除と採番を確認してから、配信用ワークフローと `main` の Branch Changes を有効にする。同じ `main` を内部配信する別のワークフローが無効で、配信用 Archive が待機中・実行中に無いことを確かめてから、移行 PR をマージする。最初の配信用 Archive はこのマージで起動し、マージ後の GitHub `main` の SHA を控える。

[Xcode Cloud の次のビルド番号を設定する](https://developer.apple.com/documentation/xcode/setting-the-next-build-number-for-xcode-cloud-builds)

### 配信結果の確認と復旧

1. Xcode の Report navigator → Cloud で、マージ後の SHA に対応する Branch Changes の実行を開き、Archive と TestFlight Internal Testing の成功、Cloud のビルド番号を確認する。自動実行が作られなかった場合は開始条件を直し、同じ SHA の実行が待機中・実行中に無いことを確認する。配信用ワークフローを Control キーを押しながらクリックし、Start Build で `main` を選ぶ。手動実行はその時点のブランチ先端を使うため、実行の SHA が一致することを確かめる。
2. App Store Connect で Mëmo の詳細画面を開き、アプリ名と同じ段の「アナリティクス」の右にある「TestFlight」を選ぶ。その番号の処理と既存グループへの割り当てを確かめる。輸出コンプライアンスの質問が出たら実装に沿って回答する。内部テスターの TestFlight に同じ番号が表示され、既存版から更新できることを確かめる。更新後は保存データと Safari 共有拡張を確認する。
3. 失敗時は Archive と Post-Action のどちらで止まったかを見て、同じ番号が TestFlight で処理中か、すでに処理済みかを確認する。ビルドが処理済みで割り当てだけ失敗した場合は、TestFlight からそのビルドを既存グループに追加する。Archive からやり直す必要がある場合は、原因を直し、Xcode の Report navigator で元の実行を Control キーを押しながらクリックし、Rebuild で同じ SHA のビルドを作る。ソースの修正が必要なら、修正を `main` に入れたときの新しい実行を確認する。復旧中は最後に動作したビルドを失効させず、配信はこの Cloud ワークフローで再開する。

[Apple のビルド再実行手順](https://developer.apple.com/documentation/xcode/resolving-common-configuration-and-build-issues) ・ [TestFlight の内部グループ](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers)

## 結果の報告

実行対象ごとに結果を報告する。手順を再試行しても止まったら、失敗した工程とそのエラーを伝える。実機の接続やロック状態は、デバイスの明示的な状態を確認してから報告する。
