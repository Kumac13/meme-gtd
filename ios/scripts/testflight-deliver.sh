#!/bin/bash
# main の ios/ が変わるか、前回の送信から7日たつと、日常版（Mëmo）を TestFlight に送る。
# LaunchAgent が5分ごとに専用 clone から実行する（登録: install-testflight-agent.sh）。
# 記録の見方と失敗時の対処: .claude/skills/ios-deploy/SKILL.md
#
# state/sent            最後に送った「コミット ビルド番号 送信時刻」
# state/pending         送信中の「コミット ビルド番号 失敗回数 次に試す時刻」
# state/check-failures  main か画面ロックを確認できなかった連続回数
set -euo pipefail
export GIT_TERMINAL_PROMPT=0

W="$HOME/Library/Application Support/meme-gtd-testflight"
REPO="$W/repo"
S="$W/state"
BUNDLE_ID=name.kumac.MemeGTD
WEEK=604800

finished=""
step=""
step_log=""
screen=""

main() {
  local now head sent sent_at sha="" build tries next arc
  trap on_exit EXIT
  mkdir -p "$S" "$W/archives" "$W/logs"
  # 手動実行などで重なったら、先に動いている方に任せる
  if ! lock; then finished=1; return 0; fi

  now=$(date +%s)
  limit 120 git -C "$REPO" fetch --quiet origin main
  head=$(git -C "$REPO" rev-parse origin/main)
  read -r sent _ sent_at < "$S/sent"

  tries=0
  if [ -f "$S/pending" ]; then
    read -r sha build tries next < "$S/pending"
    if ! git -C "$REPO" diff --quiet "$sha" "$head" -- ios; then
      # 失敗中に ios/ が更新されたら、古い送信はやめて新しい方へ移る
      rm "$S/pending"
      tries=0
    elif uploaded "$W/archives/$build.xcarchive" "$build"; then
      # 送信直後に落ちた場合は、archive の記録で送信済みと分かるので送り直さない
      record_sent "$sha" "$build"
      finish; return 0
    elif [ "$now" -lt "$next" ]; then
      finish; return 0
    fi
  fi
  if [ ! -f "$S/pending" ] && [ $((now - sent_at)) -lt "$WEEK" ] \
    && git -C "$REPO" diff --quiet "$sent" "$head" -- ios; then
    finish; return 0
  fi
  if ! check_screen; then wait_for_unlock; return 0; fi

  # Apple が受け取った番号は二度と使えず、受け取ったかを手元で確かめられない場合がある。
  # 再試行も新しい番号と最新のコミットで archive からやり直し、失敗回数だけを引き継ぐ
  sha=$head
  build=$(new_build_number "$now")
  arc="$W/archives/$build.xcarchive"
  cleanup || true
  # 番号は分単位なので、同じ番号で残った archive を使わない
  rm -rf "$arc"
  write_state pending "$sha $build $tries 0"
  log "start $build $sha (attempt $((tries + 1)))"
  if ! deliver "$sha" "$build" "$arc"; then
    # ロックは失敗に数えない。pending の次の時刻は 0 なので、解除後の最初の起動でやり直す
    if [ "$screen" != unlocked ]; then wait_for_unlock; return 0; fi
    tries=$((tries + 1))
    next=$(($(date +%s) + (tries < 6 ? 300 * (1 << tries) : 21600)))
    write_state pending "$sha $build $tries $next"
    report_failure "$build" "$tries" "$next"
    finish; return 1
  fi
  record_sent "$sha" "$build"
  finish
}

record_sent() {
  write_state sent "$1 $2 $(date +%s)"
  rm "$S/pending"
  log "sent $2 $1"
}

# 画面のロック中は xcodebuild がキーチェーンを読めず、Xcode 27.0 はアカウントを設定から消すとみられる。
# 以後はこの Mac のすべての配信が失敗するため、ロック中は xcodebuild を始めない
check_screen() {
  local users
  screen=unknown
  users=$(ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers json -o - -) || return 1
  case "$users" in
    ''|'[]') return 1 ;;
    *'"CGSSessionScreenIsLocked":true'*) screen=locked; return 1 ;;
  esac
  screen=unlocked
}

# ロックは正常な待ち。判定できないときは確認の失敗に数え、続いたら on_exit が知らせる
wait_for_unlock() {
  log "waiting (screen: $screen)"
  [ "$screen" = locked ] || return 1
  finish
}

# if の中から呼ぶと set -e が効かないため、各行で明示的に戻る
deliver() {
  local sha=$1 build=$2 arc=$3
  step=checkout; step_log="$W/logs/agent.log"
  git -C "$REPO" checkout --quiet --force --detach "$sha" || return 1
  step=archive; step_log="$W/logs/$build-archive.log"
  check_screen || return 1
  limit 2400 xcodebuild archive -project "$REPO/ios/MemeGTD/MemeGTD.xcodeproj" -scheme MemeGTD \
    -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$W/DerivedData" \
    -archivePath "$arc" -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$build" \
    > "$step_log" 2>&1 || return 1
  [ "$(archive_value "$arc" CFBundleIdentifier)" = "$BUNDLE_ID" ] || return 1
  [ "$(archive_value "$arc" CFBundleVersion)" = "$build" ] || return 1
  step=upload; step_log="$W/logs/$build-upload.log"
  check_screen || return 1
  limit 1800 xcodebuild -exportArchive -archivePath "$arc" -exportPath "$W/out/$build" \
    -exportOptionsPlist "$W/ExportOptions.plist" -allowProvisioningUpdates \
    > "$step_log" 2>&1 || return 1
  uploaded "$arc" "$build"
}

archive_value() {
  /usr/libexec/PlistBuddy -c "Print :ApplicationProperties:$2" "$1/Info.plist" 2>/dev/null
}

# Xcode が archive に書く送信記録で判定する
uploaded() {
  local i=0 number state
  while number=$(/usr/libexec/PlistBuddy -c "Print :Distributions:$i:uploadedBuildNumber" "$1/Info.plist" 2>/dev/null); do
    state=$(/usr/libexec/PlistBuddy -c "Print :Distributions:$i:uploadEvent:state" "$1/Info.plist" 2>/dev/null) || state=""
    if [ "$number" = "$2" ] && [ "$state" = success ]; then return 0; fi
    i=$((i + 1))
  done
  return 1
}

# UTC の「年月日.その日の経過分」。記録を失っても必ず増える
new_build_number() {
  local day hour minute
  read -r day hour minute <<< "$(date -u -r "$1" '+%Y%m%d %H %M')"
  echo "$day.$((10#$hour * 60 + 10#$minute))"
}

# 直近2件と、これから作る1件だけを残す
cleanup() {
  local old
  ls "$W/archives" "$W/logs" "$W/out" 2>/dev/null | grep -Eo '^[0-9]{8}\.[0-9]+' \
    | sort -u -t. -k1,1nr -k2,2nr | tail -n +3 | while read -r old; do
      rm -rf "$W/archives/$old.xcarchive" "$W/out/$old" \
        "$W/logs/$old-archive.log" "$W/logs/$old-upload.log"
    done
  # launchd が開いているファイルなので、置き換えずに中身だけ縮める
  if [ -f "$W/logs/agent.log" ]; then
    tail -n 1000 "$W/logs/agent.log" > "$W/logs/agent.log.tmp"
    cat "$W/logs/agent.log.tmp" > "$W/logs/agent.log"
    rm "$W/logs/agent.log.tmp"
  fi
}

report_failure() {
  local message="Build $1 failed at $step (attempt $2)."
  if grep -q 'No Accounts' "$step_log" 2>/dev/null; then
    message="$message Xcode is signed out. Open Xcode > Settings > Accounts and sign in again."
  fi
  message="$message Next retry: $(date -r "$3" '+%m/%d %H:%M')."
  log "$message Log: $step_log"
  notify "$message"
}

finish() {
  finished=1
  rm -f "$S/check-failures"
}

# finish を通らずに終わった場合（GitHub に届かない、記録が壊れているなど）も、続いたら知らせる
on_exit() {
  local count=0
  if [ -n "$finished" ]; then return 0; fi
  read -r count 2>/dev/null < "$S/check-failures" || true
  count=$((${count:-0} + 1))
  log "check failed ($count in a row)"
  # 3回目（約15分）と、その後は72回（約6時間）ごと。回数を書けないときは毎回知らせる
  if ! write_state check-failures "$count" || [ "$count" -eq 3 ] || [ $((count % 72)) -eq 0 ]; then
    notify "Cannot check main or the screen lock ($count times in a row). See $W/logs/agent.log"
  fi
}

write_state() {
  echo "$2" > "$S/$1.tmp" && mv "$S/$1.tmp" "$S/$1"
}

notify() {
  limit 30 osascript -e 'on run argv' \
    -e 'display notification (item 1 of argv) with title "TestFlight delivery"' \
    -e 'end run' "$1" || log "notification failed"
}

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

# 9番のファイルを閉じて渡し、残った子プロセスがロックを持ち続けないようにする
limit() { perl -e 'alarm shift; exec @ARGV or exit 127' "$@" 9>&-; }

# ロックはこのプロセスが終わると自動で外れる
lock() {
  exec 9> "$S/lock"
  perl -MFcntl=:flock -e 'open(my $f, ">&=", 9) or exit 1; exit(flock($f, LOCK_EX | LOCK_NB) ? 0 : 1)'
}

# checkout でこのファイル自身が変わっても続けられるよう、最後の行は1行にまとめる
main "$@"; exit
