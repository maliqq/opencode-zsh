# OpenCode shell integration
# Completions live in ~/.oh-my-zsh/custom/completions/_opencode

fpath=("${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/completions" $fpath)

alias oc='opencode'

# Paid model used by the shell helpers unless overridden with -m/--model
# (or OPENCODE_ZSH_MODEL in the environment).
OPENCODE_ZSH_MODEL="${OPENCODE_ZSH_MODEL:-deepseek/deepseek-flash}"

# Model used by `ai -s` / `ai --smart` for harder questions.
OPENCODE_ZSH_SMART_MODEL="${OPENCODE_ZSH_SMART_MODEL:-deepseek/deepseek-v4-pro}"

# Concise agent (~/.config/opencode/agents/ask.md) used by the shell helpers
# unless overridden with --agent (or OPENCODE_ZSH_AGENT).
OPENCODE_ZSH_AGENT="${OPENCODE_ZSH_AGENT:-ask}"

# Per-directory conversation state (session id per working directory).
OPENCODE_ZSH_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/opencode-zsh"

# Prints the default -m flag unless the caller already supplied a model flag.
_opencode_model_flag() {
  local a
  for a in "$@"; do
    [[ "$a" == "-m" || "$a" == "--model" || "$a" == --model=* ]] && return 0
  done
  print -r -- "-m" "$OPENCODE_ZSH_MODEL"
}

# Prints the default --agent flag unless the caller already supplied one.
_opencode_agent_flag() {
  local a
  for a in "$@"; do
    [[ "$a" == "--agent" || "$a" == --agent=* ]] && return 0
  done
  print -r -- "--agent" "$OPENCODE_ZSH_AGENT"
}

# Print this directory's session id. Creates it on first use; "new" rotates it.
_opencode_session_id() {
  local key file
  key=$(printf '%s' "$PWD" | shasum -a 256 | cut -c1-24)
  file="$OPENCODE_ZSH_STATE/$key.id"
  mkdir -p "$OPENCODE_ZSH_STATE"
  if [[ "$1" == "new" || ! -s "$file" ]]; then
    if [[ "$1" == "new" ]]; then
      printf 'ses_zsh_%s_%s%s\n' "$key" "$(date +%s)" "$RANDOM" > "$file"
    else
      printf 'ses_zsh_%s\n' "$key" > "$file"
    fi
  fi
  cat "$file"
}

# Run opencode without inheriting session markers from an outer OpenCode shell.
_opencode_run() {
  env -u OPENCODE -u OPENCODE_SESSION_ID -u OPENCODE_TERMINAL -u AI_AGENT opencode "$@"
}

# ai <prompt...>  — ask in this directory's persistent OpenCode thread.
#   ai -n "..."   — start a fresh thread in this directory.
#   ai -c "..."   — accepted for compatibility (continuing is the default).
#   ai -s "..."   — smart mode: use deepseek/deepseek-v4-pro for this call.
#   cat log | ai "what's wrong?"  — piped content is appended as context.
ai() {
  local fresh=0 smart=0
  local -a rest
  while (( $# )); do
    case "$1" in
      -n|--new) fresh=1; shift ;;
      -c|--continue) shift ;;
      -s|--smart) smart=1; shift ;;
      *) rest+=("$1"); shift ;;
    esac
  done

  local -a model_args agent_args
  if (( smart )); then
    local has_model=0 a
    for a in "${rest[@]}"; do
      [[ "$a" == "-m" || "$a" == "--model" || "$a" == --model=* ]] && has_model=1
    done
    if (( has_model )); then
      model_args=(${(z)$(_opencode_model_flag "${rest[@]}")})
    else
      model_args=(-m "$OPENCODE_ZSH_SMART_MODEL")
    fi
  else
    model_args=(${(z)$(_opencode_model_flag "${rest[@]}")})
  fi
  agent_args=(${(z)$(_opencode_agent_flag "${rest[@]}")})

  local sid
  if (( fresh )); then
    sid="$(_opencode_session_id new)"
  else
    sid="$(_opencode_session_id)"
  fi

  if [[ ! -t 0 ]]; then
    local piped
    piped="$(cat)"
    [[ -n "$piped" ]] && rest+=("$piped")
  fi

  _opencode_run run --session "$sid" "${model_args[@]}" "${agent_args[@]}" "${rest[@]}"
}
# Suppress zsh glob errors for words like "you good?" in unquoted prompts.
alias ai='noglob ai'

# wtf [error text...] — ask OpenCode about the previous shell command.
#   Pipeline captured stderr into it:  ls /nope 2>&1 | wtf
wtf() {
  local last err=""
  last="$(fc -ln -1 2>/dev/null | sed 's/^ *//')"
  if [[ ! -t 0 ]]; then
    err="$(cat)"
    err="${err}${1:+$'\n'$*}"
  else
    err="$*"
  fi
  _opencode_run run ${(z)$(_opencode_model_flag "$@")} ${(z)$(_opencode_agent_flag "$@")} "The previous shell command here in $(pwd) was:
\`\`\`sh
${last}
\`\`\`
${err:+Its output / error was:
\`\`\`
${err}
\`\`\`
}Explain what went wrong and how to fix it. Be concise and give an exact command."
}
alias wtf='noglob wtf'

# msg — draft a commit message from the staged diff (does not commit).
msg() {
  if [[ -z "$(git diff --staged 2>/dev/null)" ]]; then
    print -u2 "msg: nothing staged (run 'git add' first)"
    return 1
  fi
  git diff --staged | _opencode_run run ${(z)$(_opencode_model_flag "$@")} ${(z)$(_opencode_agent_flag "$@")} "Write a concise conventional-commit message (subject line, optional short body) for this staged diff. Output only the commit message, no code fences."
}

# Ctrl+O — open the OpenCode TUI with the current prompt buffer as the initial prompt.
_opencode_widget() {
  local query="$BUFFER"
  BUFFER=""
  CURSOR=0
  zle -I
  if [[ -n "$query" ]]; then
    command opencode --prompt "$query"
  else
    command opencode
  fi
  zle reset-prompt
}
zle -N _opencode_widget
bindkey '^O' _opencode_widget
