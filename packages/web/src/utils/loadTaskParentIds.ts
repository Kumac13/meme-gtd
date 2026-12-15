import { LinksService } from '../api/services/LinksService';
import { parentIdFromLink } from './taskHierarchy';

/**
 * 表示中の Task それぞれの直接の親の ID を、既存の Issue リンク API から集める。
 * リンクを持たないと分かっている Task（linkIds が空）は問い合わせない。
 * 取得に失敗した Task は親なしとして扱い、一覧の表示は止めない。
 */
export async function loadTaskParentIds(items: { id: number; linkIds?: number[] }[]): Promise<Map<number, number[]>> {
  const taskIds = new Set(items.map(item => item.id));
  const candidates = items.filter((item) => item.linkIds === undefined || item.linkIds.length > 0);
  const entries = await Promise.all(
    candidates.map(async (item): Promise<[number, number[]]> => {
      try {
        const links = await LinksService.listIssueLinks(String(item.id));
        const parentIds = links
          .map((link) => parentIdFromLink(item.id, link))
          .filter((id): id is number => id !== null && taskIds.has(id));
        return [item.id, parentIds];
      } catch (err) {
        console.error('Error fetching task links:', err);
        return [item.id, []];
      }
    })
  );
  return new Map(entries);
}
