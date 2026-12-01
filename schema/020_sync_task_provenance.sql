-- 作成者を固定し、来歴の変更を同期フィードに載せる。
CREATE TRIGGER IF NOT EXISTS issues_created_by_immutable
BEFORE UPDATE OF created_by ON issues WHEN NEW.created_by IS NOT OLD.created_by
BEGIN
    SELECT RAISE(ABORT, 'Issue creator is immutable');
END;

CREATE TRIGGER IF NOT EXISTS comments_created_by_immutable
BEFORE UPDATE OF created_by ON comments WHEN NEW.created_by IS NOT OLD.created_by
BEGIN
    SELECT RAISE(ABORT, 'Comment creator is immutable');
END;

DROP TRIGGER IF EXISTS issues_sync_au;
CREATE TRIGGER IF NOT EXISTS issues_sync_au AFTER UPDATE OF
    type, title, body_md, status, scheduled_on, meta, updated_at,
    is_bookmarked, is_deleted, start_time, end_time, duration, end_date,
    scheduled_start, scheduled_end, is_all_day, actual_start, actual_end, task_kind,
    template_target, created_by, body_last_edited_by, title_last_edited_by
ON issues
BEGIN
    UPDATE sync_sequence SET seq = seq + 1 WHERE id = 1;
    UPDATE issues SET server_seq = (SELECT seq FROM sync_sequence WHERE id = 1)
    WHERE id = NEW.id;
END;

DROP TRIGGER IF EXISTS comments_sync_au;
CREATE TRIGGER IF NOT EXISTS comments_sync_au AFTER UPDATE OF
    issue_id, body_md, updated_at, is_deleted, created_by, last_edited_by
ON comments
BEGIN
    UPDATE sync_sequence SET seq = seq + 1 WHERE id = 1;
    UPDATE comments SET server_seq = (SELECT seq FROM sync_sequence WHERE id = 1)
    WHERE id = NEW.id;
END;
