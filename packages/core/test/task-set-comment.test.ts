import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { applyMigrations, listActivityLog, listLinks, openDatabase } from 'meme-gtd-db';
import { MemoService, TaskService, UrlLinkService } from '../src/index.js';

const setup = (t: { after: (fn: () => void) => void }) => {
  const dir = mkdtempSync(path.join(tmpdir(), 'mgtd-set-comment-'));
  const dbPath = path.join(dir, 'issues.db');
  applyMigrations(dbPath);
  const db = openDatabase({ dbPath });
  t.after(() => {
    db.close();
    rmSync(dir, { recursive: true, force: true });
  });
  return { db, human: new TaskService({ db }), ai: new TaskService({ db, actor: 'ai' }) };
};

const commentEvents = (db: Parameters<typeof listActivityLog>[0]) =>
  listActivityLog(db, { order: 'asc' }).map((entry) => entry.eventType).filter((type) => type.startsWith('comment.'));

test('setComment keeps one comment per title and logs the overwrite as an update', (t) => {
  const { db, human, ai } = setup(t);
  const task = human.create({ title: 'T', bodyMd: '' });

  const first = ai.setComment(task.id, '現在地', 'step 1');
  assert.equal(first.result, 'created');
  assert.equal(first.comment.bodyMd, '# 現在地\n\nstep 1');

  // 渡した本文に見出しがあっても二重に付けない
  const second = ai.setComment(task.id, '現在地', '# 現在地\n\nstep 2');
  assert.deepEqual([second.result, second.comment.id, second.comment.bodyMd], ['updated', first.comment.id, '# 現在地\n\nstep 2']);

  assert.equal(ai.setComment(task.id, '現在地', 'step 2').result, 'unchanged');
  assert.equal(ai.listComments(task.id).length, 1);
  assert.deepEqual(commentEvents(db), ['comment.created', 'comment.updated']);
});

test('setComment leaves the comments of the other actor untouched', (t) => {
  const { human, ai } = setup(t);
  const task = human.create({ title: 'T', bodyMd: '' });
  const own = human.addComment(task.id, '# 現在地\n\nhuman');

  assert.equal(ai.setComment(task.id, '現在地', 'ai').result, 'created');
  assert.equal(human.setComment(task.id, '現在地', 'human 2').comment.id, own.id);
  assert.deepEqual(human.listComments(task.id).map((c) => c.bodyMd), ['# 現在地\n\nhuman 2', '# 現在地\n\nai']);
});

test('setComment overwrites only the most recently updated duplicate', (t) => {
  const { db, human, ai } = setup(t);
  const task = human.create({ title: 'T', bodyMd: '' });
  const [a, b] = ['a', 'b'].map((body) => ai.addComment(task.id, `# X\n\n${body}`));
  db.prepare("UPDATE comments SET updated_at = '2099-01-01T00:00:00.000Z' WHERE id = ?").run(a.id);

  assert.equal(ai.setComment(task.id, 'X', 'new').comment.id, a.id);
  assert.equal(ai.getComment(b.id).bodyMd, '# X\n\nb');
});

test('setComment links issue mentions and stays a single comment when they are rewritten', (t) => {
  const { db, human, ai } = setup(t);
  const task = human.create({ title: 'T', bodyMd: '' });
  const other = human.create({ title: 'Other', bodyMd: '' });

  const title = `After #${other.id}`;
  const first = ai.setComment(task.id, title, `see #${other.id}`);
  assert.match(first.comment.bodyMd, new RegExp(`\\[#${other.id}\\]\\(/tasks/${other.id}\\)`));
  assert.equal(listLinks(db, task.id).length, 1);
  assert.equal(ai.setComment(task.id, title, `see #${other.id}`).result, 'unchanged');
  assert.equal(ai.setComment(task.id, title, 'changed').comment.id, first.comment.id);
});

test('getComment and setComment accept tasks only', (t) => {
  const { db, human, ai } = setup(t);
  const memos = new MemoService({ db });
  const memo = memos.create({ bodyMd: 'memo' });
  const memoComment = memos.addComment(memo.id, 'secret');
  assert.throws(() => ai.getComment(memoComment.id), /Task comment not found/);
  assert.throws(() => ai.setComment(memo.id, 'X', 'y'), /different type/);

  const task = human.create({ title: 'T', bodyMd: '' });
  const deleted = human.addComment(task.id, 'gone');
  human.deleteComment(deleted.id);
  assert.throws(() => human.getComment(deleted.id), /Task comment not found/);
});

test('createIfAbsent treats variants of a GitHub pull request URL as the same URL', (t) => {
  const { db, human } = setup(t);
  const task = human.create({ title: 'T', bodyMd: '' });
  const urls = new UrlLinkService({ db });
  const add = (url: string) => urls.createIfAbsent(task.id, url).created;

  assert.equal(add('https://github.com/Owner/Repo/pull/40'), true);
  for (const suffix of ['', '/', '/files', '/commits/abc', '?w=1', '#discussion_r1']) {
    assert.equal(add(`https://github.com/owner/repo/pull/40${suffix}`), false, suffix);
  }
  assert.equal(add('https://github.com/owner/repo/pull/400'), true);
  assert.equal(add('https://github.com/owner/repo/issues/40'), true);
  assert.equal(add('https://example.com/a'), true);
  assert.equal(add('https://example.com/a'), false);
  assert.equal(add('https://example.com/A'), true);
  assert.equal(urls.list(task.id).length, 5);
});

test('task list applies the project filter and the total together with every search option', (t) => {
  const { db, human } = setup(t);
  const projectId = Number(
    db.prepare("INSERT INTO projects (name, created_at) VALUES ('P', ?)").run(new Date().toISOString()).lastInsertRowid
  );
  human.create({ title: 'login in', bodyMd: 'alpha', projectIds: [projectId] });
  human.create({ title: 'login out', bodyMd: 'alpha' });
  human.create({ title: 'other', bodyMd: 'beta' });

  for (const filter of [{ search: 'login' }, { searchTitle: 'login' }, { searchBody: 'alpha' }]) {
    const all = human.list(filter);
    assert.deepEqual([all.data.length, all.total], [2, 2], JSON.stringify(filter));
    const inProject = human.list({ ...filter, projectIds: [projectId] });
    assert.deepEqual([inProject.data.map((task) => task.title), inProject.total], [['login in'], 1], JSON.stringify(filter));
    const either = human.list({ ...filter, projectIds: [projectId], includeNoProject: true });
    assert.deepEqual([either.data.length, either.total], [2, 2], JSON.stringify(filter));
  }
});
