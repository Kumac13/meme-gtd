# fish completion for mgtd
# 保存先例: ~/.config/fish/completions/mgtd.fish

set -l mgtd_root_commands init memo task article link completion

complete -c mgtd -f

# Root commands
complete -c mgtd -n '__fish_use_subcommand' -a 'init' -d 'Bootstrap local mgtd storage'
complete -c mgtd -n '__fish_use_subcommand' -a 'memo' -d 'Captured memo workspace'
complete -c mgtd -n '__fish_use_subcommand' -a 'task' -d 'Actionable tasks'
complete -c mgtd -n '__fish_use_subcommand' -a 'article' -d 'Saved articles'
complete -c mgtd -n '__fish_use_subcommand' -a 'link' -d 'Links between issues and URLs'
complete -c mgtd -n '__fish_use_subcommand' -a 'completion' -d 'Generate shell completion scripts'

# completion command
complete -c mgtd -n '__fish_seen_subcommand_from completion' -l shell -d 'Target shell' -a 'bash zsh fish'
complete -c mgtd -n '__fish_seen_subcommand_from completion' -l target -d 'Write output to file' -r
complete -c mgtd -n '__fish_seen_subcommand_from completion' -l print-path -d 'Print default script path'
complete -c mgtd -n '__fish_seen_subcommand_from completion' -s h -l help -d 'Show help'

# init flags
complete -c mgtd -n '__fish_seen_subcommand_from init' -l db -d 'SQLite database file path'
complete -c mgtd -n '__fish_seen_subcommand_from init' -l force -d 'Overwrite existing database'
complete -c mgtd -n '__fish_seen_subcommand_from init' -l dry-run -d 'Preview actions only'
complete -c mgtd -n '__fish_seen_subcommand_from init' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from init' -s h -l help -d 'Show help'

# memo subcommands
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'comment' -d 'Inspect memo comments'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'create' -d 'Capture a new memo'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'delete' -d 'Soft-delete a memo'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'edit' -d 'Update memo content or metadata'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'label' -d 'List or modify memo labels'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'list' -d 'List captured memos'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'promote' -d 'Promote a memo to a task'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -a 'view' -d 'Show memo details'

# memo list flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -l label -d 'Filter by label name'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -l search -d 'Full text search query'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -l limit -d 'Limit number of results'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -l offset -d 'Number of rows to skip'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -l order -d 'Sort direction (asc|desc)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from list' -s h -l help -d 'Show help'

# memo create flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from create' -l body -d 'Inline memo body text'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from create' -l body-file -d 'Load memo body from file or stdin (-)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from create' -l label -d 'Apply label(s)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from create' -l project -d 'Associate project IDs'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from create' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from create' -s h -l help -d 'Show help'

# memo delete flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from delete' -s y -l yes -d 'Skip confirmation prompt'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from delete' -s h -l help -d 'Show help'

# memo edit flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l body -d 'Inline replacement memo body'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l body-file -d 'Load memo body from file or stdin (-)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l add-label -d 'Add label(s)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l remove-label -d 'Remove label(s)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l set-label -d 'Replace labels with provided list'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l project -d 'Set project IDs'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from edit' -s h -l help -d 'Show help'

# memo promote flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -l title -d 'Task title'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -l body -d 'Override task body inline'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -l body-file -d 'Load task body from file or stdin (-)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -l label -d 'Apply label(s) to the new task'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -l status -d 'Initial task status'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from promote' -s h -l help -d 'Show help'

# memo view flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from view' -s c -l comments -d 'Include memo comments'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from view' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from view' -s h -l help -d 'Show help'

# memo comment subcommands
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and not __fish_use_subcommand' -a 'add' -d 'Add a new memo comment'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and not __fish_use_subcommand' -a 'edit' -d 'Edit an existing memo comment'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and not __fish_use_subcommand' -a 'delete' -d 'Delete an existing memo comment'

# memo comment flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -l body -d 'Inline comment body'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -l body-file -d 'Load comment body from file or stdin (-)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -s h -l help -d 'Show help'

complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -l body -d 'Inline replacement comment body'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -l body-file -d 'Load comment body from file or stdin (-)'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -s h -l help -d 'Show help'

complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from delete' -s y -l yes -d 'Skip confirmation prompt'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from delete' -s h -l help -d 'Show help'

# memo label flags
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from add' -l label -d 'Label value'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from add' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from add' -s h -l help -d 'Show help'

complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from remove' -l label -d 'Label value'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from remove' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from remove' -s h -l help -d 'Show help'

complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from set' -l label -d 'Label value'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from set' -l json -d 'Return JSON output'
complete -c mgtd -n '__fish_seen_subcommand_from memo; and __fish_seen_subcommand_from label; and __fish_seen_subcommand_from set' -s h -l help -d 'Show help'

# default memo help
complete -c mgtd -n '__fish_seen_subcommand_from memo; and not __fish_use_subcommand' -s h -l help -d 'Show help'

# task subcommands
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'list' -d 'List tasks'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'view' -d 'Show task details'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'create' -d 'Create a new task'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'edit' -d 'Update task content or metadata'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'close' -d 'Mark task as done'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'cancel' -d 'Mark task as canceled'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'reopen' -d 'Reopen a closed or canceled task'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'comment' -d 'Inspect task comments'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'delete' -d 'Soft-delete a task'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'bookmark' -d 'Bookmark a task'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'unbookmark' -d 'Remove a task bookmark'
complete -c mgtd -n '__fish_seen_subcommand_from task; and not __fish_seen_subcommand_from list view create edit close cancel reopen comment delete bookmark unbookmark demote' -a 'demote' -d 'Copy a task to a memo'
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l status
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l label
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l search
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l search-title
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l search-body
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l project
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l limit
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l offset
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l order
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l bookmarked
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from list' -l json
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from view' -l comments
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from view' -l json

# article subcommands
complete -c mgtd -n '__fish_seen_subcommand_from article; and not __fish_seen_subcommand_from list view' -a 'list' -d 'List articles'
complete -c mgtd -n '__fish_seen_subcommand_from article; and not __fish_seen_subcommand_from list view' -a 'view' -d 'Show article details'
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from list' -l search
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from list' -l label
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from list' -l project
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from list' -l limit
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from list' -l offset
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from list' -l json
complete -c mgtd -n '__fish_seen_subcommand_from article; and __fish_seen_subcommand_from view' -l json

# link subcommands
complete -c mgtd -n '__fish_seen_subcommand_from link; and not __fish_seen_subcommand_from add list remove' -a 'add' -d 'Link an issue to another issue or to a URL'
complete -c mgtd -n '__fish_seen_subcommand_from link; and not __fish_seen_subcommand_from add list remove' -a 'list' -d 'List links or attached URLs'
complete -c mgtd -n '__fish_seen_subcommand_from link; and not __fish_seen_subcommand_from add list remove' -a 'remove' -d 'Delete a link'
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from add' -l type
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from add' -l source
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from add' -l target
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from add' -l url
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from add' -l title
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from add' -l json
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from list' -l type
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from list' -l urls
complete -c mgtd -n '__fish_seen_subcommand_from link; and __fish_seen_subcommand_from list' -l json

# task comment subcommands
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and not __fish_seen_subcommand_from add edit delete view set' -a 'add' -d 'Add a new task comment'
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and not __fish_seen_subcommand_from add edit delete view set' -a 'edit' -d 'Edit an existing task comment'
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and not __fish_seen_subcommand_from add edit delete view set' -a 'delete' -d 'Delete a task comment'
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and not __fish_seen_subcommand_from add edit delete view set' -a 'view' -d 'Show one task comment'
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and not __fish_seen_subcommand_from add edit delete view set' -a 'set' -d 'Create or overwrite the comment with a title'
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -l body
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -l body-file
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from add' -l json
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -l body
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -l body-file
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from edit' -l json
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from delete' -l yes
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from view' -l json
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from set' -l title
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from set' -l body-file
complete -c mgtd -n '__fish_seen_subcommand_from task; and __fish_seen_subcommand_from comment; and __fish_seen_subcommand_from set' -l json
