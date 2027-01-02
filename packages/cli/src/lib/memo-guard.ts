import { Errors } from '@oclif/core';
import type { MgtdConfig } from 'meme-gtd-config';
import { getIssueType } from 'meme-gtd-core';
import { ensureDatabase } from 'meme-gtd-db';
import { isAiActor } from './actor.js';

/** AI のとき、指定した ID に Memo があれば断る。 */
export const refuseMemoForAi = (config: MgtdConfig, issueIds: readonly number[]): void => {
  if (!isAiActor()) {
    return;
  }
  const db = ensureDatabase(config);
  try {
    const memoId = issueIds.find((id) => getIssueType(db, id) === 'memo');
    if (memoId !== undefined) {
      throw new Errors.CLIError(`#${memoId} is a memo. Memos are not available when MGTD_ACTOR=ai.`, { exit: 1 });
    }
  } finally {
    db.close();
  }
};
