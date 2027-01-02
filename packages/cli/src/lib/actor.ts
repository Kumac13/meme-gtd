import { Errors } from '@oclif/core';
import type { Actor } from 'meme-gtd-shared';

/**
 * MGTD_ACTOR から操作者を決める。
 *
 * 人のときは 'human' ではなく undefined を返す（操作者を渡していなかった従来の動きを変えないため）。
 * AI が環境変数を外すことまでは防げない。取り違えを防ぐための仕組みである。
 */
export const resolveActor = (): Actor | undefined => {
  const value = process.env.MGTD_ACTOR;
  if (!value || value === 'human') {
    return undefined;
  }
  if (value === 'ai') {
    return 'ai';
  }
  throw new Errors.CLIError(`Invalid MGTD_ACTOR: "${value}". Use "ai" or "human", or unset it.`, { exit: 2 });
};

/** AI のとき、一覧で --limit を省いた場合の件数（会話に入る量を抑えるため） */
export const AI_DEFAULT_LIST_LIMIT = 20;

export const isAiActor = (): boolean => resolveActor() === 'ai';

/** AI に許すコマンド。ここに無いものは実行前に断る。 */
const AI_ALLOWED_COMMANDS: readonly string[] = [
  'memo:list',
  'memo:view',
  'task:view',
  'task:list',
  'task:create',
  'task:edit',
  'task:close',
  'task:cancel',
  'task:reopen',
  'task:comment',
  'task:comment:add',
  'task:comment:edit',
  'task:comment:view',
  'task:comment:set',
  'article:list',
  'article:view',
  'search:keyword',
  'link:add',
  'link:list',
  'label:list',
  'project:list',
  'project:view',
  'version'
];

/**
 * 振り分けが済んだ引数（先頭がコロン区切りのコマンド ID）を、実行前に確かめる。
 * 断るときは理由を返す。ヘルプの表示だけになる呼び出しは通す。
 */
export const findAiCommandViolation = (argv: readonly string[]): string | undefined => {
  if (!isAiActor() || argv.length === 0) {
    return undefined;
  }
  // oclif は `--` より前の --help だけをヘルプとして扱う
  const separator = argv.indexOf('--');
  const beforeSeparator = separator === -1 ? argv : argv.slice(0, separator);
  if (beforeSeparator.includes('--help') || AI_ALLOWED_COMMANDS.includes(argv[0])) {
    return undefined;
  }
  const allowed = AI_ALLOWED_COMMANDS.map((id) => id.replaceAll(':', ' ')).join(', ');
  return `Command not allowed when MGTD_ACTOR=ai: ${argv[0].replaceAll(':', ' ')}\nAllowed: ${allowed}`;
};
