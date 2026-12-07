import { createRequire } from 'node:module';
import type { CSSProperties, ReactElement } from 'react';
import { describe, expect, it, vi } from 'vitest';

const require = createRequire(import.meta.url);

interface RenderedToken {
  className: string;
  style: CSSProperties;
}

type Stylesheet = Record<string, CSSProperties>;

// Exercise the patched renderer directly so the test can count theme lookups.
const createElement = require('react-syntax-highlighter/dist/cjs/create-element.js').default as (
  input: {
    node: {
      type: 'element';
      tagName: 'span';
      properties: { className: string[]; style?: CSSProperties };
      children: Array<{ type: 'text'; value: string }>;
    };
    stylesheet: Stylesheet;
    style?: CSSProperties;
    useInlineStyles: boolean;
  },
) => ReactElement<RenderedToken>;

function renderToken(
  stylesheet: Stylesheet,
  className: string[],
  { nodeStyle, rowStyle, useInlineStyles = true }: {
    nodeStyle?: CSSProperties;
    rowStyle?: CSSProperties;
    useInlineStyles?: boolean;
  } = {},
): RenderedToken {
  return createElement({
    node: {
      type: 'element',
      tagName: 'span',
      properties: { className, style: nodeStyle },
      children: [{ type: 'text', value: '<' }],
    },
    stylesheet,
    style: rowStyle,
    useInlineStyles,
  }).props;
}

describe('syntax highlighting token styles', () => {
  it('reuses a theme lookup for the same ordered classes and preserves order-dependent rules', () => {
    const readTagStyle = vi.fn(() => ({ color: 'red' }));
    const theme = {
      get tag() { return readTagStyle(); },
      punctuation: { color: 'gray' },
      'tag.punctuation': { fontStyle: 'italic' } satisfies CSSProperties,
    };
    const punctuationLast = ['token', 'tag', 'punctuation'];
    const tagLast = ['token', 'punctuation', 'tag'];

    const original = renderToken(theme, punctuationLast);
    const repeated = renderToken(theme, punctuationLast);
    expect(repeated.style).toBe(original.style);
    expect(readTagStyle).toHaveBeenCalledTimes(1);
    expect(original).toMatchObject({ className: 'token token', style: { color: 'gray', fontStyle: 'italic' } });
    expect(renderToken(theme, tagLast).style).toEqual({ color: 'red', fontStyle: 'italic' });

    const otherTheme = { tag: { color: 'blue' } };
    expect(renderToken(otherTheme, punctuationLast).style).toEqual({ color: 'blue' });
    expect(renderToken(theme, punctuationLast).style).toEqual({ color: 'gray', fontStyle: 'italic' });
  });

  it('keeps per-element styles and does not put them in the reusable theme result', () => {
    const theme = { tag: { color: 'red' } };
    const classes = ['token', 'tag', 'custom'];
    const styled = renderToken(theme, classes, {
      nodeStyle: { backgroundColor: 'black', color: 'yellow', fontSize: 12 },
      rowStyle: { fontSize: 14 },
    });

    expect(styled).toMatchObject({
      className: 'token token custom',
      style: { backgroundColor: 'black', color: 'red', fontSize: 14 },
    });
    expect(renderToken(theme, classes).style).toEqual({ color: 'red' });
    expect(renderToken(theme, classes, { useInlineStyles: false }).className).toBe('token tag custom');
  });
});
