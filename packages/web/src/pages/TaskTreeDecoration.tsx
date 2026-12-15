import type { CSSProperties } from 'react';
import type { TaskTreeRow } from '../utils/taskHierarchy';
import './taskTree.css';

function column(depth: number) {
  return `calc(24px + ${depth} * var(--task-tree-step))`;
}

export function taskTreeLinkStyle(depth: number): CSSProperties {
  return { paddingLeft: `calc(41px + ${depth} * clamp(18px, 4vw, 24px))` };
}

interface TaskTreeDecorationProps {
  row: TaskTreeRow<{ id: number; title: string | null }>;
  collapsed: boolean;
  onToggle: () => void;
}

export function TaskTreeDecoration({ row, collapsed, onToggle }: TaskTreeDecorationProps) {
  return (
    <div className="task-tree-decoration" data-task-tree-depth={row.depth}>
      {row.continuingDepths.map(depth => (
        <div
          key={depth}
          aria-hidden="true"
          className="task-tree-track"
          style={{ left: column(depth) }}
        />
      ))}
      {row.depth > 0 && (
        <div
          aria-hidden="true"
          className="task-tree-elbow"
          style={{
            left: column(row.depth - 1),
            width: row.hasChildren ? 'calc(var(--task-tree-step) - 9px)' : 'calc(var(--task-tree-step) + 4px)',
          }}
        />
      )}
      {row.startsBranch && (
        <div
          aria-hidden="true"
          className="task-tree-track task-tree-start"
          style={{ left: column(row.depth) }}
        />
      )}
      {row.hasChildren && (
        <button
          type="button"
          aria-expanded={!collapsed}
          aria-label={`Toggle children of ${row.item.title || `Task #${row.item.id}`}`}
          className="task-tree-toggle"
          style={{ left: column(row.depth) }}
          onClick={onToggle}
        >
          <svg aria-hidden="true" viewBox="0 0 16 16" width="14" height="14">
            <path d="m4 6 4 4 4-4" fill="none" stroke="currentColor" strokeWidth="1.65" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
        </button>
      )}
    </div>
  );
}
