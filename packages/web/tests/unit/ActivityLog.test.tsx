import { act, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ActivityLogService } from '../../src/api/services/ActivityLogService';
import ActivityLogPage from '../../src/pages/ActivityLog';
import type { ActivityLogEntry } from '../../src/utils/activityLogHelpers';

vi.mock('../../src/components/ActivityCard', () => ({
  ActivityList: ({ activities }: { activities: ActivityLogEntry[] }) => (
    <output aria-label="Activity IDs">{activities.map(activity => activity.id).join(',')}</output>
  ),
}));

const now = '2026-12-02T12:00:00.000Z';

function entry(id: number, occurredAt: string, eventType: ActivityLogEntry['eventType'] = 'task.created'): ActivityLogEntry {
  return { id, occurredAt, eventType, sourceType: 'api', payload: {}, issueId: id, projectId: null, labelId: null };
}

function cancellable(promise: Promise<ActivityLogEntry[]>) {
  return Object.assign(promise, { cancel: vi.fn() }) as ReturnType<typeof ActivityLogService.listActivityLog>;
}

describe('Activity period filtering', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(now));
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it('loads all pages in chronological order before applying category filters', async () => {
    const pageOne = Array.from({ length: 1000 }, (_, i) => entry(i + 1, '2026-12-02T11:59:00.000Z'));
    const newest = entry(1001, now, 'memo.created');
    const list = vi.spyOn(ActivityLogService, 'listActivityLog')
      .mockReturnValueOnce(cancellable(Promise.resolve(pageOne)))
      .mockReturnValueOnce(cancellable(Promise.resolve([newest])));

    await act(async () => render(<ActivityLogPage />));

    expect(list.mock.calls.map(call => call.slice(5))).toEqual([
      ['2026-12-01T12:00:00.000Z', now, 1000, 0, 'asc'],
      ['2026-12-01T12:00:00.000Z', now, 1000, 1000, 'asc'],
    ]);
    expect(screen.getByText('1001 activities')).toBeVisible();
    expect(screen.getByLabelText('Activity IDs')).toHaveTextContent(
      [...pageOne, newest].map(activity => activity.id).join(','),
    );

    fireEvent.click(screen.getByRole('button', { name: 'Memos' }));
    expect(screen.getByText('1 activity')).toBeVisible();
    expect(screen.getByLabelText('Activity IDs')).toHaveTextContent(/^1001$/);
    expect(list).toHaveBeenCalledTimes(2);
  });

  it('advances both ends of the last 24 hours while the page stays open', async () => {
    const expiring = entry(1, '2026-12-01T12:00:30.000Z');
    const arriving = entry(2, '2026-12-02T12:00:30.000Z');
    const list = vi.spyOn(ActivityLogService, 'listActivityLog').mockImplementation(
      (_issue, _project, _label, _event, _source, from, to) => cancellable(Promise.resolve(
        [expiring, arriving].filter(activity => activity.occurredAt >= from! && activity.occurredAt <= to!),
      )),
    );

    await act(async () => render(<ActivityLogPage />));
    expect(screen.getByLabelText('Activity IDs')).toHaveTextContent(/^1$/);

    await act(() => vi.advanceTimersByTimeAsync(60_000));
    expect(list.mock.lastCall?.slice(5, 7)).toEqual(['2026-12-01T12:01:00.000Z', '2026-12-02T12:01:00.000Z']);
    expect(screen.getByLabelText('Activity IDs')).toHaveTextContent(/^2$/);
  });

  it('discards an old response after the date range changes', async () => {
    let resolveOld!: (rows: ActivityLogEntry[]) => void;
    const oldRequest = cancellable(new Promise(resolve => { resolveOld = resolve; }));
    const list = vi.spyOn(ActivityLogService, 'listActivityLog')
      .mockReturnValueOnce(oldRequest)
      .mockReturnValueOnce(cancellable(Promise.resolve([entry(2, now)])));

    render(<ActivityLogPage />);
    await act(async () => {
      fireEvent.change(screen.getByRole('combobox'), { target: { value: '7d' } });
    });
    expect(oldRequest.cancel).toHaveBeenCalledOnce();
    expect(list.mock.lastCall?.[5]).toBe('2026-11-25T12:00:00.000Z');

    await act(async () => resolveOld([entry(1, now)]));
    expect(screen.getByLabelText('Activity IDs')).toHaveTextContent(/^2$/);
  });

  it('includes the full local start and end dates of a custom period', async () => {
    const list = vi.spyOn(ActivityLogService, 'listActivityLog')
      .mockImplementation(() => cancellable(Promise.resolve([])));

    const { container } = render(<ActivityLogPage />);
    await act(async () => {
      fireEvent.change(screen.getByRole('combobox'), { target: { value: 'custom' } });
    });
    const [start, end] = container.querySelectorAll('input[type="date"]');
    await act(async () => {
      fireEvent.change(start, { target: { value: '2026-11-25' } });
      fireEvent.change(end, { target: { value: '2026-11-26' } });
    });

    expect(list.mock.lastCall?.slice(5, 7)).toEqual([
      new Date(2026, 10, 25, 0, 0, 0, 0).toISOString(),
      new Date(2026, 10, 26, 23, 59, 59, 999).toISOString(),
    ]);
  });
});
