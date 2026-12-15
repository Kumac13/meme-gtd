import { useLayoutEffect, useRef } from 'react';
import type { TaskTreeRow } from '../utils/taskHierarchy';
import './taskTree.css';

export function TaskTreeBranches({ row }: { row: TaskTreeRow<unknown> }) {
  const parentDepth = row.depth - 1;
  const continuesToSibling = row.continuingDepths.includes(parentDepth);
  return (
    <div className="compact-task-tree-branches text-gray-200" aria-hidden="true">
      {row.continuingDepths.map(depth => (
        <svg key={depth} className="compact-task-tree-track" style={{ left: branchColumn(depth) }}>
          <line x1="0" x2="0" y2="100%" />
        </svg>
      ))}
      {row.depth > 0 && (
        <svg className="compact-task-tree-elbow" style={{ left: branchColumn(parentDepth) }}>
          <path d={`${continuesToSibling ? "M0 29 H9" : "M0 0 V26 A3 3 0 0 0 3 29 H9"}`} />
        </svg>
      )}
    </div>
  );
}

function branchColumn(depth: number) {
  return `calc(16px + ${depth} * var(--task-tree-step) + 6px)`;
}

export function TaskTreeStart() {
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
