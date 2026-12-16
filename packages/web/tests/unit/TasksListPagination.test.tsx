import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { MemoryRouter, useLocation, useNavigate } from 'react-router-dom';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { TasksService } from '../../src/api/services/TasksService';
import { LinksService } from '../../src/api/services/LinksService';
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
  LinksService: { listIssueLinks: vi.fn() },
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

function mockChildLink(parentStatus = 'next') {
  type IssueLinks = Awaited<ReturnType<typeof LinksService.listIssueLinks>>;
  const link: IssueLinks[number] = {
    id: 10,
    sourceIssueId: 2,
    targetIssueId: 1,
    linkType: 'child',
    createdAt: '2026-12-09T00:00:00Z',
    direction: 'outgoing',
    targetIssue: { id: 1, type: 'task', title: 'Parent task', status: parentStatus },
  };
  vi.mocked(LinksService.listIssueLinks).mockImplementation(id =>
    Promise.resolve(id === '2' ? [link] : []) as ReturnType<typeof LinksService.listIssueLinks>
  );
}

function tasksAcrossStatuses() {
  return [
    { ...task('Child task'), id: 2, status: 'waiting', linkIds: [10] },
    { ...task('Other task'), id: 3 },
    { ...task('Parent task'), status: 'done' },
  ];
}

async function changePageSize(size: 50 | 100) {
  const trigger = await screen.findByRole('button', { name: /^Items per page/ });
  fireEvent.click(trigger);
  fireEvent.click(screen.getByRole('menuitemradio', { name: String(size) }));
}

describe('Task list pagination', () => {
  beforeEach(() => {
    vi.mocked(TasksService.listTasks).mockReset();
    vi.mocked(SearchService.keywordSearch).mockReset();
    vi.mocked(LinksService.listIssueLinks).mockReset().mockResolvedValue([]);
    localStorage.clear();
    vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    vi.stubGlobal('ResizeObserver', class {
      observe() {}
      disconnect() {}
    });
  });

  afterEach(() => vi.unstubAllGlobals());

  it('opens and closes a same-page Task branch independently of its detail link', async () => {
    vi.mocked(TasksService.listTasks).mockResolvedValue({
      data: [
        { ...task('Child task'), id: 2, linkIds: [10] },
        task('Parent task'),
        { ...task('Other task'), id: 3 },
      ],
      total: 3,
    });
    mockChildLink();
    renderTasks('/tasks?status=next');

    const toggle = await screen.findByRole('button', { name: 'Expand children of Parent task' });
    const detail = screen.getByRole('link', { name: /Parent task/ });
    expect(detail).toHaveAttribute('href', '/tasks/1?returnFilters=status%3Dnext');
    expect(detail).not.toContainElement(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    expect(toggle).toHaveTextContent('#1');
    expect(screen.queryByRole('heading', { name: 'Child task' })).not.toBeInTheDocument();

    fireEvent.click(toggle);
    expect(toggle).toHaveAccessibleName('Collapse children of Parent task');
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    expect(screen.getByRole('heading', { name: 'Child task' })).toBeInTheDocument();
    expect(screen.getByRole('heading', { name: 'Other task' })).toBeInTheDocument();
    expect(screen.getByText('3 tasks')).toBeInTheDocument();
    expect(screen.getByTestId('location')).toHaveTextContent('?status=next&pageSize=50');

    fireEvent.click(toggle);
    expect(screen.queryByRole('heading', { name: 'Child task' })).not.toBeInTheDocument();

    expect(LinksService.listIssueLinks).toHaveBeenCalledTimes(1);
  });

  it('opens every branch and closes them together without changing the result count', async () => {
    const title = (id: number) => `Task ${id}`;
    const parents = new Map([[2, 1], [3, 2], [4, 3], [5, 4], [6, 5], [8, 7]]);
    vi.mocked(TasksService.listTasks).mockResolvedValue({
      data: Array.from({ length: 8 }, (_, index) => {
        const id = index + 1;
        return { ...task(title(id)), id, linkIds: parents.has(id) ? [id + 10] : [] };
      }),
      total: 64,
    });
    vi.mocked(LinksService.listIssueLinks).mockImplementation(id => {
      const childId = Number(id);
      const parentId = parents.get(childId);
      const links: Awaited<ReturnType<typeof LinksService.listIssueLinks>> = parentId === undefined ? [] : [{
        id: childId + 10,
        sourceIssueId: childId,
        targetIssueId: parentId,
        linkType: 'child',
        createdAt: '2026-12-09T00:00:00Z',
        direction: 'outgoing',
        targetIssue: { id: parentId, type: 'task', title: title(parentId), status: 'next' },
      }];
      return Promise.resolve(links) as ReturnType<typeof LinksService.listIssueLinks>;
    });
    renderTasks();

    const visibleTasks = () => screen.getAllByRole('heading', { level: 2 }).map(heading => heading.textContent);
    const expandAll = await screen.findByRole('button', { name: 'Expand all' });
    expect(visibleTasks()).toEqual(['Task 1', 'Task 7']);
    expect(expandAll.parentElement).toContainElement(screen.getByText('64 tasks'));

    fireEvent.click(screen.getByRole('button', { name: 'Expand children of Task 1' }));
    expect(visibleTasks()).toEqual(['Task 1', 'Task 2', 'Task 7']);
    fireEvent.click(expandAll);
    expect(visibleTasks()).toEqual(Array.from({ length: 8 }, (_, index) => title(index + 1)));

    fireEvent.click(screen.getByRole('button', { name: 'Collapse children of Task 7' }));
    expect(visibleTasks()).not.toContain('Task 8');
    fireEvent.click(screen.getByRole('button', { name: 'Expand children of Task 7' }));
    fireEvent.click(screen.getByRole('button', { name: 'Close all' }));
    expect(visibleTasks()).toEqual(['Task 1', 'Task 7']);

    fireEvent.click(screen.getByRole('button', { name: 'Expand children of Task 1' }));
    expect(visibleTasks()).toEqual(['Task 1', 'Task 2', 'Task 7']);
    expect(screen.getByText('64 tasks')).toBeInTheDocument();
    expect(TasksService.listTasks).toHaveBeenCalledTimes(1);
  });

  it.each([
    ['/tasks?status=all', undefined],
    ['/tasks?label=work', 'work'],
  ])('groups cross-status Tasks on the same page at %s', async (url, label) => {
    const data = tasksAcrossStatuses().map(item => ({ ...item, labels: label ? [label] : [] }));
    vi.mocked(TasksService.listTasks).mockResolvedValue({ data, total: 64 });
    mockChildLink('done');
    renderTasks(url);

    const toggle = await screen.findByRole('button', { name: 'Expand children of Parent task' });
    expect(TasksService.listTasks).toHaveBeenLastCalledWith(
      undefined, undefined, label, undefined, undefined, undefined, undefined, 50, 0,
    );
    expect(screen.getAllByRole('heading', { level: 2 }).map(heading => heading.textContent))
      .toEqual(['Other task', 'Parent task']);

    fireEvent.click(toggle);
    expect(screen.getAllByRole('heading', { level: 2 }).map(heading => heading.textContent))
      .toEqual(['Other task', 'Parent task', 'Child task']);
    expect(screen.getByText('64 tasks')).toBeInTheDocument();

    // 親が次ページの取得結果に居ない場合、リンクがあっても子は通常の行に戻る。
    vi.mocked(TasksService.listTasks).mockResolvedValue({ data: [data[0]], total: 64 });
    fireEvent.click(within(screen.getByRole('navigation', { name: 'Pagination' }))
      .getByRole('button', { name: 'Next page' }));
    expect(await screen.findByRole('heading', { name: 'Child task' })).toBeInTheDocument();
    expect(toggle).not.toBeInTheDocument();
    expect(TasksService.listTasks).toHaveBeenLastCalledWith(
      undefined, undefined, label, undefined, undefined, undefined, undefined, 50, 50,
    );
  });

  it('groups cross-status keyword results in All and preserves exact-ID priority', async () => {
    const results = tasksAcrossStatuses().map(item => ({ ...item, matches: [], commentCount: 0 }));
    vi.mocked(SearchService.keywordSearch).mockResolvedValue({ results, total: 3, limit: 50, offset: 0 });
    mockChildLink('done');
    renderTasks('/tasks?status=all&q=1');

    const toggle = await screen.findByRole('button', { name: 'Expand children of Parent task' });
    expect(screen.getAllByRole('heading', { level: 2 }).map(heading => heading.textContent))
      .toEqual(['Parent task', 'Other task']);
    fireEvent.click(screen.getByRole('button', { name: 'Expand all' }));
    expect(toggle).toHaveAccessibleName('Collapse children of Parent task');
    expect(SearchService.keywordSearch).toHaveBeenLastCalledWith('1', 50, 0, 'task', undefined, undefined, undefined);
    expect(screen.getAllByRole('heading', { level: 2 }).map(heading => heading.textContent))
      .toEqual(['Parent task', 'Child task', 'Other task']);
  });

  it('starts at 50, then keeps each page size and offset in history', async () => {
    vi.mocked(TasksService.listTasks).mockResolvedValue({ data: [task('Next task')], total: 130 });
    const view = renderTasks();
    const pageSize = await screen.findByRole('button', { name: 'Items per page 50' });
    const pagination = screen.getByRole('navigation', { name: 'Pagination' });
    const next = within(pagination).getByRole('button', { name: 'Next page' });
    expect(pagination.nextElementSibling).toContainElement(pageSize);

    const requestRange = () => vi.mocked(TasksService.listTasks).mock.lastCall?.slice(-2);
    expect(requestRange()).toEqual([50, 0]);
    fireEvent.click(next);
    await waitFor(() => expect(requestRange()).toEqual([50, 50]));
    await changePageSize(100);
    await waitFor(() => expect(requestRange()).toEqual([100, 0]));
    expect(screen.getByTestId('location')).toHaveTextContent(/^\?pageSize=100$/);

    fireEvent.click(screen.getByRole('button', { name: 'Back in history' }));
    await waitFor(() => expect(requestRange()).toEqual([50, 50]));
    expect(pageSize).toHaveAccessibleName('Items per page 50');
    fireEvent.click(screen.getByRole('button', { name: 'Forward in history' }));
    await waitFor(() => expect(requestRange()).toEqual([100, 0]));

    view.unmount();
    renderTasks();
    expect(await screen.findByRole('button', { name: 'Items per page 100' })).toBeInTheDocument();
  });

  it('exposes the selected option and restores focus after closing or choosing', async () => {
    vi.mocked(TasksService.listTasks).mockResolvedValue({ data: [task('Next task')], total: 1 });
    renderTasks();
    const trigger = await screen.findByRole('button', { name: 'Items per page 50' });
    expect(screen.queryByRole('navigation', { name: 'Pagination' })).toBeNull();
    expect(trigger).toHaveAttribute('aria-expanded', 'false');

    trigger.focus();
    fireEvent.keyDown(trigger, { key: 'ArrowDown' });
    const menu = screen.getByRole('menu', { name: 'Items per page' });
    const show50 = within(menu).getByRole('menuitemradio', { name: '50', checked: true });
    const show100 = within(menu).getByRole('menuitemradio', { name: '100', checked: false });
    expect(menu).toHaveAttribute('id', trigger.getAttribute('aria-controls'));
    expect(within(menu).getAllByRole('menuitemradio')).toHaveLength(2);
    expect(show50).toHaveFocus();
    fireEvent.keyDown(show50, { key: 'ArrowUp' });
    expect(show100).toHaveFocus();
    fireEvent.keyDown(show100, { key: 'ArrowDown' });
    expect(show50).toHaveFocus();
    fireEvent.keyDown(show50, { key: 'Escape' });
    expect(screen.queryByRole('menu')).toBeNull();
    expect(trigger).toHaveFocus();

    fireEvent.keyDown(trigger, { key: 'ArrowUp' });
    const lastOption = screen.getByRole('menuitemradio', { name: '100' });
    expect(lastOption).toHaveFocus();
    fireEvent.click(lastOption);
    expect(screen.queryByRole('menu')).toBeNull();
    expect(trigger).toHaveAccessibleName('Items per page 100');
    expect(trigger).toHaveFocus();

    fireEvent.click(trigger);
    fireEvent.mouseDown(document.body);
    expect(screen.queryByRole('menu')).toBeNull();
  });

  it('resets a search to page one even when the current page is empty', async () => {
    vi.mocked(SearchService.keywordSearch).mockResolvedValue({ results: [], total: 0 });
    renderTasks('/tasks?q=example&status=waiting&label=work&page=2');
    await screen.findByRole('button', { name: 'Items per page 50' });
    expect(SearchService.keywordSearch).toHaveBeenLastCalledWith('example', 50, 50, 'task', 'waiting', 'work', undefined);
    await changePageSize(100);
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
    await changePageSize(100);
    await changePageSize(50);
    expect(await screen.findByText('Current task')).toBeInTheDocument();
    await act(async () => resolveOlder({ data: [task('Outdated task')], total: 10 }));
    expect(screen.queryByText('Outdated task')).toBeNull();
    expect(screen.getByText('Current task')).toBeInTheDocument();
  });
});
