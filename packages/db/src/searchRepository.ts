import { parseIssueIdQuery, type ArticleOrigin } from 'meme-gtd-shared';
import type Database from 'better-sqlite3';
import { listComments } from './memoRepository.js';

export interface KeywordMatch {
  field: 'issue' | 'comment';
  commentId: number | null;
  text: string;
}

export interface KeywordSearchResult {
  id: number;
  type: 'memo' | 'task' | 'article';
  title: string | null;
  bodyMd: string;
  status: string | null;
  isBookmarked: boolean;
  labels: string[];
  commentCount: number;
  createdAt: string;
  updatedAt: string;
  matches: KeywordMatch[];
}

export interface KeywordSearchOptions {
  types?: string[];
  status?: string;
  labels?: string[];
  bookmarked?: boolean;
  /** いずれかの Project に属する Issue に絞る（OR）。 */
  projectIds?: number[];
  /** true のとき、どの Project にも属さない Issue も対象にする（projectIds とは OR）。 */
  includeNoProject?: boolean;
  /** 予定日（なければ実績の開始日）がこの日以降の Task に絞る（YYYY-MM-DD）。 */
  scheduledFrom?: string;
  /** 予定日（なければ実績の開始日）がこの日以前の Task に絞る（YYYY-MM-DD）。 */
  scheduledTo?: string;
  /** Article の出所で絞る。 */
  origin?: ArticleOrigin;
  order?: 'asc' | 'desc';
  limit?: number;
  offset?: number;
}

interface RawSearchRow {
  id: number;
  type: string;
  title: string | null;
  body_md: string;
  status: string | null;
  is_bookmarked: number;
  created_at: string;
  updated_at: string;
  comment_count: number;
  match_field: string;
  match_comment_id: number | null;
  matched_text: string;
}

// SQL predicates shared by issue searches. Values are bound by each caller.
export const keywordIssueMatch = (alias: 'i', placeholder: '?' | '@q') =>
  `(${alias}.title LIKE ${placeholder} OR ${alias}.body_md LIKE ${placeholder})`;
export const keywordCommentMatch = (alias: 'c', placeholder: '?' | '@q') =>
  `${alias}.is_deleted = 0 AND ${alias}.body_md LIKE ${placeholder}`;

export const searchByKeyword = (
  db: Database.Database,
  query: string,
  options: KeywordSearchOptions = {}
): KeywordSearchResult[] => searchKeywordPage(db, query, options).results;

export const searchKeywordPage = (
  db: Database.Database,
  query: string,
  options: KeywordSearchOptions = {}
): { results: KeywordSearchResult[]; total: number } => {
  const limit = options.limit ?? 20;
  const offset = options.offset ?? 0;
  const order = options.order === 'asc' ? 'ASC' : 'DESC';
  const q = `%${query}%`;
  const idQuery = parseIssueIdQuery(query);

  // Templates (type='template') are scaffolds, not user content. Callers that
  // scope to explicit types never include 'template'; when no types are given
  // (cross-type keyword search) exclude templates so they don't surface.
  const typesFilter = options.types && options.types.length > 0
    ? `AND i.type IN (${options.types.map(() => '?').join(', ')})`
    : `AND i.type != 'template'`;
  const typesParams = options.types ?? [];

  const statusFilter = options.status ? 'AND i.status = ?' : '';
  const statusParams = options.status ? [options.status] : [];

  const labelFilter = options.labels && options.labels.length > 0
    ? `AND i.id IN (SELECT il.issue_id FROM issue_labels il JOIN labels l ON l.id = il.label_id WHERE l.name IN (${options.labels.map(() => '?').join(', ')}))`
    : '';
  const labelParams = options.labels ?? [];

  const bookmarkedFilter = options.bookmarked ? 'AND i.is_bookmarked = 1' : '';

  // 以下は一覧（taskRepository / articleRepository）の同名の条件と同じ意味にする。
  const projectParams = options.projectIds ?? [];
  const projectConditions: string[] = [];
  if (projectParams.length > 0) {
    projectConditions.push(`i.id IN (SELECT issue_id FROM project_items WHERE project_id IN (${projectParams.map(() => '?').join(', ')}))`);
  }
  if (options.includeNoProject) {
    projectConditions.push('i.id NOT IN (SELECT issue_id FROM project_items)');
  }
  const projectFilter = projectConditions.length > 0 ? `AND (${projectConditions.join(' OR ')})` : '';

  const scheduledDate = "DATE(COALESCE(i.scheduled_start, i.actual_start), 'localtime')";
  const scheduledFilter = [
    options.scheduledFrom ? `AND ${scheduledDate} >= ?` : '',
    options.scheduledTo ? `AND ${scheduledDate} <= ?` : '',
  ].join(' ');
  const scheduledParams = [options.scheduledFrom, options.scheduledTo].filter((date): date is string => !!date);

  const originFilter = options.origin ? 'AND i.origin = ?' : '';
  const originParams = options.origin ? [options.origin] : [];

  const extraFilters = `${typesFilter} ${statusFilter} ${labelFilter} ${bookmarkedFilter} ${projectFilter} ${scheduledFilter} ${originFilter}`;
  const extraParams = [
    ...typesParams, ...statusParams, ...labelParams, ...projectParams, ...scheduledParams, ...originParams,
  ];

  const issueMatches = `
    SELECT i.id, i.type, i.title, i.body_md, i.status,
           i.is_bookmarked, i.created_at, i.updated_at,
           (SELECT COUNT(*) FROM comments c2 WHERE c2.issue_id = i.id AND c2.is_deleted = 0) AS comment_count,
           'issue' AS match_field, NULL AS match_comment_id,
           CASE WHEN i.title LIKE ? THEN i.title ELSE i.body_md END AS matched_text
    FROM issues i
    WHERE i.is_deleted = 0 AND ${keywordIssueMatch('i', '?')}
    ${extraFilters}
  `;
  const commentMatches = `
    SELECT i.id, i.type, i.title, i.body_md, i.status,
           i.is_bookmarked, i.created_at, i.updated_at,
           (SELECT COUNT(*) FROM comments c2 WHERE c2.issue_id = i.id AND c2.is_deleted = 0) AS comment_count,
           'comment' AS match_field, c.id AS match_comment_id,
           c.body_md AS matched_text
    FROM issues i
    JOIN comments c ON c.issue_id = i.id
    WHERE i.is_deleted = 0 AND ${keywordCommentMatch('c', '?')}
    ${extraFilters}
  `;
  const idMatches = `
    SELECT i.id, i.type, i.title, i.body_md, i.status,
           i.is_bookmarked, i.created_at, i.updated_at,
           (SELECT COUNT(*) FROM comments c2 WHERE c2.issue_id = i.id AND c2.is_deleted = 0) AS comment_count,
           'id' AS match_field, NULL AS match_comment_id, '' AS matched_text
    FROM issues i
    WHERE i.is_deleted = 0 AND i.id = ?
    ${extraFilters}
  `;

  const queries = idQuery?.idOnly ? [] : [issueMatches, commentMatches];
  const params: (string | number)[] = idQuery?.idOnly ? [] : [q, q, q, ...extraParams, q, ...extraParams];
  if (idQuery) {
    queries.push(idMatches);
    params.push(idQuery.id, ...extraParams, idQuery.id);
  }

  const sql = `
    SELECT * FROM (${queries.join(' UNION ALL ')})
    ORDER BY ${idQuery ? 'id = ? DESC, ' : ''}updated_at ${order}
  `;

  const rows = db.prepare(sql).all(...params) as RawSearchRow[];

  // Group by issue id, preserving order of first appearance
  const grouped = new Map<number, { row: RawSearchRow; matches: KeywordMatch[] }>();
  for (const row of rows) {
    const existing = grouped.get(row.id);
    const entry = existing ?? { row, matches: [] };
    if (!existing) grouped.set(row.id, entry);
    if (row.match_field !== 'id') {
      entry.matches.push({
        field: row.match_field as KeywordMatch['field'],
        commentId: row.match_comment_id,
        text: row.matched_text,
      });
    }
  }

  // Apply offset and limit after grouping (per issue, not per match)
  const entries = [...grouped.values()].slice(offset, offset + limit);

  // Batch fetch labels
  const issueIds = entries.map((e) => e.row.id);
  const labelMap = new Map<number, string[]>();
  if (issueIds.length > 0) {
    const placeholders = issueIds.map(() => '?').join(',');
    const labelRows = db
      .prepare(`SELECT il.issue_id, l.name FROM labels l JOIN issue_labels il ON il.label_id = l.id WHERE il.issue_id IN (${placeholders}) ORDER BY l.name`)
      .all(...issueIds) as any[];
    for (const l of labelRows) {
      const list = labelMap.get(l.issue_id) ?? [];
      list.push(l.name);
      labelMap.set(l.issue_id, list);
    }
  }

  const results = entries.map(({ row, matches }) => ({
    id: row.id,
    type: row.type as 'memo' | 'task' | 'article',
    title: row.title,
    bodyMd: row.body_md,
    status: row.status,
    isBookmarked: row.is_bookmarked === 1,
    labels: labelMap.get(row.id) ?? [],
    commentCount: row.comment_count,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    matches,
  }));

  return { results, total: grouped.size };
};

export const getIssueLabels = (db: Database.Database, issueId: number): string[] => {
  const rows = db
    .prepare('SELECT l.name FROM labels l JOIN issue_labels il ON il.label_id = l.id WHERE il.issue_id = ? ORDER BY l.name')
    .all(issueId) as Array<{ name: string }>;
  return rows.map((row) => row.name);
};

export const getIssueComments = listComments;
