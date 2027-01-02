import { strict as assert } from 'node:assert';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const cliDist = path.resolve(process.cwd(), 'dist', 'index.js');

/** 一時 DB を作り、人（human）と AI（ai）として CLI を動かす関数を返す。 */
export const createSandbox = (t) => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'mgtd-actor-'));
  t.after(() => fs.rmSync(tmp, { recursive: true, force: true }));
  const dbPath = path.join(tmp, 'issues.db');
  const baseEnv = {
    ...process.env,
    MGTD_CONFIG_PATH: path.join(tmp, 'context.json'),
    EDITOR: '/usr/bin/false'
  };
  delete baseEnv.MGTD_ACTOR;

  const run = (actor) => (argv, input = '') => {
    const env = actor === undefined ? baseEnv : { ...baseEnv, MGTD_ACTOR: actor };
    const { stdout, stderr, status } = spawnSync(process.execPath, [cliDist, ...argv], {
      encoding: 'utf8',
      env,
      input
    });
    return { stdout, stderr, status };
  };
  const json = (runner) => (argv, input) => {
    const result = runner([...argv, '--json'], input);
    assert.equal(result.status, 0, `${argv.join(' ')}\n${result.stderr}`);
    return JSON.parse(result.stdout);
  };

  const human = run(undefined);
  const ai = run('ai');
  const init = human(['init', '-d', dbPath, '-f', '-j']);
  assert.equal(init.status, 0, init.stderr);
  return { dbPath, run, human, ai, humanJson: json(human), aiJson: json(ai) };
};
