import Database from 'better-sqlite3';
import path from 'node:path';
import type { MgtdConfig } from 'meme-gtd-config';
import { applyMigrations } from './migrate.js';

export { applyMigrations } from './migrate.js';

// Backup exports
export {
  createBackup,
  listBackups,
  pruneBackups,
  latestBackupTime,
  defaultBackupDir,
  type BackupOptions,
  type BackupResult,
  type BackupInfo
} from './backup.js';

export interface DatabaseOptions {
  readonly dbPath: string;
  readonly pragma?: Record<string, string | number>;
}

export const openDatabase = (options: DatabaseOptions): Database.Database => {
  const dbPath = path.resolve(options.dbPath);
  const db = new Database(dbPath);
  db.pragma('foreign_keys = ON');
  db.pragma('journal_mode = WAL');
  if (options.pragma) {
    for (const [key, value] of Object.entries(options.pragma)) {
      db.pragma(`${key} = ${value}`);
    }
  }
  return db;
};

export const ensureDatabase = (config: MgtdConfig): Database.Database => {
  applyMigrations(config.dbPath);
  return openDatabase({ dbPath: config.dbPath });
};

export type SqliteRow = Record<string, unknown>;

// Memo repository exports
export {
  createMemo,
  getMemo,
  listMemos,
  countMemos,
  updateMemo,
  deleteMemo,
  buildPromoteBody,
  getPromotePreview,
  addComment,
  updateComment,
  deleteComment,
  listComments,
  findFirstIssueComment,
  type FirstIssueComment,
  listMemoLabels,
  setMemoLabels,
  setBookmark,
  type CreateMemoInput,
  type UpdateMemoInput,
  type ListMemoFilters,
  type PromotePreview,
  type PromotePreviewLink
} from './memoRepository.js';

// Task repository exports
export {
  createTask,
  getTask,
  listTasks,
  countTasks,
  updateTask,
  deleteTask,
  setTaskStatus,
  listTaskLabels,
  setTaskLabels,
  getTaskComment,
  demoteTask,
  type CreateTaskInput,
  type UpdateTaskInput,
  type ListTaskFilters,
  type DemoteTaskInput
} from './taskRepository.js';

// Task-specific aliases for shared functions
export {
  addComment as addTaskComment,
  updateComment as updateTaskComment,
  deleteComment as deleteTaskComment,
  listComments as listTaskComments,
  setBookmark as setTaskBookmark
} from './taskRepository.js';

// Label repository exports
export {
  listAllLabels,
  getLabel,
  getLabelByName,
  createLabel,
  attachLabelToIssue,
  detachLabelFromIssue,
  deleteLabel
} from './labelRepository.js';

// Link repository exports
export {
  createLink,
  updateLink,
  getLinkById,
  listLinks,
  deleteLink,
  findLink,
  findLinkBetween,
  findInverseParentChildLink,
  hasAncestor,
  graphRootExists,
  getGraphAdjacency,
  getGraphNodes,
  getGraphEdges,
  getGraphLabels,
  getGraphMemberships,
  type LinkGraphFilters,
  type CreateLinkInput,
  type ListLinksFilters
} from './linkRepository.js';

// Project repository exports
export {
  createProject,
  listProjects,
  getProjectById,
  getProjectsForIssue,
  deleteProject,
  projectRowToProject,
  type CreateProjectInput
} from './projectRepository.js';

// Project item repository exports
export {
  createProjectItem,
  listProjectItems,
  getProjectItem,
  updateProjectItem,
  deleteProjectItem,
  calculateNextPosition,
  projectItemRowToProjectItem,
  type CreateProjectItemInput,
  type UpdateProjectItemInput
} from './projectItemRepository.js';

// Activity log repository exports
export {
  createActivityLog,
  listActivityLog,
  getById as getActivityLogById,
  getByIssueId as getActivityLogByIssueId,
  getByProjectId as getActivityLogByProjectId,
  getCompletedTasks,
} from './activityLogRepository.js';

// Article repository exports
export {
  createArticle,
  getArticle,
  listArticles,
  countArticles,
  updateArticle,
  setArticleBookmark,
  deleteArticle,
  type CreateArticleInput,
  type UpdateArticleInput,
  type ListArticleFilters
} from './articleRepository.js';

// Template repository exports
export {
  createTemplate,
  getTemplate,
  listTemplates,
  countTemplates,
  updateTemplate,
  deleteTemplate,
  type CreateTemplateInput,
  type UpdateTemplateInput,
  type ListTemplateFilters
} from './templateRepository.js';

// Search repository exports
export {
  searchByKeyword,
  searchKeywordPage,
  getIssueLabels,
  getIssueComments,
  type KeywordSearchResult,
  type KeywordSearchOptions,
  type KeywordMatch
} from './searchRepository.js';

// URL link repository exports
export {
  createUrlLink,
  getUrlLinkById,
  listUrlLinks,
  deleteUrlLink,
  updateUrlLink,
  type CreateUrlLinkInput,
  type UpdateUrlLinkInput
} from './urlLinkRepository.js';

// Sync repository exports
export {
  getLatestSeq,
  listSyncChanges,
  publishTaskComment,
  findIssueByUuid,
  findCommentByUuid,
  hasIssueLabel,
  undeleteIssue,
  undeleteComment,
  getAppliedOp,
  recordAppliedOp,
  type SyncChange,
  type SyncChangesPage,
  type SyncEntity,
  type SyncIssueRecord,
  type SyncCommentRecord,
  type AppliedOpRecord
} from './syncRepository.js';
export { copyIssueToArticle, transferIssueToMemo } from './issueConversionRepository.js';
