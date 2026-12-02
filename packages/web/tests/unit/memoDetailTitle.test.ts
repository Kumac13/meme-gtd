import { describe, expect, it } from 'vitest';
import { memoDetailTitle } from '../../src/utils/memoDetailTitle';

describe('memoDetailTitle', () => {
  it('uses a one-line body preview without a leading Markdown heading marker', () => {
    const body = '\n  # Heading\n' + 'あ'.repeat(40);
    expect(memoDetailTitle(body)).toBe('Heading ' + 'あ'.repeat(20) + '…');
  });

  it('falls back to Memo for a whitespace-only body', () => {
    expect(memoDetailTitle(' \n\t ')).toBe('Memo');
  });
});
