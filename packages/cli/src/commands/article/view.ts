import { Args, Command, Flags } from '@oclif/core';
import { loadConfig } from 'meme-gtd-config';
import { ArticleService } from 'meme-gtd-core';

export default class ArticleView extends Command {
  static summary = 'Show article details';
  static description = 'Display the title, original URL, last update, and full body of an article.';
  static usage = ['<%= command.id %> <articleId> [--json]'];
  static examples = ['$ mgtd article view 2377', '$ mgtd article view 2377 --json'];

  static args = {
    id: Args.integer({ description: 'Article ID', required: true })
  } as const;

  static flags = {
    json: Flags.boolean({
      char: 'j',
      summary: 'Return JSON output',
      description: 'Return the article as JSON.',
      default: false
    })
  } as const;

  async run(): Promise<void> {
    const { args, flags } = await this.parse(ArticleView);
    const { config } = await loadConfig({ createIfMissing: true });
    const service = new ArticleService({ config });

    const article = service.get(args.id);

    if (flags.json) {
      this.log(JSON.stringify({ article }, null, 2));
      return;
    }

    this.log(`Article #${article.id}: ${article.title}`);
    this.log(`URL: ${article.meta.originalUrl ?? '(none)'}`);
    this.log(`Updated: ${article.updatedAt}`);
    this.log('---');
    this.log(article.bodyMd || '(no body)');
  }
}
