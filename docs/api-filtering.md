# APIフィルタリング・検索リファレンス

> 目的: REST API（/api/tasks, /api/memos 等）のクエリパラメータ・検索仕様のリファレンス
> 読むタイミング: APIのフィルタ・検索パラメータを使う・変更する前
> 更新タイミング: APIのクエリパラメータ変更時（api-schema-sync スキルのチェックリストに含まれる）

REST APIでタスク・メモをフィルタリング・検索する方法を説明する。

**注意**: 例は全てテスト環境（ポート3001、`pnpm server:dev` で起動）を使用。本番ポート3000へ検証アクセスしないこと（test-env スキル参照）。

## ベースURL

```
http://localhost:3001/api
```

## Tasks エンドポイント

### GET /api/tasks

タスク一覧を取得する。フィルタと検索をクエリパラメータで指定できる。

#### クエリパラメータ

| パラメータ | 型 | 説明 | 例 |
|-----------|------|-------------|---------|
| `status` | string | ステータスでフィルタ。有効値は `inbox`, `open`, `next`, `waiting`, `scheduled`, `someday`, `done`, `canceled` の8種 | `open`, `next` |
| `bookmarked` | string | ブックマーク状態でフィルタ | `true`, `false` |
| `label` | string | ラベル名でフィルタ。カンマ区切りでOR条件 | `bug`, `bug,enhancement` |
| `search` | string | title・bodyを全文検索（FTS5）。複数語はAND条件 | `authentication`, `login OAuth` |
| `projectId` | string | プロジェクトIDでフィルタ。カンマ区切りでOR条件。`none` で未所属を指定（`none,1` の併用可） | `1`, `1,2,3`, `none` |
| `scheduledFrom` | string | 予定日がこの日付以降のタスク（YYYY-MM-DD） | `2025-11-01` |
| `scheduledTo` | string | 予定日がこの日付以前のタスク（YYYY-MM-DD） | `2025-11-30` |
| `limit` | number | 返却件数の上限（デフォルト: 100、最大: 1000） | `50` |
| `offset` | number | スキップする件数（デフォルト: 0） | `100` |

#### 単一ラベルでフィルタ

```bash
curl http://localhost:3001/api/tasks?label=bug
```

**レスポンス:**
```json
{
  "data": [
    {
      "id": 1,
      "type": "task",
      "title": "Fix login bug",
      "bodyMd": "Description...",
      "status": "open",
      "labels": ["bug"],
      ...
    }
  ],
  "total": 1,
  "limit": 100,
  "offset": 0
}
```

#### 複数ラベルでフィルタ（OR条件）

カンマ区切りで複数ラベルを指定する。指定したラベルの**いずれか**に一致するタスクが返る。

```bash
curl http://localhost:3001/api/tasks?label=bug,enhancement
```

#### ステータスでフィルタ

```bash
curl http://localhost:3001/api/tasks?status=inbox
curl http://localhost:3001/api/tasks?status=open
curl http://localhost:3001/api/tasks?status=next
curl http://localhost:3001/api/tasks?status=someday
curl http://localhost:3001/api/tasks?status=done
```

#### フィルタの組み合わせ（AND条件）

複数のフィルタパラメータを組み合わせると、**全ての**条件に一致するタスクが返る。

```bash
# オープンなbugのみ
curl "http://localhost:3001/api/tasks?label=bug&status=open"

# ブックマーク済みのbug・enhancement
curl "http://localhost:3001/api/tasks?label=bug,enhancement&bookmarked=true"

# nextステータスかつurgentラベル
curl "http://localhost:3001/api/tasks?status=next&label=urgent"
```

#### 全文検索

`search` パラメータによる一覧内検索はSQLite FTS5（`issues_fts`）を使用し、複数語は自動的にAND条件になる。

なお、タイプ横断のキーワード検索エンドポイント `GET /api/search/keyword` はFTS5ではなく**LIKE部分一致**を使用する（FTS5のトークナイザーが日本語の単語境界を認識しないための意図的な設計）。詳細は `docs/architecture.md` の「検索アーキテクチャ」を参照。

```bash
# "authentication" を含むタスクを検索
curl http://localhost:3001/api/tasks?search=authentication

# 複数語検索（両方の語を含むタスクが返る）
curl "http://localhost:3001/api/tasks?search=login+OAuth"

# ラベルフィルタとの組み合わせ
curl "http://localhost:3001/api/tasks?search=authentication&label=bug"

# ステータスフィルタとの組み合わせ
curl "http://localhost:3001/api/tasks?search=OAuth&status=open"

# 複数フィルタとの組み合わせ
curl "http://localhost:3001/api/tasks?search=login&label=bug,enhancement&status=open"
```

**検索時のレスポンス（プレビュー付き）:**
```json
{
  "data": [
    {
      "id": 2,
      "title": "Implement login feature",
      "bodyMd": "OAuth integration",
      "preview": "Implement <mark>login</mark> feature",
      "status": "open",
      "labels": ["feature"],
      ...
    }
  ],
  "total": 1,
  "limit": 100,
  "offset": 0
}
```

**検索の特徴:**
- **複数語AND**: `search=login OAuth` は両方の語を含むタスクを返す
- **部分一致**: FTS5による前方一致・部分語マッチをサポート
- **大文字小文字を区別しない**
- **プレビュー**: 検索時のみ `preview` フィールドが付与され、マッチ箇所が `<mark>` タグでハイライトされる

#### エラーハンドリング

**不正なステータス:**
```bash
curl http://localhost:3001/api/tasks?status=invalid
```

**レスポンス（400 Bad Request）:**
```json
{
  "error": "Invalid status value",
  "details": "status must be one of: inbox, open, next, waiting, scheduled, someday, done, canceled"
}
```

## Memos エンドポイント

### GET /api/memos

メモ一覧を取得する。フィルタと検索をクエリパラメータで指定できる。

#### クエリパラメータ

| パラメータ | 型 | 説明 | 例 |
|-----------|------|-------------|---------|
| `bookmarked` | string | ブックマーク状態でフィルタ | `true`, `false` |
| `label` | string | ラベル名でフィルタ。カンマ区切りでOR条件 | `idea`, `idea,meeting-notes` |
| `search` | string | メモ本文を全文検索（FTS5）。複数語はAND条件 | `meeting`, `action items` |
| `projectId` | string | プロジェクトIDでフィルタ。カンマ区切りでOR条件。`none` で未所属を指定 | `1`, `none` |
| `createdFrom` | string | 作成日がこの日付以降のメモ（YYYY-MM-DD） | `2025-11-01` |
| `createdTo` | string | 作成日がこの日付以前のメモ（YYYY-MM-DD） | `2025-11-30` |
| `limit` | number | 返却件数の上限（デフォルト: 100、最大: 1000） | `50` |
| `offset` | number | スキップする件数（デフォルト: 0） | `100` |
| `order` | string | created_atのソート順（デフォルト: `desc` — 新しい順） | `asc`, `desc` |

**注意**: メモにはステータスがない。`status` パラメータを指定しても無視される。

#### 単一ラベルでフィルタ

```bash
curl http://localhost:3001/api/memos?label=idea
```

#### 複数ラベルでフィルタ（OR条件）

```bash
curl http://localhost:3001/api/memos?label=idea,meeting-notes
```

#### フィルタの組み合わせ

```bash
# ブックマーク済みのidea
curl "http://localhost:3001/api/memos?label=idea&bookmarked=true"

# 複数ラベル + ブックマークフィルタ
curl "http://localhost:3001/api/memos?label=inbox,todo&bookmarked=true"
```

#### 全文検索

タスクと同様、`search` パラメータによる一覧内検索はSQLite FTS5を使用し、複数語は自動的にAND条件になる（横断検索 `GET /api/search/keyword` はLIKE部分一致。詳細は `docs/architecture.md` の「検索アーキテクチャ」を参照）。

```bash
# "meeting" を含むメモを検索
curl http://localhost:3001/api/memos?search=meeting

# 複数語検索（両方の語を含むメモが返る）
curl "http://localhost:3001/api/memos?search=action+items"

# ラベルフィルタとの組み合わせ
curl "http://localhost:3001/api/memos?search=requirements&label=meeting-notes"

# ブックマークフィルタとの組み合わせ
curl "http://localhost:3001/api/memos?search=important&bookmarked=true"
```

**検索時のレスポンス（プレビュー付き）:**
```json
{
  "data": [
    {
      "id": 4,
      "bodyMd": "Attended project meeting and discussed requirements",
      "preview": "Attended project <mark>meeting</mark> and discussed requirements",
      "labels": ["meeting-notes"],
      ...
    }
  ],
  "total": 1,
  "limit": 100,
  "offset": 0
}
```

## Links エンドポイント

### PATCH /api/links/{id}

`sourceIssueId`、`targetIssueId`、`linkType` を指定して、既存の2 Issue 間の関係を更新する。作成時と同じ向きで指定する。両端の Issue を入れ替えると向きが変わる。成功時は元の ID・作成日時・作成元を持つリンクを 200 で返す。作成元がある場合は `originIssueId`、コメント起点の場合は `originCommentId` も含める。不正な関係は 400、リンクまたは両端の Issue が存在しない場合は 404 を返す。

### GET /api/links/graph

非削除の Task・Memo・Article と保存済みの Issue 間リンクを、同じ読み取り時点の1レスポンスで返す。起点を省略すると、孤立 Issue を含む全体から検索・フィルタを適用する。

| パラメータ | 説明 |
|---|---|
| `rootId` | 起点の正の整数 ID。入出両方向にリンクをたどる |
| `depth` | 起点からの最大距離。正の整数。省略すると全到達範囲 |
| `q` | タイトル・Markdown 本文・非削除コメントへの部分一致（既存 keyword の LIKE と同じ） |
| `label` | カンマ区切りのラベル名。複数は OR |
| `projectId` | カンマ区切りの正の整数 ID または `none`（所属なし）。複数は OR |
| `bookmarked` | `true` でブックマーク済みに絞る。省略または `false` で全件 |
| `includeLabels` | `true` で返す Issue のラベル付与を含める。既定は `false` |

検索・ラベル・プロジェクト・ブックマークは条件間を AND とする。起点ありでは到達範囲を確定した後に条件を適用し、起点は条件に合わなくても返す。途中の点が表示条件で落ちても、その先に到達していれば表示対象になる。辺は保存時の source・target、種別、作成元を保ち、返却する Issue を両端に持つ辺を含める。

`rootId`・`depth` の省略値はレスポンスで `null`。空結果は 200 と空配列、不正な値や起点なしの `depth` は 400、存在しない・削除済み・対象外種別の起点は 404。成功レスポンスは `Cache-Control: no-store`。

起点ありの Issue は起点、最短距離、ID の順、起点なしは更新日時の降順と ID の昇順。返却上限は `limits`（Issue 5,000、辺 20,000、ラベル 2,000、付与 20,000）で返す。上限を超えると `truncated: true`。返却中の Issue・ラベルを端点に持つ付与を返す。外部 URL と本文の閲覧には既存の個別詳細 API を使う。

## Sync エンドポイント（iOSオフライン同期）

競合ルール・全体設計は `docs/architecture.md` の「同期アーキテクチャ」を参照。契約の正は `packages/api/docs/api/openapi.yaml`。

### GET /api/sync/changes

`server_seq` カーソル以降の変更（issues / comments / labels / issue_labels）を昇順で返す。論理削除行も含まれる（通常の一覧エンドポイントと異なる点）。

#### クエリパラメータ

| パラメータ | 型 | 説明 |
|---|---|---|
| `since` | number（必須） | このserverSeqより後の変更を返す。初回フルプルは `0` |
| `limit` | number | 1ページの最大件数（デフォルト500、最大1000） |
| `includeLinks` | `true` / `false` | `true` で作成元を記録したリンクの更新と削除を含める |

```bash
# 初回フルプル
curl "http://localhost:3001/api/sync/changes?since=0"

# カーソル継続（hasMore=true の間、最後の serverSeq を since に指定して繰り返す）
curl "http://localhost:3001/api/sync/changes?since=42&limit=500"
```

レスポンス: `{ changes: [{ serverSeq, entity, op, data }], latestSeq, hasMore }`

### POST /api/sync/push

クライアントの保留操作をFIFOで適用する。`opId` で冪等（再送は記録済み結果を返す）。1リクエストの `operations` は最大500件（超える分はクライアントがページ分割して送る）。

エンティティごとにサポートする操作が異なる:

| entity | type | 主なpayload | 冪等判定（opId台帳に加えて） |
|---|---|---|---|
| `memo` | create / update / delete | `bodyMd`, `isBookmarked`, `createdAt` | `uuid` |
| `comment` | create / update / delete | `bodyMd`, `createdAt`（親はトップレベル `issueUuid`） | `uuid` |
| `task` | **createのみ** | `title`（必須）, `bodyMd?`, `status?`, `taskKind?`, `scheduledStart/End?`, `isAllDay?`, `scheduledOn?`, `actualStart/End?`, `createdAt?`, `updatedAt?` | `uuid` |
| `article` | **createのみ** | `title`, `bodyMd`, `origin?`（省略時web）, `meta.originalUrl`（webのみ必須）, `meta.siteName?`, `meta.archivedAt?`, `createdAt?` | `uuid` |
| `label` | **createのみ** | `name`（必須・自然キー）, `description?`, `createdAt?` | `name`（同名既存は `alreadyApplied` で既存idを返す） |
| `issue_label` | **createのみ** | `issueUuid`, `labelName`（いずれも必須） | 既存の付与組み合わせ |
| `link` | **createのみ** | `sourceIssueUuid`, `targetIssueUuid`, `linkType`（いずれも必須。`relates` は逆向き既存も同一視） | 既存の同組リンク |

create専用エンティティ（task / article / label / issue_label / link）はiOS Standalone→Serverの一方向バルク移行用。update / delete を送ると400。依存順（labels → issues(task/article/memo) → issue_labels / comments → links）はクライアントが送信順で保証する。参照先（issueUuid / labelName / sourceIssueUuid / targetIssueUuid）が解決できない操作は `skipped` となり、`reason` に理由が入る。

```bash
curl -X POST "http://localhost:3001/api/sync/push" \
  -H "content-type: application/json" \
  -d '{
    "deviceId": "device-abc",
    "operations": [
      {
        "opId": "5f3a...",
        "entity": "memo",
        "type": "create",
        "uuid": "019f...",
        "payload": { "bodyMd": "offline memo", "createdAt": "2026-07-01T12:00:00.000Z" }
      },
      {
        "opId": "6a1b...",
        "entity": "task",
        "type": "create",
        "uuid": "019e...",
        "payload": {
          "title": "Migrated task",
          "status": "done",
          "actualStart": "2026-07-01T09:00:00",
          "actualEnd": "2026-07-01T10:00:00",
          "createdAt": "2026-06-30T12:00:00.000Z"
        }
      },
      {
        "opId": "7c2d...",
        "entity": "issue_label",
        "type": "create",
        "uuid": "019d...",
        "payload": { "issueUuid": "019e...", "labelName": "work" }
      }
    ]
  }'
```

レスポンス: `{ results: [{ opId, status, uuid, serverId?, updatedAt?, conflictCopyUuid?, reason? }], latestSeq }`。`status` は `applied` / `alreadyApplied` / `conflictCopied` / `skipped`。

## 応用例

APIは通常のREST APIなので、curl以外の任意のHTTPクライアント（Python requests、fetch等）からも同じパラメータで利用できる。以下ではcurl + jqを標準の例として示す。

### jq（JSONプロセッサ）との組み合わせ

```bash
# タスクのタイトルのみ抽出
curl -s "http://localhost:3001/api/tasks?label=bug" | jq '.data[].title'

# オープンなbugの件数（フィルタ全体の総数はtotalフィールド）
curl -s "http://localhost:3001/api/tasks?label=bug&status=open" | jq '.total'

# フィルタと整形
curl -s "http://localhost:3001/api/tasks?status=open" | jq '.data[] | {id, title, labels}'

# 特定フィールドの抽出
curl -s "http://localhost:3001/api/memos?label=idea" | jq '.data[] | {id, bodyMd}'

# ID・タイトルの一覧表示
curl -s "http://localhost:3001/api/tasks?label=urgent" | jq -r '.data[] | "\(.id): \(.title)"'
```

## レスポンス形式

一覧エンドポイントはページネーション付きオブジェクト（`data`, `total`, `limit`, `offset`）を返す。`data` 配列の各要素は以下の形式。

**Task:**
```json
{
  "id": 1,
  "type": "task",
  "title": "Task title",
  "bodyMd": "Description in Markdown",
  "status": "open",
  "taskKind": "action",
  "scheduledStart": "2025-11-05T10:00:00",
  "scheduledEnd": "2025-11-05T11:00:00",
  "isAllDay": false,
  "actualStart": null,
  "actualEnd": null,
  "scheduledOn": "2025-11-05",
  "startTime": "10:00",
  "endDate": null,
  "endTime": "11:00",
  "duration": null,
  "meta": {},
  "isBookmarked": false,
  "isDeleted": false,
  "createdAt": "2025-11-04T00:00:00.000Z",
  "updatedAt": "2025-11-04T00:00:00.000Z",
  "labels": ["bug", "urgent"],
  "commentCount": 2,
  "projectIds": [1],
  "linkIds": [],
  "preview": "Context <mark>preview</mark> with highlighted terms (only present when searching)"
}
```

**注意（非推奨フィールド）**: `scheduledOn`, `startTime`, `endTime`, `endDate`, `duration` は旧形式（非推奨）であり、後方互換のためレスポンスに残っている。現行のスケジュールフィールドは `scheduledStart` / `scheduledEnd` / `isAllDay` / `actualStart` / `actualEnd`。新規コードで旧形式を使わないこと。

**Memo:**
```json
{
  "id": 1,
  "type": "memo",
  "title": null,
  "bodyMd": "Memo content in Markdown",
  "status": null,
  "meta": {},
  "isBookmarked": false,
  "isDeleted": false,
  "createdAt": "2025-11-04T00:00:00.000Z",
  "updatedAt": "2025-11-04T00:00:00.000Z",
  "labels": ["idea", "inbox"],
  "commentCount": 0,
  "preview": "Context <mark>preview</mark> with highlighted terms (only present when searching)"
}
```

## 補足

- **大文字小文字**: ラベルのマッチングは大文字小文字を区別しない
- **空白**: ラベル値の前後の空白は自動的にトリムされる
- **空の結果**: フィルタ条件に一致する項目がない場合、`data` は空配列 `[]` になる
- **URLエンコード**: ラベル名に含まれる特殊文字はURLエンコードが必要（例: スペースは `%20`）

## OpenAPIドキュメント

全エンドポイントを含む完全なAPIドキュメントは以下で確認できる（テストサーバー起動時）。

```
http://localhost:3001/api-docs
```
