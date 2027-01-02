import { Command, Flags } from '@oclif/core';
import { loadConfig } from 'meme-gtd-config';
import { TaskService } from 'meme-gtd-core';
import { isAiActor, resolveActor } from '../../lib/actor.js';
import { formatNextPage } from '../../lib/pagination.js';

const AI_DEFAULT_LIMIT = 20;

export default class TaskList extends Command {
  static summary = 'List tasks';
  static description =
    'Show task items, optionally filtered by status, label, full-text search, or bookmark state.';
  static usage = [
    '<%= command.id %> [--status <state>] [--label <name>] [--search <query>] [--project <id>] [--bookmarked] [--order <asc|desc>] [--limit <n>] [--offset <n>] [--json]'
  ];
  static examples = [
    '$ mgtd task list',
    '$ mgtd task list --status next',
    '$ mgtd task list --label urgent --order asc',
    '$ mgtd task list --label bug,enhancement',
    '$ mgtd task list --label bug --status open',
    '$ mgtd task list --search "bug" --limit 10',
    '$ mgtd task list --project 3 --limit 20 --offset 20',
    '$ mgtd task list --bookmarked --json'
  ];

  static flags = {
    status: Flags.string({
      char: 's',
      summary: 'Filter by status',
      description: 'Return only tasks with the specified status.',
      options: ['inbox', 'open', 'next', 'waiting', 'scheduled', 'someday', 'done', 'canceled']
    }),
    label: Flags.string({
      char: 'l',
      summary: 'Filter by label name(s)',
      description: 'Filter tasks by label. Supports comma-separated values for OR logic (e.g., bug,enhancement).'
    }),
    search: Flags.string({
      summary: 'Search tasks by title and body',
      description: 'Search tasks by both title and body using free-text partial matching (SQLite FTS5). Supports multi-word queries with implicit AND logic.'
    }),
    'search-title': Flags.string({
      summary: 'Search tasks by title only',
      description: 'Search tasks by title field only using free-text partial matching (SQLite FTS5).'
    }),
    'search-body': Flags.string({
      summary: 'Search tasks by body only',
      description: 'Search tasks by body field only using free-text partial matching (SQLite FTS5).'
    }),
    project: Flags.integer({
      char: 'p',
      summary: 'Filter by project ID',
      description: 'Return only tasks that belong to the project.'
    }),
    limit: Flags.integer({
      char: 'n',
      summary: 'Maximum number of rows',
      description: 'Restrict the number of results to the provided value. Defaults to 20 when MGTD_ACTOR=ai.'
    }),
    offset: Flags.integer({
      summary: 'Number of rows to skip',
      description: 'Skip this many results, to read the next page.',
      min: 0
    }),
    order: Flags.string({
      char: 'o',
      summary: 'Sort direction',
      description: 'Choose whether to display most recently updated tasks first or last.',
      options: ['asc', 'desc'],
      default: 'desc'
    }),
    bookmarked: Flags.boolean({
      summary: 'Show only bookmarked tasks',
      description: 'Filter the list to show only bookmarked tasks.',
      default: false
    }),
    json: Flags.boolean({
      char: 'j',
      summary: 'Return JSON output',
      description: 'Emit the task list as JSON so it can be piped to tools like jq.',
      default: false
    })
  } as const;

  async run(): Promise<void> {
    const { flags } = await this.parse(TaskList);
    const { config } = await loadConfig({ createIfMissing: true });
    const service = new TaskService({ config, actor: resolveActor() });

    // Parse comma-separated labels
    const labels = flags.label
      ? flags.label.split(',').map(l => l.trim()).filter(Boolean)
      : undefined;

    // OFFSET には LIMIT が要る。-1 は上限なし
    const defaultLimit = isAiActor() ? AI_DEFAULT_LIMIT : flags.offset === undefined ? undefined : -1;

    const result = service.list({
      status: flags.status as any,
      labels,
      search: flags.search,
      searchTitle: flags['search-title'],
      searchBody: flags['search-body'],
      projectIds: flags.project === undefined ? undefined : [flags.project],
      limit: flags.limit || defaultLimit,
      offset: flags.offset,
      order: flags.order as 'asc' | 'desc' | undefined,
      isBookmarked: flags.bookmarked ? true : undefined
    });

    if (flags.json) {
      const data = isAiActor() ? result.data.map(({ bodyMd: _bodyMd, ...task }) => task) : result.data;
      this.log(JSON.stringify({ data, total: result.total }, null, 2));
      return;
    }

    if (result.data.length === 0) {
      this.log('No tasks found.');
      return;
    }

    for (const task of result.data) {
      const indicator = task.isBookmarked ? '★' : ' ';
      const statusBadge = `[${task.status}]`;
      const labelsStr = task.labels && task.labels.length > 0 ? `[${task.labels.join(', ')}]` : '';
      this.log(`${indicator} #${task.id}\t${labelsStr}\t${task.title}\t${statusBadge}\t${task.updatedAt}`);
    }
    const nextPage = formatNextPage(result.data.length, result.total, flags.offset);
    if (nextPage) {
      this.log(nextPage);
    }
  }
}
