import type { IssueType } from 'meme-gtd-shared';

export interface CommentOrigin {
  issueId: number;
  commentId: number;
}

export type CommentIssueType = Extract<IssueType, 'task' | 'memo' | 'article'>;

export interface CommentDraft {
  origin: CommentOrigin;
  issueType: CommentIssueType;
  bodyMd: string;
}

export function issueTypePath(type: string | null): string {
  switch (type) {
    case 'memo': return 'memos';
    case 'article': return 'articles';
    case 'template': return 'templates';
    default: return 'tasks';
  }
}

export function issuePath(type: string, id: number): string {
  return `/${issueTypePath(type)}/${id}`;
}

export function commentPath(type: string, { issueId, commentId }: CommentOrigin): string {
  return `${issuePath(type, issueId)}#comment-${commentId}`;
}

export function commentDraftBody(type: CommentIssueType, { bodyMd, origin }: CommentDraft): string {
  if (type === 'article') return bodyMd;
  if (type === 'memo') return bodyMd.split('\n').map(line => `> ${line}`).join('\n');
  const fenceLength = (bodyMd.match(/`+/g) ?? []).reduce((length, run) => Math.max(length, run.length + 1), 3);
  const fence = '`'.repeat(fenceLength);
  return `from: #${origin.issueId}\n${fence}md\n${bodyMd}\n${fence}`;
}
