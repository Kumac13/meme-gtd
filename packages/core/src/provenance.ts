import type Database from 'better-sqlite3';
import type { Actor } from 'meme-gtd-shared';

export class ProvenancePermissionError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ProvenancePermissionError';
  }
}

export function requireTaskOwnership(
  actor: Actor | undefined,
  createdBy: Actor,
  action: 'edit the body of' | 'delete' | 'transfer'
): void {
  if (actor === 'ai' && createdBy === 'human') {
    throw new ProvenancePermissionError(`AI cannot ${action} a human-created task`);
  }
}

export function requireTaskCommentOwnership(
  db: Database.Database,
  commentId: number,
  actor: Actor | undefined,
  action: 'edit' | 'delete'
): void {
  if (actor !== 'ai') return;

  const humanTaskComment = db.prepare(
    `SELECT 1 FROM comments c JOIN issues i ON i.id = c.issue_id
     WHERE c.id = ? AND i.type = 'task' AND c.created_by = 'human'`
  ).get(commentId);
  if (humanTaskComment) {
    throw new ProvenancePermissionError(`AI cannot ${action} a human-created task comment`);
  }
}
