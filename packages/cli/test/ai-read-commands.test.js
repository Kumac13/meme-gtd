import { strict as assert } from 'node:assert';
import { test } from 'node:test';
import { ArticleService } from 'meme-gtd-core';
import { openDatabase } from 'meme-gtd-db';
import { createSandbox } from './helpers/cli.js';

test('task view gives AI a comment index instead of comment bodies', (t) => {
  const { human, ai, humanJson, aiJson } = createSandbox(t);
  const id = `${humanJson(['task', 'create', '-t', 'T', '-b', 'body']).task.id}`;
  assert.match(ai(['task', 'view', id]).stdout, /\nComments: 0\n/);

  const first = humanJson(['task', 'comment', 'add', id, '-b', '\n\n## 通知は要らない  \nHIDDEN']).comment;
  const long = aiJson(['task', 'comment', 'add', id, '-b', 'あ'.repeat(100)]).comment;
  const text = ai(['task', 'view', id]).stdout;
  const date = first.createdAt.slice(0, 10);
  assert.ok(
    text.endsWith(
      `\nComments: 2 (mgtd task comment view <id>)\n` +
      `#${first.id}  human  ${date}   21 chars  通知は要らない\n` +
      `#${long.id}  ai     ${date}  100 chars  ${'あ'.repeat(80)}\n`
    ),
    text
  );
  assert.doesNotMatch(text, /HIDDEN/);
  assert.match(ai(['task', 'view', id, '--comments']).stdout, /HIDDEN/);
  assert.equal(ai(['task', 'view', id, '--comments']).stdout, human(['task', 'view', id, '--comments']).stdout);
  assert.doesNotMatch(human(['task', 'view', id]).stdout, /Comments/);

  for (const json of [humanJson, aiJson]) {
    const payload = json(['task', 'view', id]);
    assert.deepEqual(payload.comments, []);
    assert.deepEqual(payload.commentIndex[0], {
      id: first.id, createdBy: 'human', createdAt: first.createdAt, updatedAt: first.updatedAt, chars: 21, firstLine: '通知は要らない'
    });
  }
});

test('task comment set overwrites and task comment view reads one comment', (t) => {
  const { ai, humanJson, aiJson } = createSandbox(t);
  const id = `${humanJson(['task', 'create', '-t', 'T', '-b', 'body']).task.id}`;
  const set = (body) => ai(['task', 'comment', 'set', id, '--title', '現在地', '--body-file', '-'], body);

  const created = set('step 1\n');
  assert.match(created.stdout, /^Created comment #(\d+) on task #\d+\n$/);
  const commentId = /#(\d+)/.exec(created.stdout)[1];
  assert.equal(set('step 2\n').stdout, `Updated comment #${commentId} on task #${id}\n`);
  assert.equal(set('step 2\n').stdout, `Unchanged comment #${commentId} on task #${id}\n`);
  assert.equal(ai(['task', 'comment', 'view', commentId]).stdout.trimEnd(), '# 現在地\n\nstep 2');
  assert.equal(aiJson(['task', 'comment', 'view', commentId]).comment.createdBy, 'ai');

  assert.equal(set(' \n').status, 2);
  assert.equal(ai(['task', 'comment', 'set', id, '--title', 'a\nb', '--body-file', '-'], 'x').status, 2);
  assert.equal(ai(['task', 'comment', 'set', id, '--title', 'x']).status, 2);

  const memo = humanJson(['memo', 'create', '-b', 'memo']).memo;
  const memoComment = humanJson(['memo', 'comment', 'add', `${memo.id}`, '-b', 'SECRET']).comment;
  const refused = ai(['task', 'comment', 'view', `${memoComment.id}`]);
  assert.equal(refused.status, 1);
  assert.match(refused.stderr, /Task comment not found/);
  assert.match(ai(['task', 'view', '9999']).stderr, /Task not found: 9999\. Search: mgtd search keyword/);
});

test('article list stays one line per article and article view shows the body', (t) => {
  const { dbPath, ai, humanJson, aiJson } = createSandbox(t);
  const db = openDatabase({ dbPath });
  const service = new ArticleService({ db });
  const longBody = 'LONGBODY line\n'.repeat(500);
  const web = service.create({ title: 'Web\narticle', bodyMd: longBody, originalUrl: 'https://example.com/a', labels: ['design'] });
  for (let i = 0; i < 24; i++) service.create({ title: `Manual ${i}`, bodyMd: longBody });
  db.close();
  const task = humanJson(['task', 'create', '-t', 'T', '-b', 'body']).task;
  const project = humanJson(['project', 'create', 'P']);
  humanJson(['project', 'add', `${(project.project ?? project).id}`, `${web.id}`]);

  const lines = ai(['article', 'list']).stdout.trimEnd().split('\n');
  assert.equal(lines.length, 21);
  assert.match(lines[0], /^#\d+ {2}\[manual\] {2}\d{4}-\d\d-\d\d {2}Manual \d+$/);
  assert.equal(lines[20], '20 of 25 shown. Next: --offset 20');
  assert.equal(ai(['article', 'list', '--offset', '20']).stdout.trimEnd().split('\n').length, 5);

  const webLine = `#${web.id}  [web]  ${web.updatedAt.slice(0, 10)}  Web article\n`;
  for (const filter of [['--search', 'Web'], ['--label', 'design'], ['--project', `${(project.project ?? project).id}`]]) {
    assert.equal(ai(['article', 'list', ...filter]).stdout, webLine, filter.join(' '));
  }
  const payload = aiJson(['article', 'list', '--limit', '2']);
  assert.deepEqual([payload.data.length, payload.total], [2, 25]);
  assert.doesNotMatch(JSON.stringify(payload), /LONGBODY/);

  const view = ai(['article', 'view', `${web.id}`]).stdout;
  assert.match(view, /URL: https:\/\/example\.com\/a\nUpdated: .+\n---\nLONGBODY/);
  assert.equal(aiJson(['article', 'view', `${web.id}`]).article.bodyMd, longBody);
  assert.equal(ai(['article', 'view', `${task.id}`]).status, 1);
});

test('link add attaches a URL once and link list --urls shows it', (t) => {
  const { human, ai, humanJson, aiJson } = createSandbox(t);
  const source = `${humanJson(['task', 'create', '-t', 'T', '-b', 'body']).task.id}`;
  const target = `${humanJson(['task', 'create', '-t', 'U', '-b', 'body']).task.id}`;
  const memo = `${humanJson(['memo', 'create', '-b', 'memo']).memo.id}`;
  const pr = 'https://github.com/o/r/pull/40';

  assert.match(ai(['link', 'add', '--source', source, '--url', pr, '--title', 'PR 40']).stdout, /^URL linked/);
  const again = ai(['link', 'add', '--source', source, '--url', `${pr}/files`]);
  assert.equal(again.status, 0);
  assert.match(again.stdout, /^Already linked/);
  assert.match(ai(['link', 'list', source, '--urls']).stdout, new RegExp(`^#\\d+  ${pr}  PR 40\\n$`));
  assert.equal(aiJson(['link', 'list', source, '--urls']).length, 1);
  assert.match(human(['link', 'list', source]).stdout, /No links found/);

  const invalid = [
    ['--source', source],
    ['--source', source, '--target', target],
    ['--source', source, '--target', target, '--type', 'relates', '--url', pr],
    ['--source', source, '--url', pr, '--type', 'relates'],
    ['--source', source, '--target', target, '--type', 'relates', '--title', 'x'],
    ['--source', source, '--url', 'javascript:alert(1)'],
    ['--source', source, '--url', 'not a url']
  ];
  for (const argv of invalid) {
    assert.equal(human(['link', 'add', ...argv]).status, 2, argv.join(' '));
  }
  assert.equal(ai(['link', 'add', '--source', memo, '--url', pr]).status, 1);
  assert.equal(human(['link', 'add', '--source', memo, '--url', pr]).status, 0);
  assert.equal(aiJson(['link', 'list', memo, '--urls']).length, 1);
  assert.match(human(['link', 'add', '-t', 'relates', '-s', source, '-T', target]).stdout, /^Link created/);
});

test('task list pages by default for AI and keeps the human output', (t) => {
  const { dbPath, human, ai, humanJson, aiJson } = createSandbox(t);
  const db = openDatabase({ dbPath });
  const insert = db.prepare("INSERT INTO issues (uuid, type, title, body_md, status, created_at, updated_at) VALUES (?, 'task', ?, 'BODY', 'open', ?, ?)");
  for (let i = 0; i < 25; i++) {
    const at = new Date(Date.UTC(2026, 0, 1, 0, i)).toISOString();
    insert.run(`uuid-${i}`, `Task ${i}`, at, at);
  }
  db.close();
  const project = humanJson(['project', 'create', 'P']);
  const projectId = `${(project.project ?? project).id}`;
  humanJson(['project', 'add', projectId, '1']);

  const everything = humanJson(['task', 'list']);
  assert.deepEqual([Object.keys(everything), everything.data.length, everything.data[0].bodyMd], [['data', 'total'], 25, 'BODY']);
  assert.equal(human(['task', 'list']).stdout.trimEnd().split('\n').length, 25);

  const page = aiJson(['task', 'list']);
  assert.deepEqual([page.data.length, page.total, 'bodyMd' in page.data[0]], [20, 25, false]);
  const lines = ai(['task', 'list']).stdout.trimEnd().split('\n');
  assert.deepEqual([lines.length, lines[20]], [21, '20 of 25 shown. Next: --offset 20']);
  assert.equal(aiJson(['task', 'list', '--offset', '20']).data.length, 5);
  assert.equal(aiJson(['task', 'list', '--limit', '30']).data.length, 25);
  assert.equal(humanJson(['task', 'list', '--offset', '3']).data.length, 22);
  for (const extra of [[], ['--search', 'Task']]) {
    assert.deepEqual(aiJson(['task', 'list', '--project', projectId, ...extra]).data.map((task) => task.id), [1]);
  }
});
