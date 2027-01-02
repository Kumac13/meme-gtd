import { Errors } from '@oclif/core';
import type { MgtdConfig } from 'meme-gtd-config';
import { getIssueType } from 'meme-gtd-core';
import { ensureDatabase } from 'meme-gtd-db';
import { isAiActor } from './actor.js';

/** AI のとき、リンクの対象に Memo があれば断る（AI に許すのは Memo の閲覧だけのため）。 */
export const refuseMemoLinkForAi = (config: MgtdConfig, issueIds: readonly number[]): void => {
  if (!isAiActor()) {
    return;
  }
  const db = ensureDatabase(config);
  try {
    const memoId = issueIds.find((id) => getIssueType(db, id) === 'memo');
    if (memoId !== undefined) {
      throw new Errors.CLIError(`#${memoId} is a memo. Memos are read-only when MGTD_ACTOR=ai.`, { exit: 1 });
    }
  } finally {
    db.close();
  }
};
