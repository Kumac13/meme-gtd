#!/bin/bash
# testflight-deliver.sh を5分ごとに動かす LaunchAgent を登録する。何度実行してもよい。
#
#   ios/scripts/install-testflight-agent.sh                  登録（更新）
#   ios/scripts/install-testflight-agent.sh --sent <commit>  最後に送ったコミットを指定して初回登録
#   ios/scripts/install-testflight-agent.sh --uninstall      登録を外す（記録と archive は残す）
set -euo pipefail

LABEL=name.kumac.memegtd.testflight
REMOTE=https://github.com/Kumac13/meme-gtd.git
W="$HOME/Library/Application Support/meme-gtd-testflight"
REPO="$W/repo"
S="$W/state"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

main() {
  case "$#:${1:-}" in
    0:) install origin/main ;;
    2:--sent) install "$2" ;;
    1:--uninstall) uninstall ;;
    *) die "Usage: $0 [--sent <commit> | --uninstall]" ;;
  esac
}

install() {
  local sent
  mkdir -p "$S" "$W/archives" "$W/logs" "$HOME/Library/LaunchAgents"
  # ログには Team ID などが入るため、本人だけが読めるようにする
  chmod 700 "$W"
  lock

  # 9番を閉じて渡し、git が裏で残す処理がロックを持ち続けないようにする
  if [ ! -d "$REPO/.git" ]; then git clone --quiet "$REMOTE" "$REPO" 9>&-; fi
  git -C "$REPO" fetch --quiet origin main 9>&-
  git -C "$REPO" checkout --quiet --force --detach origin/main
  [ -f "$REPO/ios/scripts/testflight-deliver.sh" ] || die "testflight-deliver.sh is not on main yet. Merge it first."

  if [ ! -f "$W/ExportOptions.plist" ]; then
    write_export_options > "$W/ExportOptions.plist.tmp"
    plutil -lint -s "$W/ExportOptions.plist.tmp"
    mv "$W/ExportOptions.plist.tmp" "$W/ExportOptions.plist"
  fi

  if [ ! -f "$S/sent" ]; then
    sent=$(git -C "$REPO" rev-parse --verify --quiet "$1^{commit}") || die "Unknown commit: $1"
    git -C "$REPO" merge-base --is-ancestor "$sent" origin/main || die "Not on main: $1"
    # まだ送っていないので、ビルド番号は - にする
    echo "$sent - $(date +%s)" > "$S/sent.tmp"
    mv "$S/sent.tmp" "$S/sent"
  fi

  write_agent > "$PLIST.tmp"
  plutil -lint -s "$PLIST.tmp"
  unregister
  mv "$PLIST.tmp" "$PLIST"
  # 登録直後の1回目がロックで見送られないよう、先に外す
  exec 9>&-
  launchctl bootstrap "$DOMAIN" "$PLIST"
  echo "Registered $LABEL"
  echo "Last sent: $(cat "$S/sent")"
}

uninstall() {
  if [ -d "$S" ]; then lock; fi
  unregister
  rm -f "$PLIST"
  echo "Unregistered $LABEL (kept $W)"
}

# bootout は終了を待たずに戻ることがあるため、消えるまで待つ
unregister() {
  local i
  launchctl print "$DOMAIN/$LABEL" > /dev/null 2>&1 || return 0
  launchctl bootout "$DOMAIN/$LABEL" || true
  for i in 1 2 3 4 5 6 7 8 9 10; do
    launchctl print "$DOMAIN/$LABEL" > /dev/null 2>&1 || return 0
    sleep 1
  done
  die "Could not unregister $LABEL"
}

# testflight-deliver.sh と同じロック。送信の途中で止めたり、checkout を変えたりしない
lock() {
  exec 9> "$S/lock"
  perl -MFcntl=:flock -e 'open(my $f, ">&=", 9) or exit 1; exit(flock($f, LOCK_EX | LOCK_NB) ? 0 : 1)' \
    || die "A delivery is running. Try again after it finishes."
}

die() { echo "$*" >&2; exit 1; }

write_export_options() {
  cat <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>destination</key>
	<string>upload</string>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
	<key>method</key>
	<string>app-store-connect</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>testFlightInternalTestingOnly</key>
	<true/>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
PLIST
}

write_agent() {
  cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>/bin/bash</string>
		<string>$REPO/ios/scripts/testflight-deliver.sh</string>
	</array>
	<key>StartInterval</key>
	<integer>300</integer>
	<key>RunAtLoad</key>
	<true/>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>ProcessType</key>
	<string>Standard</string>
	<key>EnvironmentVariables</key>
	<dict>
		<key>PATH</key>
		<string>/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
	</dict>
	<key>StandardOutPath</key>
	<string>$W/logs/agent.log</string>
	<key>StandardErrorPath</key>
	<string>$W/logs/agent.log</string>
</dict>
</plist>
PLIST
}

main "$@"; exit
