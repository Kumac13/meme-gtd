import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { MemoryRouter, useLocation, useNavigate } from 'react-router-dom';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { TasksService } from '../../src/api/services/TasksService';
import { SearchService } from '../../src/api/services/SearchService';
import TasksList from '../../src/pages/TasksList';

vi.mock('../../src/api/services/TasksService', () => ({
  TasksService: { listTasks: vi.fn() },
}));
vi.mock('../../src/api/services/SearchService', () => ({
  SearchService: { keywordSearch: vi.fn() },
}));
vi.mock('../../src/api/services/ProjectsService', () => ({
  ProjectsService: { listProjects: async () => [] },
}));
vi.mock('../../src/api/services/LabelsService', () => ({
  LabelsService: { listLabels: async () => [] },
}));
vi.mock('../../src/api/services/LinksService', () => ({
  LinksService: { listIssueLinks: async () => [] },
}));

function Navigation() {
  const navigate = useNavigate();
  return <>
    <span data-testid="location">{useLocation().search}</span>
    <button onClick={() => navigate(-1)}>Back in history</button>
    <button onClick={() => navigate(1)}>Forward in history</button>
  </>;
}

function renderTasks(url = '/tasks') {
  return render(<MemoryRouter initialEntries={[url]}>
    <TasksList />
    <Navigation />
  </MemoryRouter>);
}

function task(title: string) {
  return {
    id: 1,
    type: 'task' as const,
    title,
    bodyMd: '',
    status: 'next',
    isBookmarked: false,
    scheduledOn: null,
    labels: [],
    linkIds: [],
    createdAt: '2026-12-09T00:00:00Z',
    updatedAt: '2026-12-09T00:00:00Z',
  };
}

describe('Task list pagination', () => {
  beforeEach(() => {
    vi.mocked(TasksService.listTasks).mockReset();
    vi.mocked(SearchService.keywordSearch).mockReset();
    localStorage.clear();
    vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
  });

  it('starts at 50, then keeps each page size and offset in history', async () => {
    vi.mocked(TasksService.listTasks).mockResolvedValue({ data: [task('Next task')], total: 130 });
    const view = renderTasks();
    const rows = await screen.findByRole('group', { name: 'Rows' });
    const show50 = within(rows).getByRole('button', { name: '50', pressed: true });
    const show100 = within(rows).getByRole('button', { name: '100', pressed: false });
    const pagination = screen.getByRole('navigation', { name: 'Pagination' });
    const next = within(pagination).getByRole('button', { name: 'Next page' });
    expect(pagination.nextElementSibling).toBe(rows);

    const requestRange = () => vi.mocked(TasksService.listTasks).mock.lastCall?.slice(-2);
    expect(requestRange()).toEqual([50, 0]);
    fireEvent.click(next);
    await waitFor(() => expect(requestRange()).toEqual([50, 50]));
    fireEvent.click(show100);
    await waitFor(() => expect(requestRange()).toEqual([100, 0]));
    expect(screen.getByTestId('location')).toHaveTextContent(/^\?pageSize=100$/);

    fireEvent.click(screen.getByRole('button', { name: 'Back in history' }));
    await waitFor(() => expect(requestRange()).toEqual([50, 50]));
    expect(show50).toHaveAttribute('aria-pressed', 'true');
    fireEvent.click(screen.getByRole('button', { name: 'Forward in history' }));
    await waitFor(() => expect(requestRange()).toEqual([100, 0]));

    view.unmount();
    renderTasks();
    expect(await screen.findByRole('button', { name: '100', pressed: true })).toBeInTheDocument();
  });

  it('resets a search to page one even when the current page is empty', async () => {
    vi.mocked(SearchService.keywordSearch).mockResolvedValue({ results: [], total: 0 });
    renderTasks('/tasks?q=example&status=waiting&label=work&page=2');
    const show100 = await screen.findByRole('button', { name: '100', pressed: false });
    expect(SearchService.keywordSearch).toHaveBeenLastCalledWith('example', 50, 50, 'task', 'waiting', 'work', undefined);
    fireEvent.click(show100);
    await waitFor(() => expect(SearchService.keywordSearch).toHaveBeenLastCalledWith('example', 100, 0, 'task', 'waiting', 'work', undefined));
    expect(screen.getByTestId('location')).toHaveTextContent('?q=example&status=waiting&label=work&pageSize=100');
  });

  it('ignores a previous page size response that arrives late', async () => {
    const listTasks = vi.mocked(TasksService.listTasks);
    listTasks.mockResolvedValueOnce({ data: [task('Initial task')], total: 10 });
    let resolveOlder!: (value: Awaited<ReturnType<typeof TasksService.listTasks>>) => void;
    const older = new Promise<Awaited<ReturnType<typeof TasksService.listTasks>>>((resolve) => {
      resolveOlder = resolve;
    });
    listTasks.mockReturnValueOnce(older as ReturnType<typeof TasksService.listTasks>);
    listTasks.mockResolvedValueOnce({ data: [task('Current task')], total: 10 });
    renderTasks();
    const show100 = await screen.findByRole('button', { name: '100', pressed: false });
    fireEvent.click(show100);
    fireEvent.click(screen.getByRole('button', { name: '50', pressed: false }));
    expect(await screen.findByText('Current task')).toBeInTheDocument();
    await act(async () => resolveOlder({ data: [task('Outdated task')], total: 10 }));
    expect(screen.queryByText('Outdated task')).toBeNull();
    expect(screen.getByText('Current task')).toBeInTheDocument();
  });
});
