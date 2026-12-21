# OpenCode × zsh integration

Shell shortcuts for [OpenCode](https://opencode.ai) (`opencode` v2.4.1): a stateful `ai`
assistant, `wtf`/`msg` helpers, a `Ctrl+O` TUI launcher, read-only macOS diagnostics
(`mac-health`, `htop` snapshot) for the shell agent, and zsh completions.

## Install

Requirements: zsh + [Oh My Zsh](https://ohmyz.sh), [OpenCode](https://opencode.ai) v2,
macOS (for `mac-health`; the rest works on any Unix with zsh).

```sh
git clone https://github.com/maliqq/opencode-zsh.git
cd opencode-zsh
./install.sh
source ~/.zshrc
```

The installer copies:

- `opencode.zsh` → `~/.oh-my-zsh/custom/opencode.zsh`
- `agents/ask.md` → `~/.config/opencode/agents/ask.md`
- `bin/mac-health`, `bin/htop` → `~/.local/bin/` (make sure `~/.local/bin` is in `PATH`)
- generates `~/.oh-my-zsh/custom/completions/_opencode`
- appends the completion registration line to `~/.zshrc` (once; backup at `~/.zshrc.bak-opencode`)

Without Oh My Zsh, copy the files manually and add `source /path/to/opencode.zsh` to `~/.zshrc`.

Manual setup notes:
- `~/.config/opencode/opencode.jsonc` — optional global default model, e.g.
  `{ "$schema": "https://opencode.ai/config.json", "model": "deepseek/deepseek-flash" }`
- `~/.local/bin` must precede `/opt/homebrew/bin` in `PATH` so the `htop` shim is picked up
  for non-interactive calls.

---

## Reference

## Files

| File | Purpose |
|---|---|
| `~/.oh-my-zsh/custom/opencode.zsh` | Functions (`ai`, `wtf`, `msg`), `oc` alias, `Ctrl+O` widget, `fpath` entry (auto-sourced by Oh My Zsh) |
| `~/.oh-my-zsh/custom/completions/_opencode` | Zsh completion definitions |
| `~/.config/opencode/opencode.jsonc` | Global default model: `deepseek/deepseek-flash` (paid DeepSeek V4.1 Flash) |
| `~/.config/opencode/agents/ask.md` | Sharp, concise shell assistant agent (`ask`) with read-only diagnostics + file/code Q&A, used by `ai`/`wtf`/`msg` |
| `~/.local/bin/mac-health` | Read-only macOS health/process snapshot used by `ask` and callable directly |
| `~/.local/bin/htop` | `htop` shim: real interactive htop on a TTY, readable process snapshot when non-interactive (for `ask`) |
| `~/.local/state/opencode-zsh/*.id` | One OpenCode session ID per working directory (conversation memory) |
| `~/.zshrc` | One line at the end: `(( $+functions[compdef] )) && compdef _opencode opencode` |
| `~/.zshrc.bak-opencode` | Backup of `.zshrc` before the change |

To apply in an already-open terminal: `source ~/.zshrc`. New tabs pick it up automatically.

---

## `ai` — natural, stateful shell assistant

```zsh
ai 42+44                              # quotes optional for plain words
ai you good?                          # '?' works (glob disabled for ai)
ai check my mac health
ai explain the last git error
```

- **Remembers the conversation per directory.** Each directory gets its own persistent
  OpenCode thread (`~/.local/state/opencode-zsh/<path-hash>.id`), so follow-ups work:
  ```zsh
  ai remember the codeword is zebra-42
  ai what is the codeword?            # -> zebra-42
  ```
  A different directory has a separate thread and does not see the first one.
- **Start a fresh thread** in the current directory:
  ```zsh
  ai -n forget everything; what is the codeword?   # no memory of zebra-42
  ```
- **`ai -c "..."`** is still accepted (continuing is now the default).
- **Smart mode `ai -s "..."`** uses `deepseek/deepseek-v4-pro` for harder questions while
  keeping the same thread/agent (default stays the cheaper paid `deepseek/deepseek-flash`):
  ```zsh
  ai -s "compare these two architectures and recommend one"
  ```
  Override the smart model with `OPENCODE_ZSH_SMART_MODEL`.
- **Quote prompts containing shell metacharacters** — zsh parses these before `ai` sees
  them: `;` `&` `|` `(` `)` `<` `>` `$` backticks:
  ```zsh
  ai "try again; show me the state of my computer"
  ai "why does `ls | wc -l` print that?"
  ```
  (`?` and `*` are handled by `noglob`; `${...}` and `$(...)` still expand inside double quotes.)
- **Pipe context** — stdin is appended to the message:
  ```zsh
  cat /tmp/build.log | ai what are the errors?
  git diff | ai summarize this change
  ```
- **Use the paid model** `deepseek/deepseek-flash` by default; override with `-m <provider/model>`
  or `export OPENCODE_ZSH_MODEL=deepseek/deepseek-v4-pro`.

### Computer-state questions

`ask` is allowed to run only two exact read-only commands: `mac-health` and `htop`.
So these work:

```zsh
ai show me the state of my computer
ai how is my Mac doing?
ai check my Mac health
ai check out the htop and find anomalies
```

- `mac-health` prints clearly labelled sections: macOS version, uptime/load, CPU cores,
  **RAM total** (labelled `RAM total:`), disk, memory free % + swap + pages, battery
  condition/capacity/charge, SMART status, thermal notes, top processes by CPU and by
  memory, process summary (zombies, high-cpu count, total), an **anomalies** section
  (high load, processes ≥25% CPU, low battery, swap >50%, low memory, thermal/power
  warnings, SMART, panics/crashes), and recent app crashes.
- `htop` in a terminal opens the real interactive htop. When `ask` runs `htop`
  (non-interactive, no TTY), `~/.local/bin/htop` prints a readable top-by-CPU,
  top-by-memory, and high-CPU process snapshot instead of TUI escape codes.
- `ask` is instructed to run diagnostics fresh each turn (never reuse old snapshots),
  quote labelled values correctly (no confusing swap with RAM), and report only real
  anomalies in ≤5 lines.

Run them yourself any time:

```zsh
mac-health
htop            # real interactive htop in your terminal
```

**Colored output:** both `mac-health` and the non-interactive `htop` snapshot use ANSI
colors — cyan section headers, bold labels, **red** for ≥40% CPU / critical warnings
(e.g. low battery, unhealthy SMART, memory pressure), **yellow** for ≥25% CPU / warnings.
Color is emitted even when `ask` captures the output, so it renders colored in the shell
transcript. Disable with `NO_COLOR=1 mac-health` or `NO_COLOR=1 htop`.

### Concise mode vs full agent

- `ai` defaults to the **`ask`** agent: sharp, concise answers (1–5 sentences, no filler),
  read-only file tools (`read`/`glob`/`grep`) allowed for code/config/file questions,
  fresh diagnostics via just `mac-health` and `htop`, max 12 steps, strict accuracy rules
  (never invent facts, quote labelled values, verify names/numbers). Shell (other commands)/
  edit/web/subagent access is denied.
- For real agentic work (running commands, editing files) opt into `build`:

```zsh
ai --agent build find where login is handled and fix the bug
ai --agent build check my Mac health and investigate the CPU hog
```

- Override the default agent for the whole shell session with
  `export OPENCODE_ZSH_AGENT=build` (set it back to `ask` to restore).

### Choosing a model

```zsh
opencode models                                        # list available models
ai -m deepseek/deepseek-v4-pro explain this tradeoff
export OPENCODE_ZSH_MODEL=deepseek/deepseek-v4-pro    # change default for this shell
```

The TUI (`oc` / `Ctrl+O`) also defaults to `deepseek/deepseek-flash` via
`~/.config/opencode/opencode.jsonc`.

---

## Other helpers

### `oc` — alias for `opencode`

```zsh
oc                     # full-screen TUI in the current directory
oc ~/Projects/games    # open in another directory
oc -c                  # continue last session
```

### `wtf` — explain the previous command

Reads the previous command from zsh history and asks OpenCode why it failed / how to fix it.
Run it right after the failing command.

```zsh
git push
# fatal: ...
wtf

# or capture output explicitly
ls /nonexistent 2>&1 | wtf
wtf "permission denied while writing to /etc/hosts"
```

### `msg` — draft a commit message from staged changes

Prints only; never commits or modifies files.

```zsh
git add -p
msg
git commit -m "$(msg)"
```

### `Ctrl+O` — open the TUI with the current prompt text

- Empty prompt: opens the OpenCode TUI in the current directory (normal `build` agent).
- Typed text: opens the TUI pre-filled with that line as the initial prompt
  (`opencode --prompt "<text>"`), then clears the shell prompt.

```zsh
# type this, press Ctrl+O
refactor the login flow to use the new client
```

---

## Quick reference

| Command | What it does |
|---|---|
| `ai <prompt>` | Ask in this folder's persistent thread (concise `ask` agent) |
| `ai -n <prompt>` | Start a fresh thread in this folder |
| `ai -c <prompt>` | Continue (same as default, kept for compatibility) |
| `cat x \| ai <prompt>` | Ask with piped context appended |
| `ai --agent build <task>` | Full agentic mode (shell/read/edit allowed) |
| `ai -s <prompt>` | Smart mode: use `deepseek/deepseek-v4-pro` for this call |
| `ai -m <provider/model> <prompt>` | Use another model for this call |
| `ai show me the state of my computer` | Runs `mac-health` and summarises |
| `ai check out the htop and find anomalies` | Runs fresh diagnostics and lists only real anomalies |
| `mac-health` | Print the raw read-only health/process/anomalies snapshot |
| `htop` | Interactive htop on a TTY; text snapshot when piped/non-TTY |
| `wtf` | Explain the previous shell command |
| `cmd 2>&1 \| wtf` | Explain a command plus its error output |
| `msg` | Draft commit message from staged diff |
| `oc` | Open OpenCode TUI |
| `Ctrl+O` (empty / typed) | Open TUI / open TUI with typed text as prompt |

## Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `OPENCODE_ZSH_MODEL` | `deepseek/deepseek-flash` | Default model for `ai`/`wtf`/`msg` |
| `OPENCODE_ZSH_AGENT` | `ask` | Default agent for `ai`/`wtf`/`msg` |
| `OPENCODE_ZSH_SMART_MODEL` | `deepseek/deepseek-v4-pro` | Model used by `ai -s` |
| `OPENCODE_ZSH_STATE` | `~/.local/state/opencode-zsh` | Where per-directory session IDs live |

## Troubleshooting

- **`command not found: ai`** → shell hasn't loaded the file; `source ~/.zshrc` or open a new tab.
- **`ai` forgot something from this folder** → check the state file exists under
  `~/.local/state/opencode-zsh/`; `ai -n` intentionally starts fresh; a `cd` to another
  folder uses that folder's thread.
- **`zsh: no matches found: ...`** → some prompt word triggered globbing before `ai` ran;
  quote the prompt: `ai "you good?"` (the `noglob` alias covers `ai`/`wtf` but not `;`, `|`, etc.).
- **No completions** → confirm `print ${_comps[opencode]}` prints `_opencode`; the
  `compdef _opencode opencode` line must come after the final `compinit` in `~/.zshrc`.
- **`ai` can't check the Mac** → verify `mac-health` and `htop` work manually and that
  `~/.config/opencode/agents/ask.md` allows `shell` for resources `mac-health` and `htop`;
  restart the service if needed: `opencode service status`, `opencode service restart`.
- **Stale facts from an old snapshot** → the per-directory thread keeps old tool output in
  context; `ask` is told to re-run `mac-health` fresh, and you can reset the thread for the
  current folder with `ai -n "..."` or delete its file under `~/.local/state/opencode-zsh/`.
- **Nested OpenCode shell** → `ai` unsets `OPENCODE`, `OPENCODE_SESSION_ID`,
  `OPENCODE_TERMINAL`, and `AI_AGENT` before calling `opencode run`, so it won't attach to an
  outer session.
- **Remove integration** → delete `~/.oh-my-zsh/custom/opencode.zsh`,
  `~/.oh-my-zsh/custom/completions/_opencode`, `~/.config/opencode/agents/ask.md`,
  `~/.local/bin/mac-health`, `~/.local/bin/htop`, `~/.local/state/opencode-zsh/`, and the
  last two lines of `~/.zshrc` (or restore `~/.zshrc.bak-opencode`).
