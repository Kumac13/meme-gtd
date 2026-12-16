import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { ActivityLogEntry } from '../../src/utils/activityLogHelpers';
import { ActivityList } from '../../src/components/ActivityCard';
import CommentSection from '../../src/components/CommentSection';
import TaskDetail from '../../src/pages/TaskDetail';
import { ApiError } from '../../src/api/core/ApiError';
import TaskNew from '../../src/pages/TaskNew';
import MemoNew from '../../src/pages/MemoNew';
import ArticleNew from '../../src/pages/Articles/ArticleNew';
import { TasksService } from '../../src/api/services/TasksService';
import { MemosService } from '../../src/api/services/MemosService';
import { ArticlesService } from '../../src/api/services/ArticlesService';
import { ProjectsService } from '../../src/api/services/ProjectsService';
import { LabelsService } from '../../src/api/services/LabelsService';

const occurredAt = '2026-12-02T00:00:00Z';
const origin = { issueId: 12, commentId: 34 };
const comment = { id: origin.commentId, issueId: origin.issueId, bodyMd: 'One\n\n```\nTwo\n```', createdAt: occurredAt, updatedAt: occurredAt };

function LocationOutput() {
  const { pathname, hash } = useLocation();
  return <output aria-label="Location">{pathname}{hash}</output>;
}

function renderFlow() {
  render(
    <MemoryRouter initialEntries={['/tasks/12']}>
      <LocationOutput />
      <Routes>
        <Route path="/tasks/12" element={
          <CommentSection comments={[comment]} loading={false} issueType="task"
            onAddComment={vi.fn()} onUpdateComment={vi.fn()} onDeleteComment={vi.fn()} />
        } />
        <Route path="/tasks/new" element={<TaskNew />} />
        <Route path="/memos/new" element={<MemoNew />} />
        <Route path="/articles/new" element={<ArticleNew />} />
        <Route path="/:collection/99" element={<p>Created issue</p>} />
      </Routes>
    </MemoryRouter>,
  );
}

afterEach(() => vi.restoreAllMocks());

describe('creating issues from a comment', () => {
  beforeEach(() => {
    vi.spyOn(TasksService, 'createTask').mockResolvedValue({ id: 99 } as Awaited<ReturnType<typeof TasksService.createTask>>);
    vi.spyOn(MemosService, 'createMemo').mockResolvedValue({ id: 99 } as Awaited<ReturnType<typeof MemosService.createMemo>>);
    vi.spyOn(ArticlesService, 'createArticle').mockResolvedValue({ id: 99 } as Awaited<ReturnType<typeof ArticlesService.createArticle>>);
    vi.spyOn(ProjectsService, 'listProjects').mockResolvedValue([]);
    vi.spyOn(LabelsService, 'listLabels').mockResolvedValue([]);
  });


  it.each([
    { type: 'Task', prefill: 'from: #12\n````md\nOne\n\n```\nTwo\n```\n````', method: 'createTask' },
    { type: 'Memo', prefill: '> One\n> \n> ```\n> Two\n> ```', method: 'createMemo' },
    { type: 'Article', prefill: comment.bodyMd, method: 'createArticle' },
  ] as const)('creates a $type with the edited body and original comment identity', async ({ type, prefill, method }) => {
    renderFlow();
    fireEvent.click(screen.getByRole('button', { name: 'More options' }));
    await act(async () => fireEvent.click(screen.getByRole('button', { name: `Create ${type.toLowerCase()}` })));

    if (type !== 'Memo') {
      expect(screen.getByRole('button', { name: 'Links (1)' })).toBeVisible();
      expect(screen.getByText('Derived from')).toBeVisible();
      expect(screen.getByText('Issue #12 · Comment #34')).toBeVisible();
    }
    const body = screen.getByRole('textbox', { name: /Markdown/ });
    expect(body).toHaveValue(prefill);
    if (type !== 'Memo') {
      fireEvent.change(screen.getByRole('textbox', { name: /Title/ }), { target: { value: 'Edited title' } });
    }
    fireEvent.change(body, { target: { value: 'Edited body' } });
    await act(async () => fireEvent.click(screen.getByRole('button', { name: `Create ${type}` })));

    const create = { createTask: TasksService.createTask, createMemo: MemosService.createMemo, createArticle: ArticlesService.createArticle };
    expect(create[method]).toHaveBeenCalledWith(expect.objectContaining({ bodyMd: 'Edited body', commentOrigin: origin }));
    expect(screen.getByText('Created issue')).toBeVisible();
  });

  it('returns to the exact source comment on cancel without creating an issue', async () => {
    vi.spyOn(HTMLElement.prototype, 'getClientRects').mockReturnValue({ length: 1 } as DOMRectList);
    renderFlow();
    fireEvent.click(screen.getByRole('button', { name: 'More options' }));
    await act(async () => fireEvent.click(screen.getByRole('button', { name: 'Create memo' })));
    fireEvent.click(screen.getByRole('button', { name: 'Cancel' }));

    expect(screen.getByLabelText('Location')).toHaveTextContent('/tasks/12#comment-34');
    expect(document.activeElement).toHaveTextContent('One');
    expect(MemosService.createMemo).not.toHaveBeenCalled();
  });
});

it('opens the original comment after its Task has been transferred to a Memo', async () => {
  const url = '/api/tasks/12';
  const taskRequest = vi.spyOn(TasksService, 'getTask').mockRejectedValue(
    new ApiError({ method: 'GET', url }, { url, ok: false, status: 404, statusText: 'Not Found', body: null }, 'Task not found'),
  );
  const memoRequest = vi.spyOn(MemosService, 'getMemo').mockResolvedValue(
    { id: origin.issueId } as Awaited<ReturnType<typeof MemosService.getMemo>>,
  );
  const activity: ActivityLogEntry = {
    id: 7, issueId: 99, labelId: null, projectId: null, occurredAt, eventType: 'link.created', sourceType: 'api',
    payload: {
      link_type: 'derived_from', source_issue_id: 99, source_issue_type: 'article',
      target_issue_id: origin.issueId, target_issue_type: 'task',
      origin_issue_id: origin.issueId, origin_comment_id: origin.commentId,
    },
  };
  vi.spyOn(HTMLElement.prototype, 'getClientRects').mockReturnValue({ length: 1 } as DOMRectList);

  render(
    <MemoryRouter initialEntries={['/activity']}>
      <LocationOutput />
      <Routes>
        <Route path="/tasks/:id" element={<TaskDetail />} />
        <Route path="/memos/:id" element={
          <CommentSection comments={[comment]} loading={false} issueType="memo"
            onAddComment={vi.fn()} onUpdateComment={vi.fn()} onDeleteComment={vi.fn()} />
        } />
        <Route path="/activity" element={<ActivityList activities={[activity]} />} />
      </Routes>
    </MemoryRouter>,
  );
  const fromComment = screen.getByRole('link', { name: 'Linked from comment' });
  expect(fromComment).toHaveAttribute('href', '/tasks/12#comment-34');
  fireEvent.click(fromComment);
  await waitFor(() => expect(screen.getByLabelText('Location')).toHaveTextContent('/memos/12#comment-34'));
  expect(taskRequest).toHaveBeenCalledWith('12');
  expect(memoRequest).toHaveBeenCalledWith('12');
  expect(document.activeElement).toHaveTextContent('One');
});
