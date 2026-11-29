/**
 * CreateTaskModal Component
 *
 * Task creation in a right-side panel, with an optional 'relates' link to a source task.
 */

import TaskForm from './TaskForm';
import SidePanel from './SidePanel';
import TemplateCreationFlow from './TemplateCreationFlow';
import type { PendingLink } from '../types/links';

interface CreateTaskModalProps {
  /** Whether the modal is open */
  isOpen: boolean;
  /** Callback when the modal is closed */
  onClose: () => void;
  /** Source task information for creating default link */
  sourceTask?: {
    id: number;
    title: string;
  };
  /** Callback when a new task is created */
  onTaskCreated?: (taskId: number) => void;
  /** Callback for callers that cancel in place */
  onCancel?: () => void;
}

export default function CreateTaskModal({
  isOpen,
  onClose,
  sourceTask,
  onTaskCreated,
  onCancel,
}: CreateTaskModalProps) {
  if (!isOpen) return null;

  const initialLinks: PendingLink[] | undefined = sourceTask ? [
    {
      linkKind: 'issue',
      targetIssueId: sourceTask.id,
      linkType: 'relates',
      targetIssue: {
        id: sourceTask.id,
        type: 'task',
        title: sourceTask.title,
      },
    },
  ] : undefined;

  const handleTaskCreated = (taskId: number) => {
    onTaskCreated?.(taskId);
    onClose();
  };

  return (
    <SidePanel
      onClose={onClose}
      contentClassName="p-6"
      header={
        <div className="flex items-center gap-2">
          <h2 className="text-lg font-semibold text-gray-900">
            Create New Task
          </h2>
          {sourceTask && (
            <span className="text-sm text-gray-500">
              from #{sourceTask.id}
            </span>
          )}
        </div>
      }
    >
      <TemplateCreationFlow target="task">
        {(initialValues) => (
          <TaskForm
            mode="create"
            initialBodyMd={initialValues.bodyMd}
            initialLabelIds={initialValues.labelIds}
            initialProjectIds={initialValues.projectIds}
            initialLinks={initialLinks}
            onTaskCreated={handleTaskCreated}
            onCancel={onCancel}
          />
        )}
      </TemplateCreationFlow>
    </SidePanel>
  );
}
