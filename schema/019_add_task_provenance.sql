-- 既存のタスク・コメントは人間作成とし、最終編集者は未記録とする。
ALTER TABLE issues ADD COLUMN created_by TEXT NOT NULL DEFAULT 'human' CHECK (created_by IN ('human', 'ai'));
ALTER TABLE issues ADD COLUMN body_last_edited_by TEXT CHECK (body_last_edited_by IN ('human', 'ai'));
ALTER TABLE issues ADD COLUMN title_last_edited_by TEXT CHECK (title_last_edited_by IN ('human', 'ai'));
ALTER TABLE comments ADD COLUMN created_by TEXT NOT NULL DEFAULT 'human' CHECK (created_by IN ('human', 'ai'));
ALTER TABLE comments ADD COLUMN last_edited_by TEXT CHECK (last_edited_by IN ('human', 'ai'));
