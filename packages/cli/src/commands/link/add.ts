import { Command, Flags } from '@oclif/core';
import { loadConfig } from 'meme-gtd-config';
import { LinkService, UrlLinkService } from 'meme-gtd-core';
import { refuseMemoLinkForAi } from '../../lib/memo-guard.js';

const isWebUrl = (value: string): boolean =>
  URL.canParse(value) && ['http:', 'https:'].includes(new URL(value).protocol);

export default class LinkAdd extends Command {
  static summary = 'Link an issue to another issue or to a URL';
  static description =
    'Create a relationship between two issues (tasks or memos). Supports parent, child, relates, and derived_from link types. ' +
    'With --url, attach an external URL to the source issue instead; a URL that is already attached is not added again.';
  static usage = [
    '<%= command.id %> --type <type> --source <id> --target <id> [--json]',
    '<%= command.id %> --source <id> --url <url> [--title <text>] [--json]'
  ];
  static examples = [
    '$ mgtd link add --type parent --source 5 --target 10',
    '$ mgtd link add -t child -s 10 -T 5',
    '$ mgtd link add --type relates --source 3 --target 8',
    '$ mgtd link add --type derived_from --source 15 --target 2 --json',
    '$ mgtd link add --source 5 --url https://github.com/owner/repo/pull/40 --title "PR 40"'
  ];

  static flags = {
    type: Flags.string({
      char: 't',
      summary: 'Link type',
      description: 'Type of relationship: parent, child, relates, derived_from. Required with --target.',
      dependsOn: ['target'],
      options: ['parent', 'child', 'relates', 'derived_from']
    }),
    source: Flags.integer({
      char: 's',
      summary: 'Source issue ID',
      description: 'ID of the source issue (task or memo)',
      required: true
    }),
    target: Flags.integer({
      char: 'T',
      summary: 'Target issue ID',
      description: 'ID of the target issue (task or memo)',
      exactlyOne: ['target', 'url'],
      dependsOn: ['type']
    }),
    url: Flags.string({
      summary: 'URL to attach',
      description: 'http or https URL to attach to the source issue, instead of --target.',
      exactlyOne: ['target', 'url']
    }),
    title: Flags.string({
      summary: 'URL title',
      description: 'Display title of the URL.',
      dependsOn: ['url']
    }),
    json: Flags.boolean({
      char: 'j',
      summary: 'Return JSON output',
      description: 'Emit the created link as JSON object',
      default: false
    })
  } as const;

  async run(): Promise<void> {
    const { flags } = await this.parse(LinkAdd);
    if (flags.url !== undefined && !isWebUrl(flags.url)) {
      this.error(`Invalid URL: ${flags.url}. Use an http or https URL.`, { exit: 2 });
    }
    const { config } = await loadConfig({ createIfMissing: true });
    const { source, target, url } = flags;
    refuseMemoLinkForAi(config, target === undefined ? [source] : [source, target]);

    if (url !== undefined) {
      this.addUrl(new UrlLinkService({ config }), source, url, flags.title, flags.json);
      return;
    }

    const service = new LinkService({ config });

    try {
      const link = service.create(
        source,
        target!,
        flags.type as 'parent' | 'child' | 'relates' | 'derived_from'
      );

      if (flags.json) {
        this.log(JSON.stringify(link, null, 2));
        return;
      }

      this.log(
        `Link created: #${link.id} (${link.sourceIssueId} --${link.linkType}--> ${link.targetIssueId})`
      );
    } catch (error) {
      if (error instanceof Error) {
        this.error(error.message, { exit: 1 });
      }
      throw error;
    }
  }

  private addUrl(service: UrlLinkService, issueId: number, url: string, title: string | undefined, json: boolean): void {
    const { urlLink, created } = service.createIfAbsent(issueId, url, title);

    if (json) {
      this.log(JSON.stringify({ urlLink, created }, null, 2));
      return;
    }

    this.log(
      created
        ? `URL linked: #${urlLink.id} (${issueId} -> ${urlLink.url})`
        : `Already linked: #${urlLink.id} (${issueId} -> ${urlLink.url})`
    );
  }
}
