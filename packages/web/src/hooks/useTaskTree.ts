import { useState, useMemo } from 'react';
import { arrangeByParent, visibleTaskTree } from '../utils/taskHierarchy';

export function useTaskTree<T extends { id: number }>(
  items: T[],
  parentIds: ReadonlyMap<number, readonly number[]>,
  requestedId?: number,
) {
  const [expanded, setExpanded] = useState<ReadonlySet<number>>(() => new Set());
  const hierarchy = useMemo(() => arrangeByParent(items, parentIds), [items, parentIds]);
  const rows = useMemo(() => visibleTaskTree(hierarchy, expanded, requestedId), [hierarchy, expanded, requestedId]);

  const hasBranches = rows.some(row => row.hasChildren);
  const allExpanded = !rows.some(row => row.hasChildren && !row.startsBranch);

  function toggleAll() {
    setExpanded(current => {
      const next = new Set(current);
      for (const { item, parentId } of hierarchy) {
        if (parentId === undefined || item.id === requestedId) continue;
        if (allExpanded) next.delete(parentId);
        else next.add(parentId);
      }
      return next;
    });
  }

  function toggle(id: number) {
    setExpanded(current => {
      const next = new Set(current);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  }

  return {
    items: rows.map(row => row.item),
    rows: new Map(rows.map(row => [row.item.id, row])),
    toggle,
    hasBranches,
    allExpanded,
    toggleAll,
  };
}
