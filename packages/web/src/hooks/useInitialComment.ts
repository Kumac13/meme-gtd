import { useLayoutEffect } from 'react';

const initialCommentId = 'mgtd-initial-comment';

function initialComment() {
  return document.getElementById(initialCommentId);
}

export function dismissInitialComment() {
  initialComment()?.remove();
}

function belongsToPath(element: HTMLElement, pathname: string) {
  return element.dataset.issuePath?.replace(/\/$/, '') === pathname.replace(/\/$/, '');
}

function scrollContainer(element: HTMLElement) {
  for (let parent = element.parentElement; parent; parent = parent.parentElement) {
    if (/^(auto|scroll)$/.test(getComputedStyle(parent).overflowY) && parent.scrollHeight > parent.clientHeight) {
      return parent;
    }
  }
  return document.scrollingElement;
}

export function finishInitialComment(id: number, body: HTMLElement) {
  const preview = initialComment();
  if (!preview || !belongsToPath(preview, location.pathname) ||
      preview.dataset.commentId !== String(id) || !body.getClientRects().length) return;

  // 読み進めた場合だけ本文の位置を合わせる。通常の初期位置とアンカーは既存の処理に任せる。
  const previewTop = preview.scrollTop > 0 && !location.hash
    ? preview.querySelector('.markdown-content')?.getBoundingClientRect().top
    : undefined;
  preview.remove();

  if (previewTop === undefined) return;
  const scroll = scrollContainer(body);
  if (scroll) scroll.scrollTop += body.getBoundingClientRect().top - previewTop;
}

export function useInitialCommentNavigation(pathname: string) {
  useLayoutEffect(() => {
    const preview = initialComment();
    if (preview && !belongsToPath(preview, pathname)) preview.remove();
  }, [pathname]);
}

export function useInitialCommentStatus(failed: boolean, comments?: ReadonlyArray<{ id: number }>) {
  useLayoutEffect(() => {
    const preview = initialComment();
    if (preview && belongsToPath(preview, location.pathname) && (
      failed || (comments && !comments.some(comment => String(comment.id) === preview.dataset.commentId))
    )) {
      preview.remove();
    }
  }, [failed, comments]);
}
