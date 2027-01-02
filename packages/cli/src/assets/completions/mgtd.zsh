#compdef mgtd

_mgtd_commands() {
  local -a subcommands
  subcommands=(
    'init:Bootstrap local mgtd storage'
    'memo:Captured memo workspace'
    'task:Actionable tasks'
    'article:Saved articles'
    'link:Links between issues and URLs'
    'completion:Generate shell completion scripts'
  )
  _describe 'mgtd command' subcommands "$@"
}

_mgtd_init() {
  _arguments \
    '--db[SQLite database file path]:path:_files' \
    '--force[Overwrite existing database]' \
    '--dry-run[Preview actions without writing files]' \
    '--json[Return JSON output]' \
    '(-h --help)'{-h,--help}'[Show help]'
}

_mgtd_completion() {
  _arguments \
    '--shell[Target shell (bash|zsh|fish)]: :(bash zsh fish)' \
    '--target[Write output to file]:file:_files' \
    '--print-path[Print default script path]' \
    '(-h --help)'{-h,--help}'[Show help]'
}

_mgtd_memo() {
  local -a memo_sub
  memo_sub=(
    'comment:Inspect memo comments'
    'create:Capture a new memo'
    'delete:Soft-delete a memo'
    'edit:Update memo content or metadata'
    'label:List or modify memo labels'
    'list:List captured memos'
    'promote:Promote a memo to a task'
    'view:Show memo details'
  )

  if (( CURRENT == 2 )); then
    _describe 'memo subcommand' memo_sub
    return
  fi

  case "${words[2]}" in
    comment)
      _mgtd_memo_comment
      ;;
    create)
      _arguments \
        '--body[Inline memo body text]' \
        '--body-file[Load memo body from file or stdin (-)]:path:_files' \
        '*--label[Apply label(s)]:label:' \
        '*--project[Associate project IDs]:project id:' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    delete)
      _arguments \
        '(-y --yes)'{-y,--yes}'[Skip confirmation prompt]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    edit)
      _arguments \
        '--body[Inline replacement memo body]' \
        '--body-file[Load memo body from file or stdin (-)]:path:_files' \
        '*--add-label[Add label(s)]:label:' \
        '*--remove-label[Remove label(s)]:label:' \
        '*--set-label[Replace labels with provided list]:label:' \
        '*--project[Set project IDs]:project id:' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    label)
      _mgtd_memo_label
      ;;
    list)
      _arguments \
        '--label[Filter by label name]:label:' \
        '--search[Full text search query]' \
        '--limit[Limit number of results]:count:' \
        '--offset[Number of rows to skip]:count:' \
        '--order[Sort direction]: :(asc desc)' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    promote)
      _arguments \
        '--title[Task title]' \
        '--body[Override task body inline]' \
        '--body-file[Load task body from file or stdin (-)]:path:_files' \
        '*--label[Apply label(s) to the new task]:label:' \
        '--status[Initial task status]' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    view)
      _arguments \
        '(-c --comments)'{-c,--comments}'[Include memo comments]' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    *)
      _message 'unknown memo subcommand'
      ;;
  esac
}

_mgtd_memo_comment() {
  if (( CURRENT == 3 )); then
    local -a comment_sub
    comment_sub=(
      'add:Add a new memo comment'
      'edit:Edit an existing memo comment'
      'delete:Delete an existing memo comment'
    )
    _describe 'memo comment subcommand' comment_sub
    return
  fi

  case "${words[3]}" in
    add|edit)
      _arguments \
        '--body[Inline comment body]' \
        '--body-file[Load comment body from file or stdin (-)]:path:_files' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    delete)
      _arguments \
        '(-y --yes)'{-y,--yes}'[Skip confirmation prompt]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    *)
      _arguments \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
  esac
}

_mgtd_memo_label() {
  if (( CURRENT == 3 )); then
    local -a label_sub
    label_sub=(
      'add:Add labels to a memo'
      'remove:Remove labels from a memo'
      'set:Replace memo labels'
    )
    _describe 'memo label subcommand' label_sub
    return
  fi

  case "${words[3]}" in
    add|remove|set)
      _arguments \
        '*--label[Label value]:label:' \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
    *)
      _arguments \
        '--json[Return JSON output]' \
        '(-h --help)'{-h,--help}'[Show help]'
      ;;
  esac
}

_mgtd_task() {
  local -a task_sub
  task_sub=(
    'list:List tasks'
    'view:Show task details'
    'create:Create a new task'
    'edit:Update task content or metadata'
    'close:Mark task as done'
    'cancel:Mark task as canceled'
    'reopen:Reopen a closed or canceled task'
    'comment:Inspect task comments'
    'delete:Soft-delete a task'
    'bookmark:Bookmark a task'
    'unbookmark:Remove a task bookmark'
    'demote:Copy a task to a memo'
  )

  if (( CURRENT == 2 )); then
    _describe 'task subcommand' task_sub
    return
  fi

  case "${words[2]}" in
    list)
      _arguments '--status' '--label' '--search' '--search-title' '--search-body' '--project' '--limit' '--offset' '--order' '--bookmarked' '--json' '(-h --help)'{-h,--help}
      ;;
    view)
      _arguments '--comments' '--json' '(-h --help)'{-h,--help}
      ;;
    comment)
      _mgtd_task_comment
      ;;
  esac
}

_mgtd_article() {
  local -a article_sub
  article_sub=(
    'list:List articles'
    'view:Show article details'
  )

  if (( CURRENT == 2 )); then
    _describe 'article subcommand' article_sub
    return
  fi

  case "${words[2]}" in
    list)
      _arguments '--search' '--label' '--project' '--limit' '--offset' '--json' '(-h --help)'{-h,--help}
      ;;
    view)
      _arguments '--json' '(-h --help)'{-h,--help}
      ;;
  esac
}

_mgtd_link() {
  local -a link_sub
  link_sub=(
    'add:Link an issue to another issue or to a URL'
    'list:List links or attached URLs'
    'remove:Delete a link'
  )

  if (( CURRENT == 2 )); then
    _describe 'link subcommand' link_sub
    return
  fi

  case "${words[2]}" in
    add)
      _arguments '--type' '--source' '--target' '--url' '--title' '--json' '(-h --help)'{-h,--help}
      ;;
    list)
      _arguments '--type' '--urls' '--json' '(-h --help)'{-h,--help}
      ;;
  esac
}

_mgtd_task_comment() {
  local -a comment_sub
  comment_sub=(
    'add:Add a new task comment'
    'edit:Edit an existing task comment'
    'delete:Delete a task comment'
    'view:Show one task comment'
    'set:Create or overwrite the comment with a title'
  )

  if (( CURRENT == 3 )); then
    _describe 'task comment subcommand' comment_sub
    return
  fi

  case "${words[3]}" in
    add)
      _arguments '--body' '--body-file' '--json' '(-h --help)'{-h,--help}
      ;;
    edit)
      _arguments '--body' '--body-file' '--json' '(-h --help)'{-h,--help}
      ;;
    delete)
      _arguments '--yes' '(-h --help)'{-h,--help}
      ;;
    view)
      _arguments '--json' '(-h --help)'{-h,--help}
      ;;
    set)
      _arguments '--title' '--body-file' '--json' '(-h --help)'{-h,--help}
      ;;
  esac
}

_mgtd() {
  if (( CURRENT == 1 )); then
    _mgtd_commands
    return
  fi

  case "${words[1]}" in
    init)
      _mgtd_init
      ;;
    memo)
      _mgtd_memo
      ;;
    task)
      _mgtd_task
      ;;
    article)
      _mgtd_article
      ;;
    link)
      _mgtd_link
      ;;
    completion)
      _mgtd_completion
      ;;
    *)
      _message 'unknown mgtd command'
      ;;
  esac
}

_mgtd "$@"
