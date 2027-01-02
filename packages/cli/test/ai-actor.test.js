import { strict as assert } from 'node:assert';
import fs from 'node:fs';
import { test } from 'node:test';
import { MemoService } from 'meme-gtd-core';
import { openDatabase } from 'meme-gtd-db';
import { createSandbox } from './helpers/cli.js';

test('MGTD_ACTOR decides who is recorded as the author', (t) => {
  const { run, human, ai, humanJson, aiJson } = createSandbox(t);
  const { task } = humanJson(['task', 'create', '-t', 'Human task', '-b', 'body']);
  assert.equal(task.createdBy, 'human');
  assert.equal(humanJson(['task', 'comment', 'add', `${task.id}`, '-b', 'h']).comment.createdBy, 'human');
  assert.equal(aiJson(['task', 'comment', 'add', `${task.id}`, '-b', 'a']).comment.createdBy, 'ai');

  for (const value of ['', 'human']) {
    const result = run(value)(['task', 'comment', 'add', `${task.id}`, '-b', 'x', '--json']);
    assert.equal(JSON.parse(result.stdout).comment.createdBy, 'human');
  }
  for (const argv of [['task', 'list'], ['--version'], ['--help']]) {
    const result = run('robot')(argv);
    assert.equal(result.status, 2);
    assert.match(result.stderr, /Invalid MGTD_ACTOR: "robot"/);
  }

  const refused = ai(['task', 'edit', `${task.id}`, '-b', 'rewritten']);
  assert.equal(refused.status, 1);
  assert.match(refused.stderr, /AI cannot edit the body of a human-created task/);
  const edited = aiJson(['task', 'edit', `${task.id}`, '-t', 'New title', '-s', 'next']).task;
  assert.deepEqual([edited.title, edited.status, edited.bodyMd], ['New title', 'next', 'body']);

  const own = aiJson(['task', 'create', '-t', 'AI task', '-b', 'v1']).task;
  assert.equal(own.createdBy, 'ai');
  assert.equal(aiJson(['task', 'edit', `${own.id}`, '-b', 'v2']).task.bodyMd, 'v2');
  assert.equal(human(['task', 'edit', `${own.id}`, '-b', 'v3']).status, 0);
});

test('commands outside the allow list are refused before they run', (t) => {
  const { dbPath, human, ai, humanJson } = createSandbox(t);
  humanJson(['task', 'create', '-t', 'Keep me', '-b', 'body']);
  humanJson(['memo', 'create', '-b', 'SECRET memo']);
  const before = fs.readFileSync(dbPath);

  const refused = [
    ['memo', 'delete', '2', '--yes'], ['memo:delete', '2', '--yes'], ['MEMO', 'delete', '2', '--yes'], ['MEMO:delete', '2', '--yes'],
    ['--', 'memo', 'delete', '2', '--yes'], ['--', '--', 'memo', 'delete', '2'], ['memo', 'delete', '2', '--', '--help'],
    ['memo', 'create', '-b', 'x'], ['memo', 'edit', '2', '-b', 'x'], ['memo', 'promote', '2'], ['memo', 'bookmark', '2'],
    ['memo', 'comment', 'add', '2', '-b', 'x'], ['memo'], ['db', 'migrate'], ['db:migrate'], ['db', 'backup'],
    ['task', 'delete', '1', '--yes'], ['task:delete', '1', '--yes'], ['task', 'comment', 'delete', '1', '1', '--yes'],
    ['task', 'demote', '1'], ['link', 'remove', '1'], ['label', 'create', 'x'], ['project', 'create', 'x'],
    ['init', '-d', dbPath, '-f', '--yes'], ['completion', '-s', 'bash']
  ];
  for (const argv of refused) {
    const result = ai(argv);
    assert.equal(result.status, 1, argv.join(' '));
    assert.match(result.stderr, /Command not allowed when MGTD_ACTOR=ai/);
    assert.equal(result.stdout, '', argv.join(' '));
  }
  assert.deepEqual(fs.readFileSync(dbPath), before);

  for (const argv of [['--help'], ['memo', 'delete', '--help'], ['version'], ['--version'], ['label', 'list'], ['project', 'list']]) {
    const result = ai(argv);
    assert.equal(result.status, 0, `${argv.join(' ')}\n${result.stderr}`);
    assert.doesNotMatch(result.stdout, /SECRET/);
  }
  assert.match(human(['memo', 'list']).stdout, /SECRET/);
});

test('AI can read memos but not change them', (t) => {
  const { human, ai, humanJson, aiJson } = createSandbox(t);
  const memo = humanJson(['memo', 'create', '-b', 'MEMOWORD memo']).memo;
  const memoComment = humanJson(['memo', 'comment', 'add', `${memo.id}`, '-b', 'MEMOWORD comment']).comment;
  const task = humanJson(['task', 'create', '-t', 'Visible task', '-b', 'body']).task;
  const other = humanJson(['task', 'create', '-t', 'Other task', '-b', 'body']).task;
  const project = humanJson(['project', 'create', 'P']);
  const projectId = `${(project.project ?? project).id}`;
  for (const id of [memo.id, task.id]) assert.equal(human(['project', 'add', projectId, `${id}`]).status, 0);

  for (const argv of [
    ['memo', 'list'], ['memo:list'], ['memo', 'view', `${memo.id}`, '-c'],
    ['search', 'keyword', 'MEMOWORD'], ['search', 'keyword', 'MEMOWORD', '--types', 'memo'], ['project', 'view', projectId]
  ]) {
    const result = ai(argv);
    assert.equal(result.status, 0, `${argv.join(' ')}\n${result.stderr}`);
    assert.equal(result.stdout, human(argv).stdout);
    assert.match(result.stdout, /MEMOWORD|memo/);
  }

  for (const [source, target] of [[memo.id, task.id], [task.id, memo.id]]) {
    const result = ai(['link', 'add', '--type', 'relates', '--source', `${source}`, '--target', `${target}`]);
    assert.equal(result.status, 1);
    assert.match(result.stderr, /is a memo/);
  }
  assert.equal(aiJson(['link', 'list', `${task.id}`]).length, 0);
  aiJson(['link', 'add', '--type', 'relates', '--source', `${task.id}`, '--target', `${other.id}`]);

  // Task のコマンドに Memo の ID を渡しても、Memo のコメントは変えられない
  for (const taskId of [memo.id, task.id]) {
    assert.equal(ai(['task', 'comment', 'edit', `${taskId}`, `${memoComment.id}`, '-b', 'x']).status, 1);
  }
  assert.match(human(['memo', 'view', `${memo.id}`, '-c']).stdout, /MEMOWORD comment/);
});

test('memo list pages by default for AI and keeps the human output', (t) => {
  const { dbPath, human, ai, aiJson, humanJson } = createSandbox(t);
  const db = openDatabase({ dbPath });
  const memos = new MemoService({ db });
  for (let i = 0; i < 25; i++) memos.create({ bodyMd: `memo ${i}` });
  db.close();

  assert.equal(human(['memo', 'list']).stdout.trimEnd().split('\n').length, 25);
  assert.equal(humanJson(['memo', 'list', '--offset', '3']).data.length, 22);
  const lines = ai(['memo', 'list']).stdout.trimEnd().split('\n');
  assert.deepEqual([lines.length, lines[20]], [21, '20 of 25 shown. Next: --offset 20']);
  assert.equal(aiJson(['memo', 'list', '--offset', '20']).data.length, 5);
  for (const flag of ['--search', '--search-body']) {
    const found = aiJson(['memo', 'list', flag, 'memo', '--limit', '2']);
    assert.deepEqual([found.data.length, found.total], [2, 25], flag);
  }
});

test('the editor never opens for AI', (t) => {
  const { ai, aiJson } = createSandbox(t);
  const { task } = aiJson(['task', 'create', '-t', 'T', '-b', 'body']);
  const { comment } = aiJson(['task', 'comment', 'add', `${task.id}`, '-b', 'c']);
  const id = `${task.id}`;
  const refused = [
    [['task', 'create', '-t', 'x'], /Task body is required/],
    [['task', 'create', '-t', 'x', '--no-editor'], /Task body is required/],
    [['task', 'create', '-t', 'x', '-b', ' '], /Task body is required/],
    [['task', 'create', '-t', 'x', '--body-file', '-'], /Task body is required/],
    [['task', 'create', '-t', 'x', '--editor'], /editor is not available/],
    [['task', 'edit', id, '--editor'], /editor is not available/],
    [['task', 'comment', 'add', id, '--editor'], /editor is not available/],
    [['task', 'comment', 'edit', id, `${comment.id}`], /editor is not available/],
    [['task', 'comment', 'add', id], /cannot be empty/],
    [['task', 'edit', id], /Nothing to update/],
    [['task', 'edit', id, '--no-editor'], /Nothing to update/]
  ];
  for (const [argv, message] of refused) {
    const result = ai(argv, '\n');
    assert.equal(result.status, 2, argv.join(' '));
    assert.match(result.stderr, message);
  }
  assert.equal(aiJson(['task', 'list']).total, 1);
  assert.equal(ai(['task', 'edit', id, '--duration', '30']).status, 0);
});
