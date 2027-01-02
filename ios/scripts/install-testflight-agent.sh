#!/bin/bash
# Xcode Cloud への移行時に旧 TestFlight LaunchAgent を解除する。記録と archive は残す。
set -euo pipefail

LABEL=name.kumac.memegtd.testflight
W="$HOME/Library/Application Support/meme-gtd-testflight"
S="$W/state"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

main() {
  case "$#:${1:-}" in
    1:--uninstall) uninstall ;;
    *) die "TestFlight delivery moved to Xcode Cloud. Usage: $0 --uninstall" ;;
  esac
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

# 旧配信スクリプトと同じロック。送信の途中で止めない
lock() {
  exec 9> "$S/lock"
  perl -MFcntl=:flock -e 'open(my $f, ">&=", 9) or exit 1; exit(flock($f, LOCK_EX | LOCK_NB) ? 0 : 1)' \
    || die "A delivery is running. Try again after it finishes."
}

die() { echo "$*" >&2; exit 1; }

main "$@"
