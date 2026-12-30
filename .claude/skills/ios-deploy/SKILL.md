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

Mac の LaunchAgent（`name.kumac.memegtd.testflight`）が5分ごとに main を取得し、`ios/scripts/testflight-deliver.sh` で archive と送信を行う。`ios/` に変更があるか、前回の送信から7日たつと送る。ビルド番号は UTC の「年月日.その日の経過分」。iOS のテストは実行しないため、push 前のローカルのテストで検査する。

Mac の画面がロックされている間は `xcodebuild` を始めず、5分ごとに確かめて、解除後に送る。手動でも、ロック中に `-allowProvisioningUpdates` や `-exportArchive` を付けた `xcodebuild` を実行しない。Xcode 27.0 がサインイン済みのアカウントを設定から消すとみられ、以後の配信がすべて失敗するため。

以下の `~/Library/Application Support/meme-gtd-testflight/` を「作業フォルダ」と呼ぶ。専用 clone の `repo/`、送信の設定 `ExportOptions.plist`、`archives/`、`logs/`、`state/` が入る。ログには Team ID などが含まれるため、共有や commit をしない。

### 登録と解除

1. 初回の内部配信を終え、内部グループの自動配信がオンで、Xcode の Accounts にサインイン済みであることを確かめる。自動配信がオフだと、送信に成功しても端末に届かない。Xcode Cloud の配信ワークフローは、二重に配信されるため作らない。
2. スクリプトが main に入った後に、リポジトリルートで登録する。専用 clone と設定が無ければ作り、既にある送信記録と設定は残す。`testflight-deliver.sh` の修正を含む最初の送信は古いスクリプトで動き、その次の起動から新しいスクリプトになる（専用 clone の作業ファイルは送信時の checkout で変わるため）。最初の送信から新しいスクリプトで動かすには、merge の前に手順4で登録を外し、merge の後に引数なしで登録し直す。外している間は自動配信が止まり、登録し直すと専用 clone が最新の main になって、直後に1回起動する。LaunchAgent の設定（plist）を変えたときは、もう一度登録する。

   ```bash
   ios/scripts/install-testflight-agent.sh
   ```

   送信記録が無い場合は、その時点の main を送信済みとみなす。最後に送ったコミットが分かっていれば、`<commit>` をその SHA に置き換えて代わりに次を実行する。そのコミットより後に `ios/` の変更があれば、登録の直後に送信が始まる。

   ```bash
   ios/scripts/install-testflight-agent.sh --sent <commit>
   ```

3. 登録を確かめる。`last exit code = 0` なら正常に動いている。

   ```bash
   launchctl print "gui/$(id -u)/name.kumac.memegtd.testflight" | grep -E 'state =|last exit code'
   ```

4. 自動配信を止めるときは登録を外す。記録と archive は残る。

   ```bash
   ios/scripts/install-testflight-agent.sh --uninstall
   ```

### 送信結果の確認

```bash
cd "$HOME/Library/Application Support/meme-gtd-testflight"
cat state/sent
tail -n 20 logs/agent.log
```

`state/sent` は最後に送った「コミット ビルド番号 送信時刻」。確かめたい merge の後に `ios/` の変更が無ければ、コミットは merge コミットと一致する。分かるのは Apple への送信までなので、端末への到達は TestFlight のビルド番号で確かめる。

### 失敗したとき

失敗すると Mac に通知が出て、10分後から間隔を倍に延ばし、最大6時間おきに、新しい番号と最新の main で archive からやり直す。Apple が受け取った番号は再利用できず、受け取ったかを手元で確かめられない場合があるため。まれに同じコミットのビルドが2つ届く。途中で `ios/` に新しい変更が入ると、新しい方をすぐに送る。main か画面ロックを確認できない状態が約15分続いたときも通知する。

1. `state/pending` の「コミット ビルド番号 失敗回数 次に試す時刻」と、`logs/` にあるそのビルド番号の `-archive.log` か `-upload.log` で、止まった工程を確かめる。最後に動作したビルドは失効させない。
2. 通知に `Xcode is signed out` とある場合は、Xcode → Settings → Accounts でサインインし直す。
3. 原因を直した後、次の再試行を待たずに送るには、次に試す時刻を 0 にする。5分以内に再開する。

   ```bash
   cd "$HOME/Library/Application Support/meme-gtd-testflight"
   sed -i '' 's/ [0-9]*$/ 0/' state/pending
   ```

Mac の停止中とログイン前は動かず、ログインすると再開する。データ移行後の旧版への巻き戻しは DB の互換性確認後に行う。

## 結果の報告

実行対象ごとに結果を報告する。手順を再試行しても止まったら、失敗した工程とそのエラーを伝える。実機の接続やロック状態は、デバイスの明示的な状態を確認してから報告する。
