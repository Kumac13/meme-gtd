import type { ElementContent, Root } from 'hast';
import type { Plugin } from 'unified';
import { SKIP, visit } from 'unist-util-visit';
import { splitKeyword } from './searchHighlight';

export const rehypeSearchHighlight: Plugin<[string], Root> = (query) => (tree) => {
  visit(tree, 'element', (node) => {
    // コードブロックのテキストはシンタックスハイライト処理にそのまま渡す。
    if (node.tagName === 'mark' || node.tagName === 'pre') return SKIP;
    // a 直下のテキストは参照ラベルの判定と展開が済んでから強調する。
    if (node.tagName === 'a') return;

    node.children = node.children.flatMap<ElementContent>((child) => {
      if (child.type !== 'text') return [child];

      const parts = splitKeyword(child.value, query);
      if (parts.length === 1) return [child];
      return parts.map((value, index) => {
        const text = { type: 'text' as const, value };
        return index % 2 === 1
          ? { type: 'element', tagName: 'mark', properties: { dataSearchHighlight: '' }, children: [text] }
          : text;
      });
    });
  });
};
