// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { diagramSize, saveMermaidDiagram } from '../../src/utils/mermaidExport';

function makeSvg() {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '-10.5 4 234.75 56.25');
  svg.setAttribute('width', '100%');
  svg.style.maxWidth = '80px';
  svg.innerHTML = '<text x="212" y="42">最後のノード</text>';
  return svg;
}

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

describe('Mermaid diagram export', () => {
  it('uses the original viewBox dimensions', () => {
    expect(diagramSize(makeSvg())).toEqual({ width: 234.75, height: 56.25 });
  });

  it('saves the full SVG and preserves the rendered element', async () => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
    const createObjectURL = vi.fn((_blob: Blob) => 'blob:diagram');
    const revokeObjectURL = vi.fn();
    vi.stubGlobal('URL', class extends URL {
      static createObjectURL = createObjectURL;
      static revokeObjectURL = revokeObjectURL;
    });
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function (this: HTMLAnchorElement) {
      expect(this.download).toBe('mermaid-diagram.svg');
    });
    const svg = makeSvg();

    await saveMermaidDiagram(svg, 'svg');

    const [[blob]] = createObjectURL.mock.calls;
    const markup = await new Promise<string>((resolve) => {
      const reader = new FileReader();
      reader.onload = () => resolve(String(reader.result));
      reader.readAsText(blob);
    });
    expect(blob.type).toBe('image/svg+xml');
    expect(markup).toContain('viewBox="-10.5 4 234.75 56.25"');
    const exported = new DOMParser().parseFromString(markup, 'image/svg+xml').documentElement;
    expect(exported.getAttribute('width')).toBe('234.75');
    expect(exported.getAttribute('height')).toBe('56.25');
    expect(markup).toContain('最後のノード');
    expect(markup).not.toContain('max-width');
    expect(svg.getAttribute('width')).toBe('100%');
    expect(svg.style.maxWidth).toBe('80px');
    expect(click).toHaveBeenCalledOnce();
    vi.runAllTimers();
    expect(revokeObjectURL).toHaveBeenCalledWith('blob:diagram');
  });
});
