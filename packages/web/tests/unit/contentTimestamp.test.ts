import { describe, expect, it } from 'vitest';
import { contentTimestamp } from '../../src/utils/contentTimestamp';

describe('contentTimestamp', () => {
  it('uses creation time and the creation label before any text edit', () => {
    expect(contentTimestamp('created', 'title updated', { createdBy: 'ai', aiCreationLabel: 'AI created' }))
      .toEqual({ timestamp: 'created', label: 'AI created' });
    expect(contentTimestamp('created', 'updated', { createdBy: 'ai', aiCreationLabel: 'AI commented' }))
      .toEqual({ timestamp: 'created', label: 'AI commented' });
  });

  it('shows the attribution of an actual edit', () => {
    expect(contentTimestamp('created', 'updated', {
      createdBy: 'ai', lastEditedBy: 'human', aiCreationLabel: 'AI commented',
    })).toEqual({ timestamp: 'updated', label: 'AI and Human edited' });
    expect(contentTimestamp('created', 'updated', {
      createdBy: 'ai', lastEditedBy: 'ai', aiCreationLabel: 'AI created',
    })).toEqual({ timestamp: 'updated', label: 'AI edited' });
  });

  it('preserves the generic timestamp display for human and legacy content', () => {
    const human = { createdBy: 'human', aiCreationLabel: 'AI created' } as const;
    expect(contentTimestamp('created', 'created', human)).toEqual({ timestamp: 'created', label: undefined });
    expect(contentTimestamp('created', 'updated', human)).toEqual({ timestamp: 'updated', label: 'edited' });
    expect(contentTimestamp('created', 'created', { ...human, lastEditedBy: 'human' }))
      .toEqual({ timestamp: 'created', label: 'edited' });
  });
});
