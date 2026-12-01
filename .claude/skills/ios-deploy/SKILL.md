---
name: ios-deploy
description: Build, install, or deploy MemeGTD for iOS, including when the user tests iOS changes. Use the requested target, or run Simulator and device deployments in parallel when no target is specified.
---

# iOS Deploy

依頼された対象をデプロイする。「実機」の指定は実機のみ。指定がなければ実機とシミュレータを並行で進め、各対象のビルドが成功した時点でその対象にインストールする。

このファイルがデプロイ手順と設定値の正。`.codex` 側のスキルはこのファイルを参照する。

## Configuration

| Key | Value |
|-----|-------|
| Project dir | `ios/MemeGTD/` |
| Scheme | `MemeGTD` |
| Simulator | `iPhone 17` |
| Device ID | `711DF058-2471-5314-A487-F8682231A5F6` |
| Bundle ID | `name.kumac.MemeGTD` |
| DerivedData | `~/Library/Developer/Xcode/DerivedData/MemeGTD-anbnqzkhbpvbrqcsmlrystorxlsx` |

これらは環境固有の値。ビルド/インストールが「パスが存在しない」系で失敗した場合のみ、以下で再取得して本表を更新する:

```bash
# DerivedData のビルド出力パス（ios/MemeGTD/ で実行）
xcodebuild -scheme MemeGTD -showBuildSettings 2>/dev/null | grep -E '\bBUILD_DIR ='

# 接続中デバイスのID一覧
xcrun devicectl list devices

# 利用可能なシミュレータ一覧
xcrun simctl list devices available | grep iPhone
```

## 実行環境

`open -a Xcode`、`xcodebuild`、`xcrun devicectl`、`xcrun simctl` は最初から Mac ホスト上で実行する。サンドボックス内からは Xcode の署名環境や CoreDevice にアクセスできない。

Codex では、既存の許可ルールが適用されると分かっているコマンドはそのまま実行する。それ以外は初回から対象のコマンドだけ `exec_command` の `sandbox_permissions: "require_escalated"` で実行する。各コードブロックの作業ディレクトリはツールの `workdir` で指定する。

## 実機

1. リポジトリルートで Xcode にプロジェクトを開かせる。Personal Team の開発用プロファイルは7日で失効するため、期限の事前調査を挟まず、毎回この手順から始める。

   ```bash
   open -a Xcode ios/MemeGTD/MemeGTD.xcodeproj
   ```

2. `ios/MemeGTD/` で、本体と Share Extension のプロファイルを自動更新できるようにしてビルドする。

   ```bash
   set -o pipefail
   xcodebuild -scheme MemeGTD -destination 'platform=iOS,id=711DF058-2471-5314-A487-F8682231A5F6' -allowProvisioningUpdates build 2>&1 | rg 'error:|BUILD|FAILED'
   ```

   初回が `No Accounts` または `No profiles` なら、Xcode のプロジェクト読み込みを待ち、同じビルドを一度再試行する。画面で読み込み完了を確認できない場合は20秒待って再試行する。このCLIエラーだけでアカウントの状態を判断せず、再試行後も止まる場合は Xcode 側の署名エラーを確認する。

3. ビルド成功後、生成されたアプリを実機にインストールする。`App installed:` を確認できた時点でインストール成功。

   ```bash
   xcrun devicectl device install app --device 711DF058-2471-5314-A487-F8682231A5F6 /Users/kumac13/Library/Developer/Xcode/DerivedData/MemeGTD-anbnqzkhbpvbrqcsmlrystorxlsx/Build/Products/Debug-iphoneos/MemeGTD.app
   ```

   `CoreDeviceService` の初期化タイムアウトが出たら、実行結果がサンドボックス内からのものかを確認し、該当すればホスト上で同じインストールを実行する。

4. 起動確認も依頼された場合は以下を実行し、インストールと起動の結果をそれぞれ報告する。

   ```bash
   xcrun devicectl device process launch --device 711DF058-2471-5314-A487-F8682231A5F6 name.kumac.MemeGTD
   ```

## シミュレータ

`ios/MemeGTD/` でビルドする。

```bash
xcodebuild -scheme MemeGTD -destination 'platform=iOS Simulator,name=iPhone 17' build 2>&1 | grep -E '(error:|BUILD|FAILED)'
```

ビルドが成功したら、以下を順に実行する。

```bash
xcrun simctl install "iPhone 17" ~/Library/Developer/Xcode/DerivedData/MemeGTD-anbnqzkhbpvbrqcsmlrystorxlsx/Build/Products/Debug-iphonesimulator/MemeGTD.app
xcrun simctl terminate "iPhone 17" name.kumac.MemeGTD 2>/dev/null || true
xcrun simctl launch "iPhone 17" name.kumac.MemeGTD
```

## 結果の報告

実行対象ごとに結果を報告する。手順を再試行しても止まったら、失敗した工程とそのエラーを伝える。実機の接続やロック状態は、デバイスの明示的な状態を確認してから報告する。
