import { Args, Command, Flags } from '@oclif/core';
import { loadConfig } from 'meme-gtd-config';
import { TaskService } from 'meme-gtd-core';
import { resolveActor } from '../../../lib/actor.js';

export default class TaskCommentView extends Command {
  static summary = 'Show one task comment';
  static description =
    'Print the body of a single task comment. Find comment IDs with "task view <taskId> --json" or "task comment <taskId>".';
  static usage = ['<%= command.id %> <commentId> [--json]'];
  static examples = ['$ mgtd task comment view 840', '$ mgtd task comment view 840 --json'];

  static args = {
    commentId: Args.integer({ description: 'Comment ID', required: true })
  } as const;

  static flags = {
    json: Flags.boolean({
      char: 'j',
      summary: 'Return JSON output',
      description: 'Return the comment record as JSON.',
      default: false
    })
  } as const;

  async run(): Promise<void> {
    const { args, flags } = await this.parse(TaskCommentView);
    const { config } = await loadConfig({ createIfMissing: true });
    const service = new TaskService({ config, actor: resolveActor() });

    const comment = service.getComment(args.commentId);

    this.log(flags.json ? JSON.stringify({ comment }, null, 2) : comment.bodyMd);
  }
}
