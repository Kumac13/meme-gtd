CREATE INDEX IF NOT EXISTS idx_links_server_seq ON links(server_seq)
WHERE server_seq IS NOT NULL;

CREATE TABLE IF NOT EXISTS sync_link_tombstones (
    id INTEGER PRIMARY KEY,
    server_seq INTEGER NOT NULL UNIQUE,
    deleted_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);

CREATE TRIGGER IF NOT EXISTS links_sync_ai AFTER INSERT ON links
WHEN NEW.origin_issue_id IS NOT NULL
BEGIN
    UPDATE sync_sequence SET seq = seq + 1 WHERE id = 1;
    UPDATE links SET server_seq = (SELECT seq FROM sync_sequence WHERE id = 1)
    WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS links_sync_au AFTER UPDATE OF
    source_issue_id, target_issue_id, link_type, origin_issue_id, origin_comment_id
ON links WHEN NEW.origin_issue_id IS NOT NULL
BEGIN
    UPDATE sync_sequence SET seq = seq + 1 WHERE id = 1;
    UPDATE links SET server_seq = (SELECT seq FROM sync_sequence WHERE id = 1)
    WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS links_sync_ad AFTER DELETE ON links
WHEN OLD.origin_issue_id IS NOT NULL
BEGIN
    UPDATE sync_sequence SET seq = seq + 1 WHERE id = 1;
    INSERT INTO sync_link_tombstones (id, server_seq)
    VALUES (OLD.id, (SELECT seq FROM sync_sequence WHERE id = 1));
END;
