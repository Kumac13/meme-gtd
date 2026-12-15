import { describe, expect, it } from 'vitest';
import { arrangeByParent, parentIdFromLink, visibleTaskTree } from '../../src/utils/taskHierarchy';

const task = (id: number) => ({ id });
const shape = (rows: Array<{ item: { id: number }; depth: number }>) =>
  rows.map((row) => [row.item.id, row.depth]);

describe('parentIdFromLink', () => {
  it('reads the parent from a child link whose source is the task', () => {
    expect(parentIdFromLink(2, { sourceIssueId: 2, targetIssueId: 1, linkType: 'child' })).toBe(1);
  });

  it('reads the parent from a parent link whose target is the task', () => {
    expect(parentIdFromLink(2, { sourceIssueId: 1, targetIssueId: 2, linkType: 'parent' })).toBe(1);
  });

  it('returns null when the task is the parent side or the link is not parent/child', () => {
    expect(parentIdFromLink(1, { sourceIssueId: 2, targetIssueId: 1, linkType: 'child' })).toBeNull();
    expect(parentIdFromLink(1, { sourceIssueId: 1, targetIssueId: 2, linkType: 'parent' })).toBeNull();
    expect(parentIdFromLink(2, { sourceIssueId: 2, targetIssueId: 1, linkType: 'relates' })).toBeNull();
  });
});

describe('arrangeByParent', () => {
  it('keeps the order and depth 0 when no task has a shown parent', () => {
    const rows = arrangeByParent([task(3), task(2), task(1)], new Map());
    expect(shape(rows)).toEqual([[3, 0], [2, 0], [1, 0]]);
  });

  it('moves a child directly under its parent with one level of indent', () => {
    // 子1(2) は親(1) より上に並んでいても、親の直下に移る
    const rows = arrangeByParent([task(2), task(9), task(1)], new Map([[2, [1]]]));
    expect(shape(rows)).toEqual([[9, 0], [1, 0], [2, 1]]);
  });

  it('leaves a child in place when its parent is not in the list', () => {
    // 子2(3) の親(1) は別の status なので一覧にいない
    const rows = arrangeByParent([task(9), task(3)], new Map([[3, [1]]]));
    expect(shape(rows)).toEqual([[9, 0], [3, 0]]);
  });

  it('indents a grandchild one more level under its own parent', () => {
    const rows = arrangeByParent(
      [task(3), task(2), task(1)],
      new Map([[2, [1]], [3, [2]]]),
    );
    expect(shape(rows)).toEqual([[1, 0], [2, 1], [3, 2]]);
  });

  it('does not attach a grandchild to its grandparent when the middle task is missing', () => {
    const rows = arrangeByParent([task(3), task(1)], new Map([[3, [2]], [2, [1]]]));
    expect(shape(rows)).toEqual([[3, 0], [1, 0]]);
  });

  it('keeps siblings in their list order under the parent', () => {
    const rows = arrangeByParent(
      [task(5), task(1), task(4)],
      new Map([[5, [1]], [4, [1]]]),
    );
    expect(shape(rows)).toEqual([[1, 0], [5, 1], [4, 1]]);
  });

  it('uses the first shown parent when a task has several parents', () => {
    const rows = arrangeByParent(
      [task(3), task(2), task(1)],
      new Map([[3, [7, 2, 1]]]),
    );
    expect(shape(rows)).toEqual([[2, 0], [3, 1], [1, 0]]);
  });

  it('shows every task exactly once even when parent links form a cycle', () => {
    const rows = arrangeByParent([task(1), task(2)], new Map([[1, [2]], [2, [1]]]));
    expect(rows.map((row) => row.item.id).sort()).toEqual([1, 2]);
  });
});

describe('visibleTaskTree', () => {
  it('keeps later siblings under the original parent and shows overflow as a new tree', () => {
    const hierarchy = arrangeByParent([1, 2, 3, 4, 5, 6, 7, 8].map(task), new Map([
      [2, [1]], [3, [2]], [4, [3]], [5, [4]], [6, [5]], [7, [1]], [8, [6]],
    ]));
    const rows = visibleTaskTree(hierarchy, new Set());

    expect(shape(rows)).toEqual([[1, 0], [2, 1], [3, 2], [4, 3], [5, 4], [7, 1], [6, 0], [8, 1]]);
    expect(rows[4]).toMatchObject({ hasChildren: true, startsBranch: false, continuingDepths: [0] });
    expect(rows[5]).toMatchObject({ hasChildren: false, continuingDepths: [] });
    expect(rows[6]).toMatchObject({ startsBranch: true, continuingDepths: [] });
    expect(shape(visibleTaskTree(hierarchy, new Set([5]))))
      .toEqual([[1, 0], [2, 1], [3, 2], [4, 3], [5, 4], [7, 1]]);
  });

  it('renders compact overflow as flat rows with their direct parent and hides them with the tree', () => {
    const hierarchy = arrangeByParent([1, 2, 3, 4, 5, 6, 7, 8].map(task), new Map([
      [2, [1]], [3, [2]], [4, [3]], [5, [4]], [6, [5]], [7, [1]], [8, [6]],
    ]));
    const rows = visibleTaskTree(hierarchy, new Set(), undefined, true);

    expect(shape(rows)).toEqual([[1, 0], [2, 1], [3, 2], [4, 3], [5, 4], [7, 1], [6, 0], [8, 0]]);
    expect(rows[4]).toMatchObject({ hasChildren: false, startsBranch: false, continuingDepths: [0] });
    expect(rows.slice(6).map(row => row.overflowParentId)).toEqual([5, 6]);
    expect(shape(visibleTaskTree(hierarchy, new Set([4]), undefined, true)))
      .toEqual([[1, 0], [2, 1], [3, 2], [4, 3], [7, 1]]);
  });

  it('retains each tree’s full gutter depth while branches are collapsed', () => {
    const hierarchy = arrangeByParent([1, 2, 3, 4, 5, 6, 7, 8, 9].map(task), new Map([
      [2, [1]], [3, [2]], [4, [3]], [5, [4]], [6, [5]], [7, [1]], [8, [6]],
    ]));
    const gutterDepths = (collapsed: number[]) =>
      visibleTaskTree(hierarchy, new Set(collapsed)).map(row => [row.item.id, row.maxDepth]);

    expect(gutterDepths([])).toEqual([[1, 4], [2, 4], [3, 4], [4, 4], [5, 4], [7, 4], [6, 1], [8, 1], [9, 0]]);
    expect(gutterDepths([2])).toEqual([[1, 4], [2, 4], [7, 4], [9, 0]]);
    expect(gutterDepths([1])).toEqual([[1, 4], [9, 0]]);
    expect(gutterDepths([6])).toEqual([[1, 4], [2, 4], [3, 4], [4, 4], [5, 4], [7, 4], [6, 1], [9, 0]]);
  });

  it('moves an exact match and its displayed descendants into a separate tree', () => {
    const hierarchy = arrangeByParent([1, 2, 3, 4].map(task), new Map([
      [2, [1]], [3, [2]], [4, [1]],
    ]));
    const rows = visibleTaskTree(hierarchy, new Set(), 2);

    expect(shape(rows)).toEqual([[2, 0], [3, 1], [1, 0], [4, 1]]);
    expect(rows.map(row => row.continuingDepths)).toEqual([[], [], [], []]);
    expect(shape(visibleTaskTree(hierarchy, new Set([1]), 2))).toEqual([[2, 0], [3, 1], [1, 0]]);
  });
});
