import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { expect, it, vi } from 'vitest';
import LinkItem from '../../src/components/LinkItem';
import type { LinkDisplayItem } from '../../src/types/links';

it.each([
  { direction: 'outgoing', label: 'Derived from', arrow: '←', viewedId: 2, linkedId: 1, linkedTitle: 'Original memo', linkedType: 'memo' },
  { direction: 'incoming', label: 'Source of', arrow: '→', viewedId: 1, linkedId: 2, linkedTitle: 'Derived task', linkedType: 'task' },
] as const)('shows a derivation arrow relative to the $label perspective', ({
  direction, label, arrow, viewedId, linkedId, linkedTitle, linkedType,
}) => {
  const link: LinkDisplayItem = {
    id: 8,
    sourceIssueId: viewedId,
    targetIssueId: linkedId,
    direction,
    originIssueId: 1,
    originCommentId: 34,
    linkType: 'derived_from',
    targetIssue: { id: linkedId, title: linkedTitle, type: linkedType, status: null },
    createdAt: '2026-12-02T00:00:00Z',
  };

  render(
    <MemoryRouter>
      <LinkItem itemType={direction === 'outgoing' ? 'task' : 'memo'} link={link} onDelete={vi.fn()} onChangeType={vi.fn()} />
    </MemoryRouter>,
  );

  expect(screen.getByText(`${label} ${arrow}`)).toBeVisible();
  expect(screen.getByLabelText(label)).toBeVisible();
  expect(screen.getByRole('link', { name: 'From comment #34' })).toHaveAttribute('href', '/memos/1#comment-34');
  expect(screen.getByRole('link', { name: `#${linkedId}: ${linkedTitle}` })).toBeVisible();
});
