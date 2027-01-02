import { Args, Command, Flags } from '@oclif/core';
import { loadConfig } from 'meme-gtd-config';
import { TaskService } from 'meme-gtd-core';
import { resolveActor } from '../../../lib/actor.js';
import { loadBodyFromFile } from '../../../lib/io.js';

export default class TaskCommentSet extends Command {
  static summary = 'Create or overwrite the comment that has a given title';
  static description =
    'Keep one comment per title on a task. The comment whose first line is "# <title>" and that you created is overwritten; ' +
    'if there is none, a new comment is created. Comments created by the other actor (human or AI) are never touched.';
  static usage = ['<%= command.id %> <taskId> --title <text> --body-file <path> [--json]'];
  static examples = [
    '$ mgtd task comment set 12 --title "Status" --body-file status.md',
    '$ echo "Next: write tests" | mgtd task comment set 12 --title "Status" --body-file -'
  ];

  static args = {
    taskId: Args.integer({ description: 'Task ID', required: true })
  } as const;

  static flags = {
    title: Flags.string({
      char: 't',
      summary: 'Comment title',
      description: 'Single-line title. Stored as the first line of the comment in the form "# <title>".',
      required: true
    }),
    'body-file': Flags.string({
      char: 'f',
      summary: 'Load comment body from file/stdin',
      description: 'Use "-" to read from stdin, or pass a path to a Markdown file.',
      required: true
    }),
    json: Flags.boolean({
      char: 'j',
      summary: 'Return JSON output',
      description: 'Return the comment and the result (created, updated, or unchanged) as JSON.',
      default: false
    })
  } as const;

  async run(): Promise<void> {
    const { args, flags } = await this.parse(TaskCommentSet);
    const title = flags.title.trim();
    if (!title || /[\r\n]/.test(title)) {
      this.error('Comment title must be a single non-empty line.', { exit: 2 });
    }
    const body = await loadBodyFromFile(flags['body-file']);
    if (!body.trim()) {
      this.error('Comment body cannot be empty.', { exit: 2 });
    }

    const { config } = await loadConfig({ createIfMissing: true });
    const service = new TaskService({ config, actor: resolveActor() });
    const { comment, result } = service.setComment(args.taskId, title, body);

    if (flags.json) {
      this.log(JSON.stringify({ comment, result }, null, 2));
      return;
    }

    const verb = { created: 'Created', updated: 'Updated', unchanged: 'Unchanged' }[result];
    this.log(`${verb} comment #${comment.id} on task #${args.taskId}`);
  }
}
