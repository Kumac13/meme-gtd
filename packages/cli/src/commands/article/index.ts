import { Command, Help } from '@oclif/core';

export default class ArticleRoot extends Command {
  static summary = 'Read saved articles';
  static description =
    'List and read articles.\n\n' +
    'Available subcommands:\n' +
    '  - list: List articles without their bodies\n' +
    '  - view: Show one article with its body';

  static examples = ['$ mgtd article list --search "design"', '$ mgtd article view 2377'];

  async run(): Promise<void> {
    const help = new Help(this.config);
    await help.showHelp(['article']);
  }
}
