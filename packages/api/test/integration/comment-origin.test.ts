import { afterEach, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import type { FastifyInstance } from 'fastify';
import { createTestServer } from '../helpers/testServer.js';

describe('Comment origin links', () => {
  let app: FastifyInstance;
  let cleanup: () => Promise<void>;

  beforeEach(async () => {
    ({ app, cleanup } = await createTestServer());
  });

  afterEach(async () => {
    await cleanup();
  });

  async function post(url: string, payload: object) {
    const response = await app.inject({ method: 'POST', url, payload });
    assert.equal(response.statusCode, 201, response.body);
    return response.json();
  }

  async function get(url: string) {
    const response = await app.inject({ method: 'GET', url });
    assert.equal(response.statusCode, 200, response.body);
    return response.json();
  }

  it('creates a source link for each item type and preserves provenance through link edits', async () => {
    const memo = await post('/api/memos', { bodyMd: 'Parent' });
    const comment = await post(`/api/memos/${memo.id}/comments`, { bodyMd: 'Source text' });
    const commentOrigin = { issueId: memo.id, commentId: comment.id };

    for (const url of ['/api/tasks', '/api/memos', '/api/articles']) {
      const issue = await post(url, { title: 'Derived', bodyMd: `References #${memo.id}`, commentOrigin });
      const [link] = await get(`/api/issues/${issue.id}/links`);
      assert.equal(link.linkType, 'derived_from');
      assert.equal(link.sourceIssueId, issue.id);
      assert.equal(link.targetIssueId, memo.id);
      assert.equal(link.originIssueId, memo.id);
      assert.equal(link.originCommentId, comment.id);

      const [event] = await get(`/api/activity-log?issueId=${issue.id}&eventType=link.created`);
      assert.equal(event.payload.origin_issue_id, memo.id);
      assert.equal(event.payload.origin_comment_id, comment.id);
      assert.equal(event.payload.source_issue_id, issue.id);

      const response = await app.inject({
        method: 'PATCH', url: `/api/links/${link.id}`,
        payload: { sourceIssueId: memo.id, targetIssueId: issue.id, linkType: 'parent' },
      });
      assert.equal(response.statusCode, 200, response.body);
      assert.equal(response.json().originIssueId, memo.id);
      assert.equal(response.json().originCommentId, comment.id);
      const graph = await get(`/api/links/graph?rootId=${issue.id}&depth=1`);
      assert.deepEqual(graph.edges, [{
        id: link.id, sourceIssueId: memo.id, targetIssueId: issue.id, linkType: 'parent',
        originIssueId: memo.id, originCommentId: comment.id,
      }]);
    }
  });

  it('rolls back creation for a foreign or deleted source comment', async () => {
    const origin = await post('/api/memos', { bodyMd: 'Origin' });
    const other = await post('/api/memos', { bodyMd: 'Other' });
    const comment = await post(`/api/memos/${origin.id}/comments`, { bodyMd: 'Source text' });
    const request = (issueId: number) => app.inject({
      method: 'POST', url: '/api/tasks',
      payload: { title: 'Should roll back', commentOrigin: { issueId, commentId: comment.id } },
    });
    assert.equal((await request(other.id)).statusCode, 400);
    const deletion = await app.inject({
      method: 'DELETE', url: `/api/memos/${origin.id}/comments/${comment.id}`,
    });
    assert.equal(deletion.statusCode, 204, deletion.body);
    assert.equal((await request(origin.id)).statusCode, 400);
    assert.equal((await get('/api/tasks')).total, 0);
    assert.deepEqual(await get('/api/activity-log?eventType=task.created'), []);
  });

  it('resolves offline origin UUIDs atomically and syncs link edits and deletions', async () => {
    const commentOrigin = { issueUuid: 'parent', commentUuid: 'comment' };
    const operations = [
      { opId: '1', entity: 'memo', type: 'create', uuid: 'parent', payload: { bodyMd: 'Parent' } },
      { opId: '2', entity: 'comment', type: 'create', uuid: 'comment', issueUuid: 'parent', payload: { bodyMd: 'Source' } },
      { opId: '3', entity: 'memo', type: 'create', uuid: 'derived-memo', payload: { bodyMd: 'Memo', commentOrigin } },
      { opId: '4', entity: 'task', type: 'create', uuid: 'derived-task', payload: { title: 'Task', commentOrigin } },
      { opId: '5', entity: 'article', type: 'create', uuid: 'derived-article', payload: { title: 'Article', bodyMd: '', origin: 'manual', commentOrigin } },
      { opId: '6', entity: 'article', type: 'create', uuid: 'bad-origin', payload: {
        title: 'Should roll back', bodyMd: '', origin: 'manual', commentOrigin: { ...commentOrigin, commentUuid: 'missing' },
      } },
      { opId: '7', entity: 'memo', type: 'create', uuid: 'migration-issue', payload: { bodyMd: 'Migrated memo references #1', restoreLinksSeparately: true } },
      { opId: '8', entity: 'link', type: 'create', uuid: 'migration-link', payload: {
        sourceIssueUuid: 'parent', targetIssueUuid: 'migration-issue', linkType: 'relates', commentOrigin,
      } },
    ];
    const push = () => app.inject({
      method: 'POST', url: '/api/sync/push', payload: { deviceId: 'device', operations },
    });
    const applied = await push();
    assert.equal(applied.statusCode, 200, applied.body);
    assert.deepEqual(applied.json().results.map(({ status }: { status: string }) => status),
      ['applied', 'applied', 'applied', 'applied', 'applied', 'skipped', 'applied', 'applied']);
    const replay = await push();
    assert.equal(replay.statusCode, 200, replay.body);
    assert.equal(replay.json().results[2].status, 'alreadyApplied');
    const [parent, comment, derived] = applied.json().results.map(({ serverId }: { serverId: number }) => serverId);
    const page = await get('/api/sync/changes?since=0&includeLinks=true');
    const links = page.changes.filter(({ entity }: { entity: string }) => entity === 'link');
    assert.equal(links.length, 4);
    assert.deepEqual(links[0].data, {
      id: links[0].data.id, sourceIssueId: derived, targetIssueId: parent, sourceIssueUuid: 'derived-memo',
      targetIssueUuid: 'parent', createdAt: links[0].data.createdAt, linkType: 'derived_from',
      originIssueId: parent, originCommentId: comment, originIssueUuid: 'parent', originCommentUuid: 'comment',
    });
    assert.equal((await get('/api/sync/changes?since=0')).changes.some(({ entity }: { entity: string }) => entity === 'link'), false);

    const linkUrl = `/api/links/${links[0].data.id}`;
    const edit = await app.inject({
      method: 'PATCH', url: linkUrl,
      payload: { sourceIssueId: parent, targetIssueId: derived, linkType: 'relates' },
    });
    assert.equal(edit.statusCode, 200, edit.body);
    const edits = await get(`/api/sync/changes?since=${page.latestSeq}&includeLinks=true`);
    assert.equal(edits.changes.length, 1);
    assert.equal(edits.changes[0].data.originCommentId, comment);
    assert.equal(edits.changes[0].data.sourceIssueId, parent);
    const deletion = await app.inject({ method: 'DELETE', url: linkUrl });
    assert.equal(deletion.statusCode, 204, deletion.body);
    const deletions = await get(`/api/sync/changes?since=${edits.latestSeq}&includeLinks=true`);
    assert.deepEqual(deletions.changes.map(({ entity, op, data }: typeof deletions.changes[0]) => [entity, op, data.id]),
      [['link', 'delete', links[0].data.id]]);
  });
});
