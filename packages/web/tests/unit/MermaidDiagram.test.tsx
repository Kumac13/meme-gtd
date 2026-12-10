import { fireEvent, render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { MermaidDiagram } from '../../src/components/MermaidDiagram';

vi.mock('mermaid', () => ({
  default: {
    initialize: vi.fn(),
    render: async (id: string) => ({ svg: `<svg id="${id}" viewBox="0 0 100 40"><text>Diagram</text></svg>` }),
  },
}));

describe('Mermaid dedicated viewer', () => {
  it('opens outside the app tree without replacing it and restores focus on close', async () => {
    const root = document.createElement('div');
    root.id = 'root';
    document.body.append(root);
    const view = render(<main><MermaidDiagram chart="flowchart LR; A --> B" /></main>, { container: root });
    try {
      const originalPage = root.firstElementChild;
      const opener = await screen.findByRole('button', { name: 'Open diagram' });
      const originalUrl = window.location.href;
      fireEvent.click(opener);

      const overlay = screen.getByRole('dialog', { name: 'Mermaid diagram' });
      const close = within(overlay).getByRole('button', { name: 'Close diagram' });
      expect(overlay.parentElement).toBe(document.body);
      expect(root.firstElementChild).toBe(originalPage);
      expect(root.inert).toBe(true);
      expect(close).toHaveFocus();
      expect(window.location.href).toBe(originalUrl);

      fireEvent.keyDown(close, { key: 'Escape' });
      expect(screen.queryByRole('dialog')).toBeNull();
      expect(root.firstElementChild).toBe(originalPage);
      expect(root.inert).toBe(false);
      expect(opener).toHaveFocus();
    } finally {
      view.unmount();
      root.remove();
    }
  });
});
