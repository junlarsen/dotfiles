#!/usr/bin/env zsh

function st {
  case "${1:-}" in
    init)
      shift
      gh stack init "$@"
      ;;
    create)
      shift
      local all=false
      for arg in "$@"; do
        case "$arg" in
          -A|--all) all=true ;;
          *)
            echo "Usage: st create [-A|--all]" >&2
            return 1
            ;;
        esac
      done
      if $all || git diff --cached --quiet; then
        git add -A
      fi
      local saved="$(git rev-parse --git-dir)/ST_CREATE_EDITMSG"
      if [[ -f "$saved" ]]; then
        git commit -e -F "$saved" || return 1
      else
        git commit || return 1
      fi
      local message="$(git log -1 --format=%B)"
      print -r -- "$message" > "$saved"
      git reset --soft HEAD~1
      if ! gh stack add -m "$message"; then
        echo "st create failed, the message is saved in $saved and will be reused next time" >&2
        return 1
      fi
      rm -f "$saved"
      ;;
    restack)
      shift
      gh stack rebase --no-trunk "$@"
      ;;
    continue)
      gh stack rebase --continue
      ;;
    abort)
      gh stack rebase --abort
      ;;
    modify|m)
      shift
      local all=false
      for arg in "$@"; do
        case "$arg" in
          -a|--all) all=true ;;
          *)
            echo "Usage: st modify [-a|--all]" >&2
            return 1
            ;;
        esac
      done
      local stack
      stack="$(gh stack view --json)" || return 1
      local parent="$(jq -r '
        .trunk as $trunk
        | (.branches | map(.isCurrent) | index(true)) as $i
        | [.branches[:$i][] | select(.isMerged | not) | .name] | last // $trunk
      ' <<< "$stack")"
      if [[ "$(git rev-parse "$parent")" == "$(git rev-parse HEAD)" ]]; then
        echo "st modify: this branch has no commits of its own yet, so amending would rewrite $parent's commit. Use st create instead." >&2
        return 1
      fi
      if $all; then
        git add -A
      fi
      git commit --amend --no-edit || return 1
      gh stack rebase --no-trunk --upstack
      ;;
    ss)
      shift
      gh stack submit "$@"
      ;;
    sync)
      shift
      gh stack sync "$@"
      ;;
    *)
      cat >&2 <<'EOF'
Usage: st <command> [args...]

Commands:
  init [-b <base>] [branches...]  Start a stack, adopting any given branches
  create [-A|--all]               Commit staged changes onto a new branch on top of the stack
  modify, m [-a|--all]            Amend the current branch and restack the branches above
  restack [args...]               Rebase the stack branches onto each other
  continue                        Continue a paused restack
  abort                           Abort a paused restack
  ss [args...]                    Push the stack and create or update its PRs
  sync [args...]                  Sync the stack with the remote
EOF
      return 1
      ;;
  esac
}

function _st {
  local -a commands=(
    'init:Start a stack, adopting any given branches'
    'create:Commit staged changes onto a new branch on top of the stack'
    'restack:Rebase the stack branches onto each other'
    'continue:Continue a paused restack'
    'abort:Abort a paused restack'
    'modify:Amend the current branch and restack the branches above'
    'm:Amend the current branch and restack the branches above'
    'ss:Push the stack and create or update its PRs'
    'sync:Sync the stack with the remote'
  )

  if (( CURRENT == 2 )); then
    _describe 'command' commands
    return
  fi

  local -a branches=(${(f)"$(git for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null)"})
  local -a remotes=(${(f)"$(git remote 2>/dev/null)"})

  shift words
  (( CURRENT-- ))

  case "$words[1]" in
    init)
      _arguments \
        '(-b --base)'{-b,--base}"[Trunk branch for the stack]:branch:($branches)" \
        "*:branch:($branches)"
      ;;
    create)
      _arguments '(-A --all)'{-A,--all}'[Stage all changes]'
      ;;
    restack)
      _arguments \
        '(--upstack)--downstack[Only rebase branches from trunk to the current branch]' \
        '(--downstack)--upstack[Only rebase branches from the current branch to the top]' \
        '--committer-date-is-author-date[Set the committer date to the author date]'
      ;;
    modify|m)
      _arguments '(-a --all)'{-a,--all}'[Stage all changes]'
      ;;
    ss)
      _arguments \
        '--auto[Use auto-generated PR titles without prompting]' \
        '--open[Mark new and existing PRs as ready for review]' \
        "--remote[Remote to push to]:remote:($remotes)" \
        '--no-atomic[Disable atomic pushes]'
      ;;
    sync)
      _arguments \
        "--remote[Remote to fetch from and push to]:remote:($remotes)" \
        '--prune[Delete local branches for merged PRs]' \
        '--accept-base-change[Rebase onto a retargeted base even if the old base did not merge]' \
        '--no-atomic[Disable atomic pushes]'
      ;;
  esac
}

compdef _st st
