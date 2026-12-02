import TaskConversionActions from './TaskConversionActions';
import { useState, useEffect } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { TasksService } from '../api/services/TasksService';
import { MemosService } from '../api/services/MemosService';
import { ArticlesService } from '../api/services/ArticlesService';
import ItemDetail, { type Item, type Comment } from './ItemDetail';
import LoadingState from './LoadingState';
import ErrorState from './ErrorState';
import SidePanel from './SidePanel';
import type { IssueType } from 'meme-gtd-shared';
import { memoDetailTitle } from '../utils/memoDetailTitle';
import { useCopyItemContent } from '../hooks/useCopyItemContent';

interface BaseItem {
  id: number;
  title: string | null;
  bodyMd: string;
  meta?: {
    originalUrl?: string | null;
  };
  isBookmarked: boolean;
  labels?: string[];
  createdAt: string;
  updatedAt: string;
}

interface Task extends BaseItem {
  status: string | null;
  scheduledOn: string | null;
  endDate: string | null;
}

// Using shared IssueType

interface ItemDetailPanelProps {
  itemId: number | null;
  itemType: IssueType | null;
  onClose: () => void;
  onItemUpdated?: () => void;
}

export function ItemDetailPanel(props: ItemDetailPanelProps) {
  const { itemId, itemType } = props;
  if (!itemId || !itemType) return null;
  return <SelectedItemDetailPanel key={`${itemType}-${itemId}`} {...props} itemId={itemId} itemType={itemType} />;
}

function SelectedItemDetailPanel({ itemId, itemType, onClose, onItemUpdated }: ItemDetailPanelProps & {
  itemId: number;
  itemType: IssueType;
}) {
  const navigate = useNavigate();
  const [item, setItem] = useState<BaseItem | Task | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [bookmarking, setBookmarking] = useState(false);
  const [comments, setComments] = useState<Comment[]>([]);
  const { copiedFormat, copy: copyItemContent, copyWithJSON } = useCopyItemContent();

  useEffect(() => {
    let active = true;
    const request = itemType === 'task' ? TasksService.getTask(String(itemId))
      : itemType === 'article' ? ArticlesService.getArticle(String(itemId))
        : MemosService.getMemo(String(itemId));
    void request.then(response => {
      if (active) setItem(response as BaseItem | Task);
    }).catch((err: unknown) => {
      if (active) setError(err instanceof Error ? err.message : `Failed to load ${itemType}`);
    }).finally(() => {
      if (active) setLoading(false);
    });
    return () => {
      active = false;
      request.cancel();
    };
  }, [itemId, itemType]);

  const handleDelete = async () => {
    if (!itemId) return;

    try {
      setDeleting(true);
      if (itemType === 'task') {
        await TasksService.deleteTask(String(itemId));
      } else if (itemType === 'article') {
        await ArticlesService.deleteArticle(String(itemId));
      } else {
        await MemosService.deleteMemo(String(itemId));
      }
      onItemUpdated?.();
      onClose();
    } catch (err) {
      setError(err instanceof Error ? err.message : `Failed to delete ${itemType}`);
      console.error(`Error deleting ${itemType}:`, err);
      setDeleting(false);
    }
  };

  const handleBookmarkToggle = async () => {
    if (!itemId || !item) return;

    try {
      setBookmarking(true);
      if (itemType === 'task') {
        if (item.isBookmarked) {
          await TasksService.unbookmarkTask(String(itemId));
        } else {
          await TasksService.bookmarkTask(String(itemId));
        }
      } else {
        if (item.isBookmarked) {
          await MemosService.unbookmarkMemo(String(itemId));
        } else {
          await MemosService.bookmarkMemo(String(itemId));
        }
      }
      setItem({ ...item, isBookmarked: !item.isBookmarked });
      onItemUpdated?.();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update bookmark');
      console.error('Error toggling bookmark:', err);
    } finally {
      setBookmarking(false);
    }
  };

  const handleUpdate = (updatedItem: Item) => {
    setItem(updatedItem as BaseItem | Task);
    onItemUpdated?.();
  };

  const handleCommentsLoaded = (loadedComments: Comment[]) => {
    setComments(loadedComments);
  };

  const handleCopyAllContents = async () => {
    await copyItemContent({
      title: item?.title || null,
      body: item?.bodyMd || '',
      comments,
      includeTitle: itemType !== 'memo',
      sourceUrl: itemType === 'article' ? item?.meta?.originalUrl : undefined,
    });
  };

  const handleCopyAllContentsWithJSON = async () => {
    if (!item) return;
    await copyWithJSON({ item, comments });
  };

  const handleStatusChange = async (status: string) => {
    if (!itemId || itemType !== 'task') return;

    try {
      const updatedTask = await TasksService.updateTask(String(itemId), {
        status: status as 'inbox' | 'open' | 'next' | 'waiting' | 'scheduled' | 'someday' | 'done' | 'canceled'
      });
      setItem(updatedTask as Task);
      onItemUpdated?.();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update status');
      console.error('Error updating status:', err);
    }
  };

  const basePath = itemType === 'task' ? '/tasks' : itemType === 'article' ? '/articles' : '/memos';
  const displayTitle = itemType === 'memo' ? memoDetailTitle(item?.bodyMd ?? '')
    : item?.title || (itemType === 'task' ? 'Task' : 'Article');
  const titleLayout = itemType === 'memo' ? 'truncate' : 'min-w-0 max-h-[25dvh] overflow-y-auto [overflow-wrap:anywhere]';

  // Generate sidebarActions based on itemType
  const sidebarActions = itemType === 'task' ? (
    <>
      <button
        onClick={handleCopyAllContents}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900 mb-2"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 002 2h2a2 2 0 002-2M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m2 4H10m0 0l3-3m-3 3l3 3" />
        </svg>
        {copiedFormat === 'text' ? 'Copied!' : 'Copy All Contents'}
      </button>
      <button
        onClick={handleCopyAllContentsWithJSON}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900 mb-2"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m-7 1l-2 2 2 2m4-4l2 2-2 2" />
        </svg>
        {copiedFormat === 'json' ? 'Copied!' : 'Copy All Contents with JSON'}
      </button>
      <TaskConversionActions taskId={itemId} onConverted={() => { onItemUpdated?.(); onClose(); }} />
    </>
  ) : itemType === 'memo' ? (
    <>
      <button
        onClick={handleCopyAllContents}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900 mb-2"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 002 2h2a2 2 0 002-2M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m2 4H10m0 0l3-3m-3 3l3 3" />
        </svg>
        {copiedFormat === 'text' ? 'Copied!' : 'Copy All Contents'}
      </button>
      <button
        onClick={handleCopyAllContentsWithJSON}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900 mb-2"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m-7 1l-2 2 2 2m4-4l2 2-2 2" />
        </svg>
        {copiedFormat === 'json' ? 'Copied!' : 'Copy All Contents with JSON'}
      </button>
      <Link
        to={`/tasks/new?fromMemo=${itemId}`}
        onClick={onClose}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M5 10l7-7m0 0l7 7m-7-7v18" />
        </svg>
        Promote to Task
      </Link>
    </>
  ) : (
    <>
      <button
        onClick={handleCopyAllContents}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900 mb-2"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 002 2h2a2 2 0 002-2M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m2 4H10m0 0l3-3m-3 3l3 3" />
        </svg>
        {copiedFormat === 'text' ? 'Copied!' : 'Copy All Contents'}
      </button>
      <button
        onClick={handleCopyAllContentsWithJSON}
        className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900 mb-2"
      >
        <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m-7 1l-2 2 2 2m4-4l2 2-2 2" />
        </svg>
        {copiedFormat === 'json' ? 'Copied!' : 'Copy All Contents with JSON'}
      </button>
    </>
  );

  return (
    <SidePanel
      onClose={onClose}
      header={
        <div className="flex min-w-0 items-center gap-2">
            <h2 className={`text-lg font-semibold text-gray-900 ${titleLayout}`} title={itemType === 'memo' && !loading ? displayTitle : undefined}>
              {loading ? 'Loading...' : displayTitle}
            </h2>
            <button
              onClick={() => {
                onClose();
                navigate(`${basePath}/${itemId}`);
              }}
              className="text-gray-500 hover:text-github-green-600 text-sm font-medium flex-shrink-0"
            >
              #{itemId}
            </button>
        </div>
      }
    >
      {loading && <LoadingState message={`Loading ${itemType}...`} />}

      {error && !loading && (
        <ErrorState error={error} title={`Error loading ${itemType}`} />
      )}

      {!loading && !error && item && (
        <ItemDetail
          item={item as Item}
          itemType={itemType}
          onDelete={handleDelete}
          onBookmarkToggle={itemType !== 'article' ? handleBookmarkToggle : undefined}
          onUpdate={handleUpdate}
          onStatusChange={itemType === 'task' ? handleStatusChange : undefined}
          deleting={deleting}
          bookmarking={itemType !== 'article' ? bookmarking : undefined}
          mode="panel"
          onBeforeNavigate={onClose}
          sidebarActions={sidebarActions}
          onCommentsLoaded={handleCommentsLoaded}
          onRelationsChanged={onItemUpdated}
        />
      )}
    </SidePanel>
  );
}
