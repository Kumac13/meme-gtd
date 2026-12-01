import assert from 'node:assert/strict';
import { it } from 'node:test';
import { createTestServer } from '../helpers/testServer.js';

const human = { 'x-mgtd-actor': 'human' };

it('enforces task body and deletion permissions using the creation actor', async (t) => {
  const { app, cleanup } = await createTestServer();
  t.after(cleanup);

  const create = (headers = {}) => app.inject({
    method: 'POST', url: '/api/tasks', headers,
    payload: { title: 'Initial title', bodyMd: 'Initial body', createdBy: 'human' },
  });
  const humanTask = await create(human);
  assert.equal(humanTask.statusCode, 201, humanTask.body);
  assert.equal(humanTask.json().createdBy, 'human');
  assert.equal(humanTask.json().bodyLastEditedBy, null);
  const aiTask = await create();
  assert.equal(aiTask.statusCode, 201, aiTask.body);
  assert.equal(aiTask.json().createdBy, 'ai');

  const humanUrl = `/api/tasks/${humanTask.json().id}`;
  const aiUrl = `/api/tasks/${aiTask.json().id}`;
  const titleEdit = await app.inject({
    method: 'PATCH', url: humanUrl, payload: { title: 'AI title', bodyMd: 'Initial body', status: 'next' },
  });
  assert.equal(titleEdit.statusCode, 200, titleEdit.body);
  assert.equal(titleEdit.json().titleLastEditedBy, 'ai');
  assert.equal(titleEdit.json().bodyLastEditedBy, null);

  const denied = await app.inject({ method: 'PATCH', url: humanUrl, payload: { bodyMd: 'AI edit' } });
  assert.equal(denied.statusCode, 403, denied.body);
  assert.equal(denied.json().code, 'PROVENANCE_PERMISSION_DENIED');
  assert.equal((await app.inject({ method: 'DELETE', url: humanUrl })).statusCode, 403);
  assert.equal((await app.inject({ method: 'POST', url: `${humanUrl}/transfer-to-memo` })).statusCode, 403);
  assert.equal((await app.inject(humanUrl)).json().bodyMd, 'Initial body');

  const humanEdit = await app.inject({ method: 'PATCH', url: aiUrl, headers: human, payload: { bodyMd: 'Human edit' } });
  assert.equal(humanEdit.json().createdBy, 'ai');
  assert.equal(humanEdit.json().bodyLastEditedBy, 'human');
  const noOp = await app.inject({ method: 'PATCH', url: aiUrl, payload: { bodyMd: 'Human edit' } });
  assert.equal(noOp.json().bodyLastEditedBy, 'human');
  const aiEdit = await app.inject({ method: 'PATCH', url: aiUrl, payload: { bodyMd: 'AI edit' } });
  assert.equal(aiEdit.json().bodyLastEditedBy, 'ai');
  assert.equal((await app.inject({ method: 'DELETE', url: aiUrl })).statusCode, 204);
  assert.equal((await app.inject({ method: 'DELETE', url: humanUrl, headers: human })).statusCode, 204);
});

it('checks task comment ownership on REST and sync using the actual parent', async (t) => {
  const { app, cleanup } = await createTestServer();
  t.after(cleanup);

  const task = (await app.inject({ method: 'POST', url: '/api/tasks', payload: { title: 'Task' } })).json();
  const otherTask = (await app.inject({ method: 'POST', url: '/api/tasks', payload: { title: 'Other' } })).json();
  const memo = (await app.inject({ method: 'POST', url: '/api/memos', payload: { bodyMd: 'Memo' } })).json();
  const article = (await app.inject({
    method: 'POST', url: '/api/articles', payload: { title: 'Article', bodyMd: 'Article body' },
  })).json();
  const commentsUrl = `/api/tasks/${task.id}/comments`;

  const create = (bodyMd: string, headers = {}) => app.inject({
    method: 'POST', url: commentsUrl, headers, payload: { bodyMd, createdBy: 'human' },
  });
  const humanCommentResponse = await create('Human comment', human);
  assert.equal(humanCommentResponse.statusCode, 201, humanCommentResponse.body);
  const humanComment = humanCommentResponse.json();
  assert.equal(humanComment.createdBy, 'human');
  assert.equal(humanComment.lastEditedBy, null);
  const aiComment = (await create('AI comment')).json();
  assert.equal(aiComment.createdBy, 'ai');
  const update = (url: string, headers = {}) => app.inject({ method: 'PATCH', url, headers, payload: { bodyMd: 'Edit' } });
  const humanCommentUrl = `${commentsUrl}/${humanComment.id}`;
  const aiCommentUrl = `${commentsUrl}/${aiComment.id}`;
  assert.equal((await update(humanCommentUrl)).statusCode, 403);
  assert.equal((await app.inject({ method: 'DELETE', url: humanCommentUrl })).statusCode, 403);
  for (const path of [`memos/${memo.id}`, `articles/${article.id}`, `tasks/${otherTask.id}`, `memos/${task.id}`]) {
    const wrongParent = `/api/${path}/comments/${humanComment.id}`;
    assert.equal((await update(wrongParent)).statusCode, 404);
    assert.equal((await app.inject({ method: 'DELETE', url: wrongParent })).statusCode, 404);
  }

  const page = (await app.inject('/api/sync/changes?since=0')).json();
  const { uuid: commentUuid } = page.changes.find(
    (change: { entity: string; data: { id: number } }) => change.entity === 'comment' && change.data.id === humanComment.id,
  ).data;
  const push = (opId: string, headers = {}) => app.inject({
    method: 'POST', url: '/api/sync/push', headers,
    payload: {
      deviceId: 'test-device',
      operations: [{ opId, entity: 'comment', type: 'update', uuid: commentUuid, payload: { bodyMd: 'Sync edit' } }],
    },
  });
  const deniedPush = await push('ai-edit');
  assert.equal(deniedPush.statusCode, 200, deniedPush.body);
  assert.equal(deniedPush.json().results[0].status, 'skipped');
  assert.match(deniedPush.json().results[0].reason, /human-created task comment/);
  assert.equal((await app.inject(commentsUrl)).json()[0].bodyMd, 'Human comment');
  assert.equal((await push('human-edit', human)).json().results[0].status, 'applied');
  assert.equal((await app.inject(commentsUrl)).json()[0].lastEditedBy, 'human');

  assert.equal((await update(aiCommentUrl, human)).json().lastEditedBy, 'human');
  assert.equal((await app.inject({ method: 'DELETE', url: aiCommentUrl })).statusCode, 204);
});
