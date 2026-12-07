import { useInitialCommentStatus } from '../hooks/useInitialComment';
import { preloadCommentTrees } from '../utils/commentRenderCache';
import { useCommentBodySchedule } from '../hooks/useCommentBodySchedule';
import { useDetailIssueLinks } from '../hooks/useDetailIssueLinks';
import type { IssueReferenceTitles } from '../utils/issueReferenceTitles';
import LinkSection from '../components/LinkSection';
import ShowLinks from '../components/ShowLinks';
import { ActivityRow } from '../components/CommentSection';
import type { ActivityLogEntry } from '../utils/activityLogHelpers';
import { memo, useState, useEffect, useCallback, useRef, useSyncExternalStore } from 'react';
import { useParams, useNavigate, Link } from 'react-router-dom';
import type { IssueType } from 'meme-gtd-shared';
import { MemosService } from '../api/services/MemosService';
import { CommentsService } from '../api/services/CommentsService';
import ItemDetail, { type Comment } from '../components/ItemDetail';
import { useCopyItemContent } from '../hooks/useCopyItemContent';
import { ItemDetailPanel } from '../components/ItemDetailPanel';
import LoadingState from '../components/LoadingState';
import ErrorState from '../components/ErrorState';
import { useDocumentTitle } from '../hooks/useDocumentTitle';
import { memoDetailTitle } from '../utils/memoDetailTitle';
import { MarkdownRenderer } from '../utils/markdown';
import { LabelBadge } from '../components/LabelBadge';
import MobileFloatingComposer from '../components/MobileFloatingComposer';
import { formatTimelineTime, shouldShowGapTimestamp } from '../utils/memoTimeline';
import { useCopyToClipboard } from '../hooks/useCopyToClipboard';
import { buildCommentQuote } from '../utils/copyContent';
import { useAutoGrow } from '../hooks/useAutoGrow';
import { ProjectsSection } from '../components/ProjectsSection';
import { LabelsSection } from '../components/LabelsSection';
import type { CommentDraft } from '../utils/commentOrigin';
import { useCommentCreationActions } from '../hooks/useCommentDraft';
import { useCommentAnchor } from '../hooks/useCommentAnchor';
import { ActionMenu } from '../components/ActionMenu';

interface Memo {
  id: number;
  title: string | null;
  bodyMd: string;
  isBookmarked: boolean;
  labels?: string[];
  createdAt: string;
  updatedAt: string;
}

interface MobileThreadItemProps {
  issueReferenceTitles: IssueReferenceTitles;
  content: string;
  createdAt: string;
  labels?: string[];
  showInlineTime?: boolean;
  showMenu?: boolean;
  quoteIssueId?: number;
  renderBody?: boolean;
  commentDraft?: CommentDraft;
  onSave: (content: string) => Promise<void>;
  onDelete: () => Promise<void>;
}

function MobileThreadItem({
  issueReferenceTitles,
  content,
  createdAt,
  labels,
  showInlineTime = false,
  showMenu = true,
  quoteIssueId,
  renderBody = true,
  commentDraft,
  onSave,
  onDelete,
}: MobileThreadItemProps) {
  const [isEditing, setIsEditing] = useState(false);
  const [value, setValue] = useState(content);
  const [saving, setSaving] = useState(false);
  const textareaRef = useRef<HTMLTextAreaElement>(null);
  const { copied, copy } = useCopyToClipboard();

  const createActions = useCommentCreationActions(commentDraft);
  const anchor = useCommentAnchor(commentDraft?.origin.commentId);

  useAutoGrow(textareaRef, value, isEditing);

  useEffect(() => {
    if (!isEditing) {
      setValue(content);
    }
  }, [content, isEditing]);

  const handleSave = async () => {
    if (!value.trim()) return;
    try {
      setSaving(true);
      await onSave(value);
      setIsEditing(false);
    } finally {
      setSaving(false);
    }
  };

  const handleDelete = async () => {
    if (!window.confirm('Are you sure you want to delete this?')) return;
    await onDelete();
  };

  return (
    <div {...anchor} className="group relative py-1">
      {showInlineTime && (
        <div className="mb-1 text-[11px] text-gray-400">{formatTimelineTime(createdAt)}</div>
      )}

      {!isEditing && showMenu && (
        <ActionMenu
          wrapperClassName="absolute right-0 top-0"
          buttonClassName="rounded p-1 text-gray-500"
          menuClassName="absolute right-0 top-6 z-20 mt-1 w-32 rounded-md border border-gray-200 bg-white shadow-lg"
          items={[
            { label: 'Edit', onSelect: () => setIsEditing(true) },
            { label: copied ? 'Copied!' : 'Copy', onSelect: () => copy(content) },
            ...(quoteIssueId === undefined ? [] : [{
              label: 'Copy as quote',
              onSelect: async () => { await copy(buildCommentQuote(content, quoteIssueId)); },
            }]),
            ...createActions,
            { label: 'Delete', onSelect: handleDelete, destructive: true },
          ]}
        />
      )}

      {isEditing ? (
        <div>
          <textarea
            ref={textareaRef}
            rows={2}
            value={value}
            onChange={(event) => setValue(event.target.value)}
            className="min-h-[44px] max-h-[50vh] w-full resize-none rounded-md border border-gray-300 px-3 py-2 text-sm text-gray-900 focus:outline-none focus:ring-2 focus:ring-github-green-500"
          />
          <div className="mt-2 flex justify-end gap-2">
            <button
              type="button"
              onClick={() => {
                setIsEditing(false);
                setValue(content);
              }}
              disabled={saving}
              className="px-3 py-1 text-sm text-gray-600 hover:text-gray-800 disabled:opacity-60"
            >
              Cancel
            </button>
            <button
              type="button"
              onClick={() => void handleSave()}
              disabled={saving || !value.trim()}
              className="rounded-md bg-github-green-600 px-3 py-1 text-sm text-white hover:bg-github-green-700 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {saving ? 'Saving...' : 'Save'}
            </button>
          </div>
        </div>
      ) : (
        <div className="prose prose-sm prose-p:my-0 prose-li:my-0 prose-p:text-[13px] prose-p:leading-6 max-w-none [overflow-wrap:anywhere] pr-8 text-gray-700" aria-busy={!renderBody || undefined}>
          {renderBody && <MarkdownRenderer
            content={content}
            issueReferenceTitles={issueReferenceTitles}
            commentId={commentDraft?.origin.commentId}
          />}
        </div>
      )}

      {labels && labels.length > 0 && (
        <div className="mt-1 flex flex-wrap gap-1">
          {labels.map((label) => (
            <LabelBadge key={label} name={label} />
          ))}
        </div>
      )}
    </div>
  );
}

interface MobileCommentRowProps {
  comment: Comment;
  renderBody: boolean;
  issueReferenceTitles: IssueReferenceTitles;
  onSave: (commentId: number, bodyMd: string) => Promise<void>;
  onDelete: (commentId: number) => Promise<void>;
}

const MobileCommentRow = memo(function MobileCommentRow({
  comment, renderBody, issueReferenceTitles, onSave, onDelete,
}: MobileCommentRowProps) {
  return (
    <MobileThreadItem
      content={comment.bodyMd}
      renderBody={renderBody}
      quoteIssueId={comment.issueId}
      commentDraft={{
        issueType: 'memo',
        origin: { issueId: comment.issueId, commentId: comment.id },
        bodyMd: comment.bodyMd,
      }}
      issueReferenceTitles={issueReferenceTitles}
      createdAt={comment.createdAt}
      showMenu
      onSave={(bodyMd) => onSave(comment.id, bodyMd)}
      onDelete={() => onDelete(comment.id)}
    />
  );
});

export default function MemoDetail() {
  const { id } = useParams<{ id: string }>();
  // 保存中に移動した場合も、応答先の表示状態をメモ単位で持つ。
  return <MemoDetailPage key={id} id={id} />;
}

// JSXは2つのレスポンシブレイアウトを維持し、非表示側のコメント本文解析を省く。
const desktopMemoLayout = () => window.matchMedia?.('(min-width: 40rem)');
const subscribeMemoLayout = (callback: () => void) => {
  const query = desktopMemoLayout();
  query?.addEventListener('change', callback);
  return () => query?.removeEventListener('change', callback);
};
const isDesktopMemoLayout = () => desktopMemoLayout()?.matches;

function MemoDetailPage({ id }: { id?: string }) {
  const navigate = useNavigate();

  const [memo, setMemo] = useState<Memo | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [bookmarking, setBookmarking] = useState(false);
  const [selectedItem, setSelectedItem] = useState<{ id: number; type: IssueType } | null>(null);
  const { copiedFormat, copy: copyItemContent, copyWithJSON } = useCopyItemContent();
  const [activityRevision, setActivityRevision] = useState(0);
  const isCurrentMemo = memo?.id === Number(id);
  const issueLinks = useDetailIssueLinks(isCurrentMemo ? memo?.id : undefined, 'memo');
  const [activities, setActivities] = useState<ActivityLogEntry[]>([]);
  const [threadComments, setThreadComments] = useState<Comment[]>([]);
  useInitialCommentStatus(!loading && Boolean(error), loading ? undefined : threadComments);
  const desktopLayout = useSyncExternalStore(subscribeMemoLayout, isDesktopMemoLayout, () => undefined);
  const shouldRenderMobileComment = useCommentBodySchedule(threadComments, desktopLayout !== true);
  const refreshRelations = useCallback(() => {
    issueLinks.refresh();
    setActivityRevision(value => value + 1);
  }, [issueLinks.refresh]);

  const titleText = memo ? memoDetailTitle(memo.bodyMd) : null;
  useDocumentTitle(titleText);

  useEffect(() => {
    let active = true;
    async function fetchMemo() {
      if (!id) {
        setError('Memo ID is required');
        setLoading(false);
        return;
      }

      try {
        setLoading(true);
        setError(null);
        const [response, commentResponse] = await Promise.all([
          MemosService.getMemo(id),
          CommentsService.listMemoComments(id),
        ]);
        if (!active) return;
        setMemo(response as Memo);
        setThreadComments(commentResponse);
        void preloadCommentTrees(commentResponse);
      } catch (err) {
        if (!active) return;
        setError(err instanceof Error ? err.message : 'Failed to load memo');
        console.error('Error fetching memo:', err);
      } finally {
        if (active) setLoading(false);
      }
    }

    fetchMemo();
    return () => { active = false; };
  }, [id]);

  const handleDelete = async () => {
    if (!id) return;

    try {
      setDeleting(true);
      await MemosService.deleteMemo(id);
      navigate('/memos');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to delete memo');
      console.error('Error deleting memo:', err);
      setDeleting(false);
    }
  };

  const handleBookmarkToggle = async () => {
    if (!id || !memo) return;

    try {
      setBookmarking(true);
      if (memo.isBookmarked) {
        await MemosService.unbookmarkMemo(id);
      } else {
        await MemosService.bookmarkMemo(id);
      }
      setMemo({ ...memo, isBookmarked: !memo.isBookmarked });
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update bookmark');
      console.error('Error toggling bookmark:', err);
    } finally {
      setBookmarking(false);
    }
  };

  const handleItemClick = useCallback((itemId: number, itemType: IssueType) => {
    setSelectedItem({ id: itemId, type: itemType });
  }, []);

  const handlePanelClose = useCallback(() => {
    setSelectedItem(null);
  }, []);

  const handleCopyAllContents = async () => {
    await copyItemContent({
      title: null,
      body: memo?.bodyMd || '',
      comments: threadComments,
      includeTitle: false,
    });
  };

  const handleCopyAllContentsWithJSON = async () => {
    if (!memo) return;
    await copyWithJSON({ item: memo, comments: threadComments });
  };

  const applyMemoUpdate = useCallback((updated: Memo) => {
    if (updated.id === Number(id)) setMemo(updated);
  }, [id]);

  const handleMemoUpdate = useCallback(async (bodyMd: string) => {
    if (!id || !memo) return;
    const updated = await MemosService.updateMemo(id, { bodyMd });
    applyMemoUpdate(updated);
    refreshRelations();
  }, [id, memo, applyMemoUpdate, refreshRelations]);

  const handleReplySubmit = useCallback(async (bodyMd: string) => {
    if (!id) return;
    try {
      const created = await CommentsService.createMemoComment(id, { bodyMd });
      setThreadComments(previous => [...previous, created].sort(
        (a, b) => a.createdAt.localeCompare(b.createdAt) || a.id - b.id,
      ));
      refreshRelations();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to add reply');
      console.error('Error creating reply:', err);
    }
  }, [id, refreshRelations]);

  const handleReplyUpdate = useCallback(async (commentId: number, bodyMd: string) => {
    if (!id) return;
    const updated = await CommentsService.updateMemoComment(id, String(commentId), { bodyMd });
    setThreadComments((prev) => prev.map((comment) => (
      comment.id === commentId && comment.updatedAt <= updated.updatedAt ? updated : comment
    )));
    refreshRelations();
  }, [id, refreshRelations]);

  const handleReplyDelete = useCallback(async (commentId: number) => {
    if (!id) return;
    await CommentsService.deleteMemoComment(id, String(commentId));
    setThreadComments((prev) => prev.filter((comment) => comment.id !== commentId));
  }, [id]);

  const handleLabelsChanged = useCallback(async () => {
    if (!id) return;
    const refreshed = await MemosService.getMemo(id);
    applyMemoUpdate(refreshed);
  }, [id, applyMemoUpdate]);

  if (loading || (memo && !isCurrentMemo && !error)) {
    return <LoadingState message="Loading memo..." />;
  }

  if (error || !memo) {
    return <ErrorState error={error || 'Memo not found'} title="Error loading memo" />;
  }

  const thread = [
    ...threadComments.map(comment => ({ time: comment.createdAt, comment, activity: null })),
    ...activities.map(activity => ({ time: activity.occurredAt, activity, comment: null })),
  ].sort((left, right) => left.time.localeCompare(right.time));

  return (
    <div className="relative">
      <div className="sm:hidden mx-auto flex h-[calc(100dvh-4rem)] max-w-4xl flex-col overflow-hidden bg-white">
        <div className="min-h-0 flex-1 overflow-y-auto overscroll-y-contain px-4 py-2">
          <div className="pb-1">
            <div className="mb-1 flex items-center gap-2">
              <h1 className="flex min-w-0 flex-1 items-baseline gap-2 text-sm font-semibold text-gray-900">
                <span className="truncate" title={titleText ?? undefined}>{titleText}</span>
                <span className="shrink-0 text-xs font-normal text-gray-500">#{memo.id}</span>
              </h1>
              <button
                type="button"
                onClick={() => void handleBookmarkToggle()}
                disabled={bookmarking}
                className="inline-flex shrink-0 items-center rounded p-1 text-gray-500 hover:bg-gray-100 hover:text-gray-700 disabled:cursor-not-allowed disabled:opacity-50"
                title={memo.isBookmarked ? 'Unbookmark' : 'Bookmark'}
                aria-label={memo.isBookmarked ? 'Unbookmark memo' : 'Bookmark memo'}
              >
                {memo.isBookmarked ? (
                  <svg className="h-4 w-4" fill="currentColor" viewBox="0 0 16 16" aria-hidden="true">
                    <path d="M3 2.75C3 1.784 3.784 1 4.75 1h6.5c.966 0 1.75.784 1.75 1.75v11.5a.75.75 0 0 1-1.227.579L8 11.722l-3.773 3.107A.75.75 0 0 1 3 14.25Z" />
                  </svg>
                ) : (
                  <svg className="h-4 w-4" fill="currentColor" viewBox="0 0 16 16" aria-hidden="true">
                    <path d="M3 2.75C3 1.784 3.784 1 4.75 1h6.5c.966 0 1.75.784 1.75 1.75v11.5a.75.75 0 0 1-1.227.579L8 11.722l-3.773 3.107A.75.75 0 0 1 3 14.25Zm1.75-.25a.25.25 0 0 0-.25.25v9.91l3.023-2.489a.75.75 0 0 1 .954 0l3.023 2.49V2.75a.25.25 0 0 0-.25-.25Z" />
                  </svg>
                )}
              </button>
            </div>
            <MobileThreadItem
              content={memo.bodyMd}
              issueReferenceTitles={issueLinks.titles}
              createdAt={memo.createdAt}
              labels={memo.labels}
              showInlineTime
              showMenu
              onSave={handleMemoUpdate}
              onDelete={handleDelete}
            />
          </div>

          <div className="pt-0.5">
            {thread.map(({ comment, activity }, index) => {
              if (activity) return (
                <div key={`activity-${activity.id}`} className="relative">
                  <span className="absolute inset-y-0 left-[31px] w-0.5 bg-gray-300" />
                  <ActivityRow activity={activity} issueId={memo.id} />
                </div>
              );
              const prevCreatedAt = index > 0 ? thread[index - 1].time : memo.createdAt;
              return (
                <div key={comment.id}>
                  {shouldShowGapTimestamp(prevCreatedAt, comment.createdAt) && (
                    <div className="pb-1 text-[11px] text-gray-400">{formatTimelineTime(comment.createdAt)}</div>
                  )}
                  <MobileCommentRow
                    comment={comment}
                    renderBody={shouldRenderMobileComment(comment.id)}
                    issueReferenceTitles={issueLinks.titles}
                    onSave={handleReplyUpdate}
                    onDelete={handleReplyDelete}
                  />
                </div>
              );
            })}
          </div>

          <div className="mt-3 space-y-3">
            {issueLinks.links.some(link => link.originIssueId != null) && (
              <LinkSection
                itemId={memo.id}
                itemType="memo"
                issueLinks={issueLinks}
                onIssueLinksChanged={refreshRelations}
              />
            )}
            <ProjectsSection itemId={memo.id} itemType="memo" />
            <LabelsSection
              itemId={memo.id}
              itemType="memo"
              assignedLabels={memo.labels || []}
              onLabelsChanged={handleLabelsChanged}
            />
          </div>

          <button
            type="button"
            onClick={handleCopyAllContents}
            className="mt-3 inline-flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900"
          >
            <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 002 2h2a2 2 0 002-2M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m2 4H10m0 0l3-3m-3 3l3 3" />
            </svg>
            {copiedFormat === 'text' ? 'Copied!' : 'Copy All Contents'}
          </button>
          <button
            type="button"
            onClick={handleCopyAllContentsWithJSON}
            className="mt-3 inline-flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900"
          >
            <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 5H6a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2v-1M8 5a2 2 0 002 2h2a2 2 0 002-2M8 5a2 2 0 012-2h2a2 2 0 012 2m0 0h2a2 2 0 012 2v3m-7 1l-2 2 2 2m4-4l2 2-2 2" />
            </svg>
            {copiedFormat === 'json' ? 'Copied!' : 'Copy All Contents with JSON'}
          </button>
          <div className="mt-3"><ShowLinks id={memo.id} /></div>
        </div>

        <MobileReplyComposer onAddReply={handleReplySubmit} />
      </div>

      <div className="hidden sm:block">
        <ItemDetail
          item={memo}
          itemType="memo"
          onDelete={handleDelete}
          onBookmarkToggle={handleBookmarkToggle}
          onUpdate={applyMemoUpdate}
          deleting={deleting}
          bookmarking={bookmarking}
          sidebarActions={(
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
                to={`/tasks/new?fromMemo=${id}`}
                className="flex items-center gap-2 text-sm text-gray-600 hover:text-gray-900"
              >
                <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M5 10l7-7m0 0l7 7m-7-7v18" />
                </svg>
                Promote to Task
              </Link>
            </>
          )}
          onItemClick={handleItemClick}
          activityRevision={activityRevision}
          commentsVisible={desktopLayout !== false}
          sharedIssueLinks={issueLinks}
          onActivitiesLoaded={setActivities}
          sharedComments={{ comments: threadComments, setComments: setThreadComments }}
        />
        <ItemDetailPanel
          itemId={selectedItem?.id ?? null}
          itemType={selectedItem?.type ?? null}
          onClose={handlePanelClose}
        />
      </div>
    </div>
  );
}

function MobileReplyComposer({ onAddReply }: { onAddReply: (bodyMd: string) => Promise<void> }) {
  const [body, setBody] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const handleSubmit = async () => {
    if (submitting || !body.trim()) return;
    setSubmitting(true);
    try {
      await onAddReply(body.trim());
      setBody('');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <MobileFloatingComposer
      value={body}
      onChange={setBody}
      onSubmit={handleSubmit}
      placeholder="Write a comment..."
      submitLabel="Comment"
      disabled={submitting}
      submitting={submitting}
    />
  );
}
