import { describe, expect, it } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import remarkBreaks from 'remark-breaks';
import rehypeRaw from 'rehype-raw';
import rehypeSanitize from 'rehype-sanitize';
import { restoreCommentTree } from './commentRenderCache';
import { plainCommentTree } from './plainCommentTree';

const normal = (text: string) => renderToStaticMarkup(<ReactMarkdown remarkPlugins={[remarkGfm, remarkBreaks]} rehypePlugins={[rehypeRaw, rehypeSanitize]}>{text}</ReactMarkdown>);
const fast = (text: string) => {
  const tree = plainCommentTree(text);
  if (!tree) throw new Error('unexpected fallback');
  return renderToStaticMarkup(<ReactMarkdown rehypePlugins={[[restoreCommentTree, tree], rehypeSanitize]}>{''}</ReactMarkdown>);
};

describe('plainCommentTree', () => {
  it('matches standard DOM for supported plain paragraphs and identifiers', () => {
    for (const text of ['日本語の文章です。\n次の行です。', 'SELECT item_id, created_at\nFROM table_name', 'abc', 'A_B 123', 'a\nb\nc', '、。 abc (SQL) = 2', 'a\n', 'a\n   ', 'line..\n日本語.', 'const FIRST_BODY_QA_MARKER = items.flatMap(record => record.entries).filter(item => item.active).map(item => item.label);']) {
      expect(fast(text)).toBe(normal(text));
    }
  });
  it('falls back for ambiguous or structured markdown', () => {
    for (const text of ['', 'a\n\nb', ' a', 'a ', 'a  \nb', 'a\r\nb', 'a\tb', '*item*', '_item_', 'a__b', '# title', '1. list', '1.', '2)', 'Heading\n===', '- list', 'https://example.com', 'www.example.com', 'WWW.example.com', '2. list', 'x > y', 'a@example.com', '<b>x</b>', '&amp;', '[x](url)', '`code`', 'a\\b', '|table|', '~~strike~~', '---', '😀']) {
      expect(plainCommentTree(text), text).toBeUndefined();
    }
  });
});

