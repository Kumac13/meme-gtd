/**
 * LinkItem Component
 *
 * Displays an individual link with icon, direction, target issue title, and row actions.
 * Handles deleted target issues with appropriate styling.
 * Includes inline delete confirmation.
 */

import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import type { LinkDisplayItem, LinkType } from '../types/links';
import type { IssueType } from 'meme-gtd-shared';
import { commentPath, issuePath } from '../utils/commentOrigin';
import { getLinkIcon, getLinkLabel, getDirectionArrow } from '../utils/linkIcons';
import { issueLinkDisplayTitle, isMissingIssueLinkTarget } from '../utils/issueReferenceTitles';
import { ActionMenu, InlineDeleteConfirmation } from './ActionMenu';
import { LinkCreationEditor } from './LinkCreationEditor';

// Status badge colors (same as ItemList)
const statusBadgeClasses: Record<string, string> = {
  inbox: 'bg-gray-100 text-gray-700',
  open: 'bg-blue-100 text-blue-700',
  next: 'bg-green-100 text-green-700',
  waiting: 'bg-yellow-100 text-yellow-700',
  scheduled: 'bg-purple-100 text-purple-700',
  someday: 'bg-orange-100 text-orange-700',
  done: 'bg-gray-200 text-gray-500',
  canceled: 'bg-red-100 text-red-500',
};

interface LinkItemProps {
  /** Link data to display */
  link: LinkDisplayItem;
  itemType: IssueType;
  onChangeType: (link: LinkDisplayItem, type: LinkType) => Promise<void>;
  /** Callback when delete button is clicked */
  onDelete: (linkId: number) => void;
  /** Whether a delete operation is in progress for this link */
  isDeleting?: boolean;
  /** Optional callback when target link is clicked (used in page mode for modal) */
  onItemClick?: (id: number, type: IssueType) => void;
  /** Optional callback before navigation (used in panel mode to close modal first) */
  onBeforeNavigate?: () => void;
}

export default function LinkItem({ link, itemType, onChangeType, onDelete, isDeleting = false, onItemClick, onBeforeNavigate }: LinkItemProps) {
  const navigate = useNavigate();
  const [showConfirm, setShowConfirm] = useState(false);
  const [isChangingType, setIsChangingType] = useState(false);
  const [isSavingType, setIsSavingType] = useState(false);
  const [typeError, setTypeError] = useState<string | null>(null);
  const isMissing = isMissingIssueLinkTarget(link.targetIssue);
  const targetPath = link.targetIssue.type === 'memo'
    ? `/memos/${link.targetIssue.id}`
    : link.targetIssue.type === 'article'
    ? `/articles/${link.targetIssue.id}`
    : `/tasks/${link.targetIssue.id}`;

  const { originIssueId, originCommentId } = link;
  const originType = originIssueId === link.targetIssue.id ? link.targetIssue.type : itemType;
  const originPath = originIssueId == null ? null : originCommentId == null
    ? issuePath(originType, originIssueId)
    : commentPath(originType, { issueId: originIssueId, commentId: originCommentId });

  const displayTitle = issueLinkDisplayTitle(link.targetIssue.title);

  const handleDeleteClick = () => {
    setShowConfirm(true);
  };

  const handleConfirmDelete = () => {
    onDelete(link.id);
    setShowConfirm(false);
  };

  const handleCancelDelete = () => {
    setShowConfirm(false);
  };

  const handleChangeType = async (type: LinkType) => {
    setIsSavingType(true);
    setTypeError(null);
    try {
      await onChangeType(link, type);
      setIsChangingType(false);
    } catch (error) {
      setTypeError(error instanceof Error ? error.message : 'Failed to change link type');
    } finally {
      setIsSavingType(false);
    }
  };

  return (
    <div className="py-2 px-3 hover:bg-gray-50 rounded">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-2 min-w-0 flex-1">
          {/* Icon and direction */}
          <span className={`flex-shrink-0 ${isMissing ? 'text-gray-400' : 'text-gray-600'}`}>
            {getLinkIcon(link.linkType, link.direction)}
          </span>

          {/* Link label and arrow */}
          <span className={`text-xs flex-shrink-0 ${isMissing ? 'text-gray-400' : 'text-gray-500'}`}>
            {getLinkLabel(link.linkType, link.direction)} {getDirectionArrow(link.linkType, link.direction)}
          </span>

          {/* Target issue link */}
          {isMissing ? (
            <span className="text-sm text-gray-400 truncate" title={link.targetIssue.title}>
              {displayTitle}
            </span>
          ) : onItemClick ? (
            <button
              onClick={() => onItemClick(link.targetIssue.id, link.targetIssue.type)}
              className="text-sm text-github-green-600 hover:text-github-green-800 hover:underline truncate text-left"
              title={link.targetIssue.title}
            >
              #{link.targetIssue.id}: {displayTitle}
            </button>
          ) : onBeforeNavigate ? (
            <button
              onClick={() => {
                onBeforeNavigate();
                navigate(targetPath);
              }}
              className="text-sm text-github-green-600 hover:text-github-green-800 hover:underline truncate text-left"
              title={link.targetIssue.title}
            >
              #{link.targetIssue.id}: {displayTitle}
            </button>
          ) : (
            <Link
              to={targetPath}
              className="text-sm text-github-green-600 hover:text-github-green-800 hover:underline truncate"
              title={link.targetIssue.title}
            >
              #{link.targetIssue.id}: {displayTitle}
            </Link>
          )}

          {originPath && (
            <Link to={originPath} onClick={onBeforeNavigate}
              className="shrink-0 text-xs text-github-green-700 hover:underline">
              {originCommentId == null ? `From issue #${originIssueId}` : `From comment #${originCommentId}`}
            </Link>
          )}

          {/* Status badge (task only) */}
          {link.targetIssue.status && (
            <span className={`text-xs px-1.5 py-0.5 rounded capitalize flex-shrink-0 ${statusBadgeClasses[link.targetIssue.status] || 'bg-gray-100 text-gray-700'}`}>
              {link.targetIssue.status}
            </span>
          )}
        </div>

        {/* Three-dot menu */}
        {!showConfirm && !isChangingType && (
          <ActionMenu
            buttonClassName="flex-shrink-0 ml-2 p-1 text-gray-400 hover:text-gray-600 hover:bg-gray-100 rounded"
            items={[
              { label: 'Change type', onSelect: () => {
                setTypeError(null);
                setIsChangingType(true);
              }, disabled: isDeleting || isMissing },
              { label: 'Delete', onSelect: handleDeleteClick, destructive: true, disabled: isDeleting },
            ]}
          />
        )}
      </div>

      {isChangingType && (
        <div className="mt-2">
          <LinkCreationEditor
            onTypeSubmit={handleChangeType}
            onCancel={() => setIsChangingType(false)}
            error={typeError}
            submitting={isSavingType}
          />
        </div>
      )}

      {/* Inline delete confirmation */}
      {showConfirm && (
        <InlineDeleteConfirmation
          message="Delete this link?"
          deleting={isDeleting}
          onConfirm={handleConfirmDelete}
          onCancel={handleCancelDelete}
        />
      )}
    </div>
  );
}
