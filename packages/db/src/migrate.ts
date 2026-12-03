import Database from 'better-sqlite3';
import fs from 'fs-extra';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

interface MigrationResult {
  applied: string[];
  skipped: string[];
}

const schemaDir = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  './schema'
);

const migrations = [
  { version: '001_init', file: path.join(schemaDir, '001_init.sql') },
  { version: '002_add_project_view_meta', file: path.join(schemaDir, '002_add_project_view_meta.sql') },
  { version: '003_add_fts5', file: path.join(schemaDir, '003_add_fts5.sql') },
  { version: '004_add_task_time_fields', file: path.join(schemaDir, '004_add_task_time_fields.sql') },
  { version: '005_add_task_end_date', file: path.join(schemaDir, '005_add_task_end_date.sql') },
  { version: '006_add_project_status_and_schedule', file: path.join(schemaDir, '006_add_project_status_and_schedule.sql') },
  { version: '007_add_calendar_datetime_fields', file: path.join(schemaDir, '007_add_calendar_datetime_fields.sql') },
  { version: '008_add_activity_log', file: path.join(schemaDir, '008_add_activity_log.sql') },
  { version: '009_activity_log_immutability', file: path.join(schemaDir, '009_activity_log_immutability.sql') },
  { version: '010_update_issues_type_check', file: path.join(schemaDir, '010_update_issues_type_check.sql') },
  { version: '011_add_url_links', file: path.join(schemaDir, '011_add_url_links.sql') },
  { version: '012_add_task_kind', file: path.join(schemaDir, '012_add_task_kind.sql') },
  { version: '013_add_embeddings', file: path.join(schemaDir, '013_add_embeddings.sql') },
  { version: '014_add_sync_support', file: path.join(schemaDir, '014_add_sync_support.sql') },
  { version: '015_add_template_issue_type', file: path.join(schemaDir, '015_add_template_issue_type.sql') },
  { version: '016_add_article_origin', file: path.join(schemaDir, '016_add_article_origin.sql') },
  { version: '017_backfill_article_origin', file: path.join(schemaDir, '017_backfill_article_origin.sql') },
  { version: '018_drop_issue_embeddings', file: path.join(schemaDir, '018_drop_issue_embeddings.sql') },
  { version: '019_add_task_provenance', file: path.join(schemaDir, '019_add_task_provenance.sql'), atomic: true },
  { version: '020_sync_task_provenance', file: path.join(schemaDir, '020_sync_task_provenance.sql'), atomic: true },
  { version: '021_link_origin_issue', file: path.join(schemaDir, '021_link_origin_issue.sql'), atomic: true },
  { version: '022_link_origin_comment', file: path.join(schemaDir, '022_link_origin_comment.sql'), atomic: true },
  { version: '023_link_server_seq', file: path.join(schemaDir, '023_link_server_seq.sql'), atomic: true },
  { version: '024_sync_link_origins', file: path.join(schemaDir, '024_sync_link_origins.sql'), atomic: true }
] as const;

const prepareDatabase = (db: Database.Database): void => {
  db.pragma('journal_mode = WAL');
  db.pragma('foreign_keys = ON');
};

export const applyMigrations = (dbPath: string): MigrationResult => {
  const absolutePath = path.resolve(dbPath);
  fs.ensureDirSync(path.dirname(absolutePath));
  const db = new Database(absolutePath);
  prepareDatabase(db);

  const result: MigrationResult = { applied: [], skipped: [] };

  const hasMigrationTable = db
    .prepare("SELECT name FROM sqlite_master WHERE type='table' AND name='schema_migrations'")
    .get();

  if (!hasMigrationTable) {
    db.exec(
      "CREATE TABLE IF NOT EXISTS schema_migrations (version TEXT PRIMARY KEY, applied_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')))"
    );
  }

  const appliedMigration = db.prepare('SELECT 1 FROM schema_migrations WHERE version = ? LIMIT 1');
  const recordMigration = db.prepare('INSERT OR IGNORE INTO schema_migrations (version) VALUES (?)');

  try {
    for (const migration of migrations) {
      if (!fs.existsSync(migration.file)) {
        throw new Error(`Migration file not found: ${migration.file}`);
      }

      if ('atomic' in migration) {
        // 列の追加と適用記録を同じトランザクションに入れ、途中で止まった場合も再実行できるようにする。
        const applied = db.transaction(() => {
          if (appliedMigration.get(migration.version)) return false;
          db.exec(fs.readFileSync(migration.file, 'utf-8'));
          recordMigration.run(migration.version);
          return true;
        }).immediate();
        (applied ? result.applied : result.skipped).push(migration.version);
        continue;
      }

      if (appliedMigration.get(migration.version)) {
        result.skipped.push(migration.version);
        continue;
      }

      const sql = fs.readFileSync(migration.file, 'utf-8');
      try {
        db.exec(sql);
      } catch (error: any) {
        // 過去のマイグレーションで手動追加済みの列を許容する。
        if (error.code !== 'SQLITE_ERROR' || !error.message.includes('duplicate column name')) {
          throw error;
        }
      }

      recordMigration.run(migration.version);
      result.applied.push(migration.version);
    }
    return result;
  } finally {
    db.close();
  }
};
