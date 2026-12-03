import { z } from 'zod';

export const CommentOriginSchema = z.object({
  issueId: z.number().int().positive().describe('Issue that owns the source comment'),
  commentId: z.number().int().positive().describe('Source comment'),
}).describe('Create a derived_from link to the source issue and its comment in the same transaction');
