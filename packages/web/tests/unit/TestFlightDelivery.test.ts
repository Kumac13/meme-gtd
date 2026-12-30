import { spawn, spawnSync } from 'node:child_process';
import {
  chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, renameSync, rmSync, writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';

// ios/scripts/ の TestFlight 配信スクリプトの判定。iOS のみの変更でも Web テストは実行するため、ここに置く。
// 一時的な HOME とローカルの git、偽の xcodebuild / ioreg / osascript / launchctl / date で動かし、外部には何も送らない。

// vitest は packages/web をカレントディレクトリとして実行する
const scripts = join(process.cwd(), '../../ios/scripts');
const label = 'name.kumac.memegtd.testflight';
const start = Date.UTC(2026, 11, 30, 12, 0) / 1000;
const minute = 60;
const day = 86400;

const fakes = {
  // 時刻だけを固定し、書式の変換は本物に任せる
  date: `case "$*" in
  +%s) echo "$FAKE_NOW" ;;
  -*) exec /bin/date "$@" ;;
  *) exec /bin/date -r "$FAKE_NOW" "$@" ;;
esac`,
  // IOConsoleUsers だけを、本物と同じ形で返す
  ioreg: `[ -f "$FAKE_DIR/screen-unknown" ] && exit 1
locked=; if [ -f "$FAKE_DIR/screen-locked" ]; then locked='<key>CGSSessionScreenIsLocked</key><true/>'; fi
echo '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>IOConsoleUsers</key><array><dict>'
echo "<key>kCGSSessionOnConsoleKey</key><true/>$locked</dict></array></dict></plist>"`,
  osascript: 'echo "${@: -1}" >> "$FAKE_DIR/notifications"',
  // 送信記録は、本物と同じく archive の Info.plist に書く
  xcodebuild: `set -e
buddy() { /usr/libexec/PlistBuddy -c "$1" "$archive/Info.plist" > /dev/null; }
mode=$1; archive=; out=; repo=; build=; bundle=name.kumac.MemeGTD
while [ $# -gt 0 ]; do
  case "$1" in
    -archivePath) archive=$2 ;;
    -exportPath) out=$2 ;;
    -project) repo=\${2%/ios/*} ;;
    CURRENT_PROJECT_VERSION=*) build=\${1#*=} ;;
  esac
  shift
done
if [ "$mode" = archive ]; then
  echo "archive $build" >> "$FAKE_DIR/calls"
  if [ -f "$FAKE_DIR/fail-archive" ]; then mkdir -p "$archive"; cat "$FAKE_DIR/fail-archive"; exit 65; fi
  if [ -f "$FAKE_DIR/wrong-bundle" ]; then bundle=name.kumac.MemeGTD.dev; fi
  mkdir -p "$archive"
  git -C "$repo" rev-parse HEAD > "$archive/commit"
  buddy "Add :ApplicationProperties dict"
  buddy "Add :ApplicationProperties:CFBundleIdentifier string $bundle"
  buddy "Add :ApplicationProperties:CFBundleVersion string $build"
  # locked-after-archive は、archive の間に画面がロックされた状態
  for state in locked unknown; do
    if [ -f "$FAKE_DIR/$state-after-archive" ]; then touch "$FAKE_DIR/screen-$state"; fi
  done
else
  build=$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleVersion" "$archive/Info.plist")
  echo "upload $build $(cat "$archive/commit")" >> "$FAKE_DIR/calls"
  # Apple は受け取った番号を二度と受け付けない。lose-upload は、受け取られた後に手元だけ失敗した状態
  touch "$FAKE_DIR/received"
  if grep -qx "$build" "$FAKE_DIR/received"; then echo "error: build $build has already been used"; exit 70; fi
  if [ -f "$FAKE_DIR/lose-upload" ]; then echo "$build" >> "$FAKE_DIR/received"; cat "$FAKE_DIR/lose-upload"; exit 70; fi
  if [ -f "$FAKE_DIR/fail-upload" ]; then cat "$FAKE_DIR/fail-upload"; exit 70; fi
  if [ -f "$FAKE_DIR/unconfirmed-upload" ]; then exit 0; fi
  mkdir -p "$out"
  buddy "Add :Distributions array"
  buddy "Add :Distributions:0 dict"
  buddy "Add :Distributions:0:uploadedBuildNumber string $build"
  buddy "Add :Distributions:0:uploadEvent dict"
  buddy "Add :Distributions:0:uploadEvent:state string success"
fi`,
  // 登録の有無を本物と同じ終了コードで返す
  launchctl: `echo "$*" >> "$FAKE_DIR/launchctl"
case "$1" in
  print) [ -f "$FAKE_DIR/registered" ] || exit 113 ;;
  bootout) rm "$FAKE_DIR/registered" ;;
  bootstrap) [ ! -f "$FAKE_DIR/registered" ] && plutil -lint -s "$3" && touch "$FAKE_DIR/registered" ;;
esac`,
};

// PlistBuddy と BSD の date を使うため、macOS でだけ実行する（CI の ubuntu では skip）
describe.skipIf(process.platform !== 'darwin')('TestFlight delivery scripts', () => {
  let root: string;
  let fake: string;
  let work: string;
  let source: string;
  let now: number;
  let env: NodeJS.ProcessEnv;

  const git = (cwd: string, ...args: string[]) => {
    const result = spawnSync('git', args, { cwd, env, encoding: 'utf8' });
    if (result.status !== 0) throw new Error(`git ${args.join(' ')}: ${result.stderr}`);
    return result.stdout.trim();
  };
  const run = (script: string, ...args: string[]) =>
    spawnSync('/bin/bash', [join(scripts, script), ...args], { env: { ...env, FAKE_NOW: String(now) }, encoding: 'utf8' });
  const deliver = () => run('testflight-deliver.sh').status;
  const lines = (path: string) => (existsSync(path) ? readFileSync(path, 'utf8').trim().split('\n') : []);
  const calls = () => lines(join(fake, 'calls'));
  const notifications = () => lines(join(fake, 'notifications'));
  const state = (name: string) => lines(join(work, 'state', name))[0]?.split(' ');
  const setState = (name: string, value: string) => writeFileSync(join(work, 'state', name), `${value}\n`);
  const fail = (name: string, output = 'error: broken') => writeFileSync(join(fake, name), `${output}\n`);
  const recover = (name: string) => rmSync(join(fake, name));

  /** main に1コミット merge された状態を作り、そのコミットを返す。 */
  const merge = (path: string, content: string) => {
    mkdirSync(dirname(join(source, path)), { recursive: true });
    writeFileSync(join(source, path), content);
    git(source, 'add', '.');
    git(source, 'commit', '--quiet', '-m', path);
    git(source, 'push', '--quiet', 'origin', 'HEAD:main');
    return git(source, 'rev-parse', 'HEAD');
  };

  beforeEach(() => {
    root = realpathSync(mkdtempSync(join(tmpdir(), 'testflight-')));
    fake = join(root, 'fake');
    source = join(root, 'source');
    work = join(root, 'home/Library/Application Support/meme-gtd-testflight');
    now = start;
    mkdirSync(join(fake, 'bin'), { recursive: true });
    mkdirSync(join(root, 'home'));
    for (const [name, body] of Object.entries(fakes)) {
      writeFileSync(join(fake, 'bin', name), `#!/bin/bash\n${body}\n`);
      chmodSync(join(fake, 'bin', name), 0o755);
    }
    writeFileSync(join(root, 'home/.gitconfig'), [
      '[user]', 'name = test', 'email = test@example.com',
      `[url "${join(root, 'remote.git')}"]`, 'insteadOf = https://github.com/Kumac13/meme-gtd.git', '',
    ].join('\n'));
    env = {
      PATH: `${join(fake, 'bin')}:/usr/bin:/bin:/usr/sbin:/sbin`,
      HOME: join(root, 'home'),
      FAKE_DIR: fake,
      GIT_CONFIG_NOSYSTEM: '1',
    };
    git(root, 'init', '--quiet', '--bare', '--initial-branch=main', 'remote.git');
    git(root, 'init', '--quiet', '--initial-branch=main', 'source');
    git(source, 'remote', 'add', 'origin', join(root, 'remote.git'));
    merge('ios/scripts/testflight-deliver.sh', '# placeholder\n');
  });

  afterEach(() => rmSync(root, { recursive: true, force: true }));

  describe('testflight-deliver.sh', () => {
    let first: string;

    beforeEach(() => {
      first = git(source, 'rev-parse', 'HEAD');
      mkdirSync(join(work, 'state'), { recursive: true });
      git(root, 'clone', '--quiet', join(root, 'remote.git'), join(work, 'repo'));
      setState('sent', `${first} 2 ${start - day}`);
    });

    it('does nothing when main has not changed', () => {
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([]);
      expect(state('sent')).toEqual([first, '2', String(start - day)]);
    });

    it('does nothing when only files outside ios/ changed', () => {
      merge('docs/note.md', 'note');
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([]);
    });

    it('sends an ios/ change once with a date-based build number', () => {
      const commit = merge('ios/App.swift', '1');
      expect(deliver()).toBe(0);
      expect(calls()).toEqual(['archive 20261230.720', `upload 20261230.720 ${commit}`]);
      expect(state('sent')).toEqual([commit, '20261230.720', String(now)]);
      expect(state('pending')).toBeUndefined();

      now += 5 * minute;
      expect(deliver()).toBe(0);
      expect(calls()).toHaveLength(2);
      expect(notifications()).toEqual([]);
    });

    it('sends only the latest of several merges', () => {
      merge('ios/App.swift', '1');
      const latest = merge('ios/App.swift', '2');
      expect(deliver()).toBe(0);
      expect(calls()).toEqual(['archive 20261230.720', `upload 20261230.720 ${latest}`]);
    });

    it('sends the same commit again after 7 days, not before', () => {
      setState('sent', `${first} 2 ${start - 7 * day + 1}`);
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([]);

      now += 1;
      expect(deliver()).toBe(0);
      expect(calls()).toEqual(['archive 20261230.720', `upload 20261230.720 ${first}`]);
      expect(state('sent')).toEqual([first, '20261230.720', String(now)]);
    });

    it('retries with growing intervals from a new archive and number', () => {
      const commit = merge('ios/App.swift', '1');
      fail('fail-archive');
      expect(deliver()).toBe(1);
      expect(state('pending')).toEqual([commit, '20261230.720', '1', String(now + 10 * minute)]);
      expect(notifications()).toHaveLength(1);
      expect(notifications()[0]).toContain('Build 20261230.720 failed at archive (attempt 1).');
      expect(notifications()[0]).not.toContain('signed out');

      now += 10 * minute - 1;
      expect(deliver()).toBe(0);
      expect(calls()).toEqual(['archive 20261230.720']);

      now += 1;
      recover('fail-archive');
      fail('fail-upload');
      expect(deliver()).toBe(1);
      expect(state('pending')).toEqual([commit, '20261230.730', '2', String(now + 20 * minute)]);
      expect(notifications()[1]).toContain('Build 20261230.730 failed at upload (attempt 2).');

      now += 20 * minute;
      recover('fail-upload');
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([
        'archive 20261230.720',
        'archive 20261230.730', `upload 20261230.730 ${commit}`,
        'archive 20261230.750', `upload 20261230.750 ${commit}`,
      ]);
      expect(state('sent')).toEqual([commit, '20261230.750', String(now)]);
    });

    it('recovers with a new number when Apple keeps rejecting the numbers it already received', () => {
      const commit = merge('ios/App.swift', '1');
      fail('lose-upload', 'error: The network connection was lost.');
      expect(deliver()).toBe(1);
      now += 10 * minute;
      expect(deliver()).toBe(1);
      expect(state('pending')?.slice(2)).toEqual(['2', String(now + 20 * minute)]);

      // ios/ 以外の merge で main が進んでいれば、最新のコミットを送る
      const latest = merge('docs/note.md', 'note');
      recover('lose-upload');
      now += 20 * minute;
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([
        'archive 20261230.720', `upload 20261230.720 ${commit}`,
        'archive 20261230.730', `upload 20261230.730 ${commit}`,
        'archive 20261230.750', `upload 20261230.750 ${latest}`,
      ]);
      expect(state('sent')).toEqual([latest, '20261230.750', String(now)]);
      expect(state('pending')).toBeUndefined();
    });

    it('uses a new number after the Mac stopped during an upload', () => {
      const commit = merge('ios/App.swift', '1');
      fail('lose-upload');
      expect(deliver()).toBe(1);
      recover('lose-upload');
      // 失敗を記録する前に落ちたので、回数も次の時刻も残っていない
      setState('pending', `${commit} 20261230.720 0 0`);

      now += 5 * minute;
      expect(deliver()).toBe(0);
      expect(state('sent')).toEqual([commit, '20261230.725', String(now)]);
    });

    it('caps the retry interval at 6 hours', () => {
      const commit = merge('ios/App.swift', '1');
      setState('pending', `${commit} 20261230.700 9 ${now}`);
      fail('fail-archive');
      expect(deliver()).toBe(1);
      expect(state('pending')).toEqual([commit, '20261230.720', '10', String(now + 6 * 60 * minute)]);
    });

    it.each(['fail-archive', 'fail-upload'])('asks to sign in to Xcode again on No Accounts (%s)', (step) => {
      merge('ios/App.swift', '1');
      fail(step, 'error: No Accounts: Add a new account in Accounts settings.');
      expect(deliver()).toBe(1);
      expect(notifications()[0]).toContain('Open Xcode > Settings > Accounts and sign in again.');
    });

    it('does not record an upload that Xcode did not confirm', () => {
      merge('ios/App.swift', '1');
      fail('unconfirmed-upload');
      expect(deliver()).toBe(1);
      expect(state('sent')?.[0]).toBe(first);
      expect(notifications()).toHaveLength(1);
    });

    it('does not upload an archive with another bundle ID', () => {
      merge('ios/App.swift', '1');
      fail('wrong-bundle');
      expect(deliver()).toBe(1);
      expect(calls()).toEqual(['archive 20261230.720']);
    });

    it('moves to the newer ios/ change without waiting for the retry', () => {
      const old = merge('ios/App.swift', '1');
      fail('fail-upload');
      expect(deliver()).toBe(1);
      expect(state('pending')?.[0]).toBe(old);

      // 同じ分のうちに番号が重なっても、古いコミットの archive を送らない
      const latest = merge('ios/App.swift', '2');
      recover('fail-upload');
      expect(deliver()).toBe(0);
      expect(calls().slice(2)).toEqual(['archive 20261230.720', `upload 20261230.720 ${latest}`]);
      expect(state('sent')?.[0]).toBe(latest);
    });

    it('keeps waiting for the retry when only files outside ios/ changed', () => {
      const commit = merge('ios/App.swift', '1');
      fail('fail-upload');
      expect(deliver()).toBe(1);
      merge('docs/note.md', 'note');
      expect(deliver()).toBe(0);
      expect(state('pending')?.slice(0, 3)).toEqual([commit, '20261230.720', '1']);
    });

    it('records without sending again when it stopped right after the upload', () => {
      const commit = merge('ios/App.swift', '1');
      expect(deliver()).toBe(0);
      setState('sent', `${first} 2 ${start - day}`);
      setState('pending', `${commit} 20261230.720 0 0`);

      now += 5 * minute;
      expect(deliver()).toBe(0);
      expect(calls()).toHaveLength(2);
      expect(state('sent')).toEqual([commit, '20261230.720', String(now)]);
      expect(state('pending')).toBeUndefined();
    });

    it('does nothing while another run holds the lock', async () => {
      merge('ios/App.swift', '1');
      const holder = spawn('/usr/bin/perl', ['-MFcntl=:flock', '-e',
        'open(my $f, ">", $ARGV[0]) or die; flock($f, LOCK_EX) or die; $| = 1; print "locked"; sleep 60',
        join(work, 'state/lock')]);
      await new Promise((resolve) => holder.stdout.once('data', resolve));
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([]);

      const closed = new Promise((resolve) => holder.once('close', resolve));
      holder.kill();
      await closed;
      expect(deliver()).toBe(0);
      expect(calls()).toHaveLength(2);
    });

    it('notifies when GitHub stays unreachable, and starts over after recovery', () => {
      const remote = join(root, 'remote.git');
      renameSync(remote, `${remote}.off`);
      const statuses = [deliver(), deliver()];
      expect(notifications()).toEqual([]);
      statuses.push(deliver(), deliver());
      expect(statuses.every((status) => status !== 0)).toBe(true);
      expect(notifications()).toHaveLength(1);
      expect(notifications()[0]).toContain('Cannot check main or the screen lock (3 times in a row).');

      setState('check-failures', '71');
      deliver();
      expect(notifications()).toHaveLength(2);

      renameSync(`${remote}.off`, remote);
      expect(deliver()).toBe(0);
      expect(state('check-failures')).toBeUndefined();
    });

    it('waits without a record or a notification while the screen is locked', () => {
      const commit = merge('ios/App.swift', '1');
      fail('screen-locked');
      for (let i = 0; i < 4; i += 1) expect(deliver()).toBe(0);
      expect(calls()).toEqual([]);
      expect(state('pending')).toBeUndefined();
      expect(state('check-failures')).toBeUndefined();
      expect(notifications()).toEqual([]);

      recover('screen-locked');
      expect(deliver()).toBe(0);
      expect(calls()).toEqual(['archive 20261230.720', `upload 20261230.720 ${commit}`]);
    });

    it('keeps the failure count of a due retry while the screen is locked', () => {
      const commit = merge('ios/App.swift', '1');
      const pending = `${commit} 20261230.700 2 ${now}`;
      setState('pending', pending);
      fail('screen-locked');
      expect(deliver()).toBe(0);
      expect(state('pending')).toEqual(pending.split(' '));
      expect(calls()).toEqual([]);
    });

    it('does not upload when the screen was locked during the archive, and starts over after the unlock', () => {
      const commit = merge('ios/App.swift', '1');
      fail('locked-after-archive');
      expect(deliver()).toBe(0);
      expect(calls()).toEqual(['archive 20261230.720']);
      expect(state('pending')).toEqual([commit, '20261230.720', '0', '0']);
      expect(state('sent')?.[0]).toBe(first);

      // ロックが続く間は archive もやり直さない
      now += 5 * minute;
      expect(deliver()).toBe(0);
      expect(calls()).toHaveLength(1);
      expect(notifications()).toEqual([]);

      recover('locked-after-archive');
      recover('screen-locked');
      now += 5 * minute;
      expect(deliver()).toBe(0);
      expect(calls().slice(1)).toEqual(['archive 20261230.730', `upload 20261230.730 ${commit}`]);
      expect(state('sent')).toEqual([commit, '20261230.730', String(now)]);
      expect(state('pending')).toBeUndefined();
    });

    it.each(['screen-unknown', 'unknown-after-archive'])('does not send when it cannot read the screen lock, and notifies if it persists (%s)', (file) => {
      merge('ios/App.swift', '1');
      fail(file);
      for (let i = 0; i < 2; i += 1) expect(deliver()).not.toBe(0);
      expect(notifications()).toEqual([]);
      expect(deliver()).not.toBe(0);
      expect(notifications()).toHaveLength(1);
      expect(notifications()[0]).toContain('Cannot check main or the screen lock (3 times in a row).');
      expect(calls().every((call) => call.startsWith('archive'))).toBe(true);

      recover('screen-unknown');
      if (file !== 'screen-unknown') recover(file);
      now += 5 * minute;
      expect(deliver()).toBe(0);
      expect(calls().at(-1)).toContain('upload 20261230.725 ');
      expect(state('check-failures')).toBeUndefined();
    });

    it('notifies when the sent record stays unreadable', () => {
      rmSync(join(work, 'state/sent'));
      for (let i = 0; i < 3; i += 1) expect(deliver()).not.toBe(0);
      expect(calls()).toEqual([]);
      expect(notifications()).toHaveLength(1);
    });

    it('keeps only the latest 3 builds and shortens the agent log', () => {
      writeFileSync(join(work, 'ExportOptions.plist'), 'keep');
      mkdirSync(join(work, 'logs'));
      writeFileSync(join(work, 'logs/agent.log'), 'line\n'.repeat(3000));
      for (let i = 1; i <= 5; i += 1) {
        merge('ios/App.swift', String(i));
        expect(deliver()).toBe(0);
        now += 300 * minute;
      }
      // 日をまたぐ番号も、文字列ではなく数として並べる
      const builds = ['20261230.1320', '20261231.180', '20261231.480'];
      expect(readdirSync(join(work, 'archives')).sort()).toEqual(builds.map((build) => `${build}.xcarchive`));
      expect(readdirSync(join(work, 'out')).sort()).toEqual(builds);
      expect(readdirSync(join(work, 'logs')).sort()).toEqual([
        ...builds.flatMap((build) => [`${build}-archive.log`, `${build}-upload.log`]), 'agent.log',
      ]);
      expect(lines(join(work, 'logs/agent.log'))).toHaveLength(1000);
      expect(readFileSync(join(work, 'ExportOptions.plist'), 'utf8')).toBe('keep');
    });
  });

  describe('install-testflight-agent.sh', () => {
    const install = (...args: string[]) => run('install-testflight-agent.sh', ...args);
    const plist = () => join(root, `home/Library/LaunchAgents/${label}.plist`);
    const registered = () => existsSync(join(fake, 'registered'));
    const readPlist = (path: string) =>
      JSON.parse(spawnSync('/usr/bin/plutil', ['-convert', 'json', '-o', '-', path], { encoding: 'utf8' }).stdout);

    it('creates everything from an empty home and registers the agent', () => {
      const head = git(source, 'rev-parse', 'HEAD');
      const result = install();
      expect(result.stderr).toBe('');
      expect(result.status).toBe(0);
      expect(registered()).toBe(true);
      expect(git(join(work, 'repo'), 'rev-parse', 'HEAD')).toBe(head);
      expect(state('sent')).toEqual([head, '-', String(now)]);
      expect(readPlist(join(work, 'ExportOptions.plist'))).toEqual({
        destination: 'upload', manageAppVersionAndBuildNumber: false, method: 'app-store-connect',
        signingStyle: 'automatic', testFlightInternalTestingOnly: true, uploadSymbols: true,
      });
      expect(readPlist(plist())).toMatchObject({
        Label: label, StartInterval: 300, RunAtLoad: true, LimitLoadToSessionType: 'Aqua',
        ProgramArguments: ['/bin/bash', join(work, 'repo/ios/scripts/testflight-deliver.sh')],
      });

      // 登録しただけでは送らない
      expect(deliver()).toBe(0);
      expect(calls()).toEqual([]);
    });

    it('can run twice without overwriting the records and settings', () => {
      expect(install().status).toBe(0);
      setState('sent', 'recorded 20261230.1 1');
      setState('pending', 'pending 20261230.2 1 1');
      writeFileSync(join(work, 'ExportOptions.plist'), 'mine');
      const before = readFileSync(plist(), 'utf8');
      const latest = merge('ios/App.swift', '1');

      expect(install('--sent', latest).status).toBe(0);
      expect(registered()).toBe(true);
      expect(state('sent')).toEqual(['recorded', '20261230.1', '1']);
      expect(state('pending')?.[0]).toBe('pending');
      expect(readFileSync(join(work, 'ExportOptions.plist'), 'utf8')).toBe('mine');
      expect(readFileSync(plist(), 'utf8')).toBe(before);
      expect(git(join(work, 'repo'), 'rev-parse', 'HEAD')).toBe(latest);
    });

    it('sends the changes after the commit given with --sent', () => {
      const sent = git(source, 'rev-parse', 'HEAD');
      const latest = merge('ios/App.swift', '1');
      expect(install('--sent', sent).status).toBe(0);
      expect(deliver()).toBe(0);
      expect(calls()[1]).toBe(`upload 20261230.720 ${latest}`);
    });

    it('stops before registering on an unknown commit', () => {
      expect(install('--sent', 'missing').status).toBe(1);
      expect(state('sent')).toBeUndefined();
      expect(registered()).toBe(false);
    });

    it('stops before registering when the delivery script is not on main', () => {
      git(source, 'mv', 'ios/scripts/testflight-deliver.sh', 'ios/other.sh');
      merge('ios/App.swift', '1');
      expect(install().stderr).toContain('not on main yet');
      expect(registered()).toBe(false);
    });

    it('unregisters but keeps the records', () => {
      expect(install().status).toBe(0);
      expect(install('--uninstall').status).toBe(0);
      expect(registered()).toBe(false);
      expect(existsSync(plist())).toBe(false);
      expect(state('sent')).toBeDefined();
      expect(install('--uninstall').status).toBe(0);
    });
  });
});
