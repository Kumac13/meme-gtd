import { useEffect, useMemo, useState } from 'react';
import { useLocation } from 'react-router-dom';

const FIRST_BATCH = 1;
const FOLLOWING_BATCH = 8;
const BATCH_CHARACTERS = 12_000;

export function useCommentBodySchedule(
  comments: ReadonlyArray<{ id: number; bodyMd: string }>,
  visible = true,
) {
  const { hash } = useLocation();
  const [limit, setLimit] = useState(FIRST_BATCH);
  const staged = useMemo(() => comments.length > FIRST_BATCH && (
    comments.length > 24 || comments.reduce((length, comment) => length + comment.bodyMd.length, 0) > BATCH_CHARACTERS
  ), [comments]);
  const indices = useMemo(() => new Map(comments.map(({ id }, index) => [id, index])), [comments]);
  // アンカーより前に高さが変わると、ブラウザがスクロール位置を保持できない。
  const targetId = /^#comment-(\d+)$/.exec(hash)?.[1];
  const throughTarget = targetId === undefined ? 0 : (indices.get(Number(targetId)) ?? -1) + 1;
  const readyCount = Math.max(limit, throughTarget);

  useEffect(() => {
    if (!visible || !staged || readyCount >= comments.length) return;
    // 先頭の本文を描画した後、コメント全文をフレーム間で順次DOMへ追加する。
    let timer: ReturnType<typeof setTimeout> | undefined;
    const frame = requestAnimationFrame(() => {
      timer = setTimeout(() => setLimit(current => {
        const start = Math.max(current, throughTarget);
        let next = start;
        let length = 0;
        while (next < comments.length && next - start < FOLLOWING_BATCH && length < BATCH_CHARACTERS) {
          length += comments[next].bodyMd.length;
          next += 1;
        }
        return next < comments.length ? next : Infinity;
      }));
    });
    return () => {
      cancelAnimationFrame(frame);
      clearTimeout(timer);
    };
  }, [visible, staged, readyCount, throughTarget, comments]);

  return (id: number) => visible && (!staged || (indices.get(id) ?? Infinity) < readyCount);
}
