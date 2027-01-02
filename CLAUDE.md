# meme-gtd 開発ガイド

GTD (Getting Things Done) ベースのローカルファースト個人タスク管理ツール。
pnpmモノレポ（CLI / REST API / Web UI / Chrome拡張 / MCPサーバー）+ iOSアプリ。単一ユーザー・認証なし。

## ドキュメントルーティング（作業前にここで参照先を決める）

| 状況 | 読むもの |
|---|---|
| 実装に着手する前（必須） | `docs/architecture.md`（構造・波及範囲・設計意図） |
| 要件・仕様を確認したい | `docs/requirement.md` |
| DBスキーマ・データ構造に触れる | `docs/er-diagram.md`（データモデルの正） |
| CLIコマンドの仕様 | `docs/cli-commands.md` |
| REST APIのフィルタ・検索仕様 | `docs/api-filtering.md`（契約の正は `packages/api/docs/api/openapi.yaml`） |
| バージョニングポリシー | `docs/versioning.md` |
| ドキュメント自体を追加・変更する | `docs/CLAUDE.md`（カタログ・ガバナンス・書き方） |
| エージェント共通の行動規範（コミット規律等） | `AGENTS.md` |
| パッケージ固有のルール | 各ディレクトリの `CLAUDE.md`（自動ロードされる） |

## 定型作業スキル

定型手順は `.claude/skills/` にスキル化しており、各手順の唯一の正。該当する作業では必ずスキルに従うこと。

| スキル | 使うタイミング |
|---|---|
| `test-env` | CLI/API/Web UIの検証・テスト前（本番環境保護） |
| `api-schema-sync` | APIスキーマ・ルート・ハンドラ変更時の同期チェーン |
| `db-migration` | DBスキーマ変更・本番マイグレーション時 |
| `ios-deploy` | iOSアプリのビルド・デプロイ時 |
| `release` | 新機能・修正の実装完了後のバージョンバンプ（指示がなくても自動実行） |

## <critical-safety>本番データの保護</critical-safety>

**IMPORTANT: 検証・テストは必ずテスト環境で行うこと。開発・検証での `mgtd` の直接実行は禁止。**

過去に検証中の `mgtd` 直接実行で本番DBが全消去された（Issue #48、172KB → 0KB）。
`mgtd` はデフォルトで本番DB（`~/.local/share/mgtd/issues.db`）に接続するため、一度のミスが全データ喪失につながる。

- 例外: meme-flow が `MGTD_ACTOR=ai` を渡して起動した AI は、自分の作業の Task と Article を扱うときと、Memo を読むときに限り `mgtd` を直接使ってよい。開発・検証では、この場合も下のテスト環境を使う
- CLI検証は `pnpm mgtd:test`、APIは `curl http://localhost:3001/...`、Web UIは http://localhost:3001 を使う（手順・環境対応表: test-env スキル）
- 本番DBへのマイグレーションはユーザーの明示的な指示があるときのみ（手順: db-migration スキル）
- 誤って本番を変更した場合: 即座に停止し、変更内容を報告してユーザーの指示を仰ぐ

## 開発の基本ルール

- バックエンド（API/DB）の変更・追加には必ず対応するテストを書く（テストなしのバックエンド変更は禁止）
- 実装前に `docs/architecture.md` で変更の波及範囲を確認する（同期チェーンの更新漏れを防ぐため）
- ユーザーに報告・確認を求める前に、自分でビルド・動作確認を済ませる（エラーをユーザーに発見させない）
- 利用環境への反映は依頼の到達点に合わせる。Web の引き渡しは `packages/web/CLAUDE.md`、iOS の画面確認・配布は `ios/CLAUDE.md`、MCP の接続確認は `packages/mcp/CLAUDE.md` を参照する
- 実装中は論理的な区切りごとにコミットする（コミット順・バンプ位置・typeの規範: `AGENTS.md`「Release and commit discipline」）
- 指示にない範囲へ作業を広げる判断が必要な場合は、事前にユーザーへ確認する
- コマンド・ファイル内容は `...` 等で省略せず全文を提示する
- 実装完了後は release スキルでバージョンバンプする（ドキュメントのみ・テストのみの変更は不要）

### Push前のローカル検証（必須）

git push する前にCIと同じチェックをローカルで通すこと:

```bash
pnpm --filter meme-gtd-api lint && pnpm --filter meme-gtd-api openapi:validate && pnpm --filter meme-gtd-api test && pnpm --filter meme-gtd-mcp lint && pnpm --filter meme-gtd-mcp test && pnpm --filter meme-gtd-web test && pnpm build && pnpm knip
```

Web テストには共通コンポーネントの境界チェック（`ComponentBoundaries.test.ts`、iOS ソース走査を含む）が含まれる。iOS のみの変更でも Web テストは実行すること。

## 言語と対話

- ユーザーとの対話: 日本語・丁寧語（ですます調）・絵文字なし
- アプリ内のユーザー向けテキスト（UIラベル・CLI出力・エラーメッセージ）: 英語で統一
- コードコメント・ドキュメント: 日本語
