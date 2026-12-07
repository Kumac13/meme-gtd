import { render } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { MarkdownRenderer } from '../../src/utils/markdown';
import { cachedCommentTree, preloadCommentTrees } from '../../src/utils/commentRenderCache';

describe('saved comment rendering', () => {
  it('reuses the parsed body while preserving sanitization and invalidating edited content', async () => {
    const content = 'a_b '.repeat(80) + '\n\n**formatted** <script>unsafe()</script>';
    const id = 881;
    const { container, rerender } = render(<MarkdownRenderer commentId={id} content={content} />);
    const original = container.innerHTML;
    const tree = cachedCommentTree(id, content);
    expect(tree).toBeDefined();
    expect(container.querySelector('strong')?.textContent).toBe('formatted');
    expect(container.querySelector('script')).toBeNull();
    await preloadCommentTrees([{ id, bodyMd: content }]);
    rerender(<MarkdownRenderer commentId={id} content={content} />);
    expect(cachedCommentTree(id, content)).toBe(tree);
    expect(container.innerHTML).toBe(original);
    const edited = content + ' edit';
    expect(cachedCommentTree(id, edited)).toBeUndefined();
    rerender(<MarkdownRenderer commentId={id} content={edited} />);
    expect(container.textContent).toContain(' edit');
    expect(cachedCommentTree(id, content)).toBeUndefined();
  });
});
