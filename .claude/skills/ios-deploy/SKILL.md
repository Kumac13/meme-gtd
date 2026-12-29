---
name: ios-deploy
description: Build or install MemeGTD Debug, migrate to internal TestFlight, or set up Xcode Cloud for iOS.
---

# iOS Deploy

通常の開発は Debug（Mëmo Dev）だけをデプロイする。「実機」の指定は実機のみ。指定がなければ実機とシミュレータを並行で進め、各対象のビルドが成功した時点でその対象にインストールする。

TestFlight は「初回の内部配信」「Xcode Cloud」を使う。日常版を削除したり、Profile・Release を日常利用端末に直接入れたりしない。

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
4. Mëmo Dev と Mëmo の共存を確認する。開発版の保存・共有拡張からテスト用データを作成し、日常版に混入しないことを確かめる。次の Cloud 配信でビルド番号が変わり、更新前のデータを読み出せることも確認する。

[Apple の配信方法](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases) ・ [内部テスター](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/)

## Xcode Cloud

1. Xcode の Integrate → Create Workflow で Release 本体を選び、GitHub の対象リポジトリへのアクセスを許可する。`ios/MemeGTD/MemeGTD.xcodeproj` の共有スキーム MemeGTD とコミット済みの Package.resolved を使う。iOS 26.2 以降に対応する Xcode・テスト端末を選ぶ。
2. PR 用は Pull Request Changes（対象ブランチ main）で Test（Debug、MemeGTDTests、iPhone Simulator）を設定する。Test がビルドも行う。配信アクションや配信用の秘密情報は与えない。自動起動の安定を確かめるまで GitHub の必須チェックに登録しない。起動しない PR をマージできなくなるため、それまでは Test の結果をマージ前に目で確認する。Cloud のテスト環境にはソースが無く、ソースを読む構造チェックは skip になる。push 前のローカルのテストで検査する。
3. 手動配信した同一バージョンとの重複を防ぐため、App Store Connect → Xcode Cloud → Settings → Build Number で Next Build Number を確認し、App Store Connect に送信済みのビルド番号の最大値より大きくする。以降は Cloud の自動採番を使う。
4. 内部配信用は別ワークフローを作り、起点を2つ設定する。1つは Branch Changes（main のみ）で、`ios` フォルダの変更に絞る。もう1つは main の週1回の定期実行（On a Schedule）。定期実行にはフォルダの絞り込みが効かず、iOS の変更がない週も配信される。Test（Debug、MemeGTDTests）と Archive（Release、iOS）を追加する。Archive の Deployment Preparation と Post-action の両方で TestFlight Internal Testing を選び、成功時に初回と同じ内部グループに配信する。失敗時のメール通知を自分宛に設定する。
5. 接続後に、PR の作成・更新、`ios` フォルダを変更した main へのマージ、定期実行のそれぞれでワークフローが自動起動することを確かめる。手動起動の成功で代用しない。起動しなければ、GitHub へのアクセス許可と起点の設定を確認する。
6. main へのマージ後にコミット、Cloud の実行 ID、TestFlight のビルド番号・期限、グループ、実機更新を照合する。失敗時は最後に動作したビルドを失効させず、署名、Archive、アップロード処理、グループ割り当てのどこで止まったかを確認する。データ移行後の旧版への巻き戻しは DB の互換性確認後に行う。

[初回の設定](https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow) ・ [ビルド番号](https://developer.apple.com/documentation/xcode/setting-the-next-build-number-for-xcode-cloud-builds) ・ [配信ワークフロー例](https://developer.apple.com/videos/play/wwdc2023/10278/)

## 結果の報告

実行対象ごとに結果を報告する。手順を再試行しても止まったら、失敗した工程とそのエラーを伝える。実機の接続やロック状態は、デバイスの明示的な状態を確認してから報告する。
