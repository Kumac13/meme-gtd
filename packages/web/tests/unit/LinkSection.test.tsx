import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { afterEach, expect, it, vi } from 'vitest';
import LinkSection from '../../src/components/LinkSection';
import type { LinkDisplayItem } from '../../src/types/links';

afterEach(() => vi.unstubAllGlobals());

it('changes an incoming issue link relative to the open issue and refreshes after saving', async () => {
  const link: LinkDisplayItem = {
    id: 12,
    sourceIssueId: 8,
    targetIssueId: 5,
    linkType: 'relates',
    direction: 'incoming',
    targetIssue: { id: 8, title: 'Other issue', type: 'task', status: 'inbox' },
    createdAt: '2026-10-01T00:00:00Z',
  };
  const saved = vi.fn();
  const patch = vi.fn()
    .mockResolvedValueOnce(Response.json({ message: 'Could not save' }, { status: 500 }))
    .mockResolvedValueOnce(Response.json(link));
  vi.stubGlobal('fetch', vi.fn((path, options) =>
    options.method === 'PATCH' ? patch(path, options) : Promise.resolve(Response.json([])),
  ));

  render(
    <MemoryRouter>
      <LinkSection
        itemType="task"
        itemId={5}
        onIssueLinksChanged={saved}
        issueLinks={{ links: [link], loading: false, error: false, refresh: vi.fn() }}
      />
    </MemoryRouter>,
  );
  fireEvent.click(screen.getByRole('button', { name: 'More options' }));
  expect(screen.getByRole('button', { name: 'Delete' })).toBeVisible();
  fireEvent.click(screen.getByRole('button', { name: 'Change type' }));
  expect(screen.queryByRole('button', { name: /external url/i })).toBeNull();

  const parent = screen.getByRole('button', { name: 'Parent This issue is a parent of...' });
  fireEvent.click(parent);
  expect(parent).toBeDisabled();
  expect(await screen.findByRole('alert')).toHaveTextContent('Could not save');
  expect(saved).not.toHaveBeenCalled();
  expect(patch).toHaveBeenCalledWith('/api/links/12', expect.objectContaining({
    body: JSON.stringify({ sourceIssueId: 5, targetIssueId: 8, linkType: 'parent' }),
  }));

  fireEvent.click(parent);
  await waitFor(() => expect(saved).toHaveBeenCalledTimes(1));
  expect(screen.queryByRole('alert')).toBeNull();
  expect(parent).not.toBeInTheDocument();

  fireEvent.click(screen.getByRole('button', { name: '+ Add' }));
  expect(screen.getByRole('button', { name: /external url/i })).toBeVisible();
});
