import type { Root, ElementContent } from 'hast';

/** A deliberately small subset: one paragraph of plain text and soft line breaks. */
export function plainCommentTree(source: string): Root | undefined {
  if (!source || source.includes('\r')) return undefined;
  // CommonMark ignores trailing blank lines; keep internal blank lines as fallback.
  const lines = source.split('\n');
  while (lines.length > 1 && /^ *$/.test(lines[lines.length - 1])) lines.pop();
  // Reject punctuation that can introduce Markdown, GFM, HTML, URLs or entities.
  // Underscores are allowed only between ASCII identifier characters.
  for (const line of lines) {
    if (!line || line.startsWith(' ') || line.endsWith(' ') || /www\./i.test(line) ||
        /^\d{1,9}[.)](?: |$)/.test(line) || /^=+$/.test(line) ||
        !/^[\p{L}\p{N} 、。？，；（）,'";=()_.>]+$/u.test(line) ||
        /(?<!=)>/.test(line)) return undefined;
    for (let index = line.indexOf('_'); index !== -1; index = line.indexOf('_', index + 1)) {
      if (!/[a-zA-Z0-9]/.test(line[index - 1] ?? '') || !/[a-zA-Z0-9]/.test(line[index + 1] ?? '')) return undefined;
    }
  }
  const children: ElementContent[] = [];
  lines.forEach((line, index) => {
    if (index) {
      children.push({ type: 'element', tagName: 'br', properties: {}, children: [] });
    }
    // rehype-raw後と同様に、改行と次の行を一つのテキストノードにする。
    children.push({ type: 'text', value: index === 0 ? line : `\n${line}` });
  });
  return { type: 'root', children: [{ type: 'element', tagName: 'p', properties: {}, children }] };
}
