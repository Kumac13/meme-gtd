import type { FastifyRequest } from 'fastify';
import type { IssueType } from 'meme-gtd-shared';
import { NotFoundError } from '../errors/index.js';

export function requireCommentParent(
  request: FastifyRequest,
  type: IssueType,
  issueId: number,
  commentId?: number,
): void {
  const { db } = request.server;
  const parent = db.prepare(
    'SELECT 1 FROM issues WHERE id = ? AND type = ? AND is_deleted = 0'
  ).get(issueId, type);
  if (!parent) throw new NotFoundError(type[0].toUpperCase() + type.slice(1), issueId);

  if (commentId !== undefined) {
    const comment = db.prepare(
      'SELECT 1 FROM comments WHERE id = ? AND issue_id = ? AND is_deleted = 0'
    ).get(commentId, issueId);
    if (!comment) throw new NotFoundError('Comment', commentId);
  }
}
