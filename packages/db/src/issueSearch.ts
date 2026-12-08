import { parseIssueIdQuery } from 'meme-gtd-shared';

export function issueSearchCondition(
  query: string,
  textCondition: string,
  params: Record<string, string | number>,
): string {
  const idQuery = parseIssueIdQuery(query);
  if (!idQuery) return textCondition;
  params.searchIssueId = idQuery.id;
  return idQuery.idOnly ? 'i.id = @searchIssueId' : `(i.id = @searchIssueId OR ${textCondition})`;
}

export function issueIdOrder(params: Record<string, string | number>): string {
  return params.searchIssueId === undefined ? '' : 'i.id = @searchIssueId DESC, ';
}
