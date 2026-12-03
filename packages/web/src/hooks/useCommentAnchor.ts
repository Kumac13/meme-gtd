import { useEffect, useRef } from 'react';
import { useLocation } from 'react-router-dom';

export function useCommentAnchor(commentId?: number) {
  const { hash, key } = useLocation();
  const ref = useRef<HTMLDivElement>(null);
  const isTarget = commentId !== undefined && hash === `#comment-${commentId}`;

  useEffect(() => {
    const element = ref.current;
    if (!isTarget || !element || element.getClientRects().length === 0) return;
    element.scrollIntoView?.({ block: 'center' });
    element.focus({ preventScroll: true });
  }, [isTarget, key]);

  return { ref, tabIndex: isTarget ? -1 : undefined };
}
