import { useCallback, useEffect, useState } from 'react';
import type { IssueType } from 'meme-gtd-shared';
import { LinksService } from '../api/services/LinksService';
import type { LinkDisplayItem } from '../types/links';
import { getIssueReferenceTitles, type IssueReferenceTitles } from '../utils/issueReferenceTitles';

const emptyLinks: LinkDisplayItem[] = [];
const emptyTitles: IssueReferenceTitles = new Map();

function equalTitles(previous: IssueReferenceTitles, next: IssueReferenceTitles) {
  if (previous.size !== next.size) return false;
  for (const [key, title] of next) {
    if (previous.get(key) !== title) return false;
  }
  return true;
}

export function useDetailIssueLinks(
  id: number | undefined,
  type: IssueType | undefined,
  revision = 0,
) {
  const [refreshKey, setRefreshKey] = useState(0);
  const refresh = useCallback(() => setRefreshKey(key => key + 1), []);
  const identity = id === undefined || type === undefined ? undefined : `${type}:${id}`;
  const requestKey = identity === undefined ? undefined : `${identity}:${revision}:${refreshKey}`;
  const [result, setResult] = useState<{
    identity: string;
    requestKey: string;
    links: LinkDisplayItem[];
    titles: IssueReferenceTitles;
    error: boolean;
  }>();

  useEffect(() => {
    if (identity === undefined || requestKey === undefined) return;
    let active = true;
    LinksService.listIssueLinks(String(id)).then(
      links => {
        if (!active) return;
        const fetchedTitles = getIssueReferenceTitles(links);
        const titles = fetchedTitles.size > 0 ? fetchedTitles : emptyTitles;
        setResult(previous => ({
          identity,
          requestKey,
          links,
          titles: previous?.identity === identity && equalTitles(previous.titles, titles)
            ? previous.titles
            : titles,
          error: false,
        }));
      },
      error => {
        if (!active) return;
        console.error('Failed to load issue links:', error);
        setResult({ identity, requestKey, links: emptyLinks, titles: emptyTitles, error: true });
      },
    );
    return () => { active = false; };
  }, [id, identity, requestKey]);

  const current = result?.identity === identity ? result : undefined;
  return {
    links: current?.links ?? emptyLinks,
    titles: current?.titles ?? emptyTitles,
    loading: requestKey !== undefined && current?.requestKey !== requestKey,
    error: current?.error ?? false,
    refresh,
  };
}
