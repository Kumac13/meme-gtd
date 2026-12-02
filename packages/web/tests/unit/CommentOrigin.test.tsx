import { act, fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ActivityList } from '../../src/components/ActivityCard';
import CommentSection from '../../src/components/CommentSection';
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

describe('creating issues from a comment', () => {
  beforeEach(() => {
    vi.spyOn(TasksService, 'createTask').mockResolvedValue({ id: 99 } as Awaited<ReturnType<typeof TasksService.createTask>>);
    vi.spyOn(MemosService, 'createMemo').mockResolvedValue({ id: 99 } as Awaited<ReturnType<typeof MemosService.createMemo>>);
    vi.spyOn(ArticlesService, 'createArticle').mockResolvedValue({ id: 99 } as Awaited<ReturnType<typeof ArticlesService.createArticle>>);
    vi.spyOn(ProjectsService, 'listProjects').mockResolvedValue([]);
    vi.spyOn(LabelsService, 'listLabels').mockResolvedValue([]);
  });

  afterEach(() => vi.restoreAllMocks());

  it.each([
    { type: 'Task', prefill: 'from:\n````\nOne\n\n```\nTwo\n```\n````', method: 'createTask' },
    { type: 'Memo', prefill: '> One\n> \n> ```\n> Two\n> ```', method: 'createMemo' },
    { type: 'Article', prefill: comment.bodyMd, method: 'createArticle' },
  ] as const)('creates a $type with the edited body and original comment identity', async ({ type, prefill, method }) => {
    renderFlow();
    fireEvent.click(screen.getByRole('button', { name: 'More options' }));
    await act(async () => fireEvent.click(screen.getByRole('button', { name: `Create ${type.toLowerCase()}` })));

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

it('links an ordinary link creation event to the original comment when it has provenance', () => {
  render(
    <MemoryRouter>
      <ActivityList activities={[{
        id: 7, issueId: 99, labelId: null, projectId: null, occurredAt, eventType: 'link.created', sourceType: 'api',
        payload: {
          link_type: 'derived_from', source_issue_id: 99, source_issue_type: 'article',
          target_issue_id: origin.issueId, target_issue_type: 'task',
          origin_issue_id: origin.issueId, origin_comment_id: origin.commentId,
        },
      }]} />
    </MemoryRouter>,
  );
  expect(screen.getByRole('link', { name: 'Linked from comment' })).toHaveAttribute('href', '/tasks/12#comment-34');
});
