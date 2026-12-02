import { memoPreviewTitle } from 'meme-gtd-shared';

export function memoDetailTitle(body: string): string {
  return memoPreviewTitle(body).replace(/^#{1,6} /, '') || 'Memo';
}
