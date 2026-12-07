import { useEffect, useState } from 'react';
import { CommentsService } from '../api/services/CommentsService';
import type { Comment } from '../components/CommentSection';
import type { CommentIssueType } from '../utils/commentOrigin';
import { preloadCommentTrees } from '../utils/commentRenderCache';

export function useDetailComments(id: string | undefined, type: CommentIssueType) {
  const [comments, setComments] = useState<Comment[]>([]);
  const [loading, setLoading] = useState(id !== undefined);

  useEffect(() => {
    setComments(previous => previous.length ? [] : previous);
    if (!id) {
      setLoading(false);
      return;
    }

    let active = true;
    setLoading(true);
    const request = type === 'memo' ? CommentsService.listMemoComments(id)
      : type === 'article' ? CommentsService.listArticleComments(id)
        : CommentsService.listTaskComments(id);

    void request.then(response => {
      if (!active) return;
      setComments(response);
      void preloadCommentTrees(response);
    }).catch(error => {
      if (active) console.error('Error fetching comments:', error);
    }).finally(() => {
      if (active) setLoading(false);
    });

    return () => {
      active = false;
      request.cancel();
    };
  }, [id, type]);

  return { comments, loading, setComments };
}
