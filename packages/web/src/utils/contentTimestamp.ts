import type { Actor } from 'meme-gtd-shared';

export interface ContentAuthorship {
  createdBy?: Actor;
  lastEditedBy?: Actor | null;
  aiCreationLabel: 'AI created' | 'AI commented';
}

export function contentTimestamp(createdAt: string, updatedAt: string, authorship?: ContentAuthorship) {
  if (authorship?.lastEditedBy === 'ai') {
    return { timestamp: updatedAt, label: 'AI edited' };
  }
  if (authorship?.createdBy === 'ai') {
    return authorship.lastEditedBy === 'human'
      ? { timestamp: updatedAt, label: 'AI and Human edited' }
      : { timestamp: createdAt, label: authorship.aiCreationLabel };
  }
  return {
    timestamp: updatedAt,
    label: authorship?.lastEditedBy === 'human' || updatedAt !== createdAt ? 'edited' : undefined,
  };
}
