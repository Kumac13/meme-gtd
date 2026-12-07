import { render, screen } from '@testing-library/react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import { describe, expect, it } from 'vitest';

describe('Markdown text event compaction', () => {
  it('preserves adjacent plain text, inline syntax, and GFM link positions', () => {
    const literal = 'SELECT a_b, c%d FROM data WHERE x<=1 AND f() = (?); ';
    const prefix = literal.repeat(40);
    const markdown = prefix + '[next](/next) ~~old~~\n\n' +
      'head | state\n--- | ---\ncell | `a\\|b`';

    const { container } = render(
      <ReactMarkdown
        remarkPlugins={[remarkGfm]}
        components={{
          a: ({ node, children, ...props }) => (
            <a
              {...props}
              data-start-offset={node?.position?.start.offset}
              data-end-offset={node?.position?.end.offset}
            >
              {children}
            </a>
          ),
        }}
      >
        {markdown}
      </ReactMarkdown>,
    );

    expect(container.querySelector('p')?.firstChild?.textContent).toBe(prefix);
    const link = screen.getByRole('link', { name: 'next' });
    expect(link).toHaveAttribute('href', '/next');
    expect(link).toHaveAttribute('data-start-offset', String(prefix.length));
    expect(link).toHaveAttribute('data-end-offset', String(prefix.length + '[next](/next)'.length));
    expect(container.querySelector('del')?.textContent).toBe('old');
    expect(container.querySelector('td code')?.textContent).toBe('a|b');
  });
});
