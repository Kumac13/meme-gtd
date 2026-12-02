-- 作成元の Issue に属するコメントを記録する。削除後も ID は履歴に残す。
ALTER TABLE links ADD COLUMN origin_comment_id INTEGER;
