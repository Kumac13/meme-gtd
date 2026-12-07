import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, it } from 'node:test';
import { setTimeout } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { gunzipSync } from 'node:zlib';
import type { FastifyInstance } from 'fastify';
import { openDatabase } from 'meme-gtd-db';
import { createTestServer } from '../helpers/testServer.js';

const index = '<!doctype html><html><head><title>Mëmo</title></head><body><div id="root"></div></body></html>';
const section = /<section id="mgtd-initial-comment"/;

describe('Initial comment HTML', () => {
  let app: FastifyInstance;
  let cleanup: () => Promise<void>;
  let dir: string;
  let callsFile: string;
  let rendererPath: string;

  async function writeRenderer(version: string) {
    await writeFile(rendererPath, `
      import { appendFileSync } from 'node:fs';
      const encode = text => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
      export function renderInitialComment(body) {
        appendFileSync(${JSON.stringify(callsFile)}, JSON.stringify(body) + '\\n');
        return '<p data-version="${version}">' + encode(body) + '</p>';
      }
      export function renderInitialCommentHeader({title, issueBodyMd, commentCount}) {
        return '<h1>' + encode(title ?? issueBodyMd) + '</h1><h2>Comments (' + commentCount + ')</h2>';
      }
    `);
  }

  async function renderedBodies() {
    return (await readFile(callsFile, 'utf8')).trim().split('\n').filter(Boolean).map(line => JSON.parse(line) as string);
  }

  async function waitForRenderedBody(expected: string) {
    for (let retry = 0; retry < 50; retry++) {
      if ((await renderedBodies()).includes(expected)) return;
      await setTimeout(10);
    }
    assert.fail('Expected the HTTP mutation to prepare HTML before the next GET');
  }

  beforeEach(async () => {
    dir = await mkdtemp(join(tmpdir(), 'mgtd-web-html-test-'));
    callsFile = join(dir, 'renders.log');
    rendererPath = join(dir, 'initial-comment.mjs');
    await Promise.all([
      writeFile(join(dir, 'index.html'), index),
      writeFile(callsFile, ''),
      writeRenderer('one'),
    ]);
    const server = await createTestServer({
      web: { root: pathToFileURL(dir + '/'), initialCommentRenderer: pathToFileURL(rendererPath) },
    });
    app = server.app;
    cleanup = server.cleanup;
  });

  afterEach(async () => {
    await cleanup();
    await rm(dir, { recursive: true, force: true });
  });

  async function addMemo(bodyMd = 'Memo title') {
    const response = await app.inject({ method: 'POST', url: '/api/memos', payload: { bodyMd } });
    assert.equal(response.statusCode, 201, response.body);
    return response.json<{ id: number }>().id;
  }

  async function addComment(collection: string, issueId: number, bodyMd: string) {
    const response = await app.inject({
      method: 'POST',
      url: `/api/${collection}/${issueId}/comments`,
      payload: { bodyMd },
    });
    assert.equal(response.statusCode, 201, response.body);
    return response.json<{ id: number }>().id;
  }

  it('prepares the first comment after save, refreshes its content and version, and skips later bodies', async () => {
    const id = await addMemo();
    const first = await addComment('memos', id, '<script>raw text</script>');
    await waitForRenderedBody('<script>raw text</script>');
    await addComment('memos', id, 'Later comment');
    const firstView = await app.inject({ url: `/memos/${id}?source=list` });
    assert.equal(firstView.statusCode, 200);
    assert.equal(firstView.headers['cache-control'], 'private, no-store');
    assert.match(firstView.body, new RegExp(`data-issue-path="/memos/${id}" data-comment-id="${first}"`));
    assert.match(firstView.body, /Comments \(2\)/);
    assert.match(firstView.body, /&lt;script&gt;raw text&lt;\/script&gt;/);
    assert.doesNotMatch(firstView.body, /<script>raw text|Later comment/);
    assert.deepEqual(await renderedBodies(), ['<script>raw text</script>']);
    const change = await app.inject({
      method: 'PATCH', url: `/api/memos/${id}/comments/${first}`, payload: { bodyMd: 'Saved edit' },
    });
    assert.equal(change.statusCode, 200, change.body);
    await waitForRenderedBody('Saved edit');

    // 別プロセスからのDB更新は応答後の準備を通らず、時刻が同じでも本文が変わる。
    const external = openDatabase({ dbPath: app.config.dbPath });
    try {
      external.prepare('UPDATE comments SET body_md = ? WHERE id = ?').run('External edit', first);
    } finally {
      external.close();
    }
    const edited = await app.inject({ url: `/memos/${id}` });
    assert.match(edited.body, /External edit/);
    assert.doesNotMatch(edited.body, /Saved edit|raw text/);

    await writeRenderer('two-renderer');
    const revised = await app.inject({ url: `/memos/${id}` });
    assert.match(revised.body, /data-version="two-renderer">External edit/);

    const removal = await app.inject({ method: 'DELETE', url: `/api/memos/${id}/comments/${first}` });
    assert.equal(removal.statusCode, 204, removal.body);
    const next = await app.inject({ url: `/memos/${id}` });
    assert.match(next.body, /Later comment/);
    assert.doesNotMatch(next.body, /External edit/);
  });

  it('serves HTML for task, memo and article only when the issue and comment are present', async () => {
    for (const [collection, payload, title] of [
      ['memos', { bodyMd: 'Memo title' }, 'Memo title'],
      ['tasks', { title: 'Task title', bodyMd: 'Body' }, 'Task title'],
      ['articles', { title: 'Article title', bodyMd: 'Body' }, 'Article title'],
    ] as const) {
      const created = await app.inject({ method: 'POST', url: `/api/${collection}`, payload });
      assert.equal(created.statusCode, 201, created.body);
      const { id } = created.json<{ id: number }>();
      const url = `/${collection}/${id}`;
      assert.equal((await app.inject({ url })).body, index);
      await addComment(collection, id, 'Private thread body');
      const proper = await app.inject({ url });
      assert.match(proper.body, section);
      assert.ok(proper.body.includes(`<h1>${title}</h1>`));
      assert.match(proper.body, /Private thread body/);

      const otherCollection = collection === 'memos' ? 'tasks' : 'memos';
      for (const invalid of [`/${otherCollection}/${id}`, `/${collection}/999999`]) {
        const wrong = await app.inject({ url: invalid });
        assert.equal(wrong.body, index);
        assert.equal(wrong.headers['cache-control'], 'private, no-store');
      }
      const deletion = await app.inject({ method: 'DELETE', url: `/api${url}` });
      assert.ok(deletion.statusCode < 300, deletion.body);
      assert.equal((await app.inject({ url })).body, index);
    }
    assert.equal((await app.inject({ url: '/index.html' })).body, index);
    assert.equal((await app.inject({ url: '/settings' })).body, index);
    assert.equal((await app.inject({ url: '/assets/missing.js' })).statusCode, 404);
  });

  it('compresses private HTML, honors gzip exclusion, and keeps HEAD body-free', async () => {
    const id = await addMemo();
    await addComment('memos', id, 'Long saved text '.repeat(16_000));
    const url = `/memos/${id}`;
    const gzip = await app.inject({ url, headers: { 'accept-encoding': 'br, gzip' } });
    const identity = await app.inject({ url, headers: { 'accept-encoding': 'gzip;q=0, *;q=1' } });
    assert.equal(gzip.headers['content-encoding'], 'gzip');
    assert.match(String(gzip.headers.vary), /accept-encoding/i);
    assert.equal(gzip.headers['cache-control'], 'private, no-store');
    assert.equal(identity.headers['content-encoding'], undefined);
    assert.equal(gunzipSync(Buffer.from(gzip.rawPayload)).toString(), identity.body);
    assert.ok(gzip.rawPayload.length < identity.rawPayload.length / 8);
    const head = await app.inject({ method: 'HEAD', url });
    assert.equal(head.statusCode, 200);
    assert.equal(head.rawPayload.length, 0);
    assert.equal(head.headers['cache-control'], 'private, no-store');
  });

  it('falls back to a private SPA shell if the renderer is unavailable', async () => {
    const id = await addMemo();
    await addComment('memos', id, 'Only the client can render this');
    await rm(rendererPath);
    const response = await app.inject({ url: `/memos/${id}` });
    assert.equal(response.statusCode, 200);
    assert.equal(response.body, index);
    assert.equal(response.headers['cache-control'], 'private, no-store');
  });
});
