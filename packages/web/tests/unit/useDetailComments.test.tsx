import { renderHook, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { CancelablePromise } from '../../src/api/core/CancelablePromise';
import { CommentsService } from '../../src/api/services/CommentsService';
import type { Comment } from '../../src/components/CommentSection';
import { useDetailComments } from '../../src/hooks/useDetailComments';

afterEach(() => vi.restoreAllMocks());

const comment: Comment = {
  id: 23,
  issueId: 4,
  bodyMd: 'First issue comment',
  createdAt: '2026-01-01T00:00:00Z',
  updatedAt: '2026-01-01T00:00:00Z',
};

describe('useDetailComments', () => {
  it('does not keep another issue’s comments when the new request fails', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => {});
    const list = vi.spyOn(CommentsService, 'listTaskComments');
    list.mockReturnValueOnce(new CancelablePromise(resolve => resolve([comment])));
    list.mockImplementationOnce(() => new CancelablePromise((_, reject) => reject(new Error('Unavailable'))));

    const { result, rerender } = renderHook(({ id }) => useDetailComments(id, 'task'), { initialProps: { id: '4' } });
    await waitFor(() => expect(result.current.comments).toEqual([comment]));

    rerender({ id: '5' });
    await waitFor(() => expect(result.current.loading).toBe(false));
    expect(result.current.comments).toEqual([]);
    expect(error).toHaveBeenCalledOnce();
  });
});
