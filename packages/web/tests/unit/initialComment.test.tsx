import { renderHook } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  finishInitialComment,
  useInitialCommentNavigation,
  useInitialCommentStatus,
} from '../../src/hooks/useInitialComment';
import { renderInitialComment, renderInitialCommentHeader } from '../../src/server/initialComment';

function makePreview(path = '/articles/123') {
  const preview = document.createElement('section');
  preview.id = 'mgtd-initial-comment';
  preview.dataset.issuePath = path;
  preview.dataset.commentId = '456';
  preview.innerHTML = '<div class="markdown-content">Initial body</div>';
  document.body.append(preview);
  return preview;
}

afterEach(() => {
  document.getElementById('mgtd-initial-comment')?.remove();
  history.replaceState(null, '', '/');
  vi.restoreAllMocks();
});

describe('the initial comment', () => {
  it('renders GFM on the server and sanitizes authored HTML and URLs', () => {
    const html = renderInitialComment('**bold**\n\n~~obsolete~~ [link](/tasks/8)\n\n~~~js\nconst a = 1\n~~~\n\n<img src=x onerror=alert(1)> <script>alert(1)</script> [bad](javascript:alert%281%29)');
    const doc = new DOMParser().parseFromString(html, 'text/html');
    expect(doc.querySelector('strong')?.textContent).toBe('bold');
    expect(doc.querySelector('del')?.textContent).toBe('obsolete');
    expect(doc.querySelector('a')?.getAttribute('href')).toBe('/tasks/8');
    expect(doc.querySelector('pre code')?.textContent).toBe('const a = 1\n');
    expect(doc.querySelector('img')?.getAttribute('onerror')).toBeNull();
    expect(doc.querySelector('script')).toBeNull();
    expect(html).not.toContain('javascript:');
    expect(doc.querySelector('button')).toBeNull();

    expect(renderInitialCommentHeader({
      title: null, issueBodyMd: '# Memo heading\nMore', issueType: 'memo', issueId: 7, commentCount: 2,
    })).toContain('Memo heading');
  });

  it('keeps the preview until the matching comment is ready and normalizes trailing slashes', () => {
    history.replaceState(null, '', '/articles/123/');
    const preview = makePreview('/articles/123/');
    const { rerender } = renderHook(({ comments }) => useInitialCommentStatus(false, comments), {
      initialProps: { comments: undefined as undefined | { id: number }[] },
    });
    expect(preview.isConnected).toBe(true);
    rerender({ comments: [{ id: 456 }] });
    expect(preview.isConnected).toBe(true);

    const body = document.createElement('div');
    vi.spyOn(body, 'getClientRects').mockReturnValue({ length: 1 } as DOMRectList);
    finishInitialComment(789, body);
    expect(preview.isConnected).toBe(true);
    finishInitialComment(456, body);
    expect(preview.isConnected).toBe(false);
  });

  it('continues showing a slow response and releases the preview after an error', () => {
    history.replaceState(null, '', '/articles/123');
    const preview = makePreview();
    vi.useFakeTimers();
    try {
      const { rerender } = renderHook(({ failed }) => {
        useInitialCommentNavigation('/articles/123');
        useInitialCommentStatus(failed);
      }, { initialProps: { failed: false } });

      vi.advanceTimersByTime(30_000);
      expect(preview.isConnected).toBe(true);
      rerender({ failed: true });
      expect(preview.isConnected).toBe(false);
    } finally {
      vi.useRealTimers();
    }
  });

  it('removes a preview when the row is gone or navigation leaves the page', () => {
    history.replaceState(null, '', '/articles/123');
    const first = makePreview();
    const { unmount } = renderHook(() => useInitialCommentStatus(false, [{ id: 123 }]));
    expect(first.isConnected).toBe(false);
    unmount();

    const second = makePreview();
    const { rerender } = renderHook(({ path }) => useInitialCommentNavigation(path), { initialProps: { path: '/articles/123' } });
    expect(second.isConnected).toBe(true);
    rerender({ path: '/articles' });
    expect(second.isConnected).toBe(false);
  });
});
