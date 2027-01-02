import type { Comment } from 'meme-gtd-shared';

const FIRST_LINE_LIMIT = 80;

const firstLineOf = (bodyMd: string): string => {
  const line = bodyMd.split('\n').find((candidate) => candidate.trim() !== '') ?? '';
  return [...line.replace(/^[#\s]+/, '').trimEnd()].slice(0, FIRST_LINE_LIMIT).join('');
};

/** 本文を読まずに選べるようにするための、Comment の目録 */
export const buildCommentIndex = (comments: readonly Comment[]) =>
  comments.map((comment) => ({
    id: comment.id,
    createdBy: comment.createdBy,
    createdAt: comment.createdAt,
    updatedAt: comment.updatedAt,
    chars: [...comment.bodyMd].length,
    firstLine: firstLineOf(comment.bodyMd)
  }));

export const formatCommentIndex = (index: ReturnType<typeof buildCommentIndex>): string[] => {
  if (index.length === 0) {
    return ['Comments: 0'];
  }
  const idWidth = Math.max(...index.map((entry) => String(entry.id).length)) + 1;
  const charsWidth = Math.max(...index.map((entry) => String(entry.chars).length));
  return [
    `Comments: ${index.length} (mgtd task comment view <id>)`,
    ...index.map((entry) =>
      [
        `#${entry.id}`.padEnd(idWidth),
        entry.createdBy.padEnd('human'.length),
        entry.createdAt.slice(0, 10),
        `${String(entry.chars).padStart(charsWidth)} chars`,
        entry.firstLine
      ].join('  ')
    )
  ];
};
