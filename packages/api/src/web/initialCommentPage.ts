import { readFile, stat } from 'node:fs/promises';
import { clearImmediate, setImmediate } from 'node:timers';
import { promisify } from 'node:util';
import { gzip } from 'node:zlib';
import type Database from 'better-sqlite3';
import { findFirstIssueComment, type FirstIssueComment } from 'meme-gtd-db';

const ROOT = '<div id="root"></div>';
const MAX_ENTRIES = 128;
const MAX_CACHE_BYTES = 4 * 1024 * 1024;
const gzipAsync = promisify(gzip);

type IssueType = 'task' | 'memo' | 'article';
const issueTypes: Record<string, IssueType> = { tasks: 'task', memos: 'memo', articles: 'article' };

function issueFromMatch(match: RegExpExecArray | null) {
  if (!match) return undefined;
  const id = Number(match[2]);
  if (!Number.isSafeInteger(id) || id < 1) return undefined;
  return { id, type: issueTypes[match[1]] };
}

export function initialCommentIssue(path: string) {
  return issueFromMatch(/^\/(tasks|memos|articles)\/(\d+)\/?$/.exec(path));
}

export function changedCommentIssue(method: string, path: string) {
  if (method === 'POST') {
    return issueFromMatch(/^\/api\/(tasks|memos|articles)\/(\d+)\/comments\/?$/.exec(path));
  }
  if (method === 'PATCH' || method === 'DELETE') {
    return issueFromMatch(/^\/api\/(tasks|memos|articles)\/(\d+)\/comments\/\d+\/?$/.exec(path));
  }
}

type InitialCommentIssue = NonNullable<ReturnType<typeof initialCommentIssue>>;
type HeaderContext = Pick<FirstIssueComment, 'title' | 'issueBodyMd' | 'commentCount'> & {
  issueType: IssueType;
  issueId: number;
};
type Renderer = {
  renderInitialComment: (bodyMd: string) => string;
  renderInitialCommentHeader: (context: HeaderContext) => string;
};

export function acceptsGzip(header: string | undefined) {
  if (!header) return false;
  const choices = new Map(header.split(',').map(encoding => {
    const [token, ...params] = encoding.toLowerCase().split(';');
    const quality = params.map(param => param.trim()).find(param => param.startsWith('q='));
    return [token.trim(), quality === undefined ? 1 : Number(quality.slice(2))];
  }));
  const quality = choices.get('gzip') ?? choices.get('*') ?? 0;
  return quality > 0 && quality <= 1;
}

export function gzipPage(html: string) {
  return gzipAsync(html, { level: 4 });
}

type CachedMarkup = { source: string; html: string; bytes: number };
type RendererVersion = {
  revision: string;
  render: Promise<Renderer | undefined>;
  cache: Map<number, CachedMarkup>;
  bytes: number;
};

export function createInitialCommentPage(db: Database.Database, index: URL, renderer: URL) {
  let current: RendererVersion | undefined;
  let closed = false;
  const pending = new Map<number, ReturnType<typeof setImmediate>>();

  async function getRenderer() {
    try {
      const file = await stat(renderer, { bigint: true });
      const revision = `${file.ino}:${file.mtimeNs}:${file.ctimeNs}:${file.size}`;
      if (current?.revision !== revision) {
        const url = new URL(renderer);
        url.searchParams.set('version', revision);
        current = {
          revision,
          render: import(url.href).then((module: Partial<Renderer>) => (
            typeof module.renderInitialComment === 'function' && typeof module.renderInitialCommentHeader === 'function'
              ? module as Renderer : undefined
          )).catch(() => undefined),
          cache: new Map(),
          bytes: 0,
        };
      }
      return current;
    } catch {
      // バックエンドだけをビルドした環境では従来のSPAを配信する。
      return undefined;
    }
  }

  async function prepare(issue: InitialCommentIssue) {
    const version = await getRenderer();
    const render = await version?.render;
    if (!version || !render || closed) return undefined;
    const comment = findFirstIssueComment(db, issue.id, issue.type);
    if (!comment) return undefined;

    const existing = version.cache.get(comment.id);
    if (existing) {
      version.cache.delete(comment.id);
      version.bytes -= existing.bytes;
    }

    // 同時刻の更新やCLIからの変更も検出するため、本文全体を比較する。
    const html = existing?.source === comment.bodyMd ? existing.html : render.renderInitialComment(comment.bodyMd);
    const bytes = (comment.bodyMd.length + html.length) * 2;
    if (bytes <= MAX_CACHE_BYTES) {
      while (version.cache.size >= MAX_ENTRIES || version.bytes + bytes > MAX_CACHE_BYTES) {
        const oldestId = version.cache.keys().next().value!;
        version.bytes -= version.cache.get(oldestId)!.bytes;
        version.cache.delete(oldestId);
      }
      version.cache.set(comment.id, { source: comment.bodyMd, html, bytes });
      version.bytes += bytes;
    }
    return { comment, html, render };
  }

  void getRenderer();

  return {
    async render(path: string, issue: InitialCommentIssue) {
      const html = await readFile(index, 'utf8');
      if (!html.includes(ROOT)) return undefined;
      const prepared = await prepare(issue);
      if (!prepared?.html) return undefined;
      const { comment, html: body, render } = prepared;
      const header = render.renderInitialCommentHeader({
        title: comment.title,
        issueBodyMd: comment.issueBodyMd,
        issueType: issue.type,
        issueId: issue.id,
        commentCount: comment.commentCount,
      });
      return html.replace(ROOT, () => (
        `<section id="mgtd-initial-comment" data-issue-path="${path}" data-comment-id="${comment.id}">${header}${body}</section>${ROOT}`
      ));
    },
    warm(issue: InitialCommentIssue) {
      if (closed || pending.has(issue.id)) return;
      // 保存のHTTP応答を返してから、次の詳細表示に向けて先頭1件だけを準備する。
      pending.set(issue.id, setImmediate(() => {
        pending.delete(issue.id);
        void prepare(issue).catch(() => {});
      }));
    },
    close() {
      closed = true;
      for (const timer of pending.values()) clearImmediate(timer);
      pending.clear();
    },
  };
}
