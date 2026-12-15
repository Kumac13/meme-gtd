/**
 * Task 一覧で、同じ一覧に出ている Task 同士の親子を並びと字下げで表すための計算。
 *
 * 一覧に出る Task・件数は変えない。直接の親が同じ一覧に出ている Task だけを
 * その親の直下へ移し、段数を返す。親が一覧に出ていない Task は元の位置のまま。
 */

interface ParentChildLink {
  sourceIssueId: number;
  targetIssueId: number;
  linkType: string;
}

/**
 * リンク1件から見た `issueId` の親の ID を返す。親子リンクでなければ null。
 * 保存形式: `parent` は source が親、`child` は target が親。
 */
export function parentIdFromLink(issueId: number, link: ParentChildLink): number | null {
  if (link.linkType === 'child' && link.sourceIssueId === issueId) return link.targetIssueId;
  if (link.linkType === 'parent' && link.targetIssueId === issueId) return link.sourceIssueId;
  return null;
}

interface HierarchyRow<T> {
  item: T;
  parentId?: number;
  /** 0 は字下げなし。親の直下は 1、その子は 2。 */
  depth: number;
}

/**
 * @param items 一覧の表示順の Task
 * @param parentIdsByItem Task ID から、その Task の直接の親の ID 一覧（リンクの作成順）
 */
export function arrangeByParent<T extends { id: number }>(
  items: T[],
  parentIdsByItem: ReadonlyMap<number, readonly number[]>,
): HierarchyRow<T>[] {
  const ids = new Set(items.map((item) => item.id));
  const shownParent = new Map<number, number>();
  for (const item of items) {
    const parentId = parentIdsByItem.get(item.id)?.find((id) => id !== item.id && ids.has(id));
    if (parentId !== undefined) shownParent.set(item.id, parentId);
  }

  const children = new Map<number, T[]>();
  for (const item of items) {
    const parentId = shownParent.get(item.id);
    if (parentId === undefined) continue;
    const siblings = children.get(parentId);
    if (siblings) siblings.push(item);
    else children.set(parentId, [item]);
  }

  const rows: HierarchyRow<T>[] = [];
  const placed = new Set<number>();
  const place = (item: T, depth: number, parentId?: number) => {
    if (placed.has(item.id)) return;
    placed.add(item.id);
    rows.push({ item, depth, parentId });
    for (const child of children.get(item.id) ?? []) place(child, depth + 1, item.id);
  };

  for (const item of items) {
    if (!shownParent.has(item.id)) place(item, 0);
  }
  // 親子が循環している Task は上のどの根からも届かない。元の位置順に字下げなしで出す。
  for (const item of items) place(item, 0);

  return rows;
}

const MAX_DISPLAY_DEPTH = 4;

export interface TaskTreeRow<T> {
  item: T;
  depth: number;
  maxDepth: number;
  hasChildren: boolean;
  startsBranch: boolean;
  continuingDepths: number[];
  overflowParentId?: number;
}

/**
 * 開閉は表示対象に選ばれた親子関係を使う。字下げの上限を越える枝は、
 * 元の木の後に新しい表示上の根を作り、実際の親から引き続き開閉できる。
 */
export function visibleTaskTree<T extends { id: number }>(
  hierarchy: HierarchyRow<T>[],
  collapsed: ReadonlySet<number>,
  firstId?: number,
  compact = false,
): TaskTreeRow<T>[] {
  const children = new Map<number, HierarchyRow<T>[]>();
  const roots: HierarchyRow<T>[] = [];
  for (const row of hierarchy) {
    if (row.item.id === firstId) {
      roots.unshift(row);
    } else if (row.parentId === undefined) {
      roots.push(row);
    } else {
      const siblings = children.get(row.parentId);
      if (siblings) siblings.push(row);
      else children.set(row.parentId, [row]);
    }
  }

  // 閉じている枝を含め、表示上の根ごとに必要な列を求める。
  const treeDepth = (row: HierarchyRow<T>, depth: number): number => {
    const directChildren = children.get(row.item.id);
    if (depth === MAX_DISPLAY_DEPTH || !directChildren) return depth;
    return Math.max(...directChildren.map(child => treeDepth(child, depth + 1)));
  };

  const rows: TaskTreeRow<T>[] = [];
  for (const root of roots) {
    // 先に現在の表示範囲を描き、深い子をその木の後の独立した塊として続ける。
    const overflow: HierarchyRow<T>[] = [root];
    const detached: TaskTreeRow<T>[] = [];
    const detach = ({ item, parentId }: HierarchyRow<T>) => {
      detached.push({
        item, depth: 0, maxDepth: 0, hasChildren: false, startsBranch: false,
        continuingDepths: [], overflowParentId: parentId,
      });
      for (const child of children.get(item.id) ?? []) detach(child);
    };

    const place = ({ item }: HierarchyRow<T>, depth: number, maxDepth: number, hidden = false) => {
      const directChildren = children.get(item.id) ?? [];
      if (hidden) return;
      const parentIndex = rows.length;
      const atLimit = depth === MAX_DISPLAY_DEPTH;
      const hasChildren = directChildren.length > 0 && !(compact && atLimit);
      const expanded = !collapsed.has(item.id);
      const startsBranch = hasChildren && expanded && !atLimit;
      rows.push({ item, depth, maxDepth, hasChildren, startsBranch, continuingDepths: [] });

      if (atLimit) {
        if (compact) directChildren.forEach(detach);
        else if (expanded) overflow.push(...directChildren);
        return;
      }

      let lastChildIndex = parentIndex;
      for (const child of directChildren) {
        lastChildIndex = rows.length;
        place(child, depth + 1, maxDepth, !expanded);
      }
      if (startsBranch) {
        for (let index = parentIndex + 1; index < lastChildIndex; index++) {
          rows[index].continuingDepths.push(depth);
        }
      }
    };

    for (const nextRoot of overflow) place(nextRoot, 0, treeDepth(nextRoot, 0));
    rows.push(...detached);
  }
  return rows;
}
