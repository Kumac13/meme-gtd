import { fireEvent, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ArticlesService, MemosService, TasksService } from '../../src/api';
import IssuePicker from '../../src/components/IssuePicker';

describe('IssuePicker', () => {
  afterEach(() => vi.restoreAllMocks());

  it('puts the exact ID ahead of newer matches before limiting results, and excludes the current issue', async () => {
    const tasks = Array.from({ length: 11 }, (_, index) => ({
      id: 100 + index,
      title: 'Text match 42',
      status: 'next',
      updatedAt: '2025-01-01T12:00:00Z',
    }));
    vi.spyOn(TasksService, 'listTasks').mockResolvedValue({ data: tasks } as never);
    vi.spyOn(MemosService, 'listMemos').mockResolvedValue({ data: [] } as never);
    vi.spyOn(ArticlesService, 'listArticles').mockResolvedValue({
      data: [{ id: 42, title: 'Exact ID', updatedAt: '2020-01-01T12:00:00Z' }],
    } as never);

    const props = { onSelect: vi.fn(), onCancel: vi.fn() };
    const { rerender } = render(<IssuePicker {...props} />);
    fireEvent.change(screen.getByRole('combobox'), { target: { value: '42' } });

    expect(await screen.findByRole('option', { name: /Exact ID/ })).toBeVisible();
    const options = screen.getAllByRole('option');
    expect(options).toHaveLength(10);
    expect(options[0]).toHaveTextContent('#42');
    expect(options[1]).toHaveTextContent('#100');

    rerender(<IssuePicker {...props} excludeId={42} />);
    await screen.findByRole('option', { name: /#109/ });
    expect(screen.queryByRole('option', { name: /Exact ID/ })).toBeNull();
    expect(screen.getAllByRole('option')).toHaveLength(10);
  });
});
