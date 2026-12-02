import { useEffect, useRef, useState } from 'react';
import { LinksService } from '../api/services/LinksService';
import { getIssueReferenceTitles, hasNumericIssueReference, type IssueReferenceTitles } from '../utils/issueReferenceTitles';

interface MemoReferenceSource {
  id: number;
  bodyMd: string;
}

const CONCURRENT_REQUESTS = 6;

export function useMemoReferenceTitles(memos: readonly MemoReferenceSource[]) {
  const cache = useRef(new WeakMap<MemoReferenceSource, IssueReferenceTitles>());
  const [titlesByMemo, setTitlesByMemo] = useState(new Map<MemoReferenceSource, IssueReferenceTitles>());

  useEffect(() => {
    const candidates = [...new Map(memos
      .filter(memo => hasNumericIssueReference(memo.bodyMd))
      .map(memo => [memo.id, memo])).values()];
    const missing = candidates.filter(memo => !cache.current.has(memo));
    let active = true;
    const pending = new Set<ReturnType<typeof LinksService.listIssueLinks>>();

    const publish = () => {
      const next = new Map<MemoReferenceSource, IssueReferenceTitles>();
      for (const memo of candidates) {
        const titles = cache.current.get(memo);
        if (titles) next.set(memo, titles);
      }
      setTitlesByMemo(next);
    };

    const load = async () => {
      for (let start = 0; active && start < missing.length; start += CONCURRENT_REQUESTS) {
        await Promise.all(missing.slice(start, start + CONCURRENT_REQUESTS).map(async memo => {
          const request = LinksService.listIssueLinks(String(memo.id));
          pending.add(request);
          try {
            const links = await request;
            if (active) cache.current.set(memo, getIssueReferenceTitles(links));
          } catch (error) {
            if (active) console.error('Failed to load memo reference titles:', error);
          } finally {
            pending.delete(request);
          }
        }));
        if (active) publish();
      }
    };

    publish();
    void load();
    return () => {
      active = false;
      for (const request of pending) request.cancel();
    };
  }, [memos]);

  return titlesByMemo;
}
