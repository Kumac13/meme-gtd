import type { ReactNode } from 'react';
import { parseIssueIdQuery } from 'meme-gtd-shared';
import { useState, useEffect, useMemo, useCallback } from 'react';
import { useSearchParams } from 'react-router-dom';
import { TasksService } from '../api/services/TasksService';
import { SearchService } from '../api/services/SearchService';
import { ProjectsService } from '../api/services/ProjectsService';
import { LinksService } from '../api/services/LinksService';
import ItemList from '../components/ItemList';

import LabelFilterDropdown from '../components/LabelFilterDropdown';
import DateRangeFilterDropdown from '../components/DateRangeFilterDropdown';
import SearchInput from '../components/SearchInput';
import LoadingState from '../components/LoadingState';
import ErrorState from '../components/ErrorState';
import EmptyState from '../components/EmptyState';
import Pagination from '../components/Pagination';
import CopyResultsButtons from '../components/CopyResultsButtons';
import ProjectFilterDropdown from '../components/ProjectFilterDropdown';
import { ListPageLayout } from '../components/ListPageLayout';
import { ItemsPerPageMenu, ToggleFilterButton } from '../components/FilterControls';
import { useUrlFilters } from '../hooks/useUrlFilters';
import {
  validateStatus,
  validateBookmarked,
  updateStatusParam,
  updateBookmarkedParam,
  updateSearchParam,
  parseLabelParam,
  updateLabelParam,
  parseDateRangeParams,
  updateDateRangeParams,
} from '../utils/urlFilterHelpers';
import { useDocumentTitle } from '../hooks/useDocumentTitle';
import { arrangeByParent, parentIdFromLink, visibleTaskTree } from '../utils/taskHierarchy';
import { CompactTaskTreeBranches, CompactTaskTreeStart, TaskTreeDecoration, taskTreeLinkStyle } from './TaskTreeDecoration';
import { useMediaQuery } from '../hooks/useMediaQuery';

interface Task {
  id: number;
  title: string | null;
  bodyMd: string;
  status: string | null;
  isBookmarked: boolean;
  commentCount?: number;
  scheduledOn: string | null;
  labels?: string[];
  linkIds?: number[];
  preview?: string;
  createdAt: string;
  updatedAt: string;
}

interface Project {
  id: number;
  name: string;
  status: string;
}

const statusLabels: Record<string, string> = {
  all: 'All',
  inbox: 'Inbox',
  open: 'Open',
  next: 'Next',
  waiting: 'Waiting',
  scheduled: 'Scheduled',
  someday: 'Someday',
  done: 'Done',
  canceled: 'Canceled',
};

import { sortProjectsByStatus } from '../utils/projectStatus';

const statusOptions = ['all', 'inbox', 'open', 'next', 'waiting', 'scheduled', 'someday', 'done', 'canceled'];

const TASK_PAGE_SIZES = [50, 100] as const;
type TaskPageSize = typeof TASK_PAGE_SIZES[number];

const TASK_PAGE_SIZE_KEY = 'task-list-page-size';

function parsePageSize(value: string | null) {
  return TASK_PAGE_SIZES.find((size) => String(size) === value);
}

function loadPageSize() {
  try {
    return parsePageSize(localStorage.getItem(TASK_PAGE_SIZE_KEY)) ?? 50;
  } catch {
    return 50;
  }
}

/**
 * 表示中の Task それぞれの直接の親の ID を、既存の Issue リンク API から集める。
 * リンクを持たないと分かっている Task（linkIds が空）は問い合わせない。
 * 取得に失敗した Task は親なしとして扱い、一覧の表示は止めない。
 */
async function loadParentIds(items: Task[]): Promise<Map<number, number[]>> {
  const candidates = items.filter((item) => item.linkIds === undefined || item.linkIds.length > 0);
  const entries = await Promise.all(
    candidates.map(async (item): Promise<[number, number[]]> => {
      try {
        const links = await LinksService.listIssueLinks(String(item.id));
        const parentIds = links
          .map((link) => parentIdFromLink(item.id, link))
          .filter((id): id is number => id !== null);
        return [item.id, parentIds];
      } catch (err) {
        console.error('Error fetching task links:', err);
        return [item.id, []];
      }
    })
  );
  return new Map(entries);
}

export default function TasksList() {
  const [searchParams, setSearchParams] = useSearchParams();
  const { filters } = useUrlFilters();
  const statusFilter = validateStatus(searchParams.get('status'));
  const bookmarkFilter = validateBookmarked(searchParams.get('bookmarked'));
  const isDefaultStatusView = !searchParams.get('status');

  // Label filter from URL
  const labelsParam = searchParams.get('label');
  const selectedLabels = useMemo(() => parseLabelParam(labelsParam), [labelsParam]);

  // Project filter from URL
  const projectIdParam = searchParams.get('projectId') || '';
  const selectedProjectIds = useMemo(() => {
    if (!projectIdParam) return new Set<number>();
    return new Set(
      projectIdParam.split(',')
        .map(id => id.trim())
        .filter(id => id !== 'none')
        .map(id => parseInt(id, 10))
        .filter(id => !isNaN(id))
    );
  }, [projectIdParam]);

  const selectedNoneProject = useMemo(() => {
    return projectIdParam.split(',').map(s => s.trim()).includes('none');
  }, [projectIdParam]);

  // Schedule date range filter from URL
  const { from: scheduledFrom, to: scheduledTo } = useMemo(
    () => parseDateRangeParams(searchParams, 'scheduledFrom', 'scheduledTo'),
    [searchParams]
  );

  const [preferredPageSize, setPreferredPageSize] = useState(loadPageSize);
  const urlPageSize = parsePageSize(searchParams.get('pageSize'));
  const pageSize = urlPageSize ?? preferredPageSize;
  const requestedPage = Number(searchParams.get('page') ?? '1');
  const currentPage = Number.isSafeInteger(requestedPage) && requestedPage >= 1
    && Number.isSafeInteger((requestedPage - 1) * pageSize)
    ? requestedPage
    : 1;

  // 履歴ごとの表示件数を固定し、戻る・進むで同じページ範囲を復元する。
  useEffect(() => {
    if (urlPageSize !== undefined) return;
    const params = new URLSearchParams(searchParams);
    params.set('pageSize', String(pageSize));
    setSearchParams(params, { replace: true });
  }, [pageSize, searchParams, setSearchParams, urlPageSize]);

  // Set document title for tasks list
  useDocumentTitle('Tasks');

  const [tasks, setTasks] = useState<Task[]>([]);
  const [total, setTotal] = useState(0);
  const [initialLoading, setInitialLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [matchSnippets, setMatchSnippets] = useState<Record<number, string>>({});
  const [projects, setProjects] = useState<Project[]>([]);
  // 現在のページに取得した Task ID から直接の親の ID 一覧への対応
  const [parentIds, setParentIds] = useState<Map<number, number[]>>(new Map());

  const totalPages = Math.ceil(total / pageSize);

  // Load projects for filter dropdown
  useEffect(() => {
    ProjectsService.listProjects().then(data => {
      const mapped = data.map(p => ({ id: p.id, name: p.name, status: p.status }));
      setProjects(sortProjectsByStatus(mapped));
    }).catch(console.error);
  }, []);

  const searchParam = filters.parsedQuery.freeText;
  useEffect(() => {
    let active = true;

    async function fetchTasks() {
      try {
        setError(null);

        // Build label parameter from URL
        const labelParam = selectedLabels.size > 0
          ? Array.from(selectedLabels).join(',')
          : undefined;

        // If searching (labels or free-text) and on the default "next" view (status param absent),
        // broaden the search to all statuses.
        const isSearching = !!(selectedLabels.size > 0 || searchParam);

        const effectiveStatus = isSearching && isDefaultStatusView
          ? undefined
          : (statusFilter !== 'all' ? statusFilter : undefined);

        // Calculate offset for pagination
        const offset = (currentPage - 1) * pageSize;

        // Build projectId parameter
        const projectIdFilter = (() => {
          const parts: string[] = [];
          if (selectedNoneProject) parts.push('none');
          if (selectedProjectIds.size > 0) parts.push(...Array.from(selectedProjectIds).map(String));
          return parts.length > 0 ? parts.join(',') : undefined;
        })();

        if (searchParam) {
          // Use keyword search API — respect current status filter
          const searchStatus = statusFilter !== 'all' ? statusFilter : undefined;
          const response = await SearchService.keywordSearch(
            searchParam,
            pageSize,
            offset,
            'task',
            searchStatus || undefined,
            labelParam,
            bookmarkFilter ? 'true' : undefined,
          );
          if (!active) return;
          const mapped = response.results.map((r) => ({
            id: r.id,
            type: r.type,
            title: r.title,
            bodyMd: r.bodyMd,
            status: r.status,
            isBookmarked: r.isBookmarked,
            commentCount: r.commentCount,
            scheduledOn: null as string | null,
            labels: r.labels,
            createdAt: r.createdAt,
            updatedAt: r.updatedAt,
          }));
          const snippets: Record<number, string> = {};
          for (const r of response.results) {
            const match = r.matches[0];
            if (match) {
              if (match.field === 'comment') {
                snippets[r.id] = match.text;
              } else {
                const isTitleMatch = r.title && match.text === r.title;
                if (!isTitleMatch) {
                  snippets[r.id] = match.text;
                }
              }
            }
          }
          const parents = await loadParentIds(mapped);
          if (!active) return;
          setMatchSnippets(snippets);
          setTasks(mapped);
          setParentIds(parents);
          setTotal(response.total);
        } else {
          // Use list API
          const response = await TasksService.listTasks(
            effectiveStatus as 'inbox' | 'open' | 'next' | 'waiting' | 'scheduled' | 'someday' | 'done' | 'canceled' | undefined,
            undefined,
            labelParam,
            projectIdFilter,
            undefined,
            scheduledFrom || undefined,
            scheduledTo || undefined,
            pageSize,
            offset
          );
          if (!active) return;
          const loaded: Task[] = response?.data || [];
          const parents = await loadParentIds(loaded);
          if (!active) return;
          setMatchSnippets({});
          setTasks(loaded);
          setParentIds(parents);
          setTotal(response?.total || 0);
        }
      } catch (err) {
        if (!active) return;
        setError(err instanceof Error ? err.message : 'Failed to load tasks');
        console.error('Error fetching tasks:', err);
      } finally {
        if (active) setInitialLoading(false);
      }
    }

    fetchTasks();
    return () => { active = false; };
  }, [
    statusFilter, searchParam, isDefaultStatusView, currentPage, pageSize, selectedProjectIds,
    selectedNoneProject, selectedLabels, bookmarkFilter, scheduledFrom, scheduledTo,
  ]);

  const filteredTasks = useMemo(() => {
    return tasks.filter((task) => {
      if (bookmarkFilter && !task.isBookmarked) return false;
      return true;
    });
  }, [tasks, bookmarkFilter]);

  const compactTree = useMediaQuery('(width < 40rem)');
  const [collapsedWideTaskIds, setCollapsedWideTaskIds] = useState<ReadonlySet<number>>(() => new Set());
  const [expandedCompactTaskIds, setExpandedCompactTaskIds] = useState<ReadonlySet<number>>(() => new Set());
  const collapsedTaskIds = useMemo(() => compactTree
    ? new Set(filteredTasks.map(task => task.id).filter(id => !expandedCompactTaskIds.has(id)))
    : collapsedWideTaskIds, [compactTree, expandedCompactTaskIds, collapsedWideTaskIds, filteredTasks]);
  const setToggledTaskIds = compactTree ? setExpandedCompactTaskIds : setCollapsedWideTaskIds;
  const hierarchyRows = useMemo(() => {
    const requestedId = parseIssueIdQuery(filters.parsedQuery.freeText)?.id;
    return visibleTaskTree(arrangeByParent(filteredTasks, parentIds), collapsedTaskIds, requestedId, compactTree);
  }, [filteredTasks, parentIds, collapsedTaskIds, filters.parsedQuery.freeText, compactTree]);

  const arrangedTasks = hierarchyRows.map(row => row.item);
  const rowPresentation = new Map(hierarchyRows
    .filter(row => compactTree || row.depth > 0 || row.hasChildren)
    .map(row => {
      const collapsed = collapsedTaskIds.has(row.item.id);
      const title = row.item.title || `Task #${row.item.id}`;
      const onToggle = () => {
        setToggledTaskIds(current => {
          const next = new Set(current);
          if (next.has(row.item.id)) next.delete(row.item.id);
          else next.add(row.item.id);
          return next;
        });
      };
      return [row.item.id, {
        linkStyle: taskTreeLinkStyle(row),
        contentBeforeLink: compactTree
          ? <CompactTaskTreeBranches row={row} />
          : <TaskTreeDecoration row={row} collapsed={collapsed} onToggle={onToggle} />,
        ...(compactTree ? {
          compactTaskMetadata: (metadata: ReactNode) => (
            <>
              {row.hasChildren ? (
                <button
                  type="button"
                  aria-expanded={!collapsed}
                  aria-label={`${collapsed ? 'Expand' : 'Collapse'} children of ${title}`}
                  className="compact-task-tree-toggle relative pointer-events-auto cursor-pointer pb-0.5 text-left"
                  onClick={onToggle}
                >
                  {metadata}
                  {row.startsBranch && <CompactTaskTreeStart />}
                </button>
              ) : metadata}
              {row.overflowParentId !== undefined && <span className="ml-3">Child of #{row.overflowParentId}</span>}
            </>
          ),
        } : {}),
      }] as const;
    }));

  const copyExportFilters = useMemo(() => {
    const result: {
      query?: string;
      labels?: string[];
      dateFrom?: string;
      dateTo?: string;
      bookmarked?: boolean;
      projectIds?: number[];
      includeNoProject?: boolean;
      status?: string;
    } = {};
    if (filters.parsedQuery.freeText) {
      result.query = filters.parsedQuery.freeText;
    }
    if (selectedLabels.size > 0) {
      result.labels = Array.from(selectedLabels);
    }
    if (scheduledFrom) result.dateFrom = scheduledFrom;
    if (scheduledTo) result.dateTo = scheduledTo;
    if (bookmarkFilter) result.bookmarked = true;
    if (selectedProjectIds.size > 0) {
      result.projectIds = Array.from(selectedProjectIds);
    }
    if (selectedNoneProject) result.includeNoProject = true;
    // Mirror the effective status the fetch used so a scope="all" copy resolves
    // the same set the user sees. Label-only filtering on the default status
    // view broadens to all statuses (see fetchTasks's effectiveStatus); the
    // keyword and plain-list paths otherwise respect the selected status.
    const broadened =
      !filters.parsedQuery.freeText && selectedLabels.size > 0 && isDefaultStatusView;
    if (!broadened && statusFilter && statusFilter !== 'all') {
      result.status = statusFilter;
    }
    return result;
  }, [
    filters.parsedQuery.freeText,
    selectedLabels,
    scheduledFrom,
    scheduledTo,
    bookmarkFilter,
    selectedProjectIds,
    selectedNoneProject,
    statusFilter,
    isDefaultStatusView,
  ]);
  const copyExportItemIds = useMemo(
    () => filteredTasks.map((t) => t.id),
    [filteredTasks]
  );
  // Show Copy buttons only when the user has actively searched or filtered.
  // Status filter defaults to 'next', so we intentionally ignore it as the
  // baseline Tasks view and only count it as "active" when the user picked
  // something other than the default.
  const hasActiveFilters = useMemo(
    () =>
      !!filters.parsedQuery.freeText ||
      selectedLabels.size > 0 ||
      !!scheduledFrom ||
      !!scheduledTo ||
      bookmarkFilter ||
      selectedProjectIds.size > 0 ||
      selectedNoneProject,
    [
      filters.parsedQuery.freeText,
      selectedLabels,
      scheduledFrom,
      scheduledTo,
      bookmarkFilter,
      selectedProjectIds,
      selectedNoneProject,
    ]
  );

  const handleStatusFilterChange = (newStatus: string) => {
    const params = updateStatusParam(searchParams, newStatus as any);
    params.delete('page'); // Reset to page 1
    setSearchParams(params);
  };

  const handleBookmarkFilterChange = (newBookmarked: boolean) => {
    const params = updateBookmarkedParam(searchParams, newBookmarked);
    params.delete('page'); // Reset to page 1
    setSearchParams(params);
  };

  const handleLabelToggle = (labelName: string) => {
    const newLabels = new Set(selectedLabels);
    if (newLabels.has(labelName)) {
      newLabels.delete(labelName);
    } else {
      newLabels.add(labelName);
    }
    const params = updateLabelParam(searchParams, newLabels);
    params.delete('page');
    setSearchParams(params);
  };

  const handleClearLabels = () => {
    const params = updateLabelParam(searchParams, new Set());
    params.delete('page');
    setSearchParams(params);
  };

  const handleScheduleChange = (from: string, to: string) => {
    const params = updateDateRangeParams(searchParams, from, to, 'scheduledFrom', 'scheduledTo');
    params.delete('page');
    setSearchParams(params);
  };

  const handleScheduleClear = () => {
    const params = updateDateRangeParams(searchParams, '', '', 'scheduledFrom', 'scheduledTo');
    params.delete('page');
    setSearchParams(params);
  };

  const handleProjectToggle = (projectId: number) => {
    const params = new URLSearchParams(searchParams);
    const newIds = new Set(selectedProjectIds);
    if (newIds.has(projectId)) {
      newIds.delete(projectId);
    } else {
      newIds.add(projectId);
    }
    const parts: string[] = [];
    if (selectedNoneProject) parts.push('none');
    parts.push(...Array.from(newIds).map(String));
    if (parts.length === 0) {
      params.delete('projectId');
    } else {
      params.set('projectId', parts.join(','));
    }
    params.delete('page');
    setSearchParams(params);
  };

  const handleNoneProjectToggle = () => {
    const params = new URLSearchParams(searchParams);
    const parts: string[] = [];
    if (!selectedNoneProject) parts.push('none');
    if (selectedProjectIds.size > 0) parts.push(...Array.from(selectedProjectIds).map(String));
    if (parts.length === 0) {
      params.delete('projectId');
    } else {
      params.set('projectId', parts.join(','));
    }
    params.delete('page');
    setSearchParams(params);
  };

  const handleClearProjects = () => {
    const params = new URLSearchParams(searchParams);
    params.delete('projectId');
    params.delete('page');
    setSearchParams(params);
  };

  const handlePageChange = useCallback((page: number) => {
    const params = new URLSearchParams(searchParams);
    if (page === 1) {
      params.delete('page');
    } else {
      params.set('page', String(page));
    }
    setSearchParams(params);
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }, [searchParams, setSearchParams]);

  const handlePageSizeChange = (nextPageSize: TaskPageSize) => {
    if (nextPageSize === pageSize) return;

    setPreferredPageSize(nextPageSize);
    try {
      localStorage.setItem(TASK_PAGE_SIZE_KEY, String(nextPageSize));
    } catch (err) {
      console.error('Failed to save task page size:', err);
    }

    const params = new URLSearchParams(searchParams);
    params.set('pageSize', String(nextPageSize));
    params.delete('page');
    setSearchParams(params);
    window.scrollTo({ top: 0, behavior: 'smooth' });
  };

  const handleDelete = async (id: number) => {
    await TasksService.deleteTask(String(id));
    setTasks(tasks.filter((task) => task.id !== id));
    setTotal(prev => prev - 1);
  };

  const projectFilterLabel = useMemo(() => {
    const count = selectedProjectIds.size + (selectedNoneProject ? 1 : 0);
    if (count === 0) return 'Project';
    if (count === 1 && selectedNoneProject) return 'No Project';
    return `${count} Projects`;
  }, [selectedProjectIds, selectedNoneProject]);

  if (initialLoading) {
    return <LoadingState message="Loading tasks..." />;
  }

  if (error) {
    return <ErrorState error={error} title="Error loading tasks" />;
  }

  return (
    <ListPageLayout
      search={<SearchInput
          value={filters.searchQuery}
          onChange={(value) => {
            // Update search query and reset page number in one atomic operation
            const params = updateSearchParam(searchParams, value);
            params.delete('page');
            setSearchParams(params);
          }}
          placeholder="Search tasks"
        />}
      createTo="/tasks/new"
      createLabel="New Task"
      filters={<>
        {/* Label filter dropdown */}
        <LabelFilterDropdown
          selectedLabels={selectedLabels}
          onToggle={handleLabelToggle}
          onClear={handleClearLabels}
          countKey="taskCount"
        />

        <ProjectFilterDropdown
          projects={projects}
          selectedIds={selectedProjectIds}
          includesNoProject={selectedNoneProject}
          label={projectFilterLabel}
          onToggle={handleProjectToggle}
          onToggleNoProject={handleNoneProjectToggle}
          onClear={handleClearProjects}
        />

        {/* Schedule date range filter */}
        <DateRangeFilterDropdown
          dateFrom={scheduledFrom}
          dateTo={scheduledTo}
          onChange={handleScheduleChange}
          onClear={handleScheduleClear}
        />

        {/* Bookmark filter */}
        <ToggleFilterButton active={bookmarkFilter} onToggle={() => handleBookmarkFilterChange(!bookmarkFilter)}>Bookmarked</ToggleFilterButton>
      </>}
      secondaryFilters={<div className="mb-4 flex flex-wrap gap-2">
        {statusOptions.map((status) => (
          <ToggleFilterButton
            key={status}
            onToggle={() => handleStatusFilterChange(status)}
            active={statusFilter === status}
          >
            {statusLabels[status] || status}
          </ToggleFilterButton>
        ))}
      </div>}
      summary={filteredTasks.length > 0 ? <>
        {total} {total === 1 ? 'task' : 'tasks'}
        {hasActiveFilters && copyExportItemIds.length > 0 && <CopyResultsButtons type="tasks" filters={copyExportFilters} itemIds={copyExportItemIds} matchedComments={matchSnippets} />}
      </> : undefined}
      empty={filteredTasks.length === 0}
      emptyState={<EmptyState
          message={
            statusFilter === 'all' && !bookmarkFilter
              ? 'No tasks yet'
              : bookmarkFilter && statusFilter !== 'all'
              ? `No bookmarked ${statusLabels[statusFilter] || statusFilter} tasks`
              : bookmarkFilter
              ? 'No bookmarked tasks'
              : `No ${statusLabels[statusFilter] || statusFilter} tasks`
          }
          submessage={statusFilter === 'all' && !bookmarkFilter ? 'Create your first task to get started' : undefined}
        />}
      footer={<div className="@container mt-6 flex flex-wrap items-center justify-center gap-x-6 gap-y-3">
        <Pagination
          compact
          currentPage={currentPage}
          totalPages={totalPages}
          onPageChange={handlePageChange}
        />
        <ItemsPerPageMenu sizes={TASK_PAGE_SIZES} size={pageSize} onChange={handlePageSizeChange} />
      </div>}
    >
      <ItemList items={arrangedTasks} rowPresentation={rowPresentation} itemType="task" basePath="/tasks" currentFilters={searchParams} onDelete={handleDelete} matchSnippets={matchSnippets} searchQuery={filters.parsedQuery.freeText} />
    </ListPageLayout>
  );
}
