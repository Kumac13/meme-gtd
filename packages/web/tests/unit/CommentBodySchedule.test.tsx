import { act, fireEvent, render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { afterEach, describe, expect, it, vi } from 'vitest';
import CommentSection from '../../src/components/CommentSection';

const date = '2026-12-07T10:00:00.000Z';
const comments = Array.from({ length: 30 }, (_, index) => ({
  id: index + 1, issueId: 42, createdAt: date, updatedAt: date,
  bodyMd: index === 0
    ? '- [Referenced link][ref]\n- Second item\n\n[ref]: /tasks/42'
    : `**Comment ${index + 1}**\n\nFull source`,
}));

function renderThread(hash = '') {
  return render(
    <MemoryRouter initialEntries={[`/tasks/42${hash}`]}>
      <CommentSection
        comments={comments}
        loading={false}
        issueType="task"
        onAddComment={vi.fn()}
        onUpdateComment={vi.fn()}
        onDeleteComment={vi.fn()}
      />
    </MemoryRouter>,
  );
}

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

describe('comment body scheduling', () => {
  it('commits a complete Markdown comment first and then renders the full thread', () => {
    vi.useFakeTimers();
    const frames: FrameRequestCallback[] = [];
    vi.stubGlobal('requestAnimationFrame', (callback: FrameRequestCallback) => frames.push(callback));
    vi.stubGlobal('cancelAnimationFrame', vi.fn());
    renderThread();

    expect(screen.getByRole('list')).toContainElement(screen.getByRole('link', { name: 'Referenced link' }));
    expect(screen.getByRole('link', { name: 'Referenced link' })).toHaveAttribute('href', '/tasks/42');
    expect(screen.queryByText('Comment 30')).not.toBeInTheDocument();
    expect(screen.getAllByRole('button', { name: 'More options' })).toHaveLength(30);

    for (let batch = 0; batch < 4; batch++) {
      act(() => { frames.shift()?.(0); vi.runOnlyPendingTimers(); });
    }
    expect(screen.getByText('Comment 30')).toHaveProperty('tagName', 'STRONG');
    expect(screen.getAllByText('Full source')).toHaveLength(29);
  });

  it('renders a deep-linked body immediately and edits any unfinished row using the complete source', () => {
    vi.stubGlobal('requestAnimationFrame', vi.fn());
    vi.stubGlobal('cancelAnimationFrame', vi.fn());
    renderThread('#comment-15');

    expect(screen.getByText('Comment 15').closest('[tabindex="-1"]')).not.toBeNull();
    expect(screen.getByText('Comment 14')).toBeInTheDocument();
    expect(screen.queryByText('Comment 29')).not.toBeInTheDocument();
    const [, ...later] = screen.getAllByRole('button', { name: 'More options' });
    fireEvent.click(later[27]);
    const editor = later[27].closest('.rounded-lg') as HTMLElement;
    fireEvent.click(within(editor).getByRole('button', { name: 'Edit' }));
    expect(within(editor).getByRole('textbox')).toHaveValue(comments[28].bodyMd);
  });
});
