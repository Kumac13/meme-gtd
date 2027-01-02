import { Command, Flags } from '@oclif/core';
import { loadConfig } from 'meme-gtd-config';
import { ArticleService } from 'meme-gtd-core';
import { formatNextPage } from '../../lib/pagination.js';

export default class ArticleList extends Command {
  static summary = 'List articles';
  static description =
    'Show one article per line, newest first. Bodies are never included; read one with "article view <id>".';
  static usage = [
    '<%= command.id %> [--search <query>] [--label <name>] [--project <id>] [--limit <n>] [--offset <n>] [--json]'
  ];
  static examples = [
    '$ mgtd article list',
    '$ mgtd article list --search "architecture" --label design',
    '$ mgtd article list --project 3 --limit 50 --offset 50 --json'
  ];

  static flags = {
    search: Flags.string({
      summary: 'Search articles by title and body',
      description: 'Return only articles whose title or body contains the text.'
    }),
    label: Flags.string({
      char: 'l',
      summary: 'Filter by label name(s)',
      description: 'Filter articles by label. Supports comma-separated values for OR logic (e.g., design,reference).'
    }),
    project: Flags.integer({
      char: 'p',
      summary: 'Filter by project ID',
      description: 'Return only articles that belong to the project.'
    }),
    limit: Flags.integer({
      char: 'n',
      summary: 'Maximum number of rows',
      description: 'Restrict the number of results to the provided value.',
      default: 20,
      min: 1
    }),
    offset: Flags.integer({
      summary: 'Number of rows to skip',
      description: 'Skip this many results, to read the next page.',
      default: 0,
      min: 0
    }),
    json: Flags.boolean({
      char: 'j',
      summary: 'Return JSON output',
      description: 'Emit the article list, without bodies, as JSON.',
      default: false
    })
  } as const;

  async run(): Promise<void> {
    const { flags } = await this.parse(ArticleList);
    const { config } = await loadConfig({ createIfMissing: true });
    const service = new ArticleService({ config });

    const { data, total } = service.list({
      search: flags.search,
      labels: flags.label?.split(',').map((label) => label.trim()).filter(Boolean),
      projectIds: flags.project === undefined ? undefined : [flags.project],
      limit: flags.limit,
      offset: flags.offset
    });

    if (flags.json) {
      const articles = data.map(({ bodyMd: _bodyMd, ...article }) => article);
      this.log(JSON.stringify({ data: articles, total }, null, 2));
      return;
    }

    if (data.length === 0) {
      this.log('No articles found.');
      return;
    }

    for (const article of data) {
      const title = article.title.replace(/\s+/g, ' ').trim();
      this.log(`#${article.id}  [${article.origin}]  ${article.updatedAt.slice(0, 10)}  ${title}`);
    }
    const nextPage = formatNextPage(data.length, total, flags.offset);
    if (nextPage) {
      this.log(nextPage);
    }
  }
}
