-- 関係の向きや種別と独立した作成元の Issue。
ALTER TABLE links ADD COLUMN origin_issue_id INTEGER;
