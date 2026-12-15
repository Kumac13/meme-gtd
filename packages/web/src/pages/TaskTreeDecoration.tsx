import { useLayoutEffect, useRef, type CSSProperties } from 'react';
import type { TaskTreeRow } from '../utils/taskHierarchy';
import './taskTree.css';

function column(depth: number) {
  return `calc(24px + ${depth} * var(--task-tree-step))`;
}

export function taskTreeLinkStyle({ depth, maxDepth }: Pick<TaskTreeRow<unknown>, 'depth' | 'maxDepth'>): CSSProperties {
  return { '--task-tree-depth': depth, '--task-tree-max-depth': maxDepth } as CSSProperties;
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
        <svg
          key={depth}
          aria-hidden="true"
          className="task-tree-track stroke-gray-200"
          style={{ left: column(depth) }}
        >
          <line x1="0" x2="0" y2="100%" />
        </svg>
      ))}
      {row.depth > 0 && (
        <svg
          aria-hidden="true"
          className={`task-tree-elbow stroke-gray-200${row.hasChildren ? '' : ' task-tree-elbow-to-title'}`}
          style={{
            left: column(row.depth - 1),
            '--task-tree-remaining-depth': row.maxDepth - row.depth,
          } as CSSProperties}
        >
          <path d="M0 0 V24 A5 5 0 0 0 5 29" />
          <line x1="5" y1="29" x2="100%" y2="29" strokeLinecap="round" />
        </svg>
      )}
      {row.startsBranch && (
        <svg
          aria-hidden="true"
          className="task-tree-track task-tree-start stroke-gray-200"
          style={{ left: column(row.depth) }}
        >
          <line x1="0" x2="0" y2="100%" />
        </svg>
      )}
      {row.hasChildren && (
        <button
          type="button"
          aria-expanded={!collapsed}
          aria-label={`Toggle children of ${row.item.title || `Task #${row.item.id}`}`}
          className="task-tree-toggle text-gray-500 hover:bg-gray-100 hover:text-gray-700 focus:outline-hidden focus-visible:outline-solid focus-visible:outline-2 focus-visible:outline-offset-1 focus-visible:outline-github-green-600"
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

export function CompactTaskTreeBranches({ row }: Pick<TaskTreeDecorationProps, 'row'>) {
  const parentDepth = row.depth - 1;
  const continuesToSibling = row.continuingDepths.includes(parentDepth);
  return (
    <div className="compact-task-tree-branches text-gray-200" aria-hidden="true">
      {row.continuingDepths.map(depth => (
        <svg key={depth} className="compact-task-tree-track" style={{ left: compactColumn(depth) }}>
          <line x1="0" x2="0" y2="100%" />
        </svg>
      ))}
      {row.depth > 0 && (
        <svg className="compact-task-tree-elbow" style={{ left: compactColumn(parentDepth) }}>
          <path d={`${continuesToSibling ? "M0 23" : "M0 0 V23"} A6 6 0 0 0 6 29 H9`} />
        </svg>
      )}
    </div>
  );
}

function compactColumn(depth: number) {
  return `calc(16px + ${depth} * 18px + 6px)`;
}

export function CompactTaskTreeStart() {
  const line = useRef<SVGSVGElement>(null);
  useLayoutEffect(() => {
    const segment = line.current;
    const row = segment?.closest('[data-compact-task-row]');
    if (!segment || !row) return;

    // メタデータが折り返しても、下線から行末までの実際の距離を使う。
    const fit = () => {
      const height = row.getBoundingClientRect().bottom - segment.getBoundingClientRect().top;
      segment.style.height = `${Math.max(0, height)}px`;
    };
    fit();
    const observer = new ResizeObserver(fit);
    observer.observe(row);
    return () => observer.disconnect();
  }, []);

  return (
    <svg ref={line} className="compact-task-tree-start text-gray-200" aria-hidden="true">
      <line x1="0" x2="0" y2="100%" />
    </svg>
  );
}
