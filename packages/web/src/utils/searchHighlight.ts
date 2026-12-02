import { createElement } from 'react';
import type { ReactNode } from 'react';

function escapeRegex(str: string): string {
  return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

export function extractSnippet(text: string, query: string, contextChars = 20): string {
  const lower = text.toLowerCase();
  const queryLower = query.toLowerCase();
  const idx = lower.indexOf(queryLower);
  if (idx === -1) return text.slice(0, contextChars * 2);

  const start = Math.max(0, idx - contextChars);
  const end = Math.min(text.length, idx + query.length + contextChars);
  let snippet = '';
  if (start > 0) snippet += '...';
  snippet += text.slice(start, end);
  if (end < text.length) snippet += '...';
  return snippet;
}

export function splitKeyword(text: string, query: string): string[] {
  return text.split(new RegExp(`(${escapeRegex(query)})`, 'gi'));
}

export function highlightKeyword(text: string, query?: string, style: 'inline' | 'mark' = 'inline'): ReactNode {
  if (!query) return text;
  const parts = splitKeyword(text, query);
  if (parts.length === 1) return text;
  return parts.map((part, i) =>
    i % 2 === 0 ? part
      : style === 'mark'
        ? createElement('mark', { key: i, 'data-search-highlight': '' }, part)
        : createElement('span', { key: i, className: 'font-semibold text-github-green-700' }, part)
  );
}
