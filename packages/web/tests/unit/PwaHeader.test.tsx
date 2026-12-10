import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
import Layout from '../../src/components/Layout';
import MermaidDiagramPage from '../../src/pages/MermaidDiagramPage';

vi.mock('../../src/components/MermaidDiagram', () => ({ MermaidDiagram: () => null }));

function expectUpdateBelow(control: HTMLElement) {
  const notice = screen.getByRole('status');
  const header = control.closest('header');
  expect(header).toHaveClass('app-header');
  expect(header).toContainElement(notice);
  expect(control.compareDocumentPosition(notice) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
}

describe('PWA header update notice', () => {
  it('keeps the main navigation above the notice in one header', () => {
    render(<MemoryRouter initialEntries={['/memos']}><Layout updateAvailable /></MemoryRouter>);
    expectUpdateBelow(screen.getByRole('navigation'));
  });

  it('keeps the diagram return action above the notice in the safe-area header', () => {
    render(<MemoryRouter initialEntries={[{ pathname: '/mermaid', state: { chart: 'flowchart LR; A --> B' } }]}>
      <MermaidDiagramPage updateAvailable />
    </MemoryRouter>);
    expectUpdateBelow(screen.getByRole('button', { name: 'Back to item' }));
  });
});
