import { useLocation, useNavigate } from 'react-router-dom';
import { commentPath, issueTypePath, type CommentDraft, type CommentIssueType } from '../utils/commentOrigin';

const createActions = [
  { type: 'task', label: 'Create task' },
  { type: 'memo', label: 'Create memo' },
  { type: 'article', label: 'Create article' },
] satisfies { type: CommentIssueType; label: string }[];

export function useCommentCreationActions(comment: CommentDraft | undefined) {
  const navigate = useNavigate();
  return comment ? createActions.map(({ type, label }) => ({
    label,
    onSelect: () => navigate(`/${issueTypePath(type)}/new`, { state: { commentDraft: comment } }),
  })) : [];
}

export function useCommentDraft() {
  const { state } = useLocation();
  const draft: CommentDraft | undefined = state?.commentDraft;
  return draft && { ...draft, returnPath: commentPath(draft.issueType, draft.origin) };
}
