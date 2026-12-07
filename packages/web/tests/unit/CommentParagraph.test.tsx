import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest';
import { MarkdownRenderer } from '../../src/utils/markdown';

const sampleLine = '次回の会議で資料を確認します。';

describe('Japanese Markdown comment paragraphs', () => {
  beforeEach(() => {
    vi.stubGlobal('CSS', { supports: () => true });
    vi.stubGlobal('matchMedia', () => ({ matches: true }));
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      measureText: (line: string) => ({ width: line.length * 100 }),
    } as CanvasRenderingContext2D);
  });

  afterEach(() => {
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('keeps the whole body in the DOM and provides each group with its exact number of lines', () => {
    const body = Array.from({ length: 800 }, (_, i) => `${sampleLine}${i}`).join('\n');
    const { container } = render(<MarkdownRenderer content={body} commentId={1} />);
    const groups = [...container.querySelectorAll<HTMLElement>('.comment-paragraph-lines')];
    expect(groups).toHaveLength(25);
    expect(groups.every(group => group.style.containIntrinsicBlockSize === 'auto 32lh')).toBe(true);
    expect(container.querySelector('p')?.textContent).toBe(body);
    expect(container.querySelectorAll('br')).toHaveLength(799);
  });

  it('uses the original paragraph markup when opened on a narrow screen', () => {
    vi.stubGlobal('matchMedia', () => ({ matches: false }));
    const body = Array.from({ length: 100 }, () => sampleLine).join('\n');
    const { container } = render(<MarkdownRenderer content={body} commentId={1} />);
    expect(container.querySelector('.comment-paragraph-lines')).toBeNull();
    expect(container.querySelector('p')?.textContent).toBe(body);
  });

  it('retains the ordinary paragraph for wrapped lines, inline Markdown, and non-comment bodies', () => {
    const fittingLines = Array.from({ length: 10 }, () => sampleLine).join('\n');
    const tooWide = [sampleLine.repeat(3), fittingLines].join('\n');
    const rich = [`${sampleLine} **太字**`, fittingLines].join('\n');
    const { container } = render(
      <>
        <MarkdownRenderer content={fittingLines} commentId={1} />
        <MarkdownRenderer content={tooWide} commentId={2} />
        <MarkdownRenderer content={rich} commentId={3} />
        <MarkdownRenderer content={fittingLines} />
      </>,
    );
    const [fitting, ...others] = [...container.querySelectorAll('p')];
    expect(fitting.querySelector<HTMLElement>('.comment-paragraph-lines')?.style.containIntrinsicBlockSize).toBe('auto 10lh');
    expect(others.every(paragraph => !paragraph.querySelector('.comment-paragraph-lines'))).toBe(true);
    expect(screen.getByText('太字').tagName).toBe('STRONG');
  });
});
