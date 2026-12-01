import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { applyMigrations, openDatabase } from 'meme-gtd-db';
import { ArticleService, MemoService, ProvenancePermissionError, TaskService } from '../src/index.js';
import { SyncService } from '../src/syncService.js';

function setup(t: import('node:test').TestContext) {
  const dir = mkdtempSync(path.join(tmpdir(), 'mgtd-provenance-'));
  const dbPath = path.join(dir, 'issues.db');
  applyMigrations(dbPath);
  const db = openDatabase({ dbPath });
  t.after(() => {
    db.close();
    rmSync(dir, { recursive: true });
  });
  return {
    db,
    human: new TaskService({ db }),
    ai: new TaskService({ db, actor: 'ai' }),
  };
}

test('Tracks actual title and body changes and protects human-created tasks', (t) => {
  const { db, human, ai } = setup(t);
  const task = human.create({ title: 'Original', bodyMd: '- [ ] Read' });
  assert.equal(task.createdBy, 'human');
  assert.equal(task.titleLastEditedBy, null);
  assert.equal(task.bodyLastEditedBy, null);

  const updated = ai.edit({ id: task.id, title: 'New', bodyMd: task.bodyMd, status: 'next' });
  assert.equal(updated.status, 'next');
  assert.equal(updated.titleLastEditedBy, 'ai');
  assert.equal(updated.bodyLastEditedBy, null);
  assert.equal(human.edit({ id: task.id, title: 'New', status: 'open' }).titleLastEditedBy, 'ai');

  assert.throws(() => ai.edit({ id: task.id, bodyMd: '- [x] Read', status: 'done' }), ProvenancePermissionError);
  assert.equal(human.show(task.id).status, 'open');
  assert.throws(() => ai.remove(task.id), ProvenancePermissionError);
  assert.throws(() => ai.transferToMemo(task.id), ProvenancePermissionError);
  assert.equal(human.edit({ id: task.id, bodyMd: '- [x] Read' }).bodyLastEditedBy, 'human');

  const aiTask = ai.create({ title: 'AI', bodyMd: '- [ ] Read' });
  assert.equal(aiTask.createdBy, 'ai');
  assert.equal(ai.edit({ id: aiTask.id, bodyMd: '- [x] Read' }).bodyLastEditedBy, 'ai');
  const humanComment = human.addComment(aiTask.id, 'Review');
  assert.equal(humanComment.createdBy, 'human');
  ai.remove(aiTask.id);
  assert.equal(db.prepare('SELECT is_deleted FROM issues WHERE id = ?').pluck().get(aiTask.id), 1);
  human.remove(task.id);
});

test('Task comment ownership uses the creator even through alternate services', (t) => {
  const { db, human, ai } = setup(t);
  const task = human.create({ title: 'Task', bodyMd: '' });
  const memoService = new MemoService({ db, actor: 'ai' });
  const articleService = new ArticleService({ db, actor: 'ai' });
  const humanComment = human.addComment(task.id, 'Review');
  assert.throws(() => ai.updateComment(humanComment.id, 'Changed'), ProvenancePermissionError);
  assert.throws(() => memoService.deleteComment(humanComment.id), ProvenancePermissionError);
  assert.throws(() => articleService.updateComment(humanComment.id, 'Changed'), ProvenancePermissionError);

  const aiComment = ai.addComment(task.id, '- [ ] Read');
  assert.equal(aiComment.createdBy, 'ai');
  assert.equal(aiComment.lastEditedBy, null);
  const checkbox = human.updateComment(aiComment.id, '- [x] Read');
  assert.equal(checkbox.lastEditedBy, 'human');
  const same = ai.updateComment(aiComment.id, '- [x] Read');
  assert.equal(same.lastEditedBy, 'human');
  assert.equal(same.serverSeq, checkbox.serverSeq);
  const editedAgain = ai.updateComment(aiComment.id, 'Done');
  assert.equal(editedAgain.createdBy, 'ai');
  assert.equal(editedAgain.lastEditedBy, 'ai');
  ai.deleteComment(aiComment.id);
  human.deleteComment(humanComment.id);
  assert.equal(human.listComments(task.id).length, 0);
});

test('Sync uses the supplied actor and publishes provenance after changes', (t) => {
  const { db, human } = setup(t);
  const aiSync = new SyncService({ db, actor: 'ai' });
  const task = human.create({ title: 'Human task', bodyMd: '' });
  const comment = human.addComment(task.id, 'Human comment');

  const result = aiSync.applyPush('device', [
    { opId: 'create-task', entity: 'task', type: 'create', uuid: 'ai-task', payload: { title: 'AI task' } },
    { opId: 'edit-comment', entity: 'comment', type: 'update', uuid: comment.uuid!, payload: { bodyMd: 'Denied' } },
    { opId: 'create-comment', entity: 'comment', type: 'create', uuid: 'ai-comment', issueUuid: task.uuid, payload: { bodyMd: 'AI comment' } },
    { opId: 'status-task', entity: 'task', type: 'update', uuid: task.uuid!, payload: { status: 'next' } },
  ]);
  assert.deepEqual(result.results.map(op => op.status), ['applied', 'skipped', 'applied', 'applied']);
  assert.equal(human.listComments(task.id)[0].bodyMd, 'Human comment');

  const feed = aiSync.listChanges(0, 20).changes;
  const createdTask = feed.find(change => change.data.uuid === 'ai-task')!.data;
  assert.equal(createdTask.createdBy, 'ai');
  assert.equal(createdTask.bodyLastEditedBy, null);
  assert.equal(createdTask.titleLastEditedBy, null);
  const createdComment = feed.find(change => change.data.uuid === 'ai-comment')!.data;
  assert.equal(createdComment.createdBy, 'ai');
  assert.equal(createdComment.lastEditedBy, null);

  const seq = result.latestSeq;
  human.updateComment(createdComment.id as number, 'Human edit');
  const edit = aiSync.listChanges(seq, 10).changes.find(change => change.data.uuid === 'ai-comment')!;
  assert.equal(edit.data.createdBy, 'ai');
  assert.equal(edit.data.lastEditedBy, 'human');

  const unchanged = aiSync.applyPush('device', [
    { opId: 'same-comment', entity: 'comment', type: 'update', uuid: 'ai-comment', payload: { bodyMd: 'Human edit' } },
  ]);
  assert.equal(unchanged.results[0].status, 'applied');
  const republished = aiSync.listChanges(edit.serverSeq, 10).changes.find(change => change.data.uuid === 'ai-comment')!;
  assert.equal(republished.data.lastEditedBy, 'human');
  assert.equal(republished.data.updatedAt, edit.data.updatedAt);
});

test('Provenance does not apply to memo and article comments', (t) => {
  const { db } = setup(t);
  const memos = new MemoService({ db, actor: 'ai' });
  const articles = new ArticleService({ db, actor: 'ai' });
  const memo = memos.create({ bodyMd: 'Memo' });
  const article = articles.create({ title: 'Article', bodyMd: '' });
  const comments = [
    [memos, memos.addComment(memo.id, 'Comment')],
    [articles, articles.addComment(article.id, 'Comment')],
  ] as const;

  const sync = new SyncService({ db });
  for (const [service, comment] of comments) {
    const updated = service.updateComment(comment.id, 'Changed');
    assert.equal(updated.createdBy, 'human');
    assert.equal(updated.lastEditedBy, null);
    const change = sync.listChanges(0, 20).changes.find(change => change.data.uuid === comment.uuid)!;
    assert.equal(Object.hasOwn(change.data, 'createdBy'), false);
    assert.equal(Object.hasOwn(change.data, 'lastEditedBy'), false);
  }
});
